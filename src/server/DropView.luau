--!nonstrict
-- Dropped eggs: a visible egg part with a hold-to-pick-up prompt, removed when the egg leaves the ground.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Logic.Config)
local EggVisual = require(script.Parent.EggVisual)
local Interact = require(script.Parent.Interact)

local PICK_RANGE = 12
local GONE = { EggPicked = true, EggRecovered = true, EggReturned = true, EggRemoved = true }

local DropView = {}

function DropView.start(world)
	local folder = Instance.new("Folder")
	folder.Name = "DroppedEggs"
	folder.Parent = workspace
	local parts = {} -- eggId -> Part

	local function remove(eggId: string)
		local part = parts[eggId]
		if part ~= nil then
			parts[eggId] = nil
			part:Destroy()
		end
	end

	local function spawnEgg(eggId: string, element: string, pos)
		remove(eggId)
		local part = EggVisual.makePart(element)
		part.Name = "DroppedEgg"
		part.Anchored = true
		part.Position = Vector3.new(pos.x, pos.y, pos.z)

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PickUp"
		prompt.ActionText = "Pick up"
		prompt.ObjectText = "Egg"
		prompt.HoldDuration = Config.DROP.pickHold
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 10
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.Parent = part

		Interact.hookHold(prompt, function(player)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root == nil or parts[eggId] ~= part or (root.Position - part.Position).Magnitude > PICK_RANGE then
				Interact.apply({ ok = false, err = "too_far", events = {} }, player.UserId)
				return
			end
			Interact.apply(world:pickUp(player.UserId, eggId), player.UserId)
		end)

		parts[eggId] = part
		part.Parent = folder
	end

	Interact.onApply(function(events)
		for _, event in events do
			if event.type == "EggDropped" and event.pos ~= nil then
				local egg = world.eggs[event.eggId]
				local element = event.element or (egg and egg.element)
				if element ~= nil then
					spawnEgg(event.eggId, element, event.pos)
				end
			elseif GONE[event.type] and event.eggId ~= nil then
				remove(event.eggId)
			end
		end
	end)
end

return DropView
