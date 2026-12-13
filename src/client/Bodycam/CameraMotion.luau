--!strict
-- Chest-mounted bodycam motion: wide FOV, footstep bob, mouse sway, idle drift and landing jolt.
--
-- Roblox's default camera script sets Camera.CFrame every frame, partly from the previous
-- frame's Camera.CFrame. If we only added our shake on top, it would build up and drift the aim.
-- So each frame we:
--   1. just BEFORE the camera script runs, remove the offset we added last frame;
--   2. just AFTER it runs, add this frame's offset.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BodycamConfig = require(ReplicatedStorage.Shared.BodycamConfig)

local REMOVE_STEP = "BodycamMotionRemove"
local APPLY_STEP = "BodycamMotionApply"

local player = Players.LocalPlayer

local humanoid: Humanoid? = nil
local rootPart: BasePart? = nil

local appliedOffset = CFrame.identity
local elapsed = 0
local bobPhase = 0
local bobWeight = 0
local swayPitch = 0
local swayRoll = 0
local landingKick = 0

-- Recoil: a transient kick that recovers, plus a share that permanently moves the aim.
local KICK_RECOVERY = 12 -- per second
local kickPitch = 0
local kickYaw = 0
local pendingPitch = 0
local pendingYaw = 0

local fovOffset = 0

local function lerp(from: number, to: number, alpha: number): number
	return from + (to - from) * math.clamp(alpha, 0, 1)
end

local function onCharacterAdded(character: Model)
	local newHumanoid = character:WaitForChild("Humanoid") :: Humanoid
	local newRoot = character:WaitForChild("HumanoidRootPart") :: BasePart

	newHumanoid.CameraOffset = BodycamConfig.CameraOffset
	-- This connection is destroyed together with the humanoid when the character respawns.
	newHumanoid.StateChanged:Connect(function(_oldState, newState)
		if newState == Enum.HumanoidStateType.Landed then
			landingKick = 1
		end
	end)

	humanoid = newHumanoid
	rootPart = newRoot
	bobPhase = 0
	bobWeight = 0
	landingKick = 0
end

local function removeLastOffset()
	local camera = workspace.CurrentCamera
	if camera then
		camera.CFrame *= appliedOffset:Inverse()
		-- Permanent recoil goes in here, before the default camera reads Camera.CFrame,
		-- so it becomes part of where the player is looking.
		if pendingPitch ~= 0 or pendingYaw ~= 0 then
			camera.CFrame *= CFrame.Angles(math.rad(pendingPitch), math.rad(pendingYaw), 0)
			pendingPitch = 0
			pendingYaw = 0
		end
	end
	appliedOffset = CFrame.identity
end

local function applyOffset(deltaTime: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	elapsed += deltaTime
	camera.FieldOfView = BodycamConfig.FieldOfView + fovOffset

	-- How fast are we moving along the ground, and are we on it?
	local groundSpeed = 0
	local grounded = false
	local currentHumanoid = humanoid
	local currentRoot = rootPart
	if currentHumanoid and currentRoot and currentHumanoid.Health > 0 then
		local velocity = currentRoot.AssemblyLinearVelocity
		groundSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		grounded = currentHumanoid.FloorMaterial ~= Enum.Material.Air
	end

	-- Footstep bob: half a sine cycle per footstep, faded in and out with speed.
	local bob = BodycamConfig.Bob
	local targetWeight = if grounded then math.clamp(groundSpeed / BodycamConfig.SprintSpeed, 0, 1) else 0
	bobWeight = lerp(bobWeight, targetWeight, deltaTime * 8)
	if grounded then
		bobPhase += deltaTime * groundSpeed * bob.StepsPerStud * math.pi
	end
	local wave = math.sin(bobPhase)
	local bobPitch = -math.abs(wave) * bob.PitchDegrees * bobWeight
	local bobRoll = wave * bob.RollDegrees * bobWeight
	local bobYaw = wave * bob.YawDegrees * bobWeight

	-- Sway: lean against fast mouse movement, then settle back.
	local sway = BodycamConfig.Sway
	local mouseDelta = UserInputService:GetMouseDelta()
	local targetRoll = math.clamp(-mouseDelta.X * sway.DegreesPerPixel, -sway.MaxDegrees, sway.MaxDegrees)
	local targetPitch = math.clamp(mouseDelta.Y * sway.DegreesPerPixel, -sway.MaxDegrees, sway.MaxDegrees)
	swayRoll = lerp(swayRoll, targetRoll, deltaTime * sway.Smoothing)
	swayPitch = lerp(swayPitch, targetPitch, deltaTime * sway.Smoothing)

	-- Idle drift: smooth noise, always on (it's subtle next to the bob).
	local idle = BodycamConfig.Idle
	local idlePitch = math.noise(elapsed * idle.Speed, 0.31) * idle.Degrees
	local idleYaw = math.noise(elapsed * idle.Speed, 7.13) * idle.Degrees

	-- Landing jolt fades out over time.
	local landing = BodycamConfig.Landing
	landingKick = math.max(landingKick - deltaTime * landing.Recovery, 0)
	local landingPitch = -landing.Degrees * landingKick * landingKick

	local recovery = math.exp(-KICK_RECOVERY * deltaTime)
	kickPitch *= recovery
	kickYaw *= recovery

	local pitch = bobPitch + swayPitch + idlePitch + landingPitch + kickPitch
	local yaw = bobYaw + idleYaw + kickYaw
	local roll = bobRoll + swayRoll

	appliedOffset = CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
	camera.CFrame *= appliedOffset
end

local CameraMotion = {}

-- Recoil kick in degrees. permanentFraction (0-1) of it stays; the rest springs back.
function CameraMotion.kick(pitchDegrees: number, yawDegrees: number, permanentFraction: number)
	local keep = math.clamp(permanentFraction, 0, 1)
	kickPitch += pitchDegrees * (1 - keep)
	kickYaw += yawDegrees * (1 - keep)
	pendingPitch += pitchDegrees * keep
	pendingYaw += yawDegrees * keep
end

-- The camera without bodycam shake: where the player is actually looking.
-- Valid from render priority Camera + 2 onward.
-- Narrow or widen the field of view relative to the bodycam default (e.g. when aiming).
function CameraMotion.setFovOffset(degrees: number)
	fovOffset = degrees
end

function CameraMotion.getSteadyCFrame(): CFrame?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	return camera.CFrame * appliedOffset:Inverse()
end

function CameraMotion.start()
	player.CharacterAdded:Connect(onCharacterAdded)
	local character = player.Character
	if character then
		task.spawn(onCharacterAdded, character)
	end

	RunService:BindToRenderStep(REMOVE_STEP, Enum.RenderPriority.Camera.Value - 1, removeLastOffset)
	RunService:BindToRenderStep(APPLY_STEP, Enum.RenderPriority.Camera.Value + 1, applyOffset)
end

return CameraMotion
