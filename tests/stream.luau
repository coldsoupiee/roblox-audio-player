-- Run with tests/run.sh
-- Simulates the engine's ring buffer at several frame rates and checks for gaps.
-- The real ring size is not documented, so 4096 frames (85 ms) is an assumption.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local sim = require("../.cache/simtask")
local StreamPlayer = require("../.cache/StreamPlayer")

local RING = 4096
local LATENCY = 0.4 -- seconds per simulated download

local meta = serde.decode("json", fs.readFile("music/" .. process.env.TRACK .. "/meta.json"))
local chunks = {}
for i = 0, meta.chunks - 1 do
	chunks[i] = buffer.fromstring(fs.readFile(string.format(".cache/%03d.bin", i)))
end

local bad = false
for _, fps in { 60, 30, 20 } do
	local queued, gaps, started = 0, 0, false
	local parts, writer = {}, {}
	function writer:Space() return RING - queued end
	function writer:Write(b)
		local n = buffer.len(b[1]) // 4
		assert(n <= RING - queued, "wrote more than Space()")
		queued += n
		started = true
		if fps == 60 then
			table.insert(parts, buffer.tostring(b[1]) .. buffer.tostring(b[2]))
		end
		return n
	end

	local failedOnce = false
	local stream = StreamPlayer.new(writer, meta, function(i)
		sim.wait(LATENCY)
		if i == 5 and not failedOnce then
			failedOnce = true -- one lost download: the player must recover without a gap
			return nil
		end
		return chunks[i]
	end)

	local frames, total, worst = 0, 0, 0
	while not stream.finished do
		assert(not stream.failed, "stream failed")
		sim.advance(1 / fps)
		local t = os.clock()
		stream:step()
		local ms = (os.clock() - t) * 1000
		if started then
			total += ms
			worst = math.max(worst, ms)
			frames += 1
			local need = 48000 // fps
			if queued < need and not stream.finished then
				gaps += 1
			end
			queued = math.max(0, queued - need)
		end
	end
	bad = bad or gaps > 0 or stream.underruns > 0
	print(string.format("%d FPS: %.3f ms/frame average, %.2f ms worst, %d gaps, %d underruns, %.1f s played",
		fps, total / frames, worst, gaps, stream.underruns, frames / fps))
	if fps == 60 and process.args[1] then
		fs.writeFile(process.args[1], table.concat(parts))
	end
end
-- Seeking must land on the exact sample: compare with the same spot in a decode from the start
do
	local captured
	local writer = {}
	local Adpcm = require("../.cache/Adpcm")
	local perBlock = Adpcm.framesPerBlock(meta.blockBytes, meta.channels)
	local stream = StreamPlayer.new(writer, meta, function(i) return chunks[i] end)
	for _, seconds in { 30, 2.9763, 0, 60.5, 12.345 } do
		stream:seek(seconds)
		local frame = math.floor(seconds * meta.sampleRate)
		-- step() writes many times, so let the writer accept only one
		local wrote = false
		writer.Space = function() return if wrote then 0 else 256 end
		writer.Write = function(_, b) wrote = true captured = buffer.tostring(b[1]) return 256 end
		repeat sim.advance(1) stream:step() until wrote
		local expected = buffer.create(256 * 4)
		local out = { buffer.create(perBlock * 4), buffer.create(perBlock * 4) }
		for i = 0, 255 do
			local at = frame + i
			local block = at // perBlock
			if i == 0 or at % perBlock == 0 then
				Adpcm.decodeBlock(chunks[block // meta.blocksPerChunk], block % meta.blocksPerChunk * meta.blockBytes, meta.blockBytes, meta.channels, out)
			end
			buffer.writef32(expected, i * 4, buffer.readf32(out[1], at % perBlock * 4))
		end
		if captured ~= buffer.tostring(expected) then
			bad = true
			print("seek to", seconds, "landed on the wrong sample")
		end
	end
	print("Seek accuracy checked")
end
print(if bad then "FAILED" else "OK")
process.exit(if bad then 1 else 0)
