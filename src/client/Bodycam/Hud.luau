--!strict
-- Bodycam overlay: dark vignette edges, blinking REC, live UTC timestamp and unit/device ID.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local BodycamConfig = require(ReplicatedStorage.Shared.BodycamConfig)

local player = Players.LocalPlayer

local TEXT_FONT = Enum.Font.Code
local TEXT_SIZE = 18
local EDGE_SIZE = 0.22 -- how far the vignette reaches in from each edge (fraction of the screen)

-- One edge of the vignette: a black frame that fades from dark at the screen edge to clear.
-- UIGradient rotation picks the fade direction: 0 = left->right, 90 = top->bottom.
local function makeEdge(parent: Instance, name: string, size: UDim2, position: UDim2, rotation: number)
	local edgeTransparency = 1 - BodycamConfig.Effects.VignetteOpacity

	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BorderSizePixel = 0
	frame.Size = size
	frame.Position = position

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, edgeTransparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = frame

	frame.Parent = parent
end

local function makeLabel(parent: Instance, name: string, order: number, text: string): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, TEXT_SIZE + 4)
	label.Font = TEXT_FONT
	label.TextSize = TEXT_SIZE
	label.TextColor3 = Color3.fromRGB(235, 235, 235)
	label.TextStrokeTransparency = 0.5
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.Text = text
	label.Parent = parent
	return label
end

local function timestamp(): string
	return os.date("!%Y-%m-%d  %H:%M:%S", os.time()) .. " Z"
end

local function build(): (TextLabel, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = "BodycamHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10

	local vignette = Instance.new("Frame")
	vignette.Name = "Vignette"
	vignette.BackgroundTransparency = 1
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.Parent = gui
	makeEdge(vignette, "Left", UDim2.fromScale(EDGE_SIZE, 1), UDim2.fromScale(0, 0), 0)
	makeEdge(vignette, "Right", UDim2.fromScale(EDGE_SIZE, 1), UDim2.fromScale(1 - EDGE_SIZE, 0), 180)
	makeEdge(vignette, "Top", UDim2.fromScale(1, EDGE_SIZE), UDim2.fromScale(0, 0), 90)
	makeEdge(vignette, "Bottom", UDim2.fromScale(1, EDGE_SIZE), UDim2.fromScale(0, 1 - EDGE_SIZE), 270)

	local info = Instance.new("Frame")
	info.Name = "Info"
	info.BackgroundTransparency = 1
	info.AnchorPoint = Vector2.new(1, 0)
	info.Position = UDim2.new(1, -24, 0, 20)
	info.Size = UDim2.fromOffset(360, 3 * (TEXT_SIZE + 4))
	info.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Parent = info

	local recording = makeLabel(info, "Recording", 1, "● REC")
	recording.TextColor3 = Color3.fromRGB(255, 60, 60)
	local clock = makeLabel(info, "Timestamp", 2, timestamp())
	local unitNumber = string.format("%04d", player.UserId % 10000)
	makeLabel(info, "Unit", 3, `UNIT {unitNumber}  ·  {BodycamConfig.Hud.DeviceId}`)

	gui.Parent = player:WaitForChild("PlayerGui")
	return recording, clock
end

local function hideDefaultUi()
	-- The health bar and player list break the "real footage" look. Chat stays.
	for _, coreType in { Enum.CoreGuiType.Health, Enum.CoreGuiType.PlayerList } do
		local ok, err = pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreType, false)
		if not ok then
			warn(`[Bodycam] Could not hide {coreType.Name}: {err}`)
		end
	end
end

local Hud = {}

function Hud.start()
	hideDefaultUi()
	-- Real bodycam footage has no crosshair.
	UserInputService.MouseIconEnabled = false
	local recording, clock = build()

	task.spawn(function()
		local visible = true
		while recording.Parent do
			task.wait(BodycamConfig.Hud.BlinkSeconds)
			visible = not visible
			recording.TextTransparency = if visible then 0 else 1
			clock.Text = timestamp()
		end
	end)
end

return Hud
