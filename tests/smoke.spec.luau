--!strict
local TestKit = require("./TestKit")

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	test("kit works", function()
		T.eq(1 + 1, 2)
	end)
end
