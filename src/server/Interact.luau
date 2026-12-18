--!nonstrict
-- Turns prompt and remote input into EggWorld calls, and world events into client messages.
-- EggWorld trusts its caller about positions, so every proximity check lives here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Config = require(Shared.Logic.Config)
local Rules = require(Shared.Logic.Rules)
local EventRouter = require(Shared.Logic.EventRouter)
local StateView = require(Shared.Logic.StateView)
local Reach = require(Shared.Logic.Reach)

local MAX_DISTANCE = 12

local Interact = {}

local theWorld = nil
local theMap = nil
-- holds[player][prompt] = { began = clock, ended = clock? }
local holds = {}
local listeners = {}

local ACTIONS = { Search = "search", Hide = "hide", Fake = "fakeHide" }
local PROMPT_ACTION = { Search = "search", Hide = "hide", Fake = "fake" }

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

local function toVec(v: Vector3)
	return { x = v.X, y = v.Y, z = v.Z }
end

-- Distance from the player's root to the nearest point of the part's box (parts are axis-aligned).
local function within(player: Player, part: BasePart?): boolean
	local pos = rootPosition(player)
	if pos == nil or part == nil then
		return false
	end
	local box = { pos = toVec(part.Position), size = toVec(part.Size) }
	return Reach.closestPointDistance(box, toVec(pos)) <= MAX_DISTANCE
end

-- Carry state reaches only the owning client (private State message); nothing about it is replicated to others.
local function refresh(userId: number)
	local player = Players:GetPlayerByUserId(userId)
	if player == nil then
		return
	end
	Net.get("Notify"):FireClient(player, { type = "State", state = StateView.forPlayer(theWorld, userId) })
end

function Interact.sendState(player: Player)
	refresh(player.UserId)
end

local function fail(userId: number, err: string)
	Interact.apply({ ok = false, err = err, events = {} }, userId)
end

-- Send a world result to the right players. A failure goes back to the acting player only.
function Interact.apply(result, actorUserId: number?)
	if result.ok and #result.events == 0 then
		return -- nothing happened (e.g. an idle Heartbeat tick): no messages, refreshes or listeners
	end
	local notify = Net.get("Notify")
	local affected = {}
	local order = {}
	for _, event in result.events do
		local ids = EventRouter.recipients(event)
		if EventRouter.isBroadcast(event) then
			notify:FireAllClients(event)
		else
			for _, id in ids do
				local p = Players:GetPlayerByUserId(id)
				if p ~= nil then
					notify:FireClient(p, event)
				end
			end
		end
		for _, id in ids do
			if not affected[id] then
				affected[id] = true
				table.insert(order, id)
			end
		end
	end
	if not result.ok and actorUserId ~= nil then
		local p = Players:GetPlayerByUserId(actorUserId)
		if p ~= nil then
			notify:FireClient(p, { type = "Error", err = result.err })
		end
	end
	for _, id in order do
		refresh(id)
	end
	for _, fn in listeners do
		fn(result.events, order)
	end
end

-- fn(events, affectedUserIds) runs at the end of every apply, after the affected players' State refresh.
function Interact.onApply(fn)
	table.insert(listeners, fn)
end

-- For changes whose effects reach players the events do not name (e.g. a player leaving).
function Interact.refreshAll()
	for _, p in Players:GetPlayers() do
		refresh(p.UserId)
	end
end

function Interact.forget(player: Player)
	holds[player] = nil
end

-- Spot prompt: runs after the hold has been validated.
local function onSpotValid(prompt: ProximityPrompt, player: Player)
	local userId = player.UserId
	local body = prompt.Parent and prompt.Parent.Parent -- prompt -> PromptPoint attachment -> Body
	local model = body and body.Parent
	local spotId = model and model:GetAttribute("SpotId")
	local method = ACTIONS[prompt.Name]
	if spotId == nil or method == nil or not within(player, body) then
		fail(userId, "too_far")
		return
	end
	if not table.find(theWorld:promptsFor(userId), PROMPT_ACTION[prompt.Name]) then
		fail(userId, "not_available")
		return
	end
	Interact.apply(theWorld[method](theWorld, userId, spotId), userId)
end

-- Records began/ended per player (order independent) and calls onValid(player) only after a long enough hold.
function Interact.hookHold(prompt: ProximityPrompt, onValid: (Player) -> ())
	prompt.PromptButtonHoldBegan:Connect(function(player)
		holds[player] = holds[player] or {}
		holds[player][prompt] = { began = os.clock(), ended = nil }
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		local rec = holds[player] and holds[player][prompt]
		if rec ~= nil then
			rec.ended = os.clock()
		end
	end)
	prompt.Triggered:Connect(function(player)
		local rec = holds[player] and holds[player][prompt]
		if holds[player] then
			holds[player][prompt] = nil
		end
		if rec == nil then
			fail(player.UserId, "hold_too_short")
			return
		end
		local endAt = Rules.holdEnd(rec.began, rec.ended, os.clock())
		if not Rules.holdValid(rec.began, endAt, prompt.HoldDuration, Config.HOLD_TOLERANCE) then
			fail(player.UserId, "hold_too_short")
			return
		end
		onValid(player)
	end)
end

-- Store, take or hatch an egg at the player's own nest. Validates everything the client sent.
local function nestAction(player: Player, action, eggId)
	local userId = player.UserId
	if type(action) ~= "string" or (action ~= "store" and type(eggId) ~= "string") then
		return
	end
	local rec = theWorld.players[userId]
	local nestPart = rec and rec.nestId and theMap.nestParts[rec.nestId]
	if nestPart == nil or not within(player, nestPart) then
		fail(userId, "too_far")
		return
	end
	if action == "store" then
		Interact.apply(theWorld:storeOwn(userId), userId)
	elseif action == "take" then
		Interact.apply(theWorld:takeFromNest(userId, eggId), userId)
	elseif action == "hatch" then
		Interact.apply(theWorld:hatch(userId, eggId), userId)
	else
		fail(userId, "bad_action")
	end
end

function Interact.start(world, map)
	theWorld = world
	theMap = map
	Net.createAll()

	for _, model in map.spotModels do
		for _, child in model:GetDescendants() do
			if child:IsA("ProximityPrompt") then
				Interact.hookHold(child, function(player)
					onSpotValid(child, player)
				end)
			end
		end
	end

	Net.get("Ping").OnServerEvent:Connect(function(player)
		local pos = rootPosition(player)
		if pos == nil then
			return
		end
		Interact.apply(world:ping(player.UserId, { x = pos.X, y = pos.Y, z = pos.Z }), player.UserId)
	end)

	Net.get("NestAction").OnServerEvent:Connect(function(player, data)
		if type(data) ~= "table" then
			return
		end
		nestAction(player, data.action, data.eggId)
	end)

	Net.get("HatchRequest").OnServerEvent:Connect(function(player, eggId)
		nestAction(player, "hatch", eggId)
	end)
	-- The Dash remote is created above and handled by DashService.
end

return Interact
