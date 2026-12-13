--!strict
-- Client-only shot visuals: muzzle flash, tracer, bullet holes and hit puffs.
-- Used for the local player's own shots (instantly) and for other players' shots (from the server).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)

local GunAnimator = require(script.Parent.GunAnimator)

local WeaponEffect = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("WeaponEffect") :: RemoteEvent

local FLASH_TIME = 0.05
local TRACER_TIME = 0.07
local HOLE_LIFETIME = 20
local SMOKE_TIME = 0.6

local effectsFolder: Folder? = nil

local function getFolder(): Folder
	local folder = effectsFolder
	if folder and folder.Parent then
		return folder
	end
	local existing = Workspace:FindFirstChild("LocalEffects")
	if existing and existing:IsA("Folder") then
		effectsFolder = existing
		return existing
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = "LocalEffects"
	newFolder.Parent = Workspace
	effectsFolder = newFolder
	return newFolder
end

-- Effect parts never collide, never get hit by raycasts and never cast shadows.
local function effectPart(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	return part
end

local WeaponEffects = {}

function WeaponEffects.muzzleFlash(muzzle: CFrame)
	local flash = effectPart(
		Vector3.new(0.09, 0.09, 0.16),
		muzzle * CFrame.new(0, 0, -0.07),
		Color3.fromRGB(255, 214, 140),
		Enum.Material.Neon
	)
	flash.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 120)
	light.Range = 10
	light.Brightness = 4
	light.Shadows = true
	light.Parent = flash
	flash.Parent = getFolder()
	Debris:AddItem(flash, FLASH_TIME)

	-- A wisp of smoke that drifts up from the muzzle and fades.
	local smoke = effectPart(
		Vector3.new(0.08, 0.08, 0.08),
		muzzle * CFrame.new(0, 0, -0.05),
		Color3.fromRGB(190, 190, 186),
		Enum.Material.SmoothPlastic
	)
	smoke.Shape = Enum.PartType.Ball
	smoke.Transparency = 0.55
	smoke.Parent = getFolder()
	TweenService:Create(smoke, TweenInfo.new(SMOKE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
		Size = Vector3.new(0.45, 0.45, 0.45),
		CFrame = muzzle * CFrame.new(0, 0.25, -0.2),
	}):Play()
	Debris:AddItem(smoke, SMOKE_TIME)
end

function WeaponEffects.tracer(from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local tracer = effectPart(
		Vector3.new(0.015, 0.015, length),
		CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2),
		Color3.fromRGB(255, 226, 170),
		Enum.Material.Neon
	)
	tracer.Transparency = 0.35
	tracer.Parent = getFolder()
	TweenService:Create(tracer, TweenInfo.new(TRACER_TIME), { Transparency = 1 }):Play()
	Debris:AddItem(tracer, TRACER_TIME)
end

function WeaponEffects.impact(position: Vector3, normal: Vector3, hitCharacter: boolean)
	if normal.Magnitude < 0.5 then
		return
	end
	if hitCharacter then
		local puff = effectPart(
			Vector3.new(0.12, 0.12, 0.12),
			CFrame.new(position),
			Color3.fromRGB(120, 10, 10),
			Enum.Material.SmoothPlastic
		)
		puff.Shape = Enum.PartType.Ball
		puff.Parent = getFolder()
		TweenService:Create(puff, TweenInfo.new(0.15), { Transparency = 1, Size = Vector3.new(0.3, 0.3, 0.3) }):Play()
		Debris:AddItem(puff, 0.15)
		return
	end

	-- Bullet hole: a thin dark disc lying on the surface (cylinders run along their X axis).
	local facing = CFrame.lookAt(position, position + normal) * CFrame.Angles(0, math.rad(90), 0)
	local hole =
		effectPart(Vector3.new(0.01, 0.045, 0.045), facing, Color3.fromRGB(15, 15, 15), Enum.Material.SmoothPlastic)
	hole.Shape = Enum.PartType.Cylinder
	hole.Parent = getFolder()
	Debris:AddItem(hole, HOLE_LIFETIME)

	local spark = effectPart(
		Vector3.new(0.05, 0.05, 0.05),
		CFrame.new(position + normal * 0.05),
		Color3.fromRGB(255, 200, 120),
		Enum.Material.Neon
	)
	spark.Shape = Enum.PartType.Ball
	spark.Parent = getFolder()
	Debris:AddItem(spark, 0.04)
end

function WeaponEffects.playShot(stats: WeaponConfig.WeaponStats, at: Instance)
	if stats.FireSoundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = stats.FireSoundId
	sound.RollOffMaxDistance = 300
	sound.Parent = at
	sound:Play()
	Debris:AddItem(sound, 3)
end

-- Draw another player's shot as reported by the server.
local function onRemoteShot(
	shooter: Player,
	origin: Vector3,
	hitPosition: Vector3,
	hitNormal: Vector3,
	hitSomething: boolean,
	hitCharacter: boolean
)
	if shooter == Players.LocalPlayer then
		return
	end
	local muzzleCFrame = CFrame.lookAt(origin, hitPosition)
	local character = shooter.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local muzzle = tool and tool:FindFirstChild("Muzzle", true)
	if muzzle and muzzle:IsA("Attachment") then
		muzzleCFrame = muzzle.WorldCFrame
	end

	WeaponEffects.muzzleFlash(muzzleCFrame)
	WeaponEffects.tracer(muzzleCFrame.Position, hitPosition)
	if hitSomething then
		WeaponEffects.impact(hitPosition, hitNormal, hitCharacter)
	end
	local weaponId = tool and tool:GetAttribute("WeaponId")
	local stats = type(weaponId) == "string" and WeaponConfig.Weapons[weaponId] or nil
	if stats and tool then
		WeaponEffects.playShot(stats, tool)
		GunAnimator.shot(tool, tool:GetAttribute("Ammo") == 0)
	end
end

function WeaponEffects.start()
	WeaponEffect.OnClientEvent:Connect(onRemoteShot)
end

return WeaponEffects
