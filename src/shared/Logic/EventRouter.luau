--!strict
-- Decides who may see a world event. Pure logic: no Roblox APIs, no requires.
-- Hidden eggs are secret: only events about eggs that are visible in the world broadcast.

local EventRouter = {}

local RECIPIENT_FIELDS = { "playerId", "ownerId", "finderId", "originalOwnerId", "droppedBy" }

local BROADCAST = {
	EggDropped = true,
	EggRemoved = true,
	EggReturned = true,
	EggPicked = true,
	EggRecovered = true,
}

function EventRouter.recipients(event: { [string]: any }): { number }
	local out: { number } = {}
	local seen: { [number]: boolean } = {}
	for _, field in RECIPIENT_FIELDS do
		local id = event[field]
		if type(id) == "number" and not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	return out
end

function EventRouter.isBroadcast(event: { [string]: any }): boolean
	return BROADCAST[event.type] == true
end

return EventRouter
