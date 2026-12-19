-- What the weather looks like from where you are: haze that thickens with
-- height and storms, falling snow, a headlamp at night, colour draining
-- out of the world when you get too cold.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local State = require(script.Parent.State)

local EnvironmentController = {}

local player = Players.LocalPlayer

local HAZE = { Clear = 0.28, Overcast = 0.36, Wind = 0.34, Snow = 0.48, Storm = 0.62 }
local SNOW_RATE = { Clear = 0, Overcast = 0, Wind = 15, Snow = 140, Storm = 320 }

local atmosphere: Atmosphere
local correction: ColorCorrectionEffect
local blur: BlurEffect
local snowPart: BasePart
local snow: ParticleEmitter
local headlamp: SpotLight? = nil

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
	snow.LightEmission = 0.4
	snow.Size = NumberSequence.new(0.18)
	snow.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0.1),
		NumberSequenceKeypoint.new(1, 0.3),
	})
	snow.Lifetime = NumberRange.new(4, 6)
	snow.Speed = NumberRange.new(10, 16)
	snow.SpreadAngle = Vector2.new(15, 15)
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.Rate = 0
	snow.Parent = snowPart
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
		lamp.Angle = 70
		lamp.Range = 40
		lamp.Brightness = 3
		lamp.Color = Color3.fromRGB(255, 244, 225)
		lamp.Face = Enum.NormalId.Front
		lamp.Parent = head
		headlamp = lamp
	end
	(headlamp :: SpotLight).Enabled = night
end

local function update(dt: number)
	local weather = ReplicatedStorage:GetAttribute("Weather") or "Clear"
	local height = State.Height
	local night = ReplicatedStorage:GetAttribute("Night") == true

	-- haze: thicker in bad weather, thinner high up (above the valley haze)
	local target = (HAZE[weather] or 0.3) - math.clamp(height / 3000, 0, 0.12)
	atmosphere.Density += (target - atmosphere.Density) * math.min(1, dt * 0.5)
	atmosphere.Color = if weather == "Storm" then Color3.fromRGB(150, 155, 165) else Color3.fromRGB(199, 210, 225)

	-- snow follows the camera
	local cam = workspace.CurrentCamera
	snowPart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 30, 0))
	local rate = SNOW_RATE[weather] or 0
	if weather == "Wind" and height < 300 then
		rate = 0
	end
	snow.Rate = rate
	local wind = ReplicatedStorage:GetAttribute("WindDirection") or Vector3.xAxis
	local strength = ReplicatedStorage:GetAttribute("WindStrength") or 0
	snow.Acceleration = wind * strength * 0.6

	-- cold drains the colour, pain blurs
	local body = player:GetAttribute("BodyTemp") or 37
	local cold = math.clamp((Config.Climate.NumbTemp + 1 - body) / 4, 0, 1)
	correction.Saturation = -0.1 - cold * 0.6
	correction.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(200, 225, 255), cold)
	correction.Brightness = if night then -0.05 else 0
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local hurt = if hum and hum.MaxHealth > 0 then 1 - hum.Health / hum.MaxHealth else 0
	blur.Size = math.clamp((hurt - 0.5) * 16, 0, 8)

	updateHeadlamp(night)
end

function EnvironmentController.start()
	ensureEffects()
	RunService.RenderStepped:Connect(update)
end

return EnvironmentController
