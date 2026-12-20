-- The manga layer: ink outlines on characters, speed lines when you slide
-- or fall, focus lines on big moments, sound effects written on the screen
-- (ザッ on snow, カチッ when a carabiner snaps shut, ハァ ハァ when you are out
-- of breath, ドクン when the heart pounds, ゴォォ in a gust), and big moments
-- shown as a manga panel with an impact flash.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Remotes = require(Shared.Remotes)
local State = require(script.Parent.State)

local Manga = {}

local player = Players.LocalPlayer
local INK = Color3.fromRGB(20, 16, 22)
local PAPER = Color3.fromRGB(252, 250, 244)
local SFX_FONT = Enum.Font.Bangers
local rng = Random.new()

local gui: ScreenGui
local speedLines: { Frame } = {}
local speedHolder: Frame
local focusUntil = 0
local outlineFolder: Folder
local outlines: { [Model]: Highlight } = {}

--------------------------------------------------------------------------------
-- ink outlines

local MAX_OUTLINES = 24

local function outlineFor(model: Model)
	if outlines[model] then
		return
	end
	local h = Instance.new("Highlight")
	h.Adornee = model
	h.FillTransparency = 1
	h.OutlineColor = INK
	h.OutlineTransparency = 0.05
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = outlineFolder
	outlines[model] = h
end

local function updateOutlines()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local here = cam.CFrame.Position
	local wanted: { { m: Model, d: number } } = {}
	for _, p in Players:GetPlayers() do
		local c = p.Character
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if c and root then
			table.insert(wanted, { m = c, d = (root.Position - here).Magnitude })
		end
	end
	local world = workspace:FindFirstChild("ClimbWorld")
	local props = world and world:FindFirstChild("Props")
	local guide = props and props:FindFirstChild("Guide Dorj")
	if guide and guide:IsA("Model") then
		table.insert(wanted, { m = guide, d = (guide:GetPivot().Position - here).Magnitude })
	end
	table.sort(wanted, function(a, b)
		return a.d < b.d
	end)
	local keep: { [Model]: boolean } = {}
	for i, w in wanted do
		if i > MAX_OUTLINES or w.d > 220 then
			break
		end
		keep[w.m] = true
		outlineFor(w.m)
	end
	for m, h in outlines do
		if not keep[m] or not m.Parent then
			h:Destroy()
			outlines[m] = nil
		end
	end
end

--------------------------------------------------------------------------------
-- speed and focus lines

local function buildLines()
	speedHolder = Instance.new("Frame")
	speedHolder.Name = "SpeedLines"
	speedHolder.BackgroundTransparency = 1
	speedHolder.Size = UDim2.fromScale(1, 1)
	speedHolder.Parent = gui
	for i = 1, 56 do
		local l = Instance.new("Frame")
		l.AnchorPoint = Vector2.new(0, 0.5)
		l.BorderSizePixel = 0
		l.BackgroundColor3 = INK
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.5, 0.5)
		l.Rotation = (i / 56) * 360
		l.Parent = speedHolder
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.55, 1),
			NumberSequenceKeypoint.new(1, 0),
		})
		g.Parent = l
		speedLines[i] = l
	end
end

local function drawLines(strength: number)
	local view = gui.AbsoluteSize
	local reach = math.sqrt(view.X * view.X + view.Y * view.Y) * 0.55
	for i, l in speedLines do
		if strength <= 0.01 then
			l.BackgroundTransparency = 1
		else
			local len = reach * (0.8 + rng:NextNumber() * 0.4)
			l.Size = UDim2.fromOffset(len, 1 + rng:NextNumber() * 3 * strength)
			l.Rotation = (i / #speedLines) * 360 + rng:NextNumber(-3, 3)
			l.BackgroundTransparency = math.clamp(1 - strength * rng:NextNumber(0.5, 1), 0, 1)
		end
	end
end

function Manga.focus(seconds: number?)
	focusUntil = os.clock() + (seconds or 0.8)
end

--------------------------------------------------------------------------------
-- sound effects drawn on the screen

-- jp: the big katakana, en: small romaji under it. pos: screen point (px)
-- or nil for near the middle.
function Manga.sfx(jp: string, en: string?, pos: Vector2?, size: number?, color: Color3?)
	local view = gui.AbsoluteSize
	local at = pos or Vector2.new(view.X * rng:NextNumber(0.3, 0.7), view.Y * rng:NextNumber(0.3, 0.55))
	local s = size or 46
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromOffset(at.X, at.Y)
	holder.Size = UDim2.fromOffset(s * 4, s * 1.8)
	holder.Rotation = rng:NextNumber(-14, 14)
	holder.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 1.6
	scale.Parent = holder
	local big = Instance.new("TextLabel")
	big.BackgroundTransparency = 1
	big.Size = UDim2.new(1, 0, 0.72, 0)
	big.Font = SFX_FONT
	big.TextScaled = true
	big.Text = jp
	big.TextColor3 = color or PAPER
	big.Parent = holder
	local st = Instance.new("UIStroke")
	st.Thickness = math.max(2, s / 12)
	st.Color = INK
	st.Parent = big
	local small: TextLabel? = nil
	if en then
		local sm = Instance.new("TextLabel")
		sm.BackgroundTransparency = 1
		sm.Position = UDim2.fromScale(0, 0.7)
		sm.Size = UDim2.new(1, 0, 0.28, 0)
		sm.Font = SFX_FONT
		sm.TextScaled = true
		sm.Text = en
		sm.TextColor3 = INK
		sm.Parent = holder
		local st2 = Instance.new("UIStroke")
		st2.Thickness = 1.5
		st2.Color = PAPER
		st2.Parent = sm
		small = sm
	end
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(0.9, function()
		local info = TweenInfo.new(0.5)
		TweenService:Create(big, info, { TextTransparency = 1 }):Play()
		TweenService:Create(st, info, { Transparency = 1 }):Play()
		if small then
			TweenService:Create(small, info, { TextTransparency = 1 }):Play()
		end
		TweenService:Create(holder, info, { Position = UDim2.fromOffset(at.X, at.Y - 24) }):Play()
		task.wait(0.55)
		holder:Destroy()
	end)
end

-- Screen point of a world position, or nil when behind the camera.
local function screenAt(world: Vector3): Vector2?
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local p, on = cam:WorldToViewportPoint(world)
	if not on then
		return nil
	end
	return Vector2.new(p.X, p.Y)
end

local function nearMe(dy: number, dx: number?): Vector2?
	local c = player.Character
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local cam = workspace.CurrentCamera
	local right = cam and cam.CFrame.RightVector or Vector3.xAxis
	return screenAt(root.Position + Vector3.new(0, dy, 0) + right * (dx or 0))
end

--------------------------------------------------------------------------------
-- big moments: a panel with an impact flash

local panelToken = 0
function Manga.panel(title: string, sub: string?)
	panelToken += 1
	local token = panelToken
	local view = gui.AbsoluteSize
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 0.15
	flash.ZIndex = 5
	flash.Parent = gui
	TweenService:Create(flash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
	task.delay(0.4, function()
		flash:Destroy()
	end)
	Manga.focus(1.2)

	local bars: { Frame } = {}
	for _, top in { true, false } do
		local b = Instance.new("Frame")
		b.BorderSizePixel = 0
		b.BackgroundColor3 = Color3.new(0, 0, 0)
		b.AnchorPoint = Vector2.new(0, if top then 1 else 0)
		b.Position = UDim2.fromScale(0, if top then 0 else 1)
		b.Size = UDim2.new(1, 0, 0.11, 0)
		b.ZIndex = 4
		b.Parent = gui
		TweenService:Create(b, TweenInfo.new(0.3), { Position = UDim2.fromScale(0, if top then 0.11 else 0.89) }):Play()
		table.insert(bars, b)
	end

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.3)
	card.Size = UDim2.fromOffset(math.min(view.X * 0.8, 760), 120)
	card.BackgroundColor3 = PAPER
	card.Rotation = -2
	card.ZIndex = 6
	card.Parent = gui
	local st = Instance.new("UIStroke")
	st.Thickness = 5
	st.Color = INK
	st.Parent = card
	local scale = Instance.new("UIScale")
	scale.Scale = 1.35
	scale.Parent = card
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.new(0, 16, 0, 8)
	t.Size = UDim2.new(1, -32, 0, if sub then 66 else 104)
	t.Font = SFX_FONT
	t.TextScaled = true
	t.TextColor3 = INK
	t.Text = string.upper(title)
	t.ZIndex = 7
	t.Parent = card
	if sub then
		local s = Instance.new("TextLabel")
		s.BackgroundTransparency = 1
		s.Position = UDim2.new(0, 16, 0, 76)
		s.Size = UDim2.new(1, -32, 0, 34)
		s.Font = Enum.Font.Antique
		s.TextScaled = true
		s.TextColor3 = Color3.fromRGB(70, 66, 74)
		s.Text = sub
		s.ZIndex = 7
		s.Parent = card
	end
	TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	task.delay(4, function()
		if token ~= panelToken then
			card:Destroy()
			for _, b in bars do
				b:Destroy()
			end
			return
		end
		local info = TweenInfo.new(0.5)
		TweenService:Create(card, info, { Position = UDim2.fromScale(0.5, -0.2) }):Play()
		for i, b in bars do
			TweenService:Create(b, info, { Position = UDim2.fromScale(0, if i == 1 then 0 else 1) }):Play()
		end
		task.wait(0.55)
		card:Destroy()
		for _, b in bars do
			b:Destroy()
		end
	end)
end

--------------------------------------------------------------------------------

function Manga.start()
	gui = Instance.new("ScreenGui")
	gui.Name = "ClimbManga"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")
	buildLines()

	outlineFolder = Instance.new("Folder")
	outlineFolder.Name = "ClimbOutlines"
	outlineFolder.Parent = workspace.CurrentCamera

	-- a little more colour and contrast: anime skies, inked shadows
	local grade = Lighting:FindFirstChild("MangaGrade") :: ColorCorrectionEffect?
	if not grade then
		local g = Instance.new("ColorCorrectionEffect")
		g.Name = "MangaGrade"
		g.Saturation = 0.12
		g.Contrast = 0.1
		g.Parent = Lighting
	end

	-- ink mode (N): the world in black and white, like the printed page
	local ink = Instance.new("ColorCorrectionEffect")
	ink.Name = "InkMode"
	ink.Enabled = false
	ink.Saturation = -1
	ink.Contrast = 0.32
	ink.Brightness = 0.02
	ink.Parent = Lighting
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.N then
			ink.Enabled = not ink.Enabled
			for _, h in outlines do
				h.OutlineTransparency = if ink.Enabled then 0 else 0.05
			end
			State.fire("Message", if ink.Enabled then "Ink mode on (N)" else "Ink mode off", "info")
		end
	end)

	-- big moments from the server and the game
	State.on("Panel", function(title: string, sub: string?)
		Manga.panel(title, sub)
	end)

	-- reactions to what the climber does
	local lastMode = State.Mode
	local lastClipped = State.Clipped
	local walked = 0
	local lastPos: Vector3? = nil
	local nextBreath = 0
	local nextHeart = 0
	local nextFocusCheck = 0
	local lastBusy: string? = nil

	State.on("Message", function(text: string)
		if string.find(text, "gust") then
			Manga.sfx("ゴォォ", "GOOOO", nil, 58, Color3.fromRGB(220, 230, 240))
		elseif string.find(text, "rope comes tight") or string.find(text, "snaps tight") then
			Manga.sfx("ガクン", "GAKUN", nearMe(2), 56)
			Manga.focus(0.8)
		elseif string.find(text, "pick bites") then
			Manga.sfx("ザシュッ", "ZASHU", nearMe(1), 52)
		end
	end)

	Remotes.event("Notify").OnClientEvent:Connect(function(text: string, kind: string)
		if kind == "big" and string.find(text, "Summit") then
			Manga.sfx("ドン", "DON", nil, 90, Color3.fromRGB(255, 214, 80))
		end
	end)

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		-- speed lines from how fast you are going
		local c = player.Character
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		local strength = 0
		if root then
			local v = root.AssemblyLinearVelocity.Magnitude
			if State.Mode == "Slide" or State.Mode == "Fall" then
				strength = math.clamp((v - 8) / 40, 0.15, 1)
			end
		end
		if now < focusUntil then
			strength = math.max(strength, 0.7 * (focusUntil - now) / 0.8)
		end
		drawLines(math.min(strength, 1))

		-- mode changes
		if State.Mode ~= lastMode then
			if State.Mode == "Slide" then
				Manga.sfx("ズザッ", "ZUZA", nearMe(0), 60)
			elseif State.Mode == "Fall" then
				Manga.sfx("ヒュッ", "HYU", nearMe(2), 54)
			elseif lastMode == "Fall" then
				Manga.sfx("ドサッ", "DOSA", nearMe(-1), 64)
			elseif State.Mode == "Jumar" then
				Manga.sfx("ギュッ", "GYU", nearMe(2), 40)
			end
			lastMode = State.Mode
		end
		if State.Clipped ~= lastClipped then
			if State.Clipped then
				Manga.sfx("カチッ", "KACHI", nearMe(1, 1.5), 44)
			end
			lastClipped = State.Clipped
		end
		local busy = State.Busy or (player:GetAttribute("Busy") :: string?)
		if busy ~= lastBusy then
			if busy == "Pitching the tent" then
				Manga.sfx("バサッ", "BASA", nearMe(1), 54)
			elseif busy == "Melting snow" then
				Manga.sfx("シュー", "SHUU", nearMe(0.5), 44, Color3.fromRGB(200, 230, 255))
			elseif busy == "Placing protection" then
				Manga.sfx("カン カン", "KAN KAN", nearMe(1.5), 46)
			end
			lastBusy = busy
		end

		-- footsteps in snow, now and then
		if root and State.Mode == "Walk" then
			if lastPos then
				walked += (root.Position - lastPos).Magnitude
			end
			if walked > 26 then
				walked = 0
				if rng:NextNumber() < 0.5 then
					local snow = State.Surface == "Snow"
					Manga.sfx(if snow then "ザッ" else "カッ", if snow then "ZAK" else "KAK", nearMe(-2.5, rng:NextNumber(-2, 2)), 30)
				end
			end
		end
		lastPos = if root then root.Position else nil

		-- out of breath
		if now > nextBreath and State.Breath < 22 then
			nextBreath = now + 2.4
			Manga.sfx("ハァ ハァ", "HAA HAA", nearMe(3, 2), 36, Color3.fromRGB(240, 244, 255))
		end
		local hr = player:GetAttribute("HeartRate")
		if now > nextHeart and type(hr) == "number" and hr > 150 then
			nextHeart = now + 60 / hr * 4
			Manga.sfx("ドクン", "DOKUN", nearMe(1, -2), 44, Color3.fromRGB(255, 120, 130))
		end

		if now > nextFocusCheck then
			nextFocusCheck = now + 1
			updateOutlines()
		end
	end)
end

return Manga
