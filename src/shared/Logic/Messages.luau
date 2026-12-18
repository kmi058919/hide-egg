--!strict
-- Turns world events and server errors into player-facing text. Pure logic: no Roblox APIs, no requires.

local Messages = {}

export type Message = { kind: string, text: string }

local RANKS = { "Normal", "Rare", "Epic", "Legend", "Mythic" }

local ERRORS: { [string]: string } = {
	carrying = "You are already carrying an egg",
	cooldown = "Not ready yet",
	immune = "That egg cannot be taken right now",
	locked = "You just dropped that egg",
	no_nest = "You have no nest",
	not_carrying = "You are not carrying an egg",
	not_dashing = "Not dashing",
	not_found = "Egg not found",
	not_in_nest = "That egg is not in your nest",
	not_own = "That is not your egg",
	self = "Not on yourself",
	slots_full = "Your egg slots are full",
	unknown_player = "Unknown player",
	unknown_spot = "Unknown hiding spot",
	bad_action = "Unknown action",
	not_available = "You cannot do that now",
	too_far = "Too far away",
	bad_args = "Invalid request",
	hold_too_short = "Hold the button longer",
}

local PING = { "Nothing nearby", "Far away", "Getting closer", "Close!", "Very close!" }

-- rankIndex is 1-based, as Rules.rankIndex returns it (1 = Normal .. 5 = Mythic).
function Messages.rankName(rankIndex: number?): string
	return RANKS[rankIndex or 1] or RANKS[1]
end

local function toast(text: string): Message
	return { kind = "toast", text = text }
end

local function banner(text: string): Message
	return { kind = "banner", text = text }
end

function Messages.forEvent(event: { [string]: any }, myUserId: number): Message?
	local t = event.type
	if t == "Error" then
		return toast(ERRORS[event.err] or "Something went wrong")
	elseif t == "EggFound" then
		if event.finderId == myUserId then
			return banner("You found an egg! " .. Messages.rankName(event.rankIndex))
		elseif event.originalOwnerId == myUserId then
			local shells = event.shells or 0
			if shells <= 0 then
				return banner("Your egg was found!")
			end
			return banner(string.format("Your egg was found! +%d shells", shells))
		end
	elseif t == "EggDropped" then
		if event.droppedBy == myUserId then
			return banner("You dropped the egg!")
		end
	elseif t == "EggClaimed" then
		if event.playerId == myUserId then
			return banner("Egg claimed! " .. Messages.rankName(event.rankIndex))
		end
	elseif t == "Hatched" then
		if event.playerId == myUserId then
			return banner("Hatched! " .. Messages.rankName(event.rankIndex))
		end
	elseif t == "RankUp" then
		if event.ownerId == myUserId then
			return toast("Your egg is now " .. Messages.rankName(event.rankIndex))
		end
	elseif t == "EggHidden" then
		if event.playerId == myUserId then
			return toast("Egg hidden")
		end
	elseif t == "FakeHide" then
		if event.playerId == myUserId then
			return toast("Fake hide!")
		end
	elseif t == "EggPicked" then
		if event.playerId == myUserId then
			return toast("Picked up an egg")
		end
	elseif t == "EggRecovered" or t == "EggRetrieved" then
		if event.playerId == myUserId then
			return toast("Got your egg back")
		end
	elseif t == "EggReturned" then
		if event.ownerId == myUserId then
			return toast("Your egg returned to you")
		end
	elseif t == "EggStored" then
		if event.playerId == myUserId then
			return toast("Egg stored in your nest")
		end
	elseif t == "EggTaken" then
		if event.playerId == myUserId then
			return toast("Egg on your back")
		end
	elseif t == "EggGiven" then
		if event.playerId == myUserId then
			return toast("You got an egg")
		end
	elseif t == "NestAssigned" then
		if event.playerId == myUserId then
			return toast("Nest " .. tostring(event.nestId) .. " is yours")
		end
	elseif t == "SearchEmpty" then
		if event.playerId == myUserId then
			if event.shell then
				return toast("Nothing here, but you found a shell!")
			elseif (event.coins or 0) > 0 then
				return toast(string.format("Nothing here, but you found %d coins", event.coins))
			end
			return toast("Nothing here")
		end
	elseif t == "Ping" then
		if event.playerId == myUserId then
			return toast(PING[(event.band or 0) + 1] or PING[1])
		end
	end
	return nil
end

return Messages
