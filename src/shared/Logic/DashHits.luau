--!strict
-- Chooses dash hit targets from server positions. Pure logic: no Roblox APIs, no requires.

local DashHits = {}

export type Vec3 = { x: number, y: number, z: number }
export type Candidate = { id: number, pos: Vec3 }

-- Candidates within radius of origin, excluding the dasher and anyone in alreadyHit.
function DashHits.pick(
	origin: Vec3,
	candidates: { Candidate },
	radius: number,
	alreadyHit: { [number]: boolean },
	dasherId: number
): { Candidate }
	local out: { Candidate } = {}
	for _, c in candidates do
		if c.id ~= dasherId and not alreadyHit[c.id] then
			local dx, dy, dz = c.pos.x - origin.x, c.pos.y - origin.y, c.pos.z - origin.z
			if dx * dx + dy * dy + dz * dz <= radius * radius then
				table.insert(out, c)
			end
		end
	end
	return out
end

return DashHits
