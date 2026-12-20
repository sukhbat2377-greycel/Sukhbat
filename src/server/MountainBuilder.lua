-- Builds the Kharaan Spire: a walkable 8,000 m mountain made of terrain,
-- with Base Camp, an icefall with ladders over the crevasses, a glacier
-- basin, a steep ice face with fixed ropes, a rock band, a high col, a
-- snow slope, and a corniced summit ridge with one vertical step.
--
-- The terrain is a height field carved around the route in Route.lua.
-- It is slow to build (about a minute), so it is baked into the place once
-- in Studio: the Terrain keeps an attribute with the layout version, and
-- the server only rebuilds it when the version changes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Route = require(Shared.Route)
local Assets = require(script.Parent.Assets)

local MountainBuilder = {}

-- Bump this when the terrain layout changes so old baked terrain is rebuilt.
MountainBuilder.TerrainVersion = 5

-- Filled in by build(): read by the other server services.
MountainBuilder.World = nil :: Folder?
MountainBuilder.Camps = {} :: { [string]: { Name: string, Center: Vector3, Radius: number, Spawn: CFrame, Base: boolean? } }
MountainBuilder.Spawn = CFrame.new()
MountainBuilder.Prompts = {} :: { [string]: BasePart }
MountainBuilder.Summit = nil :: BasePart?
MountainBuilder.Markers = {} :: { [string]: Vector3 }

local rng = Random.new(Config.WorldSeed)
local folders: { [string]: Folder } = {}
local O = Config.WorldOrigin
local MAT = Enum.Material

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
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	return p
end

-- Decoration only: never collides, never found by raycasts or overlaps.
local function detail(props: { [string]: any }): BasePart
	local p = part(props)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = props.Parent or folders.Detail
	return p
end

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Fractal noise, roughly -1..1.
local function fbm(x: number, y: number, z: number, octaves: number): number
	local sum, amp, freq, norm = 0, 1, 1, 0
	for _ = 1, octaves do
		sum += math.noise(x * freq, y * freq, z * freq) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.03
	end
	return sum / norm
end

--------------------------------------------------------------------------------
-- The height field
--------------------------------------------------------------------------------

local X0, X1 = -1100, 1100
local Z0, Z1 = -700, 4000
local FACE_Z0, FACE_Z1 = 1630, 2000

-- Height of the ground (local studs) at local x, z, given the route there.
local function heightWith(lx: number, lz: number, p: Route.Point): number
	local adx = math.abs(lx - p.x)
	local y = p.y
	-- Camp 3 is a ledge cut into the face, not a terrace across all of it
	if lz > 1800 and lz < 1915 then
		local fy = 566 + (lz - FACE_Z0) * (978 - 566) / (FACE_Z1 - FACE_Z0)
		y += (fy - y) * smooth(55, 110, adx)
	end
	-- a serac wall across the icefall: 22 studs of vertical ice
	if lz >= 700 and lz < 800 and adx < p.w / 2 + 40 then
		y += 22 * (1 - smooth(712, 800, lz)) * (1 - smooth(p.w / 2, p.w / 2 + 40, adx))
	end
	local half = p.w / 2
	local rise, drop = 0, 0
	if adx > half then
		local t = smooth(0, 1, (adx - half) / 420)
		local ridged = 1 - math.abs(math.noise(lx / 160, lz / 160, 3.7))
		rise = p.wall * t * (0.82 + 0.3 * ridged)
		drop = 520 * smooth(0, 1, (adx - half) / 190) ^ 0.85
	end
	local h = (y + rise) * (1 - p.ridge) + (y - drop) * p.ridge
	local calm = smooth(10, 40, adx)
	local amp = 2.4 + 0.07 * rise + 0.03 * drop
	h += fbm(lx / 90, lz / 90, 1.7, 4) * amp * (0.3 + 0.7 * calm)
	h += fbm(lx / 24, lz / 24, 5.3, 2) * 1.4 * calm
	-- the massif ends; beyond is the valley floor
	local edge = smooth(880, 1090, math.abs(lx))
	edge = math.max(edge, smooth(Z0 + 160, Z0, lz), smooth(Z1 - 160, Z1, lz))
	return h + (-70 - h) * edge
end

function MountainBuilder.heightAt(lx: number, lz: number): number
	return heightWith(lx, lz, Route.at(lz))
end

-- World-space ground point: raycast the real terrain, or the formula.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }

function MountainBuilder.ground(lx: number, lz: number): (Vector3, Vector3, Enum.Material?)
	local top = O + Vector3.new(lx, 1700, lz)
	local hit = workspace:Raycast(top, Vector3.new(0, -2000, 0), groundParams)
	if hit then
		return hit.Position, hit.Normal, hit.Material
	end
	return O + Vector3.new(lx, MountainBuilder.heightAt(lx, lz), lz), Vector3.yAxis, nil
end

local function routeCentre(lz: number): number
	return Route.at(lz).x
end

-- Surface material at a column. slope in degrees.
local function surfaceMaterial(lx: number, lz: number, h: number, slope: number, p: Route.Point): Enum.Material
	local adx = math.abs(lx - p.x)
	local n = math.noise(lx / 40, lz / 40, 9.1)
	if slope > 58 + n * 6 then
		local band = math.floor((h + n * 20) / 14) % 4
		return if band == 0 then MAT.Slate elseif band == 2 then MAT.Basalt else MAT.Rock
	end
	-- the moraine around Base Camp: grey rubble on dirty ice
	if lz < 340 and h < 70 and adx < p.w / 2 + 60 then
		if lz > 240 and n > 0.15 then
			return MAT.Glacier
		end
		return if n < -0.25 then MAT.Rock else MAT.Ground
	end
	-- the icefall: broken blue ice with old snow in the hollows
	if lz >= 340 and lz <= 905 and adx < p.w / 2 + 50 then
		return if slope < 14 and n > 0.1 then MAT.Snow else MAT.Glacier
	end
	-- the face: hard blue ice, and a band of yellow rock across it
	if lz >= FACE_Z0 - 10 and lz <= FACE_Z1 + 20 and adx < 330 then
		if h > 905 + n * 8 and h < 984 then
			return MAT.Sandstone
		end
		if slope > 30 and not (lz > 1835 and lz < 1885 and adx < 70) then
			return MAT.Glacier
		end
		return MAT.Snow
	end
	if slope > 44 + n * 5 then
		if h > 650 and n > 0.2 then
			return MAT.Glacier
		end
		return if n < -0.3 then MAT.Slate else MAT.Rock
	end
	if h < 40 then
		return if n > 0.3 then MAT.Snow else MAT.Ground
	end
	return MAT.Snow
end

local VOX = 4
local CHUNK = 16

local function buildHeightfield(terrain: Terrain)
	local nx = (X1 - X0) / VOX
	local nz = (Z1 - Z0) / VOX
	-- the route at every row, computed once
	local rows = table.create(nz + 2)
	for k = 0, nz + 1 do
		rows[k] = Route.at(Z0 + (k - 0.5) * VOX)
	end
	local function H(i: number, k: number): number
		local kk = math.clamp(k, 0, nz + 1)
		return heightWith(X0 + (i - 0.5) * VOX, Z0 + (kk - 0.5) * VOX, rows[kk])
	end
	local done = 0
	for ka = 1, nz, CHUNK do
		local kb = math.min(ka + CHUNK - 1, nz)
		for ia = 1, nx, CHUNK do
			local ib = math.min(ia + CHUNK - 1, nx)
			-- heights with a one-column border
			local hs = {}
			for i = ia - 1, ib + 1 do
				local col = {}
				for k = ka - 1, kb + 1 do
					col[k] = H(i, k)
				end
				hs[i] = col
			end
			local minB, maxH = math.huge, -math.huge
			local bottoms = {}
			for i = ia, ib do
				local bc = {}
				for k = ka, kb do
					local h = hs[i][k]
					local low = math.min(hs[i - 1][k], hs[i + 1][k], hs[i][k - 1], hs[i][k + 1])
					local b = math.min(low - 6, h - 12)
					bc[k] = b
					minB = math.min(minB, b)
					maxH = math.max(maxH, h)
				end
				bottoms[i] = bc
			end
			local ya = math.floor((O.Y + minB) / VOX) * VOX
			local yb = math.ceil((O.Y + maxH) / VOX) * VOX + VOX
			local ny = (yb - ya) / VOX
			local mats, occs = table.create(ib - ia + 1), table.create(ib - ia + 1)
			for i = ia, ib do
				local lx = X0 + (i - 0.5) * VOX
				local mi, oi = table.create(ny), table.create(ny)
				for j = 1, ny do
					mi[j] = table.create(kb - ka + 1, MAT.Air)
					oi[j] = table.create(kb - ka + 1, 0)
				end
				for k = ka, kb do
					local lz = Z0 + (k - 0.5) * VOX
					local h = hs[i][k]
					local b = bottoms[i][k]
					local sx = (hs[i + 1][k] - hs[i - 1][k]) / (2 * VOX)
					local sz = (hs[i][k + 1] - hs[i][k - 1]) / (2 * VOX)
					local slope = math.deg(math.atan(math.sqrt(sx * sx + sz * sz)))
					local top = surfaceMaterial(lx, lz, h, slope, rows[k])
					local deep = if top == MAT.Snow or top == MAT.Glacier or top == MAT.Ground then MAT.Rock else top
					local kk = k - ka + 1
					for j = 1, ny do
						local y0 = ya + (j - 1) * VOX - O.Y
						if y0 + VOX > b and y0 < h then
							oi[j][kk] = math.clamp((h - y0) / VOX, 0, 1)
							mi[j][kk] = if h - y0 < 9 then top else deep
						end
					end
				end
				mats[i - ia + 1], occs[i - ia + 1] = mi, oi
			end
			local region = Region3.new(
				Vector3.new(O.X + X0 + (ia - 1) * VOX, ya, O.Z + Z0 + (ka - 1) * VOX),
				Vector3.new(O.X + X0 + ib * VOX, yb, O.Z + Z0 + kb * VOX)
			)
			terrain:WriteVoxels(region, VOX, mats, occs)
			done += 1
			if done % 4 == 0 then
				task.wait()
			end
		end
	end
end

-- A distant peak as a height field: columns of terrain whose tops follow
-- a ridged cone. Only an outer shell is filled.
local function buildPeak(terrain: Terrain, center: Vector3, radius: number, height: number, seed: number)
	local step = 8
	local n = math.ceil(radius / step)
	local Hs = {}
	local function key(i: number, k: number): number
		return (i + n + 1) * 10000 + (k + n + 1)
	end
	for i = -n, n do
		for k = -n, n do
			local x, z = i * step, k * step
			local r = math.sqrt(x * x + z * z) / radius
			if r < 1 then
				local a = math.atan2(z, x)
				local ridge = 1 - math.abs(math.noise(math.cos(a) * 2.2, math.sin(a) * 2.2, seed))
				local rough = fbm(x / 120, z / 120, seed + 0.5, 4)
				local shape = (1 - r) ^ 1.35 * (0.62 + 0.38 * ridge ^ 2) + rough * 0.08 * (1 - r)
				Hs[key(i, k)] = math.max(0, shape) * height
			end
		end
		if i % 20 == 0 then
			task.wait()
		end
	end
	for i = -n, n do
		for k = -n, n do
			local h = Hs[key(i, k)]
			if h and h > 4 then
				local low = h
				for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					low = math.min(low, Hs[key(i + d[1], k + d[2])] or 0)
				end
				local bottom = math.min(low - 10, h - 24)
				local steep = (h - low) / step
				local mat = if h > height * 0.42 and steep < 1.4 then MAT.Snow
					elseif steep < 0.5 then MAT.Snow
					else MAT.Rock
				local p = center + Vector3.new(i * step, (h + bottom) / 2, k * step)
				terrain:FillBlock(CFrame.new(p), Vector3.new(step, h - bottom, step), mat)
			end
		end
		if i % 12 == 0 then
			task.wait()
		end
	end
end

-- Crevasses cut across the trail. Each is lined with blue ice and has a
-- floor 80 studs down. The builder lays a ladder over every one of them.
local CREVASSES = {
	{ z = 430, gap = 11, yaw = 0.12 },
	{ z = 530, gap = 13, yaw = -0.2 },
	{ z = 615, gap = 10, yaw = 0.25 },
	{ z = 845, gap = 12, yaw = -0.1 },
	{ z = 1110, gap = 12, yaw = 0.18 },
	{ z = 1230, gap = 14, yaw = -0.15 },
	{ z = 1430, gap = 11, yaw = 0.1 },
}
MountainBuilder.Crevasses = CREVASSES

local function crevasseFrame(c: any): (CFrame, number)
	local p = Route.at(c.z)
	local h = MountainBuilder.heightAt(p.x, c.z)
	return CFrame.new(O + Vector3.new(p.x, h, c.z)) * CFrame.Angles(0, c.yaw, 0), p.w + 70
end

local function cutCrevasses(terrain: Terrain)
	for _, c in CREVASSES do
		local cf, len = crevasseFrame(c)
		local depth = 80
		terrain:FillBlock(cf * CFrame.new(0, -depth / 2 + 6, 0), Vector3.new(len, depth + 12, c.gap), MAT.Air)
		for _, side in { -1, 1 } do
			terrain:FillBlock(cf * CFrame.new(0, -depth / 2 - 2, side * (c.gap / 2 + 2)), Vector3.new(len, depth, 4), MAT.Glacier)
		end
		terrain:FillBlock(cf * CFrame.new(0, -depth - 2, 0), Vector3.new(len, 4, c.gap + 8), MAT.Glacier)
		task.wait()
	end
	-- the bergschrund: the gap where the glacier pulls away from the face
	local bz = 1622
	local p = Route.at(bz)
	local h = MountainBuilder.heightAt(p.x, bz)
	local cf = CFrame.new(O + Vector3.new(p.x, h, bz))
	terrain:FillBlock(cf * CFrame.new(0, -30, 0), Vector3.new(560, 70, 9), MAT.Air)
	terrain:FillBlock(cf * CFrame.new(0, -62, 0), Vector3.new(560, 4, 12), MAT.Glacier)
	terrain:FillBlock(cf * CFrame.new(0, -32, -6.5), Vector3.new(560, 60, 4), MAT.Glacier)
end

-- Seracs: towers of ice in the icefall, off the trail.
local function buildSeracs(terrain: Terrain)
	local r = Random.new(Config.WorldSeed + 7)
	for _ = 1, 170 do
		local lz = r:NextNumber(370, 890)
		local p = Route.at(lz)
		local side = if r:NextNumber() < 0.5 then -1 else 1
		local lx = p.x + side * r:NextNumber(24, p.w / 2 + 30)
		local h = MountainBuilder.heightAt(lx, lz)
		local size = Vector3.new(r:NextNumber(10, 34), r:NextNumber(14, 46), r:NextNumber(10, 30))
		local cf = CFrame.new(O + Vector3.new(lx, h + size.Y * 0.28, lz))
			* CFrame.Angles(r:NextNumber(-0.25, 0.25), r:NextNumber(0, math.pi), r:NextNumber(-0.25, 0.25))
		terrain:FillBlock(cf, size, MAT.Glacier)
		if r:NextNumber() < 0.5 then
			terrain:FillBlock(cf * CFrame.new(0, size.Y / 2, 0), Vector3.new(size.X * 0.9, 3, size.Z * 0.9), MAT.Snow)
		end
	end
	for _ = 1, 40 do
		local lz = r:NextNumber(1000, 1600)
		local p = Route.at(lz)
		local side = if r:NextNumber() < 0.5 then -1 else 1
		local lx = p.x + side * r:NextNumber(p.w / 2 - 10, p.w / 2 + 50)
		local h = MountainBuilder.heightAt(lx, lz)
		local size = Vector3.new(r:NextNumber(12, 30), r:NextNumber(10, 28), r:NextNumber(12, 30))
		terrain:FillBlock(
			CFrame.new(O + Vector3.new(lx, h + size.Y * 0.2, lz)) * CFrame.Angles(0, r:NextNumber(0, 3), r:NextNumber(-0.2, 0.2)),
			size,
			MAT.Glacier
		)
	end
	task.wait()
end

-- Cornices: snow overhanging the right side of the summit ridge.
local function buildCornices(terrain: Terrain)
	for lz = 2900, 3175, 9 do
		if lz < 3084 or lz > 3102 then
			local p = Route.at(lz)
			local h = MountainBuilder.heightAt(p.x, lz)
			terrain:FillBlock(
				CFrame.new(O + Vector3.new(p.x + 7, h - 1.5, lz)) * CFrame.Angles(0, 0, math.rad(-12)),
				Vector3.new(9, 5, 10),
				MAT.Snow
			)
		end
	end
	local sp = Route.at(3190)
	local sh = MountainBuilder.heightAt(sp.x, 3190)
	terrain:FillBall(O + Vector3.new(sp.x, sh - 6, 3190), 10, MAT.Snow)
end

local function setColors(terrain: Terrain)
	terrain:SetMaterialColor(MAT.Snow, Color3.fromRGB(236, 240, 246))
	terrain:SetMaterialColor(MAT.Glacier, Color3.fromRGB(150, 190, 214))
	terrain:SetMaterialColor(MAT.Rock, Color3.fromRGB(102, 99, 96))
	terrain:SetMaterialColor(MAT.Basalt, Color3.fromRGB(62, 62, 66))
	terrain:SetMaterialColor(MAT.Slate, Color3.fromRGB(86, 88, 92))
	terrain:SetMaterialColor(MAT.Ground, Color3.fromRGB(112, 106, 98))
	terrain:SetMaterialColor(MAT.Sandstone, Color3.fromRGB(170, 140, 96))
end

function MountainBuilder.buildTerrain(force: boolean?): boolean
	local terrain = workspace.Terrain
	if not force and terrain:GetAttribute("ClimbTerrainVersion") == MountainBuilder.TerrainVersion then
		setColors(terrain)
		return false -- already baked into the place
	end
	local started = os.clock()
	terrain:Clear()
	setColors(terrain)
	-- the valley floor all around the massif
	terrain:FillBlock(CFrame.new(O + Vector3.new(0, -82, 1650)), Vector3.new(4400, 24, 7600), MAT.Snow)
	buildHeightfield(terrain)
	print(string.format("[Climb] Height field %.1fs", os.clock() - started))
	buildSeracs(terrain)
	cutCrevasses(terrain)
	buildCornices(terrain)
	local peaks = {
		{ Vector3.new(-1650, -70, 200), 520, 900 },
		{ Vector3.new(1650, -70, -100), 480, 820 },
		{ Vector3.new(-1700, -70, 1500), 560, 1250 },
		{ Vector3.new(1700, -70, 1600), 560, 1350 },
		{ Vector3.new(-1600, -70, 2900), 520, 1100 },
		{ Vector3.new(1650, -70, 3100), 520, 1150 },
		{ Vector3.new(-900, -70, -1300), 460, 700 },
		{ Vector3.new(800, -70, -1250), 480, 760 },
		{ Vector3.new(200, -70, 4600), 600, 1000 },
	}
	for i, pk in peaks do
		buildPeak(terrain, O + pk[1], pk[2], pk[3], i * 3.1)
	end
	terrain:SetAttribute("ClimbTerrainVersion", MountainBuilder.TerrainVersion)
	print(string.format("[Climb] Terrain built in %.1fs", os.clock() - started))
	return true
end

--------------------------------------------------------------------------------
-- Props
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
			Material = MAT.Rock,
			Color = Color3.fromRGB(100 + rng:NextInteger(-12, 12), 96, 90),
		})
	end
end

-- Plain-part tent, used when the place has no tent model.
local function buildTentParts(model: Model, base: CFrame, color: Color3, s: number)
	local left = Instance.new("WedgePart")
	left.Anchored = true
	left.Size = Vector3.new(6, 4, 3) * s
	left.CFrame = base * CFrame.new(0, 2 * s, -1.5 * s) * CFrame.Angles(0, math.pi, 0)
	left.Color = color
	left.Material = MAT.Fabric
	left.Parent = model
	local right = left:Clone()
	right.CFrame = base * CFrame.new(0, 2 * s, 1.5 * s)
	right.Parent = model
end

function MountainBuilder.makeTentModel(base: CFrame, color: Color3, scale: number?): Model
	local s = scale or 1
	local model = Instance.new("Model")
	model.Name = "Tent"
	local real = Assets.fit("Tent", base * CFrame.new(0, 2.5 * s, 0), Vector3.new(9, 5, 8) * s, true)
	if real then
		real.Parent = model
	else
		buildTentParts(model, base, color, s)
	end
	-- something solid to bump into and to hang prompts on
	local body = part({
		Name = "TentBody",
		Size = Vector3.new(7, 4, 6) * s,
		CFrame = base * CFrame.new(0, 2 * s, 0),
		Transparency = 1,
	})
	body.Parent = model
	model.PrimaryPart = body
	return model
end

local function makeTent(at: Vector3, color: Color3, facing: number?, scale: number?): Model
	local model = MountainBuilder.makeTentModel(CFrame.new(at) * CFrame.Angles(0, facing or 0, 0), color, scale)
	model.Parent = folders.Props
	return model
end

-- Base camp kitchen: a stove behind a low stone windbreak.
local function makeKitchen(at: Vector3)
	stoneRing(at, 5, 14, 2.2)
	local stove = part({
		Name = "Kitchen",
		Size = Vector3.new(1.4, 1, 1.4),
		CFrame = CFrame.new(at + Vector3.new(0, 0.5, 0)),
		Material = MAT.Metal,
		Color = Color3.fromRGB(70, 70, 72),
	})
	stove:SetAttribute("WarmthSource", true)
	local stoveLook = Assets.fit("Stove", stove.CFrame, Vector3.new(1.8, 1.8, 1.8), true)
	if stoveLook then
		stove.Transparency = 1
		stoveLook.Parent = folders.Props
	end
	local fire = Instance.new("Fire")
	fire.Size = if stoveLook then 1.4 else 2.5
	fire.Heat = 4
	fire.Parent = stove
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = 22
	light.Brightness = 1.8
	light.Parent = stove
	stove.Parent = folders.Props
end

local function makeSign(at: CFrame, text: string)
	local board = part({
		Name = "Sign",
		Size = Vector3.new(5, 2.4, 0.3),
		CFrame = at,
		Material = MAT.WoodPlanks,
		Color = Color3.fromRGB(92, 74, 58),
	})
	local post = part({
		Name = "SignPost",
		Size = Vector3.new(0.4, 4, 0.4),
		CFrame = at * CFrame.new(0, -1.6, 0.25),
		Material = MAT.Wood,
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

local function makeGuide(at: CFrame): BasePart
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
		local head = model:FindFirstChild("Head") :: BasePart?
		if head then
			local hat = part({
				Name = "Hat",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1.3, 1.3, 1.3),
				CFrame = head.CFrame * CFrame.new(0, 0.42, 0),
				Material = MAT.Fabric,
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

local FLAG_COLORS = {
	Color3.fromRGB(60, 90, 160), -- blue: sky
	Color3.fromRGB(226, 222, 212), -- white: air
	Color3.fromRGB(170, 52, 44), -- red: fire
	Color3.fromRGB(60, 120, 76), -- green: water
	Color3.fromRGB(214, 176, 60), -- yellow: earth
}

-- A line of small faded prayer flags between two points.
local function makeFlagLine(a: Vector3, b: Vector3, poles: boolean?)
	if poles ~= false then
		for _, p in { a, b } do
			detail({
				Name = "FlagPole",
				Size = Vector3.new(0.3, 8, 0.3),
				CFrame = CFrame.new(p + Vector3.new(0, 4, 0)),
				Material = MAT.Wood,
				Color = Color3.fromRGB(86, 70, 54),
			})
		end
		a += Vector3.new(0, 7.6, 0)
		b += Vector3.new(0, 7.6, 0)
	end
	local count = math.floor((b - a).Magnitude / 1.6)
	for i = 1, count do
		local t = i / (count + 1)
		local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * (b - a).Magnitude * 0.06, 0)
		local f = detail({
			Name = "Flag",
			Size = Vector3.new(0.9, 1.1, 0.05),
			CFrame = CFrame.lookAt(p, p + (b - a):Cross(Vector3.yAxis)) * CFrame.new(0, -0.55, 0),
			Material = MAT.Fabric,
			Color = FLAG_COLORS[(i - 1) % #FLAG_COLORS + 1],
		})
		f.Transparency = 0.1
	end
end

-- Stones for the ones who did not come back.
local function makeMemorial(at: Vector3, text: string)
	for k = 0, 4 do
		detail({
			Name = "Cairn",
			Size = Vector3.new(2.6 - k * 0.45, 0.9, 2.2 - k * 0.35),
			CFrame = CFrame.new(at + Vector3.new(rng:NextNumber(-0.15, 0.15), 0.45 + k * 0.85, 0))
				* CFrame.Angles(0, rng:NextNumber(0, 6.28), 0),
			Material = MAT.Rock,
			Color = Color3.fromRGB(104, 100, 96),
		})
	end
	makeSign(CFrame.new(at + Vector3.new(0, 1.4, -1.8)) * CFrame.Angles(math.rad(-12), math.pi, 0), text)
end

-- Bamboo wands with a scrap of flag mark the trail on the glaciers.
local function makeWand(at: Vector3)
	local base = CFrame.new(at) * CFrame.Angles(rng:NextNumber(-0.12, 0.12), 0, rng:NextNumber(-0.12, 0.12))
	detail({
		Name = "Wand",
		Size = Vector3.new(0.18, 5, 0.18),
		CFrame = base * CFrame.new(0, 2.3, 0),
		Material = MAT.Wood,
		Color = Color3.fromRGB(170, 150, 96),
	})
	detail({
		Name = "WandFlag",
		Size = Vector3.new(0.05, 0.6, 0.9),
		CFrame = base * CFrame.new(0, 4.4, 0.45),
		Material = MAT.Fabric,
		Color = if rng:NextNumber() < 0.6 then Color3.fromRGB(200, 70, 40) else Color3.fromRGB(60, 90, 160),
	})
end

-- An empty oxygen bottle, left behind.
local function makeOldBottle(at: Vector3)
	detail({
		Name = "OldO2Bottle",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.9, 0.45, 0.45),
		CFrame = CFrame.new(at + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0),
		Material = MAT.Metal,
		Color = if rng:NextNumber() < 0.5 then Color3.fromRGB(190, 160, 60) else Color3.fromRGB(150, 60, 50),
	})
end

--------------------------------------------------------------------------------
-- Fixed ropes and ladders
--------------------------------------------------------------------------------

local ROPE_COLORS = {
	Color3.fromRGB(190, 50, 40),
	Color3.fromRGB(40, 90, 170),
	Color3.fromRGB(220, 170, 40),
}

function MountainBuilder.anchorLook(at: Vector3, material: Enum.Material?, parent: Instance)
	if material == MAT.Snow then
		detail({
			Name = "Picket",
			Size = Vector3.new(0.25, 2.2, 0.45),
			CFrame = CFrame.new(at - Vector3.new(0, 0.9, 0)) * CFrame.Angles(0.35, 0, 0),
			Material = MAT.Metal,
			Color = Color3.fromRGB(196, 198, 204),
			Parent = parent,
		})
	elseif material == MAT.Glacier or material == MAT.Ice then
		detail({
			Name = "IceScrew",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.9, 0.22, 0.22),
			CFrame = CFrame.new(at - Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(70)),
			Material = MAT.Metal,
			Color = Color3.fromRGB(200, 200, 206),
			Parent = parent,
		})
	else
		detail({
			Name = "Piton",
			Size = Vector3.new(0.12, 0.5, 0.9),
			CFrame = CFrame.new(at - Vector3.new(0, 0.3, 0)),
			Material = MAT.Metal,
			Color = Color3.fromRGB(120, 120, 124),
			Parent = parent,
		})
	end
end

local function ropeLine(a: Vector3, b: Vector3, color: Color3, parent: Instance)
	detail({
		Name = "Line",
		Size = Vector3.new(0.16, 0.16, (b - a).Magnitude),
		CFrame = CFrame.lookAt((a + b) / 2, b),
		Material = MAT.Fabric,
		Color = color,
		Parent = parent,
	})
end
MountainBuilder.ropeLine = ropeLine

function MountainBuilder.addAnchor(model: Model, p: Vector3, material: Enum.Material?)
	local i = (model:GetAttribute("Count") or 0) + 1
	local a = part({
		Name = "A" .. i,
		Size = Vector3.new(0.35, 0.35, 0.35),
		CFrame = CFrame.new(p),
		Material = MAT.Metal,
		Color = Color3.fromRGB(150, 150, 156),
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	a:SetAttribute("Index", i)
	a.Parent = model
	MountainBuilder.anchorLook(p, material, model)
	local prev = model:FindFirstChild("A" .. (i - 1)) :: BasePart?
	if prev then
		ropeLine(prev.Position, p, model:GetAttribute("Color") or ROPE_COLORS[1], model)
	end
	model:SetAttribute("Count", i)
	return a
end

-- A fixed line through world points. Clients read the anchors in order.
function MountainBuilder.makeRope(name: string, points: { Vector3 }, color: Color3, parent: Instance?, mats: { Enum.Material? }?): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("FixedRope", true)
	model:SetAttribute("Color", color)
	model:SetAttribute("Count", 0)
	for i, p in points do
		MountainBuilder.addAnchor(model, p, if mats then mats[i] else nil)
	end
	model.Parent = parent or folders.FixedRopes
	return model
end

-- A rope following the route between two points along the line.
local function routeRope(name: string, z0: number, z1: number, step: number, zig: number, xoff: number?)
	local pts, mats = {}, {}
	local n = math.max(1, math.floor((z1 - z0) / step + 0.5))
	-- stations along the route; never inside a crevasse, and one on each lip
	-- where the line crosses one, so it runs over the ladder
	local zs = {}
	local function inGap(lz: number): boolean
		for _, c in CREVASSES do
			if math.abs(lz - c.z) < c.gap / 2 + 4 then
				return true
			end
		end
		return false
	end
	for i = 0, n do
		local lz = z0 + (z1 - z0) * i / n
		if not inGap(lz) or i == 0 or i == n then
			table.insert(zs, lz)
		end
	end
	for _, c in CREVASSES do
		if c.z > z0 and c.z < z1 then
			table.insert(zs, c.z - c.gap / 2 - 4)
			table.insert(zs, c.z + c.gap / 2 + 4)
		end
	end
	table.sort(zs)
	for i, lz in zs do
		local lx = routeCentre(lz) + (xoff or 0) + (if i % 2 == 0 then -zig else zig)
		local pos, _, mat = MountainBuilder.ground(lx, lz)
		table.insert(pts, pos + Vector3.new(0, 1.3, 0))
		table.insert(mats, mat)
	end
	return MountainBuilder.makeRope(name, pts, ROPE_COLORS[(#name % #ROPE_COLORS) + 1], nil, mats)
end

-- Aluminium ladder over a gap, with a handline on each side.
local function makeLadder(index: number, cf: CFrame, length: number)
	local model = Instance.new("Model")
	model.Name = "Ladder" .. index
	local rail = Color3.fromRGB(184, 186, 192)
	for _, side in { -1, 1 } do
		detail({
			Name = "Rail",
			Size = Vector3.new(0.18, 0.3, length),
			CFrame = cf * CFrame.new(side * 1.1, 0.15, 0),
			Material = MAT.Metal,
			Color = rail,
			Parent = model,
		})
	end
	for k = 0, math.floor(length / 1.1) do
		detail({
			Name = "Rung",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(2.2, 0.14, 0.14),
			CFrame = cf * CFrame.new(0, 0.1, -length / 2 + k * 1.1),
			Material = MAT.Metal,
			Color = rail,
			Parent = model,
		})
	end
	-- the lashing where two ladders are tied together
	detail({
		Name = "Lashing",
		Size = Vector3.new(2.5, 0.35, 0.35),
		CFrame = cf * CFrame.new(0, 0.15, 0),
		Material = MAT.Fabric,
		Color = Color3.fromRGB(200, 60, 50),
		Parent = model,
	})
	local walk = part({
		Name = "LadderWalk",
		Size = Vector3.new(2.2, 0.3, length),
		CFrame = cf * CFrame.new(0, 0.1, 0),
		Transparency = 1,
	})
	walk:SetAttribute("Ladder", true)
	walk.Parent = model
	model.Parent = folders.Ladders
	for _, side in { -1, 1 } do
		local a = (cf * CFrame.new(side * 2.4, 2.8, -length / 2 - 2)).Position
		local b = (cf * CFrame.new(side * 2.4, 2.8, length / 2 + 2)).Position
		MountainBuilder.makeRope(string.format("Handline%d%s", index, if side < 0 then "L" else "R"), { a, b }, Color3.fromRGB(200, 196, 180))
	end
end

-- Ladders lashed together up a vertical ice wall (a truss is what the
-- character actually climbs).
local function makeWallLadder(bottom: Vector3, height: number)
	local truss = Instance.new("TrussPart")
	truss.Name = "WallLadder"
	truss.Anchored = true
	truss.Size = Vector3.new(2, math.ceil(height / 2) * 2, 2)
	truss.CFrame = CFrame.new(bottom + Vector3.new(0, truss.Size.Y / 2, 0))
	truss.Transparency = 1
	truss.Parent = folders.Ladders
	local rail = Color3.fromRGB(184, 186, 192)
	for _, side in { -1, 1 } do
		detail({
			Name = "Rail",
			Size = Vector3.new(0.18, height + 3, 0.3),
			CFrame = CFrame.new(bottom + Vector3.new(side * 1.1, (height + 3) / 2, 1)),
			Material = MAT.Metal,
			Color = rail,
		})
	end
	for y = 1, height + 2, 1.2 do
		detail({
			Name = "Rung",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(2.2, 0.14, 0.14),
			CFrame = CFrame.new(bottom + Vector3.new(0, y, 1)),
			Material = MAT.Metal,
			Color = rail,
		})
	end
end

--------------------------------------------------------------------------------
-- Places
--------------------------------------------------------------------------------

local function groundAt(lx: number, lz: number): Vector3
	local p = MountainBuilder.ground(lx, lz)
	return p
end

local function addPrompt(key: string, host: BasePart, action: string, object: string, distance: number?)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = key
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = distance or 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = host
	MountainBuilder.Prompts[key] = host
end

local function registerCamp(name: string, lz: number, radius: number, base: boolean?): Vector3
	local lx = routeCentre(lz)
	local center = groundAt(lx, lz)
	local marker = part({
		Name = name,
		Size = Vector3.new(2, 2, 2),
		CFrame = CFrame.new(center),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	marker:SetAttribute("CampName", name)
	marker:SetAttribute("Radius", radius)
	marker.Parent = folders.Camps
	MountainBuilder.Camps[name] = {
		Name = name,
		Center = center,
		Radius = radius,
		Spawn = CFrame.lookAt(center + Vector3.new(0, 4, 0), center + Vector3.new(0, 4, 10)),
		Base = base,
	}
	return center
end

--------------------------------------------------------------------------------
-- Base Camp set dressing: big expedition tents, painted signs, boards,
-- the helipad, the comms corner and the clutter of a real camp.
--------------------------------------------------------------------------------

local deco = Random.new(Config.WorldSeed + 99)

local function line(a: Vector3, b: Vector3, thick: number, color: Color3, parent: Instance?): BasePart
	local mid = (a + b) / 2
	return detail({
		Name = "Line",
		Size = Vector3.new(thick, thick, (b - a).Magnitude),
		CFrame = CFrame.lookAt(mid, b),
		Material = MAT.SmoothPlastic,
		Color = color,
		Parent = parent,
	})
end

local function shade(c: Color3, k: number): Color3
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

-- A hand-painted plywood sign, the kind every camp has.
local function paintedSign(cf: CFrame, size: Vector2, text: string, parent: Instance?, ink: Color3?): BasePart
	local board = detail({
		Name = "PaintedSign",
		Size = Vector3.new(size.X, size.Y, 0.15),
		CFrame = cf,
		Material = MAT.Wood,
		Color = Color3.fromRGB(196, 164, 116),
		Parent = parent,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Paint"
	gui.Face = Enum.NormalId.Front
	gui.PixelsPerStud = 60
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.LightInfluence = 1
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(0.9, 0, 0.84, 0)
	label.Position = UDim2.fromScale(0.05, 0.08)
	label.Font = Enum.Font.PermanentMarker
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = ink or Color3.fromRGB(250, 248, 240)
	label.Text = text
	label.Rotation = deco:NextNumber(-3, 3)
	label.Parent = gui
	local st = Instance.new("UIStroke")
	st.Thickness = 2
	st.Color = Color3.fromRGB(30, 24, 20)
	st.Transparency = 0.3
	st.Parent = label
	gui.Parent = board
	return board
end

-- A board on two legs with a title and eight lines, filled in by
-- BaseCampService (climbers, summits, the forecast).
local function infoBoard(at: Vector3, facing: Vector3, title: string, frame: Color3, face: Color3, textColor: Color3): BasePart
	local cf = CFrame.lookAt(at + Vector3.new(0, 4.6, 0), Vector3.new(facing.X, at.Y + 4.6, facing.Z)) * CFrame.Angles(math.rad(-8), 0, 0)
	local board = detail({ Name = "InfoBoard", Size = Vector3.new(7, 5, 0.25), CFrame = cf, Material = MAT.SmoothPlastic, Color = face })
	detail({ Name = "BoardFrame", Size = Vector3.new(7.4, 5.4, 0.2), CFrame = cf * CFrame.new(0, 0, 0.1), Material = MAT.Metal, Color = frame })
	for _, s in { -1, 1 } do
		detail({ Name = "Leg", Size = Vector3.new(0.25, 7.4, 0.25), CFrame = cf * CFrame.new(s * 3.2, -1.4, 0.4) * CFrame.Angles(math.rad(8), 0, 0), Material = MAT.Metal, Color = shade(frame, 0.7) })
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.PixelsPerStud = 60
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.LightInfluence = 0.6
	local head = Instance.new("TextLabel")
	head.Name = "Title"
	head.BackgroundColor3 = frame
	head.BorderSizePixel = 0
	head.Size = UDim2.new(1, 0, 0.16, 0)
	head.Font = Enum.Font.Bangers
	head.TextScaled = true
	head.TextColor3 = Color3.fromRGB(250, 248, 240)
	head.Text = title
	head.Parent = gui
	local list = Instance.new("Frame")
	list.Name = "Lines"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromScale(0.05, 0.19)
	list.Size = UDim2.fromScale(0.9, 0.78)
	list.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for i = 1, 8 do
		local l = Instance.new("TextLabel")
		l.Name = "L" .. i
		l.LayoutOrder = i
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromScale(1, 0.125)
		l.Font = Enum.Font.PermanentMarker
		l.TextScaled = true
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextColor3 = textColor
		l.Text = ""
		l.Parent = list
	end
	gui.Parent = board
	return board
end

export type FrameTent = { Model: Model, Door: BasePart, CFrame: CFrame }

-- A big walk-in expedition tent: walls, a pitched roof, a door with the flap
-- rolled up, guy lines, stones on the skirt and a painted sign.
-- `front` is a point the door looks toward.
local function frameTent(center: Vector3, front: Vector3, w: number, d: number, wallH: number, ridgeH: number, color: Color3, sign: string?): FrameTent
	local model = Instance.new("Model")
	model.Name = "BigTent"
	model.Parent = folders.Props
	local cf = CFrame.lookAt(center, Vector3.new(front.X, center.Y, front.Z))
	local fabric = color
	local dark = shade(color, 0.62)
	local function wall(size: Vector3, rel: CFrame, c: Color3?)
		local p = part({ Name = "Canvas", Size = size, CFrame = cf * rel, Material = MAT.Fabric, Color = c or fabric })
		p.Parent = model
		return p
	end
	local sink = 2
	local h = wallH + sink
	local y = wallH / 2 - sink / 2
	-- side and back walls
	for _, s in { -1, 1 } do
		wall(Vector3.new(0.2, h, d), CFrame.new(s * w / 2, y, 0))
		wall(Vector3.new(0.26, 1.4 + sink, d + 0.1), CFrame.new(s * (w / 2 + 0.03), -sink / 2 + 0.2, 0), dark)
	end
	wall(Vector3.new(w, h, 0.2), CFrame.new(0, y, d / 2))
	-- front wall with a door
	local dw, dh = math.min(5, w * 0.36), math.min(6.4, wallH - 0.6)
	local side = (w - dw) / 2
	for _, s in { -1, 1 } do
		wall(Vector3.new(side, h, 0.2), CFrame.new(s * (dw / 2 + side / 2), y, -d / 2))
		wall(Vector3.new(side, 1.4 + sink, 0.26), CFrame.new(s * (dw / 2 + side / 2), -sink / 2 + 0.2, -d / 2 - 0.03), dark)
	end
	wall(Vector3.new(dw, wallH - dh, 0.2), CFrame.new(0, (wallH + dh) / 2, -d / 2))
	local flap = part({ Name = "DoorFlap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(dw + 0.4, 0.7, 0.7), CFrame = cf * CFrame.new(0, dh + 0.1, -d / 2 - 0.4), Material = MAT.Fabric, Color = Color3.fromRGB(40, 70, 150), CanCollide = false })
	flap.Parent = model
	-- roof
	local rise = ridgeH - wallH
	local half = w / 2
	local slope = math.sqrt(half * half + rise * rise)
	local ang = math.atan2(rise, half)
	for _, s in { -1, 1 } do
		local r = part({
			Name = "Roof",
			Size = Vector3.new(slope + 0.9, 0.25, d + 1.2),
			CFrame = cf * CFrame.new(s * half / 2, wallH + rise / 2, 0) * CFrame.Angles(0, 0, -s * ang) * CFrame.new(s * 0.35, 0.12, 0),
			Material = MAT.Fabric,
			Color = shade(fabric, 0.92),
		})
		r.Parent = model
		-- gable triangles, front and back
		for _, z in { -d / 2, d / 2 } do
			local g = Instance.new("WedgePart")
			g.Name = "Gable"
			g.Anchored = true
			g.Size = Vector3.new(0.2, rise, half)
			g.CFrame = cf * CFrame.new(s * half / 2, wallH + rise / 2, z) * CFrame.Angles(0, -s * math.pi / 2, 0)
			g.Material = MAT.Fabric
			g.Color = fabric
			g.Parent = model
		end
	end
	local ridge = part({ Name = "Ridge", Shape = Enum.PartType.Cylinder, Size = Vector3.new(d + 1.6, 0.35, 0.35), CFrame = cf * CFrame.new(0, ridgeH + 0.2, 0) * CFrame.Angles(0, math.pi / 2, 0), Material = MAT.Metal, Color = Color3.fromRGB(70, 70, 74), CanCollide = false })
	ridge.Parent = model
	-- a little cone on the ridge, front and back
	detail({ Name = "Finial", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.7, CFrame = cf * CFrame.new(0, ridgeH + 0.45, -d / 2 - 0.5), Material = MAT.Fabric, Color = dark, Parent = model })
	-- guy lines and stakes
	for _, s in { -1, 1 } do
		for k = -1, 1 do
			local top = (cf * CFrame.new(s * (half - 0.2), wallH + 0.2, k * d * 0.4)).Position
			local foot = (cf * CFrame.new(s * (half + 3.2), 0, k * d * 0.4)).Position
			foot = Vector3.new(foot.X, MountainBuilder.ground(foot.X - O.X, foot.Z - O.Z).Y, foot.Z)
			line(top, foot + Vector3.new(0, 0.3, 0), 0.06, Color3.fromRGB(230, 220, 190), model)
			detail({ Name = "Rock", Size = Vector3.new(1, 0.7, 0.9) * deco:NextNumber(0.8, 1.3), CFrame = CFrame.new(foot + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, deco:NextNumber(0, 6), 0.2), Material = MAT.Rock, Color = Color3.fromRGB(96, 92, 88), Parent = model })
		end
	end
	-- stones along the skirt
	for i = 1, math.floor((w + d) / 3) do
		local t = deco:NextNumber(-0.5, 0.5)
		local rel = if i % 2 == 0 then CFrame.new(if i % 4 == 0 then -half - 0.5 else half + 0.5, 0.2, t * d) else CFrame.new(t * w, 0.2, d / 2 + 0.5)
		detail({ Name = "SkirtStone", Size = Vector3.new(1.1, 0.6, 0.8) * deco:NextNumber(0.7, 1.2), CFrame = cf * rel * CFrame.Angles(0, deco:NextNumber(0, 6), 0), Material = MAT.Rock, Color = Color3.fromRGB(110, 106, 100), Parent = model })
	end
	-- floor rug
	detail({ Name = "Floor", Size = Vector3.new(w - 0.6, 0.12, d - 0.6), CFrame = cf * CFrame.new(0, 0.12, 0), Material = MAT.Fabric, Color = Color3.fromRGB(120, 54, 44), Parent = model })
	-- a light inside, warm, for nights
	local lamp = detail({ Name = "Lantern", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.6, CFrame = cf * CFrame.new(0, wallH - 0.4, 0), Material = MAT.Neon, Color = Color3.fromRGB(255, 214, 150), Parent = model })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 120)
	light.Range = math.max(w, d)
	light.Brightness = 1.2
	light.Parent = lamp
	if sign then
		paintedSign(cf * CFrame.new(-(dw / 2 + side / 2), wallH * 0.62, -d / 2 - 0.14) * CFrame.Angles(0, 0, math.rad(deco:NextNumber(-3, 3))), Vector2.new(math.min(side - 0.6, 6), 2.6), sign, model)
	end
	local door = part({ Name = "Door", Size = Vector3.new(dw, dh, 1), CFrame = cf * CFrame.new(0, dh / 2, -d / 2 - 0.6), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
	door.Parent = model
	return { Model = model, Door = door, CFrame = cf }
end

local function folding(at: CFrame, w: number, d: number, parent: Instance): CFrame
	detail({ Name = "TableTop", Size = Vector3.new(w, 0.15, d), CFrame = at * CFrame.new(0, 2.6, 0), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(214, 214, 210), Parent = parent })
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			detail({ Name = "TableLeg", Size = Vector3.new(0.12, 2.6, 0.12), CFrame = at * CFrame.new(sx * (w / 2 - 0.3), 1.3, sz * (d / 2 - 0.2)), Material = MAT.Metal, Color = Color3.fromRGB(150, 150, 154), Parent = parent })
		end
	end
	return at * CFrame.new(0, 2.68, 0)
end

local function cylinderBottle(at: CFrame, color: Color3, parent: Instance)
	detail({ Name = "O2Bottle", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 0.55, 0.55), CFrame = at, Material = MAT.SmoothPlastic, Color = color, Parent = parent })
	detail({ Name = "Valve", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 0.32, 0.32), CFrame = at * CFrame.new(1.1, 0, 0), Material = MAT.Metal, Color = Color3.fromRGB(60, 60, 64), Parent = parent })
	detail({ Name = "Band", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 0.57, 0.57), CFrame = at * CFrame.new(-0.6, 0, 0), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(30, 30, 34), Parent = parent })
end

local function barrel(at: Vector3, color: Color3)
	detail({ Name = "Barrel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.8, 2, 2), CFrame = CFrame.new(at + Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = MAT.Plastic, Color = color })
	detail({ Name = "BarrelLid", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 2.08, 2.08), CFrame = CFrame.new(at + Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = MAT.Plastic, Color = shade(color, 0.7) })
end

local function rubbishBag(at: Vector3)
	detail({ Name = "Rubbish", Shape = Enum.PartType.Ball, Size = Vector3.new(2, 1.7, 1.9) * deco:NextNumber(0.8, 1.15), CFrame = CFrame.new(at + Vector3.new(0, 0.7, 0)), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(26, 26, 30) })
	detail({ Name = "RubbishTie", Size = Vector3.new(0.4, 0.5, 0.4), CFrame = CFrame.new(at + Vector3.new(0, 1.7, 0)) * CFrame.Angles(0, 0, 0.3), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(26, 26, 30) })
end

local function crate(cf: CFrame, s: number)
	detail({ Name = "Crate", Size = Vector3.new(2.2, 1.6, 1.6) * s, CFrame = cf, Material = MAT.WoodPlanks, Color = Color3.fromRGB(150, 116, 74) })
end

-- A porter's conical basket with its load, resting on a stone.
local function doko(at: Vector3)
	local cf = CFrame.new(at + Vector3.new(0, 1.1, 0)) * CFrame.Angles(math.rad(deco:NextNumber(-10, 10)), deco:NextNumber(0, 6), 0)
	detail({ Name = "Doko", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.2, 1.6, 1.6), CFrame = cf * CFrame.Angles(0, 0, math.pi / 2), Material = MAT.Fabric, Color = Color3.fromRGB(150, 118, 70) })
	detail({ Name = "DokoLoad", Size = Vector3.new(1.4, 1, 1.4), CFrame = cf * CFrame.new(0, 1.4, 0), Material = MAT.Fabric, Color = Color3.fromRGB(60, 90, 140) })
end

local function waterTank(at: CFrame)
	detail({ Name = "Tank", Size = Vector3.new(4, 4, 4), CFrame = at * CFrame.new(0, 2.4, 0), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(226, 228, 230), Transparency = 0.15 })
	local m = Color3.fromRGB(90, 92, 96)
	for _, x in { -2.05, 2.05 } do
		for _, z in { -2.05, 2.05 } do
			detail({ Name = "Cage", Size = Vector3.new(0.12, 4.6, 0.12), CFrame = at * CFrame.new(x, 2.3, z), Material = MAT.Metal, Color = m })
		end
		for k = 0, 3 do
			detail({ Name = "Cage", Size = Vector3.new(0.1, 0.1, 4.2), CFrame = at * CFrame.new(x, 0.9 + k * 1.2, 0), Material = MAT.Metal, Color = m })
			detail({ Name = "Cage", Size = Vector3.new(4.2, 0.1, 0.1), CFrame = at * CFrame.new(0, 0.9 + k * 1.2, x), Material = MAT.Metal, Color = m })
		end
	end
	detail({ Name = "Pallet", Size = Vector3.new(4.4, 0.5, 4.4), CFrame = at * CFrame.new(0, 0.25, 0), Material = MAT.WoodPlanks, Color = Color3.fromRGB(150, 120, 80) })
end

local function solarPanel(at: CFrame)
	detail({ Name = "Solar", Size = Vector3.new(3.4, 0.12, 2), CFrame = at * CFrame.new(0, 1.4, 0) * CFrame.Angles(math.rad(-35), 0, 0), Material = MAT.Glass, Color = Color3.fromRGB(30, 46, 90), Reflectance = 0.15 })
	detail({ Name = "SolarFrame", Size = Vector3.new(0.12, 1.4, 0.12), CFrame = at * CFrame.new(-1.5, 0.7, 0.5), Material = MAT.Metal, Color = Color3.fromRGB(140, 140, 144) })
	detail({ Name = "SolarFrame", Size = Vector3.new(0.12, 1.4, 0.12), CFrame = at * CFrame.new(1.5, 0.7, 0.5), Material = MAT.Metal, Color = Color3.fromRGB(140, 140, 144) })
end

local function satelliteDish(at: CFrame)
	detail({ Name = "DishPost", Size = Vector3.new(0.3, 3, 0.3), CFrame = at * CFrame.new(0, 1.5, 0), Material = MAT.Metal, Color = Color3.fromRGB(120, 120, 124) })
	local dishCf = at * CFrame.new(0, 3.4, 0) * CFrame.Angles(math.rad(-40), 0, 0)
	detail({ Name = "Dish", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 3.2, 3.2), CFrame = dishCf * CFrame.Angles(0, math.pi / 2, 0), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(230, 230, 226) })
	detail({ Name = "DishArm", Size = Vector3.new(0.1, 0.1, 1.6), CFrame = dishCf * CFrame.new(0, 0, -0.9), Material = MAT.Metal, Color = Color3.fromRGB(60, 60, 64) })
end

local function windsock(at: Vector3)
	detail({ Name = "SockPole", Size = Vector3.new(0.25, 9, 0.25), CFrame = CFrame.new(at + Vector3.new(0, 4.5, 0)), Material = MAT.Metal, Color = Color3.fromRGB(200, 200, 200) })
	for k = 0, 3 do
		detail({
			Name = "Sock",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.9, 1.1 - k * 0.18, 1.1 - k * 0.18),
			CFrame = CFrame.new(at + Vector3.new(0.6 + k * 0.85, 8.6 - k * 0.12, 0)),
			Material = MAT.Fabric,
			Color = if k % 2 == 0 then Color3.fromRGB(240, 110, 30) else Color3.fromRGB(245, 245, 240),
		})
	end
end

local function helipad(at: Vector3)
	detail({ Name = "Helipad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 24, 24), CFrame = CFrame.new(at + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2), Material = MAT.Slate, Color = Color3.fromRGB(120, 116, 110) })
	for i = 1, 22 do
		local a = i / 22 * math.pi * 2
		detail({ Name = "PadStone", Size = Vector3.new(1.2, 0.6, 0.9), CFrame = CFrame.new(at + Vector3.new(math.cos(a) * 12.4, 0.35, math.sin(a) * 12.4)) * CFrame.Angles(0, -a, 0), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(236, 236, 232) })
	end
	local white = Color3.fromRGB(245, 245, 240)
	detail({ Name = "H", Size = Vector3.new(1.4, 0.3, 9), CFrame = CFrame.new(at + Vector3.new(-3, 0.3, 0)), Material = MAT.SmoothPlastic, Color = white })
	detail({ Name = "H", Size = Vector3.new(1.4, 0.3, 9), CFrame = CFrame.new(at + Vector3.new(3, 0.3, 0)), Material = MAT.SmoothPlastic, Color = white })
	detail({ Name = "H", Size = Vector3.new(4.6, 0.3, 1.4), CFrame = CFrame.new(at + Vector3.new(0, 0.3, 0)), Material = MAT.SmoothPlastic, Color = white })
	windsock(at + Vector3.new(15, 0, -6))
end

-- A wooden notice board with pinned jobs, outside the expedition office.
local function jobBoard(at: Vector3, facing: Vector3): BasePart
	local cf = CFrame.lookAt(at + Vector3.new(0, 4.4, 0), Vector3.new(facing.X, at.Y + 4.4, facing.Z))
	local board = part({ Name = "JobBoard", Size = Vector3.new(8, 5, 0.4), CFrame = cf, Material = MAT.WoodPlanks, Color = Color3.fromRGB(122, 92, 62) })
	board.Parent = folders.Props
	for _, s in { -1, 1 } do
		detail({ Name = "Post", Size = Vector3.new(0.5, 7.6, 0.5), CFrame = cf * CFrame.new(s * 3.7, -0.9, 0.3), Material = MAT.Wood, Color = Color3.fromRGB(96, 72, 50) })
	end
	detail({ Name = "BoardRoof", Size = Vector3.new(9, 0.25, 1.6), CFrame = cf * CFrame.new(0, 2.8, -0.2) * CFrame.Angles(math.rad(-18), 0, 0), Material = MAT.CorrodedMetal, Color = Color3.fromRGB(120, 60, 46) })
	paintedSign(cf * CFrame.new(0, 3.5, -0.3), Vector2.new(6, 1.3), "JOB BOARD", folders.Props, Color3.fromRGB(255, 220, 90))
	-- pinned notes, some fresh, some old
	for i = 0, 7 do
		local col, row = i % 4, math.floor(i / 4)
		local note = detail({
			Name = "Note",
			Size = Vector3.new(1.5, 1.8, 0.05),
			CFrame = cf * CFrame.new(-2.7 + col * 1.8 + deco:NextNumber(-0.2, 0.2), 0.9 - row * 2.1 + deco:NextNumber(-0.15, 0.15), -0.24) * CFrame.Angles(0, 0, math.rad(deco:NextNumber(-8, 8))),
			Material = MAT.SmoothPlastic,
			Color = if i % 3 == 0 then Color3.fromRGB(250, 236, 150) else Color3.fromRGB(246, 244, 236),
		})
		detail({ Name = "Pin", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.18, CFrame = note.CFrame * CFrame.new(0, 0.75, -0.06), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(200, 40, 40) })
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.PixelsPerStud = 50
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(0.86, 0.8)
		t.Position = UDim2.fromScale(0.07, 0.12)
		t.Font = Enum.Font.PermanentMarker
		t.TextScaled = true
		t.TextColor3 = Color3.fromRGB(40, 36, 40)
		t.Text = ({ "LOAD\nC1", "O2\nC2", "ROTA\nTION", "CLEAN\nUP", "ROPE\nC1", "TENT\nC3", "FOOD\nC1", "STOCK\nC4" })[i + 1]
		t.Parent = gui
		gui.Parent = note
	end
	return board
end

-- A string of bulbs between two points; a few of them really light up.
local function lightString(a: Vector3, b: Vector3)
	local n = math.floor((b - a).Magnitude / 3)
	for i = 1, n do
		local t = i / (n + 1)
		local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * 1.2, 0)
		local bulb = detail({ Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.35, CFrame = CFrame.new(p), Material = MAT.Neon, Color = Color3.fromRGB(255, 210, 140) })
		if i % 4 == 0 then
			local l = Instance.new("PointLight")
			l.Range = 12
			l.Brightness = 0.8
			l.Color = Color3.fromRGB(255, 190, 120)
			l.Parent = bulb
		end
	end
	line(a, b, 0.05, Color3.fromRGB(30, 30, 30))
end

local function buildBaseCamp()
	registerCamp("Base Camp", 0, 130, true)
	local function at(x: number, z: number): Vector3
		return groundAt(x, z)
	end
	MountainBuilder.Spawn = CFrame.lookAt(at(4, 28) + Vector3.new(0, 4, 0), at(4, 60) + Vector3.new(0, 4, 0))
	local plaza = at(2, 24)

	-- the mess tent: big and yellow, where the team eats and keeps warm
	local mess = frameTent(at(-46, -8), plaza, 16, 22, 7.5, 11.5, Color3.fromRGB(222, 178, 46), "MESS\nTENT")
	addPrompt("Mess", mess.Door, "Eat, drink, warm up", "Mess tent", 14)
	do
		local inside = mess.CFrame
		local top = folding(inside * CFrame.new(0, 0, 1), 3.2, 12, mess.Model)
		for _, s in { -1, 1 } do
			detail({ Name = "Bench", Size = Vector3.new(1, 1.6, 12), CFrame = inside * CFrame.new(s * 2.8, 0.8, 1), Material = MAT.WoodPlanks, Color = Color3.fromRGB(130, 96, 60), Parent = mess.Model })
		end
		for k = -2, 2 do
			detail({ Name = "Mug", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 0.32, 0.32), CFrame = top * CFrame.new(deco:NextNumber(-1, 1), 0.2, k * 2.2) * CFrame.Angles(0, 0, math.pi / 2), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(200, 60, 50), Parent = mess.Model })
		end
		detail({ Name = "Thermos", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 0.5, 0.5), CFrame = top * CFrame.new(0, 0.6, -3) * CFrame.Angles(0, 0, math.pi / 2), Material = MAT.Metal, Color = Color3.fromRGB(180, 40, 40), Parent = mess.Model })
	end
	makeKitchen(at(-66, 16))
	makeTent(at(-76, 28), Color3.fromRGB(90, 110, 140), -0.4, 1.4)

	-- the depot: everything you need, free. Oxygen on the table.
	local tarp = part({
		Name = "Depot",
		Size = Vector3.new(16, 0.2, 7),
		CFrame = CFrame.new(at(34, -6) + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0.05, 0),
		Material = MAT.Fabric,
		Color = Color3.fromRGB(46, 70, 150),
	})
	tarp.Parent = folders.Props
	addPrompt("Depot", tarp, "Pack supplies (free)", "Expedition depot", 12)
	do
		local tcf = CFrame.lookAt(tarp.Position + Vector3.new(-2, 0, 5), plaza) * CFrame.new(0, 0, 0)
		local top = folding(tcf, 6, 2.2, folders.Props)
		local colors = { Color3.fromRGB(230, 90, 30), Color3.fromRGB(240, 190, 40), Color3.fromRGB(200, 40, 40) }
		for k = 0, 5 do
			cylinderBottle(top * CFrame.new(-2.2 + k * 0.85, 0.3, deco:NextNumber(-0.2, 0.2)) * CFrame.Angles(0, math.pi / 2 + deco:NextNumber(-0.1, 0.1), 0), colors[k % 3 + 1], folders.Props)
		end
		paintedSign(tcf * CFrame.new(0, 4.6, 0.8), Vector2.new(5.4, 2), "OXYGEN\n& SUPPLIES", folders.Props)
		detail({ Name = "SignPole", Size = Vector3.new(0.2, 4.6, 0.2), CFrame = tcf * CFrame.new(-2.9, 2.3, 0.9), Material = MAT.Wood, Color = Color3.fromRGB(96, 72, 50) })
		detail({ Name = "SignPole", Size = Vector3.new(0.2, 4.6, 0.2), CFrame = tcf * CFrame.new(2.9, 2.3, 0.9), Material = MAT.Wood, Color = Color3.fromRGB(96, 72, 50) })
	end
	for i = 0, 8 do
		cylinderBottle(
			CFrame.new(tarp.Position + Vector3.new(-6 + (i % 3) * 0.6, 0.4 + math.floor(i / 3) * 0.55, -2 + (i % 3) * 0.6)) * CFrame.Angles(0, math.pi / 2, 0),
			if i % 2 == 0 then Color3.fromRGB(230, 90, 30) else Color3.fromRGB(240, 190, 40),
			folders.Detail
		)
	end
	for i = 1, 4 do
		barrel(tarp.Position + Vector3.new(-2 + i * 2.2, 0, 2.4), Color3.fromRGB(40, 80, 160))
	end
	for _, item in { "Rope", "IceAxe", "Crampons", "Helmet", "Pack" } do
		local look = Assets.fit(item, CFrame.new(tarp.Position + Vector3.new(deco:NextNumber(0, 6), 0.9, deco:NextNumber(-2, 0))), Vector3.new(1.6, 1.6, 1.6), true)
		if look then
			look.Parent = folders.Props
		end
	end
	for k = 1, 5 do
		rubbishBag(tarp.Position + Vector3.new(9 + deco:NextNumber(-1, 2), 0, -1 + k * 0.9 + deco:NextNumber(-0.4, 0.4)))
	end
	waterTank(CFrame.new(at(14, -14)) * CFrame.Angles(0, 0.3, 0))
	barrel(at(19, -12), Color3.fromRGB(40, 80, 160))
	barrel(at(20, -15), Color3.fromRGB(40, 80, 160))

	-- the outfitter: lighter kit, for rupees earned on the mountain
	local shop = frameTent(at(42, 22), plaza, 14, 18, 7, 10.5, Color3.fromRGB(196, 44, 40), "OUTFITTER")
	addPrompt("Shop", shop.Door, "Browse lighter gear", "Outfitter", 12)
	do
		local cf = shop.CFrame
		folding(cf * CFrame.new(0, 0, -5.5), 6, 1.6, shop.Model)
		for k = -2, 2 do
			-- down suits hanging on a rail along the back
			detail({ Name = "Suit", Size = Vector3.new(1.6, 3.6, 0.6), CFrame = cf * CFrame.new(k * 2.2, 3.4, 7.6), Material = MAT.Fabric, Color = ({ Color3.fromRGB(230, 170, 30), Color3.fromRGB(200, 40, 40), Color3.fromRGB(40, 60, 140), Color3.fromRGB(30, 30, 34), Color3.fromRGB(230, 110, 30) })[k + 3], Parent = shop.Model })
		end
		detail({ Name = "Rail", Size = Vector3.new(11, 0.15, 0.15), CFrame = cf * CFrame.new(0, 5.3, 7.6), Material = MAT.Metal, Color = Color3.fromRGB(150, 150, 154), Parent = shop.Model })
		for k = 0, 3 do
			detail({ Name = "Boot", Size = Vector3.new(1, 1.2, 1.6), CFrame = cf * CFrame.new(-6 + 0.2, 0.7, -3 + k * 2) * CFrame.Angles(0, math.pi / 2, 0), Material = MAT.SmoothPlastic, Color = if k % 2 == 0 then Color3.fromRGB(230, 170, 30) else Color3.fromRGB(40, 40, 44), Parent = shop.Model })
		end
	end

	-- the expedition office, with the job board outside
	local office = frameTent(at(-34, 36), plaza, 12, 14, 6.5, 9.5, Color3.fromRGB(44, 86, 170), "EXPEDITION\nOFFICE")
	do
		local cf = office.CFrame
		folding(cf * CFrame.new(0, 0, 3), 4, 2, office.Model)
		detail({ Name = "Radio", Size = Vector3.new(1.2, 0.7, 0.8), CFrame = cf * CFrame.new(-1, 3.1, 3), Material = MAT.SmoothPlastic, Color = Color3.fromRGB(40, 40, 44), Parent = office.Model })
		detail({ Name = "Antenna", Size = Vector3.new(0.06, 1.6, 0.06), CFrame = cf * CFrame.new(-1.4, 4, 3), Material = MAT.Metal, Color = Color3.fromRGB(40, 40, 44), Parent = office.Model })
	end
	local jobs = jobBoard(at(-20, 30), plaza)
	addPrompt("Jobs", jobs, "Look for work", "Job board", 12)
	MountainBuilder.Markers.Jobs = jobs.Position

	-- the climbers' boards
	MountainBuilder.Prompts.BoardHigh = infoBoard(at(-14, 44), plaza, "HIGHEST THIS SEASON", Color3.fromRGB(200, 80, 24), Color3.fromRGB(32, 30, 34), Color3.fromRGB(255, 200, 120))
	MountainBuilder.Prompts.BoardSummits = infoBoard(at(-6, 50), plaza, "SUMMITS", Color3.fromRGB(200, 80, 24), Color3.fromRGB(32, 30, 34), Color3.fromRGB(255, 200, 120))

	-- the comms corner: satellite dish, solar panels, and the forecast
	local comms = frameTent(at(-62, 50), plaza, 10, 12, 6, 9, Color3.fromRGB(70, 120, 80), "COMMS")
	satelliteDish(comms.CFrame * CFrame.new(7, -0.2, 2))
	for k = 0, 2 do
		solarPanel(comms.CFrame * CFrame.new(-9, -0.2, -3 + k * 3.6))
	end
	MountainBuilder.Prompts.BoardWeather = infoBoard(at(-46, 40), plaza, "FORECAST", Color3.fromRGB(40, 90, 160), Color3.fromRGB(246, 246, 242), Color3.fromRGB(30, 40, 70))
	detail({ Name = "Mast", Size = Vector3.new(0.25, 14, 0.25), CFrame = comms.CFrame * CFrame.new(-5.5, 7, 6.5), Material = MAT.Metal, Color = Color3.fromRGB(180, 180, 184) })

	-- the clinic
	local med = frameTent(at(64, -30), plaza, 12, 14, 6.5, 9.5, Color3.fromRGB(236, 236, 232), "CLINIC")
	addPrompt("Doctor", med.Door, "See the doctor", "Clinic", 12)
	do
		local cf = med.CFrame
		detail({ Name = "RedCross", Size = Vector3.new(0.9, 3, 0.1), CFrame = cf * CFrame.new(3.6, 4.4, -7.2), Color = Color3.fromRGB(200, 36, 36), Material = MAT.SmoothPlastic, Parent = med.Model })
		detail({ Name = "RedCross", Size = Vector3.new(3, 0.9, 0.1), CFrame = cf * CFrame.new(3.6, 4.4, -7.2), Color = Color3.fromRGB(200, 36, 36), Material = MAT.SmoothPlastic, Parent = med.Model })
		detail({ Name = "Cot", Size = Vector3.new(2.4, 1.4, 6), CFrame = cf * CFrame.new(-3, 0.7, 2), Material = MAT.Fabric, Color = Color3.fromRGB(70, 100, 70), Parent = med.Model })
		cylinderBottle(cf * CFrame.new(3.5, 0.4, 4) * CFrame.Angles(0, 0.3, 0), Color3.fromRGB(230, 90, 30), med.Model)
	end

	-- the helipad, for rescues and for the ones who won't walk out
	helipad(at(86, 12))

	-- your own tent at Base Camp
	local mine = makeTent(at(18, 44), Color3.fromRGB(200, 96, 40), -0.25)
	addPrompt("BaseTent", mine.PrimaryPart :: BasePart, "Rest or sleep", "Your tent", 10)
	makeTent(at(34, 52), Color3.fromRGB(150, 60, 44), 0.3)
	makeTent(at(4, 60), Color3.fromRGB(60, 110, 90), 0.1)
	makeTent(at(48, 44), Color3.fromRGB(220, 170, 40), -0.6)

	-- porters' loads waiting to go up, crates and gas
	for k = 0, 3 do
		doko(at(24 + k * 1.8, 4 + deco:NextNumber(-0.6, 0.6)))
	end
	for k = 0, 2 do
		local p = at(-22 + k * 2.4, 2)
		crate(CFrame.new(p + Vector3.new(0, 0.8, 0)) * CFrame.Angles(0, deco:NextNumber(-0.2, 0.2), 0), 1)
		if k ~= 1 then
			crate(CFrame.new(p + Vector3.new(0, 2.4, 0)) * CFrame.Angles(0, deco:NextNumber(-0.3, 0.3), 0), 0.9)
		end
	end

	-- lights strung across the camp for the nights
	local function pole(p: Vector3): Vector3
		detail({ Name = "LightPole", Size = Vector3.new(0.25, 9, 0.25), CFrame = CFrame.new(p + Vector3.new(0, 4.5, 0)), Material = MAT.Wood, Color = Color3.fromRGB(86, 70, 54) })
		return p + Vector3.new(0, 8.6, 0)
	end
	local p1, p2, p3 = pole(at(-26, 14)), pole(at(12, 12)), pole(at(30, 34))
	lightString(p1, p2)
	lightString(p2, p3)

	-- the puja altar: a stone chorten with prayer flags running out from it
	local altar = at(-10, 74)
	for k = 0, 3 do
		detail({
			Name = "Chorten",
			Size = Vector3.new(5 - k, 1.4, 5 - k),
			CFrame = CFrame.new(altar + Vector3.new(0, 0.7 + k * 1.4, 0)) * CFrame.Angles(0, k * 0.1, 0),
			Material = MAT.Cobblestone,
			Color = Color3.fromRGB(190, 186, 178),
		})
	end
	detail({
		Name = "Mast",
		Size = Vector3.new(0.35, 10, 0.35),
		CFrame = CFrame.new(altar + Vector3.new(0, 9, 0)),
		Material = MAT.Wood,
		Color = Color3.fromRGB(110, 86, 60),
	})
	local mast = altar + Vector3.new(0, 14, 0)
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2 + 0.6
		local far = at(-10 + math.cos(a) * 34, 74 + math.sin(a) * 34) + Vector3.new(0, 0.5, 0)
		makeFlagLine(mast, far, false)
	end

	makeMemorial(at(96, 90), "For the climbers who stayed on the Spire.")
	makeMemorial(at(104, 70), "The mountain keeps what it takes.")
	local guide = makeGuide(CFrame.lookAt(at(-6, 22) + Vector3.new(0, 3, 0), at(-6, 0) + Vector3.new(0, 3, 0)))
	MountainBuilder.Prompts.Guide = guide
	makeSign(CFrame.new(at(-24, 120) + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.pi, 0), "Icefall  ->\nKharaan Spire 8,546 m")
	local signCf = CFrame.lookAt(at(14, 10) + Vector3.new(0, 5, 0), Vector3.new(plaza.X, at(14, 10).Y + 5, plaza.Z))
	paintedSign(signCf, Vector2.new(7, 3), "KHARAAN SPIRE\nBASE CAMP 5,150 m", folders.Props)
	for _, s in { -1, 1 } do
		detail({ Name = "SignPost", Size = Vector3.new(0.4, 6, 0.4), CFrame = signCf * CFrame.new(s * 3.1, -2.2, 0.2), Material = MAT.Wood, Color = Color3.fromRGB(80, 64, 50) })
	end
	MountainBuilder.Markers.Guide = guide.Position
	MountainBuilder.Markers.Depot = tarp.Position
	MountainBuilder.Markers.Mess = mess.Door.Position
	MountainBuilder.Markers.Shop = shop.Door.Position
	MountainBuilder.Markers.Icefall = at(-40, 360)
end

local CAMP_COLORS = {
	Color3.fromRGB(196, 104, 40),
	Color3.fromRGB(200, 168, 60),
	Color3.fromRGB(150, 60, 44),
	Color3.fromRGB(70, 100, 150),
}

local function buildCamp(name: string, lz: number, radius: number, litter: number)
	local c = registerCamp(name, lz, radius)
	local lx = routeCentre(lz)
	-- tent platforms dug by earlier teams, and what they left behind
	for i = 1, 4 do
		local p = groundAt(lx + rng:NextNumber(-radius * 0.6, radius * 0.6), lz + rng:NextNumber(-radius * 0.3, radius * 0.3))
		detail({
			Name = "Platform",
			Size = Vector3.new(9, 0.6, 8),
			CFrame = CFrame.new(p + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
			Material = MAT.Snow,
			Color = Color3.fromRGB(232, 236, 242),
		})
		if i <= litter then
			-- a shredded tent from another season, half buried
			makeTent(p + Vector3.new(0, -1.2, 0), CAMP_COLORS[i], rng:NextNumber(0, 3), 0.9)
		end
	end
	for _ = 1, litter * 3 do
		makeOldBottle(groundAt(lx + rng:NextNumber(-radius * 0.7, radius * 0.7), lz + rng:NextNumber(-radius * 0.4, radius * 0.4)))
	end
	makeFlagLine(groundAt(lx - radius * 0.4, lz + 8), groundAt(lx + radius * 0.3, lz - 6))
	makeSign(
		CFrame.new(groundAt(lx - 10, lz - radius * 0.5) + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.pi, 0),
		string.format("%s  %d m", name, math.floor(Route.meters(c.Y) / 10) * 10)
	)
end

local function buildSummit()
	local lz = 3190
	local p = groundAt(routeCentre(lz), lz)
	local trigger = part({
		Name = "Summit",
		Size = Vector3.new(26, 14, 26),
		CFrame = CFrame.new(p + Vector3.new(0, 4, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	trigger.Parent = folders.Camps
	MountainBuilder.Summit = trigger
	detail({
		Name = "SummitPole",
		Size = Vector3.new(0.3, 5, 0.3),
		CFrame = CFrame.new(p + Vector3.new(0, 2.3, 0)),
		Material = MAT.Metal,
		Color = Color3.fromRGB(180, 180, 184),
	})
	for i = 0, 3 do
		local a = i / 4 * math.pi * 2 + 0.4
		makeFlagLine(p + Vector3.new(0, 4.6, 0), p + Vector3.new(math.cos(a) * 9, 0.4, math.sin(a) * 9), false)
	end
	MountainBuilder.Markers.Summit = p
end

local function buildRopesAndLadders()
	for i, c in CREVASSES do
		local cf = crevasseFrame(c)
		makeLadder(i, CFrame.new(cf.Position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, c.yaw, 0), c.gap + 8)
	end
	-- the serac wall in the icefall
	local wz = 699
	local wx = routeCentre(wz)
	local bottom = O + Vector3.new(wx, MountainBuilder.heightAt(wx, wz - 3), wz - 2.5)
	makeWallLadder(bottom, 24)
	MountainBuilder.makeRope(
		"SeracWall",
		{ bottom + Vector3.new(2.5, 3, -2), bottom + Vector3.new(2.5, 27, 3), bottom + Vector3.new(2.5, 26, 14) },
		ROPE_COLORS[2]
	)
	-- the bergschrund: a ladder leaning across the gap onto the face
	local bz = 1622
	local bx = routeCentre(bz)
	local lowP = O + Vector3.new(bx, MountainBuilder.heightAt(bx, bz - 8), bz - 8)
	local highP = O + Vector3.new(bx, MountainBuilder.heightAt(bx, bz + 8), bz + 8)
	makeLadder(#CREVASSES + 1, CFrame.lookAt((lowP + highP) / 2, highP) * CFrame.new(0, 0.2, 0), (highP - lowP).Magnitude + 2)

	routeRope("IcefallLower", 365, 690, 32, 3, 6)
	routeRope("IcefallUpper", 740, 890, 30, 3, 6)
	routeRope("FaceLower", 1628, 1842, 22, 8)
	routeRope("FaceUpper", 1878, 2004, 18, 6)
	routeRope("Traverse", 2004, 2200, 30, 4)
	routeRope("SnowSlope", 2582, 2866, 24, 5)
	routeRope("RidgeLine", 2885, 3082, 22, 0, -3)
	routeRope("SummitLine", 3100, 3180, 20, 0, -3)

	-- an old rope on the step, frozen and frayed. Do not trust it.
	local sx = routeCentre(3090)
	local s0 = O + Vector3.new(sx - 2, MountainBuilder.heightAt(sx, 3091) + 2, 3091)
	for k = 0, 5 do
		detail({
			Name = "OldRope",
			Size = Vector3.new(0.14, 0.14, 3.2),
			CFrame = CFrame.lookAt(s0 + Vector3.new(0, 4 + k * 3.4, 0.6 + k * 0.9), s0 + Vector3.new(0.3, 7 + k * 3.4, 1.2 + k * 0.9)),
			Material = MAT.Fabric,
			Color = Color3.fromRGB(150, 120, 110),
		})
	end
	MountainBuilder.Markers.Step = s0
end

local function buildWands()
	for _, zone in { { 120, 360 }, { 960, 1560 }, { 2210, 2480 } } do
		for lz = zone[1], zone[2], 38 do
			local side = if (lz // 38) % 2 == 0 then -7 else 7
			makeWand(groundAt(routeCentre(lz) + side, lz))
		end
	end
end

-- Boulders on the moraine (generated mesh if the place has one).
local function buildBoulders()
	if not Assets.has("Boulder") then
		return
	end
	local r = Random.new(Config.WorldSeed + 31)
	for _ = 1, 36 do
		local lx, lz = r:NextNumber(-150, 150), r:NextNumber(-160, 330)
		if math.abs(lx) > 30 or lz > 140 then
			local p = groundAt(lx, lz)
			local sz = r:NextNumber(4, 12)
			local cf = CFrame.new(p + Vector3.new(0, sz * 0.25, 0))
				* CFrame.Angles(r:NextNumber(-0.3, 0.3), r:NextNumber(0, 6.28), r:NextNumber(-0.3, 0.3))
			local b = Assets.fit("Boulder", cf, Vector3.new(sz, sz * 0.7, sz * 0.85), false)
			if b then
				for _, d in b:GetDescendants() do
					if d:IsA("BasePart") then
						d.CanCollide = true
						d.CanQuery = true
					end
				end
				b.Parent = folders.Props
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

function MountainBuilder.folder(name: string): Folder
	return folders[name]
end

function MountainBuilder.build()
	rng = Random.new(Config.WorldSeed)
	local old = workspace:FindFirstChild("ClimbWorld")
	if old then
		old:Destroy()
	end
	MountainBuilder.buildTerrain(false)

	local world = folder("ClimbWorld", workspace)
	MountainBuilder.World = world
	for _, name in { "Detail", "Props", "Camps", "Ladders", "FixedRopes", "Tents", "Markers" } do
		folders[name] = folder(name, world)
	end

	buildBaseCamp()
	buildCamp("Camp 1", 950, 80, 1)
	buildCamp("Camp 2", 1568, 90, 2)
	buildCamp("Camp 3", 1858, 40, 1)
	buildCamp("Camp 4", 2530, 80, 4)
	buildSummit()
	buildRopesAndLadders()
	buildWands()
	buildBoulders()

	-- invisible marker parts, so clients (the tutorial) can find places
	for _, key in { "BaseTent", "Doctor" } do
		local host = MountainBuilder.Prompts[key]
		if host then
			MountainBuilder.Markers[key] = host.Position
		end
	end
	for name, camp in MountainBuilder.Camps do
		MountainBuilder.Markers[name] = camp.Spawn.Position
	end
	local firstRope = folders.FixedRopes:FindFirstChild("IcefallLower")
	local a1 = firstRope and firstRope:FindFirstChild("A1", true)
	if a1 and a1:IsA("BasePart") then
		MountainBuilder.Markers.FirstRope = a1.Position
	end
	for name, pos in MountainBuilder.Markers do
		local m = Instance.new("Part")
		m.Name = name
		m.Anchored = true
		m.CanCollide = false
		m.CanQuery = false
		m.CanTouch = false
		m.Transparency = 1
		m.Size = Vector3.one
		m.Position = pos
		m.Parent = folders.Markers
	end

	-- a spawn for anyone who arrives before their data loads
	local pad = Instance.new("SpawnLocation")
	pad.Name = "BaseCampSpawn"
	pad.Anchored = true
	pad.Size = Vector3.new(6, 1, 6)
	pad.CFrame = MountainBuilder.Spawn * CFrame.new(0, -3.5, 0)
	pad.Transparency = 1
	pad.CanCollide = false
	pad.Neutral = true
	pad.Duration = 0
	pad.Parent = world
	for _, sl in workspace:GetDescendants() do
		if sl:IsA("SpawnLocation") and sl ~= pad then
			sl.Enabled = false
		end
	end
end

return MountainBuilder
