--!strict
-- Pure rule functions. No requires, no Roblox APIs; config is passed in.
local Rules = {}

-- Highest index i such that warmth >= thresholds[i] (minimum 1).
function Rules.rankIndex(warmth: number, thresholds: { number }): number
	local idx = 1
	for i, t in thresholds do
		if warmth >= t then
			idx = i
		end
	end
	return idx
end

-- x2 only when a fire/grass egg sits in a spot of the same element.
function Rules.warmRate(eggElement: string, spotElement: string): number
	if eggElement ~= "plain" and eggElement == spotElement then
		return 2
	end
	return 1
end

-- bands = {60, 40, 20, 8}: distance >= bands[1] -> 0 ... below bands[4] -> 4.
function Rules.pingBand(distance: number?, bands: { number }): number
	if distance == nil then
		return 0
	end
	for i, edge in bands do
		if distance >= edge then
			return i - 1
		end
	end
	return #bands
end

function Rules.carrySlow(rankIndex: number, config: { CARRY_SLOW: { number } }): number
	return config.CARRY_SLOW[rankIndex]
end

function Rules.shellsFor(rankIndex: number, config: { SHELLS_ON_FOUND: { number } }): number
	return config.SHELLS_ON_FOUND[rankIndex]
end

function Rules.holdValid(beganAt: number, endedAt: number, required: number, tolerance: number): boolean
	return endedAt >= beganAt and (endedAt - beganAt) >= required - tolerance
end

-- Trigger-end time for a hold: the recorded release if it is not before the start, else now.
function Rules.holdEnd(beganAt: number, endedAt: number?, now: number): number
	if endedAt ~= nil and endedAt >= beganAt then
		return endedAt
	end
	return now
end

function Rules.thresholds(
	config: { TEST_MODE: boolean, THRESHOLDS_TEST: { number }, THRESHOLDS_LAUNCH: { number } },
	isStudio: boolean
): { number }
	if isStudio or config.TEST_MODE then
		return config.THRESHOLDS_TEST
	end
	return config.THRESHOLDS_LAUNCH
end

return Rules
