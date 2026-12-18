--!strict
-- Integration: the rank label a player sees comes from the same 1-based index the world uses.
local TestKit = require("./TestKit")
local EggWorld = require("../src/shared/Logic/EggWorld")
local StateView = require("../src/shared/Logic/StateView")
local Slots = require("../src/shared/Logic/Slots")
local Messages = require("../src/shared/Logic/Messages")
local Config = require("../src/shared/Logic/Config")
local Rules = require("../src/shared/Logic/Rules")

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	local function setup()
		return EggWorld.new({
			config = Config,
			rules = Rules,
			spots = { { id = "s1", element = "fire", openTime = 1, pos = { x = 0, y = 0, z = 0 } } },
			nests = { { id = 1, pos = { x = 0, y = 0, z = 0 }, facing = { x = 1, y = 0, z = 0 } } },
			clock = function()
				return 0
			end,
			rng = function(m: number, _n: number): number
				return m
			end,
			isStudio = true,
		} :: any)
	end

	local function firstSlotLabel(w: any, id: number): string
		local slot = Slots.build(StateView.forPlayer(w, id))[1]
		return Messages.rankName(slot.rankIndex)
	end

	test("EggWorld -> StateView -> Slots -> rankName labels every rank correctly", function()
		local w = setup()
		w:addPlayer(1)
		T.eq(firstSlotLabel(w, 1), "Normal", "starter egg")
		local egg = w:carried(1)
		local expected = { "Normal", "Rare", "Epic", "Legend", "Mythic" }
		for i, warmth in Config.THRESHOLDS_TEST do
			egg.warmth = warmth
			T.eq(firstSlotLabel(w, 1), expected[i], "warmth " .. warmth)
		end
	end)

	test("RankUp events from tick name the rank reached", function()
		local w = setup()
		w:addPlayer(1)
		w:hide(1, "s1")
		-- fire egg in a fire spot warms x2: 15 s reaches Rare (30)
		local events = w:tick(15)
		T.eq(#events, 1)
		T.eq(Messages.forEvent(events[1], 1), { kind = "toast", text = "Your egg is now Rare" })
	end)
end
