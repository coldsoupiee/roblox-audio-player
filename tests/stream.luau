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
print(if bad then "FAILED" else "OK")
process.exit(if bad then 1 else 0)
