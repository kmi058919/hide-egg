--!strict
-- Where a spot's prompt sits and how far a player is from a spot. Pure logic: no Roblox APIs, no requires.
-- Spot boxes are axis-aligned; pos is the box centre, size the full extents.

export type Vec3 = { x: number, y: number, z: number }
type Box = { pos: Vec3, size: Vec3, climb: boolean?, room: string? }

local HRP_HEIGHT = 3 -- a standing HumanoidRootPart is about this far above what it stands on

-- Floor-level point inside each room that spots face towards (centres of SpotLayout.rooms).
local ROOM_CENTRE = {
	living = { x = 130, z = 100 },
	kids = { x = 360, z = 90 },
}

local function clamp(v: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, v))
end

local Reach = {}

-- Nearest point of the box to `pos` (pos itself when inside).
local function closest(spot: Box, pos: Vec3): Vec3
	local h = { x = spot.size.x / 2, y = spot.size.y / 2, z = spot.size.z / 2 }
	return {
		x = clamp(pos.x, spot.pos.x - h.x, spot.pos.x + h.x),
		y = clamp(pos.y, spot.pos.y - h.y, spot.pos.y + h.y),
		z = clamp(pos.z, spot.pos.z - h.z, spot.pos.z + h.z),
	}
end

function Reach.closestPointDistance(spot: Box, pos: Vec3): number
	local c = closest(spot, pos)
	local dx, dy, dz = pos.x - c.x, pos.y - c.y, pos.z - c.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- A point on the box surface on the room-facing side, at a height a player standing nearby can reach:
-- HRP height for ground spots, the top face for climb spots (the player stands on top).
function Reach.promptPoint(spot: Box): Vec3
	local centre = ROOM_CENTRE[spot.room or "living"] or ROOM_CENTRE.living
	local top = spot.pos.y + spot.size.y / 2
	local bottom = spot.pos.y - spot.size.y / 2
	local y = if spot.climb then top else clamp(HRP_HEIGHT, bottom, top)
	local c = closest(spot, { x = centre.x, y = y, z = centre.z })
	return { x = c.x, y = y, z = c.z }
end

return Reach
