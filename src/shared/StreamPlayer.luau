--!strict
--!native
--!optimize 2
-- LOCATION: ReplicatedStorage > AudioPlayer > StreamPlayer (ModuleScript)
-- Feeds an AudioStreamWriter from ADPCM chunks. Call step() once per frame.
-- Output buffers are created once. Downloaded chunks stay in memory until the track
-- ends (about 48 KB per second of music), so seeking back is instant.

local Adpcm = require("./Adpcm")

export type Meta = {
	sampleRate: number,
	channels: number,
	blockBytes: number,
	blocksPerChunk: number,
	chunks: number,
	frames: number,
}

export type Writer = {
	Space: (self: any) -> number,
	Write: (self: any, buffers: { buffer }) -> number,
}

local WRITE_FRAMES = 256 -- frames per Write() call
local MAX_WRITES = 64 -- per step, so one frame can never hang
local CHUNKS_AHEAD = 3 -- about 9 s of music kept ready

local StreamPlayer = {}
StreamPlayer.__index = StreamPlayer

-- fetch(i) may yield. It returns chunk i as a buffer, or nil on failure.
function StreamPlayer.new(writer: any, meta: Meta, fetch: (number) -> buffer?)
	local blockFrames = Adpcm.framesPerBlock(meta.blockBytes, meta.channels)
	local decoded, output = {}, {}
	for channel = 1, meta.channels do
		decoded[channel] = buffer.create(blockFrames * 4)
		output[channel] = buffer.create(WRITE_FRAMES * 4)
	end

	local self = setmetatable({
		writer = writer :: Writer,
		meta = meta,
		fetch = fetch,
		blockFrames = blockFrames,
		decoded = decoded,
		output = output,
		chunks = {} :: { [number]: buffer },
		pending = {} :: { [number]: boolean },
		failures = 0,
		block = 0, -- next block to decode
		cursor = blockFrames, -- next frame to read from the decoded block
		filled = 0, -- frames already copied to output (kept while waiting for a chunk)
		skip = 0, -- frames to drop from the next decoded block, set by seek()
		written = 0, -- also the playback position
		waiting = true, -- true while the next chunk is still downloading
		underruns = 0,
		finished = false,
		failed = false,
	}, StreamPlayer)
	self:_request(0)
	return self
end

function StreamPlayer._request(self: any, current: number)
	local last = math.min(current + CHUNKS_AHEAD, self.meta.chunks - 1)
	for i = current, last do
		if not self.chunks[i] and not self.pending[i] then
			self.pending[i] = true
			task.spawn(function()
				local data = self.fetch(i)
				if data then
					self.chunks[i] = data
					self.failures = 0
				else
					self.failures += 1
					self.failed = self.failures >= 5
					task.wait(1)
				end
				self.pending[i] = nil
			end)
		end
	end
end

function StreamPlayer._nextBlock(self: any): boolean
	local meta = self.meta
	local chunkIndex = self.block // meta.blocksPerChunk
	local chunk = self.chunks[chunkIndex]
	if not chunk then
		self:_request(chunkIndex)
		return false
	end

	local inChunk = self.block % meta.blocksPerChunk
	Adpcm.decodeBlock(chunk, inChunk * meta.blockBytes, meta.blockBytes, meta.channels, self.decoded)
	if inChunk == 0 then
		self:_request(chunkIndex)
	end
	self.block += 1
	self.cursor = self.skip
	self.skip = 0
	return true
end

-- Fills the output buffers. Returns false if the next chunk has not arrived yet.
function StreamPlayer._fill(self: any): boolean
	local filled = self.filled
	while filled < WRITE_FRAMES do
		if self.cursor >= self.blockFrames then
			if self.written + filled >= self.meta.frames then
				for _, target in self.output do
					buffer.fill(target, filled * 4, 0, (WRITE_FRAMES - filled) * 4)
				end
				self.filled = 0
				return true
			end
			if not self:_nextBlock() then
				self.filled = filled
				return false
			end
		end
		local count = math.min(WRITE_FRAMES - filled, self.blockFrames - self.cursor)
		for channel, target in self.output do
			buffer.copy(target, filled * 4, self.decoded[channel], self.cursor * 4, count * 4)
		end
		filled += count
		self.cursor += count
	end
	self.filled = 0
	return true
end

function StreamPlayer.getTime(self: any): number
	return math.min(self.written, self.meta.frames) / self.meta.sampleRate
end

function StreamPlayer.getDuration(self: any): number
	return self.meta.frames / self.meta.sampleRate
end

function StreamPlayer.seek(self: any, seconds: number)
	local frame = math.clamp(math.floor(seconds * self.meta.sampleRate), 0, self.meta.frames - 1)
	self.block = frame // self.blockFrames
	self.skip = frame % self.blockFrames
	self.cursor = self.blockFrames -- forces a decode
	self.filled = 0
	self.written = frame
	self.finished = false
	self:_request(self.block // self.meta.blocksPerChunk)
end

function StreamPlayer.step(self: any)
	if self.finished or self.failed then
		return
	end
	local writer = self.writer
	for _ = 1, MAX_WRITES do
		if writer:Space() < WRITE_FRAMES then
			return
		end
		if self.written >= self.meta.frames then
			self.finished = true
			return
		end
		self.waiting = not self:_fill()
		if self.waiting then
			if self.written > 0 then
				self.underruns += 1
			end
			return
		end
		writer:Write(self.output)
		self.written += WRITE_FRAMES
	end
end

return StreamPlayer
