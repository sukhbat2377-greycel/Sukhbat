-- Short sound effects: boots crunching snow, the axe biting ice, gear
-- clinking, landings, and now and then a stone coming down the face from
-- somewhere above you.

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local State = require(script.Parent.State)

local Sfx = {}

local player = Players.LocalPlayer
local rng = Random.new()
local templates: { [string]: Sound } = {}

local function template(name: string): Sound?
	local def = Config.Sfx[name]
	if not def then
		return nil
	end
	local s = templates[name]
	if not s then
		s = Instance.new("Sound")
		s.Name = "Sfx_" .. name
		s.SoundId = def.Id
		s.Volume = 0
		s.RollOffMinDistance = 8
		s.RollOffMaxDistance = 160
		s.Parent = SoundService -- loads it ahead of time
		templates[name] = s
	end
	return s
end

-- Plays an effect on the climber, or at a point in the world.
function Sfx.play(name: string, volumeScale: number?, at: Vector3?)
	local def = Config.Sfx[name]
	local t = template(name)
	if not def or not t then
		return
	end
	local s = (t :: Sound):Clone()
	s.Volume = (def.Volume or 0.5) * (volumeScale or 1)
	s.PlaybackSpeed = 1 + rng:NextNumber(-1, 1) * (def.Pitch or 0.06)
	local holder: Instance
	if at then
		local p = Instance.new("Attachment")
		p.WorldPosition = at
		p.Parent = workspace.Terrain
		holder = p
	else
		local char = player.Character
		holder = char and char:FindFirstChild("HumanoidRootPart") or SoundService
	end
	s.Parent = holder
	s.TimePosition = def.Start or 0
	s:Play()
	task.delay(def.Length or 3, function()
		s:Stop()
		s:Destroy()
		if at then
			holder:Destroy()
		end
	end)
end

function Sfx.start()
	for name in Config.Sfx do
		template(name)
	end
	-- the clink of gear going onto your harness
	local lastGear = os.clock() + 5 -- quiet while the starting kit loads
	player.AttributeChanged:Connect(function(attr)
		if string.sub(attr, 1, 5) == "Item_" and os.clock() - lastGear > 0.35 then
			lastGear = os.clock()
			Sfx.play("Gear")
		end
	end)
	-- footsteps: a crunch per stride, slower when careful or exhausted
	task.spawn(function()
		while true do
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local speed = if hum then hum.WalkSpeed else 0
			if hum and State.Mode == "Walk" and hum.MoveDirection.Magnitude > 0.1 and hum.FloorMaterial ~= Enum.Material.Air then
				local soft = State.Surface == "Snow"
				Sfx.play(if soft then "StepSnow" else "StepHard", if State.Careful then 0.6 else 1)
				task.wait(math.clamp(2.4 / math.max(speed, 1), 0.28, 1.4))
			else
				task.wait(0.1)
			end
		end
	end)
	-- stones fall on a big face. Most of them miss.
	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(35, 110))
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and State.Meters > 6300 and not player:GetAttribute("Sheltered") then
				local at = root.Position + Vector3.new(rng:NextNumber(-60, 60), rng:NextNumber(40, 120), rng:NextNumber(5, 25))
				Sfx.play(if rng:NextNumber() < 0.3 then "BoulderFall" else "Rockfall", 1, at)
				if rng:NextNumber() < 0.4 then
					task.wait(rng:NextNumber(0.6, 1.4))
					Sfx.play("Rockfall", 0.6, at - Vector3.new(0, 30, 0))
				end
			end
		end
	end)
end

return Sfx
