-- Climb: every tuning number lives here so the feel of the game can be
-- adjusted from one place. Distances are in studs.
--
-- The game is a high-altitude expedition on a fictional 8,000 m peak,
-- the Kharaan Spire. The numbers below come from mountain medicine and
-- expedition practice; docs/RESEARCH.md lists the sources.

local Config = {}

-- World ---------------------------------------------------------------------
-- The mountain is generated under workspace.ClimbWorld; terrain is baked
-- into the place once (see MountainBuilder.TerrainVersion).
Config.WorldOrigin = Vector3.new(0, 0, 400) -- Base Camp
Config.WorldSeed = 1979

-- Altitude scale. The mountain is compressed: one stud of height counts as
-- 2.4 m, so the 3,400 m from Base Camp to the summit is ~1,415 studs.
Config.BaseCampMeters = 5150
Config.MetersPerStud = 2.4
Config.SummitMeters = 8546

-- Time. One real second is one minute of expedition time, both for the sky
-- and for the body (food, water, oxygen, cold). A day lasts 24 real minutes.
Config.GameMinutesPerSecond = 1

-- Walking -------------------------------------------------------------------
Config.Walk = {
	BaseSpeed = 15, -- studs/s on flat ground, rested, at sea-level fitness
	CarefulSpeed = 0.45, -- Shift: short careful steps (much less slipping)
	MaxSlopeAngle = 46, -- steeper than this needs a rope or ice tools
	JumpPower = 26,
	-- surface speed multipliers [surface] = { without crampons, with crampons }
	Surface = {
		Snow = { 0.72, 0.8 }, -- boots sink in; breaking trail is slow
		Ice = { 0.45, 0.85 },
		Rock = { 1, 0.8 }, -- crampons scrape and skate on rock
		Ground = { 0.95, 0.75 },
		Ladder = { 0.55, 0.5 },
		Wood = { 1, 0.8 },
	},
	-- angle (degrees) above which a surface starts to be slippery
	SlipAngle = {
		Snow = { 24, 40 },
		Ice = { 7, 36 },
		Rock = { 34, 28 },
		Ground = { 30, 26 },
		Ladder = { 0, 0 }, -- rungs: always some risk without a handline
		Wood = { 30, 25 },
	},
	SlipRate = 0.035, -- base slip chance per second per 10 degrees over the limit
	DownhillSlipFactor = 1.8, -- most accidents happen on the way down
	LadderSlipChance = 0.018, -- per second walking a ladder unclipped
}

-- Sliding and self-arrest -----------------------------------------------------
Config.Slide = {
	Friction = { Snow = 0.32, Ice = 0.06, Rock = 0.55, Ground = 0.5, Ladder = 0.4, Wood = 0.4 },
	ArrestFriction = { Snow = 1.6, Ice = 0.5, Rock = 0.7, Ground = 1.2, Ladder = 0.4, Wood = 0.4 },
	ArrestDelay = 0.3, -- seconds to roll onto the axe
	ArrestMaxSpeed = 48, -- faster than this and the axe is torn from your hands
	HitSpeed = 38, -- hitting rock faster than this hurts
	RopeCatchDistance = 3, -- clipped to a fixed line: slide this far, then the rope holds
}

-- Fixed ropes, jumar, rappel and leading -------------------------------------
Config.Rope = {
	ClipRadius = 6,
	Leash = 7, -- cowtail length: how far you can be from your carabiner
	ChangeoverTime = 2.2, -- seconds to clip past an anchor
	JumarSpeed = 3.4, -- studs/s up a fixed line at full capacity
	RappelSpeed = 9,
	OwnRopeLength = 210, -- ~60 m single rope (in real metres it is shorter than the compressed height)
	PlaceTime = 3.2, -- seconds to place an ice screw, picket or piton
	FaceSpeed = 2.2, -- front-pointing speed on steep ice
	FaceSlipPerStud = { Ice = 0.004, Snow = 0.012, Rock = 0.009, Ground = 0.02 },
	LeadFallStretch = 4,
}

-- Physiology -----------------------------------------------------------------
Config.Body = {
	-- energy (kcal). Climbers burn 3,250-5,000 kcal/day at extreme altitude
	-- and usually eat only 50-70% of that.
	EnergyMax = 3000, -- glycogen plus what is ready in the gut
	BMRPerMinute = 1.2, -- ~1,700 kcal/day at rest
	WorkPerMinute = 9, -- extra at full exertion (~600 kcal/h climbing)
	ShiverPerMinute = 3,
	-- water (litres). Respiratory and urinary loss at altitude: 4-6 L/day.
	WaterLossRest = 0.0018, -- L per minute
	WaterLossWork = 0.0055, -- extra at full exertion
	SipLitres = 0.25,
	BottleCapacity = 2, -- two 1 L bottles kept inside the suit
	-- breath (short-term oxygen debt) 0-100
	BreathCostFlat = 6, -- per second walking on the flat at full speed
	BreathCostClimb = 2.0, -- per stud of height gained
	BreathRegen = 22, -- per second at rest, full capacity
	BreathRegenMoving = 0.55, -- share of that regen while still moving
	-- core temperature (°C)
	CoreCoolRate = 0.0008, -- °C per minute per degree below comfort (~0.8 °C/h at 16 °C short)
	CoreWarmRate = 0.05,
	-- acclimatization (m)
	AcclimStart = 5150, -- you trekked in over ten days
	AcclimCap = 7300, -- nobody acclimatizes much above this
	AcclimPerNight = 400, -- most a night can add
	ClimbHighBonus = 700, -- climb high, sleep low: a day high counts up to 700 m above where you sleep
	SafeSleepGain = 500, -- sleeping more than 500 m above your acclimatization brings on AMS
	DeteriorationStart = 6500, -- above this the body wastes away whatever you do
	DeathZone = 8000,
	-- supplemental oxygen
	O2BottleLitres = 1200, -- 4 L composite cylinder at 300 bar
	O2Flows = { 0, 0.5, 1, 2, 3, 4 }, -- regulator settings (L/min)
	O2MaskEfficiency = 0.6,
	-- sleep
	SleepHours = 8,
	RestHours = 2,
}

-- Cold -----------------------------------------------------------------------
Config.Climate = {
	BaseCampDayC = 2, -- clear midday at 5,150 m
	BaseCampNightC = -14,
	LapseRatePerKm = 6.5,
	WeatherOffset = { Clear = 0, Overcast = -3, Wind = -6, Snow = -7, Storm = -12 },
	WindKmh = { Clear = 12, Overcast = 18, Wind = 45, Snow = 30, Storm = 85 },
	WindPerKm = 0.55, -- wind grows with height (x1.55 per km above Base Camp)
	-- comfort limits (wind chill °C) for each clothing level, moving / resting
	Comfort = { Base = { -20, -8 }, Suit = { -50, -34 } },
	TentShelterC = 18, -- a tent out of the wind is this much warmer
	SleepingBagC = 30,
	StoveC = 10,
	CwmSunC = 14, -- clear midday on a glacier basin: solar oven
}

-- Weather cycle ---------------------------------------------------------------
Config.Weather = {
	MinDuration = 180,
	MaxDuration = 420,
	Weights = { Clear = 5, Overcast = 3, Wind = 2, Snow = 2, Storm = 1 },
	GustChance = 0.05, -- per second in Wind/Storm above 7,000 m: a gust pushes you
}

-- Camps ----------------------------------------------------------------------
Config.Camp = {
	PitchTime = 18, -- seconds to pitch a tent (longer in wind)
	SiteRadius = 70,
	MaxSlopeToPitch = 16,
	MeltSecondsPerLitre = 10, -- ~10 min per litre of snow on a canister stove at altitude
	FuelPerLitre = 33, -- grams of gas per litre melted from snow
	FuelCanister = 230,
	MealWater = 0.4,
}

Config.Pack = {
	MaxKg = 28,
	BodyKg = 70, -- metabolic cost scales with body + load (Pandolf)
}

-- Sound (Creator Store audio, free to use) ------------------------------------
Config.Audio = {
	Wind = "rbxassetid://81404060588532",
	Storm = "rbxassetid://4175285709",
	Breath = { "rbxassetid://9113586144", "rbxassetid://9113586280" },
	Heartbeat = "rbxassetid://176554627",
}

-- Short effects (Pro Sound Effects library on the Creator Store).
Config.Sfx = {
	IcePick = { Id = "rbxassetid://9114084060", Volume = 0.55, Length = 0.55, Pitch = 0.1 },
	Clip = { Id = "rbxassetid://9116321868", Volume = 0.5, Length = 0.6 },
	Hammer = { Id = "rbxassetid://9114084060", Volume = 0.65, Length = 1.8 },
	Gear = { Id = "rbxassetid://9116175551", Volume = 0.4, Length = 1.2 },
	Loose = { Id = "rbxassetid://9118691272", Volume = 0.45, Length = 2.5 },
	LandSnow = { Id = "rbxassetid://9125965296", Volume = 0.7, Length = 1.5 },
	LandHard = { Id = "rbxassetid://9113479898", Volume = 0.9, Length = 2 },
	Rockfall = { Id = "rbxassetid://9118607563", Volume = 1, Length = 1.3, Pitch = 0.2 },
	BoulderFall = { Id = "rbxassetid://9118585691", Volume = 1, Length = 1.7, Pitch = 0.15 },
	StepSnow = { Id = "rbxassetid://9125965296", Volume = 0.16, Length = 0.35, Pitch = 0.18 },
	StepHard = { Id = "rbxassetid://9113479898", Volume = 0.1, Length = 0.3, Pitch = 0.2 },
}

Config.DataStoreName = "ClimbExpedition_v2"

return Config
