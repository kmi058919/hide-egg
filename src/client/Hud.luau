--!nonstrict
-- Grey-box HUD: toast, banner, coin/shell placeholders, egg slots, PING and DASH buttons with cooldowns.
-- Branching logic lives in Shared.Logic (Messages, Slots); this file only builds and updates GUI objects.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Messages = require(Shared.Logic.Messages)
local Slots = require(Shared.Logic.Slots)
local NestPanel = require(script.Parent.NestPanel)

local INK = Color3.fromRGB(30, 26, 51)
local COOLDOWN = 10
local PENDING_SECONDS = 0.5
local DESIGN = Vector2.new(960, 540) -- the mockup's screen size; the HUD scales from it
local TOAST_SECONDS = 2.5
local BANNER_SECONDS = 3.5
local ELEMENT_COLOR = {
	plain = Color3.fromRGB(190, 190, 190),
	fire = Color3.fromRGB(255, 138, 42),
	grass = Color3.fromRGB(90, 190, 90),
}

local Hud = {}

local function round(inst: GuiObject, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = inst
end

local function outline(inst: GuiObject, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = INK
	s.Thickness = thickness
	s.Parent = inst
end

local function label(parent: Instance, props): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = INK
	l.Font = Enum.Font.GothamBold
	l.TextSize = 14
	for k, v in props do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- Core GUI toggles can throw before the core scripts have registered; retry in the background.
local function disableCoreGui()
	task.spawn(function()
		local pending = { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Backpack }
		for _ = 1, 20 do
			for i = #pending, 1, -1 do
				if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, pending[i], false) then
					table.remove(pending, i)
				end
			end
			if #pending == 0 then
				return
			end
			task.wait(0.5)
		end
	end)
end

-- Round button with a cooldown fill that shrinks from the top and a seconds counter.
local function actionButton(parent: Instance, name: string, text: string, size: number, right: number, bottom: number, color: Color3)
	local b = Instance.new("TextButton")
	b.Name = name
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = UDim2.new(1, -right, 1, -bottom)
	b.Size = UDim2.fromOffset(size, size)
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.Text = text
	b.AutoButtonColor = false
	b.ClipsDescendants = true
	b.Parent = parent
	round(b, UDim.new(1, 0))
	outline(b, 3)

	local shade = Instance.new("Frame")
	shade.Name = "Cooldown"
	shade.AnchorPoint = Vector2.new(0, 1)
	shade.Position = UDim2.fromScale(0, 1)
	shade.Size = UDim2.fromScale(1, 0)
	shade.BackgroundColor3 = INK
	shade.BackgroundTransparency = 0.35
	shade.BorderSizePixel = 0
	shade.Visible = false
	shade.Parent = b

	local count = label(b, { Size = UDim2.fromScale(1, 1), TextColor3 = Color3.new(1, 1, 1), TextSize = 20, Text = "", ZIndex = 3 })
	return b, shade, count
end

-- Returns { setState, onEvent, destroy }.
function Hud.start()
	local localPlayer = Players.LocalPlayer
	local connections = {}
	local state = nil

	disableCoreGui()

	local screen = Instance.new("ScreenGui")
	screen.Name = "HideEggHud"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 10
	screen.Parent = localPlayer:WaitForChild("PlayerGui")

	-- Root is scaled for the screen size; its own size is divided by the scale so it still fills the screen.
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Parent = screen
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = root
	local function rescale()
		local size = screen.AbsoluteSize
		local s = math.clamp(math.min(size.X / DESIGN.X, size.Y / DESIGN.Y), 0.6, 1.5)
		uiScale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	rescale()
	table.insert(connections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale))

	-- Top-right: coin and shell placeholders.
	for i, text in { "Coins 0", "Shells 0" } do
		local pill = Instance.new("Frame")
		pill.AnchorPoint = Vector2.new(1, 0)
		pill.Position = UDim2.new(1, -12, 0, 10 + (i - 1) * 44)
		pill.Size = UDim2.fromOffset(120, 36)
		pill.BackgroundColor3 = Color3.new(1, 1, 1)
		pill.Parent = root
		round(pill, UDim.new(1, 0))
		outline(pill, 3)
		label(pill, { Size = UDim2.fromScale(1, 1), Text = text, TextSize = 16 })
	end

	-- Top-centre toast (one at a time).
	local toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 12)
	toast.Size = UDim2.fromOffset(340, 36)
	toast.BackgroundColor3 = Color3.new(1, 1, 1)
	toast.TextColor3 = INK
	toast.Font = Enum.Font.GothamBold
	toast.TextSize = 16
	toast.Visible = false
	toast.Parent = root
	round(toast, UDim.new(1, 0))
	outline(toast, 3)

	-- Big banner under the toast.
	local banner = label(root, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 80),
		Size = UDim2.fromOffset(560, 70),
		TextSize = 40,
		TextColor3 = Color3.fromRGB(255, 212, 59),
		TextStrokeColor3 = INK,
		TextStrokeTransparency = 0,
		Visible = false,
		Text = "",
	})

	local toastToken, bannerToken = 0, 0
	local function showText(target: TextLabel, text: string, seconds: number, tokenIsBanner: boolean)
		local token
		if tokenIsBanner then
			bannerToken += 1
			token = bannerToken
		else
			toastToken += 1
			token = toastToken
		end
		target.Text = text
		target.Visible = true
		task.delay(seconds, function()
			local current = if tokenIsBanner then bannerToken else toastToken
			if current == token and target.Parent ~= nil then
				target.Visible = false
			end
		end)
	end

	-- Bottom-centre: three egg slots.
	local slotRow = Instance.new("Frame")
	slotRow.AnchorPoint = Vector2.new(0.5, 1)
	slotRow.Position = UDim2.new(0.5, 0, 1, -10)
	slotRow.Size = UDim2.fromOffset(210, 90)
	slotRow.BackgroundTransparency = 1
	slotRow.Parent = root
	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	slotLayout.Padding = UDim.new(0, 8)
	slotLayout.Parent = slotRow
	local slotViews = {}
	for i = 1, 3 do
		local cell = Instance.new("Frame")
		cell.Size = UDim2.fromOffset(62, 90)
		cell.BackgroundTransparency = 1
		cell.LayoutOrder = i
		cell.Parent = slotRow
		local circle = Instance.new("Frame")
		circle.Size = UDim2.fromOffset(50, 50)
		circle.Position = UDim2.fromOffset(6, 4)
		circle.Parent = cell
		round(circle, UDim.new(1, 0))
		outline(circle, 3)
		local rank = label(cell, { Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 0, 16), TextSize = 13 })
		local note = label(cell, { Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 0, 14), TextSize = 11, Font = Enum.Font.Gotham })
		slotViews[i] = { circle = circle, rank = rank, note = note }
	end
	local function renderSlots()
		local slots = Slots.build(state)
		for i, v in slotViews do
			local s = slots[i]
			if s.eggId == nil then
				v.circle.BackgroundColor3 = Color3.fromRGB(235, 235, 240)
				v.rank.Text = "EMPTY"
				v.note.Text = ""
			else
				v.circle.BackgroundColor3 = ELEMENT_COLOR[s.element] or ELEMENT_COLOR.plain
				v.rank.Text = string.upper(Messages.rankName(s.rankIndex))
				v.note.Text = if s.onBack then "ON BACK" else ""
			end
		end
	end
	renderSlots()

	-- Action buttons with local cooldowns, started by the server's confirming event.
	local cooldowns = {} -- name -> { endsAt, shade, count }
	local function startCooldown(name: string)
		local c = cooldowns[name]
		c.pendingUntil = nil
		c.endsAt = os.clock() + COOLDOWN
		c.shade.Visible = true
	end
	local function fire(name: string)
		local c = cooldowns[name]
		local now = os.clock()
		if c.endsAt ~= nil or (c.pendingUntil ~= nil and now < c.pendingUntil) then
			return
		end
		c.pendingUntil = now + PENDING_SECONDS -- a double tap must not turn the result into a cooldown error
		Net.get(name):FireServer()
	end

	local ping, pingShade, pingCount = actionButton(root, "Ping", "PING", 86, 112, 100, Color3.fromRGB(70, 130, 220))
	local dash, dashShade, dashCount = actionButton(root, "Dash", "DASH", 64, 22, 128, Color3.fromRGB(230, 90, 60))
	cooldowns.Ping = { endsAt = nil, shade = pingShade, count = pingCount }
	cooldowns.Dash = { endsAt = nil, shade = dashShade, count = dashCount }
	table.insert(connections, ping.Activated:Connect(function()
		fire("Ping")
	end))
	table.insert(connections, dash.Activated:Connect(function()
		fire("Dash")
	end))

	table.insert(
		connections,
		RunService.RenderStepped:Connect(function()
			local now = os.clock()
			for _, c in cooldowns do
				if c.endsAt ~= nil then
					local left = c.endsAt - now
					if left <= 0 then
						c.endsAt = nil
						c.shade.Visible = false
						c.count.Text = ""
					else
						c.shade.Size = UDim2.fromScale(1, left / COOLDOWN)
						c.count.Text = tostring(math.ceil(left))
					end
				end
			end
		end)
	)

	-- Keyboard: Q = dash, R = ping. ContextActionService ignores gameProcessed text-box focus on its own.
	local function bindKey(action: string, key: Enum.KeyCode, remote: string)
		ContextActionService:BindAction(action, function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				fire(remote)
			end
			return Enum.ContextActionResult.Pass
		end, false, key)
	end
	bindKey("HideEggDash", Enum.KeyCode.Q, "Dash")
	bindKey("HideEggPing", Enum.KeyCode.R, "Ping")

	local nest = NestPanel.start(root)

	local view = {}
	function view.setState(s)
		state = s
		renderSlots()
		nest.setState(s)
	end
	function view.onEvent(event)
		if event.type == "Ping" and event.playerId == localPlayer.UserId then
			startCooldown("Ping")
		elseif event.type == "Dashed" and event.playerId == localPlayer.UserId then
			startCooldown("Dash")
		end
		if event.type == "Error" then
			for _, c in cooldowns do
				c.pendingUntil = nil
			end
		end
		local msg = Messages.forEvent(event, localPlayer.UserId)
		if msg == nil then
			return
		end
		if msg.kind == "banner" then
			showText(banner, msg.text, BANNER_SECONDS, true)
		elseif msg.kind == "toast" then
			showText(toast, msg.text, TOAST_SECONDS, false)
		end
	end
	function view.destroy()
		for _, c in connections do
			c:Disconnect()
		end
		ContextActionService:UnbindAction("HideEggDash")
		ContextActionService:UnbindAction("HideEggPing")
		nest.destroy()
		screen:Destroy()
	end
	return view
end

return Hud
