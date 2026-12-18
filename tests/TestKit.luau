--!strict
local TestKit = {}

local function show(v: any): string
	if type(v) == "table" then
		local parts = {}
		for k, x in pairs(v) do
			table.insert(parts, tostring(k) .. "=" .. show(x))
		end
		table.sort(parts)
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return tostring(v)
end

local function deepEq(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not deepEq(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

function TestKit.eq(actual: any, expected: any, msg: string?)
	if not deepEq(actual, expected) then
		error(
			(msg and (msg .. ": ") or "") .. "expected " .. show(expected) .. ", got " .. show(actual),
			2
		)
	end
end

function TestKit.truthy(v: any, msg: string?)
	if not v then
		error((msg or "expected truthy value") .. " (got " .. show(v) .. ")", 2)
	end
end

function TestKit.near(a: number, b: number, eps: number, msg: string?)
	if math.abs(a - b) > eps then
		error((msg and (msg .. ": ") or "") .. "expected " .. b .. " ± " .. eps .. ", got " .. a, 2)
	end
end

export type TestKit = typeof(TestKit)

return TestKit
