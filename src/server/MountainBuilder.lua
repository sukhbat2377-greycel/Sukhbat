-- Builds the mountain: the valley and base camp, the practice crag, the
-- north face of the route (rock faces, holds, bolts, ledges, checkpoints)
-- and the terrain massif the face is cut into.
--
-- Parts go into workspace.ClimbWorld and are rebuilt at every server start.
-- Terrain is slow to build, so it is only built when the place does not
-- already have it (it can be baked into the place in Studio, see README).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local HoldTypes = require(Shared.HoldTypes)
local RouteData = require(Shared.RouteData)

local MountainBuilder = {}

-- Bump this when the terrain layout changes so old baked terrain is rebuilt.
MountainBuilder.TerrainVersion = 3

-- Filled in by build(): read by the other server services.
MountainBuilder.Checkpoints = {} -- [index] = { Name, Spawn: CFrame, Thought, Height }
MountainBuilder.World = nil :: Folder?
MountainBuilder.Markers = {} -- tutorial marker name -> Vector3

local LEDGE_DEPTH = 16
local SNOWLINE = 330 -- studs above base camp where snow stays on ledges
local CHALK = Color3.fromRGB(226, 222, 214)

local rng = Random.new(Config.WorldSeed)
local folders: { [string]: Folder } = {}

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function part(props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- Decoration only: never collides, never found by raycasts or overlaps.
local function detail(props: { [string]: any }): BasePart
	local p = part(props)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = folders.Detail
	return p
end

local function weightedPick(mix: { [string]: number }): string?
	local total = 0
	for _, w in mix do
		total += w
	end
	if total <= 0 then
		return nil
	end
	local r = rng:NextNumber() * total
	for name, w in mix do
		r -= w
		if r <= 0 then
			return name
		end
	end
	return next(mix)
end

local function shade(c: Color3, amount: number): Color3
	return Color3.new(
		math.clamp(c.R * (1 + amount), 0, 1),
		math.clamp(c.G * (1 + amount), 0, 1),
		math.clamp(c.B * (1 + amount), 0, 1)
	)
end

--------------------------------------------------------------------------------
-- Walls
--------------------------------------------------------------------------------

type Wall = {
	face: (dy: number, dx: number?) -> Vector3,
	u: Vector3,
	n: Vector3,
	X: Vector3,
	part: BasePart,
	height: number,
	width: number,
	color: Color3,
	material: Enum.Material,
}

-- Rock bands and water streaks on a face, so it reads as stone and not as a
-- painted board. Flush with the face and ignored by every query.
local function weatherFace(wall: Wall)
	if wall.material == Enum.Material.Glacier or wall.material == Enum.Material.Snow then
		return
	end
	local w = wall.width
	-- horizontal strata
	local dy = rng:NextNumber(3, 10)
	while dy < wall.height - 2 do
		local band = rng:NextNumber(0.8, 3.5)
		local pos = wall.face(dy + band / 2, rng:NextNumber(-3, 3)) + wall.n * 0.04
		detail({
			Name = "Strata",
			Size = Vector3.new(w - rng:NextNumber(2, 10), band, 0.1),
			CFrame = CFrame.fromMatrix(pos, wall.X, wall.u, -wall.n) * CFrame.Angles(0, 0, rng:NextNumber(-0.03, 0.03)),
			Material = wall.material,
			Color = shade(wall.color, rng:NextNumber(-0.22, 0.12)),
		})
		dy += rng:NextNumber(6, 22)
	end
	-- dark streaks where melt water runs
	for _ = 1, math.floor(wall.height / 14) do
		local len = rng:NextNumber(8, math.min(40, wall.height * 0.6))
		local y = rng:NextNumber(len / 2, wall.height - len / 2)
		local pos = wall.face(y, rng:NextNumber(-w / 2 + 2, w / 2 - 2)) + wall.n * 0.06
		detail({
			Name = "Streak",
			Size = Vector3.new(rng:NextNumber(0.6, 2.4), len, 0.1),
			CFrame = CFrame.fromMatrix(pos, wall.X, wall.u, -wall.n),
			Material = Enum.Material.Slate,
			Color = shade(wall.color, -0.45),
			Transparency = rng:NextNumber(0.25, 0.55),
		})
	end
end

-- bottomCenter: the point on the climbing face at the wall's foot.
local function makeWall(
	name: string,
	bottomCenter: Vector3,
	lean: number,
	height: number,
	width: number,
	material: Enum.Material,
	color: Color3,
	surface: string?
): Wall
	local th = math.rad(lean)
	local c, s = math.cos(th), math.sin(th)
	local u = Vector3.new(0, c, s) -- up along the face
	local n = Vector3.new(0, s, -c) -- out of the face, toward the climber
	local X = Vector3.xAxis
	local thickness = 16

	local function face(dy: number, dx: number?): Vector3
		return bottomCenter + u * (dy / c) + X * (dx or 0)
	end

	local length = height / c
	local center = face(height / 2) - u * 1.5 - n * (thickness / 2)
	local p = part({
		Name = name,
		Size = Vector3.new(width, length + 3, thickness),
		CFrame = CFrame.fromMatrix(center, X, u, -n),
		Material = material,
		Color = color,
	})
	if surface then
		p:SetAttribute("Surface", surface)
	end
	p.Parent = folders.Walls

	local wall = {
		face = face,
		u = u,
		n = n,
		X = X,
		part = p,
		height = height,
		width = width,
		color = color,
		material = material,
	}
	weatherFace(wall)
	return wall
end

-- Holds are the rock itself: same stone, a little lighter where chalk from
-- earlier climbers has stuck to them.
local function placeHold(wall: Wall, typeName: string, dy: number, dx: number, opts: { [string]: any }?): BasePart
	local def = HoldTypes[typeName]
	local scale = Vector3.new(rng:NextNumber(0.85, 1.25), rng:NextNumber(0.85, 1.15), rng:NextNumber(0.9, 1.1))
	local size = if def.Shape == Enum.PartType.Ball then def.Size * scale.X else def.Size * scale
	local out = if def.Shape == Enum.PartType.Ball then size.X * 0.25 else size.Z / 2 - 0.1
	local pos = wall.face(dy, dx) + wall.n * out
	local roll = rng:NextNumber(-0.3, 0.3)
	local tilt = rng:NextNumber(-0.12, 0.12)
	local material = wall.material
	local base = wall.color
	if material == Enum.Material.Snow or material == Enum.Material.Glacier then
		-- rock poking out of snow and ice
		material = Enum.Material.Slate
		base = Color3.fromRGB(88, 85, 82)
	end
	local chalk = if opts and opts.Tutorial then 0.42 else rng:NextNumber(0.18, 0.32)
	local p = part({
		Name = typeName,
		Shape = def.Shape,
		Size = size,
		CFrame = CFrame.fromMatrix(pos, wall.X, wall.u, -wall.n) * CFrame.Angles(tilt, 0, roll),
		Material = material,
		Color = shade(base, rng:NextNumber(-0.06, 0.08)):Lerp(CHALK, chalk),
		CanCollide = false,
		CastShadow = true,
	})
	p:SetAttribute("HoldType", typeName)
	p:SetAttribute("Quality", def.Quality)
	if opts then
		for k, v in opts do
			if k ~= "Tutorial" then
				p:SetAttribute(k, v)
			end
		end
	end
	p.Parent = folders.Holds
	return p
end

local function placeBolt(wall: Wall, dy: number, dx: number, kind: string, checkpoint: number?): BasePart
	local pos = wall.face(dy, dx) + wall.n * 0.25
	local cf = CFrame.fromMatrix(pos, wall.X, wall.u, -wall.n)
	local bolt = part({
		Name = if kind == "Belay" then "BelayStation" else "Bolt",
		Size = if kind == "Belay" then Vector3.new(1.4, 0.8, 0.5) else Vector3.new(0.45, 0.6, 0.5),
		CFrame = cf,
		Material = Enum.Material.Metal,
		Color = if kind == "Belay" then Color3.fromRGB(150, 150, 152) else Color3.fromRGB(175, 175, 180),
		CanCollide = false,
	})
	bolt:SetAttribute("AnchorKind", kind)
	if checkpoint then
		bolt:SetAttribute("Checkpoint", checkpoint)
	end
	local att = Instance.new("Attachment")
	att.Name = "Clip"
	att.Position = Vector3.new(0, -0.2, -0.3)
	att.Parent = bolt
	bolt.Parent = folders.Anchors
	if kind == "Belay" then
		-- a faded orange sling hangs from every anchor: the only colour on the wall
		detail({
			Name = "Sling",
			Size = Vector3.new(0.25, 1.6, 0.12),
			CFrame = cf * CFrame.new(0.3, -1.1, -0.2) * CFrame.Angles(0, 0, 0.15),
			Material = Enum.Material.Fabric,
			Color = Color3.fromRGB(196, 104, 44),
		})
		detail({
			Name = "Sling",
			Size = Vector3.new(0.25, 1.4, 0.12),
			CFrame = cf * CFrame.new(-0.3, -1, -0.2) * CFrame.Angles(0, 0, -0.2),
			Material = Enum.Material.Fabric,
			Color = Color3.fromRGB(150, 60, 48),
		})
	end
	return bolt
end

-- Horizontal ledge on top of a wall. Returns the stand position and the
-- point where the next wall starts.
local function makeLedge(wall: Wall, depth: number, snowy: boolean): (Vector3, Vector3)
	local lip = wall.face(wall.height)
	local ledge = part({
		Name = "Ledge",
		Size = Vector3.new(wall.width, 3, depth + 10),
		CFrame = CFrame.new(lip + Vector3.new(0, -1.5, (depth + 10) / 2)),
		Material = Enum.Material.Slate,
		Color = shade(wall.color, -0.1),
	})
	ledge.Parent = folders.Walls
	local cover = part({
		Name = if snowy then "LedgeSnow" else "LedgeScree",
		Size = Vector3.new(wall.width - 2, 0.4, depth - 1),
		CFrame = CFrame.new(lip + Vector3.new(0, 0.2, depth / 2 + 0.5)),
		Material = if snowy then Enum.Material.Snow else Enum.Material.Ground,
		Color = if snowy then Color3.fromRGB(236, 239, 243) else Color3.fromRGB(104, 98, 90),
	})
	if snowy then
		cover:SetAttribute("Snow", true)
	end
	cover.Parent = folders.Walls
	-- loose stones lying on the ledge
	for _ = 1, 5 do
		local sz = rng:NextNumber(0.6, 2.2)
		detail({
			Name = "Stone",
			Size = Vector3.new(sz * rng:NextNumber(1, 1.8), sz * 0.6, sz),
			CFrame = CFrame.new(lip + Vector3.new(rng:NextNumber(-wall.width / 2 + 2, wall.width / 2 - 2), 0.4, rng:NextNumber(3, depth)))
				* CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6.28), rng:NextNumber(-0.3, 0.3)),
			Material = Enum.Material.Rock,
			Color = shade(wall.color, rng:NextNumber(-0.2, 0.1)),
		})
	end
	local stand = lip + Vector3.new(0, 3.5, depth * 0.45)
	local nextBottom = lip + Vector3.new(0, 0, depth)
	return stand, nextBottom
end

-- Row of jugs just under a ledge lip. Reaching one pulls you onto the ledge.
local function placeMantleHolds(wall: Wall, centerX: number, stand: Vector3)
	for i = -2, 2 do
		local dx = centerX + i * 2.4
		local h = placeHold(wall, "Jug", wall.height - 0.7, dx, {
			Mantle = true,
			MantleTarget = Vector3.new(wall.face(0, dx).X, stand.Y, stand.Z),
		})
		h.Name = "MantleJug"
	end
end

--------------------------------------------------------------------------------
-- Camp props
--------------------------------------------------------------------------------

local function stoneRing(center: Vector3, radius: number, count: number, height: number)
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local sz = rng:NextNumber(1.2, 2.4)
		detail({
			Name = "WallStone",
			Size = Vector3.new(sz * 1.4, height * rng:NextNumber(0.6, 1), sz),
			CFrame = CFrame.new(center + Vector3.new(math.cos(a) * radius, height / 2 - 0.2, math.sin(a) * radius))
				* CFrame.Angles(0, -a + rng:NextNumber(-0.2, 0.2), rng:NextNumber(-0.1, 0.1)),
			Material = Enum.Material.Rock,
			Color = Color3.fromRGB(100 + rng:NextInteger(-12, 12), 96, 90),
		})
	end
end

local function makeTent(at: Vector3, color: Color3, facing: number?): BasePart
	local model = Instance.new("Model")
	model.Name = "Tent"
	local base = CFrame.new(at) * CFrame.Angles(0, facing or 0, 0)
	local left = Instance.new("WedgePart")
	left.Anchored = true
	left.Size = Vector3.new(6, 4, 3)
	left.CFrame = base * CFrame.new(0, 2, -1.5) * CFrame.Angles(0, math.pi, 0)
	left.Color = color
	left.Material = Enum.Material.Fabric
	left.Parent = model
	local right = left:Clone()
	right.CFrame = base * CFrame.new(0, 2, 1.5)
	right.Parent = model
	-- guy lines
	for _, off in { Vector3.new(4.5, 0.2, -3.5), Vector3.new(-4.5, 0.2, 3.5) } do
		local a = (base * CFrame.new(0, 3.8, 0)).Position
		local b = (base * CFrame.new(off)).Position
		local line = part({
			Name = "GuyLine",
			Size = Vector3.new(0.06, 0.06, (b - a).Magnitude),
			CFrame = CFrame.lookAt((a + b) / 2, b),
			Color = Color3.fromRGB(200, 190, 170),
			CanCollide = false,
			CanQuery = false,
		})
		line.Parent = model
	end
	-- snow piled on the windward side
	local drift = part({
		Name = "Drift",
		Size = Vector3.new(7, 0.8, 1.6),
		CFrame = base * CFrame.new(0, 0.4, -3.4),
		Material = Enum.Material.Snow,
		Color = Color3.fromRGB(236, 239, 243),
		CanCollide = false,
	})
	drift.Parent = model
	local heat = part({
		Name = "Stove",
		Size = Vector3.new(0.8, 0.8, 0.8),
		CFrame = base * CFrame.new(3.8, 0.4, 0),
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(60, 60, 60),
	})
	heat:SetAttribute("WarmthSource", true)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 14
	light.Brightness = 1.4
	light.Parent = heat
	local fire = Instance.new("Fire")
	fire.Size = 1.2
	fire.Heat = 2
	fire.Color = Color3.fromRGB(90, 140, 255)
	fire.SecondaryColor = Color3.fromRGB(255, 170, 80)
	fire.Parent = heat
	heat.Parent = model
	model.Parent = folders.Props
	return heat
end

-- Base camp kitchen: a stove behind a low stone windbreak.
local function makeKitchen(at: Vector3)
	stoneRing(at, 5, 14, 2.2)
	local stove = part({
		Name = "Kitchen",
		Size = Vector3.new(1.4, 1, 1.4),
		CFrame = CFrame.new(at + Vector3.new(0, 0.5, 0)),
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(70, 70, 72),
	})
	stove:SetAttribute("WarmthSource", true)
	local fire = Instance.new("Fire")
	fire.Size = 2.5
	fire.Heat = 4
	fire.Parent = stove
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = 22
	light.Brightness = 1.8
	light.Parent = stove
	stove.Parent = folders.Props
	local pot = part({
		Name = "Pot",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.9, 1.2, 1.2),
		CFrame = CFrame.new(at + Vector3.new(0, 1.45, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(120, 120, 125),
	})
	pot.Parent = folders.Props
end

local function makeCrashPad(at: Vector3, size: Vector3)
	local pad = part({
		Name = "CrashPad",
		Size = size,
		CFrame = CFrame.new(at + Vector3.new(0, size.Y / 2, 0)) * CFrame.Angles(0, rng:NextNumber(-0.08, 0.08), 0),
		Material = Enum.Material.Fabric,
		Color = Color3.fromRGB(46, 58, 72),
	})
	pad:SetAttribute("CrashPad", true)
	pad.Parent = folders.Props
end

local function makeSign(at: CFrame, text: string)
	local board = part({
		Name = "Sign",
		Size = Vector3.new(5, 2.4, 0.3),
		CFrame = at,
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(92, 74, 58),
	})
	local post = part({
		Name = "SignPost",
		Size = Vector3.new(0.4, 4, 0.4),
		CFrame = at * CFrame.new(0, -1.6, 0.25),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(80, 64, 50),
	})
	post.Parent = folders.Props
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(400, 190)
	gui.LightInfluence = 1
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -30, 1, -20)
	label.Position = UDim2.fromOffset(15, 10)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(225, 215, 195)
	label.Font = Enum.Font.Antique
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = text
	label.Parent = gui
	gui.Parent = board
	local back = gui:Clone()
	back.Face = Enum.NormalId.Back
	back.Parent = board
	board.Parent = folders.Props
end

local function makeMarker(name: string, at: Vector3)
	local m = part({
		Name = name,
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(at),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	m.Parent = folders.Markers
	MountainBuilder.Markers[name] = at
end

local function makeCheckpoint(index: number, name: string, standPos: Vector3, size: Vector3, thought: string)
	local trigger = part({
		Name = "Checkpoint_" .. index,
		Size = size,
		CFrame = CFrame.new(standPos + Vector3.new(0, size.Y / 2 - 3, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	trigger:SetAttribute("Index", index)
	trigger:SetAttribute("CheckpointName", name)
	trigger.Parent = folders.Checkpoints
	MountainBuilder.Checkpoints[index] = {
		Name = name,
		Spawn = CFrame.lookAt(standPos, standPos + Vector3.new(0, 0, 1)),
		Thought = thought,
		Height = standPos.Y - Config.WorldOrigin.Y,
		Trigger = trigger,
	}
	-- a cache of first aid left by earlier expeditions
	local kit = part({
		Name = "FirstAidStation",
		Size = Vector3.new(1.6, 1.1, 1),
		CFrame = CFrame.new(standPos + Vector3.new(6, -2.95, 0)) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0),
		Material = Enum.Material.Metal,
		Color = Color3.fromRGB(150, 48, 40),
	})
	kit:SetAttribute("FirstAid", true)
	kit.Parent = folders.Props
end

local function makeGuide(at: CFrame)
	local ok, model = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = Color3.fromRGB(176, 128, 92)
		desc.TorsoColor = Color3.fromRGB(110, 40, 34)
		desc.LeftArmColor = desc.TorsoColor
		desc.RightArmColor = desc.TorsoColor
		desc.LeftLegColor = Color3.fromRGB(46, 46, 54)
		desc.RightLegColor = Color3.fromRGB(46, 46, 54)
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	local root: BasePart
	if ok and model then
		model.Name = "Guide Dorj"
		model:PivotTo(at)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayName = "Dorj"
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
			hum.NameDisplayDistance = 25
		end
		-- wool hat
		local head = model:FindFirstChild("Head") :: BasePart?
		if head then
			local hat = part({
				Name = "Hat",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.3, 1.3, 1.3),
				CFrame = head.CFrame * CFrame.new(0, 0.42, 0),
				Material = Enum.Material.Fabric,
				Color = Color3.fromRGB(150, 120, 70),
				CanCollide = false,
			})
			hat.Parent = model
		end
		model.Parent = folders.Props
		root = (model :: Model).PrimaryPart or model:FindFirstChild("HumanoidRootPart") :: BasePart
	else
		root = part({
			Name = "Guide Dorj",
			Size = Vector3.new(2, 5, 1),
			CFrame = at,
			Color = Color3.fromRGB(110, 40, 34),
		})
		root.Parent = folders.Props
	end
	root:SetAttribute("Guide", true)
	return root
end

--------------------------------------------------------------------------------
-- Gear laid out on a tarp (prompts are wired up by GearService)
--------------------------------------------------------------------------------

local RACKS = {
	{ Kind = "Chalk", Label = "Chalk bag", Size = Vector3.new(0.8, 1, 0.8), Color = Color3.fromRGB(150, 52, 44), Material = Enum.Material.Fabric },
	{ Kind = "Helmet", Label = "Helmet", Size = Vector3.new(1.3, 1.3, 1.3), Color = Color3.fromRGB(214, 120, 40), Material = Enum.Material.SmoothPlastic, Shape = Enum.PartType.Ball },
	{ Kind = "Rope", Label = "Rope, harness, belay device", Size = Vector3.new(0.7, 2, 2), Color = Color3.fromRGB(160, 46, 44), Material = Enum.Material.Fabric, Shape = Enum.PartType.Cylinder },
	{ Kind = "Quickdraws", Label = "Quickdraws (carabiners)", Size = Vector3.new(1.4, 0.3, 0.8), Color = Color3.fromRGB(170, 170, 176), Material = Enum.Material.Metal },
	{ Kind = "Pitons", Label = "Pitons and hammer", Size = Vector3.new(1.4, 0.3, 0.6), Color = Color3.fromRGB(110, 110, 114), Material = Enum.Material.Metal },
	{ Kind = "IceAxes", Label = "Ice axes (pair)", Size = Vector3.new(0.4, 0.3, 2.6), Color = Color3.fromRGB(64, 64, 70), Material = Enum.Material.Metal },
	{ Kind = "Crampons", Label = "Crampons", Size = Vector3.new(1, 0.35, 1.6), Color = Color3.fromRGB(140, 140, 146), Material = Enum.Material.Metal },
	{ Kind = "IceScrews", Label = "Ice screws", Size = Vector3.new(1, 0.35, 0.6), Color = Color3.fromRGB(190, 190, 196), Material = Enum.Material.Metal },
	{ Kind = "Jacket", Label = "Down jacket", Size = Vector3.new(1.8, 0.6, 1.3), Color = Color3.fromRGB(176, 58, 40), Material = Enum.Material.Fabric },
	{ Kind = "FirstAid", Label = "First aid kit", Size = Vector3.new(1, 0.6, 0.7), Color = Color3.fromRGB(150, 48, 40), Material = Enum.Material.Plastic },
}

local function makeGearRacks(origin: Vector3)
	local tarp = part({
		Name = "GearTable",
		Size = Vector3.new(#RACKS * 3 + 2, 0.2, 5),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0.04, 0),
		Material = Enum.Material.Fabric,
		Color = Color3.fromRGB(62, 76, 66),
	})
	tarp.Parent = folders.Props
	for i, rack in RACKS do
		local x = (i - (#RACKS + 1) / 2) * 3
		local cf = CFrame.new(origin + Vector3.new(x, 0.2 + rack.Size.Y / 2, 0)) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0)
		if rack.Shape == Enum.PartType.Cylinder then
			-- a coiled rope lies flat
			cf = CFrame.new(origin + Vector3.new(x, 0.2 + rack.Size.X / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		end
		local item = part({
			Name = "Gear_" .. rack.Kind,
			Shape = rack.Shape or Enum.PartType.Block,
			Size = rack.Size,
			CFrame = cf,
			Material = rack.Material,
			Color = rack.Color,
		})
		item:SetAttribute("GearKind", rack.Kind)
		item:SetAttribute("GearLabel", rack.Label)
		item.Parent = folders.GearRacks
	end
	-- supply barrels
	for i = 1, 3 do
		local barrel = part({
			Name = "Barrel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(2.6, 1.8, 1.8),
			CFrame = CFrame.new(origin + Vector3.new(-18 - i * 2.1, 1.3, rng:NextNumber(-1, 1))) * CFrame.Angles(0, 0, math.pi / 2),
			Material = Enum.Material.Plastic,
			Color = Color3.fromRGB(44, 70, 110),
		})
		barrel.Parent = folders.Props
	end
end

-- A line of small faded flags between two poles.
local function makeFlagLine(a: Vector3, b: Vector3)
	local colors = {
		Color3.fromRGB(70, 90, 140),
		Color3.fromRGB(200, 196, 186),
		Color3.fromRGB(150, 56, 46),
		Color3.fromRGB(70, 110, 76),
		Color3.fromRGB(190, 160, 70),
	}
	for _, p in { a, b } do
		detail({
			Name = "FlagPole",
			Size = Vector3.new(0.3, 8, 0.3),
			CFrame = CFrame.new(p + Vector3.new(0, 4, 0)),
			Material = Enum.Material.Wood,
			Color = Color3.fromRGB(86, 70, 54),
		})
	end
	local top1, top2 = a + Vector3.new(0, 7.6, 0), b + Vector3.new(0, 7.6, 0)
	local count = math.floor((top2 - top1).Magnitude / 1.6)
	for i = 1, count do
		local t = i / (count + 1)
		local p = top1:Lerp(top2, t) - Vector3.new(0, math.sin(t * math.pi) * 1.6, 0)
		local f = detail({
			Name = "Flag",
			Size = Vector3.new(0.9, 1.1, 0.05),
			CFrame = CFrame.lookAt(p, p + (top2 - top1):Cross(Vector3.yAxis)) * CFrame.new(0, -0.55, 0),
			Material = Enum.Material.Fabric,
			Color = colors[(i - 1) % #colors + 1],
		})
		f.Transparency = 0.1
	end
end

-- Stones for the ones who did not come back.
local function makeMemorial(at: Vector3)
	for k = 0, 4 do
		detail({
			Name = "Cairn",
			Size = Vector3.new(2.6 - k * 0.45, 0.9, 2.2 - k * 0.35),
			CFrame = CFrame.new(at + Vector3.new(rng:NextNumber(-0.15, 0.15), 0.45 + k * 0.85, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0),
			Material = Enum.Material.Rock,
			Color = Color3.fromRGB(104, 100, 96),
		})
	end
	makeSign(
		CFrame.new(at + Vector3.new(0, 1.4, -1.8)) * CFrame.Angles(math.rad(-12), math.pi, 0),
		"For the ones who stayed on the mountain."
	)
end

--------------------------------------------------------------------------------
-- Route holds generator
--------------------------------------------------------------------------------

local function lineX(y: number, phase: number): number
	return math.sin((y + phase) / 37) * 9 + math.sin((y + phase * 2) / 13) * 3
end

local function placeRouteHolds(wall: Wall, section: any, sectionIndex: number, startY: number)
	local mix = section.Mix
	if next(mix) == nil then
		return
	end
	local phase = sectionIndex * 50
	local spacing = section.RowSpacing
	local dynoY = section.DynoAt and wall.height * section.DynoAt or nil
	local dy = 2.2
	local lastX = 0
	while dy < wall.height - 2.6 do
		local y = startY + dy
		local cx = lineX(y, phase)
		-- the line always has a hold close to the previous one
		local first = math.clamp(cx + rng:NextNumber(-2.2, 2.2), lastX - 3.4, lastX + 3.4)
		local used = { first }
		local mainType = weightedPick(mix) :: string
		placeHold(wall, mainType, dy, first, { Section = sectionIndex })
		lastX = first
		-- extra options on the same row
		local extras = rng:NextInteger(1, 3)
		for _ = 1, extras do
			local x = cx + rng:NextNumber(-7, 7)
			local clear = true
			for _, ux in used do
				if math.abs(ux - x) < 1.6 then
					clear = false
				end
			end
			if clear and math.abs(x) < wall.width / 2 - 2 then
				table.insert(used, x)
				placeHold(wall, weightedPick(mix) :: string, dy + rng:NextNumber(-0.6, 0.6), x, { Section = sectionIndex })
			end
		end
		-- off-route holds so the wall does not read like a ladder
		if rng:NextNumber() < 0.35 then
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local x = cx + side * rng:NextNumber(10, 18)
			if math.abs(x) < wall.width / 2 - 2 then
				placeHold(wall, weightedPick(mix) :: string, dy + rng:NextNumber(-1, 1), x, { Section = sectionIndex })
			end
		end

		local step = rng:NextNumber(spacing[1], spacing[2])
		if dynoY and dy < dynoY and dy + step >= dynoY then
			-- big jugs on both sides of a gap only a jump can cross
			placeHold(wall, "Jug", dy + 0.3, lastX + 1.2, { Section = sectionIndex })
			dy += 6.8
			placeHold(wall, "Jug", dy, lastX, { Section = sectionIndex, DynoTarget = true })
			dy += step
			dynoY = nil
		else
			dy += step
		end
	end
end

--------------------------------------------------------------------------------
-- Practice crag
--------------------------------------------------------------------------------

type Crag = { wall: Wall, stand: Vector3, bottom: Vector3, lean: number }
local crags: { Crag } = {}

local function buildTutorial(o: Vector3)
	local tut = folders.Tutorial
	local saved = folders.Walls
	folders.Walls = tut
	crags = {}

	-- 1. Boulder: big chalked holds, crash pads below, flat top to mantle onto.
	local bPos = o + Vector3.new(-120, 0, -150)
	local boulder = makeWall("BoulderWall", bPos, 0, 15, 22, Enum.Material.Granite, Color3.fromRGB(128, 121, 112))
	local types = { "Jug", "Jug", "Edge", "Pinch", "Jug", "Pocket", "Crimp", "Sloper", "Edge" }
	for i, t in types do
		local dy = 1.5 + (i - 1) * 1.45
		placeHold(boulder, t, dy, -2.2 + ((i % 2) * 2.6), { Tutorial = true })
		if i % 3 == 0 then
			placeHold(boulder, "Jug", dy, 3.2, { Tutorial = true })
		end
	end
	local bStand = makeLedge(boulder, 8, false)
	placeMantleHolds(boulder, 0, bStand)
	makeCrashPad(bPos + Vector3.new(0, 0, -4), Vector3.new(12, 1, 6))
	makeMarker("Boulder", bPos + Vector3.new(0, 3, -5))
	table.insert(crags, { wall = boulder, stand = bStand, bottom = bPos, lean = 0 })

	-- 2. Crag wall with bolts: rope practice.
	local lPos = o + Vector3.new(-165, 0, -142)
	local lead = makeWall("LeadWall", lPos, 2, 48, 18, Enum.Material.Slate, Color3.fromRGB(98, 96, 96))
	placeBolt(lead, 3.5, 3, "Belay", nil)
	local dy, x = 2, 0
	while dy < 46 do
		placeHold(lead, if rng:NextNumber() < 0.5 then "Jug" else "Edge", dy, x, { Tutorial = true })
		placeHold(lead, "Edge", dy + 0.4, x + rng:NextNumber(2, 3.5) * (if rng:NextNumber() < 0.5 then -1 else 1), { Tutorial = true })
		dy += rng:NextNumber(2.3, 2.9)
		x = math.clamp(x + rng:NextNumber(-2, 2), -5, 5)
	end
	for h = 10, 42, 8 do
		placeBolt(lead, h, 2.5, "Bolt", nil)
	end
	local lStand = makeLedge(lead, 8, false)
	placeMantleHolds(lead, 0, lStand)
	makeCrashPad(lPos + Vector3.new(0, 0, -4), Vector3.new(10, 1, 6))
	makeMarker("LeadWall", lPos + Vector3.new(0, 3, -5))
	table.insert(crags, { wall = lead, stand = lStand, bottom = lPos, lean = 2 })

	-- 3. Frozen waterfall: axes and crampons only.
	local iPos = o + Vector3.new(-210, 0, -146)
	local ice = makeWall("IceWall", iPos, 8, 26, 18, Enum.Material.Glacier, Color3.fromRGB(168, 204, 228), "Ice")
	local iStand = makeLedge(ice, 8, true)
	placeMantleHolds(ice, 0, iStand)
	makeCrashPad(iPos + Vector3.new(0, 0, -4), Vector3.new(10, 1, 6))
	makeMarker("IceWall", iPos + Vector3.new(0, 3, -5))
	table.insert(crags, { wall = ice, stand = iStand, bottom = iPos, lean = 8 })

	folders.Walls = saved
end

--------------------------------------------------------------------------------
-- Terrain
--------------------------------------------------------------------------------

type Seg = { y0: number, y1: number, z0: number, slope: number }

-- The route's face as a function of height, from RouteData alone.
local function routeProfile(o: Vector3): { Seg }
	local segs = {}
	local bottom = o
	local startY = 0
	for _, s in RouteData.Sections do
		local h = s.Top - startY
		local t = math.tan(math.rad(s.Lean))
		table.insert(segs, { y0 = bottom.Y, y1 = bottom.Y + h, z0 = bottom.Z, slope = t })
		bottom = Vector3.new(o.X, bottom.Y + h, bottom.Z + h * t + LEDGE_DEPTH)
		startY = s.Top
	end
	return segs
end

local function profileZ(segs: { Seg }, y: number): number
	for _, s in segs do
		if y <= s.y1 then
			return s.z0 + (math.max(y, s.y0) - s.y0) * s.slope
		end
	end
	local last = segs[#segs]
	return last.z0 + (last.y1 - last.y0) * last.slope
end

local function rockAt(h: number, r: number): Enum.Material
	if h < 120 then
		return if r < 0.6 then Enum.Material.Rock else Enum.Material.Ground
	elseif h < 520 then
		return if r < 0.55 then Enum.Material.Rock else Enum.Material.Slate
	elseif h < 800 then
		return if r < 0.5 then Enum.Material.Basalt else Enum.Material.Slate
	end
	return if r < 0.6 then Enum.Material.Rock else Enum.Material.Basalt
end

-- Rock on both sides of a climbing face, stepping outward as it goes down,
-- with snow lying on the steps above the snowline.
--   faceZ(y): z of the face at height y; inner: half-width of the face;
--   width(h): flank width at height h above the base; depth: how far back.
local function buildFlanks(
	terrain: Terrain,
	x0: number,
	faceZ: (number) -> number,
	baseY: number,
	topY: number,
	inner: number,
	width: (number) -> number,
	depth: (number) -> number,
	snowline: number,
	step: number
)
	local y = baseY - 8
	while y < topY do
		local ya, yb = y, math.min(y + step, topY)
		local zmin = math.huge
		local s = ya
		while s <= yb do
			zmin = math.min(zmin, faceZ(s))
			s += 1
		end
		local h = (ya + yb) / 2 - baseY
		local w = width(h) + rng:NextNumber(-4, 4)
		local wNext = width(h + step)
		local d = depth(h)
		for _, side in { -1, 1 } do
			local prot = rng:NextNumber(2, 9)
			local cx = x0 + side * (inner + w / 2)
			local cz = zmin - prot + d / 2
			terrain:FillBlock(
				CFrame.new(cx, (ya + yb) / 2, cz),
				Vector3.new(w, yb - ya + 0.5, d),
				rockAt(h, rng:NextNumber())
			)
			-- broken edge on the outside of the step
			terrain:FillBall(
				Vector3.new(x0 + side * (inner + w - rng:NextNumber(0, 4)), yb - 2, zmin + rng:NextNumber(0, d * 0.6)),
				rng:NextNumber(5, 10),
				rockAt(h, rng:NextNumber())
			)
			-- snow lying on the step
			if h > snowline and w > wNext + 2 then
				local sw = w - wNext + 2
				terrain:FillBlock(
					CFrame.new(x0 + side * (inner + wNext + sw / 2 - 1), yb + 1.2, cz + rng:NextNumber(-4, 4)),
					Vector3.new(sw, 2.6, d * rng:NextNumber(0.7, 0.95)),
					Enum.Material.Snow
				)
			end
			-- an occasional rib of rock standing out from the face
			if rng:NextNumber() < 0.12 then
				terrain:FillBlock(
					CFrame.new(x0 + side * (inner + rng:NextNumber(4, 10)), (ya + yb) / 2, zmin - prot - 3)
						* CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0),
					Vector3.new(rng:NextNumber(4, 7), yb - ya + 6, 8),
					rockAt(h, rng:NextNumber())
				)
			end
		end
		y = yb
	end
end

-- A jagged peak made of stacked discs that shrink with height.
local function buildPeak(terrain: Terrain, center: Vector3, radius: number, height: number, snowFrom: number)
	local step = 18
	local y = 0
	local drift = Vector3.zero
	while y < height do
		local t = math.min((y + step / 2) / height, 1)
		local r = radius * (1 - t) ^ 0.85
		if r < 6 then
			break
		end
		drift += Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * r * 0.06
		local mat = if t > snowFrom then Enum.Material.Snow
			elseif t > snowFrom - 0.12 and rng:NextNumber() < 0.5 then Enum.Material.Snow
			else (if rng:NextNumber() < 0.6 then Enum.Material.Rock else Enum.Material.Slate)
		terrain:FillCylinder(CFrame.new(center + drift + Vector3.new(0, y + step / 2, 0)), step + 1, r, mat)
		-- dark rock buttresses breaking through the snow
		if t > snowFrom - 0.1 and rng:NextNumber() < 0.6 then
			local a = rng:NextNumber(0, math.pi * 2)
			terrain:FillBall(
				center + drift + Vector3.new(math.cos(a) * r * 0.9, y + step / 2, math.sin(a) * r * 0.9),
				math.max(6, r * 0.18),
				Enum.Material.Rock
			)
		end
		y += step
		if y % 90 == 0 then
			task.wait()
		end
	end
end

function MountainBuilder.buildTerrain(force: boolean?): boolean
	local terrain = workspace.Terrain
	if not force and terrain:GetAttribute("ClimbTerrainVersion") == MountainBuilder.TerrainVersion then
		return false -- already baked into the place
	end
	local started = os.clock()
	terrain:Clear()
	local o = Config.WorldOrigin
	local W = Config.WallWidth
	local trng = Random.new(Config.WorldSeed + 7)
	local saved = rng
	rng = trng

	-- the valley: snow, a moraine where base camp sits, scattered boulders
	terrain:FillBlock(CFrame.new(o + Vector3.new(0, -10, -170)), Vector3.new(1100, 20, 640), Enum.Material.Snow)
	terrain:FillBlock(CFrame.new(o + Vector3.new(-110, -8, -100)), Vector3.new(380, 16.5, 220), Enum.Material.Ground)
	terrain:FillBlock(CFrame.new(o + Vector3.new(-110, -8.2, -70)), Vector3.new(300, 16.6, 90), Enum.Material.Ground)
	for _ = 1, 60 do
		local p = o + Vector3.new(rng:NextNumber(-480, 380), 0, rng:NextNumber(-440, -10))
		local dx = p.X - o.X
		local inCamp = dx > -300 and dx < 80 and p.Z > o.Z - 230
		if not inCamp then
			terrain:FillBall(p, rng:NextNumber(3, 11), if rng:NextNumber() < 0.55 then Enum.Material.Rock else Enum.Material.Snow)
		end
	end
	-- small stones around camp
	for _ = 1, 40 do
		local p = o + Vector3.new(rng:NextNumber(-290, 70), 0, rng:NextNumber(-140, -30))
		if math.abs(p.X - (o.X + 5)) > 55 or math.abs(p.Z - (o.Z - 62)) > 32 then
			terrain:FillBall(p, rng:NextNumber(1.5, 3.5), Enum.Material.Rock)
		end
	end
	-- a glacier tongue coming down from the west
	terrain:FillBlock(
		CFrame.new(o + Vector3.new(-520, 4, 60)) * CFrame.Angles(0, math.rad(25), math.rad(-6)),
		Vector3.new(420, 20, 110),
		Enum.Material.Glacier
	)
	task.wait()

	-- the north face
	local segs = routeProfile(o)
	local top = o.Y + RouteData.Sections[#RouteData.Sections].Top
	buildFlanks(terrain, o.X, function(y)
		return profileZ(segs, y)
	end, o.Y, top - 2, W / 2 + 1, function(h)
		return 26 + (top - o.Y - h) * 0.62
	end, function(h)
		return 60 + (top - o.Y - h) * 0.5
	end, SNOWLINE, 12)
	task.wait()

	-- behind the summit the mountain falls away to the south
	local summitBack = profileZ(segs, top) + LEDGE_DEPTH + 12
	local y = o.Y
	while y < top - 6 do
		local h = top - y
		terrain:FillBlock(
			CFrame.new(o.X, y + 6, summitBack + 4 + h * 0.3),
			Vector3.new(W + 6, 12.5, 8 + h * 0.6),
			if h < 200 then Enum.Material.Snow else Enum.Material.Rock
		)
		y += 12
	end
	-- a cornice of snow on the summit itself
	terrain:FillBlock(CFrame.new(o.X, top - 1, summitBack + 2), Vector3.new(W + 10, 5, 10), Enum.Material.Snow)
	task.wait()

	-- the practice crag
	for _, crag in crags do
		local wall = crag.wall
		local baseY = crag.bottom.Y
		local topY = baseY + wall.height
		local t = math.tan(math.rad(crag.lean))
		buildFlanks(terrain, crag.bottom.X, function(yy)
			return crag.bottom.Z + (math.clamp(yy, baseY, topY) - baseY) * t
		end, baseY, topY - 1, wall.width / 2 + 1, function(h)
			return 5 + (wall.height - h) * 0.28
		end, function(h)
			return 24 + (wall.height - h) * 0.4
		end, 1e9, 6)
		-- a slope down the back of the crag to walk off the top
		local lipBack = crag.stand.Z - 8 * 0.45 + 18
		local height = topY - baseY
		local length = height * 1.7
		terrain:FillWedge(
			CFrame.fromMatrix(
				Vector3.new(crag.bottom.X, baseY + height / 2 - 0.5, lipBack + length / 2 - 0.5),
				Vector3.new(-1, 0, 0),
				Vector3.yAxis
			),
			Vector3.new(wall.width + 6, height, length),
			Enum.Material.Rock
		)
	end
	task.wait()

	-- the range around the valley, fading into the haze
	local peaks = {
		{ Vector3.new(-640, -10, 520), 300, 760, 0.45 },
		{ Vector3.new(560, -10, 420), 260, 640, 0.5 },
		{ Vector3.new(-260, -10, 1100), 380, 1100, 0.4 },
		{ Vector3.new(420, -10, 1050), 320, 900, 0.42 },
		{ Vector3.new(-900, -10, -200), 280, 520, 0.5 },
		{ Vector3.new(860, -10, -300), 300, 600, 0.48 },
		{ Vector3.new(120, -10, -820), 340, 560, 0.5 },
		{ Vector3.new(-520, -10, -760), 300, 480, 0.55 },
	}
	for _, pk in peaks do
		buildPeak(terrain, o + pk[1], pk[2], pk[3], pk[4])
		task.wait()
	end

	rng = saved
	terrain:SetAttribute("ClimbTerrainVersion", MountainBuilder.TerrainVersion)
	print(string.format("[Climb] Terrain built in %.1fs", os.clock() - started))
	return true
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

function MountainBuilder.build()
	rng = Random.new(Config.WorldSeed)
	local old = workspace:FindFirstChild("ClimbWorld")
	if old then
		old:Destroy()
	end
	local world = folder("ClimbWorld", workspace)
	MountainBuilder.World = world
	for _, name in { "Walls", "Holds", "Anchors", "Checkpoints", "Props", "GearRacks", "Markers", "Tutorial", "Placed", "Detail" } do
		folders[name] = folder(name, world)
	end

	local o = Config.WorldOrigin
	local W = Config.WallWidth

	-- Base camp ---------------------------------------------------------------
	local camp = o + Vector3.new(0, 0, -60)
	local ground = part({
		Name = "BaseCampGround",
		Size = Vector3.new(340, 2, 120),
		CFrame = CFrame.new(o + Vector3.new(-110, -1.05, -60)),
		Transparency = 1,
		CanQuery = false,
	})
	ground:SetAttribute("Note", "Invisible floor under the terrain so camp is walkable even before terrain loads")
	ground.Parent = folders.Walls
	makeKitchen(camp + Vector3.new(14, 0, -6))
	makeTent(camp + Vector3.new(26, 0, -14), Color3.fromRGB(196, 104, 40), 0.3)
	makeTent(camp + Vector3.new(36, 0, -2), Color3.fromRGB(200, 168, 60), -0.2)
	makeTent(camp + Vector3.new(30, 0, 12), Color3.fromRGB(150, 60, 44), 0.5)
	stoneRing(camp + Vector3.new(30, 0, -2), 16, 30, 1.6)
	makeGearRacks(camp + Vector3.new(-22, 0, 6))
	makeMarker("GearRack", camp + Vector3.new(-22, 3, 2))
	makeFlagLine(camp + Vector3.new(4, 0, -24), camp + Vector3.new(44, 0, -20))
	makeMemorial(camp + Vector3.new(-40, 0, -22))
	local guide = makeGuide(CFrame.lookAt(camp + Vector3.new(-4, 3, -8), camp + Vector3.new(-4, 3, -30)))
	makeMarker("Guide", guide.Position)
	makeSign(
		CFrame.new(o + Vector3.new(-12, 3.4, -10)) * CFrame.Angles(0, math.rad(180), 0),
		string.format(
			"%s\nNorth Face\nSummit %d m",
			RouteData.MountainName,
			math.floor(Config.BaseElevationMeters + RouteData.Sections[#RouteData.Sections].Top * Config.MetersPerStud)
		)
	)
	makeCheckpoint(0, RouteData.BaseCamp.Name, camp + Vector3.new(0, 3, -16), Vector3.new(120, 12, 60), RouteData.BaseCamp.Thought)

	buildTutorial(o)

	-- The route -----------------------------------------------------------------
	local bottom = o -- face point at the foot of the first wall
	local startY = 0
	for i, section in RouteData.Sections do
		local height = section.Top - startY
		local wall = makeWall(
			"Wall_" .. section.Name,
			bottom,
			section.Lean,
			height,
			W,
			section.Material,
			section.Color,
			section.Surface
		)

		-- belay station at the foot of every pitch (rope starts here)
		placeBolt(wall, 3.5, lineX(startY + 3.5, i * 50) + 2.5, "Belay", i - 1)
		-- holds
		if section.Surface == "Ice" then
			-- only a couple of rock holds to step off the ledge
			placeHold(wall, "Jug", 2, -1, { Section = i })
			placeHold(wall, "Edge", 4.4, 1.5, { Section = i })
		else
			placeRouteHolds(wall, section, i, startY)
		end
		-- bolts
		if section.BoltEvery and section.BoltEvery > 0 then
			local h = 12
			while h < height - 6 do
				placeBolt(wall, h, lineX(startY + h, i * 50) + 2.2, "Bolt", nil)
				h += section.BoltEvery
			end
		end

		local stand, nextBottom = makeLedge(wall, LEDGE_DEPTH, section.Top > SNOWLINE)
		placeMantleHolds(wall, lineX(section.Top, i * 50), stand)
		makeCheckpoint(i, section.Checkpoint, stand, Vector3.new(W, 10, 16), section.Thought)
		if section.Warmth == "Tent" then
			makeTent(stand + Vector3.new(-12, -3, 2), Color3.fromRGB(190, 96, 40))
		elseif section.Warmth == "Cave" then
			local roof = part({
				Name = "IceCaveRoof",
				Size = Vector3.new(18, 2, 14),
				CFrame = CFrame.new(stand + Vector3.new(-10, 6, 1)),
				Material = Enum.Material.Glacier,
				Color = Color3.fromRGB(170, 205, 230),
			})
			roof.Parent = folders.Props
			local lantern = part({
				Name = "Lantern",
				Size = Vector3.new(0.6, 1, 0.6),
				CFrame = CFrame.new(stand + Vector3.new(-10, -2.5, 3)),
				Material = Enum.Material.Neon,
				Color = Color3.fromRGB(255, 190, 110),
			})
			lantern:SetAttribute("WarmthSource", true)
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 180, 110)
			light.Range = 16
			light.Parent = lantern
			lantern.Parent = folders.Props
		end
		if section.Summit then
			-- no flag: a few stones someone else stacked, and a strip of cloth
			for k = 0, 3 do
				local stone = part({
					Name = "Cairn",
					Size = Vector3.new(2.4 - k * 0.45, 0.9, 2 - k * 0.35),
					CFrame = CFrame.new(stand + Vector3.new(-3, -2.6 + k * 0.85, 4)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0),
					Material = Enum.Material.Rock,
					Color = Color3.fromRGB(100, 96, 92),
				})
				stone.Parent = folders.Props
			end
			detail({
				Name = "Cloth",
				Size = Vector3.new(0.2, 1.8, 0.05),
				CFrame = CFrame.new(stand + Vector3.new(-3, 1.2, 4)) * CFrame.Angles(0, 0, 0.4),
				Material = Enum.Material.Fabric,
				Color = Color3.fromRGB(160, 70, 54),
			})
			MountainBuilder.Checkpoints[i].Summit = true
		end

		bottom = nextBottom
		startY = section.Top
		if i % 2 == 0 then
			task.wait()
		end
	end

	makeMarker("RouteStart", o + Vector3.new(0, 3, -6))
	makeSign(
		CFrame.new(o + Vector3.new(8, 3.4, -8)) * CFrame.Angles(0, math.rad(180), 0),
		"North Face\nFirst anchor on the wall"
	)

	MountainBuilder.buildTerrain()

	return world
end

return MountainBuilder
