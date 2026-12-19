-- Gear: the racks at base camp, placing protection, clipping bolts,
-- cleaning a pitch when you build a belay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local MountainBuilder = require(script.Parent.MountainBuilder)

local GearService = {}

local notify = Remotes.event("Notify")
local resetRope = Remotes.event("ResetRope")

-- per player: pieces they placed and bolts they clipped since the last belay
local pitch: { [Player]: { pieces: { BasePart }, clippedBolts: number } } = {}

local function getPitch(player: Player)
	local p = pitch[player]
	if not p then
		p = { pieces = {}, clippedBolts = 0 }
		pitch[player] = p
	end
	return p
end

local function addCount(player: Player, key: string, delta: number)
	player:SetAttribute(key, math.max(0, (player:GetAttribute(key) or 0) + delta))
end

local GIVE = {
	Chalk = function(p: Player)
		p:SetAttribute("Gear_Chalk", Config.Grip.ChalkUsesPerBag)
		return "Chalk bag filled. Press C on the wall to chalk up."
	end,
	Helmet = function(p: Player)
		p:SetAttribute("Gear_Helmet", true)
		return "Helmet on. Falls hurt a little less."
	end,
	Rope = function(p: Player)
		p:SetAttribute("Gear_Rope", true)
		return "Rope, harness and belay device. Clip a belay station (G) to tie in."
	end,
	Quickdraws = function(p: Player)
		p:SetAttribute("Gear_Quickdraws", Config.Gear.Quickdraws)
		return Config.Gear.Quickdraws .. " quickdraws racked on your harness."
	end,
	Pitons = function(p: Player)
		p:SetAttribute("Gear_Pitons", Config.Gear.Pitons)
		return Config.Gear.Pitons .. " pitons and a hammer. Press F on rock to place one."
	end,
	IceAxes = function(p: Player)
		p:SetAttribute("Gear_IceAxes", true)
		return "Two ice axes. On ice, E and WASD swing them into the wall."
	end,
	Crampons = function(p: Player)
		p:SetAttribute("Gear_Crampons", true)
		return "Crampons strapped on. Your feet will hold on ice."
	end,
	IceScrews = function(p: Player)
		p:SetAttribute("Gear_IceScrews", Config.Gear.IceScrews)
		return Config.Gear.IceScrews .. " ice screws. Press F on ice to place one."
	end,
	Jacket = function(p: Player)
		p:SetAttribute("Gear_Jacket", true)
		return "Down jacket. The cold will take longer to reach you."
	end,
	FirstAid = function(p: Player)
		p:SetAttribute("Gear_FirstAid", Config.Gear.FirstAid)
		return "First aid kit. Press H to treat an injury anywhere."
	end,
}

--------------------------------------------------------------------------------
-- What the climber carries is visible: a pack, a coil of rope, a helmet.
--------------------------------------------------------------------------------

local function attach(character: Model, hostNames: { string }, name: string, props: { [string]: any }, offset: CFrame)
	local old = character:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local host: BasePart? = nil
	for _, hostName in hostNames do
		local h = character:FindFirstChild(hostName)
		if h and h:IsA("BasePart") then
			host = h
			break
		end
	end
	if not host then
		return
	end
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = false
	p.Massless = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	for k, v in props do
		(p :: any)[k] = v
	end
	p.CFrame = (host :: BasePart).CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = host
	weld.Part1 = p
	weld.Parent = p
	p.Parent = character
end

local function dress(player: Player)
	local character = player.Character
	if not character or not character:FindFirstChild("Head") then
		return
	end
	local torso = { "UpperTorso", "Torso" }
	attach(character, torso, "ClimbPack", {
		Size = Vector3.new(1.5, 1.9, 0.8),
		Material = Enum.Material.Fabric,
		Color = Color3.fromRGB(70, 58, 50),
	}, CFrame.new(0, 0.05, 0.9))
	if player:GetAttribute("Gear_Rope") then
		attach(character, torso, "ClimbRopeCoil", {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.45, 1.5, 1.5),
			Material = Enum.Material.Fabric,
			Color = Color3.fromRGB(160, 46, 44),
		}, CFrame.new(0, 1.15, 0.9) * CFrame.Angles(0, 0, math.pi / 2))
	elseif character:FindFirstChild("ClimbRopeCoil") then
		(character :: any).ClimbRopeCoil:Destroy()
	end
	if player:GetAttribute("Gear_Helmet") then
		attach(character, { "Head" }, "ClimbHelmet", {
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.4, 1.4, 1.4),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(214, 120, 40),
		}, CFrame.new(0, 0.38, 0.05))
	elseif character:FindFirstChild("ClimbHelmet") then
		(character :: any).ClimbHelmet:Destroy()
	end
end

local function giveAll(player: Player)
	for _, fn in GIVE do
		fn(player)
	end
	notify:FireClient(player, "You pack everything. The bag is heavy.", "info")
end

-- Destroys a player's placed pieces and returns them to the rack.
function GearService.cleanPitch(player: Player, silent: boolean?)
	local p = getPitch(player)
	local pitons, screws = 0, 0
	for _, piece in p.pieces do
		if piece.Parent then
			if piece:GetAttribute("PieceType") == "IceScrew" then
				screws += 1
			else
				pitons += 1
			end
			piece:Destroy()
		end
	end
	local draws = pitons + screws + p.clippedBolts
	addCount(player, "Gear_Pitons", pitons)
	addCount(player, "Gear_IceScrews", screws)
	addCount(player, "Gear_Quickdraws", draws)
	p.pieces = {}
	p.clippedBolts = 0
	if not silent and draws > 0 then
		notify:FireClient(player, string.format("Pitch cleaned: %d quickdraws back on the harness.", draws), "info")
	end
end

local function isRockOrIce(part: Instance): boolean
	local world = MountainBuilder.World
	if not world then
		return false
	end
	return part:IsDescendantOf(world:FindFirstChild("Walls")) or part:IsDescendantOf(world:FindFirstChild("Tutorial"))
end

local function onPlaceProtection(player: Player, position: any, normal: any): (BasePart?, string?)
	if typeof(position) ~= "Vector3" or typeof(normal) ~= "Vector3" then
		return nil, "Bad request"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, "No character"
	end
	if (root.Position - position).Magnitude > 10 then
		return nil, "Too far away"
	end
	if not player:GetAttribute("Gear_Rope") then
		return nil, "You need a rope to place protection."
	end
	if (player:GetAttribute("Gear_Quickdraws") or 0) <= 0 then
		return nil, "No quickdraws left."
	end
	normal = normal.Unit
	local world = MountainBuilder.World :: Folder
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { world:FindFirstChild("Walls"), world:FindFirstChild("Tutorial") }
	local result = workspace:Raycast(position + normal * 2, -normal * 4, params)
	if not result or not isRockOrIce(result.Instance) then
		return nil, "Nothing solid to place it in."
	end
	local isIce = result.Instance:GetAttribute("Surface") == "Ice" or result.Material == Enum.Material.Glacier
	local pieceType
	if isIce then
		if (player:GetAttribute("Gear_IceScrews") or 0) <= 0 then
			return nil, "No ice screws left."
		end
		addCount(player, "Gear_IceScrews", -1)
		pieceType = "IceScrew"
	else
		if (player:GetAttribute("Gear_Pitons") or 0) <= 0 then
			return nil, "No pitons left."
		end
		addCount(player, "Gear_Pitons", -1)
		pieceType = "Piton"
	end
	addCount(player, "Gear_Quickdraws", -1)

	local n = result.Normal
	local up = Vector3.yAxis
	if math.abs(n:Dot(up)) > 0.95 then
		up = Vector3.zAxis
	end
	local piece = Instance.new("Part")
	piece.Name = pieceType
	piece.Anchored = true
	piece.CanCollide = false
	piece.Size = Vector3.new(0.35, 0.35, 0.9)
	piece.Material = Enum.Material.Metal
	piece.Color = if isIce then Color3.fromRGB(120, 180, 230) else Color3.fromRGB(160, 160, 160)
	piece.CFrame = CFrame.lookAt(result.Position + n * 0.3, result.Position + n * 2, up)
	piece:SetAttribute("AnchorKind", "Piece")
	piece:SetAttribute("PieceType", pieceType)
	piece:SetAttribute("Owner", player.UserId)
	local att = Instance.new("Attachment")
	att.Name = "Clip"
	att.Position = Vector3.new(0, 0, -0.45)
	att.Parent = piece
	piece.Parent = (MountainBuilder.World :: Folder):FindFirstChild("Placed")
	table.insert(getPitch(player).pieces, piece)
	return piece, if isIce then "Ice screw in. Clipped." else "Piton hammered in. Clipped."
end

local function onClipAnchor(player: Player, anchor: any)
	if typeof(anchor) ~= "Instance" or not anchor:IsA("BasePart") then
		return
	end
	local world = MountainBuilder.World
	if not world or not anchor:IsDescendantOf(world) then
		return
	end
	local kind = anchor:GetAttribute("AnchorKind")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not kind or not root or (root.Position - anchor.Position).Magnitude > Config.Rope.ClipRadius + 4 then
		return
	end
	if kind == "Belay" then
		GearService.cleanPitch(player)
	elseif kind == "Bolt" then
		if (player:GetAttribute("Gear_Quickdraws") or 0) > 0 then
			addCount(player, "Gear_Quickdraws", -1)
			getPitch(player).clippedBolts += 1
		end
	end
end

function GearService.start()
	local world = MountainBuilder.World :: Folder
	for _, item in (world:WaitForChild("GearRacks") :: Folder):GetChildren() do
		local kind = item:GetAttribute("GearKind")
		local give = GIVE[kind]
		if give then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Take"
			prompt.ObjectText = item:GetAttribute("GearLabel") or kind
			prompt.HoldDuration = 0.3
			prompt.MaxActivationDistance = 8
			prompt.RequiresLineOfSight = false
			prompt.Parent = item
			prompt.Triggered:Connect(function(player)
				notify:FireClient(player, give(player), "info")
			end)
		end
	end
	local gearTable = (world:WaitForChild("Props") :: Folder):FindFirstChild("GearTable")
	if gearTable then
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Pack everything"
		prompt.ObjectText = "Gear table"
		prompt.KeyboardKeyCode = Enum.KeyCode.T
		prompt.HoldDuration = 1
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.UIOffset = Vector2.new(0, 80)
		prompt.Parent = gearTable
		prompt.Triggered:Connect(giveAll)
	end

	Remotes.func("PlaceProtection").OnServerInvoke = onPlaceProtection
	Remotes.event("ClipAnchor").OnServerEvent:Connect(onClipAnchor)
	Remotes.event("UseChalk").OnServerEvent:Connect(function(player)
		addCount(player, "Gear_Chalk", -1)
	end)

	local function hookDeath(player: Player)
		for _, key in { "Gear_Rope", "Gear_Helmet" } do
			player:GetAttributeChangedSignal(key):Connect(function()
				dress(player)
			end)
		end
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 10)
			task.defer(dress, player)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if humanoid then
				humanoid.Died:Connect(function()
					GearService.cleanPitch(player, true)
					resetRope:FireClient(player)
				end)
			end
		end)
	end
	Players.PlayerAdded:Connect(hookDeath)
	for _, player in Players:GetPlayers() do
		hookDeath(player)
		task.defer(dress, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		GearService.cleanPitch(player, true)
		pitch[player] = nil
	end)
end

return GearService
