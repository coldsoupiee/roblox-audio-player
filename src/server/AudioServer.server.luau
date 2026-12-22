--!strict
-- LOCATION: ServerScriptService > AudioServer (Script)
-- Studio only: downloads the ADPCM chunks and hands them to the client.
-- In a published game this script stops right away, because native assets need no server.

local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if not RunService:IsStudio() then
	return
end

local package = ReplicatedStorage:WaitForChild("AudioPlayer")
local Config = require(package:WaitForChild("AudioConfig")) :: any
local getChunk = package:WaitForChild("GetChunk") :: RemoteFunction
local embedded = ServerStorage:FindFirstChild("EmbeddedAudio")

local allowed: { [string]: boolean } = {}
for _, track in Config.Tracks do
	if track.Stream then
		allowed[track.Stream] = true
	end
end

local useEmbedded: { [string]: boolean } = {}

local function download(path: string): string?
	local ok, result = pcall(function()
		return HttpService:GetAsync(Config.StreamUrl .. path)
	end)
	if ok then
		return result
	end
	warn(`[Audio] GitHub download failed ({path}): {result}`)
	return nil
end

local function getMeta(stream: string): any
	local text = download(stream .. "/meta.json")
	if text then
		return HttpService:JSONDecode(text)
	end
	local folder = embedded and embedded:FindFirstChild(stream)
	local module = folder and folder:FindFirstChild("meta")
	if module then
		useEmbedded[stream] = true
		print(`[Audio] Using the copy of {stream} saved in ServerStorage`)
		return (require :: any)(module)
	end
	return nil
end

local function getText(stream: string, name: string): string?
	if not useEmbedded[stream] then
		return download(`{stream}/{name}.txt`)
	end
	local folder = embedded and embedded:FindFirstChild(stream)
	local value = folder and folder:FindFirstChild(name)
	return if value and value:IsA("StringValue") then value.Value else nil
end

-- index = nil returns the metadata, index = 0..n returns that chunk as a buffer
getChunk.OnServerInvoke = function(_player: Player, stream: unknown, index: unknown): any
	if type(stream) ~= "string" or not allowed[stream] then
		return nil
	end
	if index == nil then
		return getMeta(stream)
	end
	if type(index) ~= "number" or index < 0 or index > 999 or index % 1 ~= 0 then
		return nil
	end
	local text = getText(stream, string.format("%03d", index))
	return if text then EncodingService:Base64Decode(buffer.fromstring(text)) else nil
end
