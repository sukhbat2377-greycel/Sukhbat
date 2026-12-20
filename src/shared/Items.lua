-- Everything a climber can carry. Weights are real-world kilograms.
-- Worn items count toward your load too: a summit suit and 8,000 m boots
-- are heavy, and every kilogram costs oxygen.

export type Item = {
	Name: string,
	Kg: number,
	Worn: boolean?, -- on/off rather than a count
	Max: number?,
	Text: string,
}

local Items: { [string]: Item } = {
	-- worn
	DownSuit = { Name = "Down summit suit", Kg = 2.2, Worn = true, Text = "One-piece 8,000 m suit. Without it you freeze above Camp 2." },
	Crampons = { Name = "Crampons", Kg = 1.0, Worn = true, Text = "12 steel points. Grip on ice and hard snow; skate on rock." },
	IceAxe = { Name = "Ice axe", Kg = 0.6, Worn = true, Text = "Walking axe. Hold F while sliding to self-arrest." },
	Tools = { Name = "Technical ice tools", Kg = 0.9, Worn = true, Text = "Second tool and hammer. Needed to front-point up steep ice and rock." },
	Harness = { Name = "Harness, jumar, figure-8", Kg = 1.2, Worn = true, Text = "Clip into fixed ropes, ascend with the jumar, rappel down." },
	Helmet = { Name = "Helmet", Kg = 0.4, Worn = true, Text = "Ice and stones come down the face. Cuts head injuries from falls." },
	Mask = { Name = "Oxygen mask and regulator", Kg = 0.8, Worn = true, Text = "Needed to breathe from a bottle. O cycles the flow." },
	-- carried (counts)
	O2Bottle = { Name = "Oxygen bottle", Kg = 3.9, Max = 4, Text = "4 L at 300 bar, about 1,200 L of oxygen: 10 h at 2 L/min." },
	Tent = { Name = "High-altitude tent", Kg = 2.4, Max = 4, Text = "Pitch it at a camp. Sleep, cook, melt snow, store supplies." },
	SleepingBag = { Name = "Sleeping bag (-40 °C)", Kg = 1.8, Max = 1, Text = "Without it, nights above Camp 1 are dangerous." },
	Stove = { Name = "Hanging canister stove", Kg = 0.45, Max = 2, Text = "Melts snow for water. No stove, no water." },
	Fuel = { Name = "Gas canister (230 g)", Kg = 0.38, Max = 8, Text = "About 7 L of water melted from snow." },
	Meal = { Name = "Freeze-dried meal", Kg = 0.18, Max = 20, Text = "800 kcal. Needs 0.4 L of hot water: cook it in a tent." },
	Bar = { Name = "Energy bar", Kg = 0.07, Max = 30, Text = "280 kcal. Eat while moving (B)." },
	Rope = { Name = "Climbing rope (60 m)", Kg = 3.2, Max = 1, Text = "Your own rope, for leading where there are no fixed lines." },
	IceScrew = { Name = "Ice screw", Kg = 0.15, Max = 12, Text = "Protection in ice." },
	Picket = { Name = "Snow picket", Kg = 0.4, Max = 6, Text = "Protection in snow." },
	Piton = { Name = "Piton", Kg = 0.12, Max = 12, Text = "Protection in rock cracks." },
	Dex = { Name = "Dexamethasone (4 mg)", Kg = 0.01, Max = 6, Text = "Treats cerebral edema (HACE) and severe AMS. Buys time to descend." },
	Nifedipine = { Name = "Nifedipine (20 mg)", Kg = 0.01, Max = 6, Text = "Treats pulmonary edema (HAPE) when oxygen is short. Descend." },
}

-- Order used by the packing screen.
local ORDER = {
	"DownSuit", "Crampons", "IceAxe", "Tools", "Harness", "Helmet", "Mask",
	"O2Bottle", "Tent", "SleepingBag", "Stove", "Fuel", "Meal", "Bar",
	"Rope", "IceScrew", "Picket", "Piton", "Dex", "Nifedipine",
}

local module = {
	Defs = Items,
	Order = ORDER,
	BootsKg = 3.0, -- double boots, always worn
	WaterKgPerLitre = 1,
}

-- Every carried and worn item lives on the player as an attribute named
-- "Item_<key>" (number, or boolean for worn items).
function module.attr(key: string): string
	return "Item_" .. key
end

function module.count(player: Player, key: string): number
	local v = player:GetAttribute("Item_" .. key)
	if type(v) == "boolean" then
		return if v then 1 else 0
	end
	return if type(v) == "number" then v else 0
end

function module.has(player: Player, key: string): boolean
	return module.count(player, key) > 0
end

-- Weight of one, after any lighter version bought at the outfitter
-- (the server sets "Kg_<key>" from the climber's upgrades).
function module.kgOf(player: Player, key: string): number
	local v = player:GetAttribute("Kg_" .. key)
	if type(v) == "number" then
		return v
	end
	if key == "Boots" then
		return module.BootsKg
	end
	local def = Items[key]
	return if def then def.Kg else 0
end

function module.packKg(player: Player): number
	local kg = module.kgOf(player, "Boots")
	for key in Items do
		kg += module.kgOf(player, key) * module.count(player, key)
	end
	-- a load carried for the expedition
	local load = player:GetAttribute("JobKg")
	if type(load) == "number" then
		kg += load
	end
	kg += (player:GetAttribute("Water") or 0) * module.WaterKgPerLitre
	-- a partly used bottle weighs less (gas is ~1.7 kg of the 3.9 kg)
	local o2 = player:GetAttribute("O2Litres")
	if type(o2) == "number" and module.count(player, "O2Bottle") > 0 then
		kg -= 1.7 * (1 - math.clamp(o2 / 1200, 0, 1))
	end
	return kg
end

return module
