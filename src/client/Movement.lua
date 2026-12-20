-- Walking on the mountain.
--
-- Speed comes from the ground (deep snow, ice, rock, ladder rungs), your
-- crampons, the weight on your back, and above all from oxygen: every stud
-- of height costs breath, and breath comes back only as fast as your
-- saturation allows. High up you take a step, and stand, and breathe.
--
-- Slopes past a surface's grip angle can make you slip, more so going
-- down, when you are hypoxic, exhausted or frostbitten, and in gusts. A
-- slip turns into a slide that speeds up on steep snow and ice. Hold F
-- with an ice axe to self-arrest. Clipped into a fixed line, the rope
-- catches you after a few studs.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Route = require(Shared.Route)
local Items = require(Shared.Items)
local State = require(script.Parent.State)
local Sfx = require(script.Parent.Sfx)

local Movement = {}

local player = Players.LocalPlayer
local W = Config.Walk
local S = Config.Slide
local Body = Config.Body
local rng = Random.new()

local humanoid: Humanoid? = nil
local root: BasePart? = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local slideVel = Vector3.zero
local slideMax = 0
local slideStart = 0
local arrestHeld = 0
local axeTornUntil = 0
local fallStartY: number? = nil
local fallPeak = 0
local packKg = 10
local lastReport = 0
local exertionSmooth = 0

local MAT_SURFACE: { [Enum.Material]: string } = {
	[Enum.Material.Snow] = "Snow",
	[Enum.Material.Glacier] = "Ice",
	[Enum.Material.Ice] = "Ice",
	[Enum.Material.Rock] = "Rock",
	[Enum.Material.Slate] = "Rock",
	[Enum.Material.Basalt] = "Rock",
	[Enum.Material.Sandstone] = "Rock",
	[Enum.Material.Granite] = "Rock",
	[Enum.Material.Cobblestone] = "Rock",
	[Enum.Material.Ground] = "Ground",
	[Enum.Material.Mud] = "Ground",
	[Enum.Material.Pebble] = "Ground",
	[Enum.Material.Wood] = "Wood",
	[Enum.Material.WoodPlanks] = "Wood",
	[Enum.Material.Fabric] = "Ground",
}

function Movement.capacity(): number
	return player:GetAttribute("Capacity") or 0.7
end

-- Spend breath (oxygen debt) for work done outside walking.
function Movement.spend(amount: number)
	State.Breath = math.clamp(State.Breath - amount, 0, 100)
end

function Movement.ground(): RaycastResult?
	if not root then
		return nil
	end
	return workspace:Raycast((root :: BasePart).Position, Vector3.new(0, -6, 0), params)
end

local function surfaceOf(hit: RaycastResult): string
	if hit.Instance:GetAttribute("Ladder") then
		return "Ladder"
	end
	if hit.Instance:IsA("Terrain") then
		return MAT_SURFACE[hit.Material] or "Rock"
	end
	return MAT_SURFACE[hit.Material] or "Ground"
end

local function crampons(): boolean
	return player:GetAttribute("Item_Crampons") == true
end

local function surfaceFactor(surface: string): number
	local row = W.Surface[surface] or { 1, 1 }
	return if crampons() then row[2] else row[1]
end

-- How clumsy you are right now: hypoxia, HACE, exhaustion, cold hands.
local function ataxia(): number
	local sat = player:GetAttribute("SpO2") or 90
	local a = 1
	a += math.clamp((65 - sat) / 15, 0, 1.5)
	a += 2 * (player:GetAttribute("HACE") or 0) / 100
	a += 0.6 * (player:GetAttribute("Fatigue") or 0) / 100
	if (player:GetAttribute("Frostbite") or 0) > 50 then
		a += 0.3
	end
	if (player:GetAttribute("CoreTemp") or 37) < 35 then
		a += 0.6
	end
	return a
end

--------------------------------------------------------------------------------
-- Sliding
--------------------------------------------------------------------------------

function Movement.slip(reason: string?)
	if State.Mode ~= "Walk" and State.Mode ~= "Ladder" then
		return
	end
	if not root or not humanoid then
		return
	end
	Sfx.play("Loose", 0.8)
	if State.Clipped then
		-- the rope comes tight after a few studs
		local r = root :: BasePart
		r.AssemblyLinearVelocity = Vector3.new(0, -8, 0)
		State.flag("Caught")
		State.fire("Message", "Your feet shoot out. The fixed line snaps tight and holds you.", "info")
		return
	end
	State.Mode = "Slide"
	slideVel = (root :: BasePart).AssemblyLinearVelocity * Vector3.new(1, 0, 1) * 0.3
	slideMax = 0
	slideStart = os.clock()
	arrestHeld = 0
	;(humanoid :: Humanoid).PlatformStand = true
	State.flag("Slipped")
	State.fire("Message", reason or "You slip. Roll onto the axe! (hold F)", "warn")
end

local function endSlide(hit: RaycastResult?)
	State.Mode = "Walk"
	if humanoid then
		(humanoid :: Humanoid).PlatformStand = false
		;(humanoid :: Humanoid):ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	if slideMax > S.HitSpeed then
		local rocky = hit ~= nil and surfaceOf(hit) == "Rock"
		Remotes.event("ReportFall"):FireServer(0, slideMax, rocky)
	end
	slideVel = Vector3.zero
end

local function updateSlide(dt: number)
	local r = root :: BasePart
	local hit = Movement.ground()
	if not hit then
		-- off an edge: now it is a fall
		State.Mode = "Fall"
		;(humanoid :: Humanoid).PlatformStand = false
		;(humanoid :: Humanoid):ChangeState(Enum.HumanoidStateType.Freefall)
		fallStartY = r.Position.Y
		fallPeak = r.Position.Y
		return
	end
	local n = hit.Normal
	local surface = surfaceOf(hit)
	local g = workspace.Gravity
	local slope = math.acos(math.clamp(n.Y, -1, 1))
	local down = (Vector3.new(0, -1, 0) - n * -n.Y) -- gravity along the surface
	if down.Magnitude > 1e-3 then
		down = down.Unit
	else
		down = Vector3.zero
	end
	local mu = S.Friction[surface] or 0.4
	local arresting = UserInputService:IsKeyDown(Enum.KeyCode.F)
	if arresting then
		arrestHeld += dt
	else
		arrestHeld = 0
	end
	local speed = slideVel.Magnitude
	if arrestHeld > S.ArrestDelay then
		if player:GetAttribute("Item_IceAxe") and os.clock() > axeTornUntil then
			if speed > S.ArrestMaxSpeed then
				axeTornUntil = os.clock() + 1.5
				arrestHeld = -10
				State.fire("Message", "Too fast. The axe rips out of the slope.", "warn")
			else
				mu = (S.ArrestFriction[surface] or 1) / math.max(1, ataxia() * 0.7)
				State.flag("Arrested")
			end
		else
			mu *= 1.4 -- digging in with boots and elbows
		end
	end
	local accel = g * (math.sin(slope) - mu * math.cos(slope))
	if speed > 0.1 then
		local along = slideVel.Unit
		slideVel += down * g * math.sin(slope) * dt
		slideVel -= along * math.min(speed, g * mu * math.cos(slope) * dt)
	else
		slideVel += down * math.max(0, accel) * dt
	end
	slideVel -= n * slideVel:Dot(n) -- stay on the surface
	speed = slideVel.Magnitude
	slideMax = math.max(slideMax, speed)
	r.AssemblyLinearVelocity = slideVel - n * 4
	-- lying on your back, feet down the slope
	if speed > 1 then
		local pos = r.Position
		r.CFrame = CFrame.lookAt(pos, pos + slideVel) * CFrame.Angles(math.rad(70), 0, 0)
	end
	-- hitting rock at speed
	if surface == "Rock" and speed > S.HitSpeed and rng:NextNumber() < dt * 3 then
		Remotes.event("ReportFall"):FireServer(0, speed, true)
		Sfx.play("LandHard", 0.7)
		slideVel *= 0.6
	end
	if (speed < 1.5 and accel <= 0) or (os.clock() - slideStart > 30) then
		if arrestHeld > 0 then
			State.fire("Message", "The pick bites. You stop. Breathe.", "info")
		end
		endSlide(hit)
	end
end

--------------------------------------------------------------------------------
-- Walking
--------------------------------------------------------------------------------

local function updateWalk(dt: number)
	local h = humanoid :: Humanoid
	local r = root :: BasePart
	local hit = Movement.ground()
	local surface = if hit then surfaceOf(hit) else State.Surface
	local slope = 0
	local downhill = Vector3.zero
	if hit then
		local n = hit.Normal
		slope = math.deg(math.acos(math.clamp(n.Y, -1, 1)))
		local flat = Vector3.new(n.X, 0, n.Z)
		if flat.Magnitude > 1e-3 then
			downhill = flat.Unit
		end
	end
	State.Surface = surface
	State.Slope = slope
	State.OnLadder = surface == "Ladder"
	State.Careful = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)

	local cap = Movement.capacity()
	local moveDir = h.MoveDirection
	local moving = moveDir.Magnitude > 0.1
	local speed = W.BaseSpeed * surfaceFactor(surface) * (0.45 + 0.55 * math.sqrt(cap))
	if State.Careful then
		speed *= W.CarefulSpeed
	end
	if State.Breath < 30 then
		speed *= 0.3 + 0.7 * State.Breath / 30 -- gasping: one step, then three breaths
	end
	if player:GetAttribute("Injury_Ankle") then
		speed *= 0.6
	end
	h.WalkSpeed = math.max(speed, 1.5)

	-- breath: what this pace costs, and what your blood gives back
	local loadFactor = (Config.Pack.BodyKg + packKg) / (Config.Pack.BodyKg + 8)
	local vel = r.AssemblyLinearVelocity
	local horiz = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local up = math.max(0, vel.Y)
	if h:GetState() == Enum.HumanoidStateType.Climbing then
		up = math.max(up, 2) -- ladders up serac walls
	end
	local cost = (Body.BreathCostFlat * horiz / W.BaseSpeed + Body.BreathCostClimb * up) * loadFactor
	local regen = Body.BreathRegen * cap * (if moving then Body.BreathRegenMoving else 1)
	State.Breath = math.clamp(State.Breath + (regen - cost) * dt, 0, 100)
	State.Exertion = math.clamp(cost / 16, 0.05, 1)

	-- slipping
	if hit and moving or (hit and slope > 30) then
		local row = W.SlipAngle[surface] or { 30, 30 }
		local limit = if crampons() then row[2] else row[1]
		local p = 0
		if surface == "Ladder" then
			if not State.Clipped then
				p = W.LadderSlipChance * (if crampons() then 1 else 2.5)
			end
		elseif slope > limit then
			p = W.SlipRate * (slope - limit) / 10
			if not moving then
				p *= 0.25
			end
			if moving and moveDir:Dot(downhill) > 0.3 then
				p *= W.DownhillSlipFactor
			end
		end
		if p > 0 then
			if State.Careful then
				p *= 0.35
			end
			p *= ataxia()
			local weather = ReplicatedStorage:GetAttribute("Weather")
			if (weather == "Wind" or weather == "Storm") and State.Meters > 7000 then
				p *= 1.4
			end
			if rng:NextNumber() < p * dt then
				Movement.slip(if surface == "Ladder" then "A crampon point catches a rung. You lurch over the gap." else nil)
				return
			end
		end
	end

	-- gusts on the upper mountain
	local weather = ReplicatedStorage:GetAttribute("Weather")
	if (weather == "Wind" or weather == "Storm") and State.Meters > 7000 and not State.Clipped then
		local chance = Config.Weather.GustChance * (if weather == "Storm" then 2 else 1)
		if rng:NextNumber() < chance * dt then
			local dir = ReplicatedStorage:GetAttribute("WindDirection") or Vector3.xAxis
			r.AssemblyLinearVelocity += dir * 28
			State.fire("Message", "A gust hits you like a shove.", "info")
			if slope > 20 and rng:NextNumber() < 0.35 * ataxia() then
				Movement.slip("The gust takes your feet.")
			end
		end
	end
end

local function updateFall()
	local h = humanoid :: Humanoid
	local r = root :: BasePart
	local state = h:GetState()
	if state == Enum.HumanoidStateType.Freefall then
		if not fallStartY then
			fallStartY = r.Position.Y
			fallPeak = r.Position.Y
		end
		fallPeak = math.max(fallPeak, r.Position.Y)
	end
end

local function onLanded(speed: number)
	if not fallStartY or not root then
		return
	end
	local drop = fallPeak - (root :: BasePart).Position.Y
	fallStartY = nil
	if State.Mode == "Fall" then
		State.Mode = "Walk"
	end
	if drop > 6 then
		local hit = Movement.ground()
		local rocky = hit ~= nil and surfaceOf(hit) == "Rock"
		Sfx.play(if rocky then "LandHard" else "LandSnow", math.clamp(drop / 30, 0.3, 1))
		Remotes.event("ReportFall"):FireServer(drop, speed, rocky)
	end
end

--------------------------------------------------------------------------------

local function bindCharacter(char: Model)
	humanoid = char:WaitForChild("Humanoid") :: Humanoid
	root = char:WaitForChild("HumanoidRootPart") :: BasePart
	params.FilterDescendantsInstances = { char }
	local h = humanoid :: Humanoid
	h.MaxSlopeAngle = W.MaxSlopeAngle
	h.UseJumpPower = true
	h.JumpPower = W.JumpPower
	State.Mode = "Walk"
	State.Breath = 100
	State.Clipped = nil
	fallStartY = nil
	h.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			local v = if root then -(root :: BasePart).AssemblyLinearVelocity.Y else 0
			onLanded(v)
		end
	end)
end

function Movement.start()
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
	player.CharacterAdded:Connect(bindCharacter)
	task.spawn(function()
		while true do
			task.wait(1)
			packKg = Items.packKg(player)
		end
	end)
	RunService.Heartbeat:Connect(function(dt)
		if not humanoid or not root or (humanoid :: Humanoid).Health <= 0 then
			return
		end
		local r = root :: BasePart
		State.Height = r.Position.Y - Config.WorldOrigin.Y
		State.LocalZ = Route.localZ(r.Position)
		State.Meters = Route.meters(r.Position.Y)
		State.Place = Route.placeAt(State.LocalZ).Name
		local mode = State.Mode
		if mode == "Walk" or mode == "Ladder" then
			updateWalk(dt)
			updateFall()
		elseif mode == "Slide" then
			updateSlide(dt)
			State.Exertion = 0.8
		elseif mode == "Fall" then
			updateFall()
		else
			-- rope modes: Ropework spends breath; recover slowly while hanging
			local cap = Movement.capacity()
			State.Breath = math.clamp(State.Breath + Body.BreathRegen * cap * 0.45 * dt, 0, 100)
		end
		exertionSmooth += (State.Exertion - exertionSmooth) * math.min(1, dt * 2)
		if os.clock() - lastReport > 0.5 then
			lastReport = os.clock()
			Remotes.event("Activity"):FireServer(exertionSmooth, State.Mode)
		end
	end)
end

return Movement
