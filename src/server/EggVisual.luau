--!nonstrict
-- The one place that knows how an egg looks: element colours and the ellipsoid part.

local EggVisual = {}

local COLORS = {
	fire = Color3.fromHex("#FF7A1A"),
	grass = Color3.fromHex("#37C25C"),
	plain = Color3.fromHex("#B8B4CC"),
}

function EggVisual.color(element: string): Color3
	return COLORS[element] or COLORS.plain
end

-- An unanchored-by-default, non-colliding ellipsoid (Block part with a Sphere mesh).
function EggVisual.makePart(element: string): Part
	local part = Instance.new("Part")
	part.Size = Vector3.new(1.2, 1.6, 1.2)
	part.Color = EggVisual.color(element)
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

return EggVisual
