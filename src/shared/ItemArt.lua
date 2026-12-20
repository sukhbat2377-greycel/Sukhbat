-- Little 3D pictures of every piece of gear, for the menus: so a new
-- climber who doesn't know what a "picket" or a "jumar" is can see it.
-- The generated meshes (axe, helmet, crampons, rope, pack, tent, stove) are
-- copied by the server into ReplicatedStorage.ClimbIcons; everything else is
-- modelled here from parts. ItemArt.viewport() puts one in a ViewportFrame
-- that turns slowly.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local IconIds = require(script.Parent.IconIds)

local ItemArt = {}

local MESHES = { IceAxe = true, Helmet = true, Crampons = true, Rope = true, Pack = true, Tent = true, Stove = true }
ItemArt.Meshes = MESHES

local METAL = Color3.fromRGB(176, 180, 186)
local DARK = Color3.fromRGB(40, 40, 46)
local ORANGE = Color3.fromRGB(232, 110, 30)

local function p(model: Model, props: { [string]: any }): BasePart
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(part :: any)[k] = v
	end
	part.Parent = model
	return part
end

local function cyl(model: Model, len: number, d: number, cf: CFrame, color: Color3, mat: Enum.Material?): BasePart
	-- a cylinder standing up along Y at cf
	return p(model, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, d, d), CFrame = cf * CFrame.Angles(0, 0, math.pi / 2), Color = color, Material = mat or Enum.Material.SmoothPlastic })
end

local function ball(model: Model, size: Vector3, cf: CFrame, color: Color3): BasePart
	return p(model, { Shape = Enum.PartType.Ball, Size = size, CFrame = cf, Color = color })
end

local function box(model: Model, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?): BasePart
	return p(model, { Size = size, CFrame = cf, Color = color, Material = mat or Enum.Material.SmoothPlastic })
end

local function ring(model: Model, r: number, thick: number, cf: CFrame, color: Color3, n: number?)
	local count = n or 12
	for i = 1, count do
		local a = i / count * math.pi * 2
		box(model, Vector3.new(thick, thick, r * 2 * math.pi / count + 0.02), cf * CFrame.new(math.cos(a) * r, math.sin(a) * r, 0) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(a, 0, 0), color)
	end
end

local BUILD: { [string]: (Model) -> () } = {
	O2Bottle = function(m)
		cyl(m, 3.2, 1, CFrame.new(), ORANGE)
		ball(m, Vector3.new(1, 0.7, 1), CFrame.new(0, 1.6, 0), ORANGE)
		cyl(m, 0.5, 0.4, CFrame.new(0, 2.05, 0), METAL, Enum.Material.Metal)
		cyl(m, 0.25, 0.7, CFrame.new(0, 2.35, 0), DARK)
		box(m, Vector3.new(0.5, 0.25, 0.25), CFrame.new(0.3, 2.2, 0), DARK)
		cyl(m, 0.25, 1.02, CFrame.new(0, -0.9, 0), DARK)
	end,
	DownSuit = function(m)
		local c = Color3.fromRGB(240, 186, 30)
		local d = Color3.fromRGB(40, 40, 46)
		box(m, Vector3.new(2, 2.2, 1.2), CFrame.new(0, 1, 0), c)
		ball(m, Vector3.new(1.3, 1.2, 1.2), CFrame.new(0, 2.5, 0.1), c)
		for _, s in { -1, 1 } do
			box(m, Vector3.new(0.75, 2.2, 0.9), CFrame.new(s * 1.45, 0.9, 0) * CFrame.Angles(0, 0, s * 0.15), c)
			box(m, Vector3.new(0.85, 2.4, 1), CFrame.new(s * 0.5, -1.3, 0), d)
		end
		for k = 0, 2 do
			box(m, Vector3.new(2.04, 0.08, 1.24), CFrame.new(0, 0.2 + k * 0.65, 0), Color3.fromRGB(200, 150, 20))
		end
		box(m, Vector3.new(0.1, 2.2, 1.25), CFrame.new(0, 1, 0), d)
	end,
	Boots = function(m)
		local c = Color3.fromRGB(240, 186, 30)
		box(m, Vector3.new(1.3, 2.4, 1.3), CFrame.new(0, 0.6, 0), c)
		box(m, Vector3.new(1.3, 1, 2.4), CFrame.new(0, -0.5, -0.55), c)
		box(m, Vector3.new(1.4, 0.3, 2.6), CFrame.new(0, -1.1, -0.55), DARK)
		box(m, Vector3.new(1.36, 0.3, 1.36), CFrame.new(0, 1.6, 0), DARK)
	end,
	Tools = function(m)
		for _, s in { -1, 1 } do
			local cf = CFrame.Angles(0, 0, s * 0.35)
			box(m, Vector3.new(0.25, 3.6, 0.35), cf, Color3.fromRGB(40, 90, 170))
			box(m, Vector3.new(1.6, 0.25, 0.2), cf * CFrame.new(-0.5 * s, 1.8, 0) * CFrame.Angles(0, 0, s * 0.3), METAL, Enum.Material.Metal)
			box(m, Vector3.new(0.4, 0.4, 0.4), cf * CFrame.new(0.4 * s, 1.75, 0), DARK)
			box(m, Vector3.new(0.35, 0.6, 0.45), cf * CFrame.new(0, -1.7, 0), DARK)
		end
	end,
	Harness = function(m)
		ring(m, 1.2, 0.22, CFrame.new(0, 0.6, 0) * CFrame.Angles(math.pi / 2, 0, 0), Color3.fromRGB(200, 40, 40), 16)
		for _, s in { -1, 1 } do
			ring(m, 0.55, 0.18, CFrame.new(s * 0.6, -0.6, 0) * CFrame.Angles(math.pi / 2, 0, 0), Color3.fromRGB(60, 60, 70), 10)
		end
		box(m, Vector3.new(0.5, 1.3, 0.3), CFrame.new(1.6, -0.2, 0), Color3.fromRGB(240, 200, 40)) -- jumar
		ring(m, 0.25, 0.1, CFrame.new(-1.5, 0, 0), METAL, 8) -- figure-8
		ring(m, 0.38, 0.12, CFrame.new(-1.5, -0.6, 0), METAL, 10)
	end,
	Mask = function(m)
		ball(m, Vector3.new(1.4, 1.6, 1.1), CFrame.new(0, 0.3, 0), DARK)
		cyl(m, 0.5, 0.7, CFrame.new(0, -0.2, -0.5) * CFrame.Angles(math.pi / 2, 0, 0), Color3.fromRGB(240, 120, 40))
		for k = 0, 5 do
			cyl(m, 0.3, 0.3, CFrame.new(0.2 + k * 0.15, -0.8 - k * 0.3, 0), Color3.fromRGB(90, 90, 96))
		end
		box(m, Vector3.new(2.4, 0.12, 0.12), CFrame.new(0, 0.6, 0.4), DARK)
	end,
	SleepingBag = function(m)
		local c = Color3.fromRGB(200, 40, 40)
		cyl(m, 2.8, 1.4, CFrame.new(), c)
		ball(m, Vector3.new(1.4, 0.8, 1.4), CFrame.new(0, 1.4, 0), c)
		ball(m, Vector3.new(1.4, 0.8, 1.4), CFrame.new(0, -1.4, 0), c)
		for k = -1, 1 do
			cyl(m, 0.12, 1.44, CFrame.new(0, k * 0.8, 0), Color3.fromRGB(30, 30, 34))
		end
	end,
	Fuel = function(m)
		cyl(m, 1.2, 1.6, CFrame.new(), Color3.fromRGB(40, 80, 170))
		ball(m, Vector3.new(1.6, 0.6, 1.6), CFrame.new(0, 0.6, 0), Color3.fromRGB(40, 80, 170))
		cyl(m, 0.3, 0.5, CFrame.new(0, 0.95, 0), METAL, Enum.Material.Metal)
		cyl(m, 0.4, 1.62, CFrame.new(0, -0.1, 0), Color3.fromRGB(240, 200, 40))
	end,
	Meal = function(m)
		box(m, Vector3.new(2, 2.6, 0.35), CFrame.new(), Color3.fromRGB(200, 200, 206), Enum.Material.Foil)
		box(m, Vector3.new(1.6, 1.2, 0.38), CFrame.new(0, -0.2, 0), Color3.fromRGB(220, 80, 40))
		box(m, Vector3.new(2, 0.2, 0.4), CFrame.new(0, 1.2, 0), Color3.fromRGB(150, 150, 156))
	end,
	Bar = function(m)
		box(m, Vector3.new(2.6, 0.8, 0.35), CFrame.new(), Color3.fromRGB(240, 200, 40))
		box(m, Vector3.new(1.2, 0.82, 0.37), CFrame.new(0.3, 0, 0), Color3.fromRGB(120, 60, 30))
	end,
	IceScrew = function(m)
		cyl(m, 2.6, 0.45, CFrame.new(), METAL, Enum.Material.Metal)
		for k = 0, 6 do
			cyl(m, 0.08, 0.6, CFrame.new(0, -1.1 + k * 0.3, 0), METAL, Enum.Material.Metal)
		end
		box(m, Vector3.new(1.2, 0.2, 0.5), CFrame.new(0.4, 1.3, 0), Color3.fromRGB(200, 40, 40))
		ring(m, 0.3, 0.1, CFrame.new(0.9, 1.3, 0), DARK, 8)
	end,
	Picket = function(m)
		box(m, Vector3.new(0.7, 4, 0.12), CFrame.new(), METAL, Enum.Material.Metal)
		box(m, Vector3.new(0.12, 4, 0.5), CFrame.new(-0.3, 0, 0.2), METAL, Enum.Material.Metal)
		for k = 0, 4 do
			cyl(m, 0.14, 0.2, CFrame.new(0.1, -1.5 + k * 0.75, -0.06) * CFrame.Angles(math.pi / 2, 0, 0), DARK)
		end
	end,
	Piton = function(m)
		box(m, Vector3.new(0.4, 2.4, 0.08), CFrame.new(0, -0.4, 0), METAL, Enum.Material.Metal)
		ring(m, 0.4, 0.14, CFrame.new(0, 1.2, 0) * CFrame.Angles(0, math.pi / 2, 0), METAL, 10)
	end,
	Dex = function(m)
		cyl(m, 1.8, 1, CFrame.new(), Color3.fromRGB(245, 245, 240))
		cyl(m, 0.5, 1.05, CFrame.new(0, 1.1, 0), Color3.fromRGB(200, 40, 40))
		cyl(m, 0.8, 1.02, CFrame.new(0, -0.1, 0), Color3.fromRGB(40, 90, 170))
	end,
	Nifedipine = function(m)
		cyl(m, 1.8, 1, CFrame.new(), Color3.fromRGB(245, 245, 240))
		cyl(m, 0.5, 1.05, CFrame.new(0, 1.1, 0), Color3.fromRGB(40, 140, 80))
		cyl(m, 0.8, 1.02, CFrame.new(0, -0.1, 0), Color3.fromRGB(240, 170, 30))
	end,
	Radio = function(m)
		box(m, Vector3.new(1.6, 2.4, 0.8), CFrame.new(), Color3.fromRGB(240, 186, 30))
		box(m, Vector3.new(1.2, 0.9, 0.82), CFrame.new(0, 0.5, 0), DARK)
		cyl(m, 2, 0.12, CFrame.new(0.55, 2.2, 0), DARK)
		for k = 0, 2 do
			box(m, Vector3.new(0.25, 0.25, 0.84), CFrame.new(-0.4 + k * 0.4, -0.5, 0), DARK)
		end
	end,
	-- plain-part stand-ins for the generated meshes
	IceAxe = function(m)
		box(m, Vector3.new(0.3, 3.6, 0.4), CFrame.new(), Color3.fromRGB(40, 90, 170))
		box(m, Vector3.new(2.2, 0.3, 0.25), CFrame.new(0, 1.8, 0), METAL, Enum.Material.Metal)
	end,
	Helmet = function(m)
		ball(m, Vector3.new(2.4, 1.8, 2.6), CFrame.new(), Color3.fromRGB(240, 120, 40))
	end,
	Tent = function(m)
		local w = Instance.new("WedgePart")
		w.Anchored = true
		w.Size = Vector3.new(3, 2, 1.5)
		w.Color = ORANGE
		w.Parent = m
		local w2 = w:Clone()
		w2.CFrame = CFrame.new(0, 0, 1.5) * CFrame.Angles(0, math.pi, 0)
		w2.Parent = m
	end,
	Pack = function(m)
		box(m, Vector3.new(1.8, 2.6, 1.1), CFrame.new(), Color3.fromRGB(200, 60, 40))
	end,
	Rope = function(m)
		ring(m, 0.9, 0.3, CFrame.new(), Color3.fromRGB(40, 90, 200), 16)
		ring(m, 0.7, 0.3, CFrame.new(0, 0, 0.3), Color3.fromRGB(240, 200, 40), 14)
	end,
	Crampons = function(m)
		box(m, Vector3.new(1, 0.15, 2.6), CFrame.new(), METAL, Enum.Material.Metal)
		for k = 0, 4 do
			for _, s in { -1, 1 } do
				box(m, Vector3.new(0.1, 0.5, 0.1), CFrame.new(s * 0.45, -0.3, -1.1 + k * 0.55), METAL, Enum.Material.Metal)
			end
		end
	end,
	Stove = function(m)
		cyl(m, 1, 1.4, CFrame.new(), Color3.fromRGB(40, 80, 170))
		cyl(m, 0.8, 1, CFrame.new(0, 0.9, 0), METAL, Enum.Material.Metal)
	end,
}

-- A model of the item, its bounding box centred on the origin.
function ItemArt.model(key: string): Model
	local icons = ReplicatedStorage:FindFirstChild("ClimbIcons")
	local mesh = MESHES[key] and icons and icons:FindFirstChild(key)
	local m: Model
	if mesh and mesh:IsA("Model") then
		m = mesh:Clone()
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
	else
		m = Instance.new("Model")
		local fn = BUILD[key]
		if fn then
			fn(m)
		else
			box(m, Vector3.new(1.5, 1.5, 1.5), CFrame.new(), Color3.fromRGB(150, 150, 150))
		end
	end
	m.Name = key
	local cf = m:GetBoundingBox()
	local pivot = m:GetPivot()
	m:PivotTo(cf:Inverse() * pivot)
	return m
end

-- Spinning pictures share one heartbeat.
local spinning: { [ViewportFrame]: { m: Model, base: CFrame, t: number } } = setmetatable({}, { __mode = "k" }) :: any
local started = false

-- A ViewportFrame showing the item, slowly turning. `size` in pixels.
function ItemArt.viewport(parent: Instance, key: string, size: number, background: Color3?): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Art"
	vp.Size = UDim2.fromOffset(size, size)
	vp.BackgroundColor3 = background or Color3.fromRGB(232, 230, 224)
	vp.BackgroundTransparency = if background then 0 else 1
	vp.Ambient = Color3.fromRGB(150, 150, 160)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.5, -1, -0.8)
	vp.Parent = parent
	local m = ItemArt.model(key)
	local _, bb = m:GetBoundingBox()
	local radius = bb.Magnitude / 2
	m.Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 28
	local dist = radius / math.tan(math.rad(cam.FieldOfView / 2)) * 1.05
	cam.CFrame = CFrame.lookAt(Vector3.new(0.6, 0.45, -1).Unit * dist, Vector3.zero)
	cam.Parent = vp
	vp.CurrentCamera = cam
	spinning[vp] = { m = m, base = m:GetPivot(), t = math.random() * 6 }
	if not started then
		started = true
		RunService.RenderStepped:Connect(function(dt)
			for frame, s in spinning do
				if frame.Parent and frame.Visible then
					s.t += dt * 0.6
					s.m:PivotTo(CFrame.Angles(0, s.t, 0) * s.base)
				end
			end
		end)
	end
	return vp
end

-- The best picture we have: the inked Blender render if it was uploaded,
-- otherwise the turning model.
function ItemArt.picture(parent: Instance, key: string, size: number, background: Color3?): GuiObject
	local id = IconIds[key]
	if id then
		local img = Instance.new("ImageLabel")
		img.Name = "Art"
		img.Size = UDim2.fromOffset(size, size)
		img.BackgroundColor3 = background or Color3.fromRGB(232, 230, 224)
		img.BackgroundTransparency = if background then 0 else 1
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = "rbxassetid://" .. id
		img.Parent = parent
		return img
	end
	return ItemArt.viewport(parent, key, size, background)
end

return ItemArt
