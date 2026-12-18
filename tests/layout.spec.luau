--!strict
local TestKit = require("./TestKit")
local SpotLayout = require("../src/shared/Logic/SpotLayout")
local Reach = require("../src/shared/Logic/Reach")

local function inside(p: SpotLayout.Vec3, room: { min: SpotLayout.Vec3, max: SpotLayout.Vec3 }): boolean
	return p.x >= room.min.x
		and p.x <= room.max.x
		and p.y >= room.min.y
		and p.y <= room.max.y
		and p.z >= room.min.z
		and p.z <= room.max.z
end

local function dist(a: SpotLayout.Vec3, b: SpotLayout.Vec3): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

local function dist2d(a: SpotLayout.Vec3, b: SpotLayout.Vec3): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

-- Two axis-aligned boxes share interior volume.
local function overlaps(a: any, b: any): boolean
	for _, k in { "x", "y", "z" } do
		if math.abs(a.pos[k] - b.pos[k]) >= (a.size[k] + b.size[k]) / 2 then
			return false
		end
	end
	return true
end

return function(test: (name: string, fn: () -> ()) -> (), T: typeof(TestKit))
	local spots = SpotLayout.spots

	test("30 spots with 6 fire, 6 grass, 18 plain", function()
		local counts = { plain = 0, fire = 0, grass = 0 }
		for _, s in spots do
			counts[s.element] += 1
		end
		T.eq(#spots, 30)
		T.eq(counts, { plain = 18, fire = 6, grass = 6 })
	end)

	test("spot ids are unique", function()
		local seen: { [string]: boolean } = {}
		for _, s in spots do
			T.truthy(not seen[s.id], "duplicate id " .. s.id)
			seen[s.id] = true
		end
	end)

	test("openTime is 1, 2 or 4 and 4 s spots are climb spots", function()
		for _, s in spots do
			T.truthy(s.openTime == 1 or s.openTime == 2 or s.openTime == 4, s.id)
			if s.openTime == 4 then
				T.truthy(s.climb, s.id .. " (4 s) must be climb")
			end
		end
	end)

	test("climb spots are raised and reachable via a climb", function()
		for _, s in spots do
			if s.climb then
				T.truthy(s.pos.y >= 15, s.id .. " should be raised")
				local reachable = false
				for _, c in SpotLayout.climbs do
					if dist2d(c.pos, s.pos) <= 50 and c.pos.y + c.size.y / 2 >= s.pos.y - 5 then
						reachable = true
					end
				end
				T.truthy(reachable, s.id .. " has no climb in reach")
			else
				T.truthy(s.pos.y < 15, s.id .. " should be on the floor")
			end
		end
	end)

	test("every spot lies inside its room", function()
		for _, s in spots do
			T.truthy(inside(s.pos, SpotLayout.rooms[s.room]), s.id)
		end
	end)

	test("kinds and elements fit their place", function()
		for _, s in spots do
			if s.element == "fire" then
				T.truthy(
					s.kind == "radiator"
						or s.kind == "heater_vent"
						or s.kind == "fireplace_hearth"
						or s.kind == "floor_lamp"
						or s.kind == "nightlight_lamp"
						or s.kind == "heater",
					s.id
				)
			elseif s.element == "grass" then
				T.truthy(
					s.kind == "plant_pot"
						or s.kind == "fern_stand"
						or s.kind == "window_planter"
						or s.kind == "planter"
						or s.kind == "terrarium",
					s.id
				)
			end
		end
	end)

	test("no two spots closer than 8 studs", function()
		for i = 1, #spots do
			for j = i + 1, #spots do
				T.truthy(
					dist(spots[i].pos, spots[j].pos) >= 8,
					spots[i].id .. " too close to " .. spots[j].id
				)
			end
		end
	end)

	test("10 nests with unique ids on the baseboard, spread over both rooms", function()
		T.eq(#SpotLayout.nests, 10)
		local seen: { [number]: boolean } = {}
		local perRoom = { living = 0, kids = 0 }
		for _, n in SpotLayout.nests do
			T.truthy(not seen[n.id], "duplicate nest " .. n.id)
			seen[n.id] = true
			T.eq(n.pos.y, 0)
			local room = if inside(n.pos, SpotLayout.rooms.living) and n.pos.x < 260
				then "living"
				else "kids"
			T.truthy(inside(n.pos, SpotLayout.rooms[room]), "nest " .. n.id .. " outside rooms")
			perRoom[room] += 1
			-- faces into the room: the point just ahead is still inside the same room
			local ahead = {
				x = n.pos.x + n.facing.x * 10,
				y = n.pos.y,
				z = n.pos.z + n.facing.z * 10,
			}
			T.truthy(inside(ahead, SpotLayout.rooms[room]), "nest " .. n.id .. " faces a wall")
		end
		T.truthy(perRoom.living >= 4 and perRoom.kids >= 4, "nests spread over both rooms")
	end)

	test("nest pads sit in front of the wall; spawns are off the pad but near it", function()
		local NEST_REACH = 12 -- Interact's nest action range (closest point of the pad)
		local PANEL_SHOW = 10 -- NestPanel shows within this distance of the pad centre
		local HRP = 3
		for _, n in SpotLayout.nests do
			local pad = SpotLayout.nestPad(n)
			T.eq(pad.size, { x = 8, y = 1, z = 8 }, "nest " .. n.id)
			T.eq(pad.pos.y, 0.5, "pad rests on the floor")
			local sp = SpotLayout.spawnPoint(n)
			T.eq(sp, { x = n.pos.x + n.facing.x * 10, y = 0, z = n.pos.z + n.facing.z * 10 }, "nest " .. n.id)
			local room = if n.pos.x < 260 then "living" else "kids"
			T.truthy(inside(sp, SpotLayout.rooms[room]), "spawn of nest " .. n.id .. " outside its room")
			-- standing at the spawn does not touch the pad (character half-width about 2)
			local gap = math.max(math.abs(sp.x - pad.pos.x) - pad.size.x / 2, math.abs(sp.z - pad.pos.z) - pad.size.z / 2)
			T.truthy(gap >= 2, "spawn of nest " .. n.id .. " touches the pad")
			local hrp = { x = sp.x, y = HRP, z = sp.z }
			T.truthy(Reach.closestPointDistance(pad, hrp) <= NEST_REACH, "nest " .. n.id .. " actions out of reach")
			T.truthy(dist(hrp, pad.pos) <= PANEL_SHOW, "nest " .. n.id .. " panel hidden at spawn")
			-- nothing solid stands on the spawn
			local body = { pos = { x = sp.x, y = HRP, z = sp.z }, size = { x = 4, y = 5, z = 4 } }
			for _, s in spots do
				T.truthy(not overlaps(body, s), "spawn of nest " .. n.id .. " inside " .. s.id)
			end
		end
	end)

	test("every box rests on or above the floor", function()
		for _, s in spots do
			T.truthy(s.pos.y - s.size.y / 2 >= 0, s.id .. " dips below the floor")
		end
		for i, c in SpotLayout.climbs do
			T.truthy(c.pos.y - c.size.y / 2 >= 0, "climb " .. i .. " dips below the floor")
		end
		local d = SpotLayout.door
		T.truthy(d.pos.y - d.size.y / 2 >= 0, "door dips below the floor")
	end)

	test("a fire spot is within 30 studs of nest 1", function()
		local nest1
		for _, n in SpotLayout.nests do
			if n.id == 1 then
				nest1 = n
			end
		end
		T.truthy(nest1 ~= nil, "nest 1 exists")
		local near = false
		for _, s in spots do
			if s.element == "fire" and dist(s.pos, nest1.pos) <= 30 then
				near = true
			end
		end
		T.truthy(near, "no fire spot near nest 1")
	end)

	test("rooms are side by side and the door sits in the shared wall", function()
		T.eq(SpotLayout.rooms.living.max.x, SpotLayout.rooms.kids.min.x)
		T.eq(SpotLayout.door.pos.x, SpotLayout.rooms.living.max.x)
		T.truthy(SpotLayout.door.pos.z >= 0 and SpotLayout.door.pos.z <= 180)
		for _, c in SpotLayout.climbs do
			T.truthy(c.kind == "steps" or c.kind == "ramp" or c.kind == "rope")
		end
	end)
end
