-- The climbing itself: grabbing holds, moving one hand at a time, stamina
-- and grip, mantling onto ledges, jumping for holds, ice axes, letting go,
-- falling, and hanging on the rope.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local HoldTypes = require(Shared.HoldTypes)
local Remotes = require(Shared.Remotes)
local State = require(script.Parent.State)
local Rig = require(script.Parent.Rig)
local Rope = require(script.Parent.Rope)

local ClimbController = {}

local player = Players.LocalPlayer
local C = Config.Climb
local S = Config.Stamina

local reportFall = Remotes.event("ReportFall")
local clipAnchorRemote = Remotes.event("ClipAnchor")
local useChalk = Remotes.event("UseChalk")
local treatInjury = Remotes.event("TreatInjury")
local placeProtection = Remotes.func("PlaceProtection")

type Grip = {
	Position: Vector3,
	Normal: Vector3,
	Quality: number,
	Type: string,
	Part: BasePart?,
	Mantle: boolean?,
	MantleTarget: Vector3?,
}

local character: Model? = nil
local humanoid: Humanoid? = nil
local root: BasePart? = nil
local alignPos: AlignPosition? = nil
local alignOri: AlignOrientation? = nil

local hands: { [string]: Grip? } = { Left = nil, Right = nil }
local handPos: { [string]: Vector3 } = { Left = Vector3.zero, Right = Vector3.zero }
local lastNormal = Vector3.new(0, 0, -1)
local lastMoved = "Right"

local move: any = nil -- active hand move
local mantle: any = nil -- active mantle
local busy: any = nil -- { kind, side, grip, untilTime, done }
local restHeld = false
local slipTimer = 0
local airborneMaxY: number? = nil
local fallMaxSpeed = 0
local hintUntil = 0
local reachCooldown = 0
local shake = 0
local gustCooldown = 0
local restTime = 0
local mantleBodyCF: CFrame? = nil
local promptsShown = 0
local ankleConnection: RBXScriptConnection? = nil

local world: Folder? = nil
local holdParams = OverlapParams.new()
holdParams.FilterType = Enum.RaycastFilterType.Include
local anchorParams = OverlapParams.new()
anchorParams.FilterType = Enum.RaycastFilterType.Include
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Include

local controls: any = nil
local function getControls()
	if controls then
		return controls
	end
	local ok, result = pcall(function()
		local module = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 5)
		return require(module :: ModuleScript):GetControls()
	end)
	if ok then
		controls = result
	end
	return controls
end

local function other(side: string): string
	return if side == "Left" then "Right" else "Left"
end

local function gear(name: string): any
	return player:GetAttribute("Gear_" .. name)
end

local function message(text: string, kind: string?)
	State.fire("Message", text, kind or "info")
end

local function hint(text: string)
	if os.clock() > hintUntil then
		hintUntil = os.clock() + 1.2
		message(text, "hint")
	end
end

--------------------------------------------------------------------------------
-- World queries
--------------------------------------------------------------------------------

local function bindWorld()
	world = workspace:WaitForChild("ClimbWorld") :: Folder
	local w = world :: Folder
	holdParams.FilterDescendantsInstances = { w:WaitForChild("Holds") }
	anchorParams.FilterDescendantsInstances = { w:WaitForChild("Anchors"), w:WaitForChild("Placed") }
	wallParams.FilterDescendantsInstances = { w:WaitForChild("Walls"), w:WaitForChild("Tutorial") }
end

local function gripFromPart(p: BasePart): Grip
	local n = p.CFrame.LookVector
	local out = if (p :: any).Shape == Enum.PartType.Ball then p.Size.X * 0.45 else p.Size.Z * 0.5
	local target = p:GetAttribute("MantleTarget")
	return {
		Position = p.Position + n * out,
		Normal = n,
		Quality = p:GetAttribute("Quality") or 0.6,
		Type = p:GetAttribute("HoldType") or "Edge",
		Part = p,
		Mantle = p:GetAttribute("Mantle") == true,
		MantleTarget = if typeof(target) == "Vector3" then target else nil,
	}
end

local function holdsNear(position: Vector3, radius: number): { BasePart }
	return workspace:GetPartBoundsInRadius(position, radius, holdParams)
end

local function iceAt(position: Vector3, normal: Vector3): Grip?
	local result = workspace:Raycast(position + normal * 2.5, -normal * 6, wallParams)
	if not result then
		return nil
	end
	local inst = result.Instance
	if inst:GetAttribute("Surface") ~= "Ice" and result.Material ~= Enum.Material.Glacier then
		return nil
	end
	return {
		Position = result.Position + result.Normal * 0.35,
		Normal = result.Normal,
		Quality = HoldTypes.Ice.Quality,
		Type = "Ice",
		Part = nil,
	}
end

local function frame(): (Vector3, Vector3, Vector3)
	local sum = Vector3.zero
	for _, g in hands do
		sum += g.Normal
	end
	if move then
		sum += move.to.Normal
	end
	if busy and busy.grip then
		sum += busy.grip.Normal
	end
	if sum.Magnitude > 0.1 then
		lastNormal = sum.Unit
	end
	local n = lastNormal
	local u = Vector3.yAxis - n * n.Y
	u = if u.Magnitude > 0.05 then u.Unit else Vector3.zAxis
	local right = (-n):Cross(u)
	return n, u, right
end

local function steepness(n: Vector3): number
	return math.clamp(1 - n.Y * 1.8, 0.45, 2.4)
end

local function heightNow(): number
	return if root then root.Position.Y - Config.WorldOrigin.Y else 0
end

--------------------------------------------------------------------------------
-- Character physics helpers
--------------------------------------------------------------------------------

local function ensureAligns()
	if alignPos and alignPos.Parent then
		return
	end
	local r = root :: BasePart
	local att = Instance.new("Attachment")
	att.Name = "ClimbAlign"
	att.Parent = r

	local ap = Instance.new("AlignPosition")
	ap.Name = "ClimbAlignPosition"
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.MaxForce = 1e6
	ap.MaxVelocity = 60
	ap.Responsiveness = 28
	ap.Enabled = false
	ap.Parent = r
	alignPos = ap

	local ao = Instance.new("AlignOrientation")
	ao.Name = "ClimbAlignOrientation"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = 1e6
	ao.Responsiveness = 30
	ao.Enabled = false
	ao.Parent = r
	alignOri = ao
end

local function setAligned(on: boolean)
	ensureAligns()
	local hum = humanoid :: Humanoid
	;(alignPos :: AlignPosition).Enabled = on
	;(alignOri :: AlignOrientation).Enabled = on
	hum.PlatformStand = on
	hum.AutoRotate = not on
	Rig.setEnabled(on)
end

local function enterClimb(left: Grip, right: Grip)
	hands.Left = left
	hands.Right = right
	handPos.Left = left.Position
	handPos.Right = right.Position
	move = nil
	mantle = nil
	busy = nil
	slipTimer = 0
	airborneMaxY = nil
	State.Mode = "Climbing"
	State.HoldName = left.Type
	Rope.setLocked(false)
	setAligned(true)
	State.flag("Grabbed")
	if left.Type == "Ice" then
		State.flag("IceClimbed")
	end
end

local function letGo(reason: string?)
	if State.Mode ~= "Climbing" and State.Mode ~= "Mantling" and State.Mode ~= "Hanging" then
		return
	end
	local n = frame()
	hands.Left = nil
	hands.Right = nil
	move = nil
	mantle = nil
	busy = nil
	setAligned(false)
	State.Mode = "Falling"
	State.Slipping = false
	local r = root :: BasePart
	r.AssemblyLinearVelocity = n * 3
	;(humanoid :: Humanoid):ChangeState(Enum.HumanoidStateType.Freefall)
	airborneMaxY = r.Position.Y
	fallMaxSpeed = 0
	if Rope.isTiedIn() then
		Rope.setLocked(true)
	end
	if reason == "slip" then
		message("Your fingers open.", "warn")
	end
	State.flag("LetGo")
end

--------------------------------------------------------------------------------
-- Grabbing
--------------------------------------------------------------------------------

local function pickPair(list: { BasePart }, center: Vector3): (Grip?, Grip?)
	if #list == 0 then
		return nil, nil
	end
	table.sort(list, function(a, b)
		return (a.Position - center).Magnitude < (b.Position - center).Magnitude
	end)
	local first = gripFromPart(list[1])
	local second: Grip? = nil
	local bestScore = -math.huge
	for i = 2, #list do
		local g = gripFromPart(list[i])
		local d = g.Position - first.Position
		local dist = d.Magnitude
		if dist >= C.MinHandSpan and dist <= C.MaxHandSpan * 0.8 then
			local score = -math.abs(dist - 2) - math.abs(d.Y) * 0.6 + g.Quality
			if score > bestScore then
				bestScore = score
				second = g
			end
		end
	end
	second = second or first
	-- left / right by the wall's own right vector
	local n = first.Normal
	local u = (Vector3.yAxis - n * n.Y).Unit
	local right = (-n):Cross(u)
	local s = second :: Grip
	if first.Position:Dot(right) <= s.Position:Dot(right) then
		return first, s
	end
	return s, first
end

local function tryGrab()
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local mode = State.Mode
	if mode == "Climbing" or mode == "Mantling" or busy then
		return
	end
	local r = root :: BasePart
	local center = r.Position + Vector3.new(0, 1.5, 0)
	local radius = C.GrabRadius
	if mode == "Falling" then
		if State.Stamina < 20 then
			hint("Too tired to catch the rock.")
			return
		end
		radius = 3.5
	end
	local left, right = pickPair(holdsNear(center, radius), center)
	if not left and gear("IceAxes") then
		-- swing both axes into ice in front of you
		local look = r.CFrame.LookVector
		local result = workspace:Raycast(r.Position, look * 6, wallParams)
		if result and (result.Instance:GetAttribute("Surface") == "Ice" or result.Material == Enum.Material.Glacier) then
			local n = result.Normal
			local u = (Vector3.yAxis - n * n.Y).Unit
			local rightV = (-n):Cross(u)
			local base = result.Position + u * 1.8
			left = iceAt(base - rightV * 0.9, n)
			right = iceAt(base + rightV * 0.9, n)
		end
	end
	if not left or not right then
		if mode ~= "Falling" and promptsShown == 0 then
			hint("Nothing to grab here.")
		end
		return
	end
	if mode == "Falling" then
		State.Stamina -= 20
		message("You snatch at the rock and hold.", "warn")
		-- the catch still hurts if you fell far
		if airborneMaxY and airborneMaxY - r.Position.Y > Config.Fall.BruiseDistance then
			reportFall:FireServer((airborneMaxY - r.Position.Y) * 0.5, 1, nil)
		end
	end
	enterClimb(left :: Grip, right :: Grip)
end

--------------------------------------------------------------------------------
-- Reaching
--------------------------------------------------------------------------------

local function findTarget(fromPos: Vector3, anchorPos: Vector3, d: Vector3, span: number, movingGrip: Grip?, otherGrip: Grip?, minAlong: number): Grip?
	local best: Grip? = nil
	local bestScore = -math.huge
	for _, p in holdsNear(anchorPos, span + 1) do
		if movingGrip and movingGrip.Part == p then
			continue
		end
		local g = gripFromPart(p)
		local off = g.Position - fromPos
		local along = off:Dot(d)
		if along >= minAlong then
			local lateral = (off - d * along).Magnitude
			local spanNow = (g.Position - anchorPos).Magnitude
			local matching = otherGrip ~= nil and otherGrip.Part == p
			if spanNow <= span and (spanNow >= C.MinHandSpan or matching) and lateral <= along * 1.25 + 0.6 then
				local score = math.min(along, 3.4) * 0.7 - lateral * 0.8 + g.Quality * 1.2 - math.max(0, along - 3.8) * 0.35
				if matching then
					score -= 1.5
				end
				if score > bestScore then
					bestScore = score
					best = g
				end
			end
		end
	end
	return best
end

local function findIce(fromPos: Vector3, anchorPos: Vector3, d: Vector3, n: Vector3): Grip?
	if not gear("IceAxes") then
		return nil
	end
	local target = fromPos + d * C.IceReach
	local offset = target - anchorPos
	if offset.Magnitude > C.MaxHandSpan * 0.95 then
		target = anchorPos + offset.Unit * C.MaxHandSpan * 0.95
	end
	return iceAt(target, n)
end

local function chooseHand(d: Vector3, right: Vector3, x: number, y: number): string
	if math.abs(y) >= math.abs(x) then
		local l = handPos.Left:Dot(d)
		local r = handPos.Right:Dot(d)
		if math.abs(l - r) < 0.35 then
			return other(lastMoved)
		end
		return if l < r then "Left" else "Right"
	end
	local lead = if x > 0 then "Right" else "Left"
	local sep = (handPos[lead] - handPos[other(lead)]):Dot(right) * (if x > 0 then 1 else -1)
	if sep > 2.6 then
		return other(lead)
	end
	return lead
end

local function startMove(side: string, target: Grip, duration: number)
	move = {
		side = side,
		from = handPos[side],
		to = target,
		t = 0,
		duration = duration,
	}
	hands[side] = nil
	lastMoved = side
end

local function tryReach(x: number, y: number)
	if not hands.Left or not hands.Right then
		return
	end
	local n, u, right = frame()
	local d = (right * x + u * y)
	if d.Magnitude < 0.1 then
		return
	end
	d = d.Unit
	local side = chooseHand(d, right, x, y)
	local otherSide = other(side)
	local otherGrip = hands[otherSide] :: Grip
	local movingGrip = hands[side] :: Grip

	if State.TiedIn and y > 0.3 and Rope.usedAt((root :: BasePart).Position + u * 2) > Config.Rope.Length then
		hint("The rope is out. Reach a belay station or climb down.")
		reachCooldown = 0.6
		return
	end

	local target = findTarget(handPos[side], otherGrip.Position, d, C.MaxHandSpan, movingGrip, otherGrip, 0.6)
	if not target then
		target = findIce(handPos[side], otherGrip.Position, d, n)
	end
	if not target then
		hint("Nothing in reach that way. (Space: jump for it)")
		reachCooldown = 0.35
		return
	end
	local duration = C.ReachTime
	if player:GetAttribute("Injury_Hand") then
		duration *= 1.3
	end
	if player:GetAttribute("Injury_Ankle") then
		duration *= 1.12
	end
	if target.Type == "Ice" then
		duration *= 1.25 -- swing and bite
	end
	startMove(side, target, duration)
	State.Stamina -= S.ReachCost * steepness(n) * (if target.Type == "Ice" then 1.3 else 1)
	State.flag("Reached", ((State.Flags.Reached :: number?) or 0) + 1)
end

local function tryDyno()
	if State.Mode ~= "Climbing" or move or busy or not hands.Left or not hands.Right then
		return
	end
	local mv = getControls() and getControls():GetMoveVector() or Vector3.zero
	local x, y = mv.X, -mv.Z
	if math.abs(x) + math.abs(y) < 0.3 then
		x, y = 0, 1
	end
	local _, u, right = frame()
	local d = (right * x + u * y).Unit
	local mid = (handPos.Left + handPos.Right) / 2
	local target = findTarget(mid, mid, d, C.DynoSpan, nil, nil, 2.5)
	if not target then
		hint("Nothing to jump to.")
		return
	end
	if State.Stamina < S.DynoCost * 0.5 then
		hint("Not enough strength left to jump.")
		return
	end
	State.Stamina -= S.DynoCost
	move = {
		dyno = true,
		fromL = handPos.Left,
		fromR = handPos.Right,
		to = target,
		t = 0,
		duration = C.DynoTime,
	}
	hands.Left = nil
	hands.Right = nil
end

local function finishMantle()
	mantle = nil
	setAligned(false)
	State.Mode = "Ground"
	local r = root :: BasePart
	r.AssemblyLinearVelocity = Vector3.zero
	State.Stamina -= 4
	State.flag("Mantled")
	airborneMaxY = nil
end

local function startMantle(target: Vector3)
	State.Mode = "Mantling"
	local r = root :: BasePart
	mantle = { from = r.Position, to = target, t = 0 }
	mantleBodyCF = r.CFrame
	hands.Left = nil
	hands.Right = nil
	move = nil
end

local function onHandPlaced(side: string, grip: Grip)
	hands[side] = grip
	handPos[side] = grip.Position
	State.HoldName = grip.Type
	if grip.Type == "Ice" then
		State.flag("IceClimbed")
	end
	if grip.Mantle and grip.MantleTarget then
		startMantle(grip.MantleTarget)
	end
end

--------------------------------------------------------------------------------
-- Gear actions
--------------------------------------------------------------------------------

local function worseHand(): string
	local l, r = hands.Left, hands.Right
	if not l then
		return "Left"
	end
	if not r then
		return "Right"
	end
	return if l.Quality < r.Quality then "Left" else "Right"
end

local function startBusy(kind: string, duration: number, done: () -> ())
	local side = worseHand()
	local grip = hands[side]
	hands[side] = nil
	busy = { kind = kind, side = side, grip = grip, untilTime = os.clock() + duration, done = done }
	State.Busy = kind
end

local function endBusy()
	if not busy then
		return
	end
	local b = busy
	busy = nil
	State.Busy = nil
	if State.Mode == "Climbing" and b.grip then
		hands[b.side] = b.grip
		handPos[b.side] = b.grip.Position
	end
	b.done()
end

local function chalkUp()
	if (gear("Chalk") or 0) <= 0 then
		hint("No chalk. The gear table at base camp has a bag.")
		return
	end
	if State.Mode == "Climbing" then
		if busy or move or not hands.Left or not hands.Right then
			return
		end
		startBusy("Chalk", Config.Grip.ChalkTime, function()
			State.Grip = 1
			useChalk:FireServer()
			State.flag("Chalked")
		end)
	elseif State.Mode == "Ground" or State.Mode == "Hanging" then
		State.Grip = 1
		useChalk:FireServer()
		State.flag("Chalked")
		message("Fresh chalk.", "hint")
	end
end

local function nearestAnchor(): BasePart?
	if not root then
		return nil
	end
	local r = root :: BasePart
	local best, bestDist = nil, math.huge
	for _, p in workspace:GetPartBoundsInRadius(r.Position, Config.Rope.ClipRadius, anchorParams) do
		if p:GetAttribute("AnchorKind") and not Rope.isClipped(p) then
			local dist = (p.Position - r.Position).Magnitude
			if dist < bestDist then
				best, bestDist = p, dist
			end
		end
	end
	return best
end

local function clip()
	if not gear("Rope") then
		hint("You need a rope. Take one from the gear table.")
		return
	end
	local anchor = nearestAnchor()
	if not anchor then
		hint("No bolt or belay within reach.")
		return
	end
	local kind = anchor:GetAttribute("AnchorKind")
	if kind == "Belay" then
		Rope.tieIn(anchor)
		clipAnchorRemote:FireServer(anchor)
		message("Tied in to the belay. A new pitch starts here.", "info")
		State.flag("TiedIn")
	else
		if not Rope.isTiedIn() then
			hint("Tie in at a belay station first (yellow plate).")
			return
		end
		if kind == "Bolt" then
			if (gear("Quickdraws") or 0) <= 0 then
				hint("No quickdraws left.")
				return
			end
			clipAnchorRemote:FireServer(anchor)
		end
		if Rope.clip(anchor) then
			message("Clipped.", "hint")
			State.flag("ClippedBolt")
		end
	end
end

local function placePiece()
	if State.Mode ~= "Climbing" or busy or move or not hands.Left or not hands.Right then
		return
	end
	if not Rope.isTiedIn() then
		hint("Tie in at a belay station first (G at a yellow plate).")
		return
	end
	if (gear("Quickdraws") or 0) <= 0 then
		hint("No quickdraws left.")
		return
	end
	local n, u = frame()
	local mid = (handPos.Left + handPos.Right) / 2 - u * 1.2
	local result = workspace:Raycast(mid + n * 2, -n * 5, wallParams)
	if not result then
		hint("No crack here to place anything.")
		return
	end
	local isIce = result.Instance:GetAttribute("Surface") == "Ice" or result.Material == Enum.Material.Glacier
	if isIce and (gear("IceScrews") or 0) <= 0 then
		hint("No ice screws left.")
		return
	elseif not isIce and (gear("Pitons") or 0) <= 0 then
		hint("No pitons left.")
		return
	end
	local pos, normal = result.Position, result.Normal
	startBusy("Place", Config.Rope.PlaceTime, function()
		task.spawn(function()
			local ok, piece, text = pcall(function()
				return placeProtection:InvokeServer(pos, normal)
			end)
			if ok and piece then
				Rope.clip(piece)
				message(text or "Protection placed.", "hint")
				State.flag("Placed")
			else
				hint(if ok and text then text else "It would not hold.")
			end
		end)
	end)
end

local function treat()
	if State.Mode ~= "Ground" or busy then
		return
	end
	local hum = humanoid :: Humanoid
	message("Treating your injuries...", "hint")
	local speed = hum.WalkSpeed
	hum.WalkSpeed = 0
	busy = {
		kind = "Treat",
		untilTime = os.clock() + 3,
		done = function()
			hum.WalkSpeed = speed
			treatInjury:FireServer()
		end,
	}
	State.Busy = "Treat"
end

local function untie()
	if Rope.isTiedIn() and State.Mode == "Ground" then
		Rope.untie()
	end
end

--------------------------------------------------------------------------------
-- Per-frame update
--------------------------------------------------------------------------------

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

local function computeMaxStamina(): number
	local max = S.Max
	if heightNow() > Config.Climate.DeathZoneHeight then
		max = Config.Climate.DeathZoneMaxStamina
	end
	local body = player:GetAttribute("BodyTemp") or 37
	if body < Config.Climate.NumbTemp then
		max -= 15
	end
	return max
end

local function altitudeRegenFactor(): number
	local h = heightNow()
	if h > S.AltitudeRegenPenaltyStart then
		return 0.6
	end
	return 1
end

local function updateClimbing(dt: number)
	local n, u, right = frame()
	local r = root :: BasePart

	-- hand movement
	if move then
		move.t += dt / move.duration
		local a = smooth(math.min(move.t, 1))
		if move.dyno then
			local lift = n * math.sin(a * math.pi) * 0.8
			handPos.Left = move.fromL:Lerp(move.to.Position - right * 0.3, a) + lift
			handPos.Right = move.fromR:Lerp(move.to.Position + right * 0.3, a) + lift
			if move.t >= 1 then
				local target = move.to
				move = nil
				local grip = State.Grip
				local chance = S.DynoFailChanceAtZero * (1 - State.Stamina / State.MaxStamina) ^ 1.5
					+ (1 - grip) * 0.25
					+ (if target.Quality < 0.6 then 0.15 else 0)
				if math.random() < chance then
					message("You touch it. It doesn't stick.", "warn")
					letGo()
					return
				end
				hands.Left = target
				hands.Right = target
				handPos.Left = target.Position - right * 0.3
				handPos.Right = target.Position + right * 0.3
				State.flag("Dyno")
				if target.Mantle and target.MantleTarget then
					startMantle(target.MantleTarget)
					return
				end
			end
		else
			local arc = n * math.sin(a * math.pi) * 0.6
			handPos[move.side] = move.from:Lerp(move.to.Position, a) + arc
			if move.t >= 1 then
				local m = move
				move = nil
				onHandPlaced(m.side, m.to)
				if State.Mode ~= "Climbing" then
					return
				end
			end
		end
	end

	-- busy actions (chalk / place)
	if busy and os.clock() >= busy.untilTime then
		endBusy()
	end

	-- input
	reachCooldown -= dt
	if not move and not busy and reachCooldown <= 0 then
		local c = getControls()
		local mv = if c then c:GetMoveVector() else Vector3.zero
		local x, y = mv.X, -mv.Z
		if math.abs(x) > 0.5 or math.abs(y) > 0.5 then
			if math.abs(x) < 0.35 then
				x = 0
			end
			if math.abs(y) < 0.35 then
				y = 0
			end
			tryReach(x, y)
		end
	end

	-- stamina
	local held = 0
	local q = 0
	local onIce = false
	for _, g in hands do
		held += 1
		q += g.Quality
		if g.Type == "Ice" then
			onIce = true
		end
	end
	State.OnIce = onIce
	local weather = ReplicatedStorage:GetAttribute("Weather") or "Clear"
	if held > 0 then
		q /= held
		if weather == "Snow" and not onIce then
			q -= 0.06
		end
		local steep = steepness(n)
		local drain = S.BaseDrain * steep * (0.35 + (1 - q) * 1.9)
		if held == 1 then
			drain *= S.OneHandMultiplier
		end
		drain *= 1 + Config.Grip.LowGripPenalty * (1 - State.Grip)
		local body = player:GetAttribute("BodyTemp") or 37
		if body < Config.Climate.HypothermiaTemp then
			drain *= 1.7
		elseif body < Config.Climate.NumbTemp then
			drain *= 1.35
		end
		if player:GetAttribute("Injury_Hand") then
			drain *= Config.Fall.HandInjuryDrain
		end
		if player:GetAttribute("Injury_Ankle") then
			drain *= 1.15
		end
		if onIce and not gear("Crampons") then
			drain *= 2
		end
		if heightNow() > 30 then
			if weather == "Storm" then
				drain *= Config.Weather.StormDrainMultiplier
			elseif weather == "Wind" then
				drain *= Config.Weather.WindDrainMultiplier
			end
		end

		State.Resting = false
		if restHeld and held == 2 and not move and q >= S.ShakeOutMinQuality then
			local regen = S.ShakeOutRegen * (if steep > 1.3 then 0.5 else 1) * altitudeRegenFactor()
			State.Stamina += regen * dt
			State.Resting = true
			restTime += dt
			if restTime > 2 then
				State.flag("Rested")
			end
		else
			State.Stamina -= drain * dt * (if restHeld and held == 2 then 0.6 else 1)
		end

		-- sweat
		local air = player:GetAttribute("AirTemp") or 5
		local sweat = if air > 4 then Config.Grip.SweatPerSecondHot else Config.Grip.SweatPerSecond
		State.Grip = math.max(0, State.Grip - sweat / 100 * dt)
	end

	-- storm gusts
	gustCooldown -= dt
	if weather == "Storm" and heightNow() > 40 and gustCooldown <= 0 and math.random() < Config.Weather.StormGustChance * dt then
		gustCooldown = 6
		State.Stamina -= 8
		shake = 0.6
		message("A gust slams into you. Hold on.", "warn")
	end

	-- slipping
	if State.Stamina <= 0 then
		State.Stamina = 0
		slipTimer += dt
		State.Slipping = true
		shake = math.max(shake, 0.15)
		if slipTimer >= S.SlipGraceTime then
			letGo("slip")
			return
		end
	elseif State.Stamina > 3 then
		slipTimer = 0
		State.Slipping = false
	end

	-- body target
	local lGrip = hands.Left or (busy and busy.side == "Left" and busy.grip) or nil
	local rGrip = hands.Right or (busy and busy.side == "Right" and busy.grip) or nil
	local lPos = if lGrip then lGrip.Position else handPos.Left
	local rPos = if rGrip then rGrip.Position else handPos.Right
	local mid = (lPos + rPos) / 2
	local bodyPos = mid - u * C.BodyBelowHands + n * C.BodyOffsetFromWall
	local windStrength = ReplicatedStorage:GetAttribute("WindStrength") or 0
	if windStrength > 10 then
		local dir = ReplicatedStorage:GetAttribute("WindDirection") or Vector3.xAxis
		local sway = math.sin(os.clock() * 1.3) * windStrength * 0.006
		bodyPos += (dir - n * dir:Dot(n)) * sway
	end
	;(alignPos :: AlignPosition).Position = bodyPos
	;(alignOri :: AlignOrientation).CFrame = CFrame.lookAt(bodyPos, bodyPos - n, u)

	-- limbs
	local hip = r.Position - u * 0.8 + n * 0.4
	Rig.setTarget("LeftHand", if busy and busy.side == "Left" then hip - right * 0.4 else handPos.Left)
	Rig.setTarget("RightHand", if busy and busy.side == "Right" then hip + right * 0.4 else handPos.Right)
	local footDepth = n * 0.25
	Rig.setTarget("LeftFoot", handPos.Right - u * 5.2 - right * 0.8 + footDepth)
	Rig.setTarget("RightFoot", handPos.Left - u * 5.2 + right * 0.8 + footDepth)
end

local function updateMantle(dt: number)
	local m = mantle
	m.t += dt / 0.9
	local t = math.min(m.t, 1)
	local up = Vector3.new(m.from.X, m.to.Y, m.from.Z)
	local pos
	if t < 0.55 then
		pos = m.from:Lerp(up, smooth(t / 0.55))
	else
		pos = up:Lerp(m.to, smooth((t - 0.55) / 0.45))
	end
	;(alignPos :: AlignPosition).Position = pos
	local look = Vector3.new(m.to.X - m.from.X, 0, m.to.Z - m.from.Z)
	if look.Magnitude < 0.1 then
		look = (mantleBodyCF :: CFrame).LookVector * Vector3.new(1, 0, 1)
	end
	;(alignOri :: AlignOrientation).CFrame = CFrame.lookAt(pos, pos + look.Unit)
	Rig.setTarget("LeftHand", m.to + Vector3.new(-0.8, -3, -1))
	Rig.setTarget("RightHand", m.to + Vector3.new(0.8, -3, -1))
	Rig.setTarget("LeftFoot", pos + Vector3.new(-0.5, -3, 0))
	Rig.setTarget("RightFoot", pos + Vector3.new(0.5, -3, 0))
	if m.t >= 1 then
		finishMantle()
	end
end

local function groundBelow(distance: number): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { character :: Model, workspace.CurrentCamera }
	if world then
		for _, name in { "Holds", "Anchors", "Placed", "Checkpoints", "Markers" } do
			local f = (world :: Folder):FindFirstChild(name)
			if f then
				table.insert(exclude, f)
			end
		end
	end
	params.FilterDescendantsInstances = exclude
	return workspace:Raycast((root :: BasePart).Position, Vector3.new(0, -distance, 0), params)
end

local function onLanded(distance: number)
	if State.Mode == "Falling" or State.Mode == "Hanging" then
		State.Mode = "Ground"
		setAligned(false)
		Rope.setLocked(false)
	end
	if distance > 6 then
		State.flag("Fell")
	end
	if distance > Config.Fall.SafeDistance * 0.6 then
		local cushion = 1
		local hit = groundBelow(6)
		if hit then
			local p = hit.Instance
			if p:GetAttribute("CrashPad") then
				cushion = Config.Fall.CrashPadFactor
			elseif p:GetAttribute("Snow") or hit.Material == Enum.Material.Snow then
				cushion = Config.Fall.SnowFactor
			end
		end
		reportFall:FireServer(distance, cushion, nil)
	end
end

local function updateAirborne()
	local hum = humanoid :: Humanoid
	local r = root :: BasePart
	local st = hum:GetState()
	local airborne = (
		st == Enum.HumanoidStateType.Freefall
		or st == Enum.HumanoidStateType.Jumping
		or st == Enum.HumanoidStateType.FallingDown
	) and (State.Mode == "Ground" or State.Mode == "Falling")
	if airborne then
		if not airborneMaxY then
			airborneMaxY = r.Position.Y
			fallMaxSpeed = 0
		end
		airborneMaxY = math.max(airborneMaxY :: number, r.Position.Y)
		fallMaxSpeed = math.max(fallMaxSpeed, -r.AssemblyLinearVelocity.Y)
	elseif airborneMaxY and hum.FloorMaterial ~= Enum.Material.Air then
		local distance = (airborneMaxY :: number) - r.Position.Y
		airborneMaxY = nil
		onLanded(distance)
	end

	-- the rope catches
	if State.Mode == "Falling" and Rope.isTiedIn() and Rope.isLocked() then
		if fallMaxSpeed > 8 and Rope.distance() >= Rope.liveLength() - 0.35 then
			local fallen = if airborneMaxY then (airborneMaxY :: number) - r.Position.Y else 0
			reportFall:FireServer(fallen, 1, fallMaxSpeed)
			State.Mode = "Hanging"
			airborneMaxY = nil
			hum.PlatformStand = true
			State.flag("Caught")
			message("The rope comes tight. You are hanging.", "info")
			shake = 0.4
		end
	end
end

local function updateHanging(dt: number)
	local hum = humanoid :: Humanoid
	local c = getControls()
	local mv = if c then c:GetMoveVector() else Vector3.zero
	if -mv.Z > 0.5 then
		if State.Stamina > 2 then
			Rope.adjust(-Config.Rope.AscendSpeed * dt)
			State.Stamina -= Config.Rope.AscendDrain * dt
		end
	elseif -mv.Z < -0.5 then
		Rope.adjust(3 * dt)
	else
		State.Stamina += S.RopeHangRegen * altitudeRegenFactor() * dt
	end
	-- lowered onto something solid
	local hit = groundBelow(3.6)
	if hit then
		State.Mode = "Ground"
		hum.PlatformStand = false
		Rope.setLocked(false)
		airborneMaxY = nil
	end
end

local function step(dt: number)
	if not root or not humanoid or not root.Parent or humanoid.Health <= 0 then
		return
	end
	State.Height = heightNow()
	State.MaxStamina = computeMaxStamina()

	local mode = State.Mode
	if mode == "Climbing" then
		updateClimbing(dt)
	elseif mode == "Mantling" then
		updateMantle(dt)
	elseif mode == "Hanging" then
		updateHanging(dt)
	else
		updateAirborne()
		if mode == "Ground" and humanoid.FloorMaterial ~= Enum.Material.Air then
			State.Stamina += S.GroundRegen * altitudeRegenFactor() * dt
			State.Grip = math.min(1, State.Grip + 0.004 * dt)
		end
	end
	-- non-climbing busy actions (treat)
	if busy and busy.kind == "Treat" and os.clock() >= busy.untilTime then
		local b = busy
		busy = nil
		State.Busy = nil
		b.done()
	end

	State.Stamina = math.clamp(State.Stamina, 0, State.MaxStamina)
	if State.Mode ~= "Climbing" then
		State.Slipping = false
		State.Resting = false
		restTime = 0
	end
	Rope.update()

	-- camera shake
	if shake > 0 then
		shake = math.max(0, shake - dt)
		humanoid.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shake * 0.6
	elseif humanoid.CameraOffset ~= Vector3.zero then
		humanoid.CameraOffset = Vector3.zero
	end

	-- contextual hint line
	if State.Mode == "Climbing" then
		State.Hint = "WASD reach   Space jump   R rest   C chalk   F protect   G clip   X let go"
	elseif State.Mode == "Hanging" then
		State.Hint = "W climb the rope   S lower   E grab the wall   R rest"
	elseif State.Mode == "Ground" then
		State.Hint = "E grab   G clip/tie in   H treat injuries   U untie   K controls"
	else
		State.Hint = "E catch a hold!"
	end
end

--------------------------------------------------------------------------------
-- Setup
--------------------------------------------------------------------------------

local function onCharacter(char: Model)
	character = char
	humanoid = char:WaitForChild("Humanoid") :: Humanoid
	root = char:WaitForChild("HumanoidRootPart") :: BasePart
	alignPos, alignOri = nil, nil
	hands.Left, hands.Right = nil, nil
	move, mantle, busy = nil, nil, nil
	State.Mode = "Ground"
	State.Stamina = S.Max
	State.Grip = 1
	State.Busy = nil
	airborneMaxY = nil
	Rig.setup(char)
	Rope.setup(char)
	local hum = humanoid :: Humanoid
	local function applyAnkle()
		hum.WalkSpeed = if player:GetAttribute("Injury_Ankle") then 16 * Config.Fall.SprainSpeedMultiplier else 16
	end
	applyAnkle()
	if ankleConnection then
		ankleConnection:Disconnect()
	end
	ankleConnection = player:GetAttributeChangedSignal("Injury_Ankle"):Connect(applyAnkle)
	hum.Died:Connect(function()
		hands.Left, hands.Right = nil, nil
		move, mantle, busy = nil, nil, nil
		State.Mode = "Ground"
		Rig.setEnabled(false)
		Rope.untie(true)
	end)
end

local function bindActions()
	local function onBegin(fn: () -> ())
		return function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				fn()
			end
			return Enum.ContextActionResult.Pass
		end
	end
	ContextActionService:BindAction("ClimbGrab", onBegin(tryGrab), true, Enum.KeyCode.E, Enum.KeyCode.ButtonR2)
	ContextActionService:BindAction("ClimbLetGo", onBegin(function()
		letGo()
	end), true, Enum.KeyCode.X, Enum.KeyCode.ButtonB)
	ContextActionService:BindAction("ClimbChalk", onBegin(chalkUp), true, Enum.KeyCode.C, Enum.KeyCode.ButtonY)
	ContextActionService:BindAction("ClimbClip", onBegin(clip), true, Enum.KeyCode.G, Enum.KeyCode.ButtonX)
	ContextActionService:BindAction("ClimbPlace", onBegin(placePiece), true, Enum.KeyCode.F, Enum.KeyCode.DPadUp)
	ContextActionService:BindAction("ClimbTreat", onBegin(treat), false, Enum.KeyCode.H, Enum.KeyCode.DPadDown)
	ContextActionService:BindAction("ClimbUntie", onBegin(untie), false, Enum.KeyCode.U)
	ContextActionService:BindAction("ClimbRest", function(_, inputState)
		restHeld = inputState == Enum.UserInputState.Begin or inputState == Enum.UserInputState.Change
		if inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			restHeld = false
			restTime = 0
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.R, Enum.KeyCode.ButtonL2)
	-- Space jumps normally on the ground; on the wall it is a dyno
	ContextActionService:BindActionAtPriority("ClimbDyno", function(_, inputState)
		if State.Mode == "Climbing" then
			if inputState == Enum.UserInputState.Begin then
				tryDyno()
			end
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

	for name, title in {
		ClimbGrab = "Grab",
		ClimbLetGo = "Let go",
		ClimbChalk = "Chalk",
		ClimbClip = "Clip",
		ClimbPlace = "Protect",
		ClimbRest = "Rest",
		ClimbDyno = "Jump",
	} do
		ContextActionService:SetTitle(name, title)
	end
	ProximityPromptService.PromptShown:Connect(function()
		promptsShown += 1
	end)
	ProximityPromptService.PromptHidden:Connect(function()
		promptsShown = math.max(0, promptsShown - 1)
	end)
	-- ignore typing in chat
	UserInputService.TextBoxFocused:Connect(function()
		restHeld = false
	end)
end

function ClimbController.start()
	bindWorld()
	bindActions()
	State.on("ResetRope", function()
		Rope.untie(true)
	end)
	Remotes.event("ResetRope").OnClientEvent:Connect(function()
		Rope.untie(true)
	end)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	RunService.Heartbeat:Connect(step)
end

return ClimbController
