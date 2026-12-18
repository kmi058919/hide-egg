--!strict
-- Server-only authority for all eggs. Pure logic: no Roblox APIs, no requires; everything is passed in via deps.
-- Hidden eggs exist only here (never as instances).

export type Egg = {
	id: string,
	ownerId: number?,
	originalOwnerId: number?,
	element: string,
	warmth: number,
	origin: "starter" | "shop" | "found" | "shells",
	protected: boolean,
	shellsPaid: boolean,
	state: "hidden" | "back" | "nest" | "dropped",
	spotId: string?,
	carrierId: number?,
	hiddenAt: number?,
	droppedAt: number?,
	droppedBy: number?,
	fakeUntil: number?,
}

export type Event = { [string]: any }
export type Result = { ok: boolean, err: string?, events: { Event } }

export type Deps = {
	config: any,
	rules: any,
	spots: { any },
	nests: { any },
	clock: () -> number,
	rng: (number, number) -> number,
	isStudio: boolean,
}

type PlayerRec = {
	id: number,
	nestId: number?,
	lastSearch: { [string]: number },
	lastFake: number?,
}

local EggWorld = {}
EggWorld.__index = EggWorld

export type World = typeof(setmetatable(
	{} :: {
		deps: Deps,
		thresholds: { number },
		players: { [number]: PlayerRec },
		eggs: { [string]: Egg },
		eggOrder: { Egg },
		spotsById: { [string]: any },
		spotEggs: { [string]: { string } },
		nestOwner: { [number]: number },
		counter: number,
	},
	EggWorld
))

local function ok(events: { Event }?): Result
	return { ok = true, events = events or {} }
end

local function fail(err: string): Result
	return { ok = false, err = err, events = {} }
end

function EggWorld.new(deps: Deps): World
	local self = setmetatable({
		deps = deps,
		thresholds = deps.rules.thresholds(deps.config, deps.isStudio),
		players = {},
		eggs = {},
		eggOrder = {},
		spotsById = {},
		spotEggs = {},
		nestOwner = {},
		counter = 0,
	}, EggWorld)
	for _, s in deps.spots do
		self.spotsById[s.id] = s
		self.spotEggs[s.id] = {}
	end
	return self
end

function EggWorld.rankOf(self: World, egg: Egg): number
	return self.deps.rules.rankIndex(egg.warmth, self.thresholds)
end

function EggWorld.ownedEggs(self: World, playerId: number): { Egg }
	local out = {}
	for _, egg in self.eggOrder do
		if egg.ownerId == playerId then
			table.insert(out, egg)
		end
	end
	return out
end

-- The egg on the player's back (own or someone else's), if any.
function EggWorld.carried(self: World, playerId: number): Egg?
	for _, egg in self.eggOrder do
		if egg.carrierId == playerId and egg.state == "back" then
			return egg
		end
	end
	return nil
end

function EggWorld.promptsFor(self: World, playerId: number): { string }
	local egg = self:carried(playerId)
	if egg == nil then
		return { "search" }
	end
	if egg.ownerId == playerId then
		return { "hide", "fake" }
	end
	return {}
end

-- Own eggs plus a carried non-own egg: what counts against the slot limit.
function EggWorld.slotsUsed(self: World, playerId: number): number
	local n = #self:ownedEggs(playerId)
	local c = self:carried(playerId)
	if c ~= nil and c.ownerId ~= playerId then
		n += 1
	end
	return n
end

function EggWorld.addPlayer(self: World, playerId: number): Result
	if self.players[playerId] ~= nil then
		return ok()
	end
	local rec: PlayerRec = { id = playerId, nestId = nil, lastSearch = {}, lastFake = nil }
	self.players[playerId] = rec
	local events: { Event } = {}

	local lowest: number? = nil
	for _, n in self.deps.nests do
		if self.nestOwner[n.id] == nil and (lowest == nil or n.id < lowest) then
			lowest = n.id
		end
	end
	if lowest ~= nil then
		rec.nestId = lowest
		self.nestOwner[lowest] = playerId
		table.insert(events, { type = "NestAssigned", playerId = playerId, nestId = lowest })
	end

	if #self:ownedEggs(playerId) == 0 then
		local r = self:giveEgg(playerId, "fire", "starter", true)
		for _, e in r.events do
			table.insert(events, e)
		end
	end
	return ok(events)
end

-- New egg owned by the player: on the back if it is free, otherwise safe in the nest.
function EggWorld.giveEgg(
	self: World,
	playerId: number,
	element: string,
	origin: "starter" | "shop" | "found" | "shells",
	isProtected: boolean
): Result
	if self.players[playerId] == nil then
		return fail("unknown_player")
	end
	if #self:ownedEggs(playerId) >= self.deps.config.SLOTS then
		return fail("slots_full")
	end
	self.counter += 1
	local backFree = self:carried(playerId) == nil
	local egg: Egg = {
		id = "e" .. self.counter,
		ownerId = playerId,
		originalOwnerId = playerId,
		element = element,
		warmth = 0,
		origin = origin,
		protected = isProtected,
		shellsPaid = false,
		state = if backFree then "back" else "nest",
		spotId = nil,
		carrierId = if backFree then playerId else nil,
		hiddenAt = nil,
		droppedAt = nil,
		droppedBy = nil,
		fakeUntil = nil,
	}
	self.eggs[egg.id] = egg
	table.insert(self.eggOrder, egg)
	return ok({ { type = "EggGiven", playerId = playerId, eggId = egg.id } })
end

local function removeFromSpot(self: World, egg: Egg)
	local spotId = egg.spotId
	if spotId == nil then
		return
	end
	local list = self.spotEggs[spotId]
	local i = table.find(list, egg.id)
	if i then
		table.remove(list, i)
	end
	egg.spotId = nil
	egg.hiddenAt = nil
end

-- Common checks for hide/fake: returns the own back egg or an error result.
local function ownBackEgg(self: World, playerId: number, spotId: string): (Egg?, Result?)
	if self.players[playerId] == nil then
		return nil, fail("unknown_player")
	end
	if self.spotsById[spotId] == nil then
		return nil, fail("unknown_spot")
	end
	local egg = self:carried(playerId)
	if egg == nil then
		return nil, fail("not_carrying")
	end
	if egg.ownerId ~= playerId then
		return nil, fail("not_own")
	end
	return egg, nil
end

function EggWorld.hide(self: World, playerId: number, spotId: string): Result
	local egg, err = ownBackEgg(self, playerId, spotId)
	if egg == nil then
		return err :: Result
	end
	local spot = self.spotsById[spotId]
	egg.state = "hidden"
	egg.carrierId = nil
	egg.spotId = spotId
	egg.hiddenAt = self.deps.clock()
	egg.fakeUntil = nil
	table.insert(self.spotEggs[spotId], egg.id)
	local rate = self.deps.rules.warmRate(egg.element, spot.element)
	return ok({ { type = "EggHidden", playerId = playerId, eggId = egg.id, spotId = spotId, rate = rate } })
end

function EggWorld.fakeHide(self: World, playerId: number, spotId: string): Result
	local egg, err = ownBackEgg(self, playerId, spotId)
	if egg == nil then
		return err :: Result
	end
	local rec = self.players[playerId]
	local now = self.deps.clock()
	local fake = self.deps.config.FAKE
	if rec.lastFake ~= nil and now - rec.lastFake < fake.cooldown then
		return fail("cooldown")
	end
	rec.lastFake = now
	egg.fakeUntil = now + fake.invisible
	return ok({ { type = "FakeHide", playerId = playerId, eggId = egg.id, untilTime = now + fake.invisible } })
end

function EggWorld.search(self: World, playerId: number, spotId: string): Result
	local rec = self.players[playerId]
	if rec == nil then
		return fail("unknown_player")
	end
	if self.spotsById[spotId] == nil then
		return fail("unknown_spot")
	end
	if self:carried(playerId) ~= nil then
		return fail("carrying")
	end
	local now = self.deps.clock()
	local last = rec.lastSearch[spotId]
	if last ~= nil and now - last < self.deps.config.RESEARCH_COOLDOWN then
		return fail("cooldown")
	end

	local ids = self.spotEggs[spotId]

	-- Own egg first.
	for _, id in ids do
		local egg = self.eggs[id]
		if egg.ownerId == playerId then
			rec.lastSearch[spotId] = now
			removeFromSpot(self, egg)
			egg.state = "back"
			egg.carrierId = playerId
			return ok({ { type = "EggRetrieved", playerId = playerId, eggId = egg.id } })
		end
	end

	-- Otherwise a random non-protected egg.
	local candidates: { Egg } = {}
	for _, id in ids do
		local egg = self.eggs[id]
		if not egg.protected then
			table.insert(candidates, egg)
		end
	end

	if #candidates > 0 then
		if self:slotsUsed(playerId) >= self.deps.config.SLOTS then
			return fail("slots_full")
		end
		rec.lastSearch[spotId] = now
		local egg = candidates[self.deps.rng(1, #candidates)]
		local rank = self:rankOf(egg)
		local shells = 0
		if not egg.shellsPaid then
			shells = self.deps.rules.shellsFor(rank, self.deps.config)
			egg.shellsPaid = true
		end
		local originalOwnerId = egg.originalOwnerId
		removeFromSpot(self, egg)
		egg.ownerId = nil
		egg.state = "back"
		egg.carrierId = playerId
		return ok({
			{
				type = "EggFound",
				finderId = playerId,
				eggId = egg.id,
				originalOwnerId = originalOwnerId,
				rankIndex = rank,
				shells = shells,
			},
		})
	end

	rec.lastSearch[spotId] = now
	local reward = self.deps.config.EMPTY_REWARD
	local coins = 0
	if self.deps.rng(1, 10000) <= reward.coinChance * 10000 then
		coins = self.deps.rng(reward.coinMin, reward.coinMax)
	end
	local shell = self.deps.rng(1, 10000) <= reward.shellChance * 10000
	return ok({ { type = "SearchEmpty", playerId = playerId, coins = coins, shell = shell } })
end

function EggWorld.tick(self: World, dt: number): { Event }
	local events: { Event } = {}
	for _, egg in self.eggOrder do
		if egg.state == "hidden" and egg.spotId ~= nil then
			local spot = self.spotsById[egg.spotId]
			local before = self:rankOf(egg)
			egg.warmth += dt * self.deps.rules.warmRate(egg.element, spot.element)
			local after = self:rankOf(egg)
			if after > before then
				table.insert(events, { type = "RankUp", ownerId = egg.ownerId, eggId = egg.id, rankIndex = after })
			end
		end
	end
	return events
end

return EggWorld
