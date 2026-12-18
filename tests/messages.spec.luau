--!strict
local TestKit = require("./TestKit")
local Messages = require("../src/shared/Logic/Messages")

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	local ME, OTHER = 1, 2
	local codes = {
		"carrying", "cooldown", "immune", "locked", "no_nest", "not_carrying", "not_dashing", "not_found",
		"not_in_nest", "not_own", "self", "slots_full", "unknown_player", "unknown_spot", "bad_action",
		"not_available", "too_far", "bad_args", "hold_too_short",
	}

	test("every error code has its own text", function()
		local seen: { [string]: boolean } = {}
		for _, code in codes do
			local m = Messages.forEvent({ type = "Error", err = code }, ME)
			T.truthy(m ~= nil and m.kind == "toast")
			T.truthy(m.text ~= "Something went wrong", code)
			T.truthy(not seen[m.text], code .. " duplicate text")
			seen[m.text] = true
		end
		T.eq(Messages.forEvent({ type = "Error", err = "weird" }, ME).text, "Something went wrong")
	end)

	test("finder and original owner get banners", function()
		local e = { type = "EggFound", finderId = ME, originalOwnerId = OTHER, rankIndex = 3, shells = 2 }
		T.eq(Messages.forEvent(e, ME), { kind = "banner", text = "You found an egg! Epic" })
		T.eq(Messages.forEvent(e, OTHER), { kind = "banner", text = "Your egg was found! +2 shells" })
		T.eq(Messages.forEvent(e, 3), nil)
	end)

	test("drop, claim and hatch banners are for the actor only", function()
		T.eq(Messages.forEvent({ type = "EggDropped", droppedBy = ME }, ME).kind, "banner")
		T.eq(Messages.forEvent({ type = "EggDropped", droppedBy = ME }, OTHER), nil)
		T.eq(Messages.forEvent({ type = "EggClaimed", playerId = ME, rankIndex = 5 }, ME).text, "Egg claimed! Mythic")
		T.eq(Messages.forEvent({ type = "EggClaimed", playerId = ME, rankIndex = 5 }, OTHER), nil)
		T.eq(Messages.forEvent({ type = "Hatched", playerId = ME, rankIndex = 1 }, ME).text, "Hatched! Normal")
	end)

	test("hidden-egg events speak to their owner only", function()
		T.eq(Messages.forEvent({ type = "RankUp", ownerId = ME, rankIndex = 2 }, ME), { kind = "toast", text = "Your egg is now Rare" })
		T.eq(Messages.forEvent({ type = "RankUp", ownerId = ME, rankIndex = 2 }, OTHER), nil)
		T.eq(Messages.forEvent({ type = "EggHidden", playerId = ME }, OTHER), nil)
		T.eq(Messages.forEvent({ type = "FakeHide", playerId = ME }, OTHER), nil)
		T.eq(Messages.forEvent({ type = "EggHidden", playerId = ME }, ME).kind, "toast")
	end)

	test("ping text by band", function()
		T.eq(Messages.forEvent({ type = "Ping", playerId = ME, band = 0 }, ME).text, "Nothing nearby")
		T.eq(Messages.forEvent({ type = "Ping", playerId = ME, band = 4 }, ME).text, "Very close!")
		T.eq(Messages.forEvent({ type = "Ping", playerId = ME, band = 4 }, OTHER), nil)
	end)

	test("search empty and silent events", function()
		T.eq(Messages.forEvent({ type = "SearchEmpty", playerId = ME, coins = 0, shell = false }, ME).text, "Nothing here")
		T.eq(Messages.forEvent({ type = "SearchEmpty", playerId = ME, coins = 12, shell = false }, ME).text, "Nothing here, but you found 12 coins")
		T.eq(Messages.forEvent({ type = "Dashed", playerId = ME }, ME), nil)
		T.eq(Messages.forEvent({ type = "EggRemoved", eggId = "e1" }, ME), nil)
		T.eq(Messages.forEvent({ type = "PlayerEggsReturned", playerId = ME }, ME), nil)
	end)

	test("no shell suffix when nothing was paid", function()
		local e = { type = "EggFound", finderId = ME, originalOwnerId = OTHER, rankIndex = 1, shells = 0 }
		T.eq(Messages.forEvent(e, OTHER), { kind = "banner", text = "Your egg was found!" })
	end)

	test("personal toasts reach only the player they name", function()
		local cases = {
			{ { type = "EggPicked", playerId = ME }, "Picked up an egg" },
			{ { type = "EggRecovered", playerId = ME }, "Got your egg back" },
			{ { type = "EggRetrieved", playerId = ME }, "Got your egg back" },
			{ { type = "EggReturned", ownerId = ME }, "Your egg returned to you" },
			{ { type = "EggStored", playerId = ME }, "Egg stored in your nest" },
			{ { type = "EggTaken", playerId = ME }, "Egg on your back" },
			{ { type = "EggGiven", playerId = ME }, "You got an egg" },
			{ { type = "NestAssigned", playerId = ME, nestId = 3 }, "Nest 3 is yours" },
			{ { type = "SearchEmpty", playerId = ME, coins = 0, shell = true }, "Nothing here, but you found a shell!" },
			{ { type = "FakeHide", playerId = ME }, "Fake hide!" },
		}
		for _, c in cases do
			T.eq(Messages.forEvent(c[1], ME), { kind = "toast", text = c[2] }, c[1].type)
			T.eq(Messages.forEvent(c[1], OTHER), nil, c[1].type .. " leaked")
		end
	end)

	test("rank names use the 1-based rank index (1 = Normal .. 5 = Mythic)", function()
		T.eq(Messages.rankName(1), "Normal")
		T.eq(Messages.rankName(2), "Rare")
		T.eq(Messages.rankName(3), "Epic")
		T.eq(Messages.rankName(4), "Legend")
		T.eq(Messages.rankName(5), "Mythic")
		-- out of range or missing falls back to the first rank
		T.eq(Messages.rankName(0), "Normal")
		T.eq(Messages.rankName(9), "Normal")
		T.eq(Messages.rankName(nil), "Normal")
	end)
end
