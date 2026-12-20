-- The HUD: where you are, and what your body is doing. Altitude, oxygen
-- saturation and heart rate, breath, food, water, core temperature,
-- frostbite, bottled oxygen, pack weight and acclimatization, plus the
-- warnings that matter. Messages and the climber's thoughts as before.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local State = require(script.Parent.State)

local Hud = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.GothamMedium
local FONT_BOLD = Enum.Font.GothamBold
local WHITE = Color3.fromRGB(240, 240, 236)
local DIM = Color3.fromRGB(165, 168, 172)
local WARN = Color3.fromRGB(255, 120, 90)
local AMBER = Color3.fromRGB(255, 196, 90)
-- the vitals are printed on paper: darker inks
local INK = Color3.fromRGB(24, 20, 26)
local GREY = Color3.fromRGB(104, 100, 108)
local V_OK = Color3.fromRGB(30, 130, 70)
local V_AMBER = Color3.fromRGB(196, 116, 0)
local V_BAD = Color3.fromRGB(200, 40, 40)

local gui: ScreenGui
local refs: { [string]: any } = {}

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

local function corner(parent: Instance, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 6)
	c.Parent = parent
end

-- One line of the vitals panel: a name, a value, and an optional bar.
local function row(parent: Instance, order: number, name: string, withBar: boolean): { [string]: any }
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, if withBar then 30 else 20)
	f.LayoutOrder = order
	f.Parent = parent
	local n = label({ Size = UDim2.new(0.45, 0, 0, 18), Text = name, TextSize = 13, TextColor3 = GREY, TextStrokeTransparency = 1, Parent = f })
	local v = label({
		Size = UDim2.new(0.55, 0, 0, 18),
		Position = UDim2.fromScale(0.45, 0),
		TextSize = 14,
		Font = FONT_BOLD,
		TextColor3 = INK,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = f,
	})
	local out = { frame = f, name = n, value = v }
	if withBar then
		local back = Instance.new("Frame")
		back.Size = UDim2.new(1, 0, 0, 6)
		back.Position = UDim2.fromOffset(0, 21)
		back.BackgroundColor3 = Color3.fromRGB(222, 218, 210)
		back.BackgroundTransparency = 0
		back.BorderSizePixel = 0
		back.Parent = f
		corner(back, 3)
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = WHITE
		fill.BorderSizePixel = 0
		fill.Parent = back
		corner(fill, 3)
		out.fill = fill
	end
	return out
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "ClimbHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	-- where you are
	local place = Instance.new("Frame")
	place.Name = "Place"
	place.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
	place.BackgroundTransparency = 0.45
	place.Position = UDim2.fromOffset(16, 52)
	place.Size = UDim2.fromOffset(250, 74)
	place.Visible = false -- the instrument panel (Instruments.lua) shows where you are
	place.Parent = gui
	corner(place, 8)
	refs.where = label({ Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 18), TextSize = 13, TextColor3 = DIM, Text = "", Parent = place })
	refs.altitude = label({ Position = UDim2.fromOffset(12, 22), Size = UDim2.new(1, -24, 0, 30), TextSize = 28, Font = FONT_BOLD, Text = "", Parent = place })
	refs.sky = label({ Position = UDim2.fromOffset(12, 52), Size = UDim2.new(1, -24, 0, 16), TextSize = 12, TextColor3 = DIM, Text = "", Parent = place })

	-- the body
	local panel = Instance.new("Frame")
	panel.Name = "Vitals"
	panel.BackgroundColor3 = Color3.fromRGB(250, 248, 242)
	panel.BackgroundTransparency = 0.04
	panel.Rotation = -0.6
	panel.Position = UDim2.fromOffset(16, 56)
	panel.Size = UDim2.fromOffset(250, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Parent = gui
	local ink = Instance.new("UIStroke")
	ink.Thickness = 3
	ink.Color = INK
	ink.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = panel
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 2)
	list.Parent = panel
	refs.spo2 = row(panel, 1, "Oxygen saturation", true)
	refs.breath = row(panel, 2, "Breath", true)
	refs.energy = row(panel, 3, "Energy", true)
	refs.water = row(panel, 4, "Water", true)
	refs.core = row(panel, 5, "Core temperature", false)
	refs.frost = row(panel, 6, "Frostbite", false)
	refs.o2 = row(panel, 7, "Bottled oxygen", false)
	refs.pack = row(panel, 8, "Pack", false)
	refs.acclim = row(panel, 9, "Acclimatized to", false)
	refs.status = label({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextSize = 13,
		Font = FONT_BOLD,
		TextColor3 = V_BAD,
		TextStrokeTransparency = 1,
		LayoutOrder = 10,
		Text = "",
		Parent = panel,
	})

	-- centre: title, thought, hint, busy bar
	local thoughtBox = Instance.new("Frame")
	thoughtBox.Name = "Narration"
	thoughtBox.AnchorPoint = Vector2.new(0.5, 0)
	thoughtBox.Position = UDim2.new(0.5, 0, 0.25, 0)
	thoughtBox.Size = UDim2.fromOffset(520, 0)
	thoughtBox.AutomaticSize = Enum.AutomaticSize.Y
	thoughtBox.BackgroundColor3 = Color3.fromRGB(252, 250, 244)
	thoughtBox.BackgroundTransparency = 1
	thoughtBox.BorderSizePixel = 0
	thoughtBox.Visible = false
	thoughtBox.Parent = gui
	refs.thoughtStroke = Instance.new("UIStroke")
	refs.thoughtStroke.Thickness = 3
	refs.thoughtStroke.Color = Color3.fromRGB(20, 16, 22)
	refs.thoughtStroke.Transparency = 1
	refs.thoughtStroke.Parent = thoughtBox
	local tpad = Instance.new("UIPadding")
	tpad.PaddingTop = UDim.new(0, 10)
	tpad.PaddingBottom = UDim.new(0, 10)
	tpad.PaddingLeft = UDim.new(0, 16)
	tpad.PaddingRight = UDim.new(0, 16)
	tpad.Parent = thoughtBox
	refs.thoughtBox = thoughtBox
	refs.thought = label({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextSize = 21,
		Font = Enum.Font.Antique,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(24, 20, 26),
		TextStrokeTransparency = 1,
		TextTransparency = 1,
		Text = "",
		Parent = thoughtBox,
	})
	refs.hint = label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -110),
		Size = UDim2.new(0.6, 0, 0, 22),
		TextSize = 17,
		Font = FONT_BOLD,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = AMBER,
		Text = "",
		Parent = gui,
	})
	local busy = Instance.new("Frame")
	busy.AnchorPoint = Vector2.new(0.5, 1)
	busy.Position = UDim2.new(0.5, 0, 1, -84)
	busy.Size = UDim2.fromOffset(260, 18)
	busy.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
	busy.BackgroundTransparency = 0.35
	busy.Visible = false
	busy.Parent = gui
	corner(busy, 4)
	local busyFill = Instance.new("Frame")
	busyFill.BackgroundColor3 = AMBER
	busyFill.BorderSizePixel = 0
	busyFill.Size = UDim2.fromScale(0, 1)
	busyFill.Parent = busy
	corner(busyFill, 4)
	local busyText = label({ Size = UDim2.fromScale(1, 1), TextSize = 12, Font = FONT_BOLD, TextXAlignment = Enum.TextXAlignment.Center, Text = "", Parent = busy })
	busyText.ZIndex = 2
	refs.busy, refs.busyFill, refs.busyText = busy, busyFill, busyText

	-- message log
	local log = Instance.new("Frame")
	log.Name = "Log"
	log.AnchorPoint = Vector2.new(0.5, 1)
	log.Position = UDim2.new(0.5, 0, 1, -140)
	log.Size = UDim2.new(0.7, 0, 0, 130)
	log.BackgroundTransparency = 1
	log.Parent = gui
	local ll = Instance.new("UIListLayout")
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.VerticalAlignment = Enum.VerticalAlignment.Bottom
	ll.Parent = log
	refs.log = log

	-- controls
	refs.help = label({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromOffset(340, 200),
		TextSize = 13,
		TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextWrapped = true,
		Text = table.concat({
			"Shift  careful steps",
			"E  clip / unclip / clip past anchor / place protection",
			"W / S on a steep line  jumar up / rappel down",
			"Space at a steep face  front-point with tools",
			"F (hold) while sliding  self-arrest",
			"B  eat a bar     V  drink     O  oxygen flow",
			"T  pitch tent     I  pack and medicine",
			"C  wardrobe (Base Camp)     N  ink mode",
			"H  hide this",
		}, "\n"),
		Parent = gui,
	})
end

--------------------------------------------------------------------------------

local logOrder = 0
local function pushLog(text: string, color: Color3, duration: number)
	logOrder += 1
	local l = label({
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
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

-- Big moments become a manga panel (Manga.lua): "Title  ·  subtitle".
local function showTitle(text: string)
	local a, b = string.match(text, "^(.-)%s+·%s+(.+)$")
	State.fire("Panel", a or text, b)
end

-- The climber's thoughts, in a manga narration box: white, inked border,
-- typed out letter by letter.
local thoughtToken = 0
local function showThought(text: string)
	thoughtToken += 1
	local token = thoughtToken
	local box = refs.thoughtBox
	local t = refs.thought
	local st = refs.thoughtStroke
	t.Text = ""
	t.TextTransparency = 0
	box.BackgroundTransparency = 0.04
	st.Transparency = 0
	box.Visible = true
	box.Rotation = (math.random() - 0.5) * 3
	task.spawn(function()
		for i = 1, #text do
			if token ~= thoughtToken then
				return
			end
			t.Text = string.sub(text, 1, i)
			task.wait(0.03)
		end
		task.wait(5)
		if token == thoughtToken then
			local info = TweenInfo.new(1.5)
			TweenService:Create(t, info, { TextTransparency = 1 }):Play()
			TweenService:Create(box, info, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(st, info, { Transparency = 1 }):Play()
		end
	end)
end

function Hud.message(text: string, kind: string)
	if kind == "big" then
		showTitle(text)
	elseif kind == "thought" then
		showThought(text)
	elseif kind == "warn" then
		pushLog(text, WARN, 6)
	else
		pushLog(text, WHITE, 5)
	end
end

--------------------------------------------------------------------------------

local function attr(name: string, default: number): number
	local v = player:GetAttribute(name)
	return if type(v) == "number" then v else default
end

local function setBar(r: { [string]: any }, frac: number, color: Color3)
	r.fill.Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1)
	r.fill.BackgroundColor3 = color
end

-- green at or above good, amber between, red below bad
local function grade(v: number, good: number, bad: number): Color3
	if v >= good then
		return V_OK
	elseif v >= bad then
		return V_AMBER
	end
	return V_BAD
end

local function thousands(n: number): string
	local s = tostring(math.floor(n))
	local out = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return out
end

local function update()
	local meters = State.Meters
	refs.where.Text = string.upper(State.Place)
	refs.altitude.Text = thousands(meters) .. " m"
	local t = Lighting.ClockTime
	local weather = ReplicatedStorage:GetAttribute("Weather") or "Clear"
	refs.sky.Text = string.format(
		"%02d:%02d  ·  %s  ·  %d°C, wind %d km/h, feels %d°C",
		math.floor(t),
		math.floor((t % 1) * 60),
		weather,
		attr("AirTemp", 0),
		attr("WindKmh", 0),
		attr("WindChill", 0)
	)

	local sat = attr("SpO2", 90)
	refs.spo2.value.Text = string.format("%d%%   %d bpm", math.floor(sat + 0.5), math.floor(attr("HeartRate", 70)))
	refs.spo2.value.TextColor3 = grade(sat, 80, 65)
	setBar(refs.spo2, (sat - 40) / 60, grade(sat, 80, 65))

	refs.breath.value.Text = if State.Breath < 20 then "gasping" elseif State.Breath < 50 then "hard" else "steady"
	setBar(refs.breath, State.Breath / 100, Color3.fromRGB(50, 110, 200):Lerp(V_BAD, 1 - State.Breath / 100))

	local energy = attr("Energy", 2000)
	refs.energy.value.Text = thousands(energy) .. " kcal"
	setBar(refs.energy, energy / Config.Body.EnergyMax, grade(energy, 1200, 400))

	local hyd = attr("Hydration", 0)
	local bottle = attr("Water", 0)
	refs.water.value.Text = string.format("%s  ·  %.1f L carried", if hyd > -1 then "fine" elseif hyd > -2.5 then "thirsty" else "dehydrated", bottle)
	setBar(refs.water, 1 + hyd / 5, grade(hyd, -1, -2.5))

	local core = attr("CoreTemp", 37)
	refs.core.value.Text = string.format("%.1f °C%s", core, if player:GetAttribute("Sheltered") then "  (sheltered)" else "")
	refs.core.value.TextColor3 = grade(core, 36, 35)

	local frost = attr("Frostbite", 0)
	refs.frost.frame.Visible = frost > 1
	refs.frost.value.Text = if frost >= 50 then "frostbite" elseif frost >= 25 then "frostnip" else "cold fingers"
	refs.frost.value.TextColor3 = grade(-frost, -25, -50)

	local bottles = attr("Item_O2Bottle", 0)
	local flow = attr("O2Flow", 0)
	local litres = attr("O2Litres", 0)
	if bottles <= 0 or not player:GetAttribute("Item_Mask") then
		refs.o2.value.Text = if bottles > 0 then "no mask" else "none"
		refs.o2.value.TextColor3 = GREY
	else
		local left = ""
		if flow > 0 then
			local mins = litres / flow
			left = string.format("  ·  %d:%02d h", math.floor(mins / 60), math.floor(mins % 60))
		end
		refs.o2.value.Text = string.format("%g L/min  ·  %d × %d L%s", flow, bottles, math.floor(litres), left)
		refs.o2.value.TextColor3 = if flow > 0 then V_OK else INK
	end

	local kg = attr("PackKg", 10)
	refs.pack.value.Text = string.format("%.1f / %d kg", kg, Config.Pack.MaxKg)
	refs.pack.value.TextColor3 = grade(-kg, -18, -24)
	refs.acclim.value.Text = thousands(math.floor(attr("Acclim", 5150) / 10) * 10) .. " m"

	-- conditions, worst first
	local s = {}
	if attr("HACE", 0) > 0 then
		table.insert(s, "HACE: swelling of the brain. Descend!")
	end
	if attr("HAPE", 0) > 0 then
		table.insert(s, "HAPE: fluid in the lungs. Descend!")
	end
	local ams = attr("AMS", 0)
	if ams >= 60 then
		table.insert(s, "Severe mountain sickness")
	elseif ams >= 35 then
		table.insert(s, "Moderate mountain sickness")
	elseif ams >= 15 then
		table.insert(s, "Mild mountain sickness")
	end
	if core < 35 then
		table.insert(s, "Hypothermia")
	end
	if energy <= 0 then
		table.insert(s, "Out of energy")
	end
	if meters > Config.Body.DeathZone then
		table.insert(s, "Death zone")
	end
	if attr("Deterioration", 0) > 40 then
		table.insert(s, "Wasting away: go down to recover")
	end
	if player:GetAttribute("Injury_Ankle") then
		table.insert(s, "Injured ankle")
	end
	refs.status.Text = table.concat(s, "\n")

	refs.hint.Text = State.Hint
	State.Hint = ""

	local busyName = State.Busy or player:GetAttribute("Busy")
	if busyName then
		local untilT = if State.Busy then State.BusyUntil else attr("BusyUntil", 0)
		local now = if State.Busy then os.clock() else workspace:GetServerTimeNow()
		local total = if State.Busy then State.BusyTotal else attr("BusyTotal", 20)
		refs.busy.Visible = true
		refs.busyText.Text = busyName
		refs.busyFill.Size = UDim2.fromScale(math.clamp(1 - (untilT - now) / total, 0, 1), 1)
	else
		refs.busy.Visible = false
	end
end

function Hud.start()
	build()
	State.on("Message", Hud.message)
	Remotes.event("Notify").OnClientEvent:Connect(Hud.message)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.H then
			refs.help.Visible = not refs.help.Visible
		end
	end)
	RunService.RenderStepped:Connect(update)
	-- the key list stays up for the first minute; H brings it back
	task.delay(60, function()
		refs.help.Visible = false
	end)
end

return Hud
