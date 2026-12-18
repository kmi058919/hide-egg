--!strict
local DashHits = require("../src/shared/Logic/DashHits")

return function(test: any, T: any)
	local origin = { x = 0, y = 3, z = 0 }

	test("picks targets within radius, never the dasher", function()
		local hits = DashHits.pick(origin, {
			{ id = 1, pos = { x = 0, y = 3, z = 0 } },
			{ id = 2, pos = { x = 3, y = 3, z = 4 } },
			{ id = 3, pos = { x = 6.01, y = 3, z = 0 } },
		}, 6, {}, 1)
		T.eq(#hits, 1)
		T.eq(hits[1].id, 2)
	end)

	test("boundary at exactly radius is a hit", function()
		T.eq(#DashHits.pick(origin, { { id = 2, pos = { x = 6, y = 3, z = 0 } } }, 6, {}, 1), 1)
	end)

	test("targets already hit this dash are skipped", function()
		local hits = DashHits.pick(origin, {
			{ id = 2, pos = { x = 1, y = 3, z = 0 } },
			{ id = 3, pos = { x = 2, y = 3, z = 0 } },
		}, 6, { [2] = true }, 1)
		T.eq(#hits, 1)
		T.eq(hits[1].id, 3)
	end)

	test("empty candidates give empty list", function()
		T.eq(#DashHits.pick(origin, {}, 6, {}, 1), 0)
	end)
end
