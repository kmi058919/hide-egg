--!strict
local TestKit = require("./TestKit")
local EggWorld = require("../src/shared/Logic/EggWorld")
local Config = require("../src/shared/Logic/Config")
local Rules = require("../src/shared/Logic/Rules")

local function spot(id: string, element: string): any
	return {
		id = id,
		room = "living",
		kind = "box",
		element = element,
		openTime = 1,
		climb = false,
		pos = { x = 0, y = 0, z = 0 },
		size = { x = 1, y = 1, z = 1 },
	}
end

local function nest(id: number): any
	return { id = id, pos = { x = id, y = 0, z = 0 }, facing = { x = 0, y = 0, z = 1 } }
end

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	-- rngValues: queue of values returned by rng (default: always the minimum m).
	local function setup(rngValues: { number }?)
		local now = { t = 0 }
		local queue = rngValues or {}
		local world = EggWorld.new({
			config = Config,
			rules = Rules,
			spots = { spot("fire1", "fire"), spot("plain1", "plain"), spot("plain2", "plain") },
			nests = { nest(1), nest(2), nest(3) },
			clock = function()
				return now.t
			end,
			rng = function(m: number, _n: number): number
				if #queue > 0 then
					return table.remove(queue, 1) :: number
				end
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

	-- Add a player and hide their starter egg away at plain2 so their back is free.
	local function joinFree(world: any, id: number)
		world:addPlayer(id)
		T.truthy(world:hide(id, "plain2").ok)
	end

	test("addPlayer gives protected fire starter on the back and a nest", function()
		local world = setup()
		local r = world:addPlayer(1)
		T.truthy(r.ok)
		T.eq(r.events[1], { type = "NestAssigned", playerId = 1, nestId = 1 })
		T.eq(r.events[2].type, "EggGiven")
		local egg = world:carried(1)
		T.eq(egg.element, "fire")
		T.eq(egg.protected, true)
		T.eq(egg.state, "back")
		T.eq(world:promptsFor(1), { "hide", "fake" })
		world:addPlayer(2)
		T.eq(world.players[2].nestId, 2)
	end)

	test("starter fire egg in a fire spot warms x2 and ranks up", function()
		local world = setup()
		world:addPlayer(1)
		local egg = world:carried(1)
		local r = world:hide(1, "fire1")
		T.eq(r.events[1].rate, 2)
		T.eq(world:tick(14), {})
		T.eq(world:rankOf(egg), 1)
		local ev = world:tick(1)
		T.eq(world:rankOf(egg), 2)
		T.eq(ev, { { type = "RankUp", ownerId = 1, eggId = egg.id, rankIndex = 2 } })
		world:tick(45)
		T.eq(world:rankOf(egg), 3)
		T.eq(egg.warmth, 120)
	end)

	test("plain egg in plain spot warms x1", function()
		local world = setup()
		world:addPlayer(1)
		world:hide(1, "plain2") -- starter away
		world:giveEgg(1, "plain", "shop", false)
		local egg = world:carried(1)
		T.eq(egg.element, "plain")
		world:hide(1, "plain1")
		world:tick(29)
		T.eq(world:rankOf(egg), 1)
		world:tick(1)
		T.eq(world:rankOf(egg), 2)
	end)

	test("plain egg in a fire spot still warms x1", function()
		local world = setup()
		world:addPlayer(1)
		world:hide(1, "plain2")
		world:giveEgg(1, "plain", "shop", false)
		T.eq(world:hide(1, "fire1").events[1].rate, 1)
	end)

	test("hiding twice into the same spot by two players succeeds", function()
		local world = setup()
		world:addPlayer(1)
		world:addPlayer(2)
		T.truthy(world:hide(1, "plain1").ok)
		T.truthy(world:hide(2, "plain1").ok)
		T.eq(#world.spotEggs["plain1"], 2)
	end)

	test("hide errors", function()
		local world = setup()
		T.eq(world:hide(9, "plain1").err, "unknown_player")
		world:addPlayer(1)
		T.eq(world:hide(1, "nope").err, "unknown_spot")
		world:hide(1, "plain1")
		T.eq(world:hide(1, "plain1").err, "not_carrying")
	end)

	test("owner search returns own egg first even with another unprotected egg present", function()
		local world = setup()
		-- p2's unprotected egg goes in first; rng (default 1) would pick it without own-first.
		world:addPlayer(2)
		world:hide(2, "plain2")
		world:giveEgg(2, "plain", "shop", false)
		local theirs = world:carried(2)
		world:hide(2, "plain1")
		world:addPlayer(1)
		world:hide(1, "plain2")
		world:giveEgg(1, "plain", "shop", false)
		local own = world:carried(1)
		world:hide(1, "plain1")
		T.eq(#world.spotEggs["plain1"], 2)
		local r = world:search(1, "plain1")
		T.eq(r.events[1], { type = "EggRetrieved", playerId = 1, eggId = own.id })
		T.eq(world:carried(1), own)
		T.eq(theirs.state, "hidden")
		T.eq(#world.spotEggs["plain1"], 1)
	end)

	test("player 2 never gets protected starter egg", function()
		local world = setup()
		world:addPlayer(1)
		joinFree(world, 2)
		world:hide(1, "plain1")
		local r = world:search(2, "plain1")
		T.truthy(r.ok)
		T.eq(r.events[1].type, "SearchEmpty")
		T.eq(#world.spotEggs["plain1"], 1)
	end)

	-- p1 owns an unprotected plain egg hidden at plain1 (starter hidden elsewhere).
	local function withHiddenPlain(world: any)
		world:addPlayer(1)
		world:hide(1, "plain2") -- starter away
		world:giveEgg(1, "plain", "shop", false)
		local egg = world:carried(1)
		world:hide(1, "plain1")
		return egg
	end

	test("player 2 finds unprotected egg, shells once, slot rules", function()
		local world = setup()
		local egg = withHiddenPlain(world)
		joinFree(world, 2)
		world:tick(30) -- plain at x1 -> rank 2
		local r = world:search(2, "plain1")
		local ev = r.events[1]
		T.eq(ev.type, "EggFound")
		T.eq(ev.finderId, 2)
		T.eq(ev.originalOwnerId, 1)
		T.eq(ev.rankIndex, 2)
		T.eq(ev.shells, Rules.shellsFor(2, Config))
		T.eq(egg.state, "back")
		T.eq(egg.carrierId, 2)
		T.eq(egg.ownerId, nil)
		T.eq(egg.originalOwnerId, 1)
		T.eq(#world:ownedEggs(1), 1) -- only the hidden starter remains
		T.eq(world:promptsFor(2), {})
		-- shellsPaid: egg returns to a spot, found again -> no shells
		egg.state = "hidden"
		egg.carrierId = nil
		egg.spotId = "plain1"
		table.insert(world.spotEggs["plain1"], egg.id)
		joinFree(world, 3)
		local r2 = world:search(3, "plain1")
		T.eq(r2.events[1].type, "EggFound")
		T.eq(r2.events[1].shells, 0)
	end)

	test("same-frame race: exactly one of two searchers gets the egg", function()
		local world = setup()
		withHiddenPlain(world)
		joinFree(world, 2)
		joinFree(world, 3)
		local a = world:search(2, "plain1")
		local b = world:search(3, "plain1")
		T.eq(a.events[1].type, "EggFound")
		T.eq(b.events[1].type, "SearchEmpty")
	end)

	test("carried non-own egg counts toward slots", function()
		local world = setup()
		withHiddenPlain(world)
		world:addPlayer(2)
		world:giveEgg(2, "plain", "shop", false)
		-- p2: starter on back, one shop egg in nest. Hide starter to free the back.
		world:hide(2, "plain2")
		T.eq(#world:ownedEggs(2), 2)
		T.eq(world:search(2, "plain1").events[1].type, "EggFound") -- 2 owned + 1 carried = 3
		T.eq(world:slotsUsed(2), 3)
	end)

	test("3 owned eggs: search gives slots_full and egg stays", function()
		local world = setup()
		withHiddenPlain(world)
		world:addPlayer(2)
		world:giveEgg(2, "plain", "shop", false)
		world:giveEgg(2, "plain", "shop", false)
		T.eq(#world:ownedEggs(2), 3)
		world:hide(2, "plain2") -- free the back; still own 3
		local r = world:search(2, "plain1")
		T.eq(r.ok, false)
		T.eq(r.err, "slots_full")
		T.eq(#world.spotEggs["plain1"], 1)
		T.eq(world:giveEgg(2, "plain", "shop", false).err, "slots_full")
	end)

	test("search cooldown 30 s", function()
		local world, now = setup()
		world:addPlayer(1)
		world:hide(1, "plain2")
		T.eq(world:search(1, "plain1").events[1].type, "SearchEmpty")
		now.t = 29.9
		T.eq(world:search(1, "plain1").err, "cooldown")
		now.t = 30
		T.truthy(world:search(1, "plain1").ok)
		T.truthy(world:search(1, "plain2").ok) -- other spot unaffected
	end)

	test("search while carrying is rejected", function()
		local world = setup()
		world:addPlayer(1)
		T.eq(world:search(1, "plain1").err, "carrying")
		T.eq(world:search(1, "nope").err, "unknown_spot")
		T.eq(world:search(7, "plain1").err, "unknown_player")
	end)

	test("empty search rewards come from rng", function()
		-- rng calls: coin roll, coin amount, shell roll
		local world = setup({ 2000, 17, 300 })
		world:addPlayer(1)
		world:hide(1, "plain2")
		local ev = world:search(1, "plain1").events[1]
		T.eq(ev, { type = "SearchEmpty", playerId = 1, coins = 17, shell = true })
		local world2 = setup({ 2001, 9999 })
		world2:addPlayer(1)
		world2:hide(1, "plain2")
		T.eq(world2:search(1, "plain1").events[1], { type = "SearchEmpty", playerId = 1, coins = 0, shell = false })
	end)

	test("fakeHide keeps egg on back, 20 s cooldown", function()
		local world, now = setup()
		world:addPlayer(1)
		now.t = 5
		local r = world:fakeHide(1, "plain1")
		T.eq(r.events[1].type, "FakeHide")
		T.eq(r.events[1].untilTime, 25)
		T.eq(world:carried(1).state, "back")
		now.t = 24.9
		T.eq(world:fakeHide(1, "plain1").err, "cooldown")
		now.t = 25
		T.truthy(world:fakeHide(1, "plain1").ok)
	end)

	test("hide while carrying a non-own egg is not_own", function()
		local world = setup()
		withHiddenPlain(world)
		joinFree(world, 2)
		world:search(2, "plain1")
		T.eq(world:hide(2, "plain2").err, "not_own")
		T.eq(world:fakeHide(2, "plain2").err, "not_own")
	end)

	test("giveEgg respects a carried non-own egg in the slot count", function()
		local world = setup()
		withHiddenPlain(world)
		joinFree(world, 2)
		world:giveEgg(2, "plain", "shop", false) -- owns 2
		world:hide(2, "plain2") -- back free again
		T.eq(world:search(2, "plain1").events[1].type, "EggFound")
		T.eq(world:slotsUsed(2), 3)
		T.eq(world:giveEgg(2, "plain", "shop", false).err, "slots_full")
		T.eq(world:slotsUsed(2), 3)
	end)

	test("slots_full search does not record the search cooldown", function()
		local world = setup()
		withHiddenPlain(world)
		joinFree(world, 2)
		world:giveEgg(2, "plain", "shop", false)
		world:hide(2, "plain2")
		world:giveEgg(2, "plain", "shop", false)
		world:hide(2, "plain2") -- owns 3, back free
		T.eq(world:search(2, "plain1").err, "slots_full")
		-- free a slot (stand-in for Task 5 nest/hatch), then search immediately
		world:ownedEggs(2)[1].ownerId = nil
		T.eq(world:search(2, "plain1").events[1].type, "EggFound")
	end)
end
