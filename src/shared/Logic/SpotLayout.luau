--!strict
-- Grey-box layout as pure data. Units are studs, Y up, floor at y = 0.
-- pos is the centre of the box (spots, door, climbs); nests have no box, pos is the floor point.
-- Living room: x 0..260, z 0..200. Kids' room: x 260..460, z 0..180 (side by side on X).
-- They share the wall at x = 260, joined by one door.

export type Vec3 = { x: number, y: number, z: number }

export type SpotDef = {
	id: string,
	room: "living" | "kids",
	kind: string,
	element: "plain" | "fire" | "grass",
	openTime: number,
	climb: boolean,
	pos: Vec3,
	size: Vec3,
}

export type NestDef = { id: number, pos: Vec3, facing: Vec3 }

-- pos/size: the climb's bounding box. up: the direction steps and ramps rise towards (Climbs builds them).
export type ClimbDef = { pos: Vec3, size: Vec3, kind: "steps" | "ramp" | "rope", up: ("+x" | "-x" | "+z" | "-z")? }

local function v(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end

local function spot(
	id: string,
	room: "living" | "kids",
	kind: string,
	element: "plain" | "fire" | "grass",
	openTime: number,
	climb: boolean,
	pos: Vec3,
	size: Vec3
): SpotDef
	return {
		id = id,
		room = room,
		kind = kind,
		element = element,
		openTime = openTime,
		climb = climb,
		pos = pos,
		size = size,
	}
end

local SpotLayout = {}

SpotLayout.rooms = {
	living = { min = v(0, 0, 0), max = v(260, 120, 200) },
	kids = { min = v(260, 0, 0), max = v(460, 120, 180) },
}

SpotLayout.door = { pos = v(260, 24, 100), size = v(4, 48, 28) }

SpotLayout.spots = {
	-- Living room: fire (heat sources)
	spot("liv_radiator", "living", "radiator", "fire", 1, false, v(6, 14, 50), v(4, 24, 30)),
	spot("liv_heater_vent", "living", "heater_vent", "fire", 2, false, v(120, 4, 6), v(20, 2, 6)),
	spot("liv_hearth", "living", "fireplace_hearth", "fire", 2, false, v(210, 8, 8), v(24, 14, 10)),
	spot("liv_lamp", "living", "floor_lamp", "fire", 1, false, v(40, 6, 170), v(8, 12, 8)),
	-- Living room: grass (plants)
	spot("liv_plant", "living", "plant_pot", "grass", 1, false, v(240, 10, 30), v(12, 20, 12)),
	spot("liv_fern", "living", "fern_stand", "grass", 2, false, v(20, 12, 95), v(10, 24, 10)),
	spot("liv_window_plant", "living", "window_planter", "grass", 4, true, v(130, 45, 194), v(16, 8, 8)),
	-- Living room: plain
	spot("liv_sofa_cushion", "living", "cushion", "plain", 2, true, v(100, 18, 165), v(20, 8, 20)),
	spot("liv_sofa_gap", "living", "sofa_gap", "plain", 4, true, v(150, 16, 185), v(14, 8, 10)),
	spot("liv_slipper", "living", "slipper", "plain", 1, false, v(70, 3, 100), v(8, 6, 14)),
	spot("liv_rug_fold", "living", "rug_fold", "plain", 1, false, v(170, 2, 60), v(24, 4, 16)),
	spot("liv_coffee_drawer", "living", "drawer", "plain", 2, false, v(130, 10, 112), v(16, 8, 10)),
	spot("liv_book_gap", "living", "book_gap", "plain", 4, true, v(10, 50, 150), v(8, 10, 12)),
	spot("liv_curtain_rail", "living", "curtain_rail", "plain", 4, true, v(30, 100, 196), v(20, 4, 4)),
	spot("liv_shelf_top", "living", "shelf_top", "plain", 2, true, v(230, 60, 150), v(24, 4, 14)),
	spot("liv_shoe_rack", "living", "shoe_rack", "plain", 1, false, v(240, 4, 100), v(16, 8, 10)),
	-- Kids' room: fire
	spot("kid_nightlight", "kids", "nightlight_lamp", "fire", 1, false, v(300, 12, 25), v(6, 10, 6)),
	spot("kid_heater", "kids", "heater", "fire", 2, false, v(440, 6, 80), v(10, 12, 20)),
	-- Kids' room: grass
	spot("kid_planter", "kids", "planter", "grass", 1, false, v(330, 8, 160), v(14, 14, 10)),
	spot("kid_terrarium", "kids", "terrarium", "grass", 2, true, v(400, 16, 165), v(14, 12, 12)),
	spot("kid_loft_plant", "kids", "plant_pot", "grass", 4, true, v(430, 40, 150), v(10, 10, 10)),
	-- Kids' room: plain
	spot("kid_toy_box", "kids", "toy_box", "plain", 2, false, v(320, 12, 120), v(24, 20, 16)),
	spot("kid_teddy", "kids", "teddy_bear", "plain", 1, false, v(350, 10, 60), v(14, 18, 12)),
	spot("kid_block_pile", "kids", "block_pile", "plain", 1, false, v(380, 6, 100), v(16, 12, 16)),
	spot("kid_bed_pillow", "kids", "pillow", "plain", 2, true, v(420, 22, 40), v(18, 6, 12)),
	spot("kid_bed_canopy", "kids", "bed_canopy", "plain", 4, true, v(440, 60, 30), v(14, 6, 14)),
	spot("kid_drawer", "kids", "drawer", "plain", 2, false, v(300, 10, 70), v(14, 8, 10)),
	spot("kid_dollhouse", "kids", "dollhouse", "plain", 2, false, v(290, 14, 150), v(20, 24, 16)),
	spot("kid_pencil_cup", "kids", "pencil_cup", "plain", 4, true, v(420, 50, 130), v(8, 10, 8)),
	spot("kid_slipper", "kids", "slipper", "plain", 1, false, v(330, 3, 20), v(8, 6, 14)),
} :: { SpotDef }

-- Nests sit on the baseboard (y = 0) against a wall, facing into the room.
SpotLayout.nests = {
	{ id = 1, pos = v(2, 0, 30), facing = v(1, 0, 0) },
	{ id = 2, pos = v(2, 0, 110), facing = v(1, 0, 0) },
	{ id = 3, pos = v(100, 0, 2), facing = v(0, 0, 1) },
	{ id = 4, pos = v(258, 0, 40), facing = v(-1, 0, 0) },
	{ id = 5, pos = v(258, 0, 160), facing = v(-1, 0, 0) },
	{ id = 6, pos = v(262, 0, 150), facing = v(1, 0, 0) },
	{ id = 7, pos = v(350, 0, 2), facing = v(0, 0, 1) },
	{ id = 8, pos = v(458, 0, 40), facing = v(-1, 0, 0) },
	{ id = 9, pos = v(458, 0, 140), facing = v(-1, 0, 0) },
	{ id = 10, pos = v(360, 0, 178), facing = v(0, 0, -1) },
} :: { NestDef }

-- The nest pad: an 8x8 mat on the floor, a little way into the room from the nest point.
function SpotLayout.nestPad(nest: NestDef): { pos: Vec3, size: Vec3 }
	return {
		pos = v(nest.pos.x + nest.facing.x * 4, 0.5, nest.pos.z + nest.facing.z * 4),
		size = v(8, 1, 8),
	}
end

-- Floor point where the player's character appears: in front of the pad, not on it, so arriving
-- never touches the pad (touching only claims a carried non-own egg).
function SpotLayout.spawnPoint(nest: NestDef): Vec3
	return v(nest.pos.x + nest.facing.x * 10, 0, nest.pos.z + nest.facing.z * 10)
end

-- Every climb spot has one climb whose top lands at its top face (tests/layout.spec.luau):
-- steps of <= 2-stud risers (book stairs), ramps of <= 40 deg (ruler ramps), ropes as TrussParts.
SpotLayout.climbs = {
	-- Living room
	{ kind = "ramp", up = "+x", pos = v(75, 11, 165), size = v(30, 22, 14) }, -- liv_sofa_cushion
	{ kind = "steps", up = "+z", pos = v(150, 10, 170), size = v(14, 20, 20) }, -- liv_sofa_gap
	{ kind = "rope", pos = v(121, 25, 194), size = v(2, 50, 2) }, -- liv_window_plant
	{ kind = "rope", pos = v(15, 28, 150), size = v(2, 56, 2) }, -- liv_book_gap
	{ kind = "rope", pos = v(30, 51, 193), size = v(2, 102, 2) }, -- liv_curtain_rail
	{ kind = "steps", up = "+z", pos = v(225, 31, 112), size = v(12, 62, 62) }, -- liv_shelf_top
	-- Kids' room
	{ kind = "ramp", up = "-x", pos = v(422, 11, 165), size = v(30, 22, 10) }, -- kid_terrarium
	{ kind = "rope", pos = v(436, 23, 150), size = v(2, 46, 2) }, -- kid_loft_plant
	{ kind = "rope", pos = v(418, 28, 125), size = v(2, 56, 2) }, -- kid_pencil_cup
	{ kind = "steps", up = "-z", pos = v(420, 12.5, 58.5), size = v(16, 25, 25) }, -- kid_bed_pillow
	{ kind = "rope", pos = v(444, 31, 38), size = v(2, 62, 2) }, -- kid_bed_canopy
} :: { ClimbDef }

return SpotLayout
