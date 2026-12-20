-- Expedition logistics: packing at the Base Camp depot, the mess tent and
-- the doctor, pitching tents at camps, sleeping, melting snow, cooking,
-- storing supplies in a tent, your own rope and protection, and the summit.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Route = require(Shared.Route)
local Items = require(Shared.Items)
local MountainBuilder = require(script.Parent.MountainBuilder)
local BodyService = require(script.Parent.BodyService)
local InjuryService = require(script.Parent.InjuryService)

local ExpeditionService = {}

local notify = Remotes.event("Notify")
local openUi = Remotes.event("OpenUi")
local sleepFade = Remotes.event("SleepFade")

local tentsByOwner: { [Player]: { Model } } = {}
local busyUntil: { [Player]: number } = {}

local function rootOf(player: Player): BasePart?
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 then
		return nil
	end
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function near(player: Player, pos: Vector3, dist: number): boolean
	local root = rootOf(player)
	return root ~= nil and (root.Position - pos).Magnitude <= dist
end

local function setCount(player: Player, key: string, n: number)
	local def = Items.Defs[key]
	if def.Worn then
		player:SetAttribute(Items.attr(key), n > 0)
	else
		player:SetAttribute(Items.attr(key), math.max(0, math.floor(n)))
	end
end

-- Starting kit: boots, harness, axe, crampons, helmet; the rest is packed
-- at the depot.
function ExpeditionService.giveStartingKit(player: Player)
	for key, def in Items.Defs do
		if def.Worn then
			player:SetAttribute(Items.attr(key), false)
		else
			player:SetAttribute(Items.attr(key), 0)
		end
	end
	for _, key in { "Harness", "IceAxe", "Crampons", "Helmet" } do
		player:SetAttribute(Items.attr(key), true)
	end
	player:SetAttribute(Items.attr("Bar"), 3)
	player:SetAttribute("Water", 1)
	player:SetAttribute("PackKg", Items.packKg(player))
end

local function refreshWeight(player: Player)
	player:SetAttribute("PackKg", math.floor(Items.packKg(player) * 10) / 10)
end
ExpeditionService.refreshWeight = refreshWeight

--------------------------------------------------------------------------------
-- Base Camp
--------------------------------------------------------------------------------

local function depotSet(player: Player, key: any, wanted: any)
	if type(key) ~= "string" or not Items.Defs[key] or type(wanted) ~= "number" then
		return
	end
	local depot = MountainBuilder.Prompts.Depot
	if not depot or not near(player, depot.Position, 30) then
		notify:FireClient(player, "You can only pack at the Base Camp depot.", "info")
		return
	end
	local def = Items.Defs[key]
	local before = Items.count(player, key)
	local n = if def.Worn then (if wanted > 0 then 1 else 0) else math.clamp(math.floor(wanted), 0, def.Max or 10)
	setCount(player, key, n)
	if Items.packKg(player) > Config.Pack.MaxKg and n > before then
		setCount(player, key, before)
		notify:FireClient(player, string.format("That's more than you can carry (%d kg).", Config.Pack.MaxKg), "info")
	end
	-- a fresh bottle comes full
	if key == "O2Bottle" and Items.count(player, "O2Bottle") > 0 and (player:GetAttribute("O2Litres") or 0) <= 0 then
		player:SetAttribute("O2Litres", Config.Body.O2BottleLitres)
	end
	if key == "Fuel" and Items.count(player, "Fuel") > 0 and (player:GetAttribute("FuelGrams") or 0) <= 0 then
		player:SetAttribute("FuelGrams", Config.Camp.FuelCanister)
	end
	refreshWeight(player)
end

local function mess(player: Player)
	player:SetAttribute("Energy", Config.Body.EnergyMax)
	player:SetAttribute("Hydration", 0)
	player:SetAttribute("Water", Config.Body.BottleCapacity)
	player:SetAttribute("CoreTemp", 37)
	InjuryService.heal(player, 100)
	refreshWeight(player)
	notify:FireClient(player, "Dal bhat, sweet tea, and more tea. Bottles filled. You feel human again.", "info")
end

local function doctor(player: Player)
	local lines = {}
	local frost = player:GetAttribute("Frostbite") or 0
	if (player:GetAttribute("HACE") or 0) > 0 or (player:GetAttribute("HAPE") or 0) > 0 then
		table.insert(lines, "The doctor puts you on oxygen in the medical tent for a day. Your lungs and head clear.")
		player:SetAttribute("HACE", 0)
		player:SetAttribute("HAPE", 0)
	end
	if (player:GetAttribute("AMS") or 0) > 0 then
		player:SetAttribute("AMS", 0)
		table.insert(lines, "Down here, the headache is already fading.")
	end
	if frost >= 50 then
		table.insert(lines, "She looks at your toes for a long time. \"Those won't come back. No more climbing above Camp 3 for you this season.\"")
	elseif frost > 0 then
		player:SetAttribute("Frostbite", 0)
		table.insert(lines, "Warm water for your fingers. The feeling comes back, painfully.")
	end
	local sat = player:GetAttribute("SpO2") or 0
	table.insert(lines, string.format("Pulse oximeter: %d%%, heart rate %d. Acclimatized to about %d m.", math.floor(sat), math.floor(player:GetAttribute("HeartRate") or 0), math.floor((player:GetAttribute("Acclim") or 5150) / 10) * 10))
	openUi:FireClient(player, "Doctor", { Text = table.concat(lines, "\n\n") })
end

--------------------------------------------------------------------------------
-- Tents
--------------------------------------------------------------------------------

local function campAt(pos: Vector3): string?
	for name, camp in MountainBuilder.Camps do
		if (camp.Center - pos).Magnitude < camp.Radius then
			return name
		end
	end
	return nil
end

local function cacheOf(tent: Model): { [string]: number }
	local raw = tent:GetAttribute("Cache")
	if type(raw) == "string" then
		local ok, t = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(t) == "table" then
			return t
		end
	end
	return {}
end

local function saveCache(tent: Model, cache: { [string]: number })
	tent:SetAttribute("Cache", HttpService:JSONEncode(cache))
end

-- Has it in the pack or in the tent.
local function available(player: Player, tent: Model?, key: string): boolean
	if Items.count(player, key) > 0 then
		return true
	end
	return tent ~= nil and (cacheOf(tent)[key] or 0) > 0
end

local function sendTentUi(player: Player, tent: Model)
	openUi:FireClient(player, "Tent", { Tent = tent, Cache = cacheOf(tent), Camp = tent:GetAttribute("CampName") })
end

local function pitchTent(player: Player)
	local root = rootOf(player)
	if not root then
		return
	end
	if Items.count(player, "Tent") <= 0 then
		notify:FireClient(player, "You have no tent in your pack.", "info")
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -8, 0), params)
	if not hit then
		notify:FireClient(player, "There's no ground here to pitch on.", "info")
		return
	end
	local slope = math.deg(math.acos(math.clamp(hit.Normal.Y, -1, 1)))
	if slope > Config.Camp.MaxSlopeToPitch then
		notify:FireClient(player, string.format("Too steep (%d°). Find a flatter spot, or a camp platform.", math.floor(slope)), "info")
		return
	end
	for _, other in (MountainBuilder.folder("Tents")):GetChildren() do
		if other:IsA("Model") and other.PrimaryPart and (other.PrimaryPart.Position - hit.Position).Magnitude < 9 then
			notify:FireClient(player, "Too close to another tent.", "info")
			return
		end
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		look = Vector3.zAxis
	end
	local base = CFrame.lookAt(hit.Position, hit.Position + look.Unit)
	local color = Color3.fromHSV((player.UserId % 360) / 360, 0.65, 0.8)
	local tent = MountainBuilder.makeTentModel(base * CFrame.new(0, 0, 6), color, 1)
	tent.Name = player.Name .. "'s tent"
	local camp = campAt(hit.Position) or "Bivouac"
	tent:SetAttribute("Owner", player.UserId)
	tent:SetAttribute("CampName", camp)
	tent:SetAttribute("Meters", math.floor(Route.meters(hit.Position.Y)))
	saveCache(tent, {})
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Tent"
	prompt.ActionText = "Enter tent"
	prompt.ObjectText = player.DisplayName .. "'s tent"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = tent.PrimaryPart
	prompt.Triggered:Connect(function(who)
		if who.UserId == tent:GetAttribute("Owner") then
			sendTentUi(who, tent)
		else
			notify:FireClient(who, "Someone else's tent. You leave it alone.", "info")
		end
	end)
	tent.Parent = MountainBuilder.folder("Tents")
	setCount(player, "Tent", Items.count(player, "Tent") - 1)
	refreshWeight(player)
	tentsByOwner[player] = tentsByOwner[player] or {}
	table.insert(tentsByOwner[player], tent)
	notify:FireClient(player, string.format("Tent pitched%s. Guylines buried, door away from the wind.", if camp ~= "Bivouac" then " at " .. camp else ""), "info")
end

local function stoveFuel(player: Player, tent: Model, grams: number): boolean
	-- burn gas from the open canister, opening new ones from pack or tent
	local left = player:GetAttribute("FuelGrams") or 0
	while left < grams do
		if Items.count(player, "Fuel") > 0 then
			setCount(player, "Fuel", Items.count(player, "Fuel") - 1)
		else
			local cache = cacheOf(tent)
			if (cache.Fuel or 0) <= 0 then
				player:SetAttribute("FuelGrams", left)
				return false
			end
			cache.Fuel -= 1
			saveCache(tent, cache)
		end
		left += Config.Camp.FuelCanister
	end
	player:SetAttribute("FuelGrams", left - grams)
	return true
end

local function inTent(player: Player, tent: Model): boolean
	return tent.PrimaryPart ~= nil and near(player, tent.PrimaryPart.Position, 12)
end

local function sleepIn(player: Player, hours: number, tent: Model?, bag: boolean)
	local now = os.clock()
	if (busyUntil[player] or 0) > now then
		return
	end
	busyUntil[player] = now + 8
	BodyService.setShelter(player, true, bag, false)
	local summary = BodyService.sleep(player, hours, bag)
	InjuryService.heal(player, if hours >= 8 then 60 else 15)
	if tent then
		player:SetAttribute("SpawnTent", tent:GetFullName())
		ExpeditionService.spawnTent[player] = tent
	end
	sleepFade:FireClient(player, hours, summary)
	-- alone on the server: the night passes for real
	if #Players:GetPlayers() == 1 then
		task.delay(3, function()
			Lighting.ClockTime = (Lighting.ClockTime + hours) % 24
		end)
	end
end

local function tentAction(player: Player, tent: any, action: any, arg: any)
	if typeof(tent) ~= "Instance" or not tent:IsA("Model") or tent:GetAttribute("Owner") ~= player.UserId then
		return
	end
	if type(action) ~= "string" or not inTent(player, tent) then
		return
	end
	local now = os.clock()
	if (busyUntil[player] or 0) > now then
		notify:FireClient(player, "Busy.", "info")
		return
	end
	if action == "Sleep" or action == "Rest" then
		local hours = if action == "Sleep" then Config.Body.SleepHours else Config.Body.RestHours
		sleepIn(player, hours, tent, available(player, tent, "SleepingBag"))
	elseif action == "Melt" then
		if not available(player, tent, "Stove") then
			notify:FireClient(player, "No stove. No water.", "info")
			return
		end
		local room = Config.Body.BottleCapacity - (player:GetAttribute("Water") or 0)
		local litres = math.min(type(arg) == "number" and arg or room, room)
		if litres < 0.1 then
			notify:FireClient(player, "Your bottles are full.", "info")
			return
		end
		if not stoveFuel(player, tent, litres * Config.Camp.FuelPerLitre) then
			notify:FireClient(player, "Out of gas.", "warn")
			return
		end
		local seconds = litres * Config.Camp.MeltSecondsPerLitre
		busyUntil[player] = now + seconds
		player:SetAttribute("Busy", "Melting snow")
		player:SetAttribute("BusyUntil", workspace:GetServerTimeNow() + seconds)
		player:SetAttribute("BusyTotal", seconds)
		BodyService.setShelter(player, true, available(player, tent, "SleepingBag"), true)
		task.delay(seconds, function()
			player:SetAttribute("Busy", nil)
			if inTent(player, tent) then
				player:SetAttribute("Water", math.min(Config.Body.BottleCapacity, (player:GetAttribute("Water") or 0) + litres))
				BodyService.drink(player, 0.3) -- you drink the first brew straight from the pot
				refreshWeight(player)
				notify:FireClient(player, string.format("%.1f L of water, tasting of gas and nylon.", litres), "info")
			end
		end)
	elseif action == "Cook" then
		if not available(player, tent, "Meal") then
			notify:FireClient(player, "No meals left.", "info")
			return
		end
		if (player:GetAttribute("Water") or 0) < Config.Camp.MealWater then
			notify:FireClient(player, "Not enough water to cook with. Melt snow first.", "info")
			return
		end
		if not available(player, tent, "Stove") or not stoveFuel(player, tent, 8) then
			notify:FireClient(player, "You need a stove and gas to boil water.", "info")
			return
		end
		if Items.count(player, "Meal") > 0 then
			setCount(player, "Meal", Items.count(player, "Meal") - 1)
		else
			local cache = cacheOf(tent)
			cache.Meal -= 1
			saveCache(tent, cache)
		end
		player:SetAttribute("Water", (player:GetAttribute("Water") or 0) - Config.Camp.MealWater)
		local kcal = BodyService.eat(player, 800)
		BodyService.drink(player, Config.Camp.MealWater)
		player:SetAttribute("MealsCooked", (player:GetAttribute("MealsCooked") or 0) + 1)
		refreshWeight(player)
		notify:FireClient(player, string.format("You force down most of it. +%d kcal.%s", math.floor(kcal), if kcal < 600 then " Up here nothing tastes of anything." else ""), "info")
	elseif action == "Store" or action == "Take" then
		if type(arg) ~= "string" or not Items.Defs[arg] or Items.Defs[arg].Worn then
			return
		end
		local cache = cacheOf(tent)
		if action == "Store" and Items.count(player, arg) > 0 then
			setCount(player, arg, Items.count(player, arg) - 1)
			cache[arg] = (cache[arg] or 0) + 1
		elseif action == "Take" and (cache[arg] or 0) > 0 then
			cache[arg] -= 1
			setCount(player, arg, Items.count(player, arg) + 1)
			if Items.packKg(player) > Config.Pack.MaxKg then
				setCount(player, arg, Items.count(player, arg) - 1)
				cache[arg] += 1
				notify:FireClient(player, "Your pack is too heavy.", "info")
			end
			if arg == "O2Bottle" and (player:GetAttribute("O2Litres") or 0) <= 0 then
				player:SetAttribute("O2Litres", Config.Body.O2BottleLitres)
			end
		end
		saveCache(tent, cache)
		refreshWeight(player)
	elseif action == "Strike" then
		local cache = cacheOf(tent)
		for key, n in cache do
			if n > 0 then
				setCount(player, key, Items.count(player, key) + n)
			end
		end
		setCount(player, "Tent", Items.count(player, "Tent") + 1)
		refreshWeight(player)
		if ExpeditionService.spawnTent[player] == tent then
			ExpeditionService.spawnTent[player] = nil
		end
		tent:Destroy()
		notify:FireClient(player, "Tent struck and packed, with everything that was inside it.", "info")
		openUi:FireClient(player, "Close", {})
		return
	end
	sendTentUi(player, tent)
end

--------------------------------------------------------------------------------
-- Things you use on the move
--------------------------------------------------------------------------------

local function useItem(player: Player, what: any)
	local now = os.clock()
	if (busyUntil[player] or 0) > now then
		return
	end
	if what == "Bar" then
		if Items.count(player, "Bar") <= 0 then
			notify:FireClient(player, "No bars left.", "info")
			return
		end
		setCount(player, "Bar", Items.count(player, "Bar") - 1)
		local kcal = BodyService.eat(player, 280)
		busyUntil[player] = now + 2
		notify:FireClient(player, string.format("A frozen bar, chewed slowly. +%d kcal.", math.floor(kcal)), "info")
	elseif what == "Drink" then
		local w = player:GetAttribute("Water") or 0
		if w < 0.05 then
			notify:FireClient(player, "Your bottles are empty. Melt snow in a tent.", "info")
			return
		end
		local sip = math.min(w, Config.Body.SipLitres)
		player:SetAttribute("Water", w - sip)
		BodyService.drink(player, sip)
		busyUntil[player] = now + 1.5
	elseif what == "Dex" then
		if Items.count(player, "Dex") <= 0 then
			return
		end
		setCount(player, "Dex", Items.count(player, "Dex") - 1)
		player:SetAttribute("DexUntil", workspace:GetServerTimeNow() + 360)
		player:SetAttribute("AMS", math.max(0, (player:GetAttribute("AMS") or 0) - 30))
		notify:FireClient(player, "Dexamethasone, 8 mg. It masks the symptoms for a few hours. It does not cure anything. Go down.", "info")
	elseif what == "Nifedipine" then
		if Items.count(player, "Nifedipine") <= 0 then
			return
		end
		setCount(player, "Nifedipine", Items.count(player, "Nifedipine") - 1)
		player:SetAttribute("NifUntil", workspace:GetServerTimeNow() + 360)
		player:SetAttribute("HAPE", math.max(0, (player:GetAttribute("HAPE") or 0) - 15))
		notify:FireClient(player, "Nifedipine. The pressure in your lungs eases a little. Go down.", "info")
	end
	refreshWeight(player)
end

--------------------------------------------------------------------------------
-- Your own rope: lead where there are no fixed lines
--------------------------------------------------------------------------------

local PIECE_FOR = {
	[Enum.Material.Glacier] = "IceScrew",
	[Enum.Material.Ice] = "IceScrew",
	[Enum.Material.Snow] = "Picket",
}

local function ownRope(player: Player): Model
	local folder = MountainBuilder.folder("FixedRopes")
	local name = "Own_" .. player.UserId
	local m = folder:FindFirstChild(name) :: Model?
	if not m then
		local model = Instance.new("Model")
		model.Name = name
		model:SetAttribute("FixedRope", true)
		model:SetAttribute("Own", player.UserId)
		model:SetAttribute("Color", Color3.fromRGB(230, 120, 30))
		model:SetAttribute("Count", 0)
		model.Parent = folder
		m = model
	end
	return m :: Model
end

local function placeProtection(player: Player, pos: any, normal: any): (number?, string?)
	if typeof(pos) ~= "Vector3" or typeof(normal) ~= "Vector3" then
		return nil, nil
	end
	if not near(player, pos, 9) then
		return nil, "Too far away."
	end
	if not Items.has(player, "Rope") then
		return nil, "You need your own rope to lead. Pack one at the depot."
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(pos + normal * 2, -normal * 4, params)
	if not hit then
		return nil, "Nothing solid there."
	end
	local piece = PIECE_FOR[hit.Material] or "Piton"
	if Items.count(player, piece) <= 0 then
		return nil, string.format("No %s left.", string.lower(Items.Defs[piece].Name))
	end
	local model = ownRope(player)
	local count = model:GetAttribute("Count") or 0
	if count > 0 then
		local prev = model:FindFirstChild("A" .. count) :: BasePart?
		local used = model:GetAttribute("RopeUsed") or 0
		if prev then
			used += (prev.Position - hit.Position).Magnitude
		end
		if used > Config.Rope.OwnRopeLength then
			return nil, "The rope is out. Build an anchor, or go back down."
		end
		model:SetAttribute("RopeUsed", used)
	end
	setCount(player, piece, Items.count(player, piece) - 1)
	refreshWeight(player)
	MountainBuilder.addAnchor(model, hit.Position + hit.Normal * 0.4, hit.Material)
	return model:GetAttribute("Count"), piece
end

local function resetOwnRope(player: Player)
	local folder = MountainBuilder.folder("FixedRopes")
	local m = folder and folder:FindFirstChild("Own_" .. player.UserId)
	if m then
		-- you strip what you can reach; the rest stays on the mountain
		m:Destroy()
	end
end

--------------------------------------------------------------------------------

ExpeditionService.spawnTent = {} :: { [Player]: Model? }

function ExpeditionService.spawnFor(player: Player): (CFrame, string)
	local tent = ExpeditionService.spawnTent[player]
	if tent and tent.Parent and tent.PrimaryPart then
		local cf = tent.PrimaryPart.CFrame * CFrame.new(0, 1, -6)
		return CFrame.lookAt(cf.Position, tent.PrimaryPart.Position * Vector3.new(1, 0, 1) + Vector3.new(0, cf.Position.Y, 0)),
			tent:GetAttribute("CampName") or "your tent"
	end
	return MountainBuilder.Spawn, "Base Camp"
end

function ExpeditionService.clearTents(player: Player)
	for _, tent in tentsByOwner[player] or {} do
		if tent.Parent then
			tent:Destroy()
		end
	end
	tentsByOwner[player] = nil
	ExpeditionService.spawnTent[player] = nil
	resetOwnRope(player)
end

-- Shelter: near your own tent (or a Base Camp tent) you are out of the wind.
local function shelterLoop()
	while true do
		task.wait(1)
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			if root then
				local sheltered, bag, stove = false, false, false
				for _, key in { "Mess", "BaseTent", "Doctor" } do
					local p = MountainBuilder.Prompts[key]
					if p and (p.Position - root.Position).Magnitude < 12 then
						sheltered, bag, stove = true, true, key == "Mess"
					end
				end
				for _, tent in tentsByOwner[player] or {} do
					if tent.Parent and inTent(player, tent) then
						sheltered = true
						bag = available(player, tent, "SleepingBag")
						stove = player:GetAttribute("Busy") == "Melting snow"
					end
				end
				BodyService.setShelter(player, sheltered, bag, stove)
			end
		end
	end
end

function ExpeditionService.start()
	Remotes.event("DepotSet").OnServerEvent:Connect(depotSet)
	Remotes.event("TentAction").OnServerEvent:Connect(tentAction)
	Remotes.event("PitchTent").OnServerEvent:Connect(pitchTent)
	Remotes.event("UseItem").OnServerEvent:Connect(useItem)
	Remotes.event("OwnRopeReset").OnServerEvent:Connect(resetOwnRope)
	Remotes.func("PlaceProtection").OnServerInvoke = placeProtection

	local prompts = MountainBuilder.Prompts
	local function hook(key: string, fn: (Player) -> ())
		local host = prompts[key]
		local prompt = host and host:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Triggered:Connect(fn)
		end
	end
	hook("Depot", function(player)
		openUi:FireClient(player, "Depot", {})
	end)
	hook("Mess", mess)
	hook("Doctor", doctor)
	hook("BaseTent", function(player)
		openUi:FireClient(player, "BaseTent", {})
	end)
	Remotes.event("TentAction").OnServerEvent:Connect(function(player, tent, action)
		-- Base Camp tent: a string instead of a model
		if tent == "BaseTent" and (action == "Sleep" or action == "Rest") then
			local host = prompts.BaseTent
			if host and near(player, host.Position, 14) then
				ExpeditionService.spawnTent[player] = nil
				sleepIn(player, if action == "Sleep" then Config.Body.SleepHours else Config.Body.RestHours, nil, true)
			end
		end
	end)

	-- the summit
	local summit = MountainBuilder.Summit
	if summit then
		local stood: { [Player]: number } = {}
		summit.Touched:Connect(function(hit)
			local character = hit:FindFirstAncestorOfClass("Model")
			local player = character and Players:GetPlayerFromCharacter(character)
			if not player or (stood[player] or 0) > os.clock() - 120 then
				return
			end
			stood[player] = os.clock()
			player:SetAttribute("Summits", (player:GetAttribute("Summits") or 0) + 1)
			local noO2 = not BodyService.usedOxygen(player)
			if noO2 then
				player:SetAttribute("SummitsNoO2", (player:GetAttribute("SummitsNoO2") or 0) + 1)
			end
			notify:FireClient(player, "Summit of the Kharaan Spire  ·  8,546 m", "big")
			task.delay(3, function()
				notify:FireClient(player, "There is nothing higher. Only the way down, which is where most people die.", "thought")
			end)
			notify:FireAllClients(
				string.format("%s stood on the summit of the Kharaan Spire%s.", player.DisplayName, if noO2 then ", without bottled oxygen" else ""),
				"info"
			)
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		ExpeditionService.clearTents(player)
		busyUntil[player] = nil
	end)
	task.spawn(shelterLoop)
end

return ExpeditionService
