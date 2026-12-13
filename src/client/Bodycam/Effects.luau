--!strict
-- Bodycam color grading: muted colors, harsh highlights, slightly soft image.
-- Post-processing effects parented to the Camera only render for this player.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BodycamConfig = require(ReplicatedStorage.Shared.BodycamConfig)

local MARKER_NAME = "BodycamColor"

local function attachTo(camera: Camera)
	if camera:FindFirstChild(MARKER_NAME) then
		return
	end
	local settings = BodycamConfig.Effects

	local color = Instance.new("ColorCorrectionEffect")
	color.Name = MARKER_NAME
	color.Saturation = settings.Saturation
	color.Contrast = settings.Contrast
	color.Brightness = settings.Brightness
	color.TintColor = settings.Tint
	color.Parent = camera

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "BodycamBloom"
	bloom.Intensity = settings.BloomIntensity
	bloom.Size = settings.BloomSize
	bloom.Threshold = settings.BloomThreshold
	bloom.Parent = camera

	local blur = Instance.new("BlurEffect")
	blur.Name = "BodycamBlur"
	blur.Size = settings.BlurSize
	blur.Parent = camera
end

local Effects = {}

function Effects.start()
	local camera = workspace.CurrentCamera
	if camera then
		attachTo(camera)
	end
	-- The camera object can be replaced (rare, but it happens); re-apply if so.
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local newCamera = workspace.CurrentCamera
		if newCamera then
			attachTo(newCamera)
		end
	end)
end

return Effects
