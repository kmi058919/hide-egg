--!nonstrict
-- Small panel at the player's nest, shown only while standing near it: a Store button while carrying an
-- own egg, and the eggs resting in the nest with Take and Hatch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Slots = require(Shared.Logic.Slots)
local Messages = require(Shared.Logic.Messages)

local SHOW_DISTANCE = 10
local INK = Color3.fromRGB(30, 26, 51)
-- Design px; the HUD scales by about 0.72 on a 390-px-tall phone, so these stay >= 44 px tap targets.
local BUTTON_W, BUTTON_H = 72, 64
local GAP = 6
local ROW_H = BUTTON_H + 2
-- At most three rows (Store plus two nest eggs, or three nest eggs): the panel hangs below the coin
-- pills (y 10..90) and ends above the PING button (top at y 354).
local PANEL_TOP = 98
local PANEL_W = 300

local NestPanel = {}

local function makeButton(parent: Instance, text: string, color: Color3, x: number, width: number?): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(width or BUTTON_W, BUTTON_H)
	b.Position = UDim2.new(1, x, 0.5, -BUTTON_H / 2)
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 18
	b.Text = text
	b.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = b
	return b
end

local function makeRow(parent: Instance, order: number): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, ROW_H)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.Parent = parent
	return row
end

-- root: the scaled HUD container. Returns { setState = fn(state), destroy = fn() }.
function NestPanel.start(root: Instance)
	local state = nil
	local lastKey = nil

	local panel = Instance.new("Frame")
	panel.Name = "NestPanel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, PANEL_TOP)
	panel.Size = UDim2.fromOffset(PANEL_W, 40)
	panel.BackgroundColor3 = Color3.new(1, 1, 1)
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = root
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 3
	stroke.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 20)
	title.BackgroundTransparency = 1
	title.TextColor3 = INK
	title.Font = Enum.Font.GothamBold
	title.TextSize = 15
	title.Text = "Your nest"
	title.LayoutOrder = 0
	title.Parent = panel

	local rows = {}
	local function rebuild(eggs, canStore: boolean)
		for _, r in rows do
			r:Destroy()
		end
		rows = {}
		if canStore then
			local row = makeRow(panel, 1)
			local store = makeButton(row, "Store egg", Color3.fromRGB(60, 170, 90), -(PANEL_W - 16), PANEL_W - 16)
			store.Activated:Connect(function()
				Net.get("NestAction"):FireServer({ action = "store" })
			end)
			table.insert(rows, row)
		end
		for i, egg in eggs do
			local row = makeRow(panel, i + 1)
			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, -(2 * BUTTON_W + 2 * GAP), 1, 0)
			label.BackgroundTransparency = 1
			label.TextColor3 = INK
			label.Font = Enum.Font.Gotham
			label.TextSize = 16
			label.TextWrapped = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.Text = Messages.rankName(egg.rankIndex) .. " " .. egg.element
			label.Parent = row
			local take = makeButton(row, "Take", Color3.fromRGB(70, 130, 220), -(2 * BUTTON_W + GAP))
			local hatch = makeButton(row, "Hatch", Color3.fromRGB(230, 120, 40), -BUTTON_W)
			local id = egg.eggId
			take.Activated:Connect(function()
				Net.get("NestAction"):FireServer({ action = "take", eggId = id })
			end)
			hatch.Activated:Connect(function()
				Net.get("NestAction"):FireServer({ action = "hatch", eggId = id })
			end)
			table.insert(rows, row)
		end
		local rowCount = math.max(#rows, 1)
		panel.Size = UDim2.fromOffset(PANEL_W, 32 + rowCount * (ROW_H + 4))
		if #eggs == 0 then
			title.Text = "Your nest (empty)"
		else
			title.Text = "Your nest"
		end
	end

	local nestPart = nil
	local nestPartId = nil
	local function nearNest(): boolean
		local id = state and state.nestId
		if id == nil then
			return false
		end
		if nestPartId ~= id or nestPart == nil or nestPart.Parent == nil then
			local map = Workspace:FindFirstChild("Map")
			nestPart = map and map:FindFirstChild("Nest_" .. id)
			nestPartId = id
		end
		local character = Players.LocalPlayer.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		if nestPart == nil or hrp == nil then
			return false
		end
		return (hrp.Position - nestPart.Position).Magnitude <= SHOW_DISTANCE
	end

	local function update()
		local near = nearNest()
		panel.Visible = near
		if not near then
			return
		end
		local eggs = Slots.nestEggs(state)
		local canStore = Slots.canStore(state)
		local ids = { if canStore then "store" else "-" }
		for _, e in eggs do
			table.insert(ids, e.eggId .. ":" .. tostring(e.rankIndex))
		end
		local key = table.concat(ids, ",")
		if key ~= lastKey then
			lastKey = key
			rebuild(eggs, canStore)
		end
	end

	local conn = RunService.Heartbeat:Connect(update)
	local view = {}
	function view.setState(s)
		state = s
		lastKey = nil
	end
	function view.destroy()
		conn:Disconnect()
		panel:Destroy()
	end
	return view
end

return NestPanel
