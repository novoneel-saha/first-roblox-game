--!strict
-- Shared math for placing a held weapon relative to a character's chest camera.

local BodycamConfig = require(script.Parent.BodycamConfig)

-- Height of the default camera focus above the HumanoidRootPart (R15).
local CAMERA_HEIGHT = 1.5

local WeaponMath = {}

-- Approximate chest-camera CFrame for a character whose real camera we can't see
-- (other players, or the server).
function WeaponMath.estimateView(rootCFrame: CFrame, pitchDegrees: number): CFrame
	local offset = BodycamConfig.CameraOffset
	return rootCFrame * CFrame.new(0, CAMERA_HEIGHT + offset.Y, offset.Z) * CFrame.Angles(math.rad(pitchDegrees), 0, 0)
end

-- Where the gun's model origin goes for a given view. The gun is angled slightly so that the
-- bore, which sits below (and maybe beside) the camera, crosses the view centre at zeroDistance.
function WeaponMath.gunRoot(view: CFrame, holdOffset: Vector3, boreHeight: number, zeroDistance: number): CFrame
	local boreDrop = -(holdOffset.Y + boreHeight)
	local zeroPitch = math.atan2(boreDrop, zeroDistance)
	local zeroYaw = math.atan2(holdOffset.X, zeroDistance)
	return view * CFrame.new(holdOffset) * CFrame.Angles(0, zeroYaw, 0) * CFrame.Angles(zeroPitch, 0, 0)
end

-- Where the gun's model origin goes when aiming down the sights: sights on the view centre line.
function WeaponMath.aimRoot(view: CFrame, sightHeight: number, aimDistance: number): CFrame
	return view * CFrame.new(0, -sightHeight, -aimDistance)
end

-- Vertical look angle of a CFrame, in degrees (positive = up).
function WeaponMath.pitchOf(cframe: CFrame): number
	return math.deg(math.asin(math.clamp(cframe.LookVector.Y, -1, 1)))
end

return WeaponMath
