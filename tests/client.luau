-- Run with tests/run.sh
-- Runs the real client scripts against a small fake of the Roblox API.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")
local sim = require("../.cache/simtask")

local function signal()
	local s = { list = {} }
	function s:Connect(f)
		local c = { f = f }
		function c.Disconnect() c.f = nil end
		table.insert(s.list, c)
		return c
	end
	function s:Fire(...)
		for _, c in table.clone(s.list) do if c.f then c.f(...) end end
	end
	return s
end

-- Any constructor or enum the panel uses, reduced to plain tables
local function ctor() return setmetatable({}, { __index = function(_, k) return function(...) return { kind = k, ... } end end }) end
local Enum
do
	local function node() return setmetatable({}, { __index = function(t, k) local v = node(); rawset(t, k, v); return v end }) end
	Enum = node()
end

local function run(assetMode: boolean)
	local all, heartbeat, uis = {}, signal(), { InputChanged = signal(), InputEnded = signal() }
	local ring = 4096
	local warnings = {}

	local function new(class)
		local o = { ClassName = class, AbsoluteSize = { X = 200 }, AbsolutePosition = { X = 100 },
			Activated = signal(), InputBegan = signal(), Ended = signal() }
		function o:Destroy() self.destroyed = true end
		if class == "AudioPlayer" then
			o.TimePosition, o.TimeLength, o.age = 0, 0, 0
			function o:Play() self.playing = true end
			function o:Stop() self.playing = false end
		elseif class == "AudioStreamWriter" then
			o.queued = 0
			function o:Space() return ring - self.queued end
			function o:Write(b)
				local n = buffer.len(b[1]) // 4
				assert(n <= self:Space(), "wrote more than Space()")
				self.queued += n
				return n
			end
		end
		table.insert(all, o)
		return o
	end

	local config
	local function load(path, env)
		env.require = function(m) return m end
		local base = { Instance = { new = new }, Enum = Enum, UDim2 = ctor(), UDim = ctor(), Color3 = ctor(), Vector2 = ctor(),
			task = sim, os = { clock = function() return sim.now end }, warn = function(m) table.insert(warnings, m) end }
		for k, v in env do base[k] = v end
		return luau.load(fs.readFile(path), { debugName = path, environment = base, injectGlobals = true })
	end

	config = load("src/shared/AudioConfig.luau", {})()
	if assetMode then
		config.Tracks = { { Title = "Two parts", Credit = "", AssetId = { 60, 40 } }, { Title = "Single", Credit = "", AssetId = 30 } }
	else
		config.Tracks = { { Title = "A", Credit = "", AssetId = 0, Stream = "VibeAce" }, { Title = "B", Credit = "", AssetId = 0, Stream = "VibeAce" } }
	end

	local meta = serde.decode("json", fs.readFile("music/VibeAce/meta.json"))
	local chunks = {}
	for i = 0, meta.chunks - 1 do
		chunks[i] = buffer.fromstring(fs.readFile(string.format(".cache/%03d.bin", i)))
	end
	local remote = { InvokeServer = function(_, _, i)
		sim.wait(0.2)
		if i == nil then return meta end
		return chunks[i]
	end }
	local services = {
		Players = { LocalPlayer = { WaitForChild = function() return {} end } },
		RunService = { Heartbeat = heartbeat, IsStudio = function() return not assetMode end },
		SoundService = {}, UserInputService = uis,
	}
	local game = { GetService = function(_, n) return services[n] end }
	local panel = load("src/shared/PlayerPanel.luau", { game = game })()
	local modules = { AudioConfig = config, PlayerPanel = panel, StreamPlayer = require("../.cache/StreamPlayer"), GetChunk = remote }
	services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function(_, n) return modules[n] end } end }
	local client = load("src/client/AudioClient.client.luau", { game = game })
	sim.spawn(client)

	local function step(seconds)
		for _ = 1, math.round(seconds * 60) do
			sim.advance(1 / 60)
			heartbeat:Fire(1 / 60)
			for _, o in all do
				if o.destroyed then continue end
				if o.ClassName == "AudioPlayer" then
					o.age += 1
					if o.age == 10 then o.IsReady = true; o.TimeLength = tonumber(o.Asset:match("%d+")) end
					if o.playing then
						o.TimePosition += 1 / 60
						if o.TimePosition >= o.TimeLength then o.playing = false; o.Ended:Fire() end
					end
				elseif o.ClassName == "AudioStreamWriter" then
					o.queued = math.max(0, o.queued - 800)
				end
			end
		end
	end
	local function find(text) for _, o in all do if o.ClassName == "TextButton" and o.Name == text then return o end end error("no " .. text) end
	local function press(text) find(text).Activated:Fire() step(0.5) end
	local function shown()
		local t = {}
		for _, o in all do if o.ClassName == "TextLabel" then table.insert(t, o.Text) end end
		return { title = t[1], time = t[3], total = t[4], volume = t[5], status = t[6] }
	end
	local function near(expected, slack)
		local m, s = shown().time:match("(%d+):(%d+)")
		local now = m * 60 + s
		assert(math.abs(now - expected) <= (slack or 1), `expected about {expected} s, panel shows {shown().time}`)
	end
	local sliders = {}
	for _, o in all do if o.ClassName == "TextButton" and o.Name == nil then table.insert(sliders, o) end end
	local function drag(slider, from, to, hold)
		local kind = Enum.UserInputType.MouseButton1
		local input = { UserInputType = kind, Position = { X = 100 + from * 200 } }
		slider.InputBegan:Fire(input)
		uis.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = { X = 100 + to * 200 } })
		if hold then step(hold) end
		uis.InputEnded:Fire(input)
		step(0.5)
	end
	return { step = step, press = press, shown = shown, near = near, drag = drag, sliders = sliders, all = all, warnings = warnings }
end

local function playingParts(t) local n = 0 for _, o in t.all do if o.ClassName == "AudioPlayer" and o.playing and not o.destroyed then n += 1 end end return n end

for _, assetMode in { true, false } do
	local t = run(assetMode)
	local length = if assetMode then 100 else 61.46
	local first, second = if assetMode then "Two parts" else "A", if assetMode then "Single" else "B"
	t.step(5)
	assert(t.shown().title == first)
	t.near(5)
	t.press("+10s") t.near(15)
	t.press("+10s") t.near(25)
	t.press("-10s") t.near(16)
	t.press("Pause") local before = t.shown().time t.step(3) assert(t.shown().time == before, "time moved while paused")
	t.drag(t.sliders[1], 0.1, 0.7, 1) t.near(length * 0.7)
	t.step(2) t.near(length * 0.7)
	if assetMode then assert(playingParts(t) == 0, "seeking while paused started the audio") end
	t.press("Pause") t.step(2) t.near(length * 0.7 + 2)
	if assetMode then
		assert(playingParts(t) == 1)
		t.drag(t.sliders[1], 0.7, 0.55) t.near(55) -- back into part 1
		t.step(8) t.near(63) -- crosses into part 2
		assert(playingParts(t) == 1, "both parts play at once")
	end
	t.drag(t.sliders[2], 0.6, 0.25) assert(t.shown().volume == "Volume 25%", t.shown().volume)
	t.press("Prev") t.near(0) assert(t.shown().title == first)
	t.press("Next") t.step(2) assert(t.shown().title == second, t.shown().title)
	t.press("Prev") t.step(1) assert(t.shown().title == first)
	t.step(1)
	for _ = 1, 12 do t.press("+10s") end -- past the end: goes to the next track by itself
	t.step(1.5) assert(t.shown().title == second, "did not advance at the end")
	t.press("Hide") t.press("Hide")
	assert(#t.warnings == 0, t.warnings[1])
	print((if assetMode then "Native asset" else "Studio stream") .. " controls: OK (" .. t.shown().status .. ")")
end
process.exit(0)
