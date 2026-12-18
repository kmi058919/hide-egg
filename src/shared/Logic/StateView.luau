--!strict
-- What one player is told about their own eggs. Pure logic: reads the world through its public API only.

local StateView = {}

export type CarryView = { eggId: string, element: string, rankIndex: number, own: boolean }
export type EggView = { eggId: string, element: string, rankIndex: number, state: string, warmth: number }
export type View = { nestId: number?, carry: CarryView?, eggs: { EggView } }

function StateView.forPlayer(world: any, playerId: number): View
	local rec = world.players[playerId]
	local eggs: { EggView } = {}
	for _, egg in world:ownedEggs(playerId) do
		table.insert(eggs, {
			eggId = egg.id,
			element = egg.element,
			rankIndex = world:rankOf(egg),
			state = egg.state,
			warmth = egg.warmth,
		})
	end
	local carry: CarryView? = nil
	local c = world:carried(playerId)
	if c ~= nil then
		carry = { eggId = c.id, element = c.element, rankIndex = world:rankOf(c), own = c.ownerId == playerId }
	end
	return { nestId = if rec ~= nil then rec.nestId else nil, carry = carry, eggs = eggs }
end

return StateView
