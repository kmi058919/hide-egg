--!strict
-- Argument parsing for the Studio-only chat commands. Pure logic: no Roblox APIs, no requires.

local DebugArgs = {}

local function words(text: string): { string }
	local out = {}
	for w in string.gmatch(text, "%S+") do
		table.insert(out, w)
	end
	return out
end

-- "/egg fire" -> "fire" when it is exactly one of the allowed elements.
function DebugArgs.element(text: string, elements: { string }): string?
	local w = words(text)
	if #w ~= 2 then
		return nil
	end
	local name = string.lower(w[2])
	if table.find(elements, name) then
		return name
	end
	return nil
end

-- "/warm 30" -> 30 when it is a plain decimal number in 1..100000.
function DebugArgs.seconds(text: string): number?
	local w = words(text)
	if #w ~= 2 or not string.match(w[2], "^%d+%.?%d*$") then
		return nil
	end
	local n = tonumber(w[2])
	if n == nil or n < 1 or n > 100000 then
		return nil
	end
	return n
end

return DebugArgs
