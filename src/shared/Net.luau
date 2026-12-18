--!nonstrict
-- Remote events shared by server and client. The server creates them, the client waits for them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

Net.NAMES = { "Notify", "Ping", "Dash", "HatchRequest", "NestAction" }

local function folder(): Instance
	if RunService:IsServer() then
		local f = ReplicatedStorage:FindFirstChild("Remotes")
		if f == nil then
			f = Instance.new("Folder")
			f.Name = "Remotes"
			f.Parent = ReplicatedStorage
		end
		return f
	end
	return ReplicatedStorage:WaitForChild("Remotes")
end

function Net.get(name: string): RemoteEvent
	assert(table.find(Net.NAMES, name), "unknown remote " .. name)
	local f = folder()
	if RunService:IsServer() then
		local r = f:FindFirstChild(name)
		if r == nil then
			r = Instance.new("RemoteEvent")
			r.Name = name
			r.Parent = f
		end
		return r
	end
	return f:WaitForChild(name)
end

-- Server only: create every remote up front so clients never wait on a missing one.
function Net.createAll()
	for _, name in Net.NAMES do
		Net.get(name)
	end
end

return Net
