--!strict
-- LOCATION: StarterPlayer > StarterPlayerScripts > AudioClient (LocalScript)
-- Plays the tracks from AudioConfig in order, forever.
--   AssetId set          -> AudioPlayer (decoded by the engine, works everywhere)
--   AssetId = 0 + Studio -> AudioStreamWriter (PCM from GitHub, Studio only)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local package = ReplicatedStorage:WaitForChild("AudioPlayer")
local Config = require(package:WaitForChild("AudioConfig")) :: any
local StreamPlayer = require(package:WaitForChild("StreamPlayer")) :: any
local PlayerPanel = require(package:WaitForChild("PlayerPanel")) :: any
local getChunk = package:WaitForChild("GetChunk") :: RemoteFunction

-- Audio graph: source -> fader -> speakers
local function wire(source: Instance, target: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = source
end

local graph = Instance.new("Folder")
graph.Name = "AudioPlayerGraph"

local output = Instance.new("AudioDeviceOutput")
output.Parent = graph

local fader = Instance.new("AudioFader")
fader.Volume = Config.Volume
fader.Parent = graph
wire(fader, output)

graph.Parent = SoundService

-- State shared by the panel and the player that is running
local paused = false
local leaving = false -- Next or Prev was pressed
local direction = 1 -- 1 = forward, -1 = back
local seekTo: number? = nil
local time, duration = 0, 0
local status = ""
local title, credit = "", ""

local function requestSeek(seconds: number)
	if duration > 0 then
		seekTo = math.clamp(seconds, 0, duration - 0.05)
		time = seekTo :: number -- so repeated presses add up
	end
end

local function assetIds(track: any): { number }
	return if type(track.AssetId) == "table" then track.AssetId else { track.AssetId }
end

local function isUploaded(track: any): boolean
	for _, id in assetIds(track) do
		if id <= 0 then
			return false
		end
	end
	return true
end

-- Both players return true if the track played, false if it could not start.
local function playAsset(track: any): boolean
	-- All parts load at the start, so there is no loading pause between them.
	local parts: { AudioPlayer } = {}
	local starts: { number } = {}
	local function cleanup()
		for _, part in parts do
			part:Destroy()
		end
	end

	for i, id in assetIds(track) do
		local part = Instance.new("AudioPlayer")
		part.Asset = `rbxassetid://{id}`
		part.Parent = graph
		wire(part, fader)
		parts[i] = part
	end

	local length = 0
	for i, part in parts do
		local deadline = os.clock() + 15
		while not part.IsReady and os.clock() < deadline and not leaving do
			task.wait()
		end
		if leaving then
			cleanup()
			return true
		end
		if not part.IsReady then
			warn(`[Audio] Asset {assetIds(track)[i]} did not load. Check the ID and its permissions.`)
			cleanup()
			return false
		end
		starts[i] = length
		length += part.TimeLength
	end
	duration = length
	status = "Native asset"

	local current = 1
	local ended = false
	for i, part in parts do
		part.Ended:Connect(function()
			if i == current then
				ended = true
			end
		end)
	end

	local playing = false
	local function switchTo(index: number, position: number)
		if playing then
			parts[current]:Stop()
			playing = false
		end
		current = index
		parts[current].TimePosition = position
		ended = false
	end
	switchTo(1, 0)

	while not leaving do
		local target = seekTo
		if target then
			seekTo = nil
			local index = #parts
			while index > 1 and target < starts[index] do
				index -= 1
			end
			switchTo(index, target - starts[index])
		elseif ended then
			playing = false
			if current == #parts then
				break
			end
			switchTo(current + 1, 0)
		end

		if playing == paused then
			playing = not paused
			if playing then
				parts[current]:Play()
			else
				parts[current]:Stop() -- keeps TimePosition
			end
		end
		if not target then
			time = starts[current] + parts[current].TimePosition
		end
		task.wait()
	end
	cleanup()
	return true
end

local function playStream(track: any): boolean
	local created, writer = pcall(function()
		local w = (Instance.new :: any)("AudioStreamWriter")
		w.Layout = Enum.AudioChannelLayout.Stereo
		w.WindowSize = Enum.AudioWindowSize.Large
		return w
	end)
	if not created then
		warn(`[Audio] AudioStreamWriter is not available: {writer}`)
		return false
	end
	local ok, meta = pcall(function()
		return getChunk:InvokeServer(track.Stream)
	end)
	if not ok or not meta then
		warn(`[Audio] No stream data for {track.Title}`)
		writer:Destroy()
		return false
	end

	writer.Parent = graph
	wire(writer, fader)

	local stream = StreamPlayer.new(writer, meta, function(index: number): buffer?
		if leaving then
			return nil
		end
		local success, data = pcall(function()
			return getChunk:InvokeServer(track.Stream, index)
		end)
		return if success then data else nil
	end)
	duration = stream:getDuration()

	local audioMs = 0 -- script time spent on audio per frame
	local connection = RunService.Heartbeat:Connect(function()
		if seekTo then
			stream:seek(seekTo)
			seekTo = nil
		end
		if not paused then
			local start = os.clock()
			stream:step()
			audioMs += ((os.clock() - start) * 1000 - audioMs) * 0.05
		end
		time = stream:getTime()
		status = if stream.waiting and not paused then "Buffering" else string.format("Studio stream, %.2f ms", audioMs)
	end)

	local lastWritten, lastProgress = -1, os.clock()
	while not stream.finished and not stream.failed and not leaving do
		if paused or stream.written ~= lastWritten then
			lastWritten, lastProgress = stream.written, os.clock()
		elseif os.clock() - lastProgress > 20 then
			stream.failed = true -- for example in Team Create, where the engine does not consume the samples
		end
		task.wait()
	end
	connection:Disconnect()
	if stream.finished then
		task.wait(0.3) -- let the engine play what is still in its buffer
	end
	if stream.failed then
		warn(`[Audio] Stream of {track.Title} stopped: no chunks received, or a Team Create session`)
	end
	writer:Destroy()
	return not stream.failed
end

if Config.ShowPanel then
	local panel = PlayerPanel.new(Players.LocalPlayer:WaitForChild("PlayerGui"), Config.Volume, Config.SkipSeconds, {
		togglePause = function()
			paused = not paused
		end,
		seek = requestSeek,
		skip = function(seconds: number)
			requestSeek(time + seconds)
		end,
		previous = function()
			if time > 3 then
				requestSeek(0) -- like most players: the first press restarts the track
			else
				direction = -1
				leaving = true
			end
		end,
		next = function()
			direction = 1
			leaving = true
		end,
		setVolume = function(volume: number)
			fader.Volume = volume
		end,
	})
	RunService.Heartbeat:Connect(function()
		panel.update({
			title = title,
			credit = credit,
			status = status,
			time = time,
			duration = duration,
			paused = paused,
		})
	end)
end

-- Playlist loop
local tracks = Config.Tracks
local index = 1
local failures = 0
while true do
	local track = tracks[index]
	local play = if isUploaded(track)
		then playAsset
		elseif track.Stream and RunService:IsStudio() then playStream
		else nil

	leaving = false
	seekTo = nil
	time, duration = 0, 0
	title, credit, status = track.Title, track.Credit, "Loading"

	if not play then
		warn(`[Audio] {track.Title} skipped: set its AssetId to play it in a published game`)
	end
	if play and play(track) then
		failures = 0
		if not leaving then
			direction = 1
		end
	else
		failures += 1
		if failures >= #tracks then
			status = "Nothing to play"
			error("[Audio] No track could be played. Check AudioConfig.")
		end
	end
	index = (index - 1 + direction) % #tracks + 1
	task.wait()
end
