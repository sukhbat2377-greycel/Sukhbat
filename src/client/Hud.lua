-- Minimal HUD: altitude, stamina, chalk, cold, gear, rope, messages and
-- the climber's own thoughts. Built entirely in code, no assets needed.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local ContextActionService = game:GetService("ContextActionService")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local RouteData = require(Shared.RouteData)
local Remotes = require(Shared.Remotes)
local State = require(script.Parent.State)

local Hud = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.GothamMedium
local FONT_BOLD = Enum.Font.GothamBold
local WHITE = Color3.fromRGB(240, 240, 236)
local DIM = Color3.fromRGB(170, 170, 165)
local WARN = Color3.fromRGB(255, 120, 90)

local gui: ScreenGui
local refs: { [string]: any } = {}
local gearShown = false
local gearFlashUntil = 0

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextColor3 = WHITE
	l.TextStrokeTransparency = 0.6
	l.TextStrokeColor3 = Color3.new(0, 0, 0)
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props do
		(l :: any)[k] = v
	end
	return l
end

local function bar(parent: Instance, name: string, pos: UDim2, size: UDim2, color: Color3): (Frame, Frame)
	local back = Instance.new("Frame")
	back.Name = name
	back.Position = pos
	back.Size = size
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 22)
	back.BackgroundTransparency = 0.45
	back.BorderSizePixel = 0
	back.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = back
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	corner:Clone().Parent = fill
	return back, fill
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "ClimbHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function rescale()
		local size = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(size.Y / 820, size.X / 1280), 0.55, 1)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	-- overlays (cold / pain)
	local cold = Instance.new("Frame")
	cold.Name = "ColdOverlay"
	cold.Size = UDim2.fromScale(1, 1)
	cold.BackgroundColor3 = Color3.fromRGB(170, 210, 255)
	cold.BackgroundTransparency = 1
	cold.BorderSizePixel = 0
	cold.ZIndex = 0
	cold.Parent = gui
	refs.cold = cold
	local pain = cold:Clone()
	pain.Name = "PainOverlay"
	pain.BackgroundColor3 = Color3.fromRGB(120, 0, 0)
	pain.Parent = gui
	refs.pain = pain

	local black = Instance.new("Frame")
	black.Name = "Fade"
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.ZIndex = 50
	black.Parent = gui
	refs.black = black

	-- top left: where am I
	local alt = label({
		Name = "Altitude",
		Position = UDim2.new(0, 24, 0, 18),
		Size = UDim2.new(0, 400, 0, 30),
		Font = FONT_BOLD,
		TextSize = 26,
		TextTransparency = 0.15,
	})
	alt.Parent = gui
	refs.alt = alt
	local section = label({
		Name = "Section",
		Position = UDim2.new(0, 26, 0, 50),
		Size = UDim2.new(0, 400, 0, 20),
		TextSize = 16,
		TextColor3 = DIM,
	})
	section.Parent = gui
	refs.section = section
	local climate = label({
		Name = "Climate",
		Position = UDim2.new(0, 26, 0, 70),
		Size = UDim2.new(0, 420, 0, 20),
		TextSize = 15,
		TextColor3 = DIM,
	})
	climate.Parent = gui
	refs.climate = climate
	local status = label({
		Name = "Status",
		Position = UDim2.new(0, 26, 0, 90),
		Size = UDim2.new(0, 420, 0, 20),
		TextSize = 15,
		TextColor3 = WARN,
	})
	status.Parent = gui
	refs.status = status

	-- right: gear and rope
	local gear = label({
		Name = "Gear",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 70),
		Size = UDim2.new(0, 260, 0, 260),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = DIM,
		RichText = true,
		Visible = false,
	})
	gear.Parent = gui
	refs.gear = gear

	-- bottom: stamina + chalk
	local stamina, staminaFill = bar(gui, "Stamina", UDim2.new(0.5, 0, 1, -64), UDim2.new(0, 360, 0, 9), WHITE)
	refs.stamina, refs.staminaFill = stamina, staminaFill
	local cap = Instance.new("Frame")
	cap.Name = "Cap"
	cap.AnchorPoint = Vector2.new(1, 0)
	cap.Position = UDim2.fromScale(1, 0)
	cap.Size = UDim2.fromScale(0, 1)
	cap.BackgroundColor3 = Color3.fromRGB(90, 30, 30)
	cap.BackgroundTransparency = 0.2
	cap.BorderSizePixel = 0
	cap.Parent = stamina
	refs.staminaCap = cap
	local _, gripFill = bar(gui, "Grip", UDim2.new(0.5, 0, 1, -50), UDim2.new(0, 360, 0, 4), Color3.fromRGB(200, 205, 215))
	refs.gripFill = gripFill
	local barLabel = label({
		Name = "BarLabel",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, -42),
		Size = UDim2.new(0, 360, 0, 16),
		TextSize = 12,
		TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "STAMINA  ·  CHALK",
	})
	barLabel.Parent = gui
	refs.barLabel = barLabel

	local hint = label({
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, -90),
		Size = UDim2.new(0, 800, 0, 20),
		TextSize = 14,
		TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	hint.Parent = gui
	refs.hint = hint

	local busy = label({
		Name = "Busy",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.62, 0),
		Size = UDim2.new(0, 400, 0, 24),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	busy.Parent = gui
	refs.busy = busy

	-- messages (top center)
	local log = Instance.new("Frame")
	log.Name = "Log"
	log.AnchorPoint = Vector2.new(0.5, 0)
	log.Position = UDim2.new(0.5, 0, 0, 70)
	log.Size = UDim2.new(0, 700, 0, 120)
	log.BackgroundTransparency = 1
	log.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = log
	refs.log = log

	-- big title (checkpoints)
	local title = label({
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.new(0, 900, 0, 60),
		Font = FONT_BOLD,
		TextSize = 44,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	title.Parent = gui
	refs.title = title

	-- inner voice
	local thought = label({
		Name = "Thought",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -120),
		Size = UDim2.new(0, 900, 0, 40),
		Font = Enum.Font.SourceSansItalic,
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 60,
	})
	thought.Parent = gui
	refs.thought = thought

	-- controls panel
	local help = Instance.new("Frame")
	help.Name = "Controls"
	help.AnchorPoint = Vector2.new(1, 1)
	help.Position = UDim2.new(1, -24, 1, -24)
	help.Size = UDim2.new(0, 300, 0, 306)
	help.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
	help.BackgroundTransparency = 0.35
	help.BorderSizePixel = 0
	help.Visible = false
	help.Parent = gui
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0, 8)
	hc.Parent = help
	local helpText = label({
		Position = UDim2.new(0, 14, 0, 10),
		Size = UDim2.new(1, -28, 1, -20),
		TextSize = 14,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		Text = table.concat({
			"<b>CONTROLS</b>  (K to hide)",
			"",
			"<b>E</b>  grab the wall / catch a hold",
			"<b>W A S D</b>  reach with one hand",
			"<b>Space</b>  jump for a far hold (dyno)",
			"<b>R</b> hold  shake out and rest",
			"<b>C</b>  chalk up",
			"<b>G</b>  tie in at a belay / clip a bolt",
			"<b>F</b>  place a piton or ice screw",
			"<b>X</b>  let go",
			"<b>H</b>  treat injuries   <b>U</b>  untie",
			"<b>I</b>  check your gear",
			"",
			"On the rope: <b>W</b> climb it, <b>S</b> lower.",
		}, "\n"),
	})
	helpText.Parent = help
	refs.help = help
end

--------------------------------------------------------------------------------

local logOrder = 0
local function pushLog(text: string, color: Color3, duration: number)
	logOrder += 1
	local l = label({
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 17,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = text,
		LayoutOrder = logOrder,
	})
	l.Parent = refs.log
	local children = {}
	for _, c in refs.log:GetChildren() do
		if c:IsA("TextLabel") then
			table.insert(children, c)
		end
	end
	if #children > 4 then
		table.sort(children, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		children[1]:Destroy()
	end
	task.delay(duration, function()
		if l.Parent then
			local tw = TweenService:Create(l, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 })
			tw:Play()
			tw.Completed:Wait()
			l:Destroy()
		end
	end)
end

local titleToken = 0
local function showTitle(text: string)
	titleToken += 1
	local token = titleToken
	local t = refs.title
	t.Text = text
	TweenService:Create(t, TweenInfo.new(1.2), { TextTransparency = 0, TextStrokeTransparency = 0.7 }):Play()
	task.delay(4.5, function()
		if token == titleToken then
			TweenService:Create(t, TweenInfo.new(1.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local thoughtToken = 0
local function showThought(text: string)
	thoughtToken += 1
	local token = thoughtToken
	local t = refs.thought
	t.Text = ""
	t.TextTransparency = 0
	t.TextStrokeTransparency = 0.8
	task.spawn(function()
		for i = 1, #text do
			if token ~= thoughtToken then
				return
			end
			t.Text = string.sub(text, 1, i)
			task.wait(0.035)
		end
		task.wait(5)
		if token == thoughtToken then
			TweenService:Create(t, TweenInfo.new(2), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

function Hud.message(text: string, kind: string)
	if kind == "big" then
		showTitle(text)
	elseif kind == "thought" then
		showThought(text)
	elseif kind == "warn" then
		pushLog(text, WARN, 4)
	elseif kind == "hint" then
		pushLog(text, DIM, 2)
	else
		pushLog(text, WHITE, 4.5)
	end
end

--------------------------------------------------------------------------------

local function sectionAt(height: number): string
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if height < 8 and root and root.Position.Z < Config.WorldOrigin.Z - 12 then
		return "Base Camp"
	end
	for _, s in RouteData.Sections do
		if height < s.Top then
			return s.Name
		end
	end
	return "Summit"
end

local function clockText(): string
	local t = Lighting.ClockTime
	return string.format("%02d:%02d", math.floor(t), math.floor((t % 1) * 60))
end

local function gearText(): string
	local function a(name: string)
		return player:GetAttribute("Gear_" .. name)
	end
	local lines = {}
	local function line(text: string, have: boolean)
		table.insert(lines, if have then text else '<font transparency="0.6">' .. text .. "</font>")
	end
	line(string.format("Chalk  %d", a("Chalk") or 0), (a("Chalk") or 0) > 0)
	line("Helmet", a("Helmet") == true)
	line("Rope", a("Rope") == true)
	line(string.format("Quickdraws  %d", a("Quickdraws") or 0), (a("Quickdraws") or 0) > 0)
	line(string.format("Pitons  %d", a("Pitons") or 0), (a("Pitons") or 0) > 0)
	line("Ice axes", a("IceAxes") == true)
	line("Crampons", a("Crampons") == true)
	line(string.format("Ice screws  %d", a("IceScrews") or 0), (a("IceScrews") or 0) > 0)
	line("Down jacket", a("Jacket") == true)
	line(string.format("First aid  %d", a("FirstAid") or 0), (a("FirstAid") or 0) > 0)
	table.insert(lines, "")
	if State.TiedIn then
		local m = Config.MetersPerStud
		table.insert(
			lines,
			string.format(
				'<font color="#ffffff">Rope  %d / %d m</font>',
				math.floor(State.RopeUsed * m),
				math.floor(Config.Rope.Length * m)
			)
		)
	elseif State.Mode == "Climbing" and State.Height > 8 then
		table.insert(lines, '<font color="#ff9a80">Unroped</font>')
	end
	return table.concat(lines, "\n")
end

local function update()
	local h = State.Height
	local meters = Config.BaseElevationMeters + h * Config.MetersPerStud
	refs.alt.Text = string.format("%d m", math.floor(meters))
	local hold = if State.Mode == "Climbing" and State.HoldName ~= "" then "  ·  " .. State.HoldName else ""
	refs.section.Text = sectionAt(h) .. hold

	local weather = ReplicatedStorage:GetAttribute("Weather") or "Clear"
	local air = player:GetAttribute("AirTemp")
	local body = player:GetAttribute("BodyTemp") or 37
	refs.climate.Text = string.format(
		"%s  ·  %s  ·  %s%s",
		weather,
		clockText(),
		if air then string.format("%d°C", math.floor(air + 0.5)) else "--",
		if body < 36.5 then string.format("  ·  body %.1f°C", body) else ""
	)

	local st = {}
	if player:GetAttribute("Injury_Ankle") then
		table.insert(st, "Sprained ankle")
	end
	if player:GetAttribute("Injury_Hand") then
		table.insert(st, "Injured hand")
	end
	if body < Config.Climate.HypothermiaTemp then
		table.insert(st, "Hypothermia")
	elseif body < Config.Climate.NumbTemp then
		table.insert(st, "Numb fingers")
	end
	if h > Config.Climate.DeathZoneHeight then
		table.insert(st, "Thin air")
	end
	if player:GetAttribute("NearWarmth") then
		table.insert(st, "Warming up")
	end
	refs.status.Text = table.concat(st, "  ·  ")

	local nearRack = false
	local character0 = player.Character
	local root0 = character0 and character0:FindFirstChild("HumanoidRootPart") :: BasePart?
	local world = workspace:FindFirstChild("ClimbWorld")
	local rack = world and world:FindFirstChild("Markers") and (world :: any).Markers:FindFirstChild("GearRack")
	if root0 and rack then
		nearRack = (root0.Position - rack.Position).Magnitude < 26
	end
	refs.gear.Visible = gearShown or nearRack or os.clock() < gearFlashUntil
	if refs.gear.Visible then
		refs.gear.Text = gearText()
	end

	local working = State.Mode ~= "Ground" or State.Stamina < State.MaxStamina - 1 or State.Grip < 0.98
	refs.stamina.Visible = working
	refs.gripFill.Parent.Visible = working
	refs.barLabel.Visible = working or State.TiedIn
	local max = State.MaxStamina
	refs.staminaFill.Size = UDim2.fromScale(math.clamp(State.Stamina / Config.Stamina.Max, 0, 1), 1)
	refs.staminaCap.Size = UDim2.fromScale(1 - max / Config.Stamina.Max, 1)
	if State.Slipping then
		refs.staminaFill.BackgroundColor3 = if os.clock() % 0.3 < 0.15 then WARN else WHITE
	elseif State.Resting then
		refs.staminaFill.BackgroundColor3 = Color3.fromRGB(150, 220, 160)
	else
		refs.staminaFill.BackgroundColor3 = WHITE
	end
	refs.gripFill.Size = UDim2.fromScale(State.Grip, 1)
	local rope = if State.TiedIn
		then string.format(
			"  ·  ROPE %d / %d m",
			math.floor(State.RopeUsed * Config.MetersPerStud),
			math.floor(Config.Rope.Length * Config.MetersPerStud)
		)
		else ""
	refs.barLabel.Text = (if State.Slipping
		then "YOUR GRIP IS FAILING"
		elseif State.Resting then "SHAKING OUT"
		else "STAMINA  ·  CHALK") .. rope
	refs.hint.Text = State.Hint

	local busyText = ({ Chalk = "Chalking up...", Place = "Placing protection...", Treat = "Treating injuries..." })[State.Busy or ""]
	refs.busy.Text = busyText or ""

	-- overlays
	local coldAmount = math.clamp((Config.Climate.NumbTemp + 0.5 - body) / 3, 0, 1)
	refs.cold.BackgroundTransparency = 1 - coldAmount * 0.35
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local hurt = if hum and hum.MaxHealth > 0 then 1 - hum.Health / hum.MaxHealth else 0
	refs.pain.BackgroundTransparency = 1 - math.clamp(hurt - 0.4, 0, 1) * 0.5
end

function Hud.start()
	build()
	State.on("Message", Hud.message)
	Remotes.event("Notify").OnClientEvent:Connect(Hud.message)
	ContextActionService:BindAction("ClimbHelp", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			refs.help.Visible = not refs.help.Visible
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.K)
	ContextActionService:BindAction("ClimbGear", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			gearShown = not gearShown
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.I)
	player.AttributeChanged:Connect(function(name)
		if string.sub(name, 1, 5) == "Gear_" then
			gearFlashUntil = os.clock() + 4
		end
	end)

	-- dying: the world goes dark, then you wake at the last camp
	local function onCharacter(char: Model)
		local black = refs.black
		TweenService:Create(black, TweenInfo.new(2.5), { BackgroundTransparency = 1 }):Play()
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if hum then
			hum.Died:Connect(function()
				TweenService:Create(black, TweenInfo.new(1.6), { BackgroundTransparency = 0 }):Play()
			end)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	RunService.RenderStepped:Connect(update)
end

return Hud
