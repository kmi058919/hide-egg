--!strict
local DebugArgs = require("../src/shared/Logic/DebugArgs")

return function(test: any, T: any)
	local elements = { "plain", "fire", "grass" }

	test("element: accepts the three, case-insensitive", function()
		T.eq(DebugArgs.element("/egg fire", elements), "fire")
		T.eq(DebugArgs.element("/egg GRASS", elements), "grass")
		T.eq(DebugArgs.element("  /egg   plain ", elements), "plain")
	end)

	test("element: rejects missing, unknown and extra args", function()
		T.eq(DebugArgs.element("/egg", elements), nil)
		T.eq(DebugArgs.element("/egg water", elements), nil)
		T.eq(DebugArgs.element("/egg fire grass", elements), nil)
	end)

	test("seconds: accepts 1..100000", function()
		T.eq(DebugArgs.seconds("/warm 30"), 30)
		T.eq(DebugArgs.seconds("/warm 1"), 1)
		T.eq(DebugArgs.seconds("/warm 100000"), 100000)
		T.eq(DebugArgs.seconds("/warm 2.5"), 2.5)
	end)

	test("seconds: rejects out of range and garbage", function()
		T.eq(DebugArgs.seconds("/warm 0"), nil)
		T.eq(DebugArgs.seconds("/warm 0.5"), nil)
		T.eq(DebugArgs.seconds("/warm 100001"), nil)
		T.eq(DebugArgs.seconds("/warm -5"), nil)
		T.eq(DebugArgs.seconds("/warm abc"), nil)
		T.eq(DebugArgs.seconds("/warm 0x10"), nil)
		T.eq(DebugArgs.seconds("/warm nan"), nil)
		T.eq(DebugArgs.seconds("/warm inf"), nil)
		T.eq(DebugArgs.seconds("/warm"), nil)
		T.eq(DebugArgs.seconds("/warm 5 6"), nil)
	end)
end
