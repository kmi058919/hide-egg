--!nonstrict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Logic.Config)
local Rules = require(Shared.Logic.Rules)
local SpotLayout = require(Shared.Logic.SpotLayout)
local EggWorld = require(Shared.Logic.EggWorld)
local Reach = require(Shared.Logic.Reach)

local MapBuilder = require(script.Parent.MapBuilder)
local Interact = require(script.Parent.Interact)
local CarryView = require(script.Parent.CarryView)
local DropView = require(script.Parent.DropView)
local DashService = require(script.Parent.DashService)
local DebugCommands = require(script.Parent.DebugCommands)

local TOUCH_DEBOUNCE = 1
local CLAIM_REACH = 6 -- the server's root must be this close to the pad box to claim (no remote touches)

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
DropView.start(world)
DashService.start(world)
DebugCommands.start(world)

-- Carry visuals follow the world: every apply refreshes the players its events touch.
Interact.onApply(function(_, affected)
	for _, userId in affected do
		local p = Players:GetPlayerByUserId(userId)
		if p ~= nil then
			CarryView.refresh(p, world)
		end
	end
end)

local lastTouch = {}

local nestDefs = {}
for _, n in SpotLayout.nests do
	nestDefs[n.id] = n
end

local function toVec(v: Vector3)
	return { x = v.X, y = v.Y, z = v.Z }
end

-- Characters appear on the floor in front of their pad, facing into the room, never on the pad itself.
local function spawnAtNest(player: Player, character: Model)
	local rec = world.players[player.UserId]
	local nest = rec and rec.nestId and nestDefs[rec.nestId]
	if nest == nil then
		return
	end
	character:WaitForChild("HumanoidRootPart")
	local p = SpotLayout.spawnPoint(nest)
	local at = Vector3.new(p.x, p.y + 4, p.z)
	character:PivotTo(CFrame.lookAt(at, at + Vector3.new(nest.facing.x, 0, nest.facing.z)))
	Interact.sendState(player) -- the client may have connected after the join-time State
end

-- Touching the own pad only claims a carried non-own egg; own eggs are stored with the panel's Store button.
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
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if humanoid == nil or humanoid.Health <= 0 or root == nil then
			return
		end
		-- Touched can be faked from the client: check the server's own view of the root.
		local pad = { pos = toVec(part.Position), size = toVec(part.Size) }
		if Reach.closestPointDistance(pad, toVec(root.Position)) > CLAIM_REACH then
			return
		end
		local now = os.clock()
		if lastTouch[player] ~= nil and now - lastTouch[player] < TOUCH_DEBOUNCE then
			return
		end
		lastTouch[player] = now
		Interact.apply(world:claimCarried(player.UserId), player.UserId)
	end)
end

-- A carrier who dies (or loses the character any other way) drops a non-own egg where they were,
-- so a reset never teleports a stolen egg home. Own eggs stay on the back (EggWorld.dropCarried).
local function dropCarriedFrom(player: Player, character: Model)
	if world.players[player.UserId] == nil then
		return -- already left: removePlayer handled the carried egg
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local pos = root and toVec(root.Position)
	-- No actor: a death is not an error to show. A missing root means no drop part; tick still returns the egg.
	Interact.apply(world:dropCarried(player.UserId, pos))
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid")
	humanoid.Died:Connect(function()
		dropCarriedFrom(player, character)
	end)
	spawnAtNest(player, character)
	-- A respawn builds a new character: put the egg, glow and speed back on it.
	character:WaitForChild("HumanoidRootPart")
	CarryView.refresh(player, world)
end

local function onPlayerAdded(player: Player)
	-- Fallback for a character removed without dying; a second call after Died finds nothing to drop.
	player.CharacterRemoving:Connect(function(character)
		dropCarriedFrom(player, character)
	end)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	Interact.apply(world:addPlayer(player.UserId), player.UserId)
	if player.Character ~= nil then
		onCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	Interact.apply(world:removePlayer(player.UserId), player.UserId)
	Interact.refreshAll()
	for _, other in Players:GetPlayers() do
		CarryView.refresh(other, world)
	end
	Interact.forget(player)
	CarryView.forget(player)
	lastTouch[player] = nil
end)

RunService.Heartbeat:Connect(function(dt)
	Interact.apply({ ok = true, events = world:tick(dt) })
end)
