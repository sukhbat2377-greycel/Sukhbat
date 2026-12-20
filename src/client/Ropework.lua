-- Ropes, the way they are used on big mountains.
--
-- Fixed lines: E near a line clips your carabiner on. You can walk freely
-- within the reach of your cowtail; the carabiner slides with you. At each
-- anchor you must clip past it (E): one carabiner stays on the rope the
-- whole time, so you are never unclipped. Where the line is steeper than
-- you can walk, the jumar takes over: hold W to ascend, S to rappel.
-- Clipped in, a slip is caught by the rope.
--
-- Your own rope: with technical tools and crampons you can front-point up
-- ground too steep to walk (W/A/S/D on the face). E places protection
-- (ice screw in ice, picket in snow, piton in rock) and clips your rope to
-- it. Fall, and you drop twice your height above the last piece, then hang
-- on the rope. With no protection in, you just fall.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local State = require(script.Parent.State)
local Sfx = require(script.Parent.Sfx)
local Movement = require(script.Parent.Movement)

local Ropework = {}

local player = Players.LocalPlayer
local R = Config.Rope
local Body = Config.Body
local rng = Random.new()

local humanoid: Humanoid? = nil
local root: BasePart? = nil
local alignPos: AlignPosition? = nil
local alignOri: AlignOrientation? = nil
local tether: Part? = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }

local ropeS = 0 -- distance along the current segment (jumar/rappel)
local faceNormal = Vector3.zAxis
local studsSinceSwing = 0
local busy = false

local STEEP = 38 -- a line steeper than this is climbed on the jumar

--------------------------------------------------------------------------------
-- Rope geometry
--------------------------------------------------------------------------------

local function ropesFolder(): Instance?
	local world = workspace:FindFirstChild("ClimbWorld")
	return world and world:FindFirstChild("FixedRopes")
end

local function anchors(model: Model): { Vector3 }
	local list = {}
	local n = model:GetAttribute("Count") or 0
	for i = 1, n do
		local a = model:FindFirstChild("A" .. i) :: BasePart?
		if a then
			table.insert(list, a.Position)
		end
	end
	return list
end

local function closestOnSegment(p: Vector3, a: Vector3, b: Vector3): (Vector3, number)
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-6 then
		return a, 0
	end
	local t = math.clamp((p - a):Dot(ab) / len2, 0, 1)
	return a + ab * t, t
end

local function nearestRope(p: Vector3): (Model?, number, number)
	local folder = ropesFolder()
	if not folder then
		return nil, 0, math.huge
	end
	local best, bestSeg, bestD = nil, 0, math.huge
	for _, model in folder:GetChildren() do
		if model:IsA("Model") then
			local own = model:GetAttribute("Own")
			if own == nil or own == player.UserId then
				local pts = anchors(model)
				for i = 1, #pts - 1 do
					local c = closestOnSegment(p, pts[i], pts[i + 1])
					local d = (c - p).Magnitude
					if d < bestD then
						best, bestSeg, bestD = model, i, d
					end
				end
			end
		end
	end
	return best, bestSeg, bestD
end

local function segment(): (Vector3?, Vector3?)
	local model = State.Clipped
	if not model then
		return nil, nil
	end
	local pts = anchors(model)
	local i = State.ClipSegment
	return pts[i], pts[i + 1]
end

local function segmentAngle(a: Vector3, b: Vector3): number
	local d = b - a
	local flat = Vector3.new(d.X, 0, d.Z).Magnitude
	return math.deg(math.atan2(math.abs(d.Y), flat))
end

--------------------------------------------------------------------------------
-- Body control while hanging on a rope or on the face
--------------------------------------------------------------------------------

local function hold(on: boolean)
	local h = humanoid
	if not h or not alignPos or not alignOri then
		return
	end
	(alignPos :: AlignPosition).Enabled = on
	;(alignOri :: AlignOrientation).Enabled = on
	h.PlatformStand = on
	if not on then
		h:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

local function place(pos: Vector3, look: Vector3, up: Vector3)
	if alignPos and alignOri then
		(alignPos :: AlignPosition).Position = pos
		;(alignOri :: AlignOrientation).CFrame = CFrame.lookAt(pos, pos + look, up)
	end
end

local function updateTether()
	local t = tether
	if not t or not root then
		return
	end
	local a, b = segment()
	if not a or not b then
		t.Transparency = 1
		return
	end
	local r = root :: BasePart
	local c = closestOnSegment(r.Position, a :: Vector3, b :: Vector3)
	local from = r.Position - Vector3.new(0, 0.6, 0)
	t.Transparency = 0
	t.Size = Vector3.new(0.09, 0.09, math.max(0.1, (c - from).Magnitude))
	t.CFrame = CFrame.lookAt((c + from) / 2, c)
end

--------------------------------------------------------------------------------
-- Clipping
--------------------------------------------------------------------------------

local function clip(model: Model, seg: number)
	if not player:GetAttribute("Item_Harness") then
		State.fire("Message", "You need a harness and carabiners to clip in. (Base Camp depot)", "info")
		return
	end
	State.Clipped = model
	State.ClipSegment = seg
	local a, b = segment()
	if a and b and root then
		local _, t = closestOnSegment((root :: BasePart).Position, a :: Vector3, b :: Vector3)
		ropeS = t * ((b :: Vector3) - (a :: Vector3)).Magnitude
	end
	Sfx.play("Clip")
	State.flag("Clipped")
end

local function unclip()
	if State.Mode == "Jumar" or State.Mode == "Rappel" then
		State.fire("Message", "Unclip here and you fall. Get to easier ground first.", "warn")
		return
	end
	State.Clipped = nil
	Sfx.play("Clip", 0.6)
end

-- Clip past an anchor: takes time, longer with cold hands and a foggy head.
local function changeover(dir: number)
	if busy then
		return
	end
	local model = State.Clipped
	if not model then
		return
	end
	local count = #anchors(model)
	local nextSeg = State.ClipSegment + dir
	if nextSeg < 1 or nextSeg > count - 1 then
		State.fire("Message", if dir > 0 then "End of the line. Unclip when you're on safe ground. (E)" else "Bottom of the line.", "info")
		return
	end
	busy = true
	local frost = player:GetAttribute("Frostbite") or 0
	local slow = 1 + frost / 60 + math.clamp((70 - (player:GetAttribute("SpO2") or 90)) / 30, 0, 1)
	local t = R.ChangeoverTime * slow
	State.Busy = "Clipping past the anchor"
	State.BusyUntil = os.clock() + t
	State.BusyTotal = t
	Sfx.play("Gear", 0.6)
	task.wait(t)
	Sfx.play("Clip")
	State.Busy = nil
	busy = false
	if State.Clipped == model then
		State.ClipSegment = nextSeg
		local a, b = segment()
		ropeS = if dir > 0 or not a or not b then 0 else ((b :: Vector3) - (a :: Vector3)).Magnitude
		State.flag("Changeover")
	end
end

local function atAnchor(): number
	-- +1 at the top of the segment, -1 at the bottom, 0 in between
	local a, b = segment()
	if not a or not b or not root then
		return 0
	end
	local _, t = closestOnSegment((root :: BasePart).Position, a :: Vector3, b :: Vector3)
	local len = ((b :: Vector3) - (a :: Vector3)).Magnitude
	if State.Mode == "Jumar" or State.Mode == "Rappel" then
		t = ropeS / math.max(len, 0.01)
	end
	if t * len > len - 2.5 then
		return 1
	elseif t * len < 2.5 then
		return -1
	end
	return 0
end

--------------------------------------------------------------------------------
-- Leading with your own rope
--------------------------------------------------------------------------------

local function ownRope(): Model?
	local folder = ropesFolder()
	return folder and folder:FindFirstChild("Own_" .. player.UserId) :: Model?
end

local function faceHit(): RaycastResult?
	if not root then
		return nil
	end
	local r = root :: BasePart
	local look = r.CFrame.LookVector
	local dir = Vector3.new(look.X, 0, look.Z)
	if dir.Magnitude < 0.1 then
		return nil
	end
	return workspace:Raycast(r.Position, dir.Unit * 4.5, params)
end

local function placeProtection()
	if busy or not root then
		return
	end
	local hit = workspace:Raycast((root :: BasePart).Position, -faceNormal * 4, params) or faceHit()
	if not hit then
		State.fire("Message", "Nothing to place protection in.", "info")
		return
	end
	busy = true
	State.Busy = "Placing protection"
	State.BusyUntil = os.clock() + R.PlaceTime
	State.BusyTotal = R.PlaceTime
	local pending = hit :: RaycastResult
	Sfx.play(if pending.Material == Enum.Material.Snow then "IcePick" else "Hammer")
	Movement.spend(12)
	task.wait(R.PlaceTime)
	State.Busy = nil
	busy = false
	local index, msg = Remotes.func("PlaceProtection"):InvokeServer(pending.Position, pending.Normal)
	if index then
		Sfx.play("Clip")
		State.OwnPieces = index
		State.flag("Placed")
		State.fire("Message", string.format("%s placed and clipped.", msg or "Piece"), "info")
	elseif msg then
		State.fire("Message", msg, "info")
	end
end

local function enterFace(hit: RaycastResult)
	State.Mode = "Face"
	faceNormal = hit.Normal
	studsSinceSwing = 0
	hold(true)
	local r = root :: BasePart
	place(r.Position, -faceNormal, Vector3.yAxis)
	Sfx.play("IcePick")
	State.flag("FaceClimb")
end

local function leaveFace(topOut: Vector3?)
	State.Mode = "Walk"
	hold(false)
	if topOut and root then
		(root :: BasePart).CFrame = CFrame.new(topOut + Vector3.new(0, 3.2, 0)) * (root :: BasePart).CFrame.Rotation
	end
end

-- A fall off the face: caught by the last piece, or not.
local function faceFall()
	local model = ownRope()
	local pts = if model then anchors(model) else {}
	local r = root :: BasePart
	Sfx.play("Loose")
	if #pts == 0 then
		leaveFace(nil)
		State.Mode = "Fall"
		;(humanoid :: Humanoid):ChangeState(Enum.HumanoidStateType.Freefall)
		State.fire("Message", "Your tools rip. Nothing holds you.", "warn")
		return
	end
	local last = pts[#pts]
	local above = math.max(0, r.Position.Y - last.Y)
	local drop = above * 2 + R.LeadFallStretch
	local hangAt = Vector3.new(r.Position.X, last.Y - above - R.LeadFallStretch, r.Position.Z)
	local impact = math.sqrt(2 * workspace.Gravity * drop)
	Remotes.event("ReportFall"):FireServer(drop * 0.35, impact * 0.5, false)
	State.flag("Caught")
	State.fire("Message", string.format("You fall %d studs. The rope comes tight on your last piece and you swing into the face.", math.floor(drop)), "warn")
	-- now hanging on your own rope: it works like a fixed line
	clip(model :: Model, math.max(1, #pts - 1))
	if #pts == 1 then
		-- one piece: hang straight below it
		State.Mode = "Hang"
		place(hangAt, -faceNormal, Vector3.yAxis)
	else
		State.Mode = "Rappel"
		ropeS = ((pts[#pts] - pts[#pts - 1]).Magnitude)
	end
end

local function updateFace(dt: number)
	local r = root :: BasePart
	local h = humanoid :: Humanoid
	local cap = Movement.capacity()
	-- re-read the surface just in front
	local hit = workspace:Raycast(r.Position + faceNormal * 1.5, -faceNormal * 5, params)
	if not hit then
		-- the face ended: top out onto what is above
		local top = workspace:Raycast(r.Position - faceNormal * 2 + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), params)
		leaveFace(if top then top.Position else nil)
		return
	end
	faceNormal = faceNormal:Lerp(hit.Normal, math.min(1, dt * 4)).Unit
	local slope = math.deg(math.acos(math.clamp(faceNormal.Y, -1, 1)))
	if slope < Config.Walk.MaxSlopeAngle - 6 then
		leaveFace(hit.Position)
		return
	end
	local input = h.MoveDirection
	local cam = workspace.CurrentCamera
	-- map the stick onto the face: forward = up the slope
	local upFace = (Vector3.yAxis - faceNormal * faceNormal.Y).Unit
	local side = upFace:Cross(faceNormal).Unit
	local fwd = 0
	local lat = 0
	if input.Magnitude > 0.1 then
		local camLook = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
		local camRight = cam.CFrame.RightVector * Vector3.new(1, 0, 1)
		fwd = input:Dot(if camLook.Magnitude > 0 then camLook.Unit else Vector3.zAxis)
		lat = input:Dot(if camRight.Magnitude > 0 then camRight.Unit else Vector3.xAxis)
	end
	local surface = if hit.Material == Enum.Material.Glacier or hit.Material == Enum.Material.Ice then "Ice"
		elseif hit.Material == Enum.Material.Snow then "Snow"
		else "Rock"
	local speed = R.FaceSpeed * math.sqrt(cap) * (if surface == "Rock" then 0.7 elseif surface == "Snow" then 0.85 else 1)
	if State.Breath < 8 then
		speed *= 0.15
	end
	if busy then
		speed = 0
	end
	local move = (upFace * fwd - side * lat) * speed * dt
	local moved = move.Magnitude
	local target = hit.Position + faceNormal * 1.6 + move
	place(target, -faceNormal, upFace)
	-- cost and risk of every move
	local upGain = math.max(0, move.Y)
	Movement.spend((Body.BreathCostClimb * 1.6 * upGain + 1.2 * moved) * (Config.Pack.BodyKg + 10) / 78)
	State.Exertion = if moved > 0 then 0.9 else 0.35
	studsSinceSwing += moved
	if studsSinceSwing > 1.3 then
		studsSinceSwing = 0
		Sfx.play(if surface == "Rock" then "StepHard" else "IcePick", 0.7)
	end
	local risk = (R.FaceSlipPerStud[surface] or 0.01) * moved
	risk *= 1 + math.clamp((65 - (player:GetAttribute("SpO2") or 90)) / 15, 0, 2)
	risk *= 1 + 2 * (player:GetAttribute("HACE") or 0) / 100
	if State.Breath <= 0 then
		risk += 0.02 * dt -- pumped and gasping on your tools
	end
	if rng:NextNumber() < risk then
		faceFall()
		return
	end
	-- step back down onto easy ground
	if fwd < -0.3 then
		local below = workspace:Raycast(r.Position, Vector3.new(0, -4, 0), params)
		if below and math.deg(math.acos(math.clamp(below.Normal.Y, -1, 1))) < 40 then
			leaveFace(nil)
		end
	end
end

--------------------------------------------------------------------------------
-- Jumar and rappel on a fixed line
--------------------------------------------------------------------------------

local function bodyOnRope(a: Vector3, b: Vector3, s: number): (Vector3, Vector3, Vector3)
	local dir = (b - a).Unit
	local p = a + dir * s
	local hit = workspace:Raycast(p + Vector3.new(0, 3, 0), Vector3.new(0, -8, 0), params)
	local n = if hit then hit.Normal else Vector3.yAxis
	local base = if hit then hit.Position else p - Vector3.new(0, 1.3, 0)
	local pos = base + n * 1.6 + Vector3.new(0, 1.2, 0)
	local up = (dir - n * dir:Dot(n))
	up = if up.Magnitude > 0.01 then up.Unit else Vector3.yAxis
	return pos, -n, up
end

local function updateRope(dt: number)
	local a, b = segment()
	if not a or not b then
		hold(false)
		State.Mode = "Walk"
		return
	end
	local h = humanoid :: Humanoid
	local len = ((b :: Vector3) - (a :: Vector3)).Magnitude
	local input = h.MoveDirection
	local cam = workspace.CurrentCamera
	local look = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
	local ropeFlat = ((b :: Vector3) - (a :: Vector3)) * Vector3.new(1, 0, 1)
	local along = 0
	if input.Magnitude > 0.1 and ropeFlat.Magnitude > 0.01 then
		along = input:Dot(ropeFlat.Unit)
		if math.abs(along) < 0.2 and look.Magnitude > 0 then
			along = input:Dot(look.Unit)
		end
	end
	local cap = Movement.capacity()
	local rise = ((b :: Vector3).Y - (a :: Vector3).Y) / math.max(len, 0.01)
	if busy then
		along = 0
	end
	if along > 0.2 then
		State.Mode = "Jumar"
		local speed = R.JumarSpeed * math.sqrt(cap)
		if State.Breath < 10 then
			speed *= 0.15
		end
		local ds = speed * dt
		ropeS = math.min(len, ropeS + ds)
		Movement.spend((Body.BreathCostClimb * 1.25 * ds * math.max(rise, 0.2) + 0.4 * ds))
		State.Exertion = 0.85
	elseif along < -0.2 then
		State.Mode = "Rappel"
		local ds = R.RappelSpeed * dt
		ropeS = math.max(0, ropeS - ds)
		Movement.spend(0.6 * ds)
		State.Exertion = 0.35
	else
		State.Exertion = 0.2
	end
	local pos, look2, up = bodyOnRope(a :: Vector3, b :: Vector3, ropeS)
	place(pos, look2, up)
	-- the line eases off: walk again
	if segmentAngle(a :: Vector3, b :: Vector3) < STEEP - 4 then
		hold(false)
		State.Mode = "Walk"
	end
end

--------------------------------------------------------------------------------
-- Input
--------------------------------------------------------------------------------

local function onE()
	if busy or not root then
		return
	end
	local mode = State.Mode
	if mode == "Face" then
		task.spawn(placeProtection)
		return
	end
	if mode == "Hang" then
		-- lower off: let the rope run through the piece to the ground
		hold(false)
		State.Mode = "Walk"
		State.Clipped = nil
		State.fire("Message", "You lower yourself back down the rope.", "info")
		return
	end
	if State.Clipped then
		local at = atAnchor()
		if at ~= 0 then
			local a, b = segment()
			local count = #anchors(State.Clipped :: Model)
			local lastEnd = at > 0 and State.ClipSegment >= count - 1
			local firstEnd = at < 0 and State.ClipSegment <= 1
			if not lastEnd and not firstEnd and a and b then
				task.spawn(changeover, at)
				return
			end
		end
		unclip()
		return
	end
	local model, seg, d = nearestRope((root :: BasePart).Position)
	if model and d <= R.ClipRadius then
		clip(model, seg)
		State.fire("Message", "Clipped into the fixed line.", "info")
	end
end

local function onSpace()
	-- step onto a steep face with tools
	if State.Mode ~= "Walk" and State.Mode ~= "Hang" then
		return false
	end
	if not (player:GetAttribute("Item_Tools") and player:GetAttribute("Item_Crampons") and player:GetAttribute("Item_IceAxe")) then
		return false
	end
	local hit = faceHit()
	if not hit then
		return false
	end
	local slope = math.deg(math.acos(math.clamp(hit.Normal.Y, -1, 1)))
	if slope < Config.Walk.MaxSlopeAngle - 4 then
		return false
	end
	if State.Mode == "Hang" then
		State.Clipped = nil
	end
	enterFace(hit)
	return true
end

local function bindCharacter(char: Model)
	humanoid = char:WaitForChild("Humanoid") :: Humanoid
	root = char:WaitForChild("HumanoidRootPart") :: BasePart
	local r = root :: BasePart
	local att = Instance.new("Attachment")
	att.Name = "RopeAttachment"
	att.Parent = r
	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.MaxForce = 1e6
	ap.Responsiveness = 45
	ap.Enabled = false
	ap.Parent = r
	alignPos = ap
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = 1e6
	ao.Responsiveness = 30
	ao.Enabled = false
	ao.Parent = r
	alignOri = ao
	if tether then
		tether:Destroy()
	end
	local t = Instance.new("Part")
	t.Name = "Cowtail"
	t.Anchored = true
	t.CanCollide = false
	t.CanQuery = false
	t.CanTouch = false
	t.Material = Enum.Material.Fabric
	t.Color = Color3.fromRGB(230, 120, 30)
	t.Transparency = 1
	t.Parent = workspace.CurrentCamera
	tether = t
	busy = false
	State.Clipped = nil
end

function Ropework.start()
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
	player.CharacterAdded:Connect(bindCharacter)

	-- E also triggers tent, depot and mess prompts; don't clip at the same time
	local promptsShown = 0
	local ProximityPromptService = game:GetService("ProximityPromptService")
	ProximityPromptService.PromptShown:Connect(function()
		promptsShown += 1
	end)
	ProximityPromptService.PromptHidden:Connect(function()
		promptsShown = math.max(0, promptsShown - 1)
	end)
	ContextActionService:BindAction("ClimbRope", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			if promptsShown == 0 or State.Clipped or State.Mode ~= "Walk" then
				onE()
			end
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.E)

	UserInputService.JumpRequest:Connect(function()
		onSpace()
	end)

	RunService.Heartbeat:Connect(function(dt)
		if not humanoid or not root or (humanoid :: Humanoid).Health <= 0 then
			return
		end
		local r = root :: BasePart
		local mode = State.Mode
		if mode == "Face" then
			updateFace(dt)
		elseif mode == "Hang" then
			State.Exertion = 0.2
		elseif State.Clipped then
			local a, b = segment()
			if a and b then
				local steep = segmentAngle(a :: Vector3, b :: Vector3) >= STEEP
				if mode == "Jumar" or mode == "Rappel" then
					updateRope(dt)
				elseif mode == "Walk" and steep and (humanoid :: Humanoid).MoveDirection.Magnitude > 0.1 then
					-- step onto the steep line: the jumar takes the weight
					local _, t = closestOnSegment(r.Position, a :: Vector3, b :: Vector3)
					ropeS = t * ((b :: Vector3) - (a :: Vector3)).Magnitude
					State.Mode = "Jumar"
					hold(true)
					State.flag("Jumar")
				elseif mode == "Walk" then
					-- the cowtail keeps you within reach of the line
					local c = closestOnSegment(r.Position, a :: Vector3, b :: Vector3)
					local off = r.Position - c
					if off.Magnitude > R.Leash then
						r.CFrame = CFrame.new(c + off.Unit * R.Leash) * r.CFrame.Rotation
						r.AssemblyLinearVelocity *= 0.3
					end
				end
			end
			-- hint at anchors
			local at = atAnchor()
			if at ~= 0 and not busy then
				local count = #anchors(State.Clipped :: Model)
				if (at > 0 and State.ClipSegment < count - 1) or (at < 0 and State.ClipSegment > 1) then
					State.Hint = "Anchor. E: clip past it"
				elseif at > 0 then
					State.Hint = "End of the fixed line. E: unclip"
				end
			end
		elseif mode == "Walk" and (humanoid :: Humanoid).MoveDirection.Magnitude > 0.1 then
			-- walking into a steep face with tools: offer to climb it
			local hit = faceHit()
			if hit and math.deg(math.acos(math.clamp(hit.Normal.Y, -1, 1))) > Config.Walk.MaxSlopeAngle then
				if player:GetAttribute("Item_Tools") and player:GetAttribute("Item_Crampons") then
					State.Hint = "Too steep to walk. Space: front-point up it with your tools"
				else
					State.Hint = "Too steep to walk. Find a fixed line, or bring technical tools"
				end
			end
		end
		updateTether()
	end)
end

return Ropework
