-- What the mountain looks and sounds like from where you are: haze that
-- thickens in bad weather, spindrift and falling snow, the wind that never
-- stops, your own breathing when you are spent, a heartbeat when you are
-- freezing or hurt, a headlamp at night, colour draining out of the world
-- as the cold gets in, and the edges of your sight closing in when your
-- blood runs short of oxygen.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local State = require(script.Parent.State)

local EnvironmentController = {}

local player = Players.LocalPlayer

local HAZE = { Clear = 0.2, Overcast = 0.36, Wind = 0.34, Snow = 0.5, Storm = 0.68 }
local HAZE_SOFT = { Clear = 0.85, Overcast = 2, Wind = 1.6, Snow = 2.4, Storm = 3 }
local GLARE = { Clear = 0.45, Overcast = 0.05, Wind = 0.2, Snow = 0, Storm = 0 }
local SNOW_RATE = { Clear = 0, Overcast = 6, Wind = 40, Snow = 160, Storm = 380 }
local WIND_LEVEL = { Clear = 0.25, Overcast = 0.35, Wind = 0.65, Snow = 0.55, Storm = 0.9 }
local STORM_LEVEL = { Clear = 0, Overcast = 0, Wind = 0.15, Snow = 0.3, Storm = 0.75 }

local atmosphere: Atmosphere
local correction: ColorCorrectionEffect
local blur: BlurEffect
local snowPart: BasePart
local snow: ParticleEmitter
local headlamp: SpotLight? = nil
local vignette: { Frame } = {}
local NUMB = 35.5 -- core temperature (°C) where shivering stops being enough

local windSound: Sound
local stormSound: Sound
local heartSound: Sound
local breathSounds: { Sound } = {}
local nextBreath = 0

local function makeSound(name: string, id: string, looped: boolean): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Looped = looped
	s.Volume = 0
	s.Parent = SoundService
	return s
end

local function ensureEffects()
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") :: Atmosphere
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end
	correction = Instance.new("ColorCorrectionEffect")
	correction.Name = "ClimbCold"
	correction.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Name = "ClimbPain"
	blur.Size = 0
	blur.Parent = Lighting

	snowPart = Instance.new("Part")
	snowPart.Name = "ClimbSnowEmitter"
	snowPart.Anchored = true
	snowPart.CanCollide = false
	snowPart.CanQuery = false
	snowPart.CanTouch = false
	snowPart.Transparency = 1
	snowPart.Size = Vector3.new(90, 1, 90)
	snowPart.Parent = workspace.CurrentCamera
	snow = Instance.new("ParticleEmitter")
	snow.Name = "Snow"
	snow.Color = ColorSequence.new(Color3.new(1, 1, 1))
	snow.LightEmission = 0.2
	snow.LightInfluence = 0.8
	snow.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(1, 0.22),
	})
	snow.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0.15),
		NumberSequenceKeypoint.new(1, 0.4),
	})
	snow.Lifetime = NumberRange.new(4, 6)
	snow.Speed = NumberRange.new(10, 16)
	snow.SpreadAngle = Vector2.new(25, 25)
	snow.RotSpeed = NumberRange.new(-60, 60)
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.Rate = 0
	snow.Parent = snowPart

	local audio = Config.Audio
	windSound = makeSound("ClimbWind", audio.Wind, true)
	stormSound = makeSound("ClimbStorm", audio.Storm, true)
	heartSound = makeSound("ClimbHeart", audio.Heartbeat, true)
	for i, id in audio.Breath do
		table.insert(breathSounds, makeSound("ClimbBreath" .. i, id, false))
	end
	-- hypoxia: four soft dark edges that close in as saturation falls
	local gui = Instance.new("ScreenGui")
	gui.Name = "ClimbVision"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1
	gui.Parent = player:WaitForChild("PlayerGui")
	local sides = {
		{ UDim2.fromScale(1, 0.5), UDim2.fromScale(0, 0), 90 },
		{ UDim2.fromScale(1, 0.5), UDim2.fromScale(0, 0.5), -90 },
		{ UDim2.fromScale(0.5, 1), UDim2.fromScale(0, 0), 0 },
		{ UDim2.fromScale(0.5, 1), UDim2.fromScale(0.5, 0), 180 },
	}
	for _, side in sides do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(4, 4, 8)
		f.Size = side[1]
		f.Position = side[2]
		f.BackgroundTransparency = 0
		local g = Instance.new("UIGradient")
		g.Rotation = side[3]
		g.Transparency = NumberSequence.new(1)
		g.Parent = f
		f.Parent = gui
		table.insert(vignette, f)
	end

	windSound:Play()
	stormSound:Play()
	heartSound:Play()
end

local function updateHeadlamp(night: boolean)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	if not headlamp or headlamp.Parent ~= head then
		local lamp = Instance.new("SpotLight")
		lamp.Name = "Headlamp"
		lamp.Angle = 60
		lamp.Range = 40
		lamp.Brightness = 3
		lamp.Shadows = true
		lamp.Color = Color3.fromRGB(255, 244, 225)
		lamp.Face = Enum.NormalId.Front
		lamp.Parent = head
		headlamp = lamp
	end
	(headlamp :: SpotLight).Enabled = night
end

local function approach(current: number, target: number, rate: number): number
	return current + (target - current) * math.min(1, rate)
end

local function updateSound(dt: number, weather: string, meters: number)
	-- wind grows with height and weather; inside a tent it drops
	local sheltered = player:GetAttribute("Sheltered") == true
	local heightFactor = 0.55 + math.clamp((meters - 5150) / 3400, 0, 1) * 0.6
	local wind = (WIND_LEVEL[weather] or 0.3) * heightFactor * (if sheltered then 0.45 else 1)
	windSound.Volume = approach(windSound.Volume, wind * 0.8, dt * 0.6)
	windSound.PlaybackSpeed = 0.9 + math.sin(os.clock() * 0.07) * 0.06
	local storm = (STORM_LEVEL[weather] or 0) * heightFactor * (if sheltered then 0.4 else 1)
	stormSound.Volume = approach(stormSound.Volume, storm * 0.7, dt * 0.4)

	-- heart: you hear it when it races (hypoxia), when you freeze, when hurt
	local body = player:GetAttribute("CoreTemp") or 37
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local hurt = if hum and hum.MaxHealth > 0 and hum.Health > 0 then 1 - hum.Health / hum.MaxHealth else 0
	local cold = math.clamp((NUMB - body) / 2, 0, 1)
	local hr = player:GetAttribute("HeartRate") or 70
	local racing = math.clamp((hr - 125) / 40, 0, 1)
	local heart = math.max(cold, racing, math.clamp((hurt - 0.45) * 2, 0, 1))
	heartSound.Volume = approach(heartSound.Volume, heart * 0.7, dt)
	heartSound.PlaybackSpeed = math.clamp(hr / 80, 0.7, 2.1)

	-- breath: you hear it when you are short of air, and always up high
	local spent = 1 - State.Breath / 100
	local high = meters > Config.Body.DeathZone
	if spent > 0.35 or high or (meters > 7000 and State.Exertion > 0.3) then
		if os.clock() >= nextBreath and #breathSounds > 0 then
			local s = breathSounds[math.random(1, #breathSounds)]
			s.Volume = 0.25 + spent * 0.45
			s.PlaybackSpeed = 0.95 + math.random() * 0.1
			s:Play()
			local interval = 3.4 - spent * 2.2
			if high then
				interval *= 0.75 -- thin air: you never quite catch your breath
			end
			nextBreath = os.clock() + interval + math.random() * 0.4
		end
	end
end

local function update(dt: number)
	local weather = ReplicatedStorage:GetAttribute("Weather") or "Overcast"
	local height = State.Height
	local meters = State.Meters
	local night = ReplicatedStorage:GetAttribute("Night") == true

	-- haze: thicker in bad weather
	local target = (HAZE[weather] or 0.4) - math.clamp(height / 4000, 0, 0.08)
	atmosphere.Density = approach(atmosphere.Density, target, dt * 0.3)
	atmosphere.Haze = approach(atmosphere.Haze, HAZE_SOFT[weather] or 2, dt * 0.4)
	atmosphere.Glare = approach(atmosphere.Glare, GLARE[weather] or 0, dt * 0.2)
	local airColor = if weather == "Storm" then Color3.fromRGB(140, 146, 158)
		elseif weather == "Clear" then Color3.fromRGB(199, 212, 228)
		else Color3.fromRGB(190, 197, 210)
	atmosphere.Color = atmosphere.Color:Lerp(airColor, math.min(1, dt * 0.3))

	-- snow follows the camera and blows with the wind
	local cam = workspace.CurrentCamera
	snowPart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 30, 0))
	local rate = SNOW_RATE[weather] or 0
	if (weather == "Wind" or weather == "Overcast") and height < 250 then
		rate *= 0.2
	end
	snow.Rate = rate
	local wind = ReplicatedStorage:GetAttribute("WindDirection") or Vector3.xAxis
	local strength = ReplicatedStorage:GetAttribute("WindStrength") or 0
	snow.Acceleration = wind * strength * 0.8

	-- cold drains the colour; hypoxia dims it and closes in the edges
	-- (peripheral and colour vision are the first to go when SpO2 falls)
	local body = player:GetAttribute("CoreTemp") or 37
	local cold = math.clamp((NUMB + 1 - body) / 4, 0, 1)
	local sat = player:GetAttribute("SpO2") or 95
	local hypoxia = math.clamp((78 - sat) / 30, 0, 1)
	local hace = (player:GetAttribute("HACE") or 0) > 0
	correction.Saturation = -math.max(cold * 0.6, hypoxia * 0.55)
	correction.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(196, 222, 255), cold)
	correction.Brightness = (if night then -0.06 else 0) - hypoxia * 0.08
	correction.Contrast = -hypoxia * 0.15
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local hurt = if hum and hum.MaxHealth > 0 then 1 - hum.Health / hum.MaxHealth else 0
	local spent = 1 - State.Breath / 100
	blur.Size = math.clamp((hurt - 0.5) * 16, 0, 8)
		+ math.clamp((spent - 0.85) * 20, 0, 3)
		+ hypoxia * 3
		+ (if hace then 3 + math.sin(os.clock() * 0.9) * 2 else 0)

	-- the tunnel breathes with you: tighter when you are gasping
	local edge = math.clamp(hypoxia * 0.75 + math.max(0, spent - 0.7) * 0.8, 0, 0.95)
	edge += math.sin(os.clock() * 1.3) * 0.03 * edge
	local seq = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1 - edge),
		NumberSequenceKeypoint.new(math.clamp(0.25 + edge * 0.6, 0.01, 0.98), 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	for _, f in vignette do
		(f:FindFirstChildOfClass("UIGradient") :: UIGradient).Transparency = seq
	end
	-- HACE: you can't walk straight and the world tilts
	if hace and hum then
		cam.CFrame *= CFrame.Angles(0, 0, math.sin(os.clock() * 0.7) * 0.03)
	end

	updateHeadlamp(night)
	updateSound(dt, weather, meters)
end

function EnvironmentController.start()
	ensureEffects()
	RunService.RenderStepped:Connect(update)
end

return EnvironmentController
