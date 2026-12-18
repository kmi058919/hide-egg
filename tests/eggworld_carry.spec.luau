--!strict
local TestKit = require("./TestKit")
local EggWorld = require("../src/shared/Logic/EggWorld")
local Config = require("../src/shared/Logic/Config")
local Rules = require("../src/shared/Logic/Rules")

local function spot(id: string, element: string, x: number): any
	return {
		id = id,
		room = "living",
		kind = "box",
		element = element,
		openTime = 1,
		climb = false,
		pos = { x = x, y = 0, z = 0 },
		size = { x = 1, y = 1, z = 1 },
	}
end

local function nest(id: number): any
	return { id = id, pos = { x = id, y = 0, z = 0 }, facing = { x = 0, y = 0, z = 1 } }
end

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	local function setup()
		local now = { t = 0 }
		local world = EggWorld.new({
			config = Config,
			rules = Rules,
			spots = { spot("fire1", "fire", 0), spot("plain1", "plain", 100), spot("plain2", "plain", 200) },
			nests = { nest(1), nest(2), nest(3), nest(4) },
			clock = function()
				return now.t
			end,
			rng = function(m: number, _n: number): number
				return m
			end,
			isStudio = true,
		})
		return world, now
	end

	local function find(events: { any }, kind: string): any
		for _, e in events do
			if e.type == kind then
				return e
			end
		end
		return nil
	end

	-- Player joins and hides their starter at `spotId`; returns the egg id.
	local function joinHide(world: any, id: number, spotId: string): string
		world:addPlayer(id)
		local egg = world:carried(id)
		T.truthy(world:hide(id, spotId).ok)
		return egg.id
	end

	-- Player 1 hides a non-protected egg at plain1; player 2 finds it. Returns egg id.
	local function stolen(world: any, now: any): string
		world:addPlayer(1)
		local egg = world:carried(1)
		egg.protected = false
		world:hide(1, "plain1")
		world:addPlayer(2)
		world:hide(2, "plain2")
		now.t += 1
		local r = world:search(2, "plain1")
		T.truthy(r.ok)
		T.eq(find(r.events, "EggFound").eggId, egg.id)
		return egg.id
	end

	test("ping: grace, band, own and protected ignored, cooldown", function()
		local world, now = setup()
		world:addPlayer(1)
		world:carried(1).protected = false
		world:hide(1, "plain1") -- x=100
		world:addPlayer(2)
		world:hide(2, "plain2") -- protected starter
		world:addPlayer(3)
		now.t = 59
		local r = world:ping(3, { x = 105, y = 0, z = 0 })
		T.eq(find(r.events, "Ping"), { type = "Ping", playerId = 3, band = 0 })
		now.t = 65
		T.eq(world:ping(3, { x = 105, y = 0, z = 0 }).err, "cooldown")
		now.t = 69.5
		T.eq(find(world:ping(3, { x = 105, y = 0, z = 0 }).events, "Ping").band, 4)
		now.t = 100
		-- 3D distance: 30 away in y, 10 in x -> ~31.6 -> band 2
		T.eq(find(world:ping(3, { x = 110, y = 30, z = 0 }).events, "Ping").band, 2)
		now.t = 111
		-- own egg ignored
		T.eq(find(world:ping(1, { x = 100, y = 0, z = 0 }).events, "Ping").band, 0)
		-- protected egg at plain2 ignored
		now.t = 122
		T.eq(find(world:ping(3, { x = 200, y = 0, z = 0 }).events, "Ping").band, 0)
	end)

	test("ping: exactly 60s counts, 59.9 does not", function()
		local world, now = setup()
		world:addPlayer(1)
		world:carried(1).protected = false
		world:hide(1, "plain1")
		world:addPlayer(2)
		now.t = 59.9
		T.eq(find(world:ping(2, { x = 100, y = 0, z = 0 }).events, "Ping").band, 0)
		now.t = 70
		T.eq(find(world:ping(2, { x = 100, y = 0, z = 0 }).events, "Ping").band, 4)
	end)

	test("own egg carries no slowdown at any rank; glow follows rank", function()
		local world = setup()
		world:addPlayer(1)
		T.eq(world:carrySpeedFactor(2), 1)
		local egg = world:carried(1)
		T.eq(world:carrySpeedFactor(1), 1)
		egg.warmth = 1080 -- test thresholds: Mythic
		T.eq(world:carrySpeedFactor(1), 1, "own Mythic egg")
		egg.warmth = 360 -- Legend
		T.eq(world:isGlowing(1), true)
		egg.warmth = 359
		T.eq(world:isGlowing(1), false)
	end)

	test("carrying someone else's egg slows by its rank", function()
		local world, now = setup()
		local id = stolen(world, now)
		local egg = world.eggs[id]
		T.near(world:carrySpeedFactor(2), 1, 1e-9, "Normal")
		egg.warmth = 30 -- Rare
		T.near(world:carrySpeedFactor(2), 0.90, 1e-9)
		egg.warmth = 360 -- Legend
		T.near(world:carrySpeedFactor(2), 0.70, 1e-9)
		T.eq(world:isGlowing(2), true)
		egg.warmth = 1080 -- Mythic
		T.near(world:carrySpeedFactor(2), 0.65, 1e-9)
		-- once claimed it is the carrier's own egg: no slowdown after a Take
		world:claimCarried(2)
		T.truthy(world:takeFromNest(2, id).ok)
		T.eq(world:carrySpeedFactor(2), 1)
	end)

	test("dash: cooldown and dashHit only inside dash window", function()
		local world, now = setup()
		local id = stolen(world, now)
		world:addPlayer(3)
		T.eq(world:dashHit(3, 2).err, "not_dashing")
		T.truthy(find(world:dash(3).events, "Dashed"))
		T.eq(world:dash(3).err, "cooldown")
		now.t += 0.5
		T.eq(world:dashHit(3, 2).err, "not_dashing")
		now.t += 9.6
		T.truthy(world:dash(3).ok)
		now.t += 0.3
		local r = world:dashHit(3, 2, { x = 1, y = 2, z = 3 })
		T.eq(find(r.events, "EggDropped"), { type = "EggDropped", eggId = id, droppedBy = 2, pos = { x = 1, y = 2, z = 3 } })
		T.eq(world.eggs[id].dropPos, { x = 1, y = 2, z = 3 })
		T.eq(world:carried(2), nil)
		T.eq(world:slotsUsed(2), 1)
	end)

	test("dropper locked 2s, picker immune 2s", function()
		local world, now = setup()
		local id = stolen(world, now)
		joinHide(world, 3, "fire1")
		world:dash(3)
		T.truthy(world:dashHit(3, 2).ok)
		T.eq(world:pickUp(2, id).err, "locked")
		now.t += 1.9
		T.eq(world:pickUp(2, id).err, "locked")
		local r = world:pickUp(3, id)
		T.truthy(find(r.events, "EggPicked"))
		T.eq(world:carried(3).id, id)
	end)

	test("dropper lock ends at 2s", function()
		local world, now = setup()
		local id = stolen(world, now)
		joinHide(world, 3, "fire1")
		world:dash(3)
		T.truthy(world:dashHit(3, 2).ok)
		now.t += 2
		T.truthy(find(world:pickUp(2, id).events, "EggPicked"))
	end)

	test("picker immunity blocks at 1.9s and ends at 2.1s", function()
		local world, now = setup()
		local id = stolen(world, now)
		joinHide(world, 3, "fire1")
		joinHide(world, 4, "plain2")
		world:dash(3)
		world:dashHit(3, 2)
		T.truthy(world:pickUp(3, id).ok)
		now.t += 1.9
		world:dash(4)
		T.eq(world:dashHit(4, 3).err, "immune")
		T.eq(world:carried(3).id, id)
		now.t += 0.2
		T.eq(world:dash(4).err, "cooldown")
		world:addPlayer(5)
		world:dash(5)
		T.truthy(find(world:dashHit(5, 3).events, "EggDropped"))
	end)

	test("dash on a carrier of own egg does nothing", function()
		local world = setup()
		world:addPlayer(1)
		world:addPlayer(2)
		world:dash(2)
		local r = world:dashHit(2, 1)
		T.truthy(r.ok)
		T.eq(#r.events, 0)
		T.eq(world:carried(1).state, "back")
	end)

	test("owner recovers dropped egg; shells stay paid", function()
		local world, now = setup()
		local id = stolen(world, now)
		T.eq(world.eggs[id].shellsPaid, true)
		world:addPlayer(3)
		world:dash(3)
		world:dashHit(3, 2)
		local r = world:pickUp(1, id)
		T.truthy(find(r.events, "EggRecovered"))
		T.eq(world.eggs[id].ownerId, 1)
		T.eq(world.eggs[id].shellsPaid, true)
		T.eq(#world:ownedEggs(1), 1)
		T.eq(world:carried(1).id, id)
		T.eq(world:promptsFor(1), { "hide", "fake" })
	end)

	test("recovery needs a free slot and a free back", function()
		local world, now = setup()
		local id = stolen(world, now)
		world:addPlayer(3)
		world:dash(3)
		world:dashHit(3, 2)
		for _ = 1, 3 do
			world:giveEgg(1, "plain", "shop", false)
		end
		world:enterNest(1) -- free the back; 3 owned eggs remain
		T.eq(world:slotsUsed(1), 3)
		T.eq(world:pickUp(1, id).err, "slots_full")
		T.eq(world.eggs[id].state, "dropped")
		T.eq(world:pickUp(1, "nope").err, "not_found")
	end)

	test("picker needs free slot", function()
		local world, now = setup()
		local id = stolen(world, now)
		world:addPlayer(3)
		world:dash(3)
		world:dashHit(3, 2)
		world:addPlayer(4)
		world:giveEgg(4, "plain", "shop", false)
		world:giveEgg(4, "plain", "shop", false)
		T.eq(world:pickUp(4, id).err, "carrying")
		world:enterNest(4)
		T.eq(world:slotsUsed(4), 3)
		T.eq(world:pickUp(4, id).err, "slots_full")
		world:hatch(4, world:ownedEggs(4)[1].id)
		T.truthy(find(world:pickUp(4, id).events, "EggPicked"))
	end)

	test("dropped egg returns to present owner with free slot after 30s", function()
		local world, now = setup()
		local id = stolen(world, now)
		world:addPlayer(3)
		world:dash(3)
		world:dashHit(3, 2)
		now.t += 29.9
		T.eq(#world:tick(0), 0)
		now.t += 0.2
		local ev = world:tick(0)
		T.eq(find(ev, "EggReturned"), { type = "EggReturned", eggId = id, ownerId = 1 })
		T.eq(world.eggs[id].ownerId, 1)
		T.eq(world.eggs[id].state, "nest")
		T.eq(world:promptsFor(2), { "search" })
	end)

	test("dropped egg removed when owner gone or slots full", function()
		local world, now = setup()
		local id = stolen(world, now)
		world:addPlayer(3)
		world:dash(3)
		world:dashHit(3, 2)
		world:removePlayer(1)
		T.truthy(world.eggs[id] ~= nil)
		now.t += 31
		local ev = world:tick(0)
		T.eq(find(ev, "EggRemoved"), { type = "EggRemoved", eggId = id })
		T.eq(world.eggs[id], nil)
		for _, e in world.eggOrder do
			T.truthy(e.id ~= id)
		end

		-- owner present but all slots used
		local w2, n2 = setup()
		local id2 = stolen(w2, n2)
		w2:addPlayer(3)
		w2:dash(3)
		w2:dashHit(3, 2)
		for _ = 1, 3 do
			w2:giveEgg(1, "plain", "shop", false)
		end
		n2.t += 31
		T.truthy(find(w2:tick(0), "EggRemoved"))
		T.eq(w2.eggs[id2], nil)
	end)

	test("enterNest claims a carried foreign egg; own egg is stored", function()
		local world, now = setup()
		local id = stolen(world, now)
		local r = world:enterNest(2)
		local c = find(r.events, "EggClaimed")
		T.eq(c, { type = "EggClaimed", playerId = 2, eggId = id, rankIndex = 1 })
		local egg = world.eggs[id]
		T.eq(egg.ownerId, 2)
		T.eq(egg.originalOwnerId, 2)
		T.eq(egg.state, "nest")
		T.eq(egg.carrierId, nil)
		T.eq(world:promptsFor(2), { "search" })
		T.eq(#world:enterNest(2).events, 0)

		-- own egg stored, then taken back
		world:addPlayer(5)
		local own = world:carried(5)
		T.truthy(find(world:enterNest(5).events, "EggStored"))
		T.eq(own.state, "nest")
		T.truthy(world:takeFromNest(5, own.id).ok)
		T.eq(world:carried(5), own)
		T.eq(world:takeFromNest(5, own.id).err, "not_in_nest")
	end)

	test("claimCarried claims a foreign egg but never stores an own egg", function()
		local world, now = setup()
		local id = stolen(world, now)
		T.eq(world:claimCarried(2).events, { { type = "EggClaimed", playerId = 2, eggId = id, rankIndex = 1 } })
		T.eq(world.eggs[id].ownerId, 2)
		T.eq(world.eggs[id].state, "nest")
		-- standing on the pad with an own egg (fresh join, or just after a Take) leaves it on the back
		world:addPlayer(5)
		local own = world:carried(5)
		local r = world:claimCarried(5)
		T.truthy(r.ok)
		T.eq(#r.events, 0)
		T.eq(world:carried(5), own)
		T.eq(own.state, "back")
		-- nothing carried: nothing happens
		T.eq(#world:claimCarried(2).events, 0)
		T.eq(world:claimCarried(99).err, "unknown_player")
	end)

	test("storeOwn stores only an own carried egg", function()
		local world, now = setup()
		world:addPlayer(5)
		local own = world:carried(5)
		T.eq(world:storeOwn(5).events, { { type = "EggStored", playerId = 5, eggId = own.id } })
		T.eq(own.state, "nest")
		T.eq(world:carried(5), nil)
		T.eq(world:storeOwn(5).err, "not_carrying")
		-- a foreign egg is not stored (the pad claims it instead)
		local id = stolen(world, now)
		T.eq(world:storeOwn(2).err, "not_carrying")
		T.eq(world.eggs[id].state, "back")
		T.eq(world.eggs[id].ownerId, nil)
		T.eq(world:storeOwn(99).err, "unknown_player")
	end)

	test("claimCarried and storeOwn need a nest", function()
		local world = setup()
		for i = 1, 5 do
			world:addPlayer(i)
		end
		T.eq(world:storeOwn(5).err, "no_nest")
		T.eq(world:claimCarried(5).err, "no_nest")
	end)

	test("takeFromNest needs an empty back", function()
		local world = setup()
		world:addPlayer(1)
		local e1 = world:carried(1)
		world:enterNest(1)
		local r = world:giveEgg(1, "plain", "shop", false)
		T.truthy(r.ok)
		T.eq(world:takeFromNest(1, e1.id).err, "carrying")
	end)

	test("hatch emits rank and frees the slot", function()
		local world = setup()
		world:addPlayer(1)
		local egg = world:carried(1)
		egg.warmth = 130
		T.eq(world:hatch(1, "zzz").err, "not_found")
		T.eq(world:slotsUsed(1), 1)
		local r = world:hatch(1, egg.id)
		T.eq(find(r.events, "Hatched"), { type = "Hatched", playerId = 1, eggId = egg.id, element = "fire", rankIndex = 3 })
		T.eq(world:slotsUsed(1), 0)
		T.eq(world.eggs[egg.id], nil)
		T.eq(#world.eggOrder, 0)
		T.eq(world:carried(1), nil)
		T.eq(world:promptsFor(1), { "search" })
	end)

	test("hatch rejects hidden eggs and others' eggs", function()
		local world = setup()
		local id = joinHide(world, 1, "plain1")
		T.eq(world:hatch(1, id).err, "not_in_nest")
		world:addPlayer(2)
		T.eq(world:hatch(2, id).err, "not_own")
	end)

	test("leave: carrier of foreign egg leaves -> egg to owner's nest", function()
		local world, now = setup()
		local id = stolen(world, now)
		local r = world:removePlayer(2)
		T.eq(find(r.events, "EggReturned"), { type = "EggReturned", eggId = id, ownerId = 1 })
		local egg = world.eggs[id]
		T.eq(egg.ownerId, 1)
		T.eq(egg.state, "nest")
		T.eq(egg.carrierId, nil)
		T.eq(world.players[2], nil)
		T.eq(world.nestOwner[2], nil)
	end)

	test("leave: carrier leaves and owner gone too or full -> egg removed", function()
		local world, now = setup()
		local id = stolen(world, now)
		world:removePlayer(1)
		local r = world:removePlayer(2)
		T.eq(find(r.events, "EggRemoved"), { type = "EggRemoved", eggId = id })
		T.eq(world.eggs[id], nil)
		T.eq(#world.eggOrder, 0)
	end)

	test("leave: owner leaves while another carries their egg", function()
		local world, now = setup()
		local id = stolen(world, now)
		local r = world:removePlayer(1)
		T.eq(#find(r.events, "PlayerEggsReturned").eggs, 0)
		T.eq(world:carried(2).id, id)
		T.truthy(find(world:enterNest(2).events, "EggClaimed"))
		T.eq(world.eggs[id].ownerId, 2)
	end)

	test("leave: hidden eggs listed with warmth and removed from spots", function()
		local world, now = setup()
		local id = joinHide(world, 1, "fire1")
		world:tick(10)
		world:addPlayer(2)
		world:hide(2, "plain2")
		now.t += 1
		local r = world:removePlayer(1)
		local ev = find(r.events, "PlayerEggsReturned")
		T.eq(ev.playerId, 1)
		T.eq(#ev.eggs, 1)
		T.eq(ev.eggs[1].eggId, id)
		T.eq(ev.eggs[1].warmth, 20)
		T.eq(world.spotEggs["fire1"], {})
		T.eq(world.eggs[id], nil)
		T.eq(world:search(2, "fire1").events[1].type, "SearchEmpty")
	end)

	test("leave frees nest and clears cooldowns for a rejoining player", function()
		local world = setup()
		world:addPlayer(1)
		world:addPlayer(2)
		world:dash(1)
		world:ping(1, { x = 0, y = 0, z = 0 })
		world:removePlayer(1)
		world:addPlayer(3)
		T.eq(world.players[3].nestId, 1)
		world:addPlayer(1)
		T.truthy(world:dash(1).ok)
		T.truthy(world:ping(1, { x = 0, y = 0, z = 0 }).ok)
		T.eq(world:removePlayer(99).err, "unknown_player")
	end)

	test("dropCarried: a dying thief drops the stolen egg where they were", function()
		local world, now = setup()
		local id = stolen(world, now)
		local r = world:dropCarried(2, { x = 5, y = 6, z = 7 })
		T.truthy(r.ok)
		T.eq(r.events, { { type = "EggDropped", eggId = id, droppedBy = 2, pos = { x = 5, y = 6, z = 7 } } })
		local egg = world.eggs[id]
		T.eq(egg.state, "dropped")
		T.eq(egg.carrierId, nil)
		T.eq(egg.droppedAt, now.t)
		T.eq(egg.droppedBy, 2)
		T.eq(egg.dropPos, { x = 5, y = 6, z = 7 })
		T.eq(world:carried(2), nil)
		-- the respawn on the own pad claims nothing
		T.eq(#world:enterNest(2).events, 0)
		T.eq(egg.ownerId, nil)
	end)

	test("dropCarried: same 2 s dropper lock as a dash drop", function()
		local world, now = setup()
		local id = stolen(world, now)
		world:dropCarried(2, { x = 0, y = 0, z = 0 })
		now.t += 1.9
		T.eq(world:pickUp(2, id).err, "locked")
		now.t += 0.1
		T.truthy(find(world:pickUp(2, id).events, "EggPicked"))
	end)

	test("dropCarried: unpicked egg returns to its owner after 30 s", function()
		local world, now = setup()
		local id = stolen(world, now)
		world:dropCarried(2, { x = 0, y = 0, z = 0 })
		now.t += 29.9
		T.eq(find(world:tick(0), "EggReturned"), nil)
		now.t += 0.1
		T.eq(find(world:tick(0), "EggReturned"), { type = "EggReturned", eggId = id, ownerId = 1 })
		T.eq(world.eggs[id].state, "nest")
	end)

	test("dropCarried: an own egg stays on the back for the next character", function()
		local world = setup()
		world:addPlayer(1)
		local own = world:carried(1)
		local r = world:dropCarried(1, { x = 0, y = 0, z = 0 })
		T.truthy(r.ok)
		T.eq(#r.events, 0)
		T.eq(world:carried(1), own)
		T.eq(own.state, "back")
		T.eq(own.ownerId, 1)
	end)

	test("dropCarried: dash immunity does not stop a death drop", function()
		local world, now = setup()
		local id = stolen(world, now)
		joinHide(world, 3, "fire1")
		world:dash(3)
		world:dashHit(3, 2)
		now.t += 2
		T.truthy(world:pickUp(3, id).ok) -- 3 is now tag-immune for 2 s
		T.eq(world.eggs[id].state, "back")
		T.truthy(find(world:dropCarried(3, { x = 1, y = 1, z = 1 }).events, "EggDropped"))
		T.eq(world.eggs[id].droppedBy, 3)
	end)

	test("dropCarried: nothing carried is a no-op; unknown player fails", function()
		local world = setup()
		world:addPlayer(1)
		world:hide(1, "plain1")
		local r = world:dropCarried(1, { x = 0, y = 0, z = 0 })
		T.truthy(r.ok)
		T.eq(#r.events, 0)
		T.eq(world:dropCarried(99, { x = 0, y = 0, z = 0 }).err, "unknown_player")
	end)

	test("dashHit rejects self", function()
		local world = setup()
		world:addPlayer(1)
		world:dash(1)
		T.eq(world:dashHit(1, 1).err, "self")
	end)

	test("enterNest without a nest fails", function()
		local world = setup()
		for i = 1, 5 do
			world:addPlayer(i)
		end
		T.eq(world.players[5].nestId, nil)
		T.eq(world:enterNest(5).err, "no_nest")
		T.truthy(world:enterNest(4).ok)
	end)
end
