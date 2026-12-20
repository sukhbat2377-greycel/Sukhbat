-- Menus: the Base Camp depot (packing), your tent (sleep, melt snow, cook,
-- cache supplies), the doctor, the pack and medicine screen, and the
-- fade to black when you sleep. Also the quick keys: B eat, V drink,
-- O oxygen flow, T pitch tent, I pack.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local ItemArt = require(Shared.ItemArt)
local Remotes = require(Shared.Remotes)
local State = require(script.Parent.State)

local Screens = {}

local player = Players.LocalPlayer
-- printed like the rest of the game's pages: paper and ink
local WHITE = Color3.fromRGB(24, 20, 26) -- the ink colour for text
local DIM = Color3.fromRGB(104, 100, 108)
local PANEL = Color3.fromRGB(250, 248, 242)
local BUTTON = Color3.fromRGB(232, 228, 220)
local ACCENT = Color3.fromRGB(255, 214, 80)
local INK = Color3.fromRGB(24, 20, 26)
local ROW = Color3.fromRGB(242, 238, 228)

local gui: ScreenGui
local window: Frame
local body: ScrollingFrame
local titleLabel: TextLabel
local footer: TextLabel
local fade: Frame
local fadeText: TextLabel
local current: string? = nil
local currentData: any = nil
local refreshers: { () -> () } = {}

local function text(parent: Instance, t: string, size: number, color: Color3?, bold: boolean?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	l.TextSize = size
	l.TextColor3 = color or WHITE
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Text = t
	l.Parent = parent
	return l
end

local function button(parent: Instance, t: string, width: number, onClick: () -> (), accent: boolean?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = if accent then ACCENT else BUTTON
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = WHITE
	b.Text = t
	b.Size = UDim2.fromOffset(width, 30)
	b.Parent = parent
	local st = Instance.new("UIStroke")
	st.Thickness = 2
	st.Color = INK
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = b
	b.Activated:Connect(onClick)
	return b
end

local function hlist(parent: Instance, height: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, height)
	f.Parent = parent
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.Padding = UDim.new(0, 6)
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = f
	return f
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "ClimbScreens"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	window = Instance.new("Frame")
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.new(0, 640, 0.8, 0)
	window.BackgroundColor3 = PANEL
	window.BackgroundTransparency = 0
	window.Rotation = -0.4
	window.Visible = false
	window.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 5
	stroke.Parent = window
	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromOffset(0, 50)
	bar.Size = UDim2.new(1, 0, 0, 5)
	bar.BackgroundColor3 = INK
	bar.BorderSizePixel = 0
	bar.Parent = window

	titleLabel = Instance.new("TextLabel")
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(18, 12)
	titleLabel.Size = UDim2.new(1, -80, 0, 30)
	titleLabel.Font = Enum.Font.Bangers
	titleLabel.TextSize = 34
	titleLabel.TextColor3 = WHITE
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Parent = window

	local close = button(window, "X", 34, function()
		Screens.close()
	end)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -12, 0, 12)

	body = Instance.new("ScrollingFrame")
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.Position = UDim2.fromOffset(18, 66)
	body.Size = UDim2.new(1, -30, 1, -110)
	body.CanvasSize = UDim2.new()
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.ScrollBarThickness = 6
	body.ScrollBarImageColor3 = INK
	body.Parent = window
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = body

	footer = Instance.new("TextLabel")
	footer.BackgroundTransparency = 1
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.new(0, 18, 1, -10)
	footer.Size = UDim2.new(1, -36, 0, 28)
	footer.Font = Enum.Font.GothamBold
	footer.TextSize = 15
	footer.TextColor3 = DIM
	footer.TextXAlignment = Enum.TextXAlignment.Left
	footer.Parent = window

	fade = Instance.new("Frame")
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	fade.BackgroundTransparency = 1
	fade.Visible = false
	fade.ZIndex = 20
	fade.Parent = gui
	fadeText = Instance.new("TextLabel")
	fadeText.BackgroundTransparency = 1
	fadeText.AnchorPoint = Vector2.new(0.5, 0.5)
	fadeText.Position = UDim2.fromScale(0.5, 0.5)
	fadeText.Size = UDim2.new(0.6, 0, 0.6, 0)
	fadeText.Font = Enum.Font.Antique
	fadeText.TextSize = 22
	fadeText.TextWrapped = true
	fadeText.TextColor3 = Color3.fromRGB(220, 218, 208)
	fadeText.TextTransparency = 1
	fadeText.ZIndex = 21
	fadeText.Parent = fade
end

local function clear()
	for _, c in body:GetChildren() do
		if not c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
	table.clear(refreshers)
end

local function kgLine(): string
	return string.format("Pack %.1f / %d kg", Items.packKg(player), Config.Pack.MaxKg)
end

local function open(name: string, title: string)
	current = name
	clear()
	titleLabel.Text = title
	window.Visible = true
	footer.Text = kgLine()
end

function Screens.close()
	current = nil
	currentData = nil
	window.Visible = false
	clear()
end

--------------------------------------------------------------------------------
-- Depot: choose what goes in the pack

local function itemRow(key: string, rightSide: (Frame) -> ())
	local def = Items.Defs[key]
	local row = Instance.new("Frame")
	row.BackgroundColor3 = ROW
	row.Size = UDim2.new(1, -6, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.Parent = body
	local rs = Instance.new("UIStroke")
	rs.Thickness = 2
	rs.Color = INK
	rs.Parent = row
	-- a picture of the thing, so you know what a picket or a jumar is
	local art = ItemArt.picture(row, key, 62, Color3.fromRGB(228, 226, 218))
	local artInk = Instance.new("UIStroke")
	artInk.Thickness = 1.5
	artInk.Color = INK
	artInk.Parent = art
	local minHeight = Instance.new("UISizeConstraint")
	minHeight.MinSize = Vector2.new(0, 74)
	minHeight.Parent = row
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 82)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = row
	art.Position = UDim2.new(0, -76, 0, 0)
	local left = Instance.new("Frame")
	left.BackgroundTransparency = 1
	left.Size = UDim2.new(1, -170, 0, 0)
	left.AutomaticSize = Enum.AutomaticSize.Y
	left.Parent = row
	local ll = Instance.new("UIListLayout")
	ll.Parent = left
	text(left, string.format("%s  ·  %g kg", def.Name, Items.kgOf(player, key)), 15, WHITE, true)
	text(left, def.Text, 12, DIM)
	local right = hlist(row, 30)
	right.AnchorPoint = Vector2.new(1, 0.5)
	right.Position = UDim2.new(1, 0, 0.5, 0)
	right.Size = UDim2.fromOffset(165, 30)
	;(right:FindFirstChildOfClass("UIListLayout") :: UIListLayout).HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightSide(right)
end

local function showDepot()
	open("Depot", "Depot  ·  Base Camp")
	text(
		body,
		"Everything you carry costs oxygen. A summit pack is 12–18 kg; sherpas carry 25 kg to Camp 2. Leave what you don't need, and cache supplies in tents on the way up.",
		13,
		DIM
	)
	for _, key in Items.Order do
		local def = Items.Defs[key]
		itemRow(key, function(right)
			if def.Worn then
				local b
				b = button(right, "", 110, function()
					Remotes.event("DepotSet"):FireServer(key, if Items.has(player, key) then 0 else 1)
				end)
				table.insert(refreshers, function()
					local on = Items.has(player, key)
					b.Text = if on then "Taking" else "Leave"
					b.BackgroundColor3 = if on then ACCENT else BUTTON
				end)
			else
				local count = Instance.new("TextLabel")
				button(right, "–", 34, function()
					Remotes.event("DepotSet"):FireServer(key, Items.count(player, key) - 1)
				end).LayoutOrder = 1
				count.BackgroundTransparency = 1
				count.Size = UDim2.fromOffset(44, 30)
				count.Font = Enum.Font.GothamBold
				count.TextSize = 16
				count.TextColor3 = WHITE
				count.LayoutOrder = 2
				count.Parent = right
				button(right, "+", 34, function()
					Remotes.event("DepotSet"):FireServer(key, Items.count(player, key) + 1)
				end).LayoutOrder = 3
				table.insert(refreshers, function()
					count.Text = tostring(Items.count(player, key)) .. "/" .. tostring(def.Max or 10)
				end)
			end
		end)
	end
end

--------------------------------------------------------------------------------
-- Tent: rest, water, food, and a cache for later

local function tentAction(action: string, arg: string?)
	if currentData and currentData.Tent then
		Remotes.event("TentAction"):FireServer(currentData.Tent, action, arg)
	end
end

local function showTent(data: any)
	currentData = data
	local camp = data.Camp or "Bivouac"
	open("Tent", if camp == "Bivouac" then "Tent" else "Tent  ·  " .. camp)
	text(
		body,
		"Inside, out of the wind, the air is 15–20 °C warmer. Melt snow before anything else: up here you lose 4–5 litres of water a day just breathing.",
		13,
		DIM
	)
	local actions = hlist(body, 34)
	button(actions, string.format("Sleep %d h", Config.Body.SleepHours), 100, function()
		tentAction("Sleep")
	end, true)
	button(actions, string.format("Rest %d h", Config.Body.RestHours), 90, function()
		tentAction("Rest")
	end)
	button(actions, "Melt snow", 100, function()
		tentAction("Melt")
	end)
	button(actions, "Cook meal", 100, function()
		tentAction("Cook")
	end)
	button(actions, "Strike", 80, function()
		tentAction("Strike")
	end)
	local status = text(body, "", 13, WHITE)
	table.insert(refreshers, function()
		status.Text = string.format(
			"Water carried %.1f L  ·  gas %d g%s  ·  %d kcal in you",
			player:GetAttribute("Water") or 0,
			math.floor(player:GetAttribute("FuelGrams") or 0),
			if Items.count(player, "Fuel") > 1 then string.format(" + %d canisters", Items.count(player, "Fuel") - 1) else "",
			math.floor(player:GetAttribute("Energy") or 0)
		)
	end)
	text(body, "Pack  ↔  tent", 15, WHITE, true)
	local cache = data.Cache or {}
	for _, key in Items.Order do
		local def = Items.Defs[key]
		if not def.Worn and (Items.count(player, key) > 0 or (cache[key] or 0) > 0) then
			itemRow(key, function(right)
				local label = Instance.new("TextLabel")
				label.BackgroundTransparency = 1
				label.Size = UDim2.fromOffset(60, 30)
				label.Font = Enum.Font.GothamBold
				label.TextSize = 13
				label.TextColor3 = WHITE
				label.Text = string.format("%d | %d", Items.count(player, key), cache[key] or 0)
				label.LayoutOrder = 2
				label.Parent = right
				button(right, "Store", 50, function()
					tentAction("Store", key)
				end).LayoutOrder = 1
				button(right, "Take", 46, function()
					tentAction("Take", key)
				end).LayoutOrder = 3
			end)
		end
	end
	text(body, "Numbers: in your pack | left in the tent. Tents stay where you pitch them, with whatever you leave inside.", 12, DIM)
end

local function showBaseTent()
	open("BaseTent", "Your tent  ·  Base Camp")
	text(
		body,
		"A proper mattress, a -20 °C bag and thick air. At 5,150 m sleep is where the body adapts: each night at a new height raises what you can tolerate. Climb high, sleep low.",
		13,
		DIM
	)
	local actions = hlist(body, 34)
	button(actions, string.format("Sleep %d h", Config.Body.SleepHours), 110, function()
		Remotes.event("TentAction"):FireServer("BaseTent", "Sleep")
	end, true)
	button(actions, string.format("Rest %d h", Config.Body.RestHours), 100, function()
		Remotes.event("TentAction"):FireServer("BaseTent", "Rest")
	end)
end

local function showDoctor(data: any)
	open("Doctor", "Base Camp doctor")
	text(body, data.Text or "", 14, WHITE)
end

--------------------------------------------------------------------------------
-- Pack and medicine (I)

local function showPack()
	open("Pack", "Pack")
	local actions = hlist(body, 34)
	button(actions, "Eat bar (B)", 110, function()
		Remotes.event("UseItem"):FireServer("Bar")
	end)
	button(actions, "Drink (V)", 100, function()
		Remotes.event("UseItem"):FireServer("Drink")
	end)
	button(actions, "Dexamethasone", 130, function()
		Remotes.event("UseItem"):FireServer("Dex")
	end)
	button(actions, "Nifedipine", 110, function()
		Remotes.event("UseItem"):FireServer("Nifedipine")
	end)
	local actions2 = hlist(body, 34)
	button(actions2, "Pull down my rope", 170, function()
		Remotes.event("OwnRopeReset"):FireServer()
	end)
	text(body, "Medicine buys time. Only going down cures altitude illness.", 12, DIM)
	-- what's in the pack, as pictures
	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.Parent = body
	local gl = Instance.new("UIGridLayout")
	gl.CellSize = UDim2.fromOffset(110, 124)
	gl.CellPadding = UDim2.fromOffset(8, 8)
	gl.SortOrder = Enum.SortOrder.LayoutOrder
	gl.Parent = grid
	local water = text(body, "", 14, WHITE, true)
	local shown = ""
	table.insert(refreshers, function()
		local sig = {}
		for _, key in Items.Order do
			table.insert(sig, tostring(Items.count(player, key)))
		end
		local now = table.concat(sig, ",")
		water.Text = string.format("Water %.1f L", player:GetAttribute("Water") or 0)
		if now == shown then
			return
		end
		shown = now
		for _, c in grid:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		for i, key in Items.Order do
			local n = Items.count(player, key)
			if n > 0 then
				local def = Items.Defs[key]
				local card = Instance.new("Frame")
				card.LayoutOrder = i
				card.BackgroundColor3 = ROW
				card.BorderSizePixel = 0
				card.Parent = grid
				local st = Instance.new("UIStroke")
				st.Thickness = 2
				st.Color = INK
				st.Parent = card
				local art = ItemArt.picture(card, key, 80)
				art.AnchorPoint = Vector2.new(0.5, 0)
				art.Position = UDim2.new(0.5, 0, 0, 4)
				local name = text(card, def.Name, 11, WHITE, true)
				name.TextXAlignment = Enum.TextXAlignment.Center
				name.AutomaticSize = Enum.AutomaticSize.None
				name.Position = UDim2.new(0, 4, 0, 84)
				name.Size = UDim2.new(1, -8, 0, 36)
				if not def.Worn then
					local count = text(card, "x" .. n, 16, WHITE, true)
					count.Font = Enum.Font.Bangers
					count.AutomaticSize = Enum.AutomaticSize.None
					count.Position = UDim2.fromOffset(6, 2)
					count.Size = UDim2.fromOffset(40, 20)
				end
			end
		end
	end)
end

--------------------------------------------------------------------------------
-- Sleep

local function sleepFade(hours: number, summary: string)
	Screens.close()
	fade.Visible = true
	fadeText.Text = string.format("%d hours.\n\n%s", hours, summary or "")
	TweenService:Create(fade, TweenInfo.new(1.5), { BackgroundTransparency = 0 }):Play()
	task.wait(1.5)
	TweenService:Create(fadeText, TweenInfo.new(1), { TextTransparency = 0 }):Play()
	task.wait(5)
	TweenService:Create(fadeText, TweenInfo.new(1), { TextTransparency = 1 }):Play()
	TweenService:Create(fade, TweenInfo.new(2), { BackgroundTransparency = 1 }):Play()
	task.wait(2)
	fade.Visible = false
	State.flag("Slept", hours)
end

--------------------------------------------------------------------------------
-- Pitching a tent takes time and you have to stand still

local pitching = false
local function pitch()
	if pitching then
		return
	end
	if Items.count(player, "Tent") <= 0 then
		State.fire("Message", "You have no tent in your pack.", "info")
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or State.Mode ~= "Walk" then
		return
	end
	pitching = true
	local windy = ReplicatedStorage:GetAttribute("Weather") == "Storm" or ReplicatedStorage:GetAttribute("Weather") == "Wind"
	local t = Config.Camp.PitchTime * (if windy then 1.8 else 1)
	local start = root.Position
	State.Busy = "Pitching the tent"
	State.BusyTotal = t
	State.BusyUntil = os.clock() + t
	local ok = true
	while os.clock() < State.BusyUntil do
		task.wait(0.2)
		if not root.Parent or (root.Position - start).Magnitude > 4 then
			ok = false
			break
		end
	end
	State.Busy = nil
	pitching = false
	if ok then
		Remotes.event("PitchTent"):FireServer()
		State.flag("Pitched")
	else
		State.fire("Message", "You stop pitching. The tent flaps away from you and you grab it back.", "info")
	end
end

local function cycleOxygen()
	local flows = Config.Body.O2Flows
	local now = player:GetAttribute("O2Flow") or 0
	local index = 1
	for i, f in flows do
		if f == now then
			index = i
		end
	end
	index = index % #flows + 1
	Remotes.event("SetO2Flow"):FireServer(index)
	State.fire("Message", if flows[index] > 0 then string.format("Oxygen %g L/min.", flows[index]) else "Oxygen off.", "info")
end

--------------------------------------------------------------------------------

function Screens.start()
	build()
	Remotes.event("OpenUi").OnClientEvent:Connect(function(name: string, data: any)
		if name == "Close" then
			Screens.close()
		elseif name == "Depot" then
			showDepot()
			State.flag("Depot")
		elseif name == "Tent" then
			showTent(data or {})
		elseif name == "BaseTent" then
			showBaseTent()
		elseif name == "Doctor" then
			showDoctor(data or {})
		end
	end)
	Remotes.event("SleepFade").OnClientEvent:Connect(sleepFade)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.B then
			Remotes.event("UseItem"):FireServer("Bar")
		elseif k == Enum.KeyCode.V then
			Remotes.event("UseItem"):FireServer("Drink")
		elseif k == Enum.KeyCode.O then
			cycleOxygen()
		elseif k == Enum.KeyCode.T then
			task.spawn(pitch)
		elseif k == Enum.KeyCode.I then
			if current == "Pack" then
				Screens.close()
			else
				showPack()
			end
		elseif k == Enum.KeyCode.Escape and current then
			Screens.close()
		end
	end)

	-- live numbers while a screen is open; walking away closes it
	task.spawn(function()
		while true do
			task.wait(0.25)
			if current then
				for _, fn in refreshers do
					fn()
				end
				footer.Text = kgLine()
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and current == "Tent" and currentData and currentData.Tent then
					local tent = currentData.Tent :: Model
					if not tent.Parent or not tent.PrimaryPart or (tent.PrimaryPart.Position - root.Position).Magnitude > 14 then
						Screens.close()
					end
				end
			end
		end
	end)
end

return Screens
