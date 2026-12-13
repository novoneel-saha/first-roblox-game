--!strict
-- Places held guns in front of characters' chests every frame.
--
-- Each gun hangs off a "GunHold" weld to the torso. Changing that weld's C0 on this client moves
-- the gun on this client only, which is what we want: the local player's gun follows their real
-- camera (see WeaponController), and other players' guns follow the look angle ("AimPitch")
-- they report to the server. The arm IK (set up by the server) then pulls the hands onto the gun.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponMath = require(ReplicatedStorage.Shared.WeaponMath)

local GunAnimator = require(script.Parent.GunAnimator)

local WeaponModels = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Weapons")

local STEP_NAME = "WeaponHoldOthers"
local PITCH_SMOOTHING = 12

local gripModelCache: { [string]: CFrame } = {}
local smoothedPitch: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local smoothedAim: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local wasReloading: { [Tool]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local WeaponHold = {}

function WeaponHold.findEquipped(character: Model): Tool?
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("WeaponId") ~= nil then
			return child
		end
	end
	return nil
end

function WeaponHold.statsFor(tool: Tool): WeaponConfig.WeaponStats?
	local weaponId = tool:GetAttribute("WeaponId")
	if type(weaponId) ~= "string" then
		return nil
	end
	return WeaponConfig.Weapons[weaponId]
end

-- A part's CFrame inside the weapon's model space (the display model in Assets never moves).
function WeaponHold.modelPartCFrame(tool: Tool, partName: string): CFrame?
	local weaponId = tool:GetAttribute("WeaponId")
	if type(weaponId) ~= "string" then
		return nil
	end
	local key = `{weaponId}/{partName}`
	local cached = gripModelCache[key]
	if cached then
		return cached
	end
	local model = WeaponModels:FindFirstChild(weaponId)
	local part = model and model:FindFirstChild(partName)
	if not part or not part:IsA("BasePart") then
		return nil
	end
	gripModelCache[key] = part.CFrame
	return part.CFrame
end

function WeaponHold.gripModelCFrame(tool: Tool): CFrame?
	return WeaponHold.modelPartCFrame(tool, "Grip")
end

function WeaponHold.getHoldWeld(tool: Tool): Weld?
	local grip = tool:FindFirstChild("Grip")
	local hold = grip and grip:FindFirstChild("GunHold")
	if hold and hold:IsA("Weld") then
		return hold
	end
	return nil
end

-- Move the gun so its model origin sits at gunRoot (a world CFrame).
function WeaponHold.placeGun(tool: Tool, gunRoot: CFrame)
	local hold = WeaponHold.getHoldWeld(tool)
	local gripModel = WeaponHold.gripModelCFrame(tool)
	local torso = hold and hold.Part0
	if not hold or not gripModel or not torso then
		return
	end
	hold.C0 = torso.CFrame:Inverse() * gunRoot * gripModel
end

local function updateOthers(deltaTime: number)
	local localPlayer = Players.LocalPlayer
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if player == localPlayer or not character then
			continue
		end
		local tool = WeaponHold.findEquipped(character)
		local root = character:FindFirstChild("HumanoidRootPart")
		local stats = tool and WeaponHold.statsFor(tool)
		if not tool or not stats or not root or not root:IsA("BasePart") then
			continue
		end

		local targetPitch = character:GetAttribute("AimPitch")
		if type(targetPitch) ~= "number" then
			targetPitch = 0
		end
		local current = smoothedPitch[character] or targetPitch
		current += (targetPitch - current) * math.min(deltaTime * PITCH_SMOOTHING, 1)
		smoothedPitch[character] = current

		local aimTarget = if character:GetAttribute("Aiming") == true then 1 else 0
		local aim = smoothedAim[character] or aimTarget
		aim += (aimTarget - aim) * math.min(deltaTime * PITCH_SMOOTHING, 1)
		smoothedAim[character] = aim

		local view = WeaponMath.estimateView(root.CFrame, current)
		local hold = WeaponMath.gunRoot(view, stats.HoldOffset, stats.BoreHeight, stats.ZeroDistance)
		local aimed = WeaponMath.aimRoot(view, stats.SightHeight, stats.AimDistance)
		WeaponHold.placeGun(tool, hold:Lerp(aimed, aim))

		-- Reloads, seen from outside: the old magazine drops, the new one appears when it's done.
		local reloading = tool:GetAttribute("Reloading") == true
		if reloading ~= (wasReloading[tool] == true) then
			wasReloading[tool] = reloading
			if reloading then
				GunAnimator.dropMagazine(tool)
			else
				GunAnimator.setMagazineHidden(tool, false)
				GunAnimator.releaseSlide(tool)
			end
		end
	end
end

function WeaponHold.start()
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, updateOthers)
end

return WeaponHold
