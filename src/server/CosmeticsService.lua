-- Looks: what each climber has unlocked or bought, what they wear, and
-- dressing their character to match.
--
-- Every character gets the same plain R15 body (Roblox avatars are
-- replaced so everyone shares the anime style), painted in flat colours:
-- skin, suit, gloves and boots. On top go the hairstyle mesh, headwear,
-- goggles, scarf, pack and ice axe, plus the real gear you carry: the
-- helmet when you wear one, the oxygen mask while the bottle is open, the
-- down suit's colours only once you put it on (before that you are in your
-- fleece). Faces are drawn by each client from the "Look" attribute.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Remotes = require(Shared.Remotes)
local Cosmetics = require(Shared.Cosmetics)

local CosmeticsService = {}

-- Called after a purchase so it is saved at once. Set by PlayerService.
CosmeticsService.save = nil :: ((Player) -> boolean)?

local notify = Remotes.event("Notify")

local FLEECE = Color3.fromRGB(84, 96, 88)
local INK = Color3.fromRGB(28, 22, 30)

-- How each hairstyle mesh sits on the head: its width relative to the head,
-- and where its front hairline is (fraction of the mesh height, from the
-- bottom). The hairline is put just above the brows.
local HAIR_FIT: { [string]: { kx: number, hf: number } } = {
	Short = { kx = 1.08, hf = 0.53 },
	Bob = { kx = 1.22, hf = 0.52 },
	Messy = { kx = 1.3, hf = 0.68 },
	Spiky = { kx = 1.32, hf = 0.32 },
	Ponytail = { kx = 1.32, hf = 0.33 },
	Long = { kx = 1.25, hf = 0.43 },
}

--------------------------------------------------------------------------------
-- ownership

local function decode(s: any): any
	if type(s) ~= "string" or s == "" then
		return nil
	end
	local ok, v = pcall(HttpService.JSONDecode, HttpService, s)
	return if ok then v else nil
end

function CosmeticsService.owned(player: Player): { [string]: boolean }
	local list = decode(player:GetAttribute("Owned"))
	local set = {}
	if type(list) == "table" then
		for _, id in list do
			if type(id) == "string" then
				set[id] = true
			end
		end
	end
	return set
end

local function progress(player: Player): Cosmetics.Progress
	return {
		BestMeters = player:GetAttribute("BestMeters"),
		Summits = player:GetAttribute("Summits"),
		SummitsNoO2 = player:GetAttribute("SummitsNoO2"),
	}
end

function CosmeticsService.grant(player: Player, id: string)
	local set = CosmeticsService.owned(player)
	if set[id] then
		return
	end
	set[id] = true
	local list = {}
	for k in set do
		table.insert(list, k)
	end
	table.sort(list)
	player:SetAttribute("Owned", HttpService:JSONEncode(list))
end

function CosmeticsService.look(player: Player): { [string]: string }
	return Cosmetics.sanitize(decode(player:GetAttribute("Look")))
end

-- Keeps only slots the player may wear; anything else falls back to what
-- they had.
local function allowed(player: Player, wanted: { [string]: string }): { [string]: string }
	local current = CosmeticsService.look(player)
	local set = CosmeticsService.owned(player)
	local prog = progress(player)
	local out = table.clone(current)
	for slot, id in wanted do
		local item = Cosmetics.ById[id]
		if item and item.Slot == slot and Cosmetics.owns(item, set, prog) then
			out[slot] = id
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- dressing

local function prop(props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local function attach(folder: Instance, host: BasePart, p: BasePart, rel: CFrame)
	p.CFrame = host.CFrame * rel
	p.Parent = folder
	weld(host, p)
end

local function flatten(m: Instance, color: Color3)
	local all = m:GetDescendants()
	table.insert(all, m)
	for _, d in all do
		if d:IsA("MeshPart") then
			d.TextureID = ""
			d.Color = color
			d.Material = Enum.Material.SmoothPlastic
		elseif d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
end

local function hasItem(player: Player?, key: string): boolean
	if not player then
		return false
	end
	local v = player:GetAttribute("Item_" .. key)
	return v == true or (type(v) == "number" and v > 0)
end

local function addHair(folder: Instance, head: BasePart, style: string, color: Color3)
	local lib = ServerStorage:FindFirstChild("ClimbAssets")
	local src = lib and lib:FindFirstChild("Hair_" .. style)
	local mesh = src and src:FindFirstChildWhichIsA("MeshPart", true)
	local fit = HAIR_FIT[style] or HAIR_FIT.Short
	local hy = head.Size.Y
	if mesh then
		local hair = (mesh :: MeshPart):Clone()
		hair.Name = "Hair"
		local s = head.Size.X * fit.kx / hair.Size.X
		hair.Size *= s
		local bottom = hy * 0.17 - fit.hf * hair.Size.Y -- hairline just above the brows
		local top = bottom + hair.Size.Y
		if top < hy * 0.55 then
			bottom += hy * 0.55 - top
		end
		hair.CanCollide = false
		hair.CanQuery = false
		hair.CanTouch = false
		hair.Massless = true
		hair.Anchored = false
		flatten(hair, color)
		attach(folder, head, hair, CFrame.new(0, bottom + hair.Size.Y / 2, 0.04))
	else
		-- no mesh: a simple cap of hair
		local cap = prop({ Name = "Hair", Shape = Enum.PartType.Ball, Size = Vector3.new(1.3, 1.1, 1.3) * hy, Color = color })
		attach(folder, head, cap, CFrame.new(0, hy * 0.2, 0.08))
	end
end

-- How the generated helmet mesh sits on the head (checked in Studio).
local HELMET_FIT = { Width = 1.45, Rim = 0.16, Up = 0.5, Back = 0.06 }

local function addHat(folder: Instance, head: BasePart, item: Cosmetics.Item, helmet: boolean)
	local hy = head.Size.Y
	if helmet then
		local lib = ServerStorage:FindFirstChild("ClimbAssets")
		local src = lib and lib:FindFirstChild("Helmet")
		if src then
			local m = src:Clone()
			local _, bb = m:GetBoundingBox()
			-- wide enough to sit over the hair (hair meshes are up to 1.32x the head)
			m:ScaleTo(m:GetScale() * head.Size.X * HELMET_FIT.Width / math.max(bb.X, 0.01))
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.Massless = true
					d.Anchored = false
				end
			end
			local cf, size = m:GetBoundingBox()
			local rel = m:GetPivot():ToObjectSpace(cf)
			-- the rim sits just above the brows, the shell over the crown
			m:PivotTo(head.CFrame * CFrame.new(0, hy * HELMET_FIT.Rim + size.Y * HELMET_FIT.Up, HELMET_FIT.Back) * rel:Inverse())
			m.Parent = folder
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					weld(head, d)
				end
			end
		else
			local shell = prop({ Name = "Helmet", Shape = Enum.PartType.Ball, Size = Vector3.new(1.4, 1.1, 1.45) * hy, Color = Color3.fromRGB(240, 240, 236) })
			attach(folder, head, shell, CFrame.new(0, hy * 0.32, 0.05))
		end
		return
	end
	local color = item.Color or INK
	if item.Style == "Beanie" or item.Style == "Bobble" or item.Style == "Earflap" then
		local cap = prop({ Name = "Hat", Shape = Enum.PartType.Ball, Size = Vector3.new(1.24, 0.82, 1.28) * hy, Color = color })
		attach(folder, head, cap, CFrame.new(0, hy * 0.4, 0.04))
		local band = prop({ Name = "HatBand", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.22, 1.36, 1.36) * hy, Color = Color3.new(color.R * 0.8, color.G * 0.8, color.B * 0.8) })
		attach(folder, head, band, CFrame.new(0, hy * 0.3, 0.04) * CFrame.Angles(0, 0, math.rad(90)))
		if item.Style == "Bobble" then
			local bob = prop({ Name = "Bobble", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.42 * hy, Color = Color3.fromRGB(250, 250, 250) })
			attach(folder, head, bob, CFrame.new(0, hy * 0.95, 0.04))
		elseif item.Style == "Earflap" then
			for _, s in { -1, 1 } do
				local flap = prop({ Name = "Flap", Size = Vector3.new(0.14, 0.55, 0.45) * hy, Color = color })
				attach(folder, head, flap, CFrame.new(s * 0.62 * hy, hy * 0.02, 0.04))
				local fur = prop({ Name = "Fur", Size = Vector3.new(0.16, 0.12, 0.47) * hy, Color = Color3.fromRGB(236, 226, 206) })
				attach(folder, head, fur, CFrame.new(s * 0.62 * hy, -hy * 0.26, 0.04))
			end
		end
	elseif item.Style == "Headband" then
		local band = prop({ Name = "Headband", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16, 1.32, 1.32) * hy, Color = color })
		attach(folder, head, band, CFrame.new(0, hy * 0.28, 0.02) * CFrame.Angles(0, 0, math.rad(90)))
		-- two tails at the back, the anime way
		for _, s in { -1, 1 } do
			local tail = prop({ Name = "Tail", Size = Vector3.new(0.1, 0.6, 0.12) * hy, Color = color })
			attach(folder, head, tail, CFrame.new(s * 0.1 * hy, hy * 0.02, 0.68 * hy) * CFrame.Angles(math.rad(-25), 0, math.rad(s * 12)))
		end
	end
end

local function addGoggles(folder: Instance, head: BasePart, item: Cosmetics.Item, onEyes: boolean)
	if item.Style == "None" then
		return
	end
	local hy = head.Size.Y
	local y = if onEyes then hy * 0.02 else hy * 0.33
	local strap = prop({ Name = "GoggleStrap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 1.3, 1.3) * hy, Color = INK })
	attach(folder, head, strap, CFrame.new(0, y, 0.02) * CFrame.Angles(0, 0, math.rad(90)))
	local lens = item.Color or Color3.fromRGB(40, 40, 46)
	if item.Style == "Round" then
		for _, s in { -1, 1 } do
			local l = prop({ Name = "Lens", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, 0.34, 0.34) * hy, Color = lens, Material = Enum.Material.Glass, Reflectance = 0.2 })
			attach(folder, head, l, CFrame.new(s * 0.22 * hy, y, -0.62 * hy) * CFrame.Angles(0, math.rad(90), 0))
		end
	else
		local frame = prop({ Name = "GoggleFrame", Size = Vector3.new(0.74, 0.22, 0.1) * hy, Color = INK })
		attach(folder, head, frame, CFrame.new(0, y, -0.56 * hy))
		local l = prop({ Name = "Lens", Size = Vector3.new(0.66, 0.16, 0.05) * hy, Color = lens, Material = Enum.Material.Glass, Reflectance = 0.35 })
		attach(folder, head, l, CFrame.new(0, y, -0.62 * hy))
	end
end

local function addScarf(folder: Instance, model: Model, item: Cosmetics.Item)
	if item.Style == "None" then
		return
	end
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	if not torso then
		return
	end
	local color = item.Color or INK
	local ring = prop({ Name = "Scarf", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.42, 1.25, 1.25), Color = color })
	attach(folder, torso, ring, CFrame.new(0, torso.Size.Y / 2 + 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)))
	if item.Style ~= "Long" then
		return
	end
	-- a tail of linked pieces that swings when you move and in the wind
	local prev: BasePart = ring
	local prevAt = CFrame.new(0, -0.15, 0.55)
	for i = 1, 4 do
		local seg = prop({ Name = "ScarfTail", Size = Vector3.new(0.5, 0.08, 0.55), Color = color })
		seg.CFrame = ring.CFrame * prevAt * CFrame.new(0, 0, 0.28 * (i - 1))
		seg.Parent = folder
		local a0 = Instance.new("Attachment")
		a0.CFrame = if i == 1 then prevAt else CFrame.new(0, 0, 0.27)
		a0.Parent = prev
		local a1 = Instance.new("Attachment")
		a1.CFrame = CFrame.new(0, 0, -0.27)
		a1.Parent = seg
		local joint = Instance.new("BallSocketConstraint")
		joint.Attachment0 = a0
		joint.Attachment1 = a1
		joint.LimitsEnabled = true
		joint.UpperAngle = 50
		joint.TwistLimitsEnabled = true
		joint.TwistLowerAngle = -10
		joint.TwistUpperAngle = 10
		joint.Parent = seg
		prev = seg
	end
end

local function addPack(folder: Instance, model: Model, item: Cosmetics.Item, axe: Cosmetics.Item?)
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	if not torso then
		return
	end
	local color = item.Color or Color3.fromRGB(104, 100, 90)
	local body = prop({ Name = "Pack", Size = Vector3.new(1.5, 1.9, 0.8), Color = color })
	attach(folder, torso, body, CFrame.new(0, 0.05, torso.Size.Z / 2 + 0.38))
	local lid = prop({ Name = "PackLid", Size = Vector3.new(1.4, 0.35, 0.9), Color = Color3.new(color.R * 0.75, color.G * 0.75, color.B * 0.75) })
	attach(folder, body, lid, CFrame.new(0, 0.95, 0.02))
	local pad = prop({ Name = "SleepingPad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.7, 0.45, 0.45), Color = Color3.fromRGB(70, 140, 90) })
	attach(folder, body, pad, CFrame.new(0, -1.1, 0.1))
	for _, s in { -1, 1 } do
		local strap = prop({ Name = "Strap", Size = Vector3.new(0.2, 1.3, 0.06), Color = INK })
		attach(folder, torso, strap, CFrame.new(s * 0.42, 0.25, -torso.Size.Z / 2 - 0.03))
	end
	if axe then
		local head = (axe.Colors and axe.Colors[1]) or Color3.fromRGB(170, 174, 180)
		local shaft = (axe.Colors and axe.Colors[2]) or INK
		local stick = prop({ Name = "AxeShaft", Size = Vector3.new(0.12, 2.0, 0.12), Color = shaft })
		attach(folder, body, stick, CFrame.new(0.58, 0.1, 0.42) * CFrame.Angles(0, 0, math.rad(-12)))
		local pick = prop({ Name = "AxeHead", Size = Vector3.new(0.9, 0.14, 0.1), Color = head, Material = Enum.Material.Metal })
		attach(folder, stick, pick, CFrame.new(0, 1.0, 0))
		local spike = prop({ Name = "AxeSpike", Size = Vector3.new(0.08, 0.25, 0.08), Color = head, Material = Enum.Material.Metal })
		attach(folder, stick, spike, CFrame.new(0, -1.1, 0))
	end
end

local function addMask(folder: Instance, head: BasePart)
	local hy = head.Size.Y
	local cup = prop({ Name = "O2Mask", Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.5, 0.42) * hy, Color = Color3.fromRGB(60, 60, 66) })
	attach(folder, head, cup, CFrame.new(0, -hy * 0.24, -hy * 0.55))
	local valve = prop({ Name = "O2Valve", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16, 0.26, 0.26) * hy, Color = Color3.fromRGB(230, 120, 40) })
	attach(folder, cup, valve, CFrame.new(0, -0.03, -0.18 * hy) * CFrame.Angles(0, math.rad(90), 0))
end

-- Paints the body and puts every piece on. `player` may be nil (Dorj).
function CosmeticsService.dress(model: Model, look: { [string]: string }, player: Player?)
	look = Cosmetics.sanitize(look)
	local old = model:FindFirstChild("ClimbLook")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ClimbLook"
	local skin = Cosmetics.get(look, "Skin").Color or Color3.new(1, 0.85, 0.7)
	local suitItem = Cosmetics.get(look, "Suit")
	local cols = suitItem.Colors or { FLEECE, INK, INK, INK }
	local suitOn = player == nil or hasItem(player, "DownSuit")
	local main = if suitOn then cols[1] else FLEECE
	local accent = if suitOn then cols[2] else Color3.fromRGB(60, 70, 64)
	local legs = if suitOn then cols[3] else Color3.fromRGB(50, 52, 58)
	local ends = cols[4]

	local paint = {
		Head = skin,
		UpperTorso = main,
		LowerTorso = accent,
		LeftUpperArm = main,
		RightUpperArm = main,
		LeftLowerArm = main,
		RightLowerArm = main,
		LeftHand = ends,
		RightHand = ends,
		LeftUpperLeg = legs,
		RightUpperLeg = legs,
		LeftLowerLeg = legs,
		RightLowerLeg = legs,
		LeftFoot = ends,
		RightFoot = ends,
	}
	for name, color in paint do
		local p = model:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			p.Color = color
			p.Material = Enum.Material.SmoothPlastic
		end
	end
	local head = model:FindFirstChild("Head") :: BasePart?
	if head then
		-- the face is drawn by the client
		for _, d in head:GetChildren() do
			if d:IsA("Decal") then
				d.Transparency = 1
			end
		end
		if head:IsA("MeshPart") then
			head.TextureID = ""
		end
	end

	-- suit details: a contrasting chest band and cuffs, puffy collar
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	if torso then
		local band = prop({ Name = "ChestBand", Size = Vector3.new(torso.Size.X + 0.04, 0.28, torso.Size.Z + 0.04), Color = accent })
		attach(folder, torso, band, CFrame.new(0, 0.18, 0))
		local collar = prop({ Name = "Collar", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.32, 1.05, 1.05), Color = main })
		attach(folder, torso, collar, CFrame.new(0, torso.Size.Y / 2 + 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)))
		local zip = prop({ Name = "Zip", Size = Vector3.new(0.06, torso.Size.Y * 0.9, 0.04), Color = INK })
		attach(folder, torso, zip, CFrame.new(0, 0, -torso.Size.Z / 2 - 0.01))
	end
	for _, side in { "Left", "Right" } do
		local arm = model:FindFirstChild(side .. "LowerArm") :: BasePart?
		if arm then
			local cuff = prop({ Name = "Cuff", Size = Vector3.new(arm.Size.X + 0.06, 0.16, arm.Size.Z + 0.06), Color = accent })
			attach(folder, arm, cuff, CFrame.new(0, -arm.Size.Y / 2 + 0.08, 0))
		end
	end

	if head then
		local helmet = hasItem(player, "Helmet")
		addHair(folder, head, Cosmetics.get(look, "Hair").Style or "Short", Cosmetics.get(look, "HairColor").Color or INK)
		addHat(folder, head, Cosmetics.get(look, "Hat"), helmet)
		local o2 = player ~= nil and (player:GetAttribute("O2Flow") or 0) > 0 and hasItem(player, "Mask")
		local storm = workspace:GetAttribute("Storm") == true
		addGoggles(folder, head, Cosmetics.get(look, "Goggles"), storm)
		if o2 then
			addMask(folder, head)
		end
	end
	addScarf(folder, model, Cosmetics.get(look, "Scarf"))
	addPack(folder, model, Cosmetics.get(look, "Pack"), if player == nil or hasItem(player, "IceAxe") then Cosmetics.get(look, "Axe") else nil)

	folder.Parent = model
	model:SetAttribute("Look", HttpService:JSONEncode(look))
end

-- Replaces whatever avatar the player joined with by the plain body.
local function plainBody(character: Model, look: { [string]: string })
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local desc = Instance.new("HumanoidDescription")
	local skin = Cosmetics.get(look, "Skin").Color or Color3.new(1, 0.85, 0.7)
	desc.HeadColor = skin
	desc.HeadScale = 1.15 -- a slightly bigger head reads more like anime
	desc.TorsoColor = FLEECE
	desc.LeftArmColor = FLEECE
	desc.RightArmColor = FLEECE
	desc.LeftLegColor = FLEECE
	desc.RightLegColor = FLEECE
	local ok, err = pcall(function()
		humanoid:ApplyDescription(desc)
	end)
	if not ok then
		warn("[Climb] Could not reset avatar:", err)
	end
	for _, d in character:GetChildren() do
		if d:IsA("Accessory") or d:IsA("Clothing") or d:IsA("ShirtGraphic") or d:IsA("BodyColors") then
			d:Destroy()
		end
	end
end

local busy: { [Player]: boolean } = {}
local again: { [Player]: boolean } = {}

local function refresh(player: Player)
	if busy[player] then
		again[player] = true
		return
	end
	local character = player.Character
	if not character or not character.Parent then
		return
	end
	busy[player] = true
	CosmeticsService.dress(character, CosmeticsService.look(player), player)
	busy[player] = nil
	if again[player] then
		again[player] = nil
		task.defer(refresh, player)
	end
end
CosmeticsService.refresh = refresh

local function onCharacter(player: Player, character: Model)
	if not player:HasAppearanceLoaded() then
		player.CharacterAppearanceLoaded:Wait()
	end
	if player.Character ~= character then
		return
	end
	plainBody(character, CosmeticsService.look(player))
	refresh(player)
end

--------------------------------------------------------------------------------

local function processReceipt(info: { [string]: any }): Enum.ProductPurchaseDecision
	local item = Cosmetics.ByProduct[info.ProductId]
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not item then
		warn("[Climb] Receipt for an unknown product", info.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	CosmeticsService.grant(player, item.Id)
	-- only confirm once the purchase is safely stored
	local save = CosmeticsService.save
	if save and not save(player) and not RunService:IsStudio() then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- wear it straight away
	local look = CosmeticsService.look(player)
	look[item.Slot] = item.Id
	player:SetAttribute("Look", HttpService:JSONEncode(look))
	notify:FireClient(player, string.format("%s is yours.", item.Name), "info")
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function CosmeticsService.start()
	MarketplaceService.ProcessReceipt = processReceipt

	Remotes.event("SetLook").OnServerEvent:Connect(function(player, wanted)
		if type(wanted) ~= "table" then
			return
		end
		local clean = {}
		for slot, id in wanted do
			if type(slot) == "string" and type(id) == "string" then
				clean[slot] = id
			end
		end
		local look = allowed(player, clean)
		player:SetAttribute("Look", HttpService:JSONEncode(look))
		player:SetAttribute("LookSet", true)
		refresh(player) -- also ends a try-on of something not bought
	end)

	-- Trying a look on in the wardrobe: worn for 30 seconds, then back to
	-- what you own (sooner if you pick something or close the wardrobe).
	local previews: { [Player]: number } = {}
	Remotes.event("PreviewLook").OnServerEvent:Connect(function(player, wanted)
		local character = player.Character
		if type(wanted) ~= "table" or not character then
			return
		end
		local now = os.clock()
		if previews[player] and now - previews[player] < 0.25 then
			return -- not faster than a few times a second
		end
		previews[player] = now
		local clean = {}
		for s, id in wanted do
			if type(s) == "string" and type(id) == "string" then
				clean[s] = id
			end
		end
		CosmeticsService.dress(character, clean, player)
		task.delay(30, function()
			if previews[player] == now then
				previews[player] = nil
				refresh(player)
			end
		end)
	end)

	-- Items without a developer product yet can be tried in Studio for free,
	-- so the shop can be tested before the products exist.
	Remotes.event("StudioGrant").OnServerEvent:Connect(function(player, id)
		local item = type(id) == "string" and Cosmetics.ById[id]
		if RunService:IsStudio() and item and (item.Price or 0) > 0 then
			CosmeticsService.grant(player, item.Id)
			local look = CosmeticsService.look(player)
			look[item.Slot] = item.Id
			player:SetAttribute("Look", HttpService:JSONEncode(look))
			notify:FireClient(player, string.format("%s is yours (free test in Studio).", item.Name), "info")
		end
	end)

	local WATCH = { "Look", "Item_DownSuit", "Item_Helmet", "Item_IceAxe", "Item_Mask", "O2Flow" }
	local function onPlayer(player: Player)
		for _, key in WATCH do
			player:GetAttributeChangedSignal(key):Connect(function()
				if key == "O2Flow" then
					-- only when the mask goes on or off, not on every flow change
					local on = (player:GetAttribute("O2Flow") or 0) > 0
					if on == player:GetAttribute("MaskOn") then
						return
					end
					player:SetAttribute("MaskOn", on)
				end
				refresh(player)
			end)
		end
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		again[player] = nil
	end)
	workspace:GetAttributeChangedSignal("Storm"):Connect(function()
		for _, player in Players:GetPlayers() do
			refresh(player)
		end
	end)

	-- Dorj
	task.spawn(function()
		local world = workspace:WaitForChild("ClimbWorld", 30)
		local props = world and world:WaitForChild("Props", 30)
		local guide = props and props:FindFirstChild("Guide Dorj")
		if guide and guide:IsA("Model") then
			local hat = guide:FindFirstChild("Hat")
			if hat then
				hat:Destroy()
			end
			CosmeticsService.dress(guide, Cosmetics.Dorj, nil)
			for _, d in guide:GetDescendants() do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					d.Anchored = false
				end
			end
		end
	end)
end

return CosmeticsService
