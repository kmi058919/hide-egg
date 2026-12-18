--!strict
local TestKit = require("./TestKit")
local EventRouter = require("../src/shared/Logic/EventRouter")

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	test("recipients reads playerId", function()
		T.eq(EventRouter.recipients({ type = "EggHidden", playerId = 5 }), { 5 })
	end)
	test("recipients reads ownerId", function()
		T.eq(EventRouter.recipients({ type = "RankUp", ownerId = 7 }), { 7 })
	end)
	test("recipients collects finder and original owner, deduped", function()
		T.eq(EventRouter.recipients({ type = "EggFound", finderId = 1, originalOwnerId = 2 }), { 1, 2 })
		T.eq(EventRouter.recipients({ type = "EggFound", finderId = 3, originalOwnerId = 3 }), { 3 })
	end)
	test("recipients includes droppedBy", function()
		T.eq(EventRouter.recipients({ type = "EggDropped", droppedBy = 4 }), { 4 })
	end)
	test("recipients ignores non-number fields and missing ones", function()
		T.eq(EventRouter.recipients({ type = "EggRemoved", eggId = "e1" }), {})
		T.eq(EventRouter.recipients({ type = "X", playerId = "a" }), {})
	end)
	test("broadcast only for public egg events", function()
		for _, t in { "EggDropped", "EggRemoved", "EggReturned", "EggPicked", "EggRecovered" } do
			T.truthy(EventRouter.isBroadcast({ type = t }), t)
		end
	end)
	test("hidden-egg events never broadcast", function()
		for _, t in { "EggHidden", "FakeHide", "RankUp", "SearchEmpty", "EggRetrieved", "EggFound", "Ping", "PlayerEggsReturned" } do
			T.truthy(not EventRouter.isBroadcast({ type = t }), t)
		end
	end)
end
