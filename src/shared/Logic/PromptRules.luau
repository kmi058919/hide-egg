--!strict
-- Which spot prompts a client shows, from its private State. Pure logic: no Roblox APIs, no requires.

local PromptRules = {}

-- "none" | "own" | "other"
function PromptRules.carryKind(state: any): string
	local c = state and state.carry
	if c == nil then
		return "none"
	end
	return if c.own then "own" else "other"
end

function PromptRules.enabled(state: any): { Search: boolean, Hide: boolean, Fake: boolean }
	local kind = PromptRules.carryKind(state)
	return { Search = kind == "none", Hide = kind == "own", Fake = kind == "own" }
end

-- Warm-rate bonus label: the carried egg's element matches the spot's and is not plain.
function PromptRules.doubled(state: any, spotElement: string?): boolean
	local c = state and state.carry
	return c ~= nil and spotElement ~= nil and c.element ~= "plain" and c.element == spotElement
end

return PromptRules
