-- Weather, time of day, cold and altitude. Runs on the server so every
-- player shares the same sky. Body temperature is server-side too.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local MountainBuilder = require(script.Parent.MountainBuilder)

local EnvironmentService = {}

local notify = Remotes.event("Notify")
local rng = Random.new()

local WEATHER_TEXT = {
	Clear = "The sky clears. You can see the whole valley.",
	Overcast = "Grey cloud slides over the sun.",
	Wind = "The wind picks up. It pulls at your jacket.",
	Snow = "Snow begins to fall. The rock gets slick.",
	Storm = "A storm is coming over the ridge. Find a ledge.",
}

local CLOUDS = {
	Clear = { Cover = 0.35, Density = 0.3, Color = Color3.fromRGB(255, 255, 255) },
	Overcast = { Cover = 0.75, Density = 0.55, Color = Color3.fromRGB(200, 200, 205) },
	Wind = { Cover = 0.6, Density = 0.45, Color = Color3.fromRGB(220, 220, 225) },
	Snow = { Cover = 0.85, Density = 0.7, Color = Color3.fromRGB(180, 182, 190) },
	Storm = { Cover = 0.95, Density = 0.9, Color = Color3.fromRGB(110, 112, 120) },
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

local warmthSources: { BasePart }? = nil

local function nearWarmth(position: Vector3): boolean
	local world = MountainBuilder.World
	if not world then
		return false
	end
	if not warmthSources then
		local list = {}
		for _, d in (world:FindFirstChild("Props") :: Folder):GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("WarmthSource") then
				table.insert(list, d)
			end
		end
		warmthSources = list
	end
	for _, source in warmthSources :: { BasePart } do
		if (source.Position - position).Magnitude < Config.Climate.WarmthRadius then
			return true
		end
	end
	return false
end

function EnvironmentService.airTemperature(height: number): number
	local c = Config.Climate
	local weather = ReplicatedStorage:GetAttribute("Weather") or "Clear"
	local t = c.BaseTemperatureC - height * c.LapsePerStud + (c.WeatherOffset[weather] or 0)
	if isNight() then
		t -= 7
	end
	return t
end

local function tickPlayer(player: Player, dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local c = Config.Climate
	local origin = Config.WorldOrigin
	local height = root.Position.Y - origin.Y
	local weather = ReplicatedStorage:GetAttribute("Weather") or "Clear"

	-- height tracking (only on the route, not the practice walls)
	local onRoute = math.abs(root.Position.X - origin.X) < Config.WallWidth / 2 + 6
	if onRoute and height > (player:GetAttribute("BestHeight") or 0) then
		player:SetAttribute("BestHeight", math.floor(height))
	end
	if onRoute and height > 6 and not player:GetAttribute("ClimbStart") then
		player:SetAttribute("ClimbStart", workspace:GetServerTimeNow())
	end
	if height < 2 and root.Position.Z < origin.Z - 20 then
		player:SetAttribute("ClimbStart", nil) -- back at base camp: timer resets
	end

	-- body temperature
	local air = EnvironmentService.airTemperature(height)
	local warm = nearWarmth(root.Position)
	local insulation = c.BaseInsulation + (if player:GetAttribute("Gear_Jacket") then c.JacketInsulation else 0)
	local chill = if warm then 0 else (c.WindChill[weather] or 0)
	local feels = air + insulation - chill
	local body = player:GetAttribute("BodyTemp") or 37
	if warm then
		body = math.min(37, body + c.WarmRate * dt)
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + 1.5 * dt)
	elseif feels < c.ComfortC then
		body -= c.CoolRate * (c.ComfortC - feels) * dt
	else
		body = math.min(37, body + 0.04 * dt)
	end
	body = math.clamp(body, 28, 37)
	player:SetAttribute("BodyTemp", body)
	player:SetAttribute("AirTemp", air)
	player:SetAttribute("NearWarmth", warm)

	if body < c.HypothermiaTemp then
		humanoid:TakeDamage(c.HypothermiaDamage * dt * (1 + (c.HypothermiaTemp - body)))
		if humanoid.Health <= 0 then
			notify:FireClient(player, "You stop shivering. That is the worst sign.", "thought")
		end
	end
end

function EnvironmentService.start()
	Lighting.ClockTime = 9
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atm = Instance.new("Atmosphere")
		atm.Density = 0.3
		atm.Haze = 1
		atm.Glare = 0.3
		atm.Parent = Lighting
	end
	setWeather("Clear")

	-- weather cycle
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(Config.Weather.MinDuration, Config.Weather.MaxDuration))
			setWeather(pickWeather(ReplicatedStorage:GetAttribute("Weather")))
		end
	end)

	-- day cycle: one in-game hour per real minute
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			Lighting.ClockTime = (Lighting.ClockTime + (now - last) / 60) % 24
			last = now
			ReplicatedStorage:SetAttribute("Night", isNight())
		end
	end)

	-- players
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.5)
			local now = os.clock()
			local dt = now - last
			last = now
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(tickPlayer, player, dt)
				if not ok then
					warn("[Climb] environment tick:", err)
				end
			end
		end
	end)
end

return EnvironmentService
