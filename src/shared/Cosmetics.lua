-- The wardrobe: every look a climber can wear, what it costs, and how it is
-- unlocked. All designs are original to Climb.
--
-- Price rules:
--   Price = 0            free from the start (the basic look)
--   Unlock = { ... }     free, earned on the mountain (reach a camp, summit)
--   Price = n (Robux)    bought once with a developer product, kept forever
--
-- Nothing here changes how the game plays. Every piece of real gear (down
-- suit, axe, pack, helmet) works the same whatever it looks like; buying a
-- look is only for style.

local Cosmetics = {}

-- The wardrobe (C) only opens around Base Camp: your spare clothes are there.
Cosmetics.WardrobeMaxMeters = 5300

export type Item = {
	Id: string,
	Slot: string,
	Name: string,
	Price: number?,
	ProductId: number?,
	Unlock: { Meters: number?, Summits: number?, NoO2: number? }?,
	Text: string?,
	-- look data, used by the slot
	Color: Color3?,
	Colors: { Color3 }?,
	Style: string?,
}

-- Order of the tabs in the wardrobe.
Cosmetics.Slots = {
	{ Key = "Skin", Name = "Skin" },
	{ Key = "Eyes", Name = "Eyes" },
	{ Key = "EyeColor", Name = "Eye colour" },
	{ Key = "Hair", Name = "Hair" },
	{ Key = "HairColor", Name = "Hair colour" },
	{ Key = "Mark", Name = "Marks" },
	{ Key = "Suit", Name = "Suit" },
	{ Key = "Hat", Name = "Headwear" },
	{ Key = "Goggles", Name = "Goggles" },
	{ Key = "Scarf", Name = "Scarf" },
	{ Key = "Pack", Name = "Pack" },
	{ Key = "Axe", Name = "Ice axe" },
}

local rgb = Color3.fromRGB

-- Camp heights, for unlocks.
local C1, C2, C3, C4 = 5940, 6480, 7100, 7930

local LIST: { Item } = {
	-- skin
	{ Id = "Skin1", Slot = "Skin", Name = "Porcelain", Price = 0, Color = rgb(255, 228, 206) },
	{ Id = "Skin2", Slot = "Skin", Name = "Warm", Price = 0, Color = rgb(244, 204, 170) },
	{ Id = "Skin3", Slot = "Skin", Name = "Sun", Price = 0, Color = rgb(222, 172, 130) },
	{ Id = "Skin4", Slot = "Skin", Name = "Wind", Price = 0, Color = rgb(190, 136, 98) },
	{ Id = "Skin5", Slot = "Skin", Name = "Earth", Price = 0, Color = rgb(150, 100, 70) },
	{ Id = "Skin6", Slot = "Skin", Name = "Deep", Price = 0, Color = rgb(104, 68, 48) },

	-- eye shapes
	{ Id = "EyesBright", Slot = "Eyes", Name = "Bright", Price = 0, Style = "Bright", Text = "Big round eyes. Hopeful." },
	{ Id = "EyesCalm", Slot = "Eyes", Name = "Calm", Price = 0, Style = "Calm", Text = "Half-lidded. Seen it all." },
	{ Id = "EyesSharp", Slot = "Eyes", Name = "Sharp", Price = 5, Style = "Sharp", Text = "Narrow and focused." },
	{ Id = "EyesFierce", Slot = "Eyes", Name = "Fierce", Price = 5, Style = "Fierce", Text = "Angled brows. Won't turn back." },
	{
		Id = "EyesWeary",
		Slot = "Eyes",
		Name = "Weary",
		Style = "Weary",
		Unlock = { Meters = C1 },
		Text = "Earned: sleep at Camp 1 height.",
	},

	-- eye colours
	{ Id = "EyeBrown", Slot = "EyeColor", Name = "Brown", Price = 0, Color = rgb(96, 62, 40) },
	{ Id = "EyeSlate", Slot = "EyeColor", Name = "Slate", Price = 0, Color = rgb(70, 84, 104) },
	{ Id = "EyeGlacier", Slot = "EyeColor", Name = "Glacier", Unlock = { Meters = C2 }, Color = rgb(96, 190, 214), Text = "Earned: reach Camp 2." },
	{ Id = "EyeAmber", Slot = "EyeColor", Name = "Amber", Price = 5, Color = rgb(226, 150, 40) },
	{ Id = "EyeJade", Slot = "EyeColor", Name = "Jade", Price = 5, Color = rgb(50, 160, 110) },
	{ Id = "EyeViolet", Slot = "EyeColor", Name = "Violet", Price = 5, Color = rgb(140, 90, 210) },
	{ Id = "EyeCrimson", Slot = "EyeColor", Name = "Crimson", Price = 5, Color = rgb(200, 40, 56) },

	-- hairstyles (meshes in ServerStorage.ClimbAssets.Hair_<Style>)
	{ Id = "HairShort", Slot = "Hair", Name = "Cropped", Price = 0, Style = "Short" },
	{ Id = "HairBob", Slot = "Hair", Name = "Bob", Price = 0, Style = "Bob" },
	{ Id = "HairMessy", Slot = "Hair", Name = "Windswept", Price = 5, Style = "Messy" },
	{ Id = "HairSpiky", Slot = "Hair", Name = "Spiky", Price = 5, Style = "Spiky" },
	{ Id = "HairPonytail", Slot = "Hair", Name = "High ponytail", Price = 5, Style = "Ponytail" },
	{ Id = "HairLong", Slot = "Hair", Name = "Long", Price = 5, Style = "Long" },

	-- hair colours
	{ Id = "HairBlack", Slot = "HairColor", Name = "Ink black", Price = 0, Color = rgb(30, 28, 36) },
	{ Id = "HairBrown", Slot = "HairColor", Name = "Chestnut", Price = 0, Color = rgb(92, 56, 36) },
	{ Id = "HairAsh", Slot = "HairColor", Name = "Ash", Unlock = { Meters = C3 }, Color = rgb(150, 150, 156), Text = "Earned: reach Camp 3." },
	{ Id = "HairAuburn", Slot = "HairColor", Name = "Auburn", Price = 5, Color = rgb(156, 62, 36) },
	{ Id = "HairBlonde", Slot = "HairColor", Name = "Straw", Price = 5, Color = rgb(226, 196, 120) },
	{ Id = "HairNavy", Slot = "HairColor", Name = "Night blue", Price = 5, Color = rgb(36, 52, 110) },
	{ Id = "HairCrimson", Slot = "HairColor", Name = "Crimson", Price = 5, Color = rgb(170, 30, 44) },
	{
		Id = "HairSnow",
		Slot = "HairColor",
		Name = "Snow white",
		Unlock = { NoO2 = 1 },
		Color = rgb(240, 240, 244),
		Text = "Earned: summit without bottled oxygen.",
	},

	-- face marks
	{ Id = "MarkNone", Slot = "Mark", Name = "None", Price = 0, Style = "None" },
	{ Id = "MarkFreckles", Slot = "Mark", Name = "Freckles", Price = 0, Style = "Freckles" },
	{
		Id = "MarkPlaster",
		Slot = "Mark",
		Name = "Cheek plaster",
		Style = "Plaster",
		Unlock = { Meters = C1 },
		Text = "Earned: reach Camp 1. Everyone gets scraped in the icefall.",
	},
	{ Id = "MarkScar", Slot = "Mark", Name = "Old scar", Price = 5, Style = "Scar" },
	{
		Id = "MarkFrostnip",
		Slot = "Mark",
		Name = "Frost-burnt nose",
		Style = "Frostnip",
		Unlock = { Meters = C4 },
		Text = "Earned: reach Camp 4.",
	},

	-- suits: { main, accent, legs, gloves/boots }
	{
		Id = "SuitBasic",
		Slot = "Suit",
		Name = "Trek grey",
		Price = 0,
		Colors = { rgb(120, 126, 134), rgb(70, 74, 82), rgb(58, 60, 66), rgb(40, 40, 44) },
		Text = "Plain and patched. Does the job.",
	},
	{
		Id = "SuitRed",
		Slot = "Suit",
		Name = "Base Camp red",
		Price = 0,
		Colors = { rgb(196, 46, 40), rgb(40, 40, 48), rgb(40, 40, 48), rgb(30, 30, 34) },
	},
	{
		Id = "SuitOrange",
		Slot = "Suit",
		Name = "Signal orange",
		Price = 5,
		Colors = { rgb(240, 120, 30), rgb(30, 30, 36), rgb(30, 30, 36), rgb(24, 24, 28) },
		Text = "Easy to see from the next camp.",
	},
	{
		Id = "SuitBlue",
		Slot = "Suit",
		Name = "Glacier blue",
		Price = 5,
		Colors = { rgb(60, 140, 220), rgb(236, 240, 244), rgb(32, 44, 70), rgb(24, 30, 46) },
	},
	{
		Id = "SuitSakura",
		Slot = "Suit",
		Name = "Sakura",
		Price = 5,
		Colors = { rgb(246, 168, 196), rgb(255, 250, 250), rgb(70, 54, 70), rgb(50, 40, 50) },
	},
	{
		Id = "SuitYellow",
		Slot = "Suit",
		Name = "Summit yellow",
		Price = 10,
		Colors = { rgb(250, 206, 40), rgb(24, 24, 28), rgb(24, 24, 28), rgb(20, 20, 22) },
		Text = "The colour of old expedition photos.",
	},
	{
		Id = "SuitInk",
		Slot = "Suit",
		Name = "Midnight ink",
		Price = 10,
		Colors = { rgb(26, 26, 34), rgb(200, 30, 50), rgb(20, 20, 26), rgb(14, 14, 18) },
	},
	{
		Id = "SuitLegend",
		Slot = "Suit",
		Name = "Kharaan legend",
		Unlock = { Summits = 1 },
		Colors = { rgb(244, 244, 240), rgb(214, 170, 60), rgb(40, 44, 60), rgb(214, 170, 60) },
		Text = "Earned: stand on the summit.",
	},

	-- headwear
	{ Id = "HatNone", Slot = "Hat", Name = "None", Price = 0, Style = "None" },
	{ Id = "HatBeanie", Slot = "Hat", Name = "Wool beanie", Price = 0, Style = "Beanie", Color = rgb(70, 76, 90) },
	{ Id = "HatHeadband", Slot = "Hat", Name = "Fleece headband", Price = 5, Style = "Headband", Color = rgb(220, 50, 50) },
	{ Id = "HatBobble", Slot = "Hat", Name = "Bobble hat", Price = 5, Style = "Bobble", Color = rgb(240, 200, 60) },
	{
		Id = "HatEars",
		Slot = "Hat",
		Name = "Ear-flap hat",
		Unlock = { Meters = C2 },
		Style = "Earflap",
		Color = rgb(120, 70, 40),
		Text = "Earned: reach Camp 2.",
	},

	-- goggles worn up on the forehead
	{ Id = "GogNone", Slot = "Goggles", Name = "None", Price = 0, Style = "None" },
	{ Id = "GogGlacier", Slot = "Goggles", Name = "Glacier glasses", Price = 0, Style = "Round", Color = rgb(40, 40, 46) },
	{ Id = "GogOrange", Slot = "Goggles", Name = "Amber goggles", Price = 5, Style = "Goggles", Color = rgb(255, 150, 40) },
	{ Id = "GogMirror", Slot = "Goggles", Name = "Mirror goggles", Price = 5, Style = "Goggles", Color = rgb(120, 200, 255) },

	-- scarves
	{ Id = "ScarfNone", Slot = "Scarf", Name = "None", Price = 0, Style = "None" },
	{ Id = "ScarfGrey", Slot = "Scarf", Name = "Neck gaiter", Price = 0, Style = "Gaiter", Color = rgb(90, 94, 100) },
	{
		Id = "ScarfRed",
		Slot = "Scarf",
		Name = "Long red scarf",
		Price = 5,
		Style = "Long",
		Color = rgb(200, 30, 40),
		Text = "Trails in the wind.",
	},
	{ Id = "ScarfWhite", Slot = "Scarf", Name = "Long white scarf", Price = 5, Style = "Long", Color = rgb(244, 244, 240) },

	-- pack colour
	{ Id = "PackGrey", Slot = "Pack", Name = "Canvas", Price = 0, Color = rgb(104, 100, 90) },
	{ Id = "PackRed", Slot = "Pack", Name = "Red", Price = 5, Color = rgb(190, 40, 40) },
	{ Id = "PackBlue", Slot = "Pack", Name = "Blue", Price = 5, Color = rgb(40, 90, 180) },

	-- ice axe head / shaft
	{ Id = "AxeSteel", Slot = "Axe", Name = "Steel", Price = 0, Colors = { rgb(170, 174, 180), rgb(50, 50, 56) } },
	{ Id = "AxeInk", Slot = "Axe", Name = "Ink", Price = 5, Colors = { rgb(30, 30, 36), rgb(200, 30, 50) } },
	{ Id = "AxeSakura", Slot = "Axe", Name = "Sakura", Price = 5, Colors = { rgb(250, 250, 250), rgb(246, 160, 190) } },
	{ Id = "AxeGold", Slot = "Axe", Name = "Gold", Price = 10, Colors = { rgb(230, 186, 60), rgb(30, 30, 36) } },
}

Cosmetics.List = LIST
Cosmetics.ById = {} :: { [string]: Item }
Cosmetics.ByProduct = {} :: { [number]: Item }
Cosmetics.BySlot = {} :: { [string]: { Item } }

-- Developer product ids, filled in after the products were created on the
-- experience. An item without one can't be bought (in Studio it is given
-- for free so the shop can be tested).
local PRODUCTS: { [string]: number } = {}

for _, item in LIST do
	item.ProductId = PRODUCTS[item.Id]
	Cosmetics.ById[item.Id] = item
	if item.ProductId then
		Cosmetics.ByProduct[item.ProductId] = item
	end
	Cosmetics.BySlot[item.Slot] = Cosmetics.BySlot[item.Slot] or {}
	table.insert(Cosmetics.BySlot[item.Slot], item)
end

-- The basic look every new climber starts with.
Cosmetics.Default = {
	Skin = "Skin2",
	Eyes = "EyesBright",
	EyeColor = "EyeBrown",
	Hair = "HairShort",
	HairColor = "HairBlack",
	Mark = "MarkNone",
	Suit = "SuitBasic",
	Hat = "HatNone",
	Goggles = "GogNone",
	Scarf = "ScarfNone",
	Pack = "PackGrey",
	Axe = "AxeSteel",
}

-- Dorj, the old guide at Base Camp.
Cosmetics.Dorj = {
	Skin = "Skin5",
	Eyes = "EyesCalm",
	EyeColor = "EyeBrown",
	Hair = "HairShort",
	HairColor = "HairAsh",
	Mark = "MarkNone",
	Suit = "SuitRed",
	Hat = "HatEars",
	Goggles = "GogGlacier",
	Scarf = "ScarfGrey",
	Pack = "PackGrey",
	Axe = "AxeSteel",
}

export type Progress = { BestMeters: number?, Summits: number?, SummitsNoO2: number? }

-- Is an earned item unlocked for this progress?
function Cosmetics.earned(item: Item, progress: Progress): boolean
	local u = item.Unlock
	if not u then
		return false
	end
	if u.Meters and (progress.BestMeters or 0) < u.Meters then
		return false
	end
	if u.Summits and (progress.Summits or 0) < u.Summits then
		return false
	end
	if u.NoO2 and (progress.SummitsNoO2 or 0) < u.NoO2 then
		return false
	end
	return true
end

function Cosmetics.owns(item: Item, owned: { [string]: boolean }, progress: Progress): boolean
	if item.Price == 0 then
		return true
	end
	if item.Unlock then
		return Cosmetics.earned(item, progress)
	end
	return owned[item.Id] == true
end

-- How the item is got, for the shop card.
function Cosmetics.priceText(item: Item): string
	if item.Price == 0 then
		return "FREE"
	elseif item.Unlock then
		local u = item.Unlock
		if u.NoO2 then
			return "Summit, no O2"
		elseif u.Summits then
			return "Summit"
		elseif u.Meters then
			return string.format("Reach %d m", u.Meters)
		end
		return "Earned"
	end
	return string.format("%d R$", item.Price or 0)
end

-- A look with every slot filled by a valid item for that slot.
function Cosmetics.sanitize(look: any): { [string]: string }
	local out = table.clone(Cosmetics.Default)
	if type(look) == "table" then
		for _, slot in Cosmetics.Slots do
			local id = look[slot.Key]
			local item = type(id) == "string" and Cosmetics.ById[id]
			if item and item.Slot == slot.Key then
				out[slot.Key] = id
			end
		end
	end
	return out
end

function Cosmetics.get(look: { [string]: string }, slot: string): Item
	return Cosmetics.ById[look[slot]] or Cosmetics.ById[Cosmetics.Default[slot]]
end

return Cosmetics
