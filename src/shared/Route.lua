-- The route up the Kharaan Spire, from Base Camp to the summit.
-- Shared by the terrain builder (which carves the mountain around it) and
-- the client (which names where you are).
--
-- The line follows the classic shape of a big Himalayan normal route:
-- moraine, a crevassed icefall, a glacier basin, a steep ice face with a
-- rock band, a high windswept col, a snow slope to a shoulder, and a
-- corniced summit ridge with one short vertical step.
--
-- Coordinates are local to Config.WorldOrigin: +Z leads up the mountain.
-- x = route centre, y = height of the trail, w = width of the valley floor,
-- wall = how far the walls on each side rise above the trail,
-- ridge = 1 where the ground falls away on both sides (a ridge).

local Config = require(script.Parent.Config)

export type Point = { z: number, x: number, y: number, w: number, wall: number, ridge: number }

local P: { Point } = {
	{ z = -700, x = 0, y = -60, w = 340, wall = 260, ridge = 0 },
	{ z = -150, x = 0, y = -8, w = 300, wall = 260, ridge = 0 },
	{ z = 0, x = 0, y = 0, w = 280, wall = 280, ridge = 0 }, -- Base Camp
	{ z = 140, x = -10, y = 6, w = 220, wall = 300, ridge = 0 },
	{ z = 360, x = -40, y = 40, w = 150, wall = 380, ridge = 0 }, -- foot of the icefall
	{ z = 620, x = 20, y = 180, w = 170, wall = 430, ridge = 0 },
	{ z = 890, x = -10, y = 328, w = 180, wall = 470, ridge = 0 },
	{ z = 920, x = -10, y = 332, w = 230, wall = 480, ridge = 0 }, -- Camp 1
	{ z = 1010, x = -10, y = 338, w = 260, wall = 520, ridge = 0 },
	{ z = 1300, x = 30, y = 440, w = 300, wall = 600, ridge = 0 }, -- the basin
	{ z = 1540, x = 10, y = 556, w = 280, wall = 560, ridge = 0 },
	{ z = 1580, x = 10, y = 560, w = 280, wall = 520, ridge = 0 }, -- Camp 2
	{ z = 1630, x = 10, y = 566, w = 520, wall = 360, ridge = 0 }, -- bergschrund, foot of the face
	{ z = 1840, x = 0, y = 812, w = 600, wall = 300, ridge = 0 }, -- the face (48 degrees)
	{ z = 1872, x = 0, y = 818, w = 600, wall = 300, ridge = 0 }, -- Camp 3 ledge
	{ z = 2000, x = -10, y = 978, w = 560, wall = 260, ridge = 0 }, -- the yellow rock band
	{ z = 2440, x = -40, y = 1158, w = 360, wall = 200, ridge = 0 }, -- traverse to the col
	{ z = 2500, x = -40, y = 1166, w = 240, wall = 150, ridge = 0 }, -- Camp 4, the col
	{ z = 2580, x = -40, y = 1170, w = 240, wall = 150, ridge = 0 },
	{ z = 2850, x = -20, y = 1352, w = 120, wall = 60, ridge = 0.4 }, -- snow slope to the shoulder
	{ z = 2880, x = -20, y = 1356, w = 30, wall = 0, ridge = 1 }, -- the shoulder
	{ z = 3080, x = 0, y = 1380, w = 10, wall = 0, ridge = 1 }, -- summit ridge
	{ z = 3090, x = 0, y = 1381, w = 10, wall = 0, ridge = 1 },
	{ z = 3098, x = 0, y = 1408, w = 10, wall = 0, ridge = 1 }, -- the step
	{ z = 3190, x = 6, y = 1415, w = 14, wall = 0, ridge = 1 }, -- summit
	{ z = 3260, x = 10, y = 1398, w = 30, wall = 0, ridge = 1 },
	{ z = 3600, x = 30, y = 900, w = 200, wall = 0, ridge = 0.6 },
	{ z = 4000, x = 40, y = 520, w = 400, wall = 0, ridge = 0.2 },
}

local Route = {}
Route.Points = P

-- Linear interpolation of every field at height-line position z.
function Route.at(z: number): Point
	if z <= P[1].z then
		return P[1]
	end
	for i = 1, #P - 1 do
		local a, b = P[i], P[i + 1]
		if z <= b.z then
			local t = (z - a.z) / (b.z - a.z)
			return {
				z = z,
				x = a.x + (b.x - a.x) * t,
				y = a.y + (b.y - a.y) * t,
				w = a.w + (b.w - a.w) * t,
				wall = a.wall + (b.wall - a.wall) * t,
				ridge = a.ridge + (b.ridge - a.ridge) * t,
			}
		end
	end
	return P[#P]
end

-- Named places along the way. Camps are where tents can be pitched.
export type Place = { Name: string, Short: string, Z: number, Camp: boolean?, Summit: boolean? }
Route.Places = {
	{ Name = "Base Camp", Short = "BC", Z = 0, Camp = true },
	{ Name = "Icefall", Short = "Icefall", Z = 360 },
	{ Name = "Camp 1", Short = "C1", Z = 950, Camp = true },
	{ Name = "Glacier basin", Short = "Basin", Z = 1020 },
	{ Name = "Camp 2", Short = "C2", Z = 1570, Camp = true },
	{ Name = "Ice face", Short = "Face", Z = 1630 },
	{ Name = "Camp 3", Short = "C3", Z = 1858, Camp = true },
	{ Name = "Yellow Band", Short = "Band", Z = 1890 },
	{ Name = "Traverse", Short = "Traverse", Z = 2000 },
	{ Name = "Camp 4", Short = "C4", Z = 2530, Camp = true },
	{ Name = "Snow slope", Short = "Slope", Z = 2590 },
	{ Name = "The Shoulder", Short = "Shoulder", Z = 2860 },
	{ Name = "Summit ridge", Short = "Ridge", Z = 2900 },
	{ Name = "Kharaan Step", Short = "Step", Z = 3085 },
	{ Name = "Summit", Short = "Summit", Z = 3170, Summit = true },
} :: { Place }

function Route.placeAt(localZ: number): Place
	local found = Route.Places[1]
	for _, p in Route.Places do
		if localZ >= p.Z - 10 then
			found = p
		end
	end
	return found
end

function Route.meters(worldY: number): number
	return Config.BaseCampMeters + (worldY - Config.WorldOrigin.Y) * Config.MetersPerStud
end

function Route.localZ(worldPos: Vector3): number
	return worldPos.Z - Config.WorldOrigin.Z
end

return Route
