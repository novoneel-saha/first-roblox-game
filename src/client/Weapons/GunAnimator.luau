--!strict
-- Moving gun parts, animated locally on every client: the slide cycling when a shot is fired (and
-- locking back on an empty magazine), spent casings flying out, and the magazine dropping out and
-- going back in during a reload.
--
-- The server builds each gun with a "SlideWeld" and a "MagazineWeld" holding those groups to the
-- grip (see WeaponService). Changing a weld's C0 on a client moves the part on that client only.

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(game:GetService("ReplicatedStorage").Shared.WeaponConfig)

local STEP_NAME = "GunAnimator"
local CYCLE_TIME = 0.075 -- slide back and forward again
local CASING_SIZE = Vector3.new(0.036, 0.036, 0.068) -- 9x19 mm brass
local CASING_COLOR = Color3.fromRGB(196, 156, 82)
local CASING_LIFETIME = 4
local DROPPED_MAG_LIFETIME = 8

type GunState = {
	tool: Tool,
	slideWeld: Weld?,
	slideBase: CFrame,
	magazineWeld: Weld?,
	magazineBase: CFrame,
	magazineParts: { BasePart },
	shotAt: number,
	slideLocked: boolean,
	magazineOut: number, -- studs the magazine is pulled down the grip
	magazineHidden: boolean,
}

local states: { [Tool]: GunState } = setmetatable({}, { __mode = "k" }) :: any

local GunAnimator = {}

local function getLocalEffectsFolder(): Folder
	local folder = Workspace:FindFirstChild("LocalEffects")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "LocalEffects"
	created.Parent = Workspace
	return created
end

local function getState(tool: Tool): GunState?
	local existing = states[tool]
	if existing then
		return existing
	end
	local slide = tool:FindFirstChild("Slide")
	local magazine = tool:FindFirstChild("Magazine")
	local slideWeld = slide and slide:FindFirstChild("SlideWeld")
	local magazineWeld = magazine and magazine:FindFirstChild("MagazineWeld")
	if not slideWeld or not slideWeld:IsA("Weld") then
		return nil -- not replicated yet
	end
	local magazineParts: { BasePart } = {}
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute("Moves") == "Magazine" then
			table.insert(magazineParts, descendant)
		end
	end
	local state: GunState = {
		tool = tool,
		slideWeld = slideWeld,
		slideBase = slideWeld.C0,
		magazineWeld = if magazineWeld and magazineWeld:IsA("Weld") then magazineWeld else nil,
		magazineBase = if magazineWeld and magazineWeld:IsA("Weld") then magazineWeld.C0 else CFrame.identity,
		magazineParts = magazineParts,
		shotAt = -math.huge,
		slideLocked = false,
		magazineOut = 0,
		magazineHidden = false,
	}
	states[tool] = state
	return state
end

local function statsOf(tool: Tool): WeaponConfig.WeaponStats?
	local weaponId = tool:GetAttribute("WeaponId")
	return if type(weaponId) == "string" then WeaponConfig.Weapons[weaponId] else nil
end

local function ejectCasing(tool: Tool, stats: WeaponConfig.WeaponStats)
	local slide = tool:FindFirstChild("Slide")
	if not slide or not slide:IsA("BasePart") then
		return
	end
	local port = slide.CFrame * CFrame.new(stats.EjectionPortOffset)
	local casing = Instance.new("Part")
	casing.Name = "Casing"
	casing.Shape = Enum.PartType.Cylinder
	casing.Size = Vector3.new(CASING_SIZE.Z, CASING_SIZE.X, CASING_SIZE.Y)
	casing.Color = CASING_COLOR
	casing.Material = Enum.Material.Metal
	casing.CanQuery = false
	casing.CanTouch = false
	casing.CastShadow = false
	casing.CFrame = port * CFrame.Angles(0, math.rad(90), 0)
	casing.CustomPhysicalProperties = PhysicalProperties.new(2, 0.4, 0.35)
	casing.Parent = getLocalEffectsFolder()
	-- Up and to the right, a little backwards, with some spin and scatter.
	local right, up, back = slide.CFrame.RightVector, slide.CFrame.UpVector, -slide.CFrame.LookVector
	local carried = slide.AssemblyLinearVelocity
	casing.AssemblyLinearVelocity = carried
		+ right * (9 + math.random() * 4)
		+ up * (7 + math.random() * 4)
		+ back * (math.random() * 3)
	casing.AssemblyAngularVelocity = Vector3.new(math.random() * 30 - 15, math.random() * 40 - 20, 30)
	Debris:AddItem(casing, CASING_LIFETIME)
end

-- A shot was fired: cycle the slide (or lock it back if that was the last round) and eject a casing.
function GunAnimator.shot(tool: Tool, lastRound: boolean)
	local state = getState(tool)
	local stats = statsOf(tool)
	if not state or not stats then
		return
	end
	state.shotAt = os.clock()
	state.slideLocked = lastRound
	ejectCasing(tool, stats)
end

function GunAnimator.isSlideLocked(tool: Tool): boolean
	local state = getState(tool)
	return state ~= nil and state.slideLocked
end

-- Send the slide home (slide release or racking it after a reload).
function GunAnimator.releaseSlide(tool: Tool)
	local state = getState(tool)
	if state then
		state.slideLocked = false
		state.shotAt = -math.huge
	end
end

-- Pull the magazine this far down out of the grip (0 = seated).
function GunAnimator.setMagazineOut(tool: Tool, distance: number)
	local state = getState(tool)
	if state then
		state.magazineOut = distance
	end
end

function GunAnimator.setMagazineHidden(tool: Tool, hidden: boolean)
	local state = getState(tool)
	if state then
		state.magazineHidden = hidden
	end
end

-- Drop a copy of the magazine that falls to the floor, and hide the real one.
function GunAnimator.dropMagazine(tool: Tool)
	local state = getState(tool)
	if not state or state.magazineHidden or #state.magazineParts == 0 then
		return
	end
	local model = Instance.new("Model")
	model.Name = "DroppedMagazine"
	local root: BasePart? = nil
	for _, part in state.magazineParts do
		local wasArchivable = part.Archivable
		part.Archivable = true
		local copy = part:Clone()
		part.Archivable = wasArchivable
		copy:ClearAllChildren()
		copy.Anchored = false
		copy.Massless = false
		copy.CanCollide = true
		copy.CanQuery = false
		copy.CanTouch = false
		copy.LocalTransparencyModifier = 0
		copy.Parent = model
		if root then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = root
			weld.Part1 = copy
			weld.Parent = copy
		else
			root = copy
		end
	end
	model.Parent = getLocalEffectsFolder()
	if root then
		local first = state.magazineParts[1]
		root.AssemblyLinearVelocity = first.AssemblyLinearVelocity - first.CFrame.UpVector * 4
		root.AssemblyAngularVelocity = Vector3.new(math.random() * 4 - 2, 0, math.random() * 4 - 2)
	end
	Debris:AddItem(model, DROPPED_MAG_LIFETIME)
	state.magazineHidden = true
	state.magazineOut = 0
end

local function update()
	local now = os.clock()
	for tool, state in states do
		if not tool.Parent then
			continue
		end
		local stats = statsOf(tool)
		local slideWeld = state.slideWeld
		if stats and slideWeld then
			-- Snap back fast, return a bit slower; stay back while locked.
			local t = (now - state.shotAt) / CYCLE_TIME
			local back = 0
			if state.slideLocked and t >= 0.35 then
				back = 1
			elseif t < 0.35 then
				back = t / 0.35
			elseif t < 1 then
				back = 1 - (t - 0.35) / 0.65
			end
			slideWeld.C0 = state.slideBase * CFrame.new(0, 0, stats.SlideTravel * back)
		end
		local magazineWeld = state.magazineWeld
		if magazineWeld then
			-- The magazine slides along the grip, which is the grip part's own Y axis.
			magazineWeld.C0 = CFrame.new(0, -state.magazineOut, 0) * state.magazineBase
		end
		local hiddenModifier = if state.magazineHidden then 1 else 0
		for _, part in state.magazineParts do
			if state.magazineHidden or part.LocalTransparencyModifier >= 1 then
				part.LocalTransparencyModifier = hiddenModifier
			end
		end
	end
end

function GunAnimator.start()
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 4, update)
end

return GunAnimator
