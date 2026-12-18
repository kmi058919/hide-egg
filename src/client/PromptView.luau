--!nonstrict
-- Context prompts: enables the right spot prompts for what the player carries, and draws the custom prompt UI.
-- Prompt `Enabled` is changed locally only; the server still validates every action.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local PromptRules = require(ReplicatedStorage:WaitForChild("Shared").Logic.PromptRules)

local PromptView = {}

local SPOT_PROMPTS = { Search = true, Hide = true, Fake = true }
local INK = Color3.fromRGB(30, 26, 51)

local function spotModelOf(prompt: ProximityPrompt): Model?
	local anchor = prompt.Parent -- Attachment "PromptPoint"
	local body = anchor and anchor.Parent
	local model = body and body.Parent
	if model ~= nil and model:IsA("Model") and model:GetAttribute("SpotId") ~= nil then
		return model
	end
	return nil
end

local function round(inst: GuiObject, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = inst
end

-- Returns { setState = fn(state), destroy = fn() }.
function PromptView.start()
	local state = nil
	local connections = {}
	local spotPrompts = {} -- prompt -> true
	local shown = {} -- prompt -> { gui, refresh, conns }

	local screen = Instance.new("ScreenGui")
	screen.Name = "PromptGui"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 5
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local function labelFor(prompt: ProximityPrompt): string
		local text = string.format("%s  %.1fs", prompt.ActionText, prompt.HoldDuration)
		local model = spotModelOf(prompt)
		if prompt.Name == "Hide" and model ~= nil and PromptRules.doubled(state, model:GetAttribute("Element")) then
			text ..= "  x2"
		end
		return text
	end

	local function hide(prompt: ProximityPrompt)
		local entry = shown[prompt]
		if entry == nil then
			return
		end
		shown[prompt] = nil
		for _, c in entry.conns do
			c:Disconnect()
		end
		entry.gui:Destroy()
	end

	local function show(prompt: ProximityPrompt)
		if shown[prompt] ~= nil or prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			return
		end
		local bb = Instance.new("BillboardGui")
		bb.Name = "Prompt"
		bb.Adornee = prompt.Parent
		bb.Size = UDim2.fromOffset(200, 64)
		local off = PromptRules.cardOffset(prompt.Name)
		bb.SizeOffset = Vector2.new(off.x, off.y)
		bb.AlwaysOnTop = true
		bb.Active = true
		bb.ResetOnSpawn = false
		bb.Parent = screen

		local button = Instance.new("TextButton")
		button.Size = UDim2.fromScale(1, 1)
		button.BackgroundColor3 = Color3.new(1, 1, 1)
		button.BorderSizePixel = 0
		button.AutoButtonColor = false
		button.Text = ""
		button.Parent = bb
		round(button, UDim.new(0, 14))

		local key = Instance.new("TextLabel")
		key.Size = UDim2.fromOffset(38, 38)
		key.Position = UDim2.fromOffset(8, 13)
		key.BackgroundColor3 = INK
		key.TextColor3 = Color3.new(1, 1, 1)
		key.Font = Enum.Font.GothamBold
		key.TextSize = 18
		key.Text = if prompt.KeyboardKeyCode == Enum.KeyCode.Unknown then "" else prompt.KeyboardKeyCode.Name
		-- The key letter only helps keyboard players; touch and gamepad show the action text alone.
		local showKey = UserInputService.KeyboardEnabled and key.Text ~= ""
		key.Visible = showKey
		key.Parent = button
		round(key, UDim.new(1, 0))

		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, if showKey then -62 else -16, 0, 34)
		label.Position = UDim2.fromOffset(if showKey then 54 else 8, 6)
		label.BackgroundTransparency = 1
		label.TextColor3 = INK
		label.Font = Enum.Font.GothamBold
		label.TextSize = 16
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = button

		-- Hold progress bar along the bottom of the card.
		local track = Instance.new("Frame")
		track.Size = UDim2.new(1, if showKey then -62 else -16, 0, 8)
		track.Position = UDim2.new(0, if showKey then 54 else 8, 1, -18)
		track.BackgroundColor3 = Color3.fromRGB(229, 224, 245)
		track.BorderSizePixel = 0
		track.Parent = button
		round(track, UDim.new(1, 0))
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.fromRGB(255, 138, 42)
		fill.BorderSizePixel = 0
		fill.Parent = track
		round(fill, UDim.new(1, 0))

		local entry = { gui = bb, conns = {}, tween = nil }
		local function refresh()
			label.Text = labelFor(prompt)
		end
		entry.refresh = refresh
		refresh()
		shown[prompt] = entry

		local function resetFill()
			if entry.tween ~= nil then
				entry.tween:Cancel()
				entry.tween = nil
			end
			fill.Size = UDim2.fromScale(0, 1)
		end
		table.insert(
			entry.conns,
			prompt.PromptButtonHoldBegan:Connect(function()
				resetFill()
				entry.tween = TweenService:Create(fill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
				entry.tween:Play()
			end)
		)
		table.insert(entry.conns, prompt.PromptButtonHoldEnded:Connect(resetFill))
		table.insert(entry.conns, prompt.Triggered:Connect(resetFill))
		-- Mouse and touch drive the hold through the button; keyboard and gamepad are handled by the prompt itself.
		table.insert(
			entry.conns,
			button.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					prompt:InputHoldBegin()
				end
			end)
		)
		table.insert(
			entry.conns,
			button.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					prompt:InputHoldEnd()
				end
			end)
		)
	end

	local function applyEnabled()
		local want = PromptRules.enabled(state)
		for prompt in spotPrompts do
			prompt.Enabled = want[prompt.Name] == true
		end
		for _, entry in shown do
			entry.refresh()
		end
	end

	local function track(inst: Instance)
		if not inst:IsA("ProximityPrompt") then
			return
		end
		if SPOT_PROMPTS[inst.Name] and spotModelOf(inst) ~= nil then
			spotPrompts[inst] = true
			inst.Enabled = PromptRules.enabled(state)[inst.Name] == true
			inst.Destroying:Once(function()
				spotPrompts[inst] = nil
				hide(inst)
			end)
		elseif inst.Name == "PickUp" then
			-- Dropped eggs use the same custom UI. Local change only.
			inst.Style = Enum.ProximityPromptStyle.Custom
		end
	end

	-- Until the first State arrives nothing is carried, so Search is on.
	table.insert(connections, Workspace.DescendantAdded:Connect(track))
	for _, inst in Workspace:GetDescendants() do
		track(inst)
	end
	table.insert(connections, ProximityPromptService.PromptShown:Connect(show))
	table.insert(connections, ProximityPromptService.PromptHidden:Connect(hide))

	local view = {}
	function view.setState(newState)
		state = newState
		applyEnabled()
	end
	function view.destroy()
		for _, c in connections do
			c:Disconnect()
		end
		for prompt in table.clone(shown) do
			hide(prompt)
		end
		screen:Destroy()
	end
	return view
end

return PromptView
