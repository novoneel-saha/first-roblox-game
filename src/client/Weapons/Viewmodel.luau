--!strict
-- First-person arms: gloved hands on the gun and sleeved forearms running back past the camera.
--
-- They're local parts under the camera, so only this player sees them. Avatar limbs can't be used:
-- they're far too big for a real-scale pistol, and skinned avatar meshes deform when copied. The
-- avatar's real arms are still posed by IK, so other players see the gun held with them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BodycamConfig = require(ReplicatedStorage.Shared.BodycamConfig)

-- Shapes in the grip part's space (+X right, +Y up the grip, -Z toward the muzzle).
local RIGHT_HAND = CFrame.new(0.012, -0.015, 0.03)
local RIGHT_HAND_SIZE = Vector3.new(0.2, 0.3, 0.25)
local RIGHT_THUMB = CFrame.new(-0.075, 0.1, -0.02) * CFrame.Angles(math.rad(-60), 0, 0)
local THUMB_SIZE = Vector3.new(0.07, 0.07, 0.17)
local RIGHT_WRIST = Vector3.new(0.035, -0.13, 0.14)

local LEFT_HAND = CFrame.new(-0.115, -0.04, 0.02) * CFrame.Angles(0, math.rad(-8), math.rad(-6))
local LEFT_HAND_SIZE = Vector3.new(0.12, 0.29, 0.27)
local LEFT_THUMB = CFrame.new(-0.06, 0.13, -0.06) * CFrame.Angles(math.rad(-75), math.rad(-10), 0)
local LEFT_WRIST = Vector3.new(-0.17, -0.15, 0.11)

-- Forearm directions (wrist toward elbow) in camera space: back, down and out to the side.
local RIGHT_FOREARM_DIRECTION = Vector3.new(0.32, -0.42, 0.85).Unit
local LEFT_FOREARM_DIRECTION = Vector3.new(-0.42, -0.42, 0.8).Unit
local FOREARM_LENGTH = 0.95
local FOREARM_THICKNESS = 0.27
local CUFF_LENGTH = 0.08

-- Fresh magazine carried by the support hand during a reload (matches the Cash 19 magazine).
local SPARE_MAGAZINE_SIZE = Vector3.new(0.09, 0.3, 0.16)
local SPARE_MAGAZINE_COLOR = Color3.fromRGB(28, 28, 30)
-- Where the support hand holds a magazine, relative to the magazine.
local HAND_ON_MAGAZINE = CFrame.new(-0.02, -0.2, 0.02) * CFrame.Angles(math.rad(10), 0, math.rad(-8))

export type Viewmodel = {
	folder: Folder,
	parts: { [string]: BasePart },
}

local Viewmodel = {}

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material, folder: Folder): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

function Viewmodel.new(): Viewmodel
	local look = BodycamConfig.Viewmodel
	local folder = Instance.new("Folder")
	folder.Name = "Viewmodel"
	local parts: { [string]: BasePart } = {}

	local function glove(name: string, size: Vector3)
		parts[name] = makePart(name, size, look.GloveColor, look.GloveMaterial, folder)
	end
	local function sleeve(name: string, length: number, thickness: number, color: Color3, material: Enum.Material)
		local part = makePart(name, Vector3.new(length, thickness, thickness), color, material, folder)
		part.Shape = Enum.PartType.Cylinder
		parts[name] = part
	end

	glove("RightHand", RIGHT_HAND_SIZE)
	glove("RightThumb", THUMB_SIZE)
	glove("LeftHand", LEFT_HAND_SIZE)
	glove("LeftThumb", THUMB_SIZE)
	local spare =
		makePart("SpareMagazine", SPARE_MAGAZINE_SIZE, SPARE_MAGAZINE_COLOR, Enum.Material.SmoothPlastic, folder)
	spare.Transparency = 1
	parts.SpareMagazine = spare
	for _, side in { "Right", "Left" } do
		sleeve(`{side}Forearm`, FOREARM_LENGTH, FOREARM_THICKNESS, look.SleeveColor, look.SleeveMaterial)
		sleeve(`{side}Cuff`, CUFF_LENGTH, FOREARM_THICKNESS * 0.82, look.GloveColor, look.GloveMaterial)
	end

	-- Parts under the camera render only for this player.
	folder.Parent = Workspace.CurrentCamera
	return { folder = folder, parts = parts }
end

-- A cylinder's axis is its X axis: point X from `from` to `to`.
local function alongSegment(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.rad(90), 0)
end

local function placeForearm(viewmodel: Viewmodel, side: string, wrist: Vector3, direction: Vector3)
	local elbow = wrist + direction * FOREARM_LENGTH
	viewmodel.parts[`{side}Forearm`].CFrame = alongSegment(wrist + direction * CUFF_LENGTH * 0.5, elbow)
	viewmodel.parts[`{side}Cuff`].CFrame =
		alongSegment(wrist - direction * CUFF_LENGTH * 0.3, wrist + direction * CUFF_LENGTH)
end

-- grip: the gun's grip part CFrame this frame. view: the camera the arms hang from.
-- spareMagazine: if given, the support hand leaves the gun to hold a magazine there (shown only
-- when carryingMagazine is true; otherwise the hand is just on its way to fetch one).
function Viewmodel.update(
	viewmodel: Viewmodel,
	grip: CFrame,
	view: CFrame,
	spareMagazine: CFrame?,
	carryingMagazine: boolean?
)
	local parts = viewmodel.parts
	local rightHand = grip * RIGHT_HAND
	local leftHand = grip * LEFT_HAND
	local leftWrist = grip * LEFT_WRIST
	if spareMagazine then
		leftHand = spareMagazine * HAND_ON_MAGAZINE
		leftWrist = leftHand * (LEFT_HAND:Inverse() * LEFT_WRIST)
		parts.SpareMagazine.CFrame = spareMagazine
		parts.SpareMagazine.Transparency = if carryingMagazine then 0 else 1
	else
		parts.SpareMagazine.Transparency = 1
	end
	parts.RightHand.CFrame = rightHand
	parts.RightThumb.CFrame = rightHand * RIGHT_THUMB
	parts.LeftHand.CFrame = leftHand
	parts.LeftThumb.CFrame = leftHand * LEFT_THUMB

	placeForearm(viewmodel, "Right", grip * RIGHT_WRIST, view:VectorToWorldSpace(RIGHT_FOREARM_DIRECTION))
	placeForearm(viewmodel, "Left", leftWrist, view:VectorToWorldSpace(LEFT_FOREARM_DIRECTION))
end

function Viewmodel.destroy(viewmodel: Viewmodel)
	viewmodel.folder:Destroy()
end

return Viewmodel
