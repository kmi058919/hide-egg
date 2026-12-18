--!nonstrict
-- Client entry: one Notify connection feeds the HUD, the context prompts and the nest panel.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Hud = require(script.Parent.Hud)
local PromptView = require(script.Parent.PromptView)

local hud = Hud.start()
local prompts = PromptView.start()

Net.get("Notify").OnClientEvent:Connect(function(data)
	if type(data) ~= "table" then
		return
	end
	if data.type == "State" then
		hud.setState(data.state)
		prompts.setState(data.state)
	else
		hud.onEvent(data)
	end
end)

print("[HideAnEgg] client up")
