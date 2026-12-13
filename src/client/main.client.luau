--!strict
-- Client entry point: starts the bodycam and weapon systems for the local player.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Shared.Config)

local Bodycam = script.Parent.Bodycam
local CameraMotion = require(Bodycam.CameraMotion)
local Effects = require(Bodycam.Effects)
local Hud = require(Bodycam.Hud)
local Movement = require(Bodycam.Movement)

local Weapons = script.Parent.Weapons
local GunAnimator = require(Weapons.GunAnimator)
local WeaponController = require(Weapons.WeaponController)
local WeaponEffects = require(Weapons.WeaponEffects)
local WeaponHold = require(Weapons.WeaponHold)

Effects.start()
CameraMotion.start()
Movement.start()
Hud.start()

GunAnimator.start()
WeaponEffects.start()
WeaponHold.start()
WeaponController.start()

print(`[{Config.GameName}] Bodycam client started for {Players.LocalPlayer.Name}`)
