-- Weather and time of day. Runs on the server so every player shares the
-- same sky. (Cold and the body are in BodyService.)

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local EnvironmentService = {}

local notify = Remotes.event("Notify")
local rng = Random.new()

local WEATHER_TEXT = {
	Clear = "The cloud tears open. For a moment the whole range is there.",
	Overcast = "Grey cloud lowers onto the face. The light goes flat.",
	Wind = "The wind rises. Snow streams off the ridge like smoke.",
	Snow = "Snow starts to fall. The trail fills in behind you.",
	Storm = "The jet stream is on the summit. Spindrift pours down the face. Get to a tent.",
}

local CLOUDS = {
	Clear = { Cover = 0.5, Density = 0.35, Color = Color3.fromRGB(236, 238, 242) },
	Overcast = { Cover = 0.86, Density = 0.6, Color = Color3.fromRGB(176, 180, 188) },
	Wind = { Cover = 0.72, Density = 0.5, Color = Color3.fromRGB(196, 200, 206) },
	Snow = { Cover = 0.92, Density = 0.75, Color = Color3.fromRGB(160, 164, 172) },
	Storm = { Cover = 0.98, Density = 0.95, Color = Color3.fromRGB(96, 100, 110) },
}

local function pickWeather(current: string): string
	local total = 0
	for name, w in Config.Weather.Weights do
		if name ~= current then
			total += w
		end
	end
	local r = rng:NextNumber() * total
	for name, w in Config.Weather.Weights do
		if name ~= current then
			r -= w
			if r <= 0 then
				return name
			end
		end
	end
	return "Clear"
end

local function setWeather(name: string)
	ReplicatedStorage:SetAttribute("Weather", name)
	local angle = rng:NextNumber(0, math.pi * 2)
	ReplicatedStorage:SetAttribute("WindDirection", Vector3.new(math.cos(angle), 0, math.sin(angle)))
	local strength = ({ Clear = 2, Overcast = 5, Wind = 22, Snow = 12, Storm = 38 })[name] or 4
	ReplicatedStorage:SetAttribute("WindStrength", strength)
	workspace.GlobalWind = ReplicatedStorage:GetAttribute("WindDirection") * strength

	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not clouds then
		clouds = Instance.new("Clouds")
		clouds.Parent = workspace.Terrain
	end
	local c = CLOUDS[name]
	clouds.Cover = c.Cover
	clouds.Density = c.Density
	clouds.Color = c.Color

	notify:FireAllClients(WEATHER_TEXT[name], "info")
end

local function isNight(): boolean
	local t = Lighting.ClockTime
	return t < 6 or t > 19
end

-- Cold, grey mountain light. Also run once in Studio so Edit mode matches.
function EnvironmentService.setupLighting()
	-- thin, clean air: hard sunlight, crisp shadows, deep blue shade
	Lighting.ClockTime = 7.5
	Lighting.GeographicLatitude = 36
	Lighting.Brightness = 3
	Lighting.Ambient = Color3.fromRGB(70, 74, 86)
	Lighting.OutdoorAmbient = Color3.fromRGB(138, 144, 160)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.ExposureCompensation = 0.1
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.15

	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atm then
		atm = Instance.new("Atmosphere")
		atm.Parent = Lighting
	end
	local a = atm :: Atmosphere
	a.Density = 0.26
	a.Offset = 0.05
	a.Color = Color3.fromRGB(199, 212, 228)
	a.Decay = Color3.fromRGB(92, 112, 145)
	a.Glare = 0.45
	a.Haze = 1.1

	local grade = Lighting:FindFirstChild("ClimbGrade") :: ColorCorrectionEffect?
	if not grade then
		grade = Instance.new("ColorCorrectionEffect")
		grade.Name = "ClimbGrade"
		grade.Parent = Lighting
	end
	local g = grade :: ColorCorrectionEffect
	g.Saturation = -0.12
	g.Contrast = 0.14
	g.Brightness = 0
	g.TintColor = Color3.fromRGB(242, 246, 255)

	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = 0.35
		bloom.Size = 28
		bloom.Threshold = 1.4
	end
	if not Lighting:FindFirstChildOfClass("SunRaysEffect") then
		local rays = Instance.new("SunRaysEffect")
		rays.Intensity = 0.04
		rays.Spread = 0.7
		rays.Parent = Lighting
	end

	if not Lighting:FindFirstChildOfClass("Sky") then
		local sky = Instance.new("Sky")
		sky.StarCount = 5000
		sky.SunAngularSize = 12
		sky.MoonAngularSize = 9
		sky.Parent = Lighting
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not clouds then
		clouds = Instance.new("Clouds")
		clouds.Parent = workspace.Terrain
	end
	local c = CLOUDS.Clear
	clouds.Cover = c.Cover
	clouds.Density = c.Density
	clouds.Color = c.Color
end

function EnvironmentService.start()
	EnvironmentService.setupLighting()
	setWeather("Clear")

	-- weather cycle; the next change is decided ahead, so Base Camp can
	-- forecast it (the board in the comms tent, the weather radio)
	task.spawn(function()
		while true do
			local wait = rng:NextNumber(Config.Weather.MinDuration, Config.Weather.MaxDuration)
			local nextWeather = pickWeather(ReplicatedStorage:GetAttribute("Weather"))
			ReplicatedStorage:SetAttribute("NextWeather", nextWeather)
			ReplicatedStorage:SetAttribute("NextWeatherAt", workspace:GetServerTimeNow() + wait)
			task.wait(wait)
			setWeather(nextWeather)
		end
	end)

	-- day cycle: one expedition minute per real second
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			Lighting.ClockTime = (Lighting.ClockTime + (now - last) * Config.GameMinutesPerSecond / 60) % 24
			last = now
			ReplicatedStorage:SetAttribute("Night", isNight())
		end
	end)

end

return EnvironmentService
