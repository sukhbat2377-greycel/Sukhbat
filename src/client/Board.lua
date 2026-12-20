-- The job board and the outfitter, drawn as manga pages: paper, ink,
-- screentone, notes pinned at an angle and a red price stamp.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Remotes = require(Shared.Remotes)
local Jobs = require(Shared.Jobs)
local Outfitter = require(Shared.Outfitter)
local Items = require(Shared.Items)

local Board = {}

local player = Players.LocalPlayer
local PAPER = Color3.fromRGB(250, 248, 242)
local NOTE = Color3.fromRGB(246, 242, 228)
local INK = Color3.fromRGB(24, 20, 26)
local GREY = Color3.fromRGB(110, 106, 112)
local RED = Color3.fromRGB(200, 36, 40)
local GOLD = Color3.fromRGB(255, 214, 80)
local HEAD = Enum.Font.Bangers
local BODY = Enum.Font.GothamMedium
local HAND = Enum.Font.PermanentMarker

local gui: ScreenGui
local page: Frame
local title: TextLabel
local sub: TextLabel
local money: TextLabel
local body: ScrollingFrame
local openName: string? = nil
local data: any = nil
local rng = Random.new()

local function inked(f: GuiObject, px: number?, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = px or 3
	s.Color = color or INK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return s
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = BODY
	l.TextColor3 = INK
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function button(parent: Instance, label: string, color: Color3, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Font = HEAD
	b.TextSize = 24
	b.TextColor3 = INK
	b.Text = label
	b.Parent = parent
	inked(b, 3)
	b.MouseButton1Click:Connect(onClick)
	return b
end

-- Screentone: rows of dots, the manga way of shading.
local function tone(parent: Instance, alpha: number)
	local holder = Instance.new("Frame")
	holder.Name = "Tone"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.ClipsDescendants = true
	holder.ZIndex = 0
	holder.Parent = parent
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(3, 3)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.Parent = holder
	for _ = 1, 260 do
		local d = Instance.new("Frame")
		d.BackgroundColor3 = INK
		d.BackgroundTransparency = alpha
		d.BorderSizePixel = 0
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = d
		d.Parent = holder
	end
	return holder
end

local function credits(): number
	local c = player:GetAttribute("Credits")
	return if type(c) == "number" then c else 0
end

local function clear()
	for _, c in body:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

function Board.close()
	if not openName then
		return
	end
	openName = nil
	gui.Enabled = false
end

local function show(name: string)
	openName = name
	gui.Enabled = true
	page.Position = UDim2.fromScale(0.5, 0.56)
	TweenService:Create(page, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Position = UDim2.fromScale(0.5, 0.5) }):Play()
end

local function stamp(parent: Instance, s: string, pos: UDim2, rot: number, color: Color3?)
	local t = text(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(120, 44),
		Font = HEAD,
		TextSize = 28,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = color or RED,
		Rotation = rot,
		Text = s,
	})
	local st = Instance.new("UIStroke")
	st.Color = color or RED
	st.Thickness = 3
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = t
	return t
end

--------------------------------------------------------------------------------
-- the job board

local function jobNote(job: Jobs.Job, order: number, current: boolean)
	local card = Instance.new("Frame")
	card.Name = job.Id
	card.LayoutOrder = order
	card.BackgroundColor3 = if current then Color3.fromRGB(255, 244, 196) else NOTE
	card.BorderSizePixel = 0
	card.Rotation = rng:NextNumber(-1.2, 1.2)
	card.Size = UDim2.new(1, -16, 0, 128)
	card.Parent = body
	inked(card, if current then 4 else 2.5)
	local pin = Instance.new("Frame")
	pin.AnchorPoint = Vector2.new(0.5, 0.5)
	pin.Position = UDim2.new(0.5, 0, 0, 2)
	pin.Size = UDim2.fromOffset(14, 14)
	pin.BackgroundColor3 = RED
	pin.Parent = card
	local pc = Instance.new("UICorner")
	pc.CornerRadius = UDim.new(1, 0)
	pc.Parent = pin
	inked(pin, 2)

	local kind = if job.Kind == "Carry" then "LOAD CARRY" elseif job.Kind == "Rotation" then "ROTATION" else "CLEAN-UP"
	text(card, { Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -200, 0, 18), Font = HEAD, TextSize = 18, TextColor3 = GREY, Text = kind })
	text(card, { Position = UDim2.fromOffset(16, 28), Size = UDim2.new(1, -200, 0, 30), Font = HAND, TextSize = 24, Text = job.Title })
	text(card, { Position = UDim2.fromOffset(16, 60), Size = UDim2.new(1, -200, 0, 38), TextSize = 14, TextYAlignment = Enum.TextYAlignment.Top, Text = job.Text })
	local facts = {}
	if job.Kg > 0 then
		table.insert(facts, string.format("%d kg", job.Kg))
	end
	table.insert(facts, if job.Kind == "Cleanup" then string.format("%d bottles", job.Count or 1) else "to " .. job.To)
	text(card, { Position = UDim2.fromOffset(16, 98), Size = UDim2.new(1, -200, 0, 18), Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = GREY, Text = table.concat(facts, "   ·   ") })

	stamp(card, "Rs " .. job.Pay, UDim2.new(1, -92, 0, 34), rng:NextNumber(-10, -4))
	if current then
		local b = button(card, "DROP", PAPER, function()
			Remotes.event("JobAction"):FireServer("drop")
		end)
		b.AnchorPoint = Vector2.new(1, 1)
		b.Position = UDim2.new(1, -20, 1, -12)
		b.Size = UDim2.fromOffset(140, 38)
	else
		local b = button(card, "TAKE IT", GOLD, function()
			Remotes.event("JobAction"):FireServer("accept", job.Id)
		end)
		b.AnchorPoint = Vector2.new(1, 1)
		b.Position = UDim2.new(1, -20, 1, -12)
		b.Size = UDim2.fromOffset(140, 38)
		if type(data) == "table" and data.Current then
			b.AutoButtonColor = false
			b.BackgroundColor3 = Color3.fromRGB(220, 216, 208)
			b.TextColor3 = GREY
		end
	end
end

local function showJobs()
	title.Text = "JOB BOARD"
	clear()
	local current = player:GetAttribute("Job")
	local order = 0
	if type(current) == "string" and Jobs.ById[current] then
		local h = text(body, { Size = UDim2.new(1, 0, 0, 26), Font = HEAD, TextSize = 24, Text = "YOUR JOB", LayoutOrder = 0 })
		h.TextColor3 = RED
		jobNote(Jobs.ById[current], 1, true)
		order = 2
	end
	local h = text(body, { Size = UDim2.new(1, 0, 0, 26), Font = HEAD, TextSize = 24, Text = "POSTED TODAY", LayoutOrder = order })
	h.TextColor3 = INK
	for i, id in (type(data) == "table" and data.Offers) or {} do
		local j = Jobs.ById[id]
		if j and id ~= current then
			jobNote(j, order + i, false)
		end
	end
	show("Jobs")
end

--------------------------------------------------------------------------------
-- the outfitter

local ICON = { Axe = "⛏", Radio = "📻", Bag = "🛏", Tent = "⛺", Boot = "🥾", Suit = "🧥", Bottle = "🧯" }

local function weightLine(u: Outfitter.Upgrade): string
	if u.Item == "" then
		return "no weight"
	end
	local before = if u.Item == "Boots" then Items.BootsKg else (Items.Defs[u.Item] and Items.Defs[u.Item].Kg or 0)
	return string.format("%g kg  ->  %g kg", before, u.Kg)
end

local function showShop()
	title.Text = "OUTFITTER"
	clear()
	local owned = (type(data) == "table" and data.Owned) or {}
	local note = text(body, {
		Size = UDim2.new(1, 0, 0, 34),
		TextSize = 14,
		TextColor3 = GREY,
		LayoutOrder = 0,
		Text = "Everything you need to summit is free at the depot. This is lighter kit for rupees earned on the job board. Every kilo you don't carry is oxygen you keep.",
	})
	note.TextYAlignment = Enum.TextYAlignment.Top
	for i, u in Outfitter.List do
		local have = owned[u.Id] == true
		local card = Instance.new("Frame")
		card.LayoutOrder = i
		card.Size = UDim2.new(1, -16, 0, 118)
		card.BackgroundColor3 = PAPER
		card.BorderSizePixel = 0
		card.Parent = body
		inked(card, 2.5)
		local art = Instance.new("Frame")
		art.Position = UDim2.fromOffset(10, 10)
		art.Size = UDim2.new(0, 96, 1, -20)
		art.BackgroundColor3 = Color3.fromRGB(232, 230, 224)
		art.BorderSizePixel = 0
		art.Parent = card
		inked(art, 2)
		tone(art, 0.75)
		local glyph = text(art, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextSize = 54, Font = Enum.Font.GothamBold, Text = ICON[u.Icon] or "?" })
		glyph.ZIndex = 2
		text(card, { Position = UDim2.fromOffset(120, 10), Size = UDim2.new(1, -300, 0, 30), Font = HAND, TextSize = 24, Text = u.Name })
		text(card, { Position = UDim2.fromOffset(120, 42), Size = UDim2.new(1, -300, 0, 36), TextSize = 14, TextYAlignment = Enum.TextYAlignment.Top, Text = u.Text })
		text(card, { Position = UDim2.fromOffset(120, 80), Size = UDim2.new(1, -300, 0, 18), Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = GREY, Text = weightLine(u) })
		if have then
			stamp(card, "OWNED", UDim2.new(1, -90, 0.5, 0), -8, INK)
		else
			stamp(card, "Rs " .. u.Price, UDim2.new(1, -90, 0, 30), rng:NextNumber(-10, -4))
			local afford = credits() >= u.Price
			local b = button(card, if afford then "BUY" else "NEED Rs " .. (u.Price - credits()), if afford then GOLD else Color3.fromRGB(220, 216, 208), function()
				Remotes.event("ShopBuy"):FireServer(u.Id)
			end)
			b.AnchorPoint = Vector2.new(1, 1)
			b.Position = UDim2.new(1, -16, 1, -10)
			b.Size = UDim2.fromOffset(150, 36)
			b.TextSize = if afford then 24 else 18
		end
	end
	show("Shop")
end

--------------------------------------------------------------------------------

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "ClimbBoard"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 18
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.4
	dim.Parent = gui

	page = Instance.new("Frame")
	page.AnchorPoint = Vector2.new(0.5, 0.5)
	page.Position = UDim2.fromScale(0.5, 0.5)
	page.Size = UDim2.fromScale(0.8, 0.86)
	page.BackgroundColor3 = PAPER
	page.BorderSizePixel = 0
	page.Rotation = -0.6
	page.Parent = gui
	inked(page, 5)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(860, 720)
	limit.Parent = page
	-- a corner of screentone, and a heavy black bar under the title
	local corner = Instance.new("Frame")
	corner.BackgroundTransparency = 1
	corner.Position = UDim2.new(1, -200, 0, 0)
	corner.Size = UDim2.fromOffset(200, 74)
	corner.ClipsDescendants = true
	corner.Parent = page
	tone(corner, 0.55)
	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromOffset(0, 72)
	bar.Size = UDim2.new(1, 0, 0, 6)
	bar.BackgroundColor3 = INK
	bar.BorderSizePixel = 0
	bar.Parent = page

	title = text(page, { Position = UDim2.fromOffset(20, 8), Size = UDim2.new(0.6, 0, 0, 46), Font = HEAD, TextSize = 46, Text = "" })
	sub = text(page, { Position = UDim2.fromOffset(22, 50), Size = UDim2.new(0.6, 0, 0, 18), TextSize = 14, TextColor3 = GREY, Text = "" })
	money = text(page, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -76, 0, 16),
		Size = UDim2.fromOffset(220, 40),
		Font = HEAD,
		TextSize = 32,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	local x = button(page, "X", PAPER, function()
		Board.close()
	end)
	x.AnchorPoint = Vector2.new(1, 0)
	x.Position = UDim2.new(1, -16, 0, 16)
	x.Size = UDim2.fromOffset(44, 44)
	x.TextSize = 30

	body = Instance.new("ScrollingFrame")
	body.Position = UDim2.fromOffset(20, 92)
	body.Size = UDim2.new(1, -40, 1, -108)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ScrollBarThickness = 8
	body.ScrollBarImageColor3 = INK
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.CanvasSize = UDim2.new()
	body.Parent = page
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 14)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = body
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 8)
	pad.Parent = body
end

function Board.start()
	build()
	Remotes.event("OpenUi").OnClientEvent:Connect(function(name: string, d: any)
		if name == "Jobs" then
			data = d
			showJobs()
		elseif name == "Shop" then
			data = d
			showShop()
		elseif name == "Close" then
			Board.close()
		end
	end)
	player:GetAttributeChangedSignal("Job"):Connect(function()
		if openName == "Jobs" then
			showJobs()
		end
	end)
	player:GetAttributeChangedSignal("Credits"):Connect(function()
		if openName == "Shop" then
			showShop()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Escape then
			Board.close()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if not openName then
			return
		end
		money.Text = "Rs " .. credits()
		if openName == "Jobs" and type(data) == "table" and type(data.EndsAt) == "number" then
			local left = math.max(0, data.EndsAt - workspace:GetServerTimeNow())
			sub.Text = string.format("New jobs posted in %d:%02d", math.floor(left / 60), math.floor(left % 60))
		elseif openName == "Shop" then
			sub.Text = "Lighter gear, paid in rupees. Never for Robux."
		end
		-- walking away closes it
		local c = player.Character
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		local markers = workspace:FindFirstChild("ClimbWorld") and workspace.ClimbWorld:FindFirstChild("Markers")
		local m = markers and markers:FindFirstChild(if openName == "Jobs" then "Jobs" else "Shop")
		if root and m and m:IsA("BasePart") and (m.Position - root.Position).Magnitude > 40 then
			Board.close()
		end
	end)
end

return Board
