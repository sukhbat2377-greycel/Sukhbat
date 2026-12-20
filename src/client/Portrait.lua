-- Dorj's portrait for the tutorial panel. When the ink drawing made by
-- tools/portrait/dorj_svg.py is uploaded (IconIds.DorjPortrait and
-- IconIds.DorjTalk), it shows that and flips to the open-mouth drawing while
-- he talks. Until then it falls back to a manga bust drawn from GUI
-- frames. An old sirdar: weathered brown face with a pointed jaw, grey
-- stubble, sun lines at the eyes, an ear-flap hat with glacier glasses
-- pushed up on it, a grey neck gaiter and the red down jacket. Behind him,
-- screentone and speed lines. The anime eyes and mouth are AnimeFace's, so
-- he blinks, smiles and talks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Cosmetics = require(Shared.Cosmetics)
local AnimeFace = require(Shared.AnimeFace)
local IconIds = require(Shared.IconIds)

local Portrait = {}
Portrait.__index = Portrait

local INK = Color3.fromRGB(20, 16, 22)

-- Everything is placed on a 100 x 120 grid, in scale units of the holder.
local function f(parent: Instance, x: number, y: number, w: number, h: number, color: Color3?, z: number?, name: string?): Frame
	local fr = Instance.new("Frame")
	fr.Name = name or "P"
	fr.AnchorPoint = Vector2.new(0.5, 0.5)
	fr.Position = UDim2.fromScale(x / 100, y / 120)
	fr.Size = UDim2.fromScale(w / 100, h / 120)
	fr.BorderSizePixel = 0
	if color then
		fr.BackgroundColor3 = color
	else
		fr.BackgroundTransparency = 1
	end
	fr.ZIndex = z or 1
	fr.Parent = parent
	return fr
end

local function round(g: GuiObject, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(r or 0.5, 0)
	c.Parent = g
end

local function darker(c: Color3, k: number): Color3
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

-- A shape and its ink silhouette: the same shape, a little bigger, in ink,
-- drawn underneath. Gives a clean outline with no seams inside.
local function inked(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, z: number, r: number?, rot: number?, line: number?): Frame
	local t = line or 1.6
	local back = f(parent, x, y, w + t, h + t * 1.2, INK, z - 1)
	local front = f(parent, x, y, w, h, color, z)
	if r then
		round(back, r)
		round(front, r)
	end
	if rot then
		back.Rotation = rot
		front.Rotation = rot
	end
	return front
end

local function drawn(parent: GuiObject, id: number, visible: boolean): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Crop
	img.Image = "rbxassetid://" .. id
	img.Visible = visible
	img.Parent = parent
	return img
end

function Portrait.new(parent: GuiObject, look: { [string]: string })
	local self = setmetatable({}, Portrait)
	self.TalkUntil = 0
	self.MouthOpen = false
	self.NextFlap = 0
	local still, talking = IconIds.DorjPortrait, IconIds.DorjTalk
	if still then
		self.Still = drawn(parent, still, true)
		self.Talking = if talking then drawn(parent, talking, false) else nil
		return self
	end
	local skin = Cosmetics.get(look, "Skin").Color or Color3.fromRGB(150, 100, 70)
	local hair = Cosmetics.get(look, "HairColor").Color or Color3.fromRGB(150, 150, 156)
	local hatItem = Cosmetics.get(look, "Hat")
	local hat = hatItem.Color or Color3.fromRGB(120, 70, 40)
	local suitItem = Cosmetics.get(look, "Suit")
	local suit = (suitItem.Colors and suitItem.Colors[1]) or Color3.fromRGB(196, 46, 40)
	local gaiter = Cosmetics.get(look, "Scarf").Color or Color3.fromRGB(90, 94, 100)
	local shadow = darker(skin, 0.78)

	local root = Instance.new("Frame")
	root.Name = "Portrait"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ClipsDescendants = true
	root.Parent = parent
	self.Root = root

	-- background: pale sky, a band of screentone, speed lines behind the head
	local bg = f(root, 50, 60, 100, 120, Color3.fromRGB(226, 234, 242), 1)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(Color3.fromRGB(250, 250, 248), Color3.fromRGB(196, 208, 222))
	grad.Parent = bg
	for i = 0, 15 do
		local a = i / 16 * 360
		local l = f(root, 50, 46, 140, 0.9, Color3.fromRGB(150, 160, 176), 1)
		l.Rotation = a
		l.BackgroundTransparency = 0.55
	end
	for row = 0, 9 do
		for col = 0, 13 do
			local dot = f(root, 4 + col * 7.4 + (row % 2) * 3.7, 86 + row * 4, 1.6, 1.4, INK, 1)
			dot.BackgroundTransparency = 0.78
			round(dot)
		end
	end

	-- the jacket: shoulders, collar, zip
	inked(root, 50, 112, 104, 40, suit, 3, 0.3)
	local hl = f(root, 30, 103, 30, 7, Color3.new(1, 1, 1), 4)
	hl.BackgroundTransparency = 0.78
	hl.Rotation = -12
	round(hl)
	for _, s in { -1, 1 } do
		local collar = inked(root, 50 + s * 15, 98, 18, 20, darker(suit, 0.82), 5, 0.25, s * 18)
		collar.Name = "Collar"
	end
	f(root, 50, 112, 1.4, 22, INK, 6)
	-- neck and gaiter
	inked(root, 50, 88, 22, 14, shadow, 4, 0.3)
	inked(root, 50, 94, 34, 10, gaiter, 6, 0.4)
	f(root, 50, 93, 30, 1, darker(gaiter, 0.7), 7)

	-- ears
	for _, s in { -1, 1 } do
		inked(root, 50 + s * 25, 62, 8, 13, skin, 7, 0.5)
		f(root, 50 + s * 25, 62, 3, 6, shadow, 8).BackgroundTransparency = 0.3
	end
	-- face: a rounded block and a pointed jaw (a square turned 45°)
	local faceBack = f(root, 50, 60, 51.6, 51.6, INK, 8)
	round(faceBack, 0.42)
	local jawBack = f(root, 50, 75, 31.6, 31.6, INK, 8)
	jawBack.Rotation = 45
	round(jawBack, 0.2)
	local face = f(root, 50, 60, 50, 50, skin, 9)
	round(face, 0.42)
	local jaw = f(root, 50, 75, 30, 30, skin, 9)
	jaw.Rotation = 45
	round(jaw, 0.2)
	-- stubble and the shadow under the cheekbones
	local stubble = f(root, 50, 80, 30, 14, darker(hair, 0.55), 10)
	stubble.BackgroundTransparency = 0.72
	round(stubble, 0.5)
	for _, s in { -1, 1 } do
		local cheek = f(root, 50 + s * 16, 72, 3, 12, shadow, 10)
		cheek.Rotation = s * -14
		cheek.BackgroundTransparency = 0.25
		round(cheek)
		local burn = f(root, 50 + s * 15, 67, 9, 4, Color3.fromRGB(200, 90, 70), 10)
		burn.BackgroundTransparency = 0.6
		round(burn)
		-- sun lines at the corners of the eyes
		for k = 0, 1 do
			local line = f(root, 50 + s * (24 - k), 58 + k * 4, 6, 0.8, darker(skin, 0.5), 12)
			line.Rotation = s * (-16 + k * 22)
		end
	end
	-- the anime eyes, brows, nose and mouth
	local faceHolder = f(root, 50, 64, 58, 58, nil, 11)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = faceHolder
	self.Face = AnimeFace.new(faceHolder, look)
	self.Face:expr("Smile")
	self.Mood = "Smile"
	-- grey hair at the temples, under the hat
	for _, s in { -1, 1 } do
		inked(root, 50 + s * 23.5, 50, 6, 14, hair, 13, 0.3)
	end

	-- the ear-flap hat with glacier glasses pushed up on it
	inked(root, 50, 36, 58, 34, hat, 14, 0.5)
	local knit = f(root, 42, 30, 14, 4, Color3.new(1, 1, 1), 15)
	knit.BackgroundTransparency = 0.8
	knit.Rotation = -18
	round(knit)
	inked(root, 50, 46, 60, 9, darker(hat, 0.8), 16, 0.4)
	for _, s in { -1, 1 } do
		local flap = inked(root, 50 + s * 27, 60, 11, 24, hat, 14, 0.45, s * -6)
		flap.Name = "Flap"
		local fur = inked(root, 50 + s * 27.6, 72, 12, 6, Color3.fromRGB(236, 226, 206), 15, 0.5, s * -6)
		fur.Name = "Fur"
	end
	-- glasses: strap, two round dark lenses with a glint, leather side shields
	f(root, 50, 41, 60, 2.4, INK, 17)
	for _, s in { -1, 1 } do
		local lens = inked(root, 50 + s * 9, 40, 14, 11, Color3.fromRGB(40, 44, 54), 18, 0.5)
		local g = f(root, 50 + s * 9 - 3, 38, 4, 2.4, Color3.new(1, 1, 1), 19)
		g.BackgroundTransparency = 0.25
		round(g)
		local shield = f(root, 50 + s * 17, 40, 3, 8, Color3.fromRGB(90, 60, 40), 18)
		round(shield, 0.3)
		lens.Name = "Lens"
	end
	f(root, 50, 40, 5, 1.6, INK, 18)

	-- frame line of the panel
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = INK
	stroke.Parent = parent
	return self
end

-- Mouth moves while he talks.
function Portrait:talk(seconds: number)
	self.TalkUntil = os.clock() + seconds
end

function Portrait:mouth(open: boolean)
	self.MouthOpen = open
	if self.Face then
		self.Face:expr(if open then "Gasp" else "Smile")
	elseif self.Talking then
		self.Talking.Visible = open
		self.Still.Visible = not open
	end
end

function Portrait:update()
	local now = os.clock()
	if now < self.TalkUntil then
		if now >= self.NextFlap then
			self.NextFlap = now + 0.11 + math.random() * 0.08
			self:mouth(not self.MouthOpen)
		end
	elseif self.MouthOpen then
		self:mouth(false)
	end
	if self.Face then
		self.Face:update()
	end
end

return Portrait
