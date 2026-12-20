-- Draws an anime-style face out of plain GUI frames: big eyes with a
-- gradient iris and two highlights, heavy upper lashes, brows, a small nose
-- and a mouth that changes with how the climber feels. The same face is
-- used on characters (on a SurfaceGui stuck to the head) and in the UI
-- (Dorj's portrait, the wardrobe preview).
--
-- Everything is laid out on a 200 x 200 canvas in scale units, so a face
-- can be any size. Expressions: Neutral, Smile, Determined, Gasp, Cold,
-- Hurt, Sleep.

local Cosmetics = require(script.Parent.Cosmetics)

local AnimeFace = {}
AnimeFace.__index = AnimeFace

local INK = Color3.fromRGB(28, 22, 30)

type Shape = { W: number, H: number, Lid: number, Brow: number, Tilt: number, Bags: boolean? }

-- W/H of the eye, how much of it the upper lid covers, brow angle (positive
-- = inner end down, angry), and lash tilt (positive = outer corner up).
local SHAPES: { [string]: Shape } = {
	Bright = { W = 38, H = 50, Lid = 0, Brow = -2, Tilt = 0 },
	Calm = { W = 40, H = 42, Lid = 0.38, Brow = 0, Tilt = -2 },
	Sharp = { W = 44, H = 30, Lid = 0.12, Brow = 6, Tilt = 8 },
	Fierce = { W = 42, H = 35, Lid = 0.18, Brow = 18, Tilt = 6 },
	Weary = { W = 40, H = 42, Lid = 0.5, Brow = -10, Tilt = -4, Bags = true },
}

-- Expression: brow offset, mouth, blush, sweat, eyes shut ("closed" arcs or
-- "hurt" chevrons), and how much the eyes widen.
local EXPR = {
	Neutral = { Brow = 0, Mouth = "Line" },
	Smile = { Brow = -4, Mouth = "Smile" },
	Determined = { Brow = 12, Mouth = "Grit" },
	Gasp = { Brow = -10, Mouth = "Open", Sweat = true },
	Cold = { Brow = -8, Mouth = "Frown", Blush = true, Shiver = true },
	Hurt = { Brow = -14, Mouth = "Grit", Shut = "Hurt", Sweat = true },
	Sleep = { Brow = -2, Mouth = "Line", Shut = "Closed" },
}

local function frame(parent: Instance, x: number, y: number, w: number, h: number, color: Color3?, name: string?): Frame
	local f = Instance.new("Frame")
	f.Name = name or "F"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x / 200, y / 200)
	f.Size = UDim2.fromScale(w / 200, h / 200)
	f.BorderSizePixel = 0
	if color then
		f.BackgroundColor3 = color
	else
		f.BackgroundTransparency = 1
	end
	f.Parent = parent
	return f
end

-- Same, but positioned in the 0..1 space of a parent that is not the
-- canvas (parts of an eye inside the eye's frame).
local function sub(parent: Instance, x: number, y: number, w: number, h: number, color: Color3?, name: string?): Frame
	local f = Instance.new("Frame")
	f.Name = name or "F"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.BorderSizePixel = 0
	if color then
		f.BackgroundColor3 = color
	else
		f.BackgroundTransparency = 1
	end
	f.Parent = parent
	return f
end

local function round(f: GuiObject, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(r or 0.5, 0)
	c.Parent = f
end

local function stroke(f: GuiObject, px: number, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = px
	s.Color = color or INK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return s
end

local function darker(c: Color3, k: number): Color3
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

-- parent: any GuiObject or SurfaceGui. The face fills it.
function AnimeFace.new(parent: Instance, look: { [string]: string }?)
	local self = setmetatable({}, AnimeFace)
	local canvas = Instance.new("Frame")
	canvas.Name = "AnimeFace"
	canvas.BackgroundTransparency = 1
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.Parent = parent
	self.Canvas = canvas
	self.Expr = "Neutral"
	self.NextBlink = os.clock() + 1 + math.random() * 3
	self.BlinkUntil = 0
	self.Px = 1
	self:set(look or Cosmetics.Default)
	return self
end

function AnimeFace:destroy()
	self.Canvas:Destroy()
end

function AnimeFace:_px(): number
	local parent = self.Canvas.Parent
	local size = 200
	if parent and parent:IsA("SurfaceGui") then
		size = parent.CanvasSize.X
	elseif parent and parent:IsA("GuiObject") then
		size = math.max(parent.AbsoluteSize.X, 1)
	end
	return size / 200
end

function AnimeFace:set(look: { [string]: string })
	self.Look = Cosmetics.sanitize(look)
	self:_build()
end

function AnimeFace:_build()
	local canvas = self.Canvas
	canvas:ClearAllChildren()
	local look = self.Look
	local skin = Cosmetics.get(look, "Skin").Color or Color3.new(1, 0.85, 0.7)
	local iris = Cosmetics.get(look, "EyeColor").Color or Color3.fromRGB(96, 62, 40)
	local hair = Cosmetics.get(look, "HairColor").Color or INK
	local shape = SHAPES[Cosmetics.get(look, "Eyes").Style or "Bright"] or SHAPES.Bright
	local mark = Cosmetics.get(look, "Mark").Style or "None"
	local expr = EXPR[self.Expr] or EXPR.Neutral
	local px = self:_px()
	self.Px = px
	local brow = darker(hair, 0.7)
	if hair.R + hair.G + hair.B > 2.2 then
		brow = Color3.fromRGB(170, 170, 176) -- white hair: grey brows still read
	end

	self.Eyes = {}
	self.Closed = {}
	for _, s in { -1, 1 } do
		local cx, cy = 100 + s * 38, 104
		local W, H = shape.W, shape.H
		local open = frame(canvas, cx, cy, W + 10, H + 12, nil, "EyeOpen")
		-- eye white, clipped so iris and lid stay inside the eye
		local eye = sub(open, 0.5, 0.5, W / (W + 10), H / (H + 12), Color3.fromRGB(252, 252, 255), "Eye")
		eye.ClipsDescendants = true
		round(eye, 0.45)
		local ir = sub(eye, 0.5, 0.56, 0.78, 0.86, iris, "Iris")
		round(ir)
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new(darker(iris, 0.45), Color3.new(
			math.min(iris.R * 1.35, 1),
			math.min(iris.G * 1.35, 1),
			math.min(iris.B * 1.35, 1)
		))
		g.Parent = ir
		local pupil = sub(ir, 0.5, 0.5, 0.42, 0.46, darker(iris, 0.18), "Pupil")
		round(pupil)
		local hl = sub(eye, 0.36, 0.36, 0.34, 0.26, Color3.new(1, 1, 1), "Shine")
		round(hl)
		local hl2 = sub(eye, 0.64, 0.72, 0.14, 0.11, Color3.new(1, 1, 1), "Shine2")
		round(hl2)
		if shape.Lid > 0 then
			local lid = sub(eye, 0.5, shape.Lid / 2, 1.2, shape.Lid, skin, "Lid")
			lid.AnchorPoint = Vector2.new(0.5, 0.5)
		end
		-- heavy upper lash along the lid line, with a flick at the outer corner
		local lashY = (6 + H * shape.Lid) / (H + 12)
		local lash = sub(open, 0.5, lashY, (W + 8) / (W + 10), 5 / (H + 12), INK, "Lash")
		round(lash, 0.5)
		lash.Rotation = s * shape.Tilt * -1
		local flick = sub(open, 0.5 + s * 0.5, lashY + 0.05, 0.32, 4 / (H + 12), INK, "Flick")
		flick.Rotation = s * (28 - shape.Tilt)
		round(flick, 0.5)
		local lower = sub(open, 0.5 + s * 0.12, 1 - 7 / (H + 12), 0.45, 2 / (H + 12), darker(skin, 0.55), "LowerLash")
		lower.BackgroundTransparency = 0.2
		if shape.Bags then
			local bag = sub(open, 0.5, 1.02, 0.6, 2 / (H + 12), darker(skin, 0.7), "Bag")
			bag.BackgroundTransparency = 0.3
			bag.Rotation = s * 6
		end
		-- brow
		local b = frame(canvas, cx + s * 2, cy - H / 2 - 12, W + 6, 5, brow, "Brow")
		round(b, 0.5)
		b.Rotation = -s * (shape.Brow + expr.Brow)
		-- shut-eye shapes
		local closed = frame(canvas, cx, cy + 4, W + 6, 12, nil, "EyeClosed")
		closed.Visible = false
		if expr.Shut == "Hurt" then
			-- > <
			for _, k in { -1, 1 } do
				local l = sub(closed, 0.5, 0.5 + k * 0.22, 0.75, 0.3, INK)
				l.Rotation = s * k * 24
				round(l, 0.5)
			end
		else
			-- a soft arc: the bottom of a ring
			local clip = sub(closed, 0.5, 0.5, 1, 1, nil)
			clip.ClipsDescendants = true
			local ring = sub(clip, 0.5, 0, 0.95, 1.6, nil)
			round(ring)
			stroke(ring, math.max(1, 4 * px))
		end
		self.Eyes[s] = open
		self.Closed[s] = closed
	end

	-- nose
	local nose = frame(canvas, 102, 132, 3, 7, darker(skin, 0.7), "Nose")
	nose.BackgroundTransparency = 0.35
	round(nose, 0.5)

	-- mouth
	local m = expr.Mouth
	local mx, my = 100, 152
	if m == "Line" then
		local l = frame(canvas, mx, my, 16, 3, darker(skin, 0.45), "Mouth")
		round(l, 0.5)
	elseif m == "Smile" or m == "Frown" then
		local clip = frame(canvas, mx, my + (if m == "Smile" then 2 else -2), 26, 9, nil, "Mouth")
		clip.ClipsDescendants = true
		local ring = sub(clip, 0.5, if m == "Smile" then -0.2 else 1.2, 0.95, 2.2, nil)
		round(ring)
		stroke(ring, math.max(1, 3 * px), darker(skin, 0.4))
	elseif m == "Open" then
		local o = frame(canvas, mx, my + 2, 14, 18, Color3.fromRGB(90, 24, 30), "Mouth")
		round(o)
		stroke(o, math.max(1, 2 * px), INK)
		local tongue = sub(o, 0.5, 0.82, 0.8, 0.4, Color3.fromRGB(226, 110, 110))
		round(tongue)
	elseif m == "Grit" then
		local o = frame(canvas, mx, my, 26, 10, Color3.fromRGB(252, 252, 255), "Mouth")
		round(o, 0.3)
		stroke(o, math.max(1, 2.5 * px), INK)
		sub(o, 0.5, 0.5, 1, 0.12, INK)
		for _, x in { 0.3, 0.5, 0.7 } do
			sub(o, x, 0.5, 0.05, 1, INK)
		end
	end

	-- cheeks: blush with hatching, shown when cold or embarrassed
	self.Blush = {}
	for _, s in { -1, 1 } do
		local bl = frame(canvas, 100 + s * 44, 128, 28, 11, Color3.fromRGB(255, 120, 140), "Blush")
		bl.BackgroundTransparency = 0.45
		round(bl)
		for i = -1, 1 do
			local h = sub(bl, 0.5 + i * 0.25, 0.5, 0.06, 0.9, Color3.fromRGB(220, 60, 90))
			h.Rotation = 25
			h.BackgroundTransparency = 0.2
		end
		bl.Visible = expr.Blush == true
		self.Blush[s] = bl
	end

	-- sweat drop at the temple
	local drop = frame(canvas, 154, 70, 11, 17, Color3.fromRGB(150, 210, 255), "Sweat")
	round(drop, 0.5)
	stroke(drop, math.max(1, 1.5 * px), Color3.fromRGB(60, 120, 200))
	local dropHl = sub(drop, 0.4, 0.6, 0.25, 0.3, Color3.new(1, 1, 1))
	round(dropHl)
	drop.Visible = expr.Sweat == true
	self.Sweat = drop

	-- marks
	if mark == "Freckles" then
		for _, s in { -1, 1 } do
			for i, o in { { -8, -2 }, { 0, 3 }, { 8, -1 }, { 4, -6 } } do
				local d = frame(canvas, 100 + s * 42 + o[1], 122 + o[2], 3 + (i % 2), 3 + (i % 2), darker(skin, 0.62))
				round(d)
			end
		end
	elseif mark == "Plaster" then
		local p = frame(canvas, 146, 128, 28, 11, Color3.fromRGB(236, 206, 160), "Plaster")
		p.Rotation = -18
		round(p, 0.3)
		stroke(p, math.max(1, 1.2 * px), darker(Color3.fromRGB(236, 206, 160), 0.7))
		for _, x in { 0.3, 0.7 } do
			local a = sub(p, x, 0.5, 0.06, 0.6, Color3.fromRGB(190, 150, 110))
			a.Rotation = 45
			local b2 = sub(p, x, 0.5, 0.06, 0.6, Color3.fromRGB(190, 150, 110))
			b2.Rotation = -45
		end
	elseif mark == "Scar" then
		local sc = frame(canvas, 60, 100, 3, 54, Color3.fromRGB(150, 60, 60), "Scar")
		sc.Rotation = 14
		sc.BackgroundTransparency = 0.15
		for _, y in { 0.3, 0.55, 0.8 } do
			local t = sub(sc, 0.5, y, 4, 0.03, Color3.fromRGB(150, 60, 60))
			t.Rotation = 70
		end
	elseif mark == "Frostnip" then
		local fnip = frame(canvas, 102, 124, 12, 9, Color3.fromRGB(150, 60, 60), "Frostnip")
		fnip.BackgroundTransparency = 0.35
		round(fnip)
	end

	self.Shiver = expr.Shiver == true
	self:_applyShut()
end

function AnimeFace:_applyShut()
	local expr = EXPR[self.Expr] or EXPR.Neutral
	local shut = expr.Shut ~= nil or os.clock() < self.BlinkUntil
	for _, s in { -1, 1 } do
		if self.Eyes[s] then
			self.Eyes[s].Visible = not shut
			self.Closed[s].Visible = shut
		end
	end
end

function AnimeFace:expr(name: string)
	if name == self.Expr or not EXPR[name] then
		return
	end
	self.Expr = name
	self:_build()
end

function AnimeFace:blink()
	self.BlinkUntil = os.clock() + 0.11
	self:_applyShut()
end

-- Call every frame (or every few): blinking and shivering.
function AnimeFace:update()
	local now = os.clock()
	if now >= self.NextBlink then
		self.NextBlink = now + 2 + math.random() * 4
		if math.random() < 0.15 then
			self.NextBlink = now + 0.25 -- double blink
		end
		self:blink()
	elseif self.BlinkUntil > 0 and now >= self.BlinkUntil then
		self.BlinkUntil = 0
		self:_applyShut()
	end
	if self.Shiver then
		self.Canvas.Position = UDim2.fromScale((math.random() - 0.5) * 0.012, (math.random() - 0.5) * 0.008)
	elseif self.Canvas.Position ~= UDim2.new() then
		self.Canvas.Position = UDim2.new()
	end
	if math.abs(self:_px() - self.Px) > 0.05 then
		self:_build()
	end
end

return AnimeFace
