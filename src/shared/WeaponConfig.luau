--!strict
-- Weapon stats and handling. Distances in studs (1 stud = 280 mm), angles in degrees, times in seconds.
-- Read by both server (damage, ammo, validation) and client (hold pose, sway, recoil).

export type WeaponStats = {
	DisplayName: string,
	Damage: number,
	HeadshotMultiplier: number,
	FireInterval: number, -- minimum time between shots (semi-automatic)
	MagazineSize: number,
	ReserveAmmo: number,
	ReloadTime: number,
	Range: number,
	ZeroDistance: number, -- the barrel is angled so shots land at view centre at this distance

	-- Gun geometry, from the model (see tools/models/cash19.py).
	MuzzleOffset: Vector3, -- muzzle position relative to the "Slide" part
	EjectionPortOffset: Vector3, -- where spent casings leave, relative to the "Slide" part
	BoreHeight: number, -- height of the bore above the model origin
	SightHeight: number, -- height of the sight line above the model origin
	SlideTravel: number, -- how far the slide moves back when it cycles
	RightHandOffset: Vector3, -- right hand position relative to the "Grip" part
	LeftHandOffset: Vector3, -- support hand position relative to the "Grip" part

	-- Where the gun's model origin sits relative to the chest camera when aiming forward.
	HoldOffset: Vector3,
	AimDistance: number, -- how far in front of the camera the rear sight sits when aiming down sights
	AimFovReduction: number, -- degrees the field of view narrows while aiming
	AimWalkSpeed: number,
	AimSwayScale: number, -- sway multiplier while aiming
	CheckOffset: Vector3, -- gun pose added while checking the magazine
	CheckAngles: Vector3,
	SprintOffset: Vector3, -- added while sprinting (low ready)
	SprintAngles: Vector3, -- pitch, yaw, roll added while sprinting
	ReloadOffset: Vector3,
	ReloadAngles: Vector3,

	Recoil: {
		CameraPitch: number,
		CameraYawSpread: number,
		PermanentFraction: number, -- share of the camera kick that does not recover
		GunKickBack: number,
		GunKickPitch: number,
		GunKickRollSpread: number,
	},
	Sway: {
		MouseDegreesPerPixel: number,
		MouseMaxDegrees: number,
		BobDistance: number,
		BobRollDegrees: number,
		StrafeRollDegrees: number,
		BreathDistance: number,
		BreathDegrees: number,
		BreathSpeed: number,
	},
	FireSoundId: string, -- empty = no sound yet
}

local Cash19: WeaponStats = {
	DisplayName = "Cash 19",
	Damage = 34,
	HeadshotMultiplier = 2.5,
	FireInterval = 0.13,
	MagazineSize = 15,
	ReserveAmmo = 60,
	ReloadTime = 1.9,
	Range = 400,
	ZeroDistance = 25,

	MuzzleOffset = Vector3.new(0, 0.0071, -0.3375),
	EjectionPortOffset = Vector3.new(0.047, 0.032, 0.104),
	BoreHeight = 0.4107,
	SightHeight = 0.4721,
	SlideTravel = 0.2,
	RightHandOffset = Vector3.new(0.07, 0.02, 0.03),
	LeftHandOffset = Vector3.new(-0.07, -0.05, 0),

	HoldOffset = Vector3.new(0.08, -0.74, -0.86),
	AimDistance = 1.2,
	AimFovReduction = 14,
	AimWalkSpeed = 7,
	AimSwayScale = 0.3,
	CheckOffset = Vector3.new(-0.05, 0.1, 0.22),
	CheckAngles = Vector3.new(25, -20, -55),
	SprintOffset = Vector3.new(0.12, -0.2, 0.3),
	SprintAngles = Vector3.new(-35, 25, 10),
	ReloadOffset = Vector3.new(0.05, -0.12, 0.2),
	ReloadAngles = Vector3.new(15, 10, 35),

	Recoil = {
		CameraPitch = 2.4,
		CameraYawSpread = 0.7,
		PermanentFraction = 0.35,
		GunKickBack = 0.09,
		GunKickPitch = 9,
		GunKickRollSpread = 3,
	},
	Sway = {
		MouseDegreesPerPixel = 0.06,
		MouseMaxDegrees = 6,
		BobDistance = 0.025,
		BobRollDegrees = 1.2,
		StrafeRollDegrees = 0.35,
		BreathDistance = 0.004,
		BreathDegrees = 0.35,
		BreathSpeed = 1.4,
	},
	FireSoundId = "",
}

local WeaponConfig = {
	Weapons = {
		Cash19 = Cash19,
	} :: { [string]: WeaponStats },

	-- Server-side shot validation.
	MaxOriginDistance = 6, -- how far a reported muzzle may be from the shooter's head
	FireIntervalTolerance = 0.75, -- accept shots this fraction of FireInterval apart (latency jitter)
	AimPitchLimit = 80,
}

return WeaponConfig
