--!strict
-- The three egg slots on the HUD, from the private State message. Pure logic: no Roblox APIs, no requires.

local Slots = {}

export type Slot = { eggId: string?, element: string?, rankIndex: number?, onBack: boolean, inNest: boolean }

local SIZE = 3

-- Slots are all the player's eggs (hidden, on the back or in the nest, as the server counts them)
-- plus a carried egg that is not theirs. Always returns SIZE entries.
function Slots.build(state: any): { Slot }
	local out: { Slot } = {}
	local carryId = state and state.carry and state.carry.eggId
	if state ~= nil then
		for _, egg in state.eggs or {} do
			if #out < SIZE then
				table.insert(out, {
					eggId = egg.eggId,
					element = egg.element,
					rankIndex = egg.rankIndex,
					onBack = egg.state == "back" or egg.eggId == carryId,
					inNest = egg.state == "nest",
				})
			end
		end
		local c = state.carry
		if c ~= nil and not c.own and #out < SIZE then
			table.insert(out, { eggId = c.eggId, element = c.element, rankIndex = c.rankIndex, onBack = true, inNest = false })
		end
	end
	while #out < SIZE do
		table.insert(out, { onBack = false, inNest = false })
	end
	return out
end

-- The small note under a full slot.
function Slots.note(slot: Slot): string
	if slot.eggId == nil then
		return ""
	elseif slot.onBack then
		return "ON BACK"
	elseif slot.inNest then
		return "NEST"
	end
	return ""
end

-- The nest panel's Store button shows only while the player carries an own egg.
function Slots.canStore(state: any): boolean
	local c = state and state.carry
	return c ~= nil and c.own == true
end

-- Eggs sitting in the nest, for the nest panel.
function Slots.nestEggs(state: any): { any }
	local out = {}
	for _, egg in (state and state.eggs) or {} do
		if egg.state == "nest" then
			table.insert(out, egg)
		end
	end
	return out
end

return Slots
