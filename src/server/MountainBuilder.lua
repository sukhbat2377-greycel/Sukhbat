-- Builds the whole mountain at server start: base camp, the tutorial
-- area, every wall section, holds, bolts, ledges, checkpoints and scenery.
-- Everything goes into workspace.ClimbWorld so it is easy to find and delete.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local HoldTypes = require(Shared.HoldTypes)
local RouteData = require(Shared.RouteData)

local MountainBuilder = {}

-- Filled in by build(): read by the other server services.
MountainBuilder.Checkpoints = {} -- [index] = { Name, Spawn: CFrame, Thought, Height }
MountainBuilder.World = nil :: Folder?
MountainBuilder.Markers = {} -- tutorial marker name -> Vector3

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
}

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

	return {
		face = face,
		u = u,
		n = n,
		X = X,
		part = p,
		height = height,
		width = width,
	}
end

local function placeHold(wall: Wall, typeName: string, dy: number, dx: number, opts: { [string]: any }?): BasePart
	local def = HoldTypes[typeName]
	local size = def.Size
	local out = if def.Shape == Enum.PartType.Ball then size.X * 0.25 else size.Z / 2 - 0.1
	local pos = wall.face(dy, dx) + wall.n * out
	local roll = if typeName == "Pinch" then rng:NextNumber(-0.2, 0.2) else rng:NextNumber(-0.25, 0.25)
	local p = part({
		Name = typeName,
		Shape = def.Shape,
		Size = size,
		CFrame = CFrame.fromMatrix(pos, wall.X, wall.u, -wall.n) * CFrame.Angles(0, 0, roll),
		Material = Enum.Material.Rock,
		Color = (opts and opts.Tutorial) and def.TutorialColor or def.Color,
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
	local bolt = part({
		Name = if kind == "Belay" then "BelayStation" else "Bolt",
		Size = if kind == "Belay" then Vector3.new(1.4, 0.8, 0.5) else Vector3.new(0.45, 0.6, 0.5),
		CFrame = CFrame.fromMatrix(pos, wall.X, wall.u, -wall.n),
		Material = Enum.Material.DiamondPlate,
		Color = if kind == "Belay" then Color3.fromRGB(230, 180, 40) else Color3.fromRGB(190, 190, 195),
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
	return bolt
end

-- Horizontal ledge on top of a wall. Returns the stand position and the
-- point where the next wall starts.
local function makeLedge(wall: Wall, depth: number, color: Color3): (Vector3, Vector3)
	local lip = wall.face(wall.height)
	local ledge = part({
		Name = "Ledge",
		Size = Vector3.new(wall.width, 3, depth + 10),
		CFrame = CFrame.new(lip + Vector3.new(0, -1.5, (depth + 10) / 2)),
		Material = Enum.Material.Slate,
		Color = color,
	})
	ledge.Parent = folders.Walls
	-- thin snow cover on the ledge
	local snow = part({
		Name = "LedgeSnow",
		Size = Vector3.new(wall.width - 2, 0.4, depth - 1),
		CFrame = CFrame.new(lip + Vector3.new(0, 0.2, depth / 2 + 0.5)),
		Material = Enum.Material.Snow,
		Color = Color3.fromRGB(240, 243, 247),
	})
	snow:SetAttribute("Snow", true)
	snow.Parent = folders.Walls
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
-- Little props
--------------------------------------------------------------------------------

local function makeTent(at: Vector3, color: Color3): BasePart
	local model = Instance.new("Model")
	model.Name = "Tent"
	local base = CFrame.new(at)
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
	fire.Size = 1.5
	fire.Heat = 2
	fire.Parent = heat
	heat.Parent = model
	model.Parent = folders.Props
	return heat
end

local function makeCampfire(at: Vector3)
	local pit = part({
		Name = "Campfire",
		Size = Vector3.new(0.6, 3, 3),
		Shape = Enum.PartType.Cylinder,
		CFrame = CFrame.new(at + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Material = Enum.Material.Cobblestone,
		Color = Color3.fromRGB(70, 66, 62),
	})
	pit:SetAttribute("WarmthSource", true)
	local fire = Instance.new("Fire")
	fire.Size = 5
	fire.Heat = 8
	fire.Parent = pit
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = 24
	light.Brightness = 2
	light.Parent = pit
	pit.Parent = folders.Props
end

local function makeCrashPad(at: Vector3, size: Vector3)
	local pad = part({
		Name = "CrashPad",
		Size = size,
		CFrame = CFrame.new(at + Vector3.new(0, size.Y / 2, 0)),
		Material = Enum.Material.Fabric,
		Color = Color3.fromRGB(40, 70, 130),
	})
	pad:SetAttribute("CrashPad", true)
	pad.Parent = folders.Props
end

local function makeSign(at: CFrame, text: string)
	local board = part({
		Name = "Sign",
		Size = Vector3.new(6, 3, 0.3),
		CFrame = at,
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(110, 80, 55),
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(400, 200)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(240, 235, 220)
	label.Font = Enum.Font.GothamMedium
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = text
	label.Parent = gui
	gui.Parent = board
	-- a second gui on the back so it reads from both sides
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
	-- first aid box on every checkpoint
	local kit = part({
		Name = "FirstAidStation",
		Size = Vector3.new(1.6, 1.2, 1),
		CFrame = CFrame.new(standPos + Vector3.new(6, -2.9, 0)),
		Material = Enum.Material.SmoothPlastic,
		Color = Color3.fromRGB(200, 40, 40),
	})
	kit:SetAttribute("FirstAid", true)
	kit.Parent = folders.Props
end

local function makeGuide(at: CFrame)
	local ok, model = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = Color3.fromRGB(196, 150, 110)
		desc.TorsoColor = Color3.fromRGB(140, 50, 40)
		desc.LeftArmColor = desc.HeadColor
		desc.RightArmColor = desc.HeadColor
		desc.LeftLegColor = Color3.fromRGB(50, 50, 60)
		desc.RightLegColor = Color3.fromRGB(50, 50, 60)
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
			hum.DisplayName = "Old guide Dorj"
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		end
		model.Parent = folders.Props
		root = (model :: Model).PrimaryPart or model:FindFirstChild("HumanoidRootPart") :: BasePart
	else
		root = part({
			Name = "Guide Dorj",
			Size = Vector3.new(2, 5, 1),
			CFrame = at,
			Color = Color3.fromRGB(140, 50, 40),
		})
		root.Parent = folders.Props
	end
	root:SetAttribute("Guide", true)
	return root
end

--------------------------------------------------------------------------------
-- Gear racks (prompts are wired up by GearService)
--------------------------------------------------------------------------------

local RACKS = {
	{ Kind = "Chalk", Label = "Chalk bag" },
	{ Kind = "Helmet", Label = "Helmet" },
	{ Kind = "Rope", Label = "Rope, harness, belay device" },
	{ Kind = "Quickdraws", Label = "Quickdraws (carabiners)" },
	{ Kind = "Pitons", Label = "Pitons and hammer" },
	{ Kind = "IceAxes", Label = "Ice axes (pair)" },
	{ Kind = "Crampons", Label = "Crampons" },
	{ Kind = "IceScrews", Label = "Ice screws" },
	{ Kind = "Jacket", Label = "Down jacket" },
	{ Kind = "FirstAid", Label = "First aid kit" },
}

local function makeGearRacks(origin: Vector3)
	local table_ = part({
		Name = "GearTable",
		Size = Vector3.new(#RACKS * 3 + 2, 3, 3),
		CFrame = CFrame.new(origin + Vector3.new(0, 1.5, 0)),
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(120, 90, 60),
	})
	table_.Parent = folders.Props
	for i, rack in RACKS do
		local x = (i - (#RACKS + 1) / 2) * 3
		local item = part({
			Name = "Gear_" .. rack.Kind,
			Size = Vector3.new(1.6, 1.2, 1.6),
			CFrame = CFrame.new(origin + Vector3.new(x, 3.6, 0)),
			Material = Enum.Material.Metal,
			Color = Color3.fromRGB(70 + i * 15, 90, 120),
		})
		item:SetAttribute("GearKind", rack.Kind)
		item:SetAttribute("GearLabel", rack.Label)
		item.Parent = folders.GearRacks
	end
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
-- Tutorial area
--------------------------------------------------------------------------------

local function buildTutorial(o: Vector3)
	local tut = folders.Tutorial
	local saved = folders.Walls
	folders.Walls = tut

	-- 1. Boulder wall: colour-coded holds, crash pads, mantle on top.
	local bPos = o + Vector3.new(-160, 0, -20)
	local boulder = makeWall("BoulderWall", bPos, 0, 15, 22, Enum.Material.Sandstone, Color3.fromRGB(150, 130, 110))
	local types = { "Jug", "Jug", "Edge", "Pinch", "Jug", "Pocket", "Crimp", "Sloper", "Edge" }
	for i, t in types do
		local dy = 1.5 + (i - 1) * 1.45
		placeHold(boulder, t, dy, -2.2 + ((i % 2) * 2.6), { Tutorial = true })
		if i % 3 == 0 then
			placeHold(boulder, "Jug", dy, 3.2, { Tutorial = true })
		end
	end
	local bStand = makeLedge(boulder, 8, Color3.fromRGB(150, 130, 110))
	placeMantleHolds(boulder, 0, bStand)
	makeCrashPad(bPos + Vector3.new(0, 0, -4), Vector3.new(14, 1, 6))
	makeSign(CFrame.new(bPos + Vector3.new(-14, 3, -6)) * CFrame.Angles(0, math.rad(200), 0), "1. BOULDER\nE grab / WASD reach\nR shake out / C chalk")
	makeMarker("Boulder", bPos + Vector3.new(0, 3, -5))

	-- 2. Lead wall: bolts every few metres, rope practice.
	local lPos = o + Vector3.new(-200, 0, -12)
	local lead = makeWall("LeadWall", lPos, 2, 48, 18, Enum.Material.Slate, Color3.fromRGB(105, 105, 110))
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
	local lStand = makeLedge(lead, 8, Color3.fromRGB(105, 105, 110))
	placeMantleHolds(lead, 0, lStand)
	makeCrashPad(lPos + Vector3.new(0, 0, -4), Vector3.new(12, 1, 6))
	makeSign(CFrame.new(lPos + Vector3.new(-11, 3, -6)) * CFrame.Angles(0, math.rad(200), 0), "2. LEAD WALL\nG clip the belay and bolts\nF place a piton")
	makeMarker("LeadWall", lPos + Vector3.new(0, 3, -5))

	-- 3. Ice wall: axes and crampons only.
	local iPos = o + Vector3.new(-240, 0, -16)
	local ice = makeWall("IceWall", iPos, 8, 26, 18, Enum.Material.Glacier, Color3.fromRGB(175, 210, 235), "Ice")
	local iStand = makeLedge(ice, 8, Color3.fromRGB(200, 220, 235))
	placeMantleHolds(ice, 0, iStand)
	makeCrashPad(iPos + Vector3.new(0, 0, -4), Vector3.new(12, 1, 6))
	makeSign(CFrame.new(iPos + Vector3.new(-11, 3, -6)) * CFrame.Angles(0, math.rad(200), 0), "3. ICE\nWith axes, E bites the ice\nanywhere. Crampons save stamina.")
	makeMarker("IceWall", iPos + Vector3.new(0, 3, -5))
	-- a ramp down the back of each practice wall to walk off the top
	for _, stand in { bStand, lStand, iStand } do
		local topY = stand.Y - 3.5
		local lipZ = stand.Z - 8 * 0.45
		local a = Vector3.new(stand.X, topY - 0.5, lipZ + 17)
		local b = Vector3.new(stand.X, o.Y - 0.5, a.Z + (topY - o.Y) * 1.6)
		local ramp = part({
			Name = "WalkOff",
			Size = Vector3.new(5, 1, (b - a).Magnitude + 1),
			CFrame = CFrame.lookAt((a + b) / 2, b),
			Material = Enum.Material.Slate,
			Color = Color3.fromRGB(100, 96, 92),
		})
		ramp.Parent = tut
	end

	folders.Walls = saved
end

--------------------------------------------------------------------------------
-- Scenery
--------------------------------------------------------------------------------

local function buildTerrain(o: Vector3, walls: { Wall })
	local terrain = workspace.Terrain
	-- valley floor
	terrain:FillBlock(CFrame.new(o + Vector3.new(0, -8, -170)), Vector3.new(760, 16, 520), Enum.Material.Snow)
	terrain:FillBlock(CFrame.new(o + Vector3.new(-110, -8, -60)), Vector3.new(340, 16.5, 120), Enum.Material.Ground)
	for i = 1, 26 do
		local p = o + Vector3.new(rng:NextNumber(-320, 320), 0, rng:NextNumber(-380, -40))
		local dx = p.X - o.X
		if p.Z < o.Z - 150 or dx > 150 or dx < -290 then
			terrain:FillBall(p, rng:NextNumber(4, 14), if i % 3 == 0 then Enum.Material.Rock else Enum.Material.Snow)
		end
	end
	-- the mountain mass around the climbing face
	for _, wall in walls do
		local cf = wall.part.CFrame
		local size = wall.part.Size
		local back = size.Z / 2
		for _, side in { -1, 1 } do
			terrain:FillBlock(
				cf * CFrame.new(side * (size.X / 2 + 50), 0, -back + 4 + 40),
				Vector3.new(100, size.Y + 30, 80),
				if wall.part.Material == Enum.Material.Snow then Enum.Material.Snow else Enum.Material.Rock
			)
		end
		terrain:FillBlock(cf * CFrame.new(0, 0, back + 35), Vector3.new(size.X + 200, size.Y + 30, 70), Enum.Material.Rock)
	end
	-- distant peaks
	local peaks = {
		{ Vector3.new(-520, 60, 380), 180 },
		{ Vector3.new(560, 40, 300), 150 },
		{ Vector3.new(-200, 80, 760), 200 },
		{ Vector3.new(380, 40, 820), 170 },
	}
	for _, pk in peaks do
		terrain:FillBall(o + pk[1], pk[2], Enum.Material.Rock)
		terrain:FillBall(o + pk[1] + Vector3.new(0, pk[2] * 0.55, 0), pk[2] * 0.55, Enum.Material.Snow)
	end
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

function MountainBuilder.build()
	local old = workspace:FindFirstChild("ClimbWorld")
	if old then
		old:Destroy()
	end
	local world = folder("ClimbWorld", workspace)
	MountainBuilder.World = world
	for _, name in { "Walls", "Holds", "Anchors", "Checkpoints", "Props", "GearRacks", "Markers", "Tutorial", "Placed" } do
		folders[name] = folder(name, world)
	end

	local o = Config.WorldOrigin
	local W = Config.WallWidth

	-- Base camp ---------------------------------------------------------------
	local camp = o + Vector3.new(0, 0, -60)
	local ground = part({
		Name = "BaseCampGround",
		Size = Vector3.new(340, 2, 120),
		CFrame = CFrame.new(o + Vector3.new(-110, -1, -60)),
		Material = Enum.Material.Ground,
		Color = Color3.fromRGB(110, 100, 88),
	})
	ground.Parent = folders.Walls
	makeCampfire(camp + Vector3.new(14, 0, -6))
	makeTent(camp + Vector3.new(26, 0, -14), Color3.fromRGB(200, 90, 40))
	makeTent(camp + Vector3.new(34, 0, -4), Color3.fromRGB(60, 110, 170))
	makeGearRacks(camp + Vector3.new(-22, 0, 6))
	makeMarker("GearRack", camp + Vector3.new(-22, 3, 2))
	local guide = makeGuide(CFrame.lookAt(camp + Vector3.new(-4, 3, -8), camp + Vector3.new(-4, 3, -30)))
	makeMarker("Guide", guide.Position)
	makeSign(CFrame.new(o + Vector3.new(-12, 3, -10)) * CFrame.Angles(0, math.rad(180), 0), RouteData.MountainName .. "\nNorth Face\n1120 m of wall")
	makeCheckpoint(0, RouteData.BaseCamp.Name, camp + Vector3.new(0, 3, -16), Vector3.new(120, 12, 60), RouteData.BaseCamp.Thought)

	buildTutorial(o)

	-- The route -----------------------------------------------------------------
	local walls: { Wall } = {}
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
		table.insert(walls, wall)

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

		local stand, nextBottom = makeLedge(wall, 16, section.Color:Lerp(Color3.fromRGB(90, 88, 86), 0.5))
		placeMantleHolds(wall, lineX(section.Top, i * 50), stand)
		makeCheckpoint(i, section.Checkpoint, stand, Vector3.new(W, 10, 16), section.Thought)
		if section.Warmth == "Tent" then
			makeTent(stand + Vector3.new(-12, -3, 2), Color3.fromRGB(190, 70, 40))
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
			local pole = part({
				Name = "SummitPole",
				Size = Vector3.new(0.4, 9, 0.4),
				CFrame = CFrame.new(stand + Vector3.new(0, 1.5, 2)),
				Material = Enum.Material.Metal,
				Color = Color3.fromRGB(200, 200, 200),
			})
			pole.Parent = folders.Props
			local flag = part({
				Name = "SummitFlag",
				Size = Vector3.new(3.5, 2.2, 0.1),
				CFrame = CFrame.new(stand + Vector3.new(1.9, 4.8, 2)),
				Material = Enum.Material.Fabric,
				Color = Color3.fromRGB(200, 40, 40),
			})
			flag.Parent = folders.Props
			-- cairn
			for k = 0, 3 do
				local stone = part({
					Name = "Cairn",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * (2.2 - k * 0.45),
					CFrame = CFrame.new(stand + Vector3.new(-5, -2.6 + k * 1.2, 3)),
					Material = Enum.Material.Rock,
					Color = Color3.fromRGB(110, 105, 100),
				})
				stone.Parent = folders.Props
			end
			MountainBuilder.Checkpoints[i].Summit = true
		end

		bottom = nextBottom
		startY = section.Top
	end

	makeMarker("RouteStart", o + Vector3.new(0, 3, -6))
	makeSign(CFrame.new(o + Vector3.new(8, 3, -8)) * CFrame.Angles(0, math.rad(180), 0), "ROUTE START\nThe Apron\nFirst belay on the wall")

	buildTerrain(o, walls)

	return world
end

return MountainBuilder
