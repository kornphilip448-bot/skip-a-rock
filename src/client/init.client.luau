--!strict
-- Client entry point: builds the UI and listens for state from the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hud = require(script.Hud)
local ThrowController = require(script.ThrowController)
local Ui = require(script.Ui)

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local screen = Ui.new("ScreenGui", {
	Name = "SkipARockUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})

Hud.init(screen)
ThrowController.init(screen)

;(Remotes:WaitForChild("State") :: RemoteEvent).OnClientEvent:Connect(function(state)
	Hud.update(state)
end)

;(Remotes:WaitForChild("Notify") :: RemoteEvent).OnClientEvent:Connect(function(text: string, kind: string?)
	Hud.notify(text, kind)
end)

task.delay(2, Hud.notify, "Walk to the dock, hold THROW, then TAP as the rock hits the water! 🪨", "info")
