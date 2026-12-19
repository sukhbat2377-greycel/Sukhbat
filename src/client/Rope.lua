-- Solo rope system. Tie in at a belay station, clip bolts or your own
-- pieces as you go. The rope pays out while you climb and locks when you
-- fall, so a fall is caught by the last piece you clipped:
-- you drop twice your distance above it, plus slack.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local State = require(script.Parent.State)

local Rope = {}

local root: BasePart? = nil
local rootAttachment: Attachment? = nil
local liveRope: RopeConstraint? = nil
local anchors: { BasePart } = {} -- belay first, then each clipped piece
local segments: { Instance } = {}
local locked = false

local ROPE_COLOR = Color3.fromRGB(200, 60, 50)

local function clipAttachment(anchor: BasePart): Attachment
	local att = anchor:FindFirstChild("Clip")
	if att and att:IsA("Attachment") then
		return att
	end
	local a = Instance.new("Attachment")
	a.Name = "Clip"
	a.Parent = anchor
	return a
end

local function clearVisuals()
	for _, s in segments do
		s:Destroy()
	end
	segments = {}
	if liveRope then
		liveRope:Destroy()
		liveRope = nil
	end
end

local function lastAnchor(): BasePart?
	return anchors[#anchors]
end

-- rope already used between the belay and the last piece
local function fixedLength(): number
	local total = 0
	for i = 2, #anchors do
		total += (anchors[i].Position - anchors[i - 1].Position).Magnitude
	end
	return total
end

local function rebuildLive()
	if liveRope then
		liveRope:Destroy()
		liveRope = nil
	end
	local last = lastAnchor()
	if not last or not rootAttachment or not root then
		return
	end
	local r = Instance.new("RopeConstraint")
	r.Name = "ClimbRope"
	r.Attachment0 = clipAttachment(last)
	r.Attachment1 = rootAttachment
	r.Visible = true
	r.Color = BrickColor.new(ROPE_COLOR)
	r.Thickness = 0.14
	r.Length = (last.Position - root.Position).Magnitude + Config.Rope.Slack
	r.Restitution = 0.15
	r.Parent = rootAttachment
	liveRope = r
end

local function addSegment(a: BasePart, b: BasePart)
	-- purely visual: both parts are anchored, so this rope only draws
	local r = Instance.new("RopeConstraint")
	r.Attachment0 = clipAttachment(a)
	r.Attachment1 = clipAttachment(b)
	r.Visible = true
	r.Color = BrickColor.new(ROPE_COLOR)
	r.Thickness = 0.12
	r.Length = (a.Position - b.Position).Magnitude + 0.6
	r.Parent = workspace.CurrentCamera
	table.insert(segments, r)
end

function Rope.setup(char: Model)
	Rope.untie(true)
	root = char:WaitForChild("HumanoidRootPart") :: BasePart
	local att = Instance.new("Attachment")
	att.Name = "ClimbHarness"
	att.Position = Vector3.new(0, -0.6, 0.3)
	att.Parent = root
	rootAttachment = att
end

function Rope.isTiedIn(): boolean
	return #anchors > 0
end

function Rope.tieIn(belay: BasePart)
	clearVisuals()
	anchors = { belay }
	locked = false
	rebuildLive()
	State.TiedIn = true
	State.flag("TiedIn")
end

function Rope.clip(anchor: BasePart): boolean
	if #anchors == 0 then
		return false
	end
	if table.find(anchors, anchor) then
		return false
	end
	addSegment(anchors[#anchors], anchor)
	table.insert(anchors, anchor)
	rebuildLive()
	return true
end

function Rope.untie(silent: boolean?)
	clearVisuals()
	anchors = {}
	locked = false
	State.TiedIn = false
	State.RopeUsed = 0
	if not silent then
		State.fire("Message", "You untie from the rope.", "info")
	end
end

function Rope.isClipped(anchor: BasePart): boolean
	return table.find(anchors, anchor) ~= nil
end

function Rope.lastAnchorPosition(): Vector3?
	local last = lastAnchor()
	return last and last.Position
end

-- How much rope a climber at `position` would need.
function Rope.usedAt(position: Vector3): number
	local last = lastAnchor()
	if not last then
		return 0
	end
	return fixedLength() + (position - last.Position).Magnitude
end

function Rope.setLocked(on: boolean)
	locked = on
end

function Rope.isLocked(): boolean
	return locked
end

-- Change the live length while hanging (ascend / lower). Returns the new length.
function Rope.adjust(delta: number): number
	if not liveRope then
		return 0
	end
	local maxLive = Config.Rope.Length - fixedLength()
	liveRope.Length = math.clamp(liveRope.Length + delta, 1.5, math.max(1.5, maxLive))
	return liveRope.Length
end

function Rope.liveLength(): number
	return liveRope and liveRope.Length or 0
end

-- Distance from the last piece to the harness.
function Rope.distance(): number
	local last = lastAnchor()
	if not last or not root then
		return 0
	end
	return (last.Position - root.Position).Magnitude
end

function Rope.update()
	local last = lastAnchor()
	if not last or not root then
		return
	end
	if not last.Parent then
		-- our piece was cleaned or removed
		Rope.untie()
		return
	end
	if not liveRope or not liveRope.Parent then
		rebuildLive()
	end
	local used = Rope.usedAt(root.Position)
	State.RopeUsed = used
	State.RopeLength = Config.Rope.Length
	if not locked and liveRope then
		-- pay out rope as the climber moves
		local maxLive = Config.Rope.Length - fixedLength()
		liveRope.Length = math.min((last.Position - root.Position).Magnitude + Config.Rope.Slack, maxLive)
	end
	if State.Mode == "Ground" and used > Config.Rope.Length - 3 then
		Rope.untie()
	end
end

return Rope
