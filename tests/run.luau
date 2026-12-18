--!strict
local fs = require("@lune/fs")
local process = require("@lune/process")
local TestKit = require("./TestKit")

local passed, failed = 0, 0
local failures: { string } = {}

local specs: { string } = {}
for _, name in fs.readDir("tests") do
	if string.match(name, "%.spec%.luau$") then
		table.insert(specs, name)
	end
end
table.sort(specs)

for _, file in specs do
	local path = "./" .. string.gsub(file, "%.luau$", "")
	local okLoad, spec = pcall(require, path)
	if not okLoad then
		failed += 1
		table.insert(failures, file .. ": failed to load: " .. tostring(spec))
		continue
	end
	local function test(name: string, fn: () -> ())
		local ok, err = pcall(fn)
		if ok then
			passed += 1
		else
			failed += 1
			table.insert(failures, file .. " > " .. name .. ": " .. tostring(err))
		end
	end
	local okRun, err = pcall(spec :: any, test, TestKit)
	if not okRun then
		failed += 1
		table.insert(failures, file .. ": spec errored: " .. tostring(err))
	end
end

for _, f in failures do
	print("FAIL " .. f)
end
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
