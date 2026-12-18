--!nonstrict
-- Builds the grey-box map from SpotLayout data. All parts are anchored.

local Reach = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Logic.Reach)

local MapBuilder = {}

local WALL_THICKNESS = 2
local WALL_COLOR = Color3.fromRGB(190, 190, 190)
local FLOOR_COLOR = Color3.fromRGB(150, 150, 150)
local ELEMENT_COLOR = {
	plain = Color3.fromRGB(170, 170, 170),
	fire = Color3.fromRGB(214, 140, 90),
	grass = Color3.fromRGB(120, 180, 110),
}

local function box(parent: Instance, name: string, centre: Vector3, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = centre
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A box between two corner points.
local function span(parent: Instance, name: string, lo: Vector3, hi: Vector3, color: Color3): Part
	return box(parent, name, (lo + hi) / 2, hi - lo, color)
end

local function vec(v): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function addPrompt(anchor: Attachment, name: string, actionText: string, key: Enum.KeyCode, openTime: number)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = actionText
	prompt.ObjectText = anchor.Parent.Parent.Name
	prompt.KeyboardKeyCode = key
	prompt.HoldDuration = openTime
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 10
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Enabled = true
	prompt.Parent = anchor
end

local function buildRooms(layout, parent: Instance)
	local h = layout.rooms.living.max.y
	local living, kids = layout.rooms.living, layout.rooms.kids
	local t = WALL_THICKNESS

	span(parent, "Floor_living", Vector3.new(living.min.x, -1, living.min.z), Vector3.new(living.max.x, 0, living.max.z), FLOOR_COLOR)
	span(parent, "Floor_kids", Vector3.new(kids.min.x, -1, kids.min.z), Vector3.new(kids.max.x, 0, kids.max.z), FLOOR_COLOR)

	-- Outer walls, centred on the room boundary lines.
	span(parent, "Wall_living_west", Vector3.new(-t / 2, 0, 0), Vector3.new(t / 2, h, living.max.z), WALL_COLOR)
	span(parent, "Wall_living_south", Vector3.new(0, 0, -t / 2), Vector3.new(living.max.x, h, t / 2), WALL_COLOR)
	span(parent, "Wall_living_north", Vector3.new(0, 0, living.max.z - t / 2), Vector3.new(living.max.x, h, living.max.z + t / 2), WALL_COLOR)
	span(parent, "Wall_kids_south", Vector3.new(kids.min.x, 0, -t / 2), Vector3.new(kids.max.x, h, t / 2), WALL_COLOR)
	span(parent, "Wall_kids_north", Vector3.new(kids.min.x, 0, kids.max.z - t / 2), Vector3.new(kids.max.x, h, kids.max.z + t / 2), WALL_COLOR)
	span(parent, "Wall_kids_east", Vector3.new(kids.max.x - t / 2, 0, 0), Vector3.new(kids.max.x + t / 2, h, kids.max.z), WALL_COLOR)

	-- Shared wall with a door opening.
	local door = layout.door
	local x0, x1 = door.pos.x - t / 2, door.pos.x + t / 2
	local doorLo, doorHi = door.pos.z - door.size.z / 2, door.pos.z + door.size.z / 2
	local doorTop = door.pos.y + door.size.y / 2
	span(parent, "Wall_shared_a", Vector3.new(x0, 0, 0), Vector3.new(x1, h, doorLo), WALL_COLOR)
	span(parent, "Wall_shared_b", Vector3.new(x0, 0, doorHi), Vector3.new(x1, h, living.max.z), WALL_COLOR)
	span(parent, "Wall_shared_lintel", Vector3.new(x0, doorTop, doorLo), Vector3.new(x1, h, doorHi), WALL_COLOR)
	-- The door itself is an open frame marker: visible, not solid.
	local marker = box(parent, "Door", vec(door.pos), vec(door.size), Color3.fromRGB(120, 90, 60))
	marker.Transparency = 0.6
	marker.CanCollide = false
end

local function buildClimbs(layout, parent: Instance)
	for i, c in layout.climbs do
		local name = "Climb_" .. c.kind .. "_" .. i
		if c.kind == "rope" then
			local truss = Instance.new("TrussPart")
			truss.Name = name
			truss.Anchored = true
			truss.Size = vec(c.size)
			truss.Position = vec(c.pos)
			truss.Parent = parent
		else
			-- Ramps are plain boxes in the grey-box pass.
			box(parent, name, vec(c.pos), vec(c.size), Color3.fromRGB(135, 135, 150))
		end
	end
end

local function buildSpots(layout, parent: Instance)
	local models = {}
	for _, s in layout.spots do
		local model = Instance.new("Model")
		model.Name = "Spot_" .. s.id
		model:SetAttribute("SpotId", s.id)
		model:SetAttribute("Element", s.element)
		model:SetAttribute("OpenTime", s.openTime)
		local body = box(model, "Body", vec(s.pos), vec(s.size), ELEMENT_COLOR[s.element])
		model.PrimaryPart = body
		-- Prompts hang on a reachable point of the surface, not the box centre.
		local anchor = Instance.new("Attachment")
		anchor.Name = "PromptPoint"
		anchor.WorldPosition = vec(Reach.promptPoint(s))
		anchor.Parent = body
		addPrompt(anchor, "Search", "Search", Enum.KeyCode.E, s.openTime)
		addPrompt(anchor, "Hide", "Hide egg", Enum.KeyCode.E, s.openTime)
		addPrompt(anchor, "Fake", "Fake hide", Enum.KeyCode.F, s.openTime)
		model.Parent = parent
		models[s.id] = model
	end
	return models
end

local function buildNests(layout, parent: Instance)
	local parts = {}
	for _, n in layout.nests do
		-- Nest points sit against a wall: put the pad a little way into the room.
		local centre = vec(n.pos) + vec(n.facing) * 4 + Vector3.new(0, 0.5, 0)
		local pad = box(parent, "Nest_" .. n.id, centre, Vector3.new(8, 1, 8), Color3.fromRGB(205, 190, 150))
		pad.CanCollide = false
		pad:SetAttribute("NestId", n.id)

		local gui = Instance.new("BillboardGui")
		gui.Name = "Nameplate"
		gui.Size = UDim2.fromOffset(120, 30)
		gui.StudsOffset = Vector3.new(0, 4, 0)
		gui.AlwaysOnTop = true
		gui.Parent = pad
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.5
		label.Text = "Nest " .. n.id
		label.Parent = gui
		parts[n.id] = pad
	end
	return parts
end

function MapBuilder.build(layout)
	local root = Instance.new("Folder")
	root.Name = "Map"
	buildRooms(layout, root)
	buildClimbs(layout, root)
	local spotModels = buildSpots(layout, root)
	local nestParts = buildNests(layout, root)
	root.Parent = workspace
	return { spotModels = spotModels, nestParts = nestParts }
end

return MapBuilder
