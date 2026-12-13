--!strict
-- The local player's weapon: holds the gun in front of the chest camera with sway, aims down the
-- sights, fires, reloads by hand and lets the player check the magazine.
--
-- Every frame (after the camera and the bodycam shake have been applied):
--   1. start from the *steady* camera (without bodycam shake), so the camera can bob around the
--      gun like real chest-cam footage instead of the gun being glued to the screen;
--   2. blend between the ready hold and the aimed hold, then add sway (mouse lag, footstep bob,
--      strafe tilt, breathing), recoil and poses (sprint, reload, magazine check);
--   3. move the gun there, pose the first-person arms, and run the reload hand animation.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BodycamConfig = require(ReplicatedStorage.Shared.BodycamConfig)
local Spring = require(ReplicatedStorage.Shared.Spring)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponMath = require(ReplicatedStorage.Shared.WeaponMath)

local CameraMotion = require(script.Parent.Parent.Bodycam.CameraMotion)
local Movement = require(script.Parent.Parent.Bodycam.Movement)
local GunAnimator = require(script.Parent.GunAnimator)
local Viewmodel = require(script.Parent.Viewmodel)
local WeaponEffects = require(script.Parent.WeaponEffects)
local WeaponHold = require(script.Parent.WeaponHold)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local WeaponFire = Remotes:WaitForChild("WeaponFire") :: RemoteEvent
local WeaponReload = Remotes:WaitForChild("WeaponReload") :: RemoteEvent
local AimPitch = Remotes:WaitForChild("AimPitch") :: UnreliableRemoteEvent

local STEP_NAME = "WeaponHoldLocal"
local RELOAD_ACTION = "WeaponReload"
local AIM_ACTION = "WeaponAim"
local CHECK_ACTION = "WeaponCheckMagazine"
local AIM_SEND_INTERVAL = 0.1
local CHECK_PULL = 0.11 -- how far the magazine comes out when checking it
local CHECK_LABEL_LINGER = 1.2

-- Reload timeline, as fractions of the weapon's ReloadTime.
local RELOAD = {
	PullEnd = 0.1, -- magazine slides out, then drops
	HandToBeltEnd = 0.35, -- support hand reaches the belt
	HandToGunEnd = 0.62, -- support hand brings the fresh magazine under the grip
	SeatEnd = 0.76, -- magazine pushed home
	SlideRelease = 0.88, -- slide goes forward if it was locked back
}
local MAGAZINE_START_GAP = 0.3 -- studs below the grip where the fresh magazine starts going in
local MAGAZINE_PULL = 0.12
local BELT_POSITION = CFrame.new(-0.5, -1.35, -0.3) * CFrame.Angles(math.rad(-20), 0, math.rad(30)) -- in view space

local player = Players.LocalPlayer

-- Equipped weapon state
local equipped: Tool? = nil
local stats: WeaponConfig.WeaponStats? = nil
local gunParts: { BasePart } = {}
local toolConnections: { RBXScriptConnection } = {}
local lastShotAt = 0
local aimHeld = false
local checkHeld = false
local checkLabelUntil = 0
local reloadStartedAt: number? = nil
local reloadWasEmpty = false
local magazineDropped = false
local slideReleased = false

-- Motion state
local swayRotation = Spring.new(180, 18) -- degrees (pitch, yaw, roll)
local recoilOffset = Spring.new(260, 24) -- studs
local recoilRotation = Spring.new(220, 20) -- degrees
local pose = Spring.new(90, 19) -- X = sprint blend, Y = reload blend, Z = magazine check blend
local aimBlend = Spring.new(160, 24) -- X = aim-down-sights blend
local bobPhase = 0
local elapsed = 0
local lastAimSent = 0
local lastAimPitch = math.huge
local lastAimingSent = false

local ammoLabel: TextLabel? = nil
local viewmodel: Viewmodel.Viewmodel? = nil

local function resetMotion()
	for _, spring in { swayRotation, recoilOffset, recoilRotation, pose, aimBlend } do
		spring.position = Vector3.zero
		spring.velocity = Vector3.zero
		spring.target = Vector3.zero
	end
end

local function smoothstep(t: number, from: number, to: number): number
	local x = math.clamp((t - from) / (to - from), 0, 1)
	return x * x * (3 - 2 * x)
end

local function getAmmoLabel(): TextLabel?
	if ammoLabel and ammoLabel.Parent then
		return ammoLabel
	end
	local hud = player:WaitForChild("PlayerGui"):FindFirstChild("BodycamHud")
	if not hud then
		return nil
	end
	local label = Instance.new("TextLabel")
	label.Name = "Ammo"
	label.AnchorPoint = Vector2.new(1, 1)
	label.Position = UDim2.new(1, -24, 1, -20)
	label.Size = UDim2.fromOffset(360, 22)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Code
	label.TextSize = 18
	label.TextColor3 = Color3.fromRGB(235, 235, 235)
	label.TextStrokeTransparency = 0.5
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.Visible = false
	label.Parent = hud
	ammoLabel = label
	return label
end

-- A rough reading of the magazine, the way you'd judge it by eye and weight.
local function describeMagazine(ammo: number, magazineSize: number): string
	local fraction = ammo / magazineSize
	if ammo <= 0 then
		return "EMPTY"
	elseif fraction >= 0.9 then
		return "FULL"
	elseif fraction >= 0.6 then
		return "MOSTLY FULL"
	elseif fraction >= 0.35 then
		return "ABOUT HALF"
	elseif fraction > 0.15 then
		return "LOW"
	end
	return "ALMOST EMPTY"
end

local function refreshAmmoLabel()
	local label = getAmmoLabel()
	if not label then
		return
	end
	local tool = equipped
	local currentStats = stats
	if not tool or not currentStats then
		label.Visible = false
		return
	end
	local ammo = tool:GetAttribute("Ammo")
	local reserve = tool:GetAttribute("Reserve")
	if type(ammo) ~= "number" or type(reserve) ~= "number" then
		label.Visible = false
		return
	end
	if BodycamConfig.Hud.ShowAmmoCounter then
		local status = if tool:GetAttribute("Reloading") then "RELOADING" else `{ammo} / {reserve}`
		label.Text = `{string.upper(currentStats.DisplayName)}  {status}`
		label.Visible = true
		return
	end
	local spares = math.ceil(reserve / currentStats.MagazineSize)
	label.Text = `MAG {describeMagazine(ammo, currentStats.MagazineSize)}   ·   {spares} SPARE`
	label.Visible = os.clock() < checkLabelUntil
end

local function requestReload()
	local tool = equipped
	local currentStats = stats
	if not tool or not currentStats or tool:GetAttribute("Reloading") then
		return
	end
	local ammo = tool:GetAttribute("Ammo")
	local reserve = tool:GetAttribute("Reserve")
	if type(ammo) ~= "number" or type(reserve) ~= "number" then
		return
	end
	if ammo >= currentStats.MagazineSize or reserve <= 0 then
		return
	end
	WeaponReload:FireServer()
end

local function fire()
	local tool = equipped
	local currentStats = stats
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not tool or not currentStats or not character or not humanoid or humanoid.Health <= 0 then
		return
	end
	if tool:GetAttribute("Reloading") or Movement.isSprinting() or checkHeld then
		return
	end
	local now = os.clock()
	if now - lastShotAt < currentStats.FireInterval then
		return
	end
	local ammo = tool:GetAttribute("Ammo")
	if type(ammo) ~= "number" or ammo <= 0 then
		return -- dry: the slide is locked back, reload with R
	end
	local muzzle = tool:FindFirstChild("Muzzle", true)
	if not muzzle or not muzzle:IsA("Attachment") then
		return
	end
	lastShotAt = now

	local muzzleCFrame = muzzle.WorldCFrame
	local origin = muzzleCFrame.Position
	local direction = muzzleCFrame.LookVector

	-- Local raycast for instant feedback; the server does its own for damage.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(origin, direction * currentStats.Range, params)

	WeaponEffects.muzzleFlash(muzzleCFrame)
	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local hitCharacter = model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
		WeaponEffects.tracer(origin, result.Position)
		WeaponEffects.impact(result.Position, result.Normal, hitCharacter)
	else
		WeaponEffects.tracer(origin, origin + direction * currentStats.Range)
	end
	WeaponEffects.playShot(currentStats, tool)
	GunAnimator.shot(tool, ammo == 1)

	-- Recoil: the camera kicks (partly for good), the gun snaps back and up, then springs home.
	local recoil = currentStats.Recoil
	local yawKick = (math.random() * 2 - 1) * recoil.CameraYawSpread
	CameraMotion.kick(recoil.CameraPitch, yawKick, recoil.PermanentFraction)
	recoilOffset.position += Vector3.new(0, recoil.GunKickBack * 0.15, recoil.GunKickBack)
	recoilRotation.position += Vector3.new(
		recoil.GunKickPitch,
		yawKick,
		(math.random() * 2 - 1) * recoil.GunKickRollSpread
	)

	WeaponFire:FireServer(origin, direction)
end

local function onReloadInput(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		requestReload()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local function onAimInput(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	aimHeld = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
	return Enum.ContextActionResult.Pass
end

local function onCheckInput(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	checkHeld = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
	return Enum.ContextActionResult.Sink
end

-- The server confirmed a reload starting or finishing.
local function onReloadingChanged()
	local tool = equipped
	if not tool then
		return
	end
	if tool:GetAttribute("Reloading") then
		reloadStartedAt = os.clock()
		reloadWasEmpty = tool:GetAttribute("Ammo") == 0
		magazineDropped = false
		slideReleased = false
	else
		reloadStartedAt = nil
		GunAnimator.setMagazineOut(tool, 0)
		GunAnimator.setMagazineHidden(tool, false)
		GunAnimator.releaseSlide(tool)
	end
end

local function onEquip(tool: Tool)
	local character = player.Character
	local newStats = WeaponHold.statsFor(tool)
	if not character or not newStats then
		return
	end
	equipped = tool
	stats = newStats
	resetMotion()
	reloadStartedAt = nil
	aimHeld = false
	checkHeld = false

	-- Attach the gun right away so it never drops while the server's weld replicates.
	local hold = WeaponHold.getHoldWeld(tool)
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")
	if hold and not hold.Part0 and torso and torso:IsA("BasePart") then
		hold.Part0 = torso
	end

	if viewmodel then
		Viewmodel.destroy(viewmodel)
	end
	viewmodel = Viewmodel.new()

	gunParts = {}
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(gunParts, descendant)
		end
	end

	table.insert(toolConnections, tool.Activated:Connect(fire))
	for _, attribute in { "Ammo", "Reserve" } do
		table.insert(toolConnections, tool:GetAttributeChangedSignal(attribute):Connect(refreshAmmoLabel))
	end
	table.insert(
		toolConnections,
		tool:GetAttributeChangedSignal("Reloading"):Connect(function()
			onReloadingChanged()
			refreshAmmoLabel()
		end)
	)
	ContextActionService:BindAction(RELOAD_ACTION, onReloadInput, false, Enum.KeyCode.R, Enum.KeyCode.ButtonX)
	ContextActionService:BindAction(
		AIM_ACTION,
		onAimInput,
		false,
		Enum.UserInputType.MouseButton2,
		Enum.KeyCode.ButtonL2
	)
	ContextActionService:BindAction(CHECK_ACTION, onCheckInput, false, Enum.KeyCode.T, Enum.KeyCode.DPadDown)
	refreshAmmoLabel()
end

local function onUnequip()
	for _, connection in toolConnections do
		connection:Disconnect()
	end
	table.clear(toolConnections)
	ContextActionService:UnbindAction(RELOAD_ACTION)
	ContextActionService:UnbindAction(AIM_ACTION)
	ContextActionService:UnbindAction(CHECK_ACTION)
	if viewmodel then
		Viewmodel.destroy(viewmodel)
		viewmodel = nil
	end
	equipped = nil
	stats = nil
	gunParts = {}
	aimHeld = false
	checkHeld = false
	reloadStartedAt = nil
	CameraMotion.setFovOffset(0)
	Movement.setAimWalkSpeed(nil)
	refreshAmmoLabel()
end

local function swayCFrame(
	deltaTime: number,
	character: Model,
	currentStats: WeaponConfig.WeaponStats,
	tool: Tool,
	aim: number
): CFrame
	local sway = currentStats.Sway
	local swayScale = 1 + (currentStats.AimSwayScale - 1) * aim
	elapsed += deltaTime

	-- Mouse lag: the gun trails behind fast turns, then springs back.
	local delta = UserInputService:GetMouseDelta()
	local limit = sway.MouseMaxDegrees
	local k = sway.MouseDegreesPerPixel
	swayRotation.target = Vector3.new(
		math.clamp(delta.Y * k, -limit, limit),
		math.clamp(delta.X * k, -limit, limit),
		math.clamp(delta.X * k * 0.6, -limit, limit)
	) * swayScale
	local swayAngles = Spring.step(swayRotation, deltaTime)

	-- Footstep bob and strafe tilt, scaled by ground speed.
	local bobPosition = Vector3.zero
	local bobAngles = Vector3.zero
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local moving = 0
	if root and root:IsA("BasePart") and humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
		local velocity = root.AssemblyLinearVelocity
		local groundSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		moving = math.clamp(groundSpeed / BodycamConfig.SprintSpeed, 0, 1)
		bobPhase += deltaTime * groundSpeed * BodycamConfig.Bob.StepsPerStud * math.pi
		local localVelocity = root.CFrame:VectorToObjectSpace(velocity)
		bobPosition = Vector3.new(
			math.cos(bobPhase) * sway.BobDistance * moving,
			-math.abs(math.sin(bobPhase)) * sway.BobDistance * 0.8 * moving,
			0
		) * swayScale
		bobAngles = Vector3.new(
			0,
			0,
			math.sin(bobPhase) * sway.BobRollDegrees * moving
				+ math.clamp(-localVelocity.X * sway.StrafeRollDegrees, -6, 6)
		) * swayScale
	end

	-- Breathing: slow rise and fall when standing still.
	local breathe = math.sin(elapsed * sway.BreathSpeed)
	local stillness = 1 - moving
	local breathPosition = Vector3.new(0, breathe * sway.BreathDistance * stillness, 0) * swayScale
	local breathAngles = Vector3.new(breathe * sway.BreathDegrees * stillness, 0, 0) * swayScale

	-- Pose blends: low ready while sprinting, tilted while reloading, turned in to check the magazine.
	local sprinting = Movement.isSprinting() and moving > 0.2
	pose.target = Vector3.new(
		if sprinting then 1 else 0,
		if tool:GetAttribute("Reloading") then 1 else 0,
		if checkHeld and not tool:GetAttribute("Reloading") then 1 else 0
	)
	local blend = Spring.step(pose, deltaTime)

	local kickPosition = Spring.step(recoilOffset, deltaTime)
	local kickAngles = Spring.step(recoilRotation, deltaTime)

	local position = kickPosition
		+ bobPosition
		+ breathPosition
		+ currentStats.SprintOffset * blend.X
		+ currentStats.ReloadOffset * blend.Y
		+ currentStats.CheckOffset * blend.Z
	local angles = swayAngles
		+ kickAngles
		+ bobAngles
		+ breathAngles
		+ currentStats.SprintAngles * blend.X
		+ currentStats.ReloadAngles * blend.Y
		+ currentStats.CheckAngles * blend.Z

	return CFrame.new(position) * CFrame.Angles(math.rad(angles.X), math.rad(angles.Y), math.rad(angles.Z))
end

-- Run the reload by hand: drop the magazine, fetch a new one from the belt, seat it, release the
-- slide. Returns where the support hand's magazine goes (nil when the hand is on the gun) and
-- whether it's holding the fresh one yet.
local function animateReload(
	tool: Tool,
	currentStats: WeaponConfig.WeaponStats,
	grip: CFrame,
	view: CFrame
): (CFrame?, boolean)
	local startedAt = reloadStartedAt
	local magazineModel = WeaponHold.modelPartCFrame(tool, "Magazine")
	local gripModel = WeaponHold.gripModelCFrame(tool)
	if not startedAt or not magazineModel or not gripModel then
		return nil, false
	end
	local t = (os.clock() - startedAt) / currentStats.ReloadTime

	-- Old magazine: slides out, then falls away.
	if not magazineDropped then
		GunAnimator.setMagazineOut(tool, MAGAZINE_PULL * smoothstep(t, 0, RELOAD.PullEnd))
		if t >= RELOAD.PullEnd then
			magazineDropped = true
			GunAnimator.dropMagazine(tool)
		end
	end

	if reloadWasEmpty and not slideReleased and t >= RELOAD.SlideRelease then
		slideReleased = true
		GunAnimator.releaseSlide(tool)
		recoilRotation.velocity += Vector3.new(-60, 0, 0) -- the gun bucks as the slide slams home
	end

	if t >= RELOAD.SeatEnd then
		GunAnimator.setMagazineOut(tool, 0)
		GunAnimator.setMagazineHidden(tool, false)
		return nil, false
	end
	if t < RELOAD.PullEnd * 0.5 then
		return nil, false
	end

	-- The fresh magazine's seated pose, relative to the grip part.
	local seated = grip * gripModel:ToObjectSpace(magazineModel)
	local belowGrip = grip * CFrame.new(0, -MAGAZINE_START_GAP, 0) * gripModel:ToObjectSpace(magazineModel)
	local belt = view * BELT_POSITION
	if t < RELOAD.HandToBeltEnd then
		-- Hand leaves the gun and goes down to the belt.
		local alpha = smoothstep(t, RELOAD.PullEnd * 0.5, RELOAD.HandToBeltEnd)
		return seated:Lerp(belt, alpha), false
	elseif t < RELOAD.HandToGunEnd then
		return belt:Lerp(belowGrip, smoothstep(t, RELOAD.HandToBeltEnd, RELOAD.HandToGunEnd)), true
	end
	return belowGrip:Lerp(seated, smoothstep(t, RELOAD.HandToGunEnd, RELOAD.SeatEnd)), true
end

local function onRender(deltaTime: number)
	local tool = equipped
	local currentStats = stats
	local character = player.Character
	local view = CameraMotion.getSteadyCFrame()
	if not tool or not currentStats or not character or not view then
		return
	end
	local gripModel = WeaponHold.gripModelCFrame(tool)
	if not gripModel then
		return
	end

	-- Aiming down the sights: not while sprinting, reloading or checking the magazine.
	local reloading = tool:GetAttribute("Reloading") == true
	local aiming = aimHeld and not reloading and not checkHeld
	Movement.setAimWalkSpeed(if aiming then currentStats.AimWalkSpeed else nil)
	aimBlend.target = Vector3.new(if aiming then 1 else 0, 0, 0)
	local aim = math.clamp(Spring.step(aimBlend, deltaTime).X, 0, 1)
	CameraMotion.setFovOffset(-currentStats.AimFovReduction * aim)

	-- Rotate sway around the grip (where the hands are), not the gun's model origin.
	local ready = WeaponMath.gunRoot(view, currentStats.HoldOffset, currentStats.BoreHeight, currentStats.ZeroDistance)
	local aimed = WeaponMath.aimRoot(view, currentStats.SightHeight, currentStats.AimDistance)
	local base = ready:Lerp(aimed, aim)
	local pivot = CFrame.new(gripModel.Position)
	local gunRoot = base * pivot * swayCFrame(deltaTime, character, currentStats, tool, aim) * pivot:Inverse()
	WeaponHold.placeGun(tool, gunRoot)
	local grip = gunRoot * gripModel

	-- Magazine check: pull it partway out while the gun is turned in, and read it.
	if not reloading then
		local checking = checkHeld and pose.position.Z > 0.6
		GunAnimator.setMagazineOut(tool, if checking then CHECK_PULL else 0)
		if checking then
			checkLabelUntil = os.clock() + CHECK_LABEL_LINGER
			refreshAmmoLabel()
		elseif ammoLabel and ammoLabel.Visible and os.clock() >= checkLabelUntil then
			refreshAmmoLabel()
		end
	end

	local spareMagazine: CFrame?, carrying = nil, false
	if reloading then
		spareMagazine, carrying = animateReload(tool, currentStats, grip, view)
	end
	if viewmodel then
		Viewmodel.update(viewmodel, grip, view, spareMagazine, carrying)
	end

	-- The default first-person camera hides the whole character; keep the gun visible.
	for _, part in gunParts do
		part.LocalTransparencyModifier = 0
	end

	-- Tell the server where we're looking so other players see the gun aim up and down.
	local now = os.clock()
	local pitch = WeaponMath.pitchOf(view)
	local changed = math.abs(pitch - lastAimPitch) > 0.5 or aiming ~= lastAimingSent
	if now - lastAimSent >= AIM_SEND_INTERVAL and changed then
		lastAimSent = now
		lastAimPitch = pitch
		lastAimingSent = aiming
		AimPitch:FireServer(pitch, aiming)
	end
end

local function watchCharacter(character: Model)
	onUnequip()
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child:GetAttribute("WeaponId") ~= nil then
			onEquip(child)
		end
	end)
	character.ChildRemoved:Connect(function(child)
		if child == equipped then
			onUnequip()
		end
	end)
	local already = WeaponHold.findEquipped(character)
	if already then
		onEquip(already)
	end
end

local WeaponController = {}

function WeaponController.start()
	player.CharacterAdded:Connect(watchCharacter)
	local character = player.Character
	if character then
		task.spawn(watchCharacter, character)
	end
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 3, onRender)
end

return WeaponController
