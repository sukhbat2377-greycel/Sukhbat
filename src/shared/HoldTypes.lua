-- Hold types and how well they can be held.
-- Quality 1 = a big jug you can hang on all day, low = pain.

local HoldTypes = {
	Jug = {
		Quality = 1.0,
		Size = Vector3.new(1.7, 0.9, 1.1),
		Shape = Enum.PartType.Block,
		Color = Color3.fromRGB(196, 186, 170),
		TutorialColor = Color3.fromRGB(80, 190, 90),
		Hint = "Jug: deep and positive. A place to rest.",
	},
	Edge = {
		Quality = 0.8,
		Size = Vector3.new(1.6, 0.55, 0.8),
		Shape = Enum.PartType.Block,
		Color = Color3.fromRGB(176, 168, 156),
		TutorialColor = Color3.fromRGB(70, 140, 220),
		Hint = "Edge: a flat rail. Solid.",
	},
	Pinch = {
		Quality = 0.66,
		Size = Vector3.new(0.7, 1.3, 0.9),
		Shape = Enum.PartType.Block,
		Color = Color3.fromRGB(160, 152, 142),
		TutorialColor = Color3.fromRGB(230, 200, 60),
		Hint = "Pinch: squeeze it with your thumb.",
	},
	Pocket = {
		Quality = 0.6,
		Size = Vector3.new(0.9, 0.9, 0.5),
		Shape = Enum.PartType.Block,
		Color = Color3.fromRGB(120, 112, 104),
		TutorialColor = Color3.fromRGB(170, 90, 210),
		Hint = "Pocket: two fingers in a hole. Careful with your tendons.",
	},
	Crimp = {
		Quality = 0.52,
		Size = Vector3.new(1.2, 0.3, 0.45),
		Shape = Enum.PartType.Block,
		Color = Color3.fromRGB(150, 143, 135),
		TutorialColor = Color3.fromRGB(235, 130, 50),
		Hint = "Crimp: a fingertip edge. It drains you fast.",
	},
	Sloper = {
		Quality = 0.46,
		Size = Vector3.new(1.6, 1.6, 1.6),
		Shape = Enum.PartType.Ball,
		Color = Color3.fromRGB(140, 134, 128),
		TutorialColor = Color3.fromRGB(220, 60, 60),
		Hint = "Sloper: no edge at all, only friction. Chalk helps most here.",
	},
	-- Not a real part: produced when an ice axe bites into an ice wall.
	Ice = {
		Quality = 0.78,
		Size = Vector3.new(0.4, 0.4, 0.4),
		Shape = Enum.PartType.Block,
		Color = Color3.fromRGB(200, 230, 255),
		TutorialColor = Color3.fromRGB(200, 230, 255),
		Hint = "Axe placement.",
	},
}

return HoldTypes
