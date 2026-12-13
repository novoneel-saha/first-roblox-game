--!strict
-- Server side of weapons: builds and gives the gun, attaches it to the character with an
-- arm IK pose, and is the authority on firing, ammo, reloading and damage.
--
-- Clients only *request* shots ("I fired from here, in this direction"). The server checks the
-- request, does its own raycast, applies damage and tells everyone else to draw the effects.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponMath = require(ReplicatedStorage.Shared.WeaponMath)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local WeaponFire = Remotes:WaitForChild("WeaponFire") :: RemoteEvent
local WeaponReload = Remotes:WaitForChild("WeaponReload") :: RemoteEvent
local WeaponEffect = Remotes:WaitForChild("WeaponEffect") :: RemoteEvent
local AimPitch = Remotes:WaitForChild("AimPitch") :: UnreliableRemoteEvent

local WeaponModels = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Weapons")

local DEFAULT_WEAPON = "Cash19"
local ARM_SIDES = { "Right", "Left" }

local lastShotAt: { [Player]: number } = {}

local function statsFor(tool: Tool): WeaponConfig.WeaponStats?
	local weaponId = tool:GetAttribute("WeaponId")
	if type(weaponId) ~= "string" then
		return nil
	end
	return WeaponConfig.Weapons[weaponId]
end

local function getEquippedWeapon(player: Player): (Tool?, Model?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("WeaponId") ~= nil then
			return child, character
		end
	end
	return nil, character
end

local function isFiniteVector(value: Vector3): boolean
	for _, n in { value.X, value.Y, value.Z } do
		if n ~= n or math.abs(n) > 1e6 then
			return false
		end
	end
	return true
end

-- Turn the static display model into a holdable Tool whose parts are welded to the grip.
local MOVING_GROUPS = { "Slide", "Magazine" }

local function buildTool(weaponId: string): Tool
	local stats = WeaponConfig.Weapons[weaponId]
	local source = WeaponModels:FindFirstChild(weaponId) :: Model

	local tool = Instance.new("Tool")
	tool.Name = stats.DisplayName
	tool.ToolTip = stats.DisplayName
	tool.RequiresHandle = false -- we position the gun ourselves (two-handed hold)
	tool.CanBeDropped = false
	tool:SetAttribute("WeaponId", weaponId)
	tool:SetAttribute("Ammo", stats.MagazineSize)
	tool:SetAttribute("Reserve", stats.ReserveAmmo)
	tool:SetAttribute("Reloading", false)

	for _, child in source:GetChildren() do
		child:Clone().Parent = tool
	end

	local grip = tool:FindFirstChild("Grip") :: BasePart
	local slide = tool:FindFirstChild("Slide") :: BasePart

	-- Moving groups: parts tagged "Moves" weld to their group's root part, and each root hangs off
	-- the grip by a Weld whose offset clients animate (slide cycling, magazine dropping out).
	local groupRoots: { [string]: BasePart } = {}
	for _, groupName in MOVING_GROUPS do
		local root = tool:FindFirstChild(groupName) -- each group's root part shares its name
		if root and root:IsA("BasePart") then
			groupRoots[groupName] = root
			local joint = Instance.new("Weld")
			joint.Name = `{groupName}Weld`
			joint.Part0 = grip
			joint.Part1 = root
			joint.C0 = grip.CFrame:ToObjectSpace(root.CFrame)
			joint.Parent = root
		end
	end

	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") then
			local group = descendant:GetAttribute("Moves")
			local anchor = if type(group) == "string" then groupRoots[group] else nil
			if descendant ~= grip and anchor ~= descendant then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = anchor or grip
				weld.Part1 = descendant
				weld.Parent = descendant
			end
			descendant.Anchored = false
			descendant.Massless = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false -- bullets pass through held guns
		end
	end

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = stats.MuzzleOffset
	muzzle.Parent = slide

	local rightTarget = Instance.new("Attachment")
	rightTarget.Name = "RightHandTarget"
	rightTarget.Position = stats.RightHandOffset
	rightTarget.Parent = grip

	local leftTarget = Instance.new("Attachment")
	leftTarget.Name = "LeftHandTarget"
	leftTarget.Position = stats.LeftHandOffset
	leftTarget.Parent = grip

	-- Holds the gun in front of the chest. Part0 is set on equip; clients update C0 every frame.
	local hold = Instance.new("Weld")
	hold.Name = "GunHold"
	hold.Part1 = grip
	hold.Parent = grip

	return tool
end

local function removeArmIk(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	for _, side in ARM_SIDES do
		local ik = humanoid:FindFirstChild(`WeaponIK_{side}`)
		if ik then
			ik:Destroy()
		end
	end
end

local function addArmIk(character: Model, grip: BasePart)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	removeArmIk(character)
	for _, side in ARM_SIDES do
		local upperArm = character:FindFirstChild(`{side}UpperArm`)
		local hand = character:FindFirstChild(`{side}Hand`)
		local target = grip:FindFirstChild(`{side}HandTarget`)
		if upperArm and hand and target then
			local ik = Instance.new("IKControl")
			ik.Name = `WeaponIK_{side}`
			ik.Type = Enum.IKControlType.Position
			ik.ChainRoot = upperArm
			ik.EndEffector = hand
			ik.Target = target
			ik.Parent = humanoid
		end
	end
end

local function onEquipped(tool: Tool)
	local character = tool.Parent
	if not character or not character:IsA("Model") then
		return
	end
	local stats = statsFor(tool)
	local grip = tool:FindFirstChild("Grip") :: BasePart?
	local hold = grip and grip:FindFirstChild("GunHold") :: Weld?
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")) :: BasePart?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local weaponId = tool:GetAttribute("WeaponId")
	if not (stats and grip and hold and torso and root and type(weaponId) == "string") then
		return
	end

	-- A sensible starting pose (looking straight ahead); clients refine it every frame.
	local source = WeaponModels:FindFirstChild(weaponId) :: Model
	local gripModelCFrame = (source:FindFirstChild("Grip") :: BasePart).CFrame
	local view = WeaponMath.estimateView(root.CFrame, 0)
	local gunRoot = WeaponMath.gunRoot(view, stats.HoldOffset, stats.BoreHeight, stats.ZeroDistance)
	hold.Part0 = torso
	hold.C0 = torso.CFrame:Inverse() * gunRoot * gripModelCFrame
	hold.C1 = CFrame.identity

	addArmIk(character, grip)
end

local function onUnequipped(tool: Tool)
	local grip = tool:FindFirstChild("Grip")
	local hold = grip and grip:FindFirstChild("GunHold") :: Weld?
	if hold then
		hold.Part0 = nil
	end
	-- The tool has already moved to the Backpack; clean IK off the character it left.
	local backpack = tool.Parent
	local player = backpack and backpack.Parent
	if player and player:IsA("Player") and player.Character then
		removeArmIk(player.Character)
	end
end

local function createConnectedTool(weaponId: string): Tool
	local tool = buildTool(weaponId)
	tool.Equipped:Connect(function()
		onEquipped(tool)
	end)
	tool.Unequipped:Connect(function()
		onUnequipped(tool)
	end)
	return tool
end

local function giveWeapon(player: Player)
	local backpack = player:WaitForChild("Backpack")
	createConnectedTool(DEFAULT_WEAPON).Parent = backpack
end

local function onFire(player: Player, origin: unknown, direction: unknown)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	if not isFiniteVector(origin) or not isFiniteVector(direction) then
		return
	end
	local length = direction.Magnitude
	if length < 0.9 or length > 1.1 then
		return
	end
	direction = direction.Unit

	local tool, character = getEquippedWeapon(player)
	if not tool or not character then
		return
	end
	local stats = statsFor(tool)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head") :: BasePart?
	if not stats or not humanoid or humanoid.Health <= 0 or not head then
		return
	end
	if tool:GetAttribute("Reloading") then
		return
	end

	local now = os.clock()
	local last = lastShotAt[player]
	if last and now - last < stats.FireInterval * WeaponConfig.FireIntervalTolerance then
		return
	end

	local ammo = tool:GetAttribute("Ammo")
	if type(ammo) ~= "number" or ammo <= 0 then
		return
	end

	-- The muzzle must be near the shooter; otherwise the client is lying about where it fired from.
	if (origin - head.Position).Magnitude > WeaponConfig.MaxOriginDistance then
		return
	end

	lastShotAt[player] = now
	tool:SetAttribute("Ammo", ammo - 1)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(origin, direction * stats.Range, params)

	local hitPosition = origin + direction * stats.Range
	local hitNormal = Vector3.zero
	local hitCharacter = false
	if result then
		hitPosition = result.Position
		hitNormal = result.Normal
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local victim = model and model:FindFirstChildOfClass("Humanoid")
		if victim and victim.Health > 0 then
			hitCharacter = true
			local damage = stats.Damage
			if result.Instance.Name == "Head" then
				damage *= stats.HeadshotMultiplier
			end
			victim:TakeDamage(damage)
		end
	end

	for _, other in Players:GetPlayers() do
		if other ~= player then
			WeaponEffect:FireClient(other, player, origin, hitPosition, hitNormal, result ~= nil, hitCharacter)
		end
	end
end

local function onReload(player: Player)
	local tool = getEquippedWeapon(player)
	if not tool then
		return
	end
	local stats = statsFor(tool)
	local ammo = tool:GetAttribute("Ammo")
	local reserve = tool:GetAttribute("Reserve")
	if not stats or type(ammo) ~= "number" or type(reserve) ~= "number" then
		return
	end
	if tool:GetAttribute("Reloading") or ammo >= stats.MagazineSize or reserve <= 0 then
		return
	end

	tool:SetAttribute("Reloading", true)
	task.delay(stats.ReloadTime, function()
		if not tool.Parent then
			return
		end
		local currentAmmo = tool:GetAttribute("Ammo") :: number
		local currentReserve = tool:GetAttribute("Reserve") :: number
		local loaded = math.min(stats.MagazineSize - currentAmmo, currentReserve)
		tool:SetAttribute("Ammo", currentAmmo + loaded)
		tool:SetAttribute("Reserve", currentReserve - loaded)
		tool:SetAttribute("Reloading", false)
	end)
end

local function onAimPitch(player: Player, pitch: unknown, aiming: unknown)
	if type(pitch) ~= "number" or pitch ~= pitch or type(aiming) ~= "boolean" then
		return
	end
	local character = player.Character
	if character then
		local limit = WeaponConfig.AimPitchLimit
		character:SetAttribute("AimPitch", math.round(math.clamp(pitch, -limit, limit) * 10) / 10)
		character:SetAttribute("Aiming", aiming)
	end
end

local WeaponService = {}

-- Arm a non-player character (an AI enemy or a test dummy) and have it hold the weapon.
function WeaponService.equipNpc(character: Model, weaponId: string?): Tool?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	local tool = createConnectedTool(weaponId or DEFAULT_WEAPON)
	tool.Parent = character
	humanoid:EquipTool(tool)
	return tool
end

function WeaponService.start()
	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function()
			giveWeapon(player)
		end)
		if player.Character then
			giveWeapon(player)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastShotAt[player] = nil
	end)

	WeaponFire.OnServerEvent:Connect(onFire)
	WeaponReload.OnServerEvent:Connect(onReload)
	AimPitch.OnServerEvent:Connect(onAimPitch)
end

return WeaponService
