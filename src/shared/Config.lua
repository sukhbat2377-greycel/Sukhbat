-- Climb: every tuning number lives here so the feel of the game can be
-- adjusted from one place. Distances are in studs (1 stud is about 0.28 m).

local Config = {}

-- World ---------------------------------------------------------------------
-- The mountain is generated at runtime under workspace.ClimbWorld.
-- Change WorldOrigin if it collides with something already in your place.
Config.WorldOrigin = Vector3.new(0, 0, 400)
Config.WorldSeed = 1979 -- same seed = same holds every server
Config.MetersPerStud = 0.28
Config.BaseElevationMeters = 4900 -- base camp elevation shown on the HUD (summit about 5210 m)
Config.WallWidth = 46

-- Climbing --------------------------------------------------------------------
Config.Climb = {
	GrabRadius = 5.5, -- how far from your hands you can grab a hold from the ground
	MaxHandSpan = 5.2, -- furthest a hand can reach from the other hand
	MinHandSpan = 0.9,
	DynoSpan = 8.5, -- reach with a committed jump move (Space)
	ReachTime = 0.38, -- seconds for one hand move
	DynoTime = 0.45,
	BodyOffsetFromWall = 1.7,
	BodyBelowHands = 2.3,
	IceReach = 3.2, -- distance of each axe swing on ice
}

-- Stamina (forearm endurance) -----------------------------------------------
Config.Stamina = {
	Max = 100,
	BaseDrain = 1.6, -- per second, two hands on an average hold, vertical wall
	OneHandMultiplier = 1.9, -- while one hand is moving
	ReachCost = 1.2,
	DynoCost = 18,
	DynoFailChanceAtZero = 0.85, -- chance a dyno misses when stamina is empty
	GroundRegen = 14, -- per second standing on solid ground
	LedgeRegen = 18,
	ShakeOutRegen = 2.4, -- resting on two good holds with R held
	ShakeOutMinQuality = 0.72,
	RopeHangRegen = 6,
	SlipGraceTime = 1.4, -- seconds hanging on at zero stamina before you fall
	AltitudeRegenPenaltyStart = 900, -- above this height regen slows (thin air)
}

-- Grip (chalk / sweat) ----------------------------------------------------------
Config.Grip = {
	SweatPerSecond = 0.9, -- percent lost per second while climbing
	SweatPerSecondHot = 1.6,
	ChalkTime = 1.1, -- seconds to chalk up (one hand off the wall)
	ChalkUsesPerBag = 30,
	LowGripPenalty = 0.9, -- drain x(1 + penalty * (1 - grip))
}

-- Falling and injury --------------------------------------------------------
Config.Fall = {
	SafeDistance = 11,
	BruiseDistance = 22,
	SprainDistance = 40,
	FatalDistance = 70,
	CrashPadFactor = 0.35, -- fall counted as this fraction on a crash pad
	HelmetFactor = 0.8,
	SnowFactor = 0.7,
	RopeImpactSafeSpeed = 55, -- rope catches slower than this are harmless
	SprainSpeedMultiplier = 0.55,
	HandInjuryDrain = 1.45,
}

-- Rope and protection -------------------------------------------------------
Config.Rope = {
	Length = 230, -- ~65 m single rope; pitches between belays are shorter
	Slack = 1.5,
	PlaceTime = 1.6, -- seconds to hammer a piton / turn an ice screw
	ClipRadius = 7,
	AscendSpeed = 3.5, -- rope ascending (prusik) speed
	AscendDrain = 3,
}

-- Cold and altitude ---------------------------------------------------------
Config.Climate = {
	BaseTemperatureC = 8, -- at base camp in clear weather
	LapsePerStud = 0.022, -- degrees lost per stud of height
	WeatherOffset = { Clear = 0, Overcast = -3, Wind = -6, Snow = -8, Storm = -15 },
	WindChill = { Clear = 0, Overcast = 1, Wind = 5, Snow = 4, Storm = 10 },
	JacketInsulation = 18,
	BaseInsulation = 6,
	ComfortC = 0, -- below (air temp + insulation - wind chill) the body cools
	CoolRate = 0.003, -- degrees body temp per second per degree below comfort
	WarmRate = 0.25, -- body warming per second near a heat source
	WarmthRadius = 18,
	NumbTemp = 35.2, -- hands go numb: grip penalty
	HypothermiaTemp = 33.5, -- health loss
	HypothermiaDamage = 2, -- per second
	DeathZoneHeight = 950, -- thin air: max stamina drops above this (Summit Ridge)
	DeathZoneMaxStamina = 70,
}

-- Weather cycle ---------------------------------------------------------------
Config.Weather = {
	MinDuration = 150,
	MaxDuration = 320,
	-- weights for the next weather state
	Weights = { Clear = 2, Overcast = 4, Wind = 3, Snow = 2, Storm = 1 },
	StormDrainMultiplier = 1.3,
	WindDrainMultiplier = 1.12,
	StormGustChance = 0.06, -- per second while climbing in a storm, a gust forces a one-hand reaction
}

-- Gear given out by the racks at base camp ---------------------------------
Config.Gear = {
	Quickdraws = 12,
	Pitons = 10,
	IceScrews = 6,
	FirstAid = 2,
}

-- Sound (Creator Store audio, free to use) ------------------------------------
Config.Audio = {
	Wind = "rbxassetid://81404060588532", -- "Howling Wind", loops under everything
	Storm = "rbxassetid://4175285709", -- "Blizzard", layered in bad weather
	Breath = { "rbxassetid://9113586144", "rbxassetid://9113586280" }, -- Pro Sound Effects exhales
	Heartbeat = "rbxassetid://176554627", -- slow heartbeat, loops when hurt or freezing
}

-- Data ------------------------------------------------------------------------
Config.DataStoreName = "ClimbProgress_v1" -- needs "Enable Studio Access to API Services" in Studio

return Config
