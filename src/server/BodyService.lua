-- The climber's body, simulated on the server once a second (one second is
-- one minute of expedition time).
--
--   oxygen     saturation from altitude, acclimatization, exertion and
--              bottled oxygen (Physiology.lua); sets how hard you can work
--   altitude   acclimatization from "climb high, sleep low"; acute mountain
--              sickness when you sleep too high too fast; HACE and HAPE if
--              you ignore it; slow wasting above 6,500 m; the death zone
--   food/water kcal burned and litres lost, faster when working and high
--   cold       air temperature, wind chill, clothing, shelter; core
--              temperature and frostbite
--
-- Everything the HUD needs is written to player attributes.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Route = require(Shared.Route)
local Physiology = require(Shared.Physiology)
local Items = require(Shared.Items)

local BodyService = {}

local notify = Remotes.event("Notify")
local B = Config.Body
local C = Config.Climate

export type Body = {
	Exertion: number,
	Mode: string,
	LastActivity: number,
	Sat: number,
	LowSatTime: number,
	AmsOnsetMeters: number,
	Warned: { [string]: number },
	Sheltered: boolean,
	Stove: boolean,
	Bag: boolean,
	UsedO2: boolean,
}

local bodies: { [Player]: Body } = {}

-- Starting values for a new climber.
BodyService.Defaults = {
	Acclim = B.AcclimStart,
	MaxAltToday = B.AcclimStart,
	AMS = 0,
	HACE = 0,
	HAPE = 0,
	Energy = 2400,
	Hydration = 0,
	Water = 1,
	CoreTemp = 37,
	Frostbite = 0,
	Fatigue = 10,
	Deterioration = 0,
	O2Flow = 0,
	O2Litres = 0,
	FuelGrams = 0,
	DexUntil = 0,
	NifUntil = 0,
}

local function get(player: Player, key: string): number
	local v = player:GetAttribute(key)
	if type(v) == "number" then
		return v
	end
	return BodyService.Defaults[key] or 0
end

local function set(player: Player, key: string, value: number)
	player:SetAttribute(key, value)
end

function BodyService.body(player: Player): Body
	local b = bodies[player]
	if not b then
		b = {
			Exertion = 0,
			Mode = "Rest",
			LastActivity = 0,
			Sat = 0.85,
			LowSatTime = 0,
			AmsOnsetMeters = 0,
			Warned = {},
			Sheltered = false,
			Stove = false,
			Bag = false,
			UsedO2 = false,
		}
		bodies[player] = b
	end
	return b
end

function BodyService.reset(player: Player, keepLongTerm: boolean)
	for key, value in BodyService.Defaults do
		if not keepLongTerm or not (key == "Acclim" or key == "Frostbite" or key == "Deterioration") then
			set(player, key, value)
		end
	end
	local b = BodyService.body(player)
	b.LowSatTime = 0
	b.UsedO2 = false
end

local function warnOnce(player: Player, key: string, text: string, kind: string?, every: number?)
	local b = BodyService.body(player)
	local now = os.clock()
	if (b.Warned[key] or -1e9) + (every or 90) < now then
		b.Warned[key] = now
		notify:FireClient(player, text, kind or "warn")
	end
end

-- Expedition clock (hours) and the air around you.
local function isDay(): boolean
	local t = Lighting.ClockTime
	return t > 6.5 and t < 18.5
end

function BodyService.weather(): string
	return ReplicatedStorage:GetAttribute("Weather") or "Clear"
end

function BodyService.airTemperature(meters: number, localZ: number): number
	local t = Lighting.ClockTime
	-- warmest at 14:00, coldest before dawn
	local daily = (math.cos((t - 14) / 24 * math.pi * 2) + 1) / 2
	local base = C.BaseCampNightC + (C.BaseCampDayC - C.BaseCampNightC) * daily
	local air = base - C.LapseRatePerKm * (meters - Config.BaseCampMeters) / 1000 + (C.WeatherOffset[BodyService.weather()] or 0)
	-- a glacier basin on a clear windless midday is a solar oven
	if BodyService.weather() == "Clear" and localZ > 960 and localZ < 1580 and t > 10 and t < 15.5 then
		air += C.CwmSunC * math.sin((t - 10) / 5.5 * math.pi)
	end
	return air
end

function BodyService.windKmh(meters: number): number
	local base = C.WindKmh[BodyService.weather()] or 10
	return base * (1 + C.WindPerKm * math.max(0, meters - Config.BaseCampMeters) / 1000)
end

local function oxygenFlow(player: Player): number
	if not Items.has(player, "Mask") or Items.count(player, "O2Bottle") <= 0 or get(player, "O2Litres") <= 0 then
		return 0
	end
	return get(player, "O2Flow")
end

local function useOxygen(player: Player, flow: number, minutes: number)
	if flow <= 0 then
		return
	end
	local left = get(player, "O2Litres") - flow * minutes
	while left <= 0 and Items.count(player, "O2Bottle") > 0 do
		player:SetAttribute("Item_O2Bottle", Items.count(player, "O2Bottle") - 1)
		if Items.count(player, "O2Bottle") > 0 then
			left += B.O2BottleLitres
			notify:FireClient(player, "Bottle empty. You swap the regulator onto a fresh one.", "info")
		else
			left = 0
			notify:FireClient(player, "The regulator hisses and stops. No more oxygen.", "warn")
		end
	end
	set(player, "O2Litres", math.max(0, left))
end

-- Overall capacity: oxygen first, then everything else that wears you down.
local function capacity(player: Player, base: number): number
	local cap = base
	if get(player, "Energy") <= 0 then
		cap *= 0.55 -- out of glycogen: "bonking"
	end
	local dry = -get(player, "Hydration")
	if dry > 1.5 then
		cap *= math.max(0.4, 1 - 0.1 * (dry - 1.5))
	end
	cap *= 1 - 0.4 * math.clamp(get(player, "Fatigue") / 100, 0, 1)
	cap *= 1 - 0.3 * math.clamp(get(player, "Deterioration") / 100, 0, 1)
	cap *= 1 - 0.25 * math.clamp(get(player, "AMS") / 100, 0, 1)
	cap *= 1 - 0.5 * math.clamp(get(player, "HAPE") / 100, 0, 1)
	if get(player, "CoreTemp") < 35 then
		cap *= 0.75
	end
	local frost = get(player, "Frostbite")
	if frost > 50 then
		cap *= 0.85
	end
	return math.clamp(cap, 0.02, 1)
end

local function kill(player: Player, text: string)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		player:SetAttribute("DeathCause", text)
		notify:FireClient(player, text, "big")
		humanoid.Health = 0
	end
end

local function tick(player: Player, dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local b = BodyService.body(player)
	local minutes = dt * Config.GameMinutesPerSecond
	local meters = Route.meters(root.Position.Y)
	local localZ = Route.localZ(root.Position)
	if os.clock() - b.LastActivity > 4 then
		b.Exertion = 0 -- client went quiet: assume resting
	end
	local ex = b.Exertion

	-- oxygen ----------------------------------------------------------------
	local flow = oxygenFlow(player)
	if flow > 0 and localZ > 300 then
		b.UsedO2 = true
	end
	useOxygen(player, flow, minutes)
	local acclim = get(player, "Acclim")
	local hape = get(player, "HAPE") / 100
	local r = Physiology.read(meters, acclim, flow, ex, hape, B.O2MaskEfficiency)
	b.Sat += (r.SaO2 - b.Sat) * math.min(1, dt / 6) -- saturation settles over a few breaths
	local cap = capacity(player, math.clamp((b.Sat - 0.38) / 0.59, 0.02, 1) ^ 1.25)
	player:SetAttribute("Altitude", math.floor(meters))
	player:SetAttribute("EffMeters", math.floor(r.EffectiveMeters))
	player:SetAttribute("SpO2", math.floor(b.Sat * 1000) / 10)
	player:SetAttribute("HeartRate", math.floor(Physiology.heartRate(b.Sat, ex, meters)))
	player:SetAttribute("Capacity", cap)
	player:SetAttribute("Pressure", math.floor(r.PB))
	if meters > get(player, "MaxAltToday") then
		set(player, "MaxAltToday", meters)
	end
	if meters > get(player, "BestMeters") then
		set(player, "BestMeters", math.floor(meters))
	end

	-- food and water -----------------------------------------------------------
	local core = get(player, "CoreTemp")
	local shiver = if core < 36.2 then B.ShiverPerMinute else 0
	local burn = (B.BMRPerMinute + B.WorkPerMinute * ex + shiver) * minutes
	set(player, "Energy", math.max(0, get(player, "Energy") - burn))
	local highLoss = 1 + math.max(0, meters - Config.BaseCampMeters) / 4000
	local loss = (B.WaterLossRest + B.WaterLossWork * ex) * highLoss * minutes
	set(player, "Hydration", math.max(-8, get(player, "Hydration") - loss))
	set(player, "Fatigue", math.min(100, get(player, "Fatigue") + (0.03 + 0.1 * ex) * minutes))

	-- cold ---------------------------------------------------------------------
	local air = BodyService.airTemperature(meters, localZ)
	local wind = if b.Sheltered then 0 else BodyService.windKmh(meters)
	local wct = Physiology.windChill(air, wind)
	local feels = wct
	if b.Sheltered then
		feels += C.TentShelterC
		if b.Bag then
			feels += C.SleepingBagC
		end
		if b.Stove then
			feels += C.StoveC
		end
	end
	local suit = Items.has(player, "DownSuit")
	local comfort = if suit then C.Comfort.Suit else C.Comfort.Base
	local limit = if ex > 0.25 then comfort[1] else comfort[2]
	if feels < limit then
		core -= B.CoreCoolRate * (limit - feels) * minutes
	else
		core = math.min(37, core + B.CoreWarmRate * minutes)
	end
	core = math.clamp(core, 26, 37)
	set(player, "CoreTemp", core)
	player:SetAttribute("AirTemp", math.floor(air))
	player:SetAttribute("WindKmh", math.floor(wind))
	player:SetAttribute("WindChill", math.floor(wct))
	player:SetAttribute("Sheltered", b.Sheltered)

	local frost = get(player, "Frostbite")
	if not b.Sheltered then
		local fm = Physiology.frostbiteMinutes(wct)
		if fm < math.huge then
			-- share of the bare-skin rate (NWS chart) that gets through: a down
			-- suit, mitts and 8,000 m boots let frostbite take hours, not minutes
			local exposure = if suit then 0.004 else 0.04
			if b.Mode == "Jumar" or b.Mode == "Face" or b.Mode == "Place" then
				exposure *= 1.5 -- hands out of mitts, gripping metal
			end
			exposure *= 1 + 2.5 * math.max(0, 0.85 - b.Sat) -- hypoxia shuts down blood flow to fingers and toes
			exposure *= 1 + 0.3 * math.max(0, -get(player, "Hydration") - 1)
			if core < 35.5 then
				exposure *= 1.6
			end
			if flow > 0 then
				exposure *= 0.8
			end
			local before = frost
			frost = math.min(100, frost + 100 / fm * exposure * minutes)
			if before < 25 and frost >= 25 then
				notify:FireClient(player, "Your fingers have gone white and wooden. Frostnip. Get warm before it goes deeper.", "warn")
			elseif before < 50 and frost >= 50 then
				notify:FireClient(player, "Frostbite. Your toes are hard and you can't feel them. That damage is permanent.", "warn")
			end
		end
	end
	if (b.Sheltered or wct > -10) and frost < 25 then
		frost = math.max(0, frost - 0.08 * minutes)
	end
	set(player, "Frostbite", frost)

	-- altitude illness -------------------------------------------------------------
	local eff = r.EffectiveMeters
	local ams = get(player, "AMS")
	if eff > acclim + 900 then
		if ams < 1 then
			b.AmsOnsetMeters = meters
		end
		ams += 0.025 * (eff - acclim - 900) / 100 * minutes
	elseif eff < acclim + 300 then
		ams -= 0.06 * minutes
	end
	if b.AmsOnsetMeters > 0 and meters < b.AmsOnsetMeters - 300 then
		ams -= 0.4 * minutes -- descent is the treatment
	end
	ams = math.clamp(ams, 0, 100)
	set(player, "AMS", ams)

	local now = workspace:GetServerTimeNow()
	local hace, hapeV = get(player, "HACE"), get(player, "HAPE")
	if ams > 60 and hace <= 0 and hapeV <= 0 then
		local chance = 0.012 * (ams - 60) / 40 * minutes
		if math.random() < chance then
			if ex > 0.4 or math.random() < 0.5 then
				hapeV = 5
				notify:FireClient(player, "A wet cough that won't stop. You can't get your breath even standing still. HAPE: descend now.", "big")
			else
				hace = 5
				notify:FireClient(player, "Your feet won't go where you put them. The words in your head come slow. HACE: descend now.", "big")
			end
		end
	end
	local descending = b.AmsOnsetMeters > 0 and meters < b.AmsOnsetMeters - 300
	if hace > 0 then
		if descending or flow >= 2 then
			hace -= 1.2 * minutes
		elseif now > get(player, "DexUntil") then
			hace += 0.45 * minutes
		end
		hace = math.clamp(hace, 0, 100)
	end
	if hapeV > 0 then
		if descending or flow >= 2 then
			hapeV -= 1.2 * minutes
		elseif now > get(player, "NifUntil") then
			hapeV += 0.45 * (1 + ex) * minutes
		end
		hapeV = math.clamp(hapeV, 0, 100)
	end
	set(player, "HACE", hace)
	set(player, "HAPE", hapeV)

	-- the body wastes away above 6,500 m
	local det = get(player, "Deterioration")
	if meters > B.DeteriorationStart then
		det += 0.004 * ((meters - B.DeteriorationStart) / 500) ^ 1.5 * minutes
	elseif meters < 5600 then
		det -= 0.01 * minutes
	end
	set(player, "Deterioration", math.clamp(det, 0, 100))

	-- warnings -----------------------------------------------------------------
	if meters > B.DeathZone then
		warnOnce(player, "deathzone", "Above 8,000 m. The death zone: your body is dying a little every minute you stay.", "warn", 600)
	end
	if b.Sat < 0.6 then
		warnOnce(player, "hypoxia", "Your vision narrows to a tunnel. Slow down, or breathe from the bottle.", "thought", 120)
	end
	if get(player, "Energy") <= 0 then
		warnOnce(player, "bonk", "Nothing left in your legs. You need to eat. (B for a bar)", "warn", 120)
	end
	if -get(player, "Hydration") > 2 then
		warnOnce(player, "dry", "Your lips are cracked and your head pounds. Drink. (V)", "warn", 150)
	end
	if core < 35 then
		warnOnce(player, "hypo", "Shivering hard. Your hands won't work. Get into shelter.", "warn", 120)
	end
	if ams > 25 and ams < 60 then
		warnOnce(player, "ams", "A headache behind the eyes, and no appetite. Mountain sickness. Don't go higher today.", "thought", 300)
	end

	-- death ----------------------------------------------------------------------
	if b.Sat < 0.32 then
		b.LowSatTime += dt
	else
		b.LowSatTime = 0
	end
	if b.LowSatTime > 45 then
		kill(player, "You sat down to rest for a moment, and did not get up. (hypoxia)")
	elseif core <= 28 then
		kill(player, "You stopped feeling cold. You lay down in the snow. (hypothermia)")
	elseif hace >= 100 then
		kill(player, "Confused, you walked off the route. (high-altitude cerebral edema)")
	elseif hapeV >= 100 then
		kill(player, "Your lungs filled with fluid. (high-altitude pulmonary edema)")
	elseif get(player, "Hydration") <= -7 then
		kill(player, "Dehydration and exhaustion. You could not go on.")
	end
end

-- A night (or a rest) in a tent. Returns a summary.
function BodyService.sleep(player: Player, hours: number, withBag: boolean): string
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return ""
	end
	local minutes = hours * 60
	local meters = Route.meters(root.Position.Y)
	local flow = oxygenFlow(player)
	useOxygen(player, flow, minutes)
	local acclimBefore = get(player, "Acclim")
	local r = Physiology.read(meters, acclimBefore, flow, 0, get(player, "HAPE") / 100, B.O2MaskEfficiency)
	-- periodic breathing: sleep at altitude is broken and shallow
	local quality = math.clamp((r.SaO2 - 0.62) / 0.3, 0.15, 1)
	if not withBag and meters > 5500 then
		quality *= 0.4
	end
	set(player, "Fatigue", math.max(0, get(player, "Fatigue") - 100 * quality * hours / 8))
	set(player, "Energy", math.max(0, get(player, "Energy") - B.BMRPerMinute * 0.9 * minutes))
	set(player, "Hydration", get(player, "Hydration") - B.WaterLossRest * 0.6 * minutes)

	-- acclimatization: the body adapts to where you sleep, and to how high
	-- you went that day (up to ClimbHighBonus above the bed)
	local acclim = acclimBefore
	local effSleep = r.EffectiveMeters
	local target = math.min(get(player, "MaxAltToday"), effSleep + B.ClimbHighBonus)
	if target > acclim then
		acclim += math.min(B.AcclimPerNight * hours / 8, (target - acclim) * 0.6)
	end
	acclim = math.min(acclim, B.AcclimCap)
	set(player, "Acclim", acclim)
	local ams = get(player, "AMS")
	local excess = effSleep - acclimBefore - B.SafeSleepGain
	if excess > 0 then
		ams += excess / 10 * hours / 8
		BodyService.body(player).AmsOnsetMeters = meters
	else
		ams -= 30 * hours / 8
	end
	set(player, "AMS", math.clamp(ams, 0, 100))
	local det = get(player, "Deterioration")
	if meters < 5600 then
		det -= 35 * hours / 8
	elseif meters > B.DeteriorationStart then
		det += 0.6 * hours * (meters - B.DeteriorationStart) / 500
	end
	set(player, "Deterioration", math.clamp(det, 0, 100))
	if withBag then
		set(player, "CoreTemp", 37)
		if get(player, "Frostbite") < 25 then
			set(player, "Frostbite", math.max(0, get(player, "Frostbite") - 12))
		end
	end
	set(player, "MaxAltToday", meters)

	local verdict = if quality > 0.75 then "You slept well." elseif quality > 0.45 then "You slept badly, waking every hour gasping." else "You barely slept. Every few breaths you woke choking for air."
	return string.format(
		"%d h at %s m. Oxygen saturation asleep: %d%%. %s Acclimatized to %s m.",
		hours,
		string.format("%d", math.floor(meters / 10) * 10),
		math.floor(r.SaO2 * 100),
		verdict,
		string.format("%d", math.floor(acclim / 10) * 10)
	)
end

function BodyService.setShelter(player: Player, sheltered: boolean, bag: boolean, stove: boolean)
	local b = BodyService.body(player)
	b.Sheltered = sheltered
	b.Bag = bag
	b.Stove = stove
end

function BodyService.usedOxygen(player: Player): boolean
	return BodyService.body(player).UsedO2
end

function BodyService.eat(player: Player, kcal: number): number
	local meters = get(player, "Altitude")
	-- appetite fails at altitude and with mountain sickness
	local appetite = math.clamp(1 - (meters - 5500) / 5000, 0.35, 1) * (1 - 0.5 * get(player, "AMS") / 100)
	local gained = kcal * appetite
	set(player, "Energy", math.min(B.EnergyMax, get(player, "Energy") + gained))
	return gained
end

function BodyService.drink(player: Player, litres: number)
	set(player, "Hydration", math.min(0.5, get(player, "Hydration") + litres))
end

function BodyService.start()
	local activity = Remotes.event("Activity")
	activity.OnServerEvent:Connect(function(player, exertion, mode)
		if type(exertion) ~= "number" or exertion ~= exertion then
			return
		end
		local b = BodyService.body(player)
		b.Exertion = math.clamp(exertion, 0, 1)
		b.Mode = if type(mode) == "string" then string.sub(mode, 1, 12) else "Walk"
		b.LastActivity = os.clock()
	end)
	Remotes.event("SetO2Flow").OnServerEvent:Connect(function(player, index)
		if type(index) ~= "number" then
			return
		end
		local flows = B.O2Flows
		local i = math.clamp(math.floor(index), 1, #flows)
		set(player, "O2Flow", flows[i])
		if flows[i] > 0 and (not Items.has(player, "Mask") or Items.count(player, "O2Bottle") <= 0) then
			notify:FireClient(player, "You need a mask and a bottle in your pack.", "info")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		bodies[player] = nil
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			local dt = math.min(now - last, 3)
			last = now
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(tick, player, dt)
				if not ok then
					warn("[Climb] body tick:", err)
				end
			end
		end
	end)
end

BodyService.isDay = isDay

return BodyService
