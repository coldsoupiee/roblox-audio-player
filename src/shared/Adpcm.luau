--!strict
--!native
--!optimize 2
-- LOCATION: ReplicatedStorage > AudioPlayer > Adpcm (ModuleScript)
-- Decodes one IMA ADPCM block (the layout ffmpeg writes in WAV files) to Float32.

local readi16, readu8, readu32, writef32 = buffer.readi16, buffer.readu8, buffer.readu32, buffer.writef32
local band, rshift = bit32.band, bit32.rshift

local INDEX_STEP = { -1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8 }

local STEPS = {
	7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
	50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230,
	253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963,
	1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327,
	3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487,
	12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
}

local Adpcm = {}

function Adpcm.framesPerBlock(blockBytes: number, channels: number): number
	return (blockBytes // channels - 4) * 2 + 1
end

-- source: ADPCM data, offset: byte where the block starts, out: one Float32 buffer per channel
function Adpcm.decodeBlock(source: buffer, offset: number, blockBytes: number, channels: number, out: { buffer })
	local groups = (blockBytes // channels - 4) // 4
	local stride = 4 * channels

	for channel = 0, channels - 1 do
		local target = out[channel + 1]
		local header = offset + channel * 4
		local sample = readi16(source, header)
		local index = readu8(source, header + 2)
		writef32(target, 0, sample / 32768)

		local read = offset + stride + channel * 4
		local write = 4
		for _ = 1, groups do
			local word = readu32(source, read)
			read += stride
			for _ = 1, 8 do
				local code = band(word, 15)
				word = rshift(word, 4)

				local step = STEPS[index + 1]
				local diff = rshift(step, 3)
				if band(code, 1) ~= 0 then
					diff += rshift(step, 2)
				end
				if band(code, 2) ~= 0 then
					diff += rshift(step, 1)
				end
				if band(code, 4) ~= 0 then
					diff += step
				end

				if code >= 8 then
					sample -= diff
					if sample < -32768 then
						sample = -32768
					end
				else
					sample += diff
					if sample > 32767 then
						sample = 32767
					end
				end

				index += INDEX_STEP[code + 1]
				if index < 0 then
					index = 0
				elseif index > 88 then
					index = 88
				end

				writef32(target, write, sample / 32768)
				write += 4
			end
		end
	end
end

return Adpcm
