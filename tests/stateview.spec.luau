--!strict
local TestKit = require("./TestKit")
local EggWorld = require("../src/shared/Logic/EggWorld")
local StateView = require("../src/shared/Logic/StateView")
local Config = require("../src/shared/Logic/Config")
local Rules = require("../src/shared/Logic/Rules")

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	local function setup()
		return EggWorld.new({
			config = Config,
			rules = Rules,
			spots = {
				{ id = "s1", element = "fire", openTime = 1, pos = { x = 0, y = 0, z = 0 } },
				{ id = "s2", element = "plain", openTime = 1, pos = { x = 50, y = 0, z = 0 } },
			},
			nests = { { id = 1, pos = { x = 0, y = 0, z = 0 } }, { id = 2, pos = { x = 5, y = 0, z = 0 } } },
			clock = function()
				return 0
			end,
			rng = function(m: number, _n: number): number
				return m
			end,
			isStudio = true,
		} :: any)
	end

	test("fresh player has nest, own carried starter egg", function()
		local w = setup()
		w:addPlayer(10)
		local v = StateView.forPlayer(w, 10)
		T.eq(v.nestId, 1)
		T.eq(v.carry.own, true)
		T.eq(v.carry.element, "fire")
		T.eq(v.carry.rankIndex, 1)
		T.eq(#v.eggs, 1)
		T.eq(v.eggs[1].state, "back")
		T.eq(v.eggs[1].eggId, v.carry.eggId)
	end)
	test("nothing carried after hiding: carry nil, egg listed as hidden", function()
		local w = setup()
		w:addPlayer(10)
		w:hide(10, "s1")
		local v = StateView.forPlayer(w, 10)
		T.eq(v.carry, nil)
		T.eq(#v.eggs, 1)
		T.eq(v.eggs[1].state, "hidden")
	end)
	test("carrying another player's egg is own=false and not in eggs", function()
		local w = setup()
		w:addPlayer(10)
		w:addPlayer(11)
		w:hide(10, "s2")
		w:hide(11, "s1")
		for _, e in w.eggOrder do
			e.protected = false
		end
		w:search(11, "s2")
		local v = StateView.forPlayer(w, 11)
		T.eq(v.carry.own, false)
		T.eq(#v.eggs, 1)
		T.eq(v.eggs[1].state, "hidden")
		T.eq(StateView.forPlayer(w, 10).carry, nil)
	end)
	test("unknown player yields empty view", function()
		local v = StateView.forPlayer(setup(), 99)
		T.eq(v.nestId, nil)
		T.eq(v.carry, nil)
		T.eq(#v.eggs, 0)
	end)
end
