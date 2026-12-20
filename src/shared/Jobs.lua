-- Work for the expedition, posted on the board outside the expedition
-- office at Base Camp. This is how the mountain really gets stocked: loads
-- of rope, food, tents and oxygen carried up camp by camp, rotations to
-- acclimatize, and the old bottles and rubbish carried back down.
--
-- Pay is in rupees (Rs). Rupees buy lighter gear at the outfitter. They
-- are earned only by climbing, never sold for Robux.

export type Job = {
	Id: string,
	Title: string,
	Text: string,
	Kind: "Carry" | "Rotation" | "Cleanup",
	To: string, -- camp name (Carry: deliver there; Rotation: touch it, then come back)
	Kg: number, -- load you carry while the job is on
	Pay: number,
	MinBest: number, -- metres you must have reached before you are offered it
	Count: number?, -- Cleanup: how many old bottles to bring down
}

local Jobs = {}

Jobs.RotationSeconds = 240 -- the board changes every 4 minutes
Jobs.Offers = 4

Jobs.Pool = {
	{ Id = "C1Rope", Title = "Rope and pickets to Camp 1", Text = "Two coils of fixing rope and a bundle of pickets for the team above the icefall.", Kind = "Carry", To = "Camp 1", Kg = 8, Pay = 300, MinBest = 0 },
	{ Id = "C1Food", Title = "Food barrel to Camp 1", Text = "Rice, lentils, noodles and tea for the Camp 1 kitchen.", Kind = "Carry", To = "Camp 1", Kg = 10, Pay = 340, MinBest = 0 },
	{ Id = "C1Ladder", Title = "Ladder section to the icefall team", Text = "A 3 m aluminium ladder section. Awkward, not heavy. Take it to Camp 1.", Kind = "Carry", To = "Camp 1", Kg = 6, Pay = 260, MinBest = 0 },
	{ Id = "Rot1", Title = "Rotation: touch Camp 1", Text = "Climb high, sleep low. Reach Camp 1 and come back down to Base Camp.", Kind = "Rotation", To = "Camp 1", Kg = 0, Pay = 220, MinBest = 0 },
	{ Id = "C2Oxygen", Title = "Oxygen to Camp 2", Text = "Two full bottles for the summit push. Leave them at Camp 2.", Kind = "Carry", To = "Camp 2", Kg = 8, Pay = 620, MinBest = 5900 },
	{ Id = "C2Tent", Title = "Kitchen tent to Camp 2", Text = "The Camp 2 kitchen blew away. Carry up a new one.", Kind = "Carry", To = "Camp 2", Kg = 9, Pay = 600, MinBest = 5900 },
	{ Id = "Rot2", Title = "Rotation: touch Camp 2", Text = "Spend time high to acclimatize. Reach Camp 2, then return to Base Camp.", Kind = "Rotation", To = "Camp 2", Kg = 0, Pay = 480, MinBest = 5900 },
	{ Id = "C3Tent", Title = "Tents to Camp 3", Text = "Two small tents for the ledge on the face. Every gram counts up there.", Kind = "Carry", To = "Camp 3", Kg = 6, Pay = 900, MinBest = 6400 },
	{ Id = "C4Oxygen", Title = "Stock Camp 4", Text = "Oxygen for the high camp on the col. The hardest carry on the mountain.", Kind = "Carry", To = "Camp 4", Kg = 7, Pay = 1400, MinBest = 7000 },
	{ Id = "Clean2", Title = "Clean the mountain", Text = "Find 2 empty oxygen bottles left on the route and carry them down to Base Camp.", Kind = "Cleanup", To = "Base Camp", Kg = 0, Pay = 360, MinBest = 0, Count = 2 },
	{ Id = "Clean4", Title = "Big clean-up", Text = "Bring down 4 old bottles from the high camps. The mountain will thank you.", Kind = "Cleanup", To = "Base Camp", Kg = 0, Pay = 900, MinBest = 6400, Count = 4 },
} :: { Job }

Jobs.ById = {} :: { [string]: Job }
for _, j in Jobs.Pool do
	Jobs.ById[j.Id] = j
end

Jobs.SummitPay = 2000 -- a summit pays a bonus
Jobs.OldBottleKg = 3.2 -- an empty bottle still weighs something

-- Which jobs are on the board for a rotation. Same for everyone on the
-- server; filtered per climber by how high they have been.
function Jobs.board(rotation: number): { Job }
	local rng = Random.new(rotation * 7919 + 17)
	local pool = table.clone(Jobs.Pool)
	local out = {}
	while #out < Jobs.Offers + 3 and #pool > 0 do
		table.insert(out, table.remove(pool, rng:NextInteger(1, #pool)))
	end
	return out
end

function Jobs.rotation(serverTime: number): number
	return math.floor(serverTime / Jobs.RotationSeconds)
end

function Jobs.offersFor(rotation: number, best: number): { Job }
	local out = {}
	for _, j in Jobs.board(rotation) do
		if best >= j.MinBest and #out < Jobs.Offers then
			table.insert(out, j)
		end
	end
	return out
end

return Jobs
