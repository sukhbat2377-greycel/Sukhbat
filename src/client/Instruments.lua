-- The instrument panel in the bottom right, printed like a page of the
-- expedition's field notebook: the oxygen bottle and your blood oxygen, a
-- compass with the wind on it, the time and the weather (and what's coming,
-- if you can hear the forecast), your altitude on a strip of the route with
-- the camps marked, and below it your rupees, summits and current job.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Jobs = require(Shared.Jobs)
local State = require(script.Parent.State)

local Instruments = {}

local player = Players.LocalPlayer
local PAPER = Color3.fromRGB(250, 248, 242)
local INK = Color3.fromRGB(24, 20, 26)
local GREY = Color3.fromRGB(104, 100, 108)
local RED = Color3.fromRGB(200, 36, 40)
local GREEN = Color3.fromRGB(30, 130, 70)
local ORANGE = Color3.fromRGB(232, 110, 30)
local HEAD = Enum.Font.Bangers
local BODY = Enum.Font.GothamBold

-- camp altitudes on the route (metres), for the strip
local MARKS = {
	{ "BC", 5150 },
	{ "C1", 5940 },
	{ "C2", 6480 },
	{ "C3", 7100 },
	{ "C4", 7930 },
	{ "TOP", 8546 },
}

local refs: { [string]: any } = {}

local function inked(f: GuiObject, px: number?)
	local s = Instance.new("UIStroke")
	s.Thickness = px or 2
	s.Color = INK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return s
end

local function round(f: GuiObject)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = f
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = BODY
	l.TextColor3 = INK
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function cell(parent: Instance, x: number, w: number, title: string): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Position = UDim2.fromOffset(x, 0)
	f.Size = UDim2.new(0, w, 1, 0)
	f.Parent = parent
	local head = Instance.new("Frame")
	head.BackgroundColor3 = INK
	head.BorderSizePixel = 0
	head.Size = UDim2.new(1, 0, 0, 22)
	head.Parent = f
	text(head, { Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -8, 1, 0), Font = HEAD, TextSize = 19, TextColor3 = PAPER, Text = title })
	if x > 0 then
		local rule = Instance.new("Frame")
		rule.BackgroundColor3 = INK
		rule.BorderSizePixel = 0
		rule.Size = UDim2.new(0, 3, 1, 0)
		rule.Parent = f
	end
	return f
end

local function thousands(n: number): string
	local s = tostring(math.floor(n))
	local out = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return out
end

local function attr(name: string, default: number): number
	local v = player:GetAttribute(name)
	return if type(v) == "number" then v else default
end

-- Compass bearing of a flat direction: 0 = north (toward the mountain,
-- +Z), 90 = east.
local function bearing(v: Vector3): number
	return (math.deg(math.atan2(-v.X, v.Z)) + 360) % 360
end

local POINTS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
local function pointName(b: number): string
	return POINTS[math.floor(((b + 22.5) % 360) / 45) + 1]
end

local function clock(t: number): string
	return string.format("%02d:%02d", math.floor(t) % 24, math.floor((t % 1) * 60))
end

--------------------------------------------------------------------------------

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ClimbInstruments"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 2
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, -18, 1, -18)
	panel.Size = UDim2.fromOffset(600, 176)
	panel.BackgroundColor3 = PAPER
	panel.BorderSizePixel = 0
	panel.Rotation = 0.5
	panel.Parent = gui
	inked(panel, 4)
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	refs.scale = scale
	refs.panel = panel
	-- a black shadow offset behind it, like a printed panel
	local shadow = Instance.new("Frame")
	shadow.BackgroundColor3 = INK
	shadow.BorderSizePixel = 0
	shadow.Position = UDim2.fromOffset(7, 7)
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.ZIndex = 0
	shadow.Parent = panel

	local top = Instance.new("Frame")
	top.BackgroundColor3 = PAPER
	top.BorderSizePixel = 0
	top.Size = UDim2.new(1, 0, 1, -30)
	top.ZIndex = 1
	top.Parent = panel

	-- OXYGEN ---------------------------------------------------------------
	local ox = cell(top, 0, 150, "OXYGEN")
	local bottle = Instance.new("Frame")
	bottle.Position = UDim2.fromOffset(12, 34)
	bottle.Size = UDim2.fromOffset(30, 96)
	bottle.BackgroundColor3 = Color3.fromRGB(230, 226, 218)
	bottle.BorderSizePixel = 0
	bottle.ClipsDescendants = true
	bottle.Parent = ox
	inked(bottle, 2.5)
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 9)
	bc.Parent = bottle
	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(0, 1)
	fill.Position = UDim2.fromScale(0, 1)
	fill.Size = UDim2.fromScale(1, 0.7)
	fill.BackgroundColor3 = ORANGE
	fill.BorderSizePixel = 0
	fill.Parent = bottle
	local valve = Instance.new("Frame")
	valve.Position = UDim2.fromOffset(20, 26)
	valve.Size = UDim2.fromOffset(10, 9)
	valve.BackgroundColor3 = INK
	valve.BorderSizePixel = 0
	valve.Parent = ox
	refs.o2fill = fill
	refs.o2flow = text(ox, { Position = UDim2.fromOffset(52, 30), Size = UDim2.fromOffset(94, 30), Font = HEAD, TextSize = 28, Text = "OFF" })
	refs.o2info = text(ox, { Position = UDim2.fromOffset(52, 60), Size = UDim2.fromOffset(94, 34), TextSize = 12, TextColor3 = GREY, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })
	refs.spo2 = text(ox, { Position = UDim2.fromOffset(52, 96), Size = UDim2.fromOffset(94, 22), Font = HEAD, TextSize = 22, Text = "" })
	refs.hr = text(ox, { Position = UDim2.fromOffset(52, 118), Size = UDim2.fromOffset(94, 16), TextSize = 12, TextColor3 = GREY, Text = "" })

	-- WIND -----------------------------------------------------------------
	local wd = cell(top, 150, 150, "WIND")
	local dial = Instance.new("Frame")
	dial.AnchorPoint = Vector2.new(0.5, 0.5)
	dial.Position = UDim2.fromOffset(52, 84)
	dial.Size = UDim2.fromOffset(84, 84)
	dial.BackgroundColor3 = Color3.fromRGB(236, 234, 228)
	dial.Parent = wd
	round(dial)
	inked(dial, 2.5)
	refs.dial = dial
	refs.dialLetters = {}
	for i, name in { "N", "E", "S", "W" } do
		local l = text(dial, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(18, 18),
			Font = HEAD,
			TextSize = if name == "N" then 20 else 16,
			TextColor3 = if name == "N" then RED else INK,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = name,
		})
		refs.dialLetters[i] = { label = l, bearing = (i - 1) * 90 }
	end
	-- the wind arrow: a shaft and a head, rotating in the dial
	local arrow = Instance.new("Frame")
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	arrow.Size = UDim2.fromOffset(60, 60)
	arrow.BackgroundTransparency = 1
	arrow.Parent = dial
	local shaft = Instance.new("Frame")
	shaft.AnchorPoint = Vector2.new(0.5, 0.5)
	shaft.Position = UDim2.fromScale(0.5, 0.56)
	shaft.Size = UDim2.fromOffset(5, 40)
	shaft.BackgroundColor3 = RED
	shaft.BorderSizePixel = 0
	shaft.Parent = arrow
	local headL = text(arrow, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.18), Size = UDim2.fromOffset(24, 24), Font = Enum.Font.GothamBlack, TextSize = 24, TextColor3 = RED, TextXAlignment = Enum.TextXAlignment.Center, Text = "▲" })
	headL.ZIndex = 2
	refs.arrow = arrow
	refs.windKmh = text(wd, { Position = UDim2.fromOffset(98, 32), Size = UDim2.fromOffset(50, 26), Font = HEAD, TextSize = 24, Text = "" })
	text(wd, { Position = UDim2.fromOffset(98, 56), Size = UDim2.fromOffset(50, 14), TextSize = 11, TextColor3 = GREY, Text = "km/h" })
	refs.windFrom = text(wd, { Position = UDim2.fromOffset(98, 76), Size = UDim2.fromOffset(50, 20), Font = HEAD, TextSize = 18, Text = "" })
	refs.chill = text(wd, { Position = UDim2.fromOffset(98, 100), Size = UDim2.fromOffset(50, 34), TextSize = 11, TextColor3 = GREY, TextWrapped = true, Text = "" })

	-- WEATHER & TIME ---------------------------------------------------------
	local wx = cell(top, 300, 140, "WEATHER & TIME")
	refs.time = text(wx, { Position = UDim2.fromOffset(12, 28), Size = UDim2.fromOffset(124, 38), Font = HEAD, TextSize = 38, Text = "" })
	refs.weather = text(wx, { Position = UDim2.fromOffset(12, 66), Size = UDim2.fromOffset(124, 22), Font = HEAD, TextSize = 22, Text = "" })
	refs.temp = text(wx, { Position = UDim2.fromOffset(12, 88), Size = UDim2.fromOffset(124, 16), TextSize = 12, TextColor3 = GREY, Text = "" })
	refs.forecast = text(wx, { Position = UDim2.fromOffset(12, 106), Size = UDim2.fromOffset(124, 30), TextSize = 11, TextColor3 = RED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })

	-- ALTITUDE ---------------------------------------------------------------
	local al = cell(top, 440, 160, "ALTITUDE")
	refs.alt = text(al, { Position = UDim2.fromOffset(12, 28), Size = UDim2.fromOffset(110, 38), Font = HEAD, TextSize = 36, Text = "" })
	refs.place = text(al, { Position = UDim2.fromOffset(12, 66), Size = UDim2.fromOffset(110, 20), Font = HEAD, TextSize = 18, Text = "" })
	refs.heading = text(al, { Position = UDim2.fromOffset(12, 88), Size = UDim2.fromOffset(110, 16), TextSize = 12, TextColor3 = GREY, Text = "" })
	refs.best = text(al, { Position = UDim2.fromOffset(12, 106), Size = UDim2.fromOffset(110, 30), TextSize = 11, TextColor3 = GREY, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })
	-- the route strip: camps as ticks, you as a red marker
	local strip = Instance.new("Frame")
	strip.Position = UDim2.fromOffset(132, 32)
	strip.Size = UDim2.fromOffset(6, 104)
	strip.BackgroundColor3 = Color3.fromRGB(220, 216, 208)
	strip.BorderSizePixel = 0
	strip.Parent = al
	inked(strip, 1.5)
	local lo, hi = MARKS[1][2], MARKS[#MARKS][2]
	for _, m in MARKS do
		local y = 1 - (m[2] - lo) / (hi - lo)
		local tick = Instance.new("Frame")
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.fromScale(0.5, y)
		tick.Size = UDim2.fromOffset(12, 2)
		tick.BackgroundColor3 = INK
		tick.BorderSizePixel = 0
		tick.Parent = strip
		text(strip, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, -6, y, 0), Size = UDim2.fromOffset(26, 10), TextSize = 9, TextColor3 = GREY, TextXAlignment = Enum.TextXAlignment.Right, Text = m[1] })
	end
	local me = Instance.new("Frame")
	me.AnchorPoint = Vector2.new(0.5, 0.5)
	me.Size = UDim2.fromOffset(14, 14)
	me.BackgroundColor3 = RED
	me.Parent = strip
	round(me)
	inked(me, 2)
	refs.me = me
	refs.lo, refs.hi = lo, hi

	-- bottom strip: rupees, summits, the job -----------------------------------
	local foot = Instance.new("Frame")
	foot.AnchorPoint = Vector2.new(0, 1)
	foot.Position = UDim2.fromScale(0, 1)
	foot.Size = UDim2.new(1, 0, 0, 30)
	foot.BackgroundColor3 = Color3.fromRGB(236, 232, 222)
	foot.BorderSizePixel = 0
	foot.ZIndex = 1
	foot.Parent = panel
	local rule = Instance.new("Frame")
	rule.BackgroundColor3 = INK
	rule.BorderSizePixel = 0
	rule.Size = UDim2.new(1, 0, 0, 3)
	rule.Parent = foot
	refs.money = text(foot, { Position = UDim2.fromOffset(10, 3), Size = UDim2.fromOffset(110, 27), Font = HEAD, TextSize = 22, Text = "" })
	refs.summits = text(foot, { Position = UDim2.fromOffset(120, 3), Size = UDim2.fromOffset(110, 27), Font = HEAD, TextSize = 20, Text = "" })
	refs.job = text(foot, { Position = UDim2.fromOffset(230, 3), Size = UDim2.new(1, -240, 0, 27), TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
end

local function campPosition(name: string): Vector3?
	local world = workspace:FindFirstChild("ClimbWorld")
	local markers = world and world:FindFirstChild("Markers")
	local m = markers and markers:FindFirstChild(name)
	return if m and m:IsA("BasePart") then m.Position else nil
end

local function update()
	-- fit small screens
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vw = cam.ViewportSize.X
	refs.scale.Scale = math.clamp(vw / 1500, 0.62, 1)

	-- oxygen
	local bottles = attr("Item_O2Bottle", 0)
	local flow = attr("O2Flow", 0)
	local litres = attr("O2Litres", 0)
	local mask = player:GetAttribute("Item_Mask") == true
	refs.o2fill.Size = UDim2.fromScale(1, if bottles > 0 then math.clamp(litres / Config.Body.O2BottleLitres, 0, 1) else 0)
	refs.o2fill.BackgroundColor3 = if litres < 200 then RED else ORANGE
	if bottles <= 0 then
		refs.o2flow.Text = "NONE"
		refs.o2flow.TextColor3 = GREY
		refs.o2info.Text = "no bottle"
	elseif not mask then
		refs.o2flow.Text = "NO MASK"
		refs.o2flow.TextColor3 = GREY
		refs.o2info.Text = string.format("%d bottle%s", bottles, if bottles > 1 then "s" else "")
	else
		refs.o2flow.Text = if flow > 0 then string.format("%g L/MIN", flow) else "OFF"
		refs.o2flow.TextColor3 = if flow > 0 then GREEN else INK
		local left = ""
		if flow > 0 then
			local mins = litres / flow
			left = string.format("\n%d:%02d h left", math.floor(mins / 60), math.floor(mins % 60))
		end
		refs.o2info.Text = string.format("x%d  ·  O to change%s", bottles, left)
	end
	local sat = attr("SpO2", 95)
	refs.spo2.Text = string.format("SpO2 %d%%", math.floor(sat + 0.5))
	refs.spo2.TextColor3 = if sat >= 80 then GREEN elseif sat >= 65 then ORANGE else RED
	refs.hr.Text = string.format("pulse %d", math.floor(attr("HeartRate", 70)))

	-- compass and wind
	local look = cam.CFrame.LookVector
	local heading = bearing(Vector3.new(look.X, 0, look.Z))
	for _, d in refs.dialLetters do
		local a = math.rad(d.bearing - heading)
		d.label.Position = UDim2.new(0.5, math.sin(a) * 32, 0.5, -math.cos(a) * 32)
	end
	local wind = ReplicatedStorage:GetAttribute("WindDirection")
	if typeof(wind) == "Vector3" and wind.Magnitude > 0 then
		local b = bearing(wind)
		refs.arrow.Rotation = b - heading
		refs.windFrom.Text = "from " .. pointName((b + 180) % 360)
	end
	local kmh = attr("WindKmh", 0)
	refs.windKmh.Text = tostring(math.floor(kmh))
	refs.windKmh.TextColor3 = if kmh >= 60 then RED elseif kmh >= 35 then ORANGE else INK
	refs.chill.Text = string.format("feels %d°C", math.floor(attr("WindChill", 0)))

	-- time and weather
	refs.time.Text = clock(Lighting.ClockTime)
	local weather = ReplicatedStorage:GetAttribute("Weather") or "Clear"
	refs.weather.Text = string.upper(weather)
	refs.weather.TextColor3 = if weather == "Storm" then RED elseif weather == "Clear" then INK else Color3.fromRGB(60, 70, 110)
	refs.temp.Text = string.format("air %d°C", math.floor(attr("AirTemp", 0)))
	local nextW = ReplicatedStorage:GetAttribute("NextWeather")
	local at = ReplicatedStorage:GetAttribute("NextWeatherAt")
	local hears = player:GetAttribute("HasRadio") == true or State.Meters < 5300
	if hears and type(nextW) == "string" and type(at) == "number" then
		local mins = math.max(0, (at - workspace:GetServerTimeNow()) * Config.GameMinutesPerSecond)
		refs.forecast.Text = string.format("FORECAST: %s\nfrom about %s", string.upper(nextW), clock((Lighting.ClockTime + mins / 60) % 24))
		refs.forecast.TextColor3 = if nextW == "Storm" or nextW == "Snow" then RED else GREY
	else
		refs.forecast.Text = "no forecast up here\n(weather radio: outfitter)"
		refs.forecast.TextColor3 = GREY
	end

	-- altitude
	local m = State.Meters
	refs.alt.Text = thousands(m) .. " m"
	refs.alt.TextColor3 = if m > Config.Body.DeathZone then RED else INK
	refs.place.Text = string.upper(State.Place or "")
	refs.heading.Text = string.format("facing %s  %03d°", pointName(heading), math.floor(heading))
	refs.best.Text = string.format("best %s m", thousands(attr("BestMeters", 5150)))
	refs.me.Position = UDim2.fromScale(0.5, 1 - math.clamp((m - refs.lo) / (refs.hi - refs.lo), 0, 1))

	-- footer
	refs.money.Text = "Rs " .. thousands(attr("Credits", 0))
	local s = attr("Summits", 0)
	refs.summits.Text = string.format("%d SUMMIT%s", s, if s == 1 then "" else "S")
	local job = player:GetAttribute("Job")
	local def = type(job) == "string" and Jobs.ById[job]
	if def then
		local to = player:GetAttribute("JobTo") or def.To
		local where = campPosition(to)
		local c = player.Character
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		local dist = ""
		if where and root then
			dist = string.format("  ·  %.1f km", (where - root.Position).Magnitude * Config.MetersPerStud / 1000)
		end
		local old = attr("OldBottles", 0)
		local extra = if def.Kind == "Cleanup" then string.format("  ·  bottles %d/%d", old, def.Count or 1) else ""
		refs.job.Text = string.format("JOB: %s  ->  %s%s%s", def.Title, to, dist, extra)
		refs.job.TextColor3 = INK
	else
		refs.job.Text = "No job. The board at Base Camp pays in rupees."
		refs.job.TextColor3 = GREY
	end
end

function Instruments.start()
	build()
	RunService.RenderStepped:Connect(update)
end

return Instruments
