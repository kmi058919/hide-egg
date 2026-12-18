--!strict
-- Server-only authority for all eggs. Pure logic: no Roblox APIs, no requires; everything is passed in via deps.
-- Hidden eggs exist only here (never as instances).

export type Vec3 = { x: number, y: number, z: number }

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
	dropPos: Vec3?,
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
	lastPing: number?,
	lastDash: number?,
	immuneUntil: number?,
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
	local rec: PlayerRec = { id = playerId, nestId = nil, lastSearch = {}, lastFake = nil, lastPing = nil, lastDash = nil, immuneUntil = nil }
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
	if self:slotsUsed(playerId) >= self.deps.config.SLOTS then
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
		dropPos = nil,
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

-- The only way an egg leaves the world: keeps eggs, eggOrder and spotEggs consistent.
-- Carrier/owner references live on the egg itself, so they vanish with it.
local function removeEgg(self: World, egg: Egg)
	removeFromSpot(self, egg)
	self.eggs[egg.id] = nil
	local i = table.find(self.eggOrder, egg)
	if i then
		table.remove(self.eggOrder, i)
	end
end

-- Send an unowned (found/dropped) egg back to its original owner's nest, or remove it.
-- The owner must be present and have a free slot.
local function returnOrRemove(self: World, egg: Egg): Event
	local ownerId = egg.originalOwnerId
	if ownerId ~= nil and self.players[ownerId] ~= nil and self:slotsUsed(ownerId) < self.deps.config.SLOTS then
		egg.ownerId = ownerId
		egg.state = "nest"
		egg.carrierId = nil
		egg.droppedAt = nil
		egg.droppedBy = nil
		egg.dropPos = nil
		return { type = "EggReturned", eggId = egg.id, ownerId = ownerId }
	end
	removeEgg(self, egg)
	return { type = "EggRemoved", eggId = egg.id }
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
	local now = self.deps.clock()
	local timeout = self.deps.config.DROP.timeout
	local expired: { Egg } = {}
	for _, egg in self.eggOrder do
		if egg.state == "dropped" and egg.droppedAt ~= nil and now - egg.droppedAt >= timeout then
			table.insert(expired, egg)
		end
	end
	for _, egg in expired do
		table.insert(events, returnOrRemove(self, egg))
	end
	return events
end

function EggWorld.ping(self: World, playerId: number, pos: Vec3): Result
	local rec = self.players[playerId]
	if rec == nil then
		return fail("unknown_player")
	end
	local now = self.deps.clock()
	local cfg = self.deps.config
	if rec.lastPing ~= nil and now - rec.lastPing < cfg.PING.cooldown then
		return fail("cooldown")
	end
	rec.lastPing = now
	local best: number? = nil
	for _, egg in self.eggOrder do
		if
			egg.state == "hidden"
			and egg.spotId ~= nil
			and egg.ownerId ~= playerId
			and not egg.protected
			and egg.hiddenAt ~= nil
			and egg.hiddenAt <= now - cfg.HIDE_PING_GRACE
		then
			local sp = self.spotsById[egg.spotId].pos
			local dx, dy, dz = sp.x - pos.x, sp.y - pos.y, sp.z - pos.z
			local d = math.sqrt(dx * dx + dy * dy + dz * dz)
			if best == nil or d < best then
				best = d
			end
		end
	end
	local band = self.deps.rules.pingBand(best, cfg.PING.bands)
	return ok({ { type = "Ping", playerId = playerId, band = band } })
end

-- Only someone else's (or an unowned) egg slows the carrier (spec 5.7); an own egg never does.
function EggWorld.carrySpeedFactor(self: World, playerId: number): number
	local egg = self:carried(playerId)
	if egg == nil or egg.ownerId == playerId then
		return 1
	end
	return 1 - self.deps.rules.carrySlow(self:rankOf(egg), self.deps.config)
end

function EggWorld.isGlowing(self: World, playerId: number): boolean
	local egg = self:carried(playerId)
	return egg ~= nil and self:rankOf(egg) >= 4
end

function EggWorld.dash(self: World, playerId: number): Result
	local rec = self.players[playerId]
	if rec == nil then
		return fail("unknown_player")
	end
	local now = self.deps.clock()
	if rec.lastDash ~= nil and now - rec.lastDash < self.deps.config.DASH.cooldown then
		return fail("cooldown")
	end
	rec.lastDash = now
	return ok({ { type = "Dashed", playerId = playerId } })
end

-- The one drop body shared by a dash hit and a carrier's death: the egg lies at pos, the carrier
-- may not pick it up for DROP.dropperLock, and tick returns it to its owner after DROP.timeout.
local function dropEgg(egg: Egg, carrierId: number, pos: Vec3?, now: number): Event
	egg.state = "dropped"
	egg.carrierId = nil
	egg.droppedAt = now
	egg.droppedBy = carrierId
	egg.dropPos = pos
	return { type = "EggDropped", eggId = egg.id, droppedBy = carrierId, pos = pos }
end

function EggWorld.dashHit(self: World, dasherId: number, targetId: number, pos: Vec3?): Result
	local dasher = self.players[dasherId]
	if dasher == nil or self.players[targetId] == nil then
		return fail("unknown_player")
	end
	if dasherId == targetId then
		return fail("self")
	end
	local now = self.deps.clock()
	if dasher.lastDash == nil or now - dasher.lastDash > self.deps.config.DASH.duration then
		return fail("not_dashing")
	end
	local egg = self:carried(targetId)
	if egg == nil or egg.ownerId == targetId then
		return ok()
	end
	local target = self.players[targetId]
	if target.immuneUntil ~= nil and now < target.immuneUntil then
		return fail("immune")
	end
	return ok({ dropEgg(egg, targetId, pos, now) })
end

-- The carrier died or lost their character: a non-own egg falls where they were (no immunity check).
-- An own egg never drops; it stays on the back for the next character.
function EggWorld.dropCarried(self: World, playerId: number, pos: Vec3?): Result
	if self.players[playerId] == nil then
		return fail("unknown_player")
	end
	local egg = self:carried(playerId)
	if egg == nil or egg.ownerId == playerId then
		return ok()
	end
	return ok({ dropEgg(egg, playerId, pos, self.deps.clock()) })
end

function EggWorld.pickUp(self: World, playerId: number, eggId: string): Result
	local rec = self.players[playerId]
	if rec == nil then
		return fail("unknown_player")
	end
	local egg = self.eggs[eggId]
	if egg == nil or egg.state ~= "dropped" then
		return fail("not_found")
	end
	local now = self.deps.clock()
	local drop = self.deps.config.DROP
	if egg.droppedBy == playerId and egg.droppedAt ~= nil and now - egg.droppedAt < drop.dropperLock then
		return fail("locked")
	end
	if self:carried(playerId) ~= nil then
		return fail("carrying")
	end
	if self:slotsUsed(playerId) >= self.deps.config.SLOTS then
		return fail("slots_full")
	end
	local recovered = egg.originalOwnerId == playerId
	egg.state = "back"
	egg.carrierId = playerId
	egg.droppedAt = nil
	egg.droppedBy = nil
	egg.dropPos = nil
	if recovered then
		egg.ownerId = playerId
		return ok({ { type = "EggRecovered", playerId = playerId, eggId = egg.id } })
	end
	rec.immuneUntil = now + drop.pickerImmune
	return ok({ { type = "EggPicked", playerId = playerId, eggId = egg.id } })
end

function EggWorld.enterNest(self: World, playerId: number): Result
	local rec = self.players[playerId]
	if rec == nil then
		return fail("unknown_player")
	end
	if rec.nestId == nil then
		return fail("no_nest")
	end
	local egg = self:carried(playerId)
	if egg == nil then
		return ok()
	end
	egg.state = "nest"
	egg.carrierId = nil
	if egg.ownerId == playerId then
		return ok({ { type = "EggStored", playerId = playerId, eggId = egg.id } })
	end
	egg.ownerId = playerId
	egg.originalOwnerId = playerId
	return ok({ { type = "EggClaimed", playerId = playerId, eggId = egg.id, rankIndex = self:rankOf(egg) } })
end

-- Touching the own nest pad: only a carried non-own egg is claimed. An own egg stays on the back
-- (a fresh join or a Take leaves the player near the pad); storing it is an explicit storeOwn.
function EggWorld.claimCarried(self: World, playerId: number): Result
	local rec = self.players[playerId]
	if rec == nil then
		return fail("unknown_player")
	end
	if rec.nestId == nil then
		return fail("no_nest")
	end
	local egg = self:carried(playerId)
	if egg == nil or egg.ownerId == playerId then
		return ok()
	end
	return self:enterNest(playerId)
end

-- The nest panel's Store button: puts the carried own egg into the nest.
function EggWorld.storeOwn(self: World, playerId: number): Result
	local rec = self.players[playerId]
	if rec == nil then
		return fail("unknown_player")
	end
	if rec.nestId == nil then
		return fail("no_nest")
	end
	local egg = self:carried(playerId)
	if egg == nil or egg.ownerId ~= playerId then
		return fail("not_carrying")
	end
	return self:enterNest(playerId)
end

function EggWorld.takeFromNest(self: World, playerId: number, eggId: string): Result
	if self.players[playerId] == nil then
		return fail("unknown_player")
	end
	local egg = self.eggs[eggId]
	if egg == nil or egg.ownerId ~= playerId or egg.state ~= "nest" then
		return fail("not_in_nest")
	end
	if self:carried(playerId) ~= nil then
		return fail("carrying")
	end
	egg.state = "back"
	egg.carrierId = playerId
	return ok({ { type = "EggTaken", playerId = playerId, eggId = egg.id } })
end

function EggWorld.hatch(self: World, playerId: number, eggId: string): Result
	if self.players[playerId] == nil then
		return fail("unknown_player")
	end
	local egg = self.eggs[eggId]
	if egg == nil then
		return fail("not_found")
	end
	if egg.ownerId ~= playerId then
		return fail("not_own")
	end
	if egg.state ~= "nest" and egg.state ~= "back" then
		return fail("not_in_nest")
	end
	local rank = self:rankOf(egg)
	removeEgg(self, egg)
	return ok({ { type = "Hatched", playerId = playerId, eggId = eggId, element = egg.element, rankIndex = rank } })
end

function EggWorld.removePlayer(self: World, playerId: number): Result
	local rec = self.players[playerId]
	if rec == nil then
		return fail("unknown_player")
	end
	local events: { Event } = {}

	local own: { Egg } = {}
	for _, egg in self.eggOrder do
		if egg.ownerId == playerId then
			table.insert(own, egg)
		end
	end
	local summary = {}
	for _, egg in own do
		table.insert(summary, {
			eggId = egg.id,
			element = egg.element,
			warmth = egg.warmth,
			rankIndex = self:rankOf(egg),
			origin = egg.origin,
		})
		removeEgg(self, egg)
	end
	table.insert(events, { type = "PlayerEggsReturned", playerId = playerId, eggs = summary })

	-- A carried non-own egg goes home (or is removed). Dropped eggs expire in tick.
	local c = self:carried(playerId)
	-- Release the player first so the leaver is no longer a valid return target.
	self.players[playerId] = nil
	if rec.nestId ~= nil then
		self.nestOwner[rec.nestId] = nil
	end
	if c ~= nil then
		table.insert(events, returnOrRemove(self, c))
	end
	return ok(events)
end

return EggWorld
