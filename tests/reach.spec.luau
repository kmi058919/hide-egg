--!strict
local TestKit = require("./TestKit")
local Reach = require("../src/shared/Logic/Reach")
local SpotLayout = require("../src/shared/Logic/SpotLayout")

local PROMPT_RANGE = 8 -- prompts activate at 10; leave margin
local SERVER_RANGE = 12
local HRP_HEIGHT = 3

local function dist(a: any, b: any): number
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Positions a standing HRP can take: on the floor at least 1 stud outside the box, or on top of it.
local function standable(spot: any): { any }
	local out = {}
	local hx, hy, hz = spot.size.x / 2, spot.size.y / 2, spot.size.z / 2
	local top = spot.pos.y + hy
	for x = spot.pos.x - hx - 14, spot.pos.x + hx + 14, 0.5 do
		for z = spot.pos.z - hz - 14, spot.pos.z + hz + 14, 0.5 do
			local insideX = math.abs(x - spot.pos.x) <= hx
			local insideZ = math.abs(z - spot.pos.z) <= hz
			if insideX and insideZ then
				table.insert(out, { x = x, y = top + HRP_HEIGHT, z = z })
			elseif math.abs(x - spot.pos.x) >= hx + 1 or math.abs(z - spot.pos.z) >= hz + 1 then
				table.insert(out, { x = x, y = HRP_HEIGHT, z = z })
			end
		end
	end
	return out
end

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	test("closestPointDistance is zero inside, measured to the surface outside", function()
		local spot = { pos = { x = 0, y = 10, z = 0 }, size = { x = 4, y = 20, z = 4 } }
		T.eq(Reach.closestPointDistance(spot, { x = 0, y = 10, z = 0 }), 0)
		T.eq(Reach.closestPointDistance(spot, { x = 5, y = 10, z = 0 }), 3)
		T.eq(Reach.closestPointDistance(spot, { x = 5, y = 24, z = 0 }), 5)
	end)

	for _, spot in SpotLayout.spots do
		test("reachable: " .. spot.id, function()
			local point = Reach.promptPoint(spot)
			local found = false
			for _, p in standable(spot) do
				if dist(p, point) <= PROMPT_RANGE and Reach.closestPointDistance(spot, p) <= SERVER_RANGE then
					found = true
					break
				end
			end
			T.truthy(found, spot.id .. " has no standable position within reach of its prompt")
		end)
	end
end
