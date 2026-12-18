--!strict
-- Climb geometry from SpotLayout climb records. Pure logic: no Roblox APIs, no requires.
-- A climb's pos/size is its axis-aligned bounding box; `up` names the horizontal direction it rises
-- towards (steps and ramps). Ropes are plain boxes built as TrussParts.

export type Vec3 = { x: number, y: number, z: number }
export type Box = { pos: Vec3, size: Vec3 }
type Climb = { kind: string, pos: Vec3, size: Vec3, up: string? }

local Climbs = {}

Climbs.MAX_RISE = 2 -- studs per step: a default humanoid walks or hops up these
Climbs.MAX_RAMP_DEGREES = 40

-- axis: the run axis; side: the width axis; sign: +1 when the climb rises towards +axis.
local DIRS: { [string]: { axis: string, side: string, sign: number } } = {
	["+x"] = { axis = "x", side = "z", sign = 1 },
	["-x"] = { axis = "x", side = "z", sign = -1 },
	["+z"] = { axis = "z", side = "x", sign = 1 },
	["-z"] = { axis = "z", side = "x", sign = -1 },
}

local function dirOf(c: Climb)
	local d = DIRS[c.up or ""]
	assert(d ~= nil, "climb needs up = +x, -x, +z or -z")
	return d
end

local function vec(t: { [string]: number }): Vec3
	return { x = t.x or 0, y = t.y or 0, z = t.z or 0 }
end

local function top(c: Climb): number
	return c.pos.y + c.size.y / 2
end

local function count(c: Climb): number
	return math.max(1, math.ceil(c.size.y / Climbs.MAX_RISE - 1e-9))
end

function Climbs.riserHeight(c: Climb): number
	return c.size.y / count(c)
end

function Climbs.tread(c: Climb): number
	return (c.size :: any)[dirOf(c).axis] / count(c)
end

-- Steps as columns standing on the floor, each one riser taller than the last, from the low end up.
function Climbs.risers(c: Climb): { Box }
	local d = dirOf(c)
	local n = count(c)
	local rise = c.size.y / n
	local run = (c.size :: any)[d.axis]
	local tread = run / n
	local bottom = c.pos.y - c.size.y / 2
	local lowEnd = (c.pos :: any)[d.axis] - d.sign * run / 2
	local out: { Box } = {}
	for i = 1, n do
		local h = rise * i
		local pos = { y = bottom + h / 2, [d.axis] = lowEnd + d.sign * (i - 0.5) * tread, [d.side] = (c.pos :: any)[d.side] }
		local size = { y = h, [d.axis] = tread, [d.side] = (c.size :: any)[d.side] }
		table.insert(out, { pos = vec(pos), size = vec(size) })
	end
	return out
end

function Climbs.slopeDegrees(c: Climb): number
	return math.deg(math.atan(c.size.y / (c.size :: any)[dirOf(c).axis]))
end

-- How to place a WedgePart: its local X is the width, Y the height, Z the run, and the tall end is at
-- local +Z, which must point along highDir (so CFrame.lookAt(pos, pos - highDir)).
function Climbs.wedge(c: Climb): { pos: Vec3, size: Vec3, highDir: Vec3 }
	local d = dirOf(c)
	return {
		pos = vec({ x = c.pos.x, y = c.pos.y, z = c.pos.z }),
		size = vec({ x = (c.size :: any)[d.side], y = c.size.y, z = (c.size :: any)[d.axis] }),
		highDir = vec({ [d.axis] = d.sign }),
	}
end

-- The flat area at the top where a climber steps off (zero height, at the top).
function Climbs.landing(c: Climb): Box
	if c.kind == "rope" then
		return { pos = vec({ x = c.pos.x, y = top(c), z = c.pos.z }), size = vec({ x = c.size.x, z = c.size.z }) }
	end
	local d = dirOf(c)
	local highEnd = (c.pos :: any)[d.axis] + d.sign * (c.size :: any)[d.axis] / 2
	local depth = if c.kind == "steps" then Climbs.tread(c) else 0
	local pos = { y = top(c), [d.axis] = highEnd - d.sign * depth / 2, [d.side] = (c.pos :: any)[d.side] }
	local size = { [d.axis] = depth, [d.side] = (c.size :: any)[d.side] }
	return { pos = vec(pos), size = vec(size) }
end

-- The solid boxes a climb is built from (a ramp's wedge lies inside its bounding box).
function Climbs.parts(c: Climb): { Box }
	if c.kind == "steps" then
		return Climbs.risers(c)
	end
	return { { pos = c.pos, size = c.size } }
end

return Climbs
