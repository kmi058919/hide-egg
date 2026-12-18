--!nonstrict
-- Cloud smoke test. Runs inside a headless server of the published place via the Luau Execution API.
-- Does not assume Main.server ran, and never touches real players: it builds its own EggWorld.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local failures = 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		print("PASS " .. name)
	else
		failures += 1
		print("FAIL " .. name .. (if detail ~= nil then " (" .. tostring(detail) .. ")" else ""))
	end
end

local function need(parent: Instance, name: string): Instance
	local child = parent:WaitForChild(name, 5)
	if child == nil then
		error("missing " .. parent:GetFullName() .. "." .. name .. " (not in the published place?)")
	end
	return child
end

local ok, err = pcall(function()
	local Logic = need(need(ReplicatedStorage, "Shared"), "Logic")
	local Config = require(need(Logic, "Config"))
	local Rules = require(need(Logic, "Rules"))
	local SpotLayout = require(need(Logic, "SpotLayout"))
	local EggWorld = require(need(Logic, "EggWorld"))
	local MapBuilder = require(need(need(ServerScriptService, "Server"), "MapBuilder"))
	check("modules required", true)

	if Workspace:FindFirstChild("Map") == nil then
		print("Map missing, building it")
		MapBuilder.build(SpotLayout)
	end
	local map = Workspace:FindFirstChild("Map")
	check("Map exists", map ~= nil)
	local spotCount = 0
	if map ~= nil then
		for _, d in map:GetDescendants() do
			if d:IsA("Model") and string.sub(d.Name, 1, 5) == "Spot_" then
				spotCount += 1
			end
		end
	end
	check("30 Spot_ models", spotCount == 30, spotCount)

	local fireSpot, otherSpot = nil, nil
	for _, s in SpotLayout.spots do
		if s.element == "fire" and fireSpot == nil then
			fireSpot = s
		elseif otherSpot == nil then
			otherSpot = s
		end
	end
	check("fire spot exists", fireSpot ~= nil)
	if fireSpot == nil then
		return
	end

	local now = 0
	local world = EggWorld.new({
		config = Config,
		rules = Rules,
		spots = SpotLayout.spots,
		nests = SpotLayout.nests,
		clock = function()
			return now
		end,
		rng = function(lo, _hi)
			return lo
		end,
		isStudio = true, -- test thresholds {0, 30, 120, 360, 1080}
	})
	world:addPlayer(1)
	world:addPlayer(2)
	local starter = world:carried(1)
	check("starter egg on back", starter ~= nil and starter.protected)

	-- Player 2 parks their own starter egg elsewhere so their back is free to search.
	check("p2 hides own starter", world:hide(2, otherSpot.id).ok)

	local r = world:hide(1, fireSpot.id)
	check("hide starter", r.ok, r.err)
	now += 61
	local s0 = world:search(2, fireSpot.id)
	check("protected starter not findable", s0.ok and s0.events[1].type == "SearchEmpty", s0.err)

	-- A findable (non-protected) egg for the real find path.
	local g = world:giveEgg(1, "fire", "shop", false)
	check("give shop egg", g.ok, g.err)
	local egg = world:carried(1)
	check("shop egg on back", egg ~= nil)
	if egg == nil then
		return
	end
	local h = world:hide(1, fireSpot.id)
	check("hide shop egg", h.ok, h.err)

	now += 61 -- past the 60 s ping invisibility and the 30 s re-search cooldown
	local before = world:rankOf(egg)
	for _ = 1, 60 do
		world:tick(1)
	end
	check("rank rises", world:rankOf(egg) > before and egg.warmth > 0, egg.warmth)

	local f = world:search(2, fireSpot.id)
	check("player 2 finds egg", f.ok and f.events[1].type == "EggFound", f.err)
	check("finder carries it", world:carried(2) == egg)
end)
if not ok then
	failures += 1
	print("FAIL unexpected error: " .. tostring(err))
end

if failures == 0 then
	print("SMOKE OK")
else
	print("SMOKE FAIL")
	error("smoke failed: " .. failures .. " check(s)")
end
