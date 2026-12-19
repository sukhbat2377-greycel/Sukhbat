-- High-altitude physiology. Pure functions shared by the server (which owns
-- the body) and the client (which shows it).
--
-- Chain used here, all from published altitude physiology:
--   barometric pressure (West 1996 model, fits Everest's measured 253 mmHg)
--   -> inspired O2: PiO2 = FiO2 * (PB - 47)
--   -> alveolar O2 via the alveolar gas equation, with PaCO2 falling as the
--      climber hyperventilates (acclimatized climbers reach ~13 mmHg on top)
--   -> arterial saturation with the Severinghaus curve, shifted left by the
--      respiratory alkalosis (Grocott 2009 measured PaO2 ~25 mmHg at 8,400 m)
-- Supplemental oxygen raises FiO2: regulator flow (L/min, measured at sea
-- level pressure) expands at altitude and mixes into each breath.

local Physiology = {}

local SEA_PIO2 = 0.2094 * (760 - 47)

-- West JB (1996): PB = exp(6.63268 - 0.1112 h - 0.00149 h^2), h in km.
function Physiology.pressure(meters: number): number
	local h = meters / 1000
	return math.exp(6.63268 - 0.1112 * h - 0.00149 * h * h)
end

-- Altitude (m) whose ambient air gives this inspired PO2.
function Physiology.equivalentAltitude(piO2: number): number
	local pb = piO2 / 0.2094 + 47
	local c = math.log(pb) - 6.63268
	local disc = 0.1112 * 0.1112 - 4 * 0.00149 * c
	local h = (-0.1112 + math.sqrt(math.max(disc, 0))) / (2 * 0.00149)
	return math.max(h * 1000, 0)
end

-- Minute ventilation in ambient litres: ~15 L/min at rest at altitude,
-- over 100 L/min climbing hard.
function Physiology.ventilation(exertion: number): number
	return 15 + 85 * math.clamp(exertion, 0, 1)
end

function Physiology.fio2(meters: number, flowLpm: number, exertion: number, efficiency: number?): number
	if flowLpm <= 0 then
		return 0.2094
	end
	local pb = Physiology.pressure(meters)
	local ve = Physiology.ventilation(exertion)
	local added = flowLpm * (760 / pb) * (efficiency or 0.6)
	added = math.min(added, ve)
	return (0.2094 * (ve - added) + added) / ve
end

function Physiology.inspired(meters: number, flowLpm: number?, exertion: number?, efficiency: number?): number
	local f = Physiology.fio2(meters, flowLpm or 0, exertion or 0, efficiency)
	return f * (Physiology.pressure(meters) - 47)
end

local function drive(piO2: number): number
	return math.clamp((100 - piO2) / 57, 0, 1.3)
end

export type Reading = {
	PB: number,
	PiO2: number,
	PaCO2: number,
	PaO2: number,
	SaO2: number, -- 0..1
	EffectiveMeters: number, -- altitude your lungs feel, oxygen included
	Capacity: number, -- 0..1 of sea-level aerobic power
}

-- meters: where you are; acclim: altitude your body is adjusted to;
-- flow: O2 L/min (0 = none); exertion 0..1; hape 0..1 extra lung damage.
function Physiology.read(meters: number, acclim: number, flow: number, exertion: number, hape: number?, efficiency: number?): Reading
	local pb = Physiology.pressure(meters)
	local pi = Physiology.inspired(meters, flow, exertion, efficiency)
	local piAcc = 0.2094 * (Physiology.pressure(acclim) - 47)
	local dNow, dAcc = drive(pi), drive(piAcc)
	local paco2 = 40 - 29 * dAcc ^ 0.65 - 10 * math.max(0, dNow - dAcc)
	paco2 = math.clamp(paco2, 10, 40)
	local pao2Alv = pi - paco2 / 0.85
	local pao2 = pao2Alv - (2 + 4 * math.clamp(exertion, 0, 1)) - 14 * (hape or 0)
	pao2 = math.max(pao2, 8)
	local ph = 7.4 + 0.004 * (40 - paco2)
	local v = pao2 * 10 ^ (0.48 * (ph - 7.4))
	local sat = 1 / (23400 / (v ^ 3 + 150 * v) + 1)
	local cap = math.clamp((sat - 0.38) / 0.59, 0.02, 1) ^ 1.25
	return {
		PB = pb,
		PiO2 = pi,
		PaCO2 = paco2,
		PaO2 = pao2,
		SaO2 = sat,
		EffectiveMeters = Physiology.equivalentAltitude(pi),
		Capacity = cap,
	}
end

-- Heart rate (bpm): resting rate climbs as saturation falls; the maximum
-- falls with altitude.
function Physiology.heartRate(sat: number, exertion: number, meters: number): number
	local rest = 58 + 1.3 * math.max(0, 97 - sat * 100)
	local max = 190 - math.max(0, meters - 4000) * 0.008
	return rest + math.clamp(exertion, 0, 1) * math.max(0, max - rest)
end

-- Wind chill (JAG/TI formula used by the US NWS and Environment Canada).
function Physiology.windChill(tempC: number, windKmh: number): number
	if windKmh < 4.8 or tempC > 10 then
		return tempC
	end
	local v = windKmh ^ 0.16
	return 13.12 + 0.6215 * tempC - 11.37 * v + 0.3965 * tempC * v
end

-- Minutes for exposed skin to freeze at this wind chill (NWS chart:
-- 30 min near -28 °C, 10 min near -40 °C, 5 min near -48 °C).
function Physiology.frostbiteMinutes(wct: number): number
	if wct > -27 then
		return math.huge
	end
	if wct > -40 then
		return 30 - (-27 - wct) / 13 * 20
	end
	if wct > -48 then
		return 10 - (-40 - wct) / 8 * 5
	end
	return math.max(2, 5 - (-48 - wct) / 10 * 3)
end

Physiology.SEA_PIO2 = SEA_PIO2

return Physiology
