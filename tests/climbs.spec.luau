--!strict
local TestKit = require("./TestKit")
local Climbs = require("../src/shared/Logic/Climbs")

local function v(x: number, y: number, z: number)
	return { x = x, y = y, z = z }
end

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	test("risers: stacked steps of at most 2 studs, rising towards +z", function()
		local c = { kind = "steps", up = "+z", pos = v(0, 11, 0), size = v(10, 22, 22) }
		local r = Climbs.risers(c)
		T.eq(#r, 11)
		for i, b in r do
			T.near(b.size.y, 2 * i, 1e-9, "riser " .. i .. " height")
			T.near(b.pos.y - b.size.y / 2, 0, 1e-9, "riser " .. i .. " stands on the floor")
			T.near(b.size.z, 2, 1e-9, "tread")
			T.near(b.size.x, 10, 1e-9, "full width")
			T.near(b.pos.x, 0, 1e-9)
		end
		T.near(r[1].pos.z, -10, 1e-9, "first step at the low (-z) end")
		T.near(r[11].pos.z, 10, 1e-9, "last step at the high (+z) end")
		T.near(r[11].pos.y + r[11].size.y / 2, 22, 1e-9, "last step reaches the top")
	end)

	test("risers: uneven height splits into equal risers no taller than 2", function()
		local c = { kind = "steps", up = "-x", pos = v(50, 12.5, 0), size = v(25, 25, 16) }
		local r = Climbs.risers(c)
		T.eq(#r, 13)
		local prevTop = 0
		for _, b in r do
			local top = b.pos.y + b.size.y / 2
			T.truthy(top - prevTop <= 2 + 1e-9, "riser too tall")
			prevTop = top
			T.near(b.size.z, 16, 1e-9)
		end
		T.near(prevTop, 25, 1e-9)
		-- rising towards -x: the first (lowest) step is at the +x end
		T.truthy(r[1].pos.x > r[13].pos.x)
		T.near(r[1].pos.x + r[1].size.x / 2, 62.5, 1e-9)
		T.near(r[13].pos.x - r[13].size.x / 2, 37.5, 1e-9)
	end)

	test("riser rise and tread", function()
		local c = { kind = "steps", up = "+z", pos = v(0, 12.5, 0), size = v(16, 25, 25) }
		T.near(Climbs.riserHeight(c), 25 / 13, 1e-9)
		T.near(Climbs.tread(c), 25 / 13, 1e-9)
	end)

	test("ramp slope and wedge frame", function()
		local c = { kind = "ramp", up = "-x", pos = v(422, 11, 165), size = v(30, 22, 10) }
		T.near(Climbs.slopeDegrees(c), math.deg(math.atan(22 / 30)), 1e-9)
		local w = Climbs.wedge(c)
		T.eq(w.pos, v(422, 11, 165))
		-- WedgePart local axes: X = width, Y = height, Z = run with the tall end at local +Z
		T.eq(w.size, v(10, 22, 30))
		T.eq(w.highDir, v(-1, 0, 0))
	end)

	test("landing: where a climber steps off at the top", function()
		local steps = { kind = "steps", up = "+z", pos = v(0, 11, 0), size = v(10, 22, 22) }
		T.eq(Climbs.landing(steps), { pos = v(0, 22, 10), size = v(10, 0, 2) })
		local ramp = { kind = "ramp", up = "+x", pos = v(75, 11, 165), size = v(30, 22, 14) }
		T.eq(Climbs.landing(ramp), { pos = v(90, 22, 165), size = v(0, 0, 14) })
		local rope = { kind = "rope", pos = v(121, 25, 194), size = v(2, 50, 2) }
		T.eq(Climbs.landing(rope), { pos = v(121, 50, 194), size = v(2, 0, 2) })
	end)

	test("parts: risers for steps, the bounding box for ramps and ropes", function()
		local steps = { kind = "steps", up = "+z", pos = v(0, 11, 0), size = v(10, 22, 22) }
		T.eq(#Climbs.parts(steps), 11)
		local rope = { kind = "rope", pos = v(1, 2, 3), size = v(2, 4, 2) }
		T.eq(Climbs.parts(rope), { { pos = v(1, 2, 3), size = v(2, 4, 2) } })
	end)
end
