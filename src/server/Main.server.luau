--!nonstrict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Logic.Config)
local Rules = require(Shared.Logic.Rules)
local SpotLayout = require(Shared.Logic.SpotLayout)
local EggWorld = require(Shared.Logic.EggWorld)

local MapBuilder = require(script.Parent.MapBuilder)
local Interact = require(script.Parent.Interact)

local TOUCH_DEBOUNCE = 1

local map = MapBuilder.build(SpotLayout)
local rng = Random.new()
local world = EggWorld.new({
	config = Config,
	rules = Rules,
	spots = SpotLayout.spots,
	nests = SpotLayout.nests,
	clock = os.clock,
	rng = function(lo, hi)
		return rng:NextInteger(lo, hi)
	end,
	isStudio = RunService:IsStudio(),
})
Interact.start(world, map)

local lastTouch = {}

local function nestPartOf(player: Player): BasePart?
	local rec = world.players[player.UserId]
	return rec and rec.nestId and map.nestParts[rec.nestId]
end

local function spawnAtNest(player: Player, character: Model)
	local nest = nestPartOf(player)
	if nest == nil then
		return
	end
	character:WaitForChild("HumanoidRootPart")
	character:PivotTo(CFrame.new(nest.Position + Vector3.new(0, 4, 0)))
	Interact.sendState(player) -- the client may have connected after the join-time State
end

for id, part in map.nestParts do
	part.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		if player == nil then
			return
		end
		local rec = world.players[player.UserId]
		if rec == nil or rec.nestId ~= id then
			return
		end
		local now = os.clock()
		if lastTouch[player] ~= nil and now - lastTouch[player] < TOUCH_DEBOUNCE then
			return
		end
		lastTouch[player] = now
		Interact.apply(world:enterNest(player.UserId), player.UserId)
	end)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		spawnAtNest(player, character)
	end)
	Interact.apply(world:addPlayer(player.UserId), player.UserId)
	if player.Character ~= nil then
		spawnAtNest(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	Interact.apply(world:removePlayer(player.UserId), player.UserId)
	Interact.refreshAll()
	Interact.forget(player)
	lastTouch[player] = nil
end)

RunService.Heartbeat:Connect(function(dt)
	Interact.apply({ ok = true, events = world:tick(dt) })
end)
