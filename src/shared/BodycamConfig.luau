--!strict
-- Tunable numbers for the bodycam look and feel.
-- Angles are in degrees, distances in studs, speeds in studs per second.

local BodycamConfig = table.freeze({
	-- Wide lens. Roblox allows 1-120.
	FieldOfView = 95,

	-- Chest-mounted camera: lower than the eyes and slightly forward.
	-- Applied as Humanoid.CameraOffset (character space, -Z is forward).
	CameraOffset = Vector3.new(0, -0.6, -0.4),

	WalkSpeed = 10,
	SprintSpeed = 17,

	-- Footstep bob. Scales with how fast the player moves.
	Bob = table.freeze({
		StepsPerStud = 0.25, -- footsteps per stud travelled
		PitchDegrees = 0.9, -- dip on every step
		RollDegrees = 0.7, -- side-to-side tilt
		YawDegrees = 0.35,
	}),

	-- Camera lags slightly behind fast mouse turns, like a camera strapped to a body.
	Sway = table.freeze({
		DegreesPerPixel = 0.04,
		MaxDegrees = 3,
		Smoothing = 10, -- higher = snappier
	}),

	-- Slow handheld drift while standing still.
	Idle = table.freeze({
		Speed = 0.35,
		Degrees = 0.6,
	}),

	-- Downward jolt when landing from a jump or fall.
	Landing = table.freeze({
		Degrees = 3,
		Recovery = 4, -- how fast the jolt fades (per second)
	}),

	-- Post-processing applied to the local camera only.
	Effects = table.freeze({
		Saturation = -0.2,
		Contrast = 0.15,
		Brightness = 0.02,
		Tint = Color3.fromRGB(232, 240, 255),
		BloomIntensity = 0.6,
		BloomSize = 30,
		BloomThreshold = 0.85,
		BlurSize = 1.5,
		VignetteOpacity = 0.55, -- 0 = no vignette, 1 = solid black edges
	}),

	-- First-person arms shown while holding a weapon (a uniform sleeve and gloves).
	Viewmodel = table.freeze({
		SleeveColor = Color3.fromRGB(38, 44, 56),
		SleeveMaterial = Enum.Material.Fabric,
		GloveColor = Color3.fromRGB(24, 24, 26),
		GloveMaterial = Enum.Material.SmoothPlastic,
	}),

	Hud = table.freeze({
		DeviceId = "CAM-07",
		BlinkSeconds = 0.6,
		-- No live ammo counter: players hold the check key to look at the magazine instead.
		ShowAmmoCounter = false,
	}),
})

return BodycamConfig
