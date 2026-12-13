--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Shared.Config)

print(`[{Config.GameName}] Server started`)

Players.PlayerAdded:Connect(function(player: Player)
	print(`[{Config.GameName}] {player.Name} joined`)
end)
