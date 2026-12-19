-- The route up the north face of Kharaan Spire (a fictional peak).
-- Heights are studs above base camp. Lean is degrees from vertical:
-- positive = slab (leans away from you), negative = overhang.
-- Each section ends on a ledge that is also a checkpoint and belay station.

local RouteData = {}

RouteData.MountainName = "Kharaan Spire"

RouteData.Sections = {
	{
		Name = "The Apron",
		Top = 170,
		Lean = 18,
		Material = Enum.Material.Granite,
		Color = Color3.fromRGB(122, 118, 112),
		Mix = { Jug = 3, Edge = 5, Pinch = 2 },
		RowSpacing = { 2.4, 3.1 },
		BoltEvery = 40,
		Checkpoint = "First Ledge",
		Thought = "The town is already small. Nobody down there knows I am here.",
	},
	{
		Name = "Grey Crack",
		Top = 360,
		Lean = 3,
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(96, 98, 102),
		Mix = { Edge = 4, Crimp = 4, Pocket = 3, Jug = 1 },
		RowSpacing = { 2.4, 3.2 },
		BoltEvery = 55,
		Checkpoint = "Crack Ledge",
		Thought = "My fingers ache. Good. It means they are still mine.",
	},
	{
		Name = "The Roof",
		Top = 520,
		Lean = -14,
		Material = Enum.Material.Basalt,
		Color = Color3.fromRGB(72, 70, 72),
		Mix = { Jug = 4, Pinch = 3, Sloper = 3 },
		RowSpacing = { 2.3, 3.0 },
		BoltEvery = 45,
		Checkpoint = "Bivouac Ledge",
		Warmth = "Tent",
		Thought = "Below me is only air. I am not afraid of it. I am listening to it.",
	},
	{
		Name = "Blue Couloir",
		Top = 720,
		Lean = 10,
		Material = Enum.Material.Glacier,
		Color = Color3.fromRGB(170, 205, 230),
		Surface = "Ice",
		Mix = {}, -- no holds: ice axes and crampons only
		RowSpacing = { 2.5, 3.0 },
		BoltEvery = 0, -- no bolts on ice: place ice screws yourself
		Checkpoint = "Ice Cave",
		Warmth = "Cave",
		Thought = "Each swing has to be the right one. There is no one to check it.",
	},
	{
		Name = "Headwall",
		Top = 930,
		Lean = -5,
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(84, 82, 86),
		Mix = { Crimp = 4, Sloper = 3, Edge = 3, Pocket = 1 },
		RowSpacing = { 2.6, 3.3 },
		BoltEvery = 70,
		DynoAt = 0.55, -- a gap two thirds up that needs a committed jump (Space)
		Checkpoint = "Last Ledge",
		Warmth = "Tent",
		Thought = "The wind talks the whole time. I stopped answering it hours ago.",
	},
	{
		Name = "Summit Ridge",
		Top = 1120,
		Lean = 26,
		Material = Enum.Material.Snow,
		Color = Color3.fromRGB(235, 238, 242),
		Mix = { Edge = 5, Jug = 2, Pinch = 2 },
		RowSpacing = { 2.4, 3.0 },
		BoltEvery = 60,
		Checkpoint = "Summit",
		Summit = true,
		Thought = "There is nothing above me now. Only the sky, and the way down.",
	},
}

-- Base camp checkpoint (index 0) and tutorial layout.
RouteData.BaseCamp = {
	Name = "Base Camp",
	Thought = "Base camp. Check the gear twice. The mountain does not care how you feel.",
}

return RouteData
