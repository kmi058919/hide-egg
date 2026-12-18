--!strict
local TestKit = require("./TestKit")
local Slots = require("../src/shared/Logic/Slots")
local PromptRules = require("../src/shared/Logic/PromptRules")

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	local function egg(id: string, state: string, element: string?)
		return { eggId = id, element = element or "fire", rankIndex = 1, state = state, warmth = 0 }
	end

	test("always three slots; nest eggs excluded", function()
		local s = Slots.build({ nestId = 1, eggs = { egg("a", "nest"), egg("b", "hidden") } })
		T.eq(#s, 3)
		T.eq(s[1].eggId, "b")
		T.eq(s[1].onBack, false)
		T.eq(s[2].eggId, nil)
		T.eq(Slots.build(nil)[3].eggId, nil)
	end)

	test("own back egg is marked, other carried egg appended", function()
		local s = Slots.build({
			eggs = { egg("a", "back"), egg("b", "hidden") },
			carry = { eggId = "x", element = "grass", rankIndex = 2, own = false },
		})
		T.eq(s[1].onBack, true)
		T.eq(s[2].onBack, false)
		T.eq(s[3], { eggId = "x", element = "grass", rankIndex = 2, onBack = true })
	end)

	test("own carried egg is not listed twice", function()
		local s = Slots.build({ eggs = { egg("a", "back") }, carry = { eggId = "a", element = "fire", rankIndex = 1, own = true } })
		T.eq(s[1].eggId, "a")
		T.eq(s[2].eggId, nil)
	end)

	test("nestEggs", function()
		T.eq(#Slots.nestEggs({ eggs = { egg("a", "nest"), egg("b", "back") } }), 1)
		T.eq(#Slots.nestEggs(nil), 0)
	end)

	test("prompt rules follow carry state", function()
		T.eq(PromptRules.enabled(nil), { Search = true, Hide = false, Fake = false })
		T.eq(PromptRules.enabled({ eggs = {} }), { Search = true, Hide = false, Fake = false })
		T.eq(PromptRules.enabled({ carry = { own = true, element = "fire" } }), { Search = false, Hide = true, Fake = true })
		T.eq(PromptRules.enabled({ carry = { own = false, element = "fire" } }), { Search = false, Hide = false, Fake = false })
	end)

	test("card offsets separate Hide and Fake, others centred", function()
		local h, f = PromptRules.cardOffset("Hide"), PromptRules.cardOffset("Fake")
		T.truthy(math.abs(h.y - f.y) >= 1, "cards must not overlap")
		T.eq(PromptRules.cardOffset("Search"), { x = 0, y = 0 })
		T.eq(PromptRules.cardOffset("PickUp"), { x = 0, y = 0 })
	end)

	test("x2 only for matching non-plain element", function()
		T.truthy(PromptRules.doubled({ carry = { own = true, element = "fire" } }, "fire"))
		T.truthy(not PromptRules.doubled({ carry = { own = true, element = "fire" } }, "grass"))
		T.truthy(not PromptRules.doubled({ carry = { own = true, element = "plain" } }, "plain"))
		T.truthy(not PromptRules.doubled(nil, "fire"))
	end)
end
