--!strict
-- Slower, heavier walking than default Roblox, plus hold-to-sprint
-- (Left Shift, left stick click on gamepad, or an on-screen button on touch devices).
--
-- Note: the player's own character is simulated on their client, so WalkSpeed set here is
-- not a security boundary. Server-side speed checks belong in a later anti-cheat pass.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BodycamConfig = require(ReplicatedStorage.Shared.BodycamConfig)

local SPRINT_ACTION = "BodycamSprint"

local player = Players.LocalPlayer
local sprinting = false
local aimWalkSpeed: number? = nil -- set while aiming down sights; blocks sprinting

local function applySpeed()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		if aimWalkSpeed then
			humanoid.WalkSpeed = aimWalkSpeed
		else
			humanoid.WalkSpeed = if sprinting then BodycamConfig.SprintSpeed else BodycamConfig.WalkSpeed
		end
	end
end

local function onSprintInput(
	_actionName: string,
	inputState: Enum.UserInputState,
	_input: InputObject
): Enum.ContextActionResult
	if inputState == Enum.UserInputState.Begin then
		sprinting = true
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		sprinting = false
	end
	applySpeed()
	return Enum.ContextActionResult.Pass
end

local function onCharacterAdded(character: Model)
	sprinting = false
	aimWalkSpeed = nil
	character:WaitForChild("Humanoid")
	applySpeed()
end

local Movement = {}

function Movement.isSprinting(): boolean
	return sprinting and aimWalkSpeed == nil
end

-- While aiming, walk at the given speed and don't sprint. Pass nil to stop aiming.
function Movement.setAimWalkSpeed(speed: number?)
	aimWalkSpeed = speed
	applySpeed()
end

function Movement.start()
	player.CharacterAdded:Connect(onCharacterAdded)
	local character = player.Character
	if character then
		task.spawn(onCharacterAdded, character)
	end

	ContextActionService:BindAction(SPRINT_ACTION, onSprintInput, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
	ContextActionService:SetTitle(SPRINT_ACTION, "Sprint")
end

return Movement
