--!nonstrict
-- Shows the egg on a carrier's back, the glow and the slowdown. Server-side instances only; no per-player
-- attribute carries the state, so a fake hide (egg part and Highlight removed) looks like a real hide.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CarryPlan = require(Shared.Logic.CarryPlan)
local EggVisual = require(script.Parent.EggVisual)

local EGG_NAME = "BackEgg"
local GLOW_NAME = "CarryGlow"
local BACK_OFFSET = CFrame.new(0, 0.2, 0.9) -- HumanoidRootPart front is -Z, so +Z is the back

local CarryView = {}

-- player -> the untilTime a restore is already scheduled for
local scheduled = {}

local function setEgg(character: Model, root: BasePart, element: string?)
	local existing = character:FindFirstChild(EGG_NAME)
	if element == nil then
		if existing ~= nil then
			existing:Destroy()
		end
		return
	end
	if existing ~= nil then
		if existing.Color == EggVisual.color(element) then
			return
		end
		existing:Destroy()
	end
	local part = EggVisual.makePart(element)
	part.Name = EGG_NAME
	part.CFrame = root.CFrame * BACK_OFFSET
	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = part
	weld.C0 = BACK_OFFSET
	weld.Parent = part
	part.Parent = character
end

local function setGlow(character: Model, on: boolean)
	local existing = character:FindFirstChild(GLOW_NAME)
	if not on then
		if existing ~= nil then
			existing:Destroy()
		end
		return
	end
	if existing ~= nil then
		return
	end
	local glow = Instance.new("Highlight")
	glow.Name = GLOW_NAME
	glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	glow.FillColor = Color3.fromRGB(255, 230, 120)
	glow.FillTransparency = 0.5
	glow.OutlineColor = Color3.fromRGB(255, 255, 255)
	glow.Parent = character
end

function CarryView.refresh(player: Player, world)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character == nil or humanoid == nil or root == nil then
		return -- a respawn calls refresh again once the character is built
	end
	local id = player.UserId
	local egg = world:carried(id)
	local info = nil
	if egg ~= nil then
		info = { glowing = world:isGlowing(id), speedFactor = world:carrySpeedFactor(id), fakeUntil = egg.fakeUntil }
	end
	local plan = CarryPlan.compute(info, os.clock())

	humanoid.WalkSpeed = plan.speed
	setEgg(character, root, if plan.showEgg and egg ~= nil then egg.element else nil)
	setGlow(character, plan.glow)

	-- Bring the egg (and glow) back when the fake window ends.
	if plan.hideUntil ~= nil and scheduled[player] ~= plan.hideUntil then
		local untilTime = plan.hideUntil
		scheduled[player] = untilTime
		task.delay(untilTime - os.clock(), function()
			if scheduled[player] == untilTime then
				scheduled[player] = nil
			end
			if player.Parent ~= nil then
				CarryView.refresh(player, world)
			end
		end)
	end
end

function CarryView.forget(player: Player)
	scheduled[player] = nil
end

return CarryView
