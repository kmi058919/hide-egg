--!nonstrict
-- Studio-only chat commands for testing: /egg, /warm, /ping0.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Logic.Config)
local DebugArgs = require(Shared.Logic.DebugArgs)
local Interact = require(script.Parent.Interact)

local DebugCommands = {}

local function addCommand(name: string, alias: string, handler: (Player, string) -> ())
	local command = Instance.new("TextChatCommand")
	command.Name = name
	command.PrimaryAlias = alias
	command.Parent = TextChatService
	command.Triggered:Connect(function(source: TextSource, text: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player ~= nil then
			handler(player, text)
		end
	end)
end

function DebugCommands.start(world)
	if not RunService:IsStudio() then
		return
	end

	addCommand("DebugEgg", "/egg", function(player, text)
		local element = DebugArgs.element(text, Config.ELEMENTS)
		if element == nil then
			Interact.apply({ ok = false, err = "bad_args", events = {} }, player.UserId)
			return
		end
		Interact.apply(world:giveEgg(player.UserId, element, "shop", false), player.UserId)
	end)

	addCommand("DebugWarm", "/warm", function(player, text)
		local seconds = DebugArgs.seconds(text)
		if seconds == nil then
			Interact.apply({ ok = false, err = "bad_args", events = {} }, player.UserId)
			return
		end
		Interact.apply({ ok = true, events = world:tick(seconds) }, player.UserId)
	end)

	addCommand("DebugPing0", "/ping0", function(player)
		local rec = world.players[player.UserId]
		if rec ~= nil then
			rec.lastPing = nil
			rec.lastDash = nil
			rec.lastSearch = {}
			rec.lastFake = nil
		end
	end)
end

return DebugCommands
