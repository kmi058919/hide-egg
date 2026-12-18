--!strict
local CarryPlan = require("../src/shared/Logic/CarryPlan")

return function(test: any, T: any)
	test("no egg: nothing shown, normal speed", function()
		T.eq(CarryPlan.compute(nil, 0), { hasEgg = false, showEgg = false, glow = false, speed = 16, hideUntil = nil })
	end)

	test("carrying: egg shown, speed scaled, glow only when glowing", function()
		local plan = CarryPlan.compute({ glowing = true, speedFactor = 0.65, fakeUntil = nil }, 5)
		T.eq(plan.showEgg, true)
		T.eq(plan.glow, true)
		T.near(plan.speed, 10.4, 1e-9)
		T.eq(plan.hideUntil, nil)
		T.eq(CarryPlan.compute({ glowing = false, speedFactor = 1, fakeUntil = nil }, 5).glow, false)
	end)

	test("fake window removes egg and glow, normal speed, reports end", function()
		local plan = CarryPlan.compute({ glowing = true, speedFactor = 0.8, fakeUntil = 20 }, 10)
		T.eq(plan.showEgg, false)
		T.eq(plan.glow, false)
		T.eq(plan.hasEgg, true)
		T.eq(plan.speed, 16)
		T.eq(plan.hideUntil, 20)
	end)

	test("fake window over: back to normal view", function()
		local plan = CarryPlan.compute({ glowing = true, speedFactor = 0.8, fakeUntil = 20 }, 20)
		T.eq(plan.showEgg, true)
		T.eq(plan.glow, true)
		T.near(plan.speed, 12.8, 1e-9)
		T.eq(plan.hideUntil, nil)
	end)
end
