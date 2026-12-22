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

-- State
local paused = false
local skipRequested = false
local mode = ""
local audioMs = 0 -- script time spent on audio per frame
local trackTitle, trackCredit = "", "" -- shown on the panel

-- Both players return true if the track played, false if it could not start.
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

local function playAsset(track: any): boolean
	-- All parts load at the start, so there is no loading pause between them.
	local parts: { AudioPlayer } = {}
	for i, id in assetIds(track) do
		local player = Instance.new("AudioPlayer")
		player.Asset = `rbxassetid://{id}`
		player.Parent = graph
		wire(player, fader)
		parts[i] = player
	end

	local ok = true
	for i, player in parts do
		local deadline = os.clock() + 15
		while not player.IsReady and os.clock() < deadline and not skipRequested do
			task.wait()
		end
		if skipRequested then
			break
		end
		if not player.IsReady then
			warn(`[Audio] Asset {assetIds(track)[i]} did not load. Check the ID and its permissions.`)
			ok = false
			break
		end

		mode = "Native asset"
		local ended = false
		player.Ended:Connect(function()
			ended = true
		end)
		player:Play()
		local playing = true
		while not ended and not skipRequested do
			if paused == playing then
				playing = not paused
				if playing then
					player:Play()
				else
					player:Stop() -- keeps TimePosition
				end
			end
			task.wait()
		end
	end

	for _, player in parts do
		player:Destroy()
	end
	return ok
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
	mode = "PCM stream (Studio)"

	local stream = StreamPlayer.new(writer, meta, function(index: number): buffer?
		local success, data = pcall(function()
			return getChunk:InvokeServer(track.Stream, index)
		end)
		return if success then data else nil
	end)

	local connection = RunService.Heartbeat:Connect(function()
		if paused then
			return
		end
		local start = os.clock()
		stream:step()
		audioMs += ((os.clock() - start) * 1000 - audioMs) * 0.05
	end)

	local lastWritten, lastProgress = -1, os.clock()
	while not stream.finished and not stream.failed and not skipRequested do
		if paused or stream.written ~= lastWritten then
			lastWritten, lastProgress = stream.written, os.clock()
		elseif os.clock() - lastProgress > 20 then
			stream.failed = true -- for example in Team Create, where the engine does not consume the samples
		end
		task.wait()
	end
	connection:Disconnect()
	audioMs = 0
	if stream.finished then
		task.wait(0.3) -- let the engine play what is still in its buffer
	end
	if stream.failed then
		warn(`[Audio] Stream of {track.Title} stopped: no chunks received, or a Team Create session`)
	end
	writer:Destroy()
	return not stream.failed
end

-- Panel
if Config.ShowPanel then
	local gui = Instance.new("ScreenGui")
	gui.Name = "AudioPlayerPanel"
	gui.ResetOnSpawn = false

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 12)
	panel.Size = UDim2.fromOffset(280, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
	panel.BorderSizePixel = 0
	panel.Parent = gui

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 12)
	padding.PaddingBottom = UDim.new(0, 12)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = panel

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = panel

	local function label(order: number, size: number, color: Color3, bold: boolean): TextLabel
		local text = Instance.new("TextLabel")
		text.LayoutOrder = order
		text.Size = UDim2.fromScale(1, 0)
		text.AutomaticSize = Enum.AutomaticSize.Y
		text.BackgroundTransparency = 1
		text.Font = if bold then Enum.Font.BuilderSansBold else Enum.Font.BuilderSans
		text.TextSize = size
		text.TextColor3 = color
		text.TextWrapped = true
		text.TextXAlignment = Enum.TextXAlignment.Left
		text.Text = ""
		text.Parent = panel
		return text
	end

	local title = label(1, 20, Color3.new(1, 1, 1), true)
	local credit = label(2, 15, Color3.fromRGB(190, 195, 205), false)
	local stats = label(3, 15, Color3.fromRGB(190, 195, 205), false)

	local row = Instance.new("Frame")
	row.LayoutOrder = 4
	row.Size = UDim2.new(1, 0, 0, 40)
	row.BackgroundTransparency = 1
	row.Parent = panel

	local function button(text: string, x: number): TextButton
		local b = Instance.new("TextButton")
		b.Position = UDim2.new(x, if x > 0 then 4 else 0, 0, 0)
		b.Size = UDim2.new(0.5, -4, 1, 0)
		b.BackgroundColor3 = Color3.fromRGB(52, 57, 66)
		b.BorderSizePixel = 0
		b.Font = Enum.Font.BuilderSansBold
		b.TextSize = 17
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = text
		b.Parent = row
		return b
	end

	local pauseButton = button("Pause", 0)
	pauseButton.Activated:Connect(function()
		paused = not paused
		pauseButton.Text = if paused then "Play" else "Pause"
	end)
	button("Next", 0.5).Activated:Connect(function()
		skipRequested = true
	end)

	local frames, since = 0, os.clock()
	RunService.Heartbeat:Connect(function()
		title.Text = trackTitle
		credit.Text = trackCredit
		frames += 1
		local now = os.clock()
		if now - since >= 0.5 then
			local fps = math.round(frames / (now - since))
			stats.Text = string.format("%s\n%d FPS, audio script %.2f ms/frame", mode, fps, audioMs)
			frames, since = 0, now
		end
	end)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- Playlist loop
local failures = 0
while true do
	for _, track in Config.Tracks do
		local play = if isUploaded(track)
			then playAsset
			elseif track.Stream and RunService:IsStudio() then playStream
			else nil
		if play then
			skipRequested = false
			mode = "Loading..."
			trackTitle, trackCredit = track.Title, track.Credit
			failures = if play(track) then 0 else failures + 1
		else
			warn(`[Audio] {track.Title} skipped: set its AssetId to play it in a published game`)
			failures += 1
		end
		if failures >= #Config.Tracks then
			mode = "Nothing to play"
			error("[Audio] No track could be played. Check AudioConfig.")
		end
		task.wait()
	end
end
