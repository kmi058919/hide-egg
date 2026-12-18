--!nonstrict
-- Dash: a short forward burst on the server's character, and tag hits on other carriers' eggs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Config = require(Shared.Logic.Config)
local DashHits = require(Shared.Logic.DashHits)
local Interact = require(script.Parent.Interact)

local SPEED = 60
local HIT_RADIUS = 6
local MAX_ACCEL = 2000 -- studs/s^2: reaches dash speed in a few frames, but the force stays finite

local DashService = {}

local function toVec(v: Vector3)
	return { x = v.X, y = v.Y, z = v.Z }
end

local function aliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or humanoid.Health <= 0 then
		return nil
	end
	return root
end

local function burst(world, player: Player, root: BasePart)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "DashAttachment"
	attachment.Parent = root
	-- Plane mode drives only the horizontal X/Z velocity, so gravity still acts on Y (no hovering off ledges).
	local dir = flat.Unit
	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "DashVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	velocity.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	velocity.PlaneVelocity = Vector2.new(dir.X, dir.Z) * SPEED
	velocity.MaxForce = root.AssemblyMass * MAX_ACCEL
	velocity.Parent = root

	local dasherId = player.UserId
	local hit = {}
	local connection = nil
	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		if connection ~= nil then
			connection:Disconnect()
		end
		velocity:Destroy()
		attachment:Destroy()
	end

	local deadline = os.clock() + Config.DASH.duration
	connection = RunService.Heartbeat:Connect(function()
		local currentRoot = aliveRoot(player)
		if player.Parent == nil or currentRoot == nil or currentRoot ~= root or os.clock() >= deadline then
			finish()
			return
		end
		local candidates = {}
		for _, other in Players:GetPlayers() do
			local otherRoot = other ~= player and aliveRoot(other)
			if otherRoot then
				table.insert(candidates, { id = other.UserId, pos = toVec(otherRoot.Position) })
			end
		end
		for _, target in DashHits.pick(toVec(root.Position), candidates, HIT_RADIUS, hit, dasherId) do
			hit[target.id] = true
			-- No actor: a rejected hit (e.g. immune target) is not an error worth showing the dasher.
			Interact.apply(world:dashHit(dasherId, target.id, target.pos))
		end
	end)
	task.delay(Config.DASH.duration + 0.1, finish)
end

function DashService.start(world)
	Net.get("Dash").OnServerEvent:Connect(function(player)
		-- Remote arguments are ignored: direction comes from the server's view of the character.
		local root = aliveRoot(player)
		if root == nil then
			return
		end
		local result = world:dash(player.UserId)
		Interact.apply(result, player.UserId)
		if result.ok then
			burst(world, player, root)
		end
	end)
end

return DashService
