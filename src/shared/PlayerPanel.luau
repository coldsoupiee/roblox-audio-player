--!strict
-- LOCATION: ReplicatedStorage > AudioPlayer > PlayerPanel (ModuleScript)
-- Draws the player and reports what the user does. It knows nothing about audio.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BACKGROUND = Color3.fromRGB(24, 26, 30)
local CONTROL = Color3.fromRGB(52, 57, 66)
local ACCENT = Color3.fromRGB(255, 176, 59)
local TEXT = Color3.new(1, 1, 1)
local TEXT_DIM = Color3.fromRGB(190, 195, 205)

export type Actions = {
	togglePause: () -> (),
	seek: (seconds: number) -> (),
	skip: (seconds: number) -> (),
	previous: () -> (),
	next: () -> (),
	setVolume: (volume: number) -> (),
}

export type View = {
	title: string,
	credit: string,
	status: string,
	time: number,
	duration: number,
	paused: boolean,
}

local function formatTime(seconds: number): string
	local whole = math.floor(seconds)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local PlayerPanel = {}

function PlayerPanel.new(parent: Instance, volume: number, skipSeconds: number, actions: Actions)
	local gui = Instance.new("ScreenGui")
	gui.Name = "AudioPlayerPanel"
	gui.ResetOnSpawn = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 12)
	panel.Size = UDim2.fromOffset(320, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = BACKGROUND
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

	local function row(order: number, height: number): Frame
		local frame = Instance.new("Frame")
		frame.LayoutOrder = order
		frame.Size = UDim2.new(1, 0, 0, height)
		frame.BackgroundTransparency = 1
		frame.Parent = panel
		return frame
	end

	local function label(rowParent: Instance, size: number, color: Color3, bold: boolean): TextLabel
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Font = if bold then Enum.Font.BuilderSansBold else Enum.Font.BuilderSans
		text.TextSize = size
		text.TextColor3 = color
		text.TextXAlignment = Enum.TextXAlignment.Left
		text.Text = ""
		text.Parent = rowParent
		return text
	end

	local function button(rowParent: Instance, name: string, position: UDim2, size: UDim2, action: () -> ()): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Position = position
		b.Size = size
		b.BackgroundColor3 = CONTROL
		b.BorderSizePixel = 0
		b.Font = Enum.Font.BuilderSansBold
		b.TextSize = 16
		b.TextColor3 = TEXT
		b.Text = name
		b.Parent = rowParent
		b.Activated:Connect(function()
			action()
		end)
		return b
	end

	-- Draggable bar. onRelease runs once when the user lets go, onDrag on every move.
	local function slider(rowParent: Instance, position: UDim2, size: UDim2, onDrag: ((number) -> ())?, onRelease: ((number) -> ())?)
		-- The touch area is taller than the visible bar. As a button it also stops camera drags.
		local area = Instance.new("TextButton")
		area.Position = position
		area.Size = size
		area.BackgroundTransparency = 1
		area.Text = ""
		area.AutoButtonColor = false
		area.Selectable = false
		area.Parent = rowParent

		local track = Instance.new("Frame")
		track.AnchorPoint = Vector2.new(0, 0.5)
		track.Position = UDim2.fromScale(0, 0.5)
		track.Size = UDim2.new(1, 0, 0, 6)
		track.BackgroundColor3 = CONTROL
		track.BorderSizePixel = 0
		track.Parent = area

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = ACCENT
		fill.BorderSizePixel = 0
		fill.Parent = track

		local knob = Instance.new("Frame")
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Position = UDim2.fromScale(0, 0.5)
		knob.Size = UDim2.fromOffset(14, 14)
		knob.BackgroundColor3 = TEXT
		knob.BorderSizePixel = 0
		knob.Parent = track
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = knob

		local self = { dragging = false, value = 0 }
		local activeInput: InputObject? = nil

		function self.set(value: number)
			self.value = math.clamp(value, 0, 1)
			fill.Size = UDim2.fromScale(self.value, 1)
			knob.Position = UDim2.fromScale(self.value, 0.5)
		end

		local function follow(input: InputObject)
			local width = math.max(track.AbsoluteSize.X, 1)
			self.set((input.Position.X - track.AbsolutePosition.X) / width)
			if onDrag then
				onDrag(self.value)
			end
		end

		area.InputBegan:Connect(function(input)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				self.dragging = true
				activeInput = input
				follow(input)
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if self.dragging and (input == activeInput or (input.UserInputType == Enum.UserInputType.MouseMovement
				and (activeInput :: InputObject).UserInputType == Enum.UserInputType.MouseButton1)) then
				follow(input)
			end
		end)
		UserInputService.InputEnded:Connect(function(input)
			if self.dragging and input == activeInput then
				self.dragging = false
				activeInput = nil
				if onRelease then
					onRelease(self.value)
				end
			end
		end)
		return self
	end

	-- Title and hide button
	local header = row(1, 28)
	local title = label(header, 18, TEXT, true)
	title.Size = UDim2.new(1, -64, 1, 0)
	title.TextTruncate = Enum.TextTruncate.AtEnd

	-- Credit
	local creditRow = row(2, 18)
	local credit = label(creditRow, 15, TEXT_DIM, false)
	credit.Size = UDim2.fromScale(1, 1)
	credit.TextTruncate = Enum.TextTruncate.AtEnd

	-- Progress
	local duration = 0
	local progressRow = row(3, 28)
	local progress = slider(progressRow, UDim2.new(), UDim2.fromScale(1, 1), nil, function(value)
		if duration > 0 then
			actions.seek(value * duration)
		end
	end)
	local timeRow = row(4, 18)
	local elapsed = label(timeRow, 15, TEXT_DIM, false)
	elapsed.Size = UDim2.fromScale(0.5, 1)
	local total = label(timeRow, 15, TEXT_DIM, false)
	total.Position = UDim2.fromScale(0.5, 0)
	total.Size = UDim2.fromScale(0.5, 1)
	total.TextXAlignment = Enum.TextXAlignment.Right

	-- Buttons: five equal columns with 4 px between them
	local buttonRow = row(5, 44)
	local function column(i: number): (UDim2, UDim2)
		return UDim2.new(i / 5, i * 4 / 5, 0, 0), UDim2.new(1 / 5, -16 / 5, 1, 0)
	end
	local function place(i: number, name: string, action: () -> ()): TextButton
		local position, size = column(i)
		return button(buttonRow, name, position, size, action)
	end
	place(0, "Prev", actions.previous)
	place(1, `-{skipSeconds}s`, function()
		actions.skip(-skipSeconds)
	end)
	local pause = place(2, "Pause", actions.togglePause)
	place(3, `+{skipSeconds}s`, function()
		actions.skip(skipSeconds)
	end)
	place(4, "Next", actions.next)

	-- Volume
	local volumeRow = row(6, 28)
	local volumeLabel = label(volumeRow, 15, TEXT_DIM, false)
	volumeLabel.Size = UDim2.new(0, 96, 1, 0)
	local function showVolume(value: number)
		volumeLabel.Text = `Volume {math.round(value * 100)}%`
	end
	local volumeSlider = slider(volumeRow, UDim2.fromOffset(100, 0), UDim2.new(1, -108, 1, 0), function(value)
		showVolume(value)
		actions.setVolume(value)
	end, nil)
	volumeSlider.set(volume)
	showVolume(volume)

	-- Status and FPS
	local statusRow = row(7, 18)
	local status = label(statusRow, 15, TEXT_DIM, false)
	status.Size = UDim2.fromScale(1, 1)

	local collapsible = { creditRow, progressRow, timeRow, buttonRow, volumeRow, statusRow }
	local hidden = false
	local hide: TextButton
	hide = button(header, "Hide", UDim2.new(1, -56, 0, 0), UDim2.fromOffset(56, 28), function()
		hidden = not hidden
		hide.Text = if hidden then "Show" else "Hide"
		for _, item in collapsible do
			item.Visible = not hidden
		end
	end)

	gui.Parent = parent

	local frames, since, fps = 0, os.clock(), 0
	RunService.Heartbeat:Connect(function()
		frames += 1
		local now = os.clock()
		if now - since >= 0.5 then
			fps = math.round(frames / (now - since))
			frames, since = 0, now
		end
	end)

	local self = {}
	function self.update(view: View)
		duration = view.duration
		title.Text = view.title
		credit.Text = view.credit
		pause.Text = if view.paused then "Play" else "Pause"
		status.Text = `{view.status}, {fps} FPS`
		if not progress.dragging then
			progress.set(if duration > 0 then view.time / duration else 0)
		end
		elapsed.Text = formatTime(if progress.dragging then progress.value * duration else view.time)
		total.Text = formatTime(duration)
	end
	return self
end

return PlayerPanel
