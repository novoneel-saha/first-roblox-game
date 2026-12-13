--!strict
-- Client entry point: starts the bodycam systems for the local player.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Shared.Config)

local Bodycam = script.Parent.Bodycam
local CameraMotion = require(Bodycam.CameraMotion)
local Effects = require(Bodycam.Effects)
local Hud = require(Bodycam.Hud)
local Movement = require(Bodycam.Movement)

Effects.start()
CameraMotion.start()
Movement.start()
Hud.start()

print(`[{Config.GameName}] Bodycam client started for {Players.LocalPlayer.Name}`)
