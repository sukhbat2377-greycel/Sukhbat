-- The character creator and wardrobe, drawn like a manga page: a big face
-- panel, your climber turning in a second panel, and the clothes rack.
--
-- New climbers start here with the basic look. Later, press C at Base Camp
-- to change. Free items and items earned on the mountain are worn with one
-- click; Robux items can be tried on (for 30 seconds) and bought once.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Remotes = require(Shared.Remotes)
local Cosmetics = require(Shared.Cosmetics)
local AnimeFace = require(Shared.AnimeFace)
local State = require(script.Parent.State)

local Wardrobe = {}

local player = Players.LocalPlayer
local PAPER = Color3.fromRGB(250, 248, 242)
local INK = Color3.fromRGB(24, 20, 26)
local TONE = Color3.fromRGB(226, 222, 214)
local RED = Color3.fromRGB(210, 40, 50)
local HEAD = Enum.Font.Bangers
local BODY = Enum.Font.GothamMedium

local gui: ScreenGui
local refs: { [string]: any } = {}
local draft: { [string]: string } = {}
local slot = "Hair"
local selected: string? = nil
local isOpen = false
local closedSignal = Instance.new("BindableEvent")
local portrait: any = nil
local viewModel: Model? = nil
local spin = 0

local function decode(s: any): any
	if type(s) ~= "string" then
		return nil
	end
	local ok, v = pcall(HttpService.JSONDecode, HttpService, s)
	return if ok then v else nil
end

local function ownedSet(): { [string]: boolean }
	local set = {}
	local list = decode(player:GetAttribute("Owned"))
	if type(list) == "table" then
		for _, id in list do
			set[id] = true
		end
	end
	return set
end

local function progress(): Cosmetics.Progress
	return {
		BestMeters = player:GetAttribute("BestMeters"),
		Summits = player:GetAttribute("Summits"),
		SummitsNoO2 = player:GetAttribute("SummitsNoO2"),
	}
end

local function owns(item: Cosmetics.Item): boolean
	return Cosmetics.owns(item, ownedSet(), progress())
end

local function currentLook(): { [string]: string }
	return Cosmetics.sanitize(decode(player:GetAttribute("Look")))
end

--------------------------------------------------------------------------------
-- little builders

local function inked(f: GuiObject, px: number?)
	local s = Instance.new("UIStroke")
	s.Thickness = px or 3
	s.Color = INK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return s
end

local function text(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = BODY
	l.TextColor3 = INK
	l.TextWrapped = true
	for k, v in props do
		(l :: any)[k] = v
	end
	return l
end

local function button(props: { [string]: any }): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = PAPER
	b.BorderSizePixel = 0
	b.Font = HEAD
	b.TextColor3 = INK
	b.TextSize = 20
	for k, v in props do
		(b :: any)[k] = v
	end
	inked(b, 2.5)
	return b
end

local function panel(parent: Instance, pos: UDim2, size: UDim2, rot: number?): Frame
	local f = Instance.new("Frame")
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = PAPER
	f.BorderSizePixel = 0
	f.Rotation = rot or 0
	f.Parent = parent
	inked(f, 4)
	return f
end

--------------------------------------------------------------------------------
-- preview

local function refreshPortrait()
	if portrait then
		portrait:set(draft)
	end
end

local function cloneCharacter()
	local wm = refs.world :: WorldModel
	if viewModel then
		viewModel:Destroy()
		viewModel = nil
	end
	local c = player.Character
	if not c then
		return
	end
	local was = c.Archivable
	c.Archivable = true
	local copy = c:Clone()
	c.Archivable = was
	if not copy then
		return
	end
	for _, d in copy:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("ParticleEmitter") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = d.Name == "HumanoidRootPart"
		end
	end
	local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = true
		copy.PrimaryPart = root
		copy:PivotTo(CFrame.new(0, 3, 0))
	end
	copy.Parent = wm
	viewModel = copy
end

local previewToken = 0
local function preview()
	refreshPortrait()
	previewToken += 1
	local token = previewToken
	Remotes.event("PreviewLook"):FireServer(draft)
	task.delay(0.6, function()
		if token == previewToken and isOpen then
			cloneCharacter()
		end
	end)
end

--------------------------------------------------------------------------------
-- the rack

local renderGrid: () -> ()

local function setInfo(item: Cosmetics.Item?)
	local info = refs.info
	if not item then
		info.Name.Text = ""
		info.Desc.Text = ""
		info.Action.Visible = false
		return
	end
	info.Name.Text = string.upper(item.Name)
	local have = owns(item)
	local worn = currentLook()[item.Slot] == item.Id
	local desc = item.Text or ""
	if not have and item.Unlock then
		desc = (if desc ~= "" then desc .. "  " else "") .. "Keep climbing to unlock it."
	elseif not have then
		desc = (if desc ~= "" then desc .. "  " else "") .. "Looks only. Bought once, yours for good."
	end
	info.Desc.Text = desc
	local action = info.Action :: TextButton
	action.Visible = true
	if have and worn then
		action.Text = "WEARING"
		action.BackgroundColor3 = TONE
	elseif have then
		action.Text = "WEAR"
		action.BackgroundColor3 = PAPER
	elseif item.Unlock then
		action.Text = "LOCKED: " .. string.upper(Cosmetics.priceText(item))
		action.BackgroundColor3 = TONE
	else
		action.Text = string.format("BUY  %d R$", item.Price or 0)
		action.BackgroundColor3 = Color3.fromRGB(255, 220, 90)
	end
end

local function commit()
	-- only owned pieces go into the saved look
	local look = currentLook()
	for s, id in draft do
		local item = Cosmetics.ById[id]
		if item and owns(item) then
			look[s] = id
		end
	end
	Remotes.event("SetLook"):FireServer(look)
	return look
end

local function onAction()
	local item = selected and Cosmetics.ById[selected]
	if not item then
		return
	end
	if owns(item) then
		draft[item.Slot] = item.Id
		commit()
		task.delay(0.3, function()
			renderGrid()
			setInfo(item)
		end)
	elseif not item.Unlock then
		if item.ProductId then
			MarketplaceService:PromptProductPurchase(player, item.ProductId)
		elseif RunService:IsStudio() then
			Remotes.event("StudioGrant"):FireServer(item.Id)
		else
			State.fire("Message", "This item isn't on sale yet.", "info")
		end
	end
end

local function swatch(card: Frame, item: Cosmetics.Item)
	local sw = Instance.new("Frame")
	sw.AnchorPoint = Vector2.new(0.5, 0)
	sw.Position = UDim2.new(0.5, 0, 0, 8)
	sw.Size = UDim2.new(1, -16, 0, 40)
	sw.BorderSizePixel = 0
	sw.BackgroundColor3 = TONE
	sw.Parent = card
	inked(sw, 1.5)
	if item.Colors then
		local n = math.min(#item.Colors, 3)
		for i = 1, n do
			local part = Instance.new("Frame")
			part.BorderSizePixel = 0
			part.BackgroundColor3 = item.Colors[i]
			part.Position = UDim2.fromScale((i - 1) / n, 0)
			part.Size = UDim2.fromScale(1 / n, 1)
			part.Parent = sw
		end
	elseif item.Color then
		sw.BackgroundColor3 = item.Color
	end
	if item.Slot == "Eyes" or item.Slot == "Mark" then
		-- draw the actual face piece
		sw.BackgroundColor3 = Cosmetics.get(draft, "Skin").Color or TONE
		sw.ClipsDescendants = true
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.fromScale(0.5, if item.Slot == "Eyes" then 0.5 else 0.15)
		holder.Size = UDim2.fromOffset(110, 110)
		holder.Parent = sw
		local look = table.clone(draft)
		look[item.Slot] = item.Id
		task.defer(function()
			AnimeFace.new(holder, look)
		end)
	elseif item.Style and not item.Color and not item.Colors then
		local t = text({ Size = UDim2.fromScale(1, 1), Text = item.Style, Font = HEAD, TextSize = 18, Parent = sw })
		t.TextColor3 = INK
	end
end

renderGrid = function()
	local grid = refs.grid :: ScrollingFrame
	for _, c in grid:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local look = currentLook()
	for i, item in Cosmetics.BySlot[slot] or {} do
		local card = Instance.new("TextButton")
		card.Name = item.Id
		card.Text = ""
		card.AutoButtonColor = true
		card.BackgroundColor3 = PAPER
		card.BorderSizePixel = 0
		card.LayoutOrder = i
		card.Parent = grid
		local st = inked(card, if draft[slot] == item.Id then 4 else 2)
		if draft[slot] == item.Id then
			st.Color = RED
		end
		swatch(card, item)
		text({
			Position = UDim2.new(0, 4, 0, 50),
			Size = UDim2.new(1, -8, 0, 18),
			Text = item.Name,
			TextSize = 13,
			Font = Enum.Font.GothamBold,
			TextScaled = false,
			Parent = card,
		})
		local have = owns(item)
		local tag = text({
			Position = UDim2.new(0, 4, 1, -22),
			Size = UDim2.new(1, -8, 0, 18),
			Text = if look[slot] == item.Id then "WEARING" elseif have then "OWNED" else Cosmetics.priceText(item),
			TextSize = 13,
			Font = HEAD,
			Parent = card,
		})
		if not have then
			tag.TextColor3 = if item.Unlock then Color3.fromRGB(90, 90, 100) else RED
		end
		card.MouseButton1Click:Connect(function()
			selected = item.Id
			draft[slot] = item.Id
			preview()
			renderGrid()
			setInfo(item)
		end)
	end
end

local function renderTabs()
	for _, c in refs.tabs:GetChildren() do
		if c:IsA("TextButton") then
			c.BackgroundColor3 = if c.Name == slot then INK else PAPER
			c.TextColor3 = if c.Name == slot then PAPER else INK
		end
	end
end

--------------------------------------------------------------------------------

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "ClimbWardrobe"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.35
	dim.Parent = gui

	local page = panel(gui, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.94, 0.9))
	page.AnchorPoint = Vector2.new(0.5, 0.5)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(1180, 680)
	limit.Parent = page
	refs.page = page

	refs.title = text({
		Position = UDim2.new(0, 18, 0, 8),
		Size = UDim2.new(0.6, 0, 0, 44),
		Font = HEAD,
		TextSize = 40,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "WARDROBE",
		Parent = page,
	})
	refs.subtitle = text({
		Position = UDim2.new(0, 20, 0, 50),
		Size = UDim2.new(0.6, 0, 0, 18),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(90, 90, 96),
		Text = "",
		Parent = page,
	})
	local done = button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 14),
		Size = UDim2.fromOffset(150, 42),
		Text = "DONE  ▶",
		TextSize = 24,
		Parent = page,
	})
	done.MouseButton1Click:Connect(function()
		Wardrobe.close()
	end)

	-- left: face panel and body panel, slightly crooked like a manga page
	local facePanel = panel(page, UDim2.new(0, 18, 0, 80), UDim2.new(0.36, -24, 0.46, -50), -1.5)
	facePanel.BackgroundColor3 = Color3.fromRGB(236, 240, 246)
	facePanel.ClipsDescendants = true
	local faceHolder = Instance.new("Frame")
	faceHolder.BackgroundTransparency = 1
	faceHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	faceHolder.Position = UDim2.fromScale(0.5, 0.56)
	faceHolder.Size = UDim2.fromScale(1.2, 1.2)
	local ar = Instance.new("UIAspectRatioConstraint")
	ar.AspectRatio = 1
	ar.Parent = faceHolder
	faceHolder.Parent = facePanel
	refs.faceHolder = faceHolder
	-- skin and hair behind the drawn face
	local skin = Instance.new("Frame")
	skin.Name = "Skin"
	skin.AnchorPoint = Vector2.new(0.5, 0.5)
	skin.Position = UDim2.fromScale(0.5, 0.56)
	skin.Size = UDim2.fromScale(0.62, 0.72)
	skin.BorderSizePixel = 0
	skin.Parent = faceHolder
	local sc = Instance.new("UICorner")
	sc.CornerRadius = UDim.new(0.45, 0)
	sc.Parent = skin
	inked(skin, 3)
	local hairBack = Instance.new("Frame")
	hairBack.Name = "Hair"
	hairBack.AnchorPoint = Vector2.new(0.5, 0.5)
	hairBack.Position = UDim2.fromScale(0.5, 0.3)
	hairBack.Size = UDim2.fromScale(0.72, 0.36)
	hairBack.BorderSizePixel = 0
	hairBack.Parent = faceHolder
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0.5, 0)
	hc.Parent = hairBack
	inked(hairBack, 3)
	local faceLayer = Instance.new("Frame")
	faceLayer.BackgroundTransparency = 1
	faceLayer.Size = UDim2.fromScale(1, 1)
	faceLayer.ZIndex = 2
	faceLayer.Parent = faceHolder
	refs.faceLayer = faceLayer
	refs.skin = skin
	refs.hairBack = hairBack

	local bodyPanel = panel(page, UDim2.new(0, 18, 0.46, 40), UDim2.new(0.36, -24, 0.54, -58), 1)
	bodyPanel.BackgroundColor3 = Color3.fromRGB(214, 226, 238)
	local vp = Instance.new("ViewportFrame")
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(170, 170, 180)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.4, -1, -0.6)
	vp.Parent = bodyPanel
	local world = Instance.new("WorldModel")
	world.Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = vp
	vp.CurrentCamera = cam
	refs.world = world
	refs.cam = cam

	-- right: tabs, rack, info
	local right = Instance.new("Frame")
	right.BackgroundTransparency = 1
	right.Position = UDim2.new(0.36, 12, 0, 80)
	right.Size = UDim2.new(0.64, -30, 1, -96)
	right.Parent = page

	local tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.Size = UDim2.new(1, 0, 0, 74)
	tabs.Parent = right
	local tl = Instance.new("UIGridLayout")
	tl.CellSize = UDim2.new(1 / 6, -6, 0, 32)
	tl.CellPadding = UDim2.fromOffset(6, 6)
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Parent = tabs
	refs.tabs = tabs
	for i, s in Cosmetics.Slots do
		local b = button({ Name = s.Key, Text = string.upper(s.Name), TextSize = 16, LayoutOrder = i, Parent = tabs })
		b.MouseButton1Click:Connect(function()
			slot = s.Key
			selected = draft[slot]
			renderTabs()
			renderGrid()
			setInfo(selected and Cosmetics.ById[selected])
		end)
	end

	local grid = Instance.new("ScrollingFrame")
	grid.Position = UDim2.new(0, 0, 0, 84)
	grid.Size = UDim2.new(1, 0, 1, -84 - 96)
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 8
	grid.ScrollBarImageColor3 = INK
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.Parent = right
	local gl = Instance.new("UIGridLayout")
	gl.CellSize = UDim2.fromOffset(124, 100)
	gl.CellPadding = UDim2.fromOffset(10, 10)
	gl.SortOrder = Enum.SortOrder.LayoutOrder
	gl.Parent = grid
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.Parent = grid
	refs.grid = grid

	local info = panel(right, UDim2.new(0, 0, 1, -86), UDim2.new(1, 0, 0, 82))
	info.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	refs.info = {
		Name = text({ Position = UDim2.new(0, 12, 0, 6), Size = UDim2.new(0.62, 0, 0, 28), Font = HEAD, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, Parent = info }),
		Desc = text({
			Position = UDim2.new(0, 12, 0, 34),
			Size = UDim2.new(0.62, 0, 0, 42),
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = info,
		}),
		Action = button({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.new(0.34, 0, 0, 46), TextSize = 24, Parent = info }),
	}
	refs.info.Action.MouseButton1Click:Connect(onAction)

	portrait = AnimeFace.new(faceLayer, draft)
end

local function paintPortraitBack()
	refs.skin.BackgroundColor3 = Cosmetics.get(draft, "Skin").Color or PAPER
	refs.hairBack.BackgroundColor3 = Cosmetics.get(draft, "HairColor").Color or INK
	local style = Cosmetics.get(draft, "Hair").Style
	local tall = style == "Spiky" and 0.42 or 0.36
	refs.hairBack.Size = UDim2.fromScale(if style == "Long" or style == "Bob" then 0.8 else 0.72, tall)
end

function Wardrobe.open(first: boolean?)
	if isOpen then
		return
	end
	isOpen = true
	draft = currentLook()
	selected = draft[slot]
	refs.title.Text = if first then "CREATE YOUR CLIMBER" else "WARDROBE"
	refs.subtitle.Text = if first
		then "You start with the basics. Earn more on the mountain, or buy a look for a few Robux. Gear works the same whatever it looks like."
		else "Free, earned and bought looks. Your gear works the same whatever it looks like."
	gui.Enabled = true
	refs.page.Position = UDim2.fromScale(0.5, 0.56)
	TweenService:Create(refs.page, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Position = UDim2.fromScale(0.5, 0.5) }):Play()
	renderTabs()
	renderGrid()
	setInfo(selected and Cosmetics.ById[selected])
	paintPortraitBack()
	refreshPortrait()
	cloneCharacter()
end

function Wardrobe.close()
	if not isOpen then
		return
	end
	isOpen = false
	commit()
	gui.Enabled = false
	if viewModel then
		viewModel:Destroy()
		viewModel = nil
	end
	closedSignal:Fire()
end

function Wardrobe.isOpen(): boolean
	return isOpen
end

-- For a brand-new climber: open the creator and wait until it is closed.
function Wardrobe.firstRun()
	while player:GetAttribute("DataLoaded") ~= true do
		player:GetAttributeChangedSignal("DataLoaded"):Wait()
	end
	if player:GetAttribute("LookSet") == true then
		return
	end
	if not player.Character then
		player.CharacterAdded:Wait()
	end
	task.wait(1.5)
	Wardrobe.open(true)
	closedSignal.Event:Wait()
end

function Wardrobe.start()
	build()
	player:GetAttributeChangedSignal("Owned"):Connect(function()
		if isOpen then
			renderGrid()
			setInfo(selected and Cosmetics.ById[selected])
		end
	end)
	player:GetAttributeChangedSignal("Look"):Connect(function()
		if isOpen then
			local look = currentLook()
			-- a purchase puts the item on: show it as chosen
			for s, id in look do
				if draft[s] ~= id and Cosmetics.ById[draft[s]] and owns(Cosmetics.ById[draft[s]]) then
					draft[s] = id
				end
			end
			renderGrid()
			setInfo(selected and Cosmetics.ById[selected])
			task.delay(0.5, cloneCharacter)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.C then
			if isOpen then
				Wardrobe.close()
			elseif State.Meters < Cosmetics.WardrobeMaxMeters then
				Wardrobe.open(false)
			else
				State.fire("Message", "Your spare clothes are down at Base Camp. (C there to change)", "info")
			end
		elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
			Wardrobe.close()
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		if not isOpen then
			return
		end
		paintPortraitBack()
		portrait:update()
		spin += dt * 0.5
		local cam = refs.cam :: Camera
		local target = Vector3.new(0, 3.2, 0)
		cam.CFrame = CFrame.lookAt(target + Vector3.new(math.sin(spin) * 11, 1.2, -math.cos(spin) * 11), target)
	end)
end

return Wardrobe
