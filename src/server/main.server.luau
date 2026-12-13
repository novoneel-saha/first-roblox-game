--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Shared.Config)
local WeaponService = require(script.Parent.WeaponService)

WeaponService.start()

print(`[{Config.GameName}] Server started`)

Players.PlayerAdded:Connect(function(player: Player)
	print(`[{Config.GameName}] {player.Name} joined`)
end)
