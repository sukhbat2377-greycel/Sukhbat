-- Life at Base Camp beyond the depot: the job board outside the expedition
-- office (load carries, rotations, clean-ups, paid in rupees), the
-- outfitter that sells lighter gear for those rupees, the weather board in
-- the comms tent, the climbers' boards, and the old oxygen bottles on the
-- route that can be carried down.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Remotes = require(Shared.Remotes)
local Jobs = require(Shared.Jobs)
local Outfitter = require(Shared.Outfitter)
local Items = require(Shared.Items)
local Config = require(Shared.Config)
local ItemArt = require(Shared.ItemArt)
local MountainBuilder = require(script.Parent.MountainBuilder)
local ExpeditionService = require(script.Parent.ExpeditionService)

local BaseCampService = {}

local notify = Remotes.event("Notify")
local openUi = Remotes.event("OpenUi")

local BOTTLE_BOUNTY = 60 -- rupees for an old bottle brought down without a job
local BOTTLE_RESPAWN = 600

--------------------------------------------------------------------------------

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

local function campAt(pos: Vector3): string?
	for name, camp in MountainBuilder.Camps do
		if (camp.Center - pos).Magnitude < camp.Radius then
			return name
		end
	end
	return nil
end

local function decodeList(s: any): { string }
	if type(s) ~= "string" then
		return {}
	end
	local ok, v = pcall(HttpService.JSONDecode, HttpService, s)
	return if ok and type(v) == "table" then v else {}
end

local function credits(player: Player): number
	local c = player:GetAttribute("Credits")
	return if type(c) == "number" then c else 0
end

local function pay(player: Player, amount: number, why: string)
	player:SetAttribute("Credits", credits(player) + amount)
	notify:FireClient(player, string.format("%s  ·  +Rs %d", why, amount), "big")
end

local function refresh(player: Player)
	ExpeditionService.refreshWeight(player)
end

--------------------------------------------------------------------------------
-- upgrades

local function owned(player: Player): { [string]: boolean }
	local set = {}
	for _, id in decodeList(player:GetAttribute("Upgrades")) do
		set[id] = true
	end
	return set
end

-- Puts the weights of bought gear on the player (read by Items.kgOf).
function BaseCampService.applyUpgrades(player: Player)
	local set = owned(player)
	for _, u in Outfitter.List do
		if u.Item ~= "" then
			player:SetAttribute("Kg_" .. u.Item, if set[u.Id] then u.Kg else nil)
		end
		if u.Forecast then
			player:SetAttribute("HasRadio", set[u.Id] == true)
		end
	end
	refresh(player)
end

local function buy(player: Player, id: any)
	if type(id) ~= "string" then
		return
	end
	local u = Outfitter.ById[id]
	local shop = MountainBuilder.Prompts.Shop
	if not u or not shop or not near(player, shop.Position, 30) then
		return
	end
	local set = owned(player)
	if set[id] then
		return
	end
	if credits(player) < u.Price then
		notify:FireClient(player, string.format("You need Rs %d. Take a job from the board outside the office.", u.Price), "info")
		return
	end
	player:SetAttribute("Credits", credits(player) - u.Price)
	local list = decodeList(player:GetAttribute("Upgrades"))
	table.insert(list, id)
	player:SetAttribute("Upgrades", HttpService:JSONEncode(list))
	BaseCampService.applyUpgrades(player)
	notify:FireClient(player, string.format("%s  ·  yours", u.Name), "big")
	if BaseCampService.save then
		task.spawn(BaseCampService.save, player)
	end
	openUi:FireClient(player, "Shop", { Owned = owned(player) })
end

--------------------------------------------------------------------------------
-- jobs

local function currentJob(player: Player): Jobs.Job?
	local id = player:GetAttribute("Job")
	return if type(id) == "string" then Jobs.ById[id] else nil
end

-- The load in your pack that isn't yours: the job's, and old bottles.
local function updateLoad(player: Player)
	local job = currentJob(player)
	local kg = (if job then job.Kg else 0) + (player:GetAttribute("OldBottles") or 0) * Jobs.OldBottleKg
	player:SetAttribute("JobKg", if kg > 0 then kg else nil)
	refresh(player)
end

local function clearJob(player: Player)
	player:SetAttribute("Job", nil)
	player:SetAttribute("JobStage", nil)
	player:SetAttribute("JobTo", nil)
	updateLoad(player)
end

local function boardData(player: Player)
	local now = workspace:GetServerTimeNow()
	local rot = Jobs.rotation(now)
	local offers = {}
	for _, j in Jobs.offersFor(rot, player:GetAttribute("BestMeters") or 0) do
		table.insert(offers, j.Id)
	end
	return {
		Offers = offers,
		EndsAt = (rot + 1) * Jobs.RotationSeconds,
		Current = player:GetAttribute("Job"),
	}
end

local function jobAction(player: Player, action: any, id: any)
	local board = MountainBuilder.Prompts.Jobs
	if action == "drop" then
		if currentJob(player) then
			clearJob(player)
			notify:FireClient(player, "You hand the job back. Someone else will carry it.", "info")
		end
	elseif action == "accept" and type(id) == "string" then
		if not board or not near(player, board.Position, 30) then
			return
		end
		if currentJob(player) then
			notify:FireClient(player, "Finish or drop the job you have first.", "info")
			return
		end
		local data = boardData(player)
		if not table.find(data.Offers, id) then
			notify:FireClient(player, "That job is gone from the board.", "info")
			return
		end
		local job = Jobs.ById[id]
		player:SetAttribute("Job", job.Id)
		updateLoad(player)
		if Items.packKg(player) > Config.Pack.MaxKg then
			clearJob(player)
			notify:FireClient(player, string.format("Your pack is too full for a %d kg load. Leave something at the depot.", job.Kg), "info")
			openUi:FireClient(player, "Jobs", boardData(player))
			return
		end
		player:SetAttribute("JobTo", job.To)
		player:SetAttribute("JobStage", "out")
		local how = if job.Kind == "Carry"
			then string.format("A %d kg load goes in your pack. Take it to %s.", job.Kg, job.To)
			elseif job.Kind == "Rotation" then string.format("Reach %s, then come back down to Base Camp.", job.To)
			else string.format("Find %d old oxygen bottles on the route and bring them down.", job.Count or 1)
		notify:FireClient(player, "Job taken  ·  " .. job.Title, "big")
		task.delay(2, function()
			notify:FireClient(player, how, "info")
		end)
	end
	openUi:FireClient(player, "Jobs", boardData(player))
end

local function checkJob(player: Player)
	local root = rootOf(player)
	if not root then
		return
	end
	local here = campAt(root.Position)
	local bottles = player:GetAttribute("OldBottles") or 0
	local job = currentJob(player)
	if job then
		local stage = player:GetAttribute("JobStage")
		if job.Kind == "Carry" and here == job.To then
			clearJob(player)
			pay(player, job.Pay, "Load delivered to " .. job.To)
		elseif job.Kind == "Rotation" then
			if stage == "out" and here == job.To then
				player:SetAttribute("JobStage", "back")
				player:SetAttribute("JobTo", "Base Camp")
				notify:FireClient(player, string.format("You've touched %s. Now down to Base Camp to recover.", job.To), "info")
			elseif stage == "back" and here == "Base Camp" then
				clearJob(player)
				pay(player, job.Pay, "Rotation done")
			end
		elseif job.Kind == "Cleanup" and here == "Base Camp" and bottles >= (job.Count or 1) then
			bottles -= job.Count or 1
			player:SetAttribute("OldBottles", bottles)
			clearJob(player)
			job = nil
			pay(player, job.Pay, "The mountain is a little cleaner")
		end
	end
	-- bottles brought down without a job still earn the deposit
	if here == "Base Camp" and bottles > 0 and not (job and job.Kind == "Cleanup") then
		player:SetAttribute("OldBottles", 0)
		updateLoad(player)
		pay(player, bottles * BOTTLE_BOUNTY, string.format("%d old bottle%s recycled", bottles, if bottles > 1 then "s" else ""))
	end
end

--------------------------------------------------------------------------------
-- old bottles on the route

local function hookBottles()
	local world = MountainBuilder.World
	if not world then
		return
	end
	for _, d in world:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "OldO2Bottle" and d.Position.Y > MountainBuilder.Camps["Base Camp"].Center.Y + 60 then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "PickUp"
			prompt.ActionText = "Carry it down"
			prompt.ObjectText = "Empty oxygen bottle"
			prompt.HoldDuration = 0.6
			prompt.MaxActivationDistance = 8
			prompt.RequiresLineOfSight = false
			prompt.Parent = d
			prompt.Triggered:Connect(function(player)
				if d.Transparency > 0.5 then
					return
				end
				player:SetAttribute("OldBottles", (player:GetAttribute("OldBottles") or 0) + 1)
				updateLoad(player)
				local job = currentJob(player)
				local n = player:GetAttribute("OldBottles")
				notify:FireClient(
					player,
					if job and job.Kind == "Cleanup"
						then string.format("Old bottle %d of %d. Heavy, empty, and somebody else's.", n, job.Count or 1)
						else "Somebody left this. You strap it to your pack.",
					"info"
				)
				d.Transparency = 1
				prompt.Enabled = false
				task.delay(BOTTLE_RESPAWN, function()
					d.Transparency = 0
					prompt.Enabled = true
				end)
			end)
		end
	end
end

--------------------------------------------------------------------------------
-- boards at Base Camp: climbers, and the weather

local function setLines(board: BasePart?, title: string, lines: { string })
	if not board then
		return
	end
	local gui = board:FindFirstChild("Board")
	local list = gui and gui:FindFirstChild("Lines")
	if not list then
		return
	end
	local head = gui:FindFirstChild("Title")
	if head and head:IsA("TextLabel") then
		head.Text = title
	end
	for i = 1, 8 do
		local l = list:FindFirstChild("L" .. i)
		if l and l:IsA("TextLabel") then
			l.Text = lines[i] or ""
		end
	end
end

local function clock(t: number): string
	return string.format("%02d:%02d", math.floor(t) % 24, math.floor((t % 1) * 60))
end

local function updateBoards()
	local list = Players:GetPlayers()
	table.sort(list, function(a, b)
		return (a:GetAttribute("BestMeters") or 0) > (b:GetAttribute("BestMeters") or 0)
	end)
	local high = {}
	for i, p in list do
		if i > 8 then
			break
		end
		table.insert(high, string.format("%d. %s  —  %s m", i, p.DisplayName, tostring(math.floor(p:GetAttribute("BestMeters") or 0))))
	end
	setLines(MountainBuilder.Prompts.BoardHigh, "HIGHEST THIS SEASON", high)

	table.sort(list, function(a, b)
		return (a:GetAttribute("Summits") or 0) > (b:GetAttribute("Summits") or 0)
	end)
	local sums = {}
	for i, p in list do
		local n = p:GetAttribute("Summits") or 0
		if i > 8 or n <= 0 then
			break
		end
		table.insert(sums, string.format("%d. %s  —  %d", i, p.DisplayName, n))
	end
	if #sums == 0 then
		sums = { "Nobody yet.", "", "Be the first." }
	end
	setLines(MountainBuilder.Prompts.BoardSummits, "SUMMITS", sums)

	local now = ReplicatedStorage:GetAttribute("Weather") or "Clear"
	local nextW = ReplicatedStorage:GetAttribute("NextWeather")
	local at = ReplicatedStorage:GetAttribute("NextWeatherAt")
	local lines = {
		"NOW:  " .. string.upper(now),
		string.format("Wind %d km/h", math.floor((ReplicatedStorage:GetAttribute("WindStrength") or 0) * 2.2)),
		"",
	}
	if type(nextW) == "string" and type(at) == "number" then
		local mins = math.max(0, (at - workspace:GetServerTimeNow()) * Config.GameMinutesPerSecond)
		local when = (Lighting.ClockTime + mins / 60) % 24
		table.insert(lines, "NEXT:  " .. string.upper(nextW))
		table.insert(lines, "from about " .. clock(when))
	end
	setLines(MountainBuilder.Prompts.BoardWeather, "FORECAST", lines)
end

--------------------------------------------------------------------------------

BaseCampService.save = nil :: ((Player) -> boolean)?

local function onPlayer(player: Player)
	task.spawn(function()
		while player.Parent and player:GetAttribute("DataLoaded") ~= true do
			task.wait(0.5)
		end
		if not player.Parent then
			return
		end
		BaseCampService.applyUpgrades(player)
		local lastSummits = player:GetAttribute("Summits") or 0
		player:GetAttributeChangedSignal("Summits"):Connect(function()
			local n = player:GetAttribute("Summits") or 0
			if n > lastSummits then
				task.delay(6, function()
					pay(player, Jobs.SummitPay, "Summit bonus from the expedition")
				end)
			end
			lastSummits = n
		end)
	end)
end

-- The gear meshes, copied where clients can see them, for the menu pictures.
local function shareIcons()
	local lib = ServerStorage:FindFirstChild("ClimbAssets")
	if not lib or ReplicatedStorage:FindFirstChild("ClimbIcons") then
		return
	end
	local icons = Instance.new("Folder")
	icons.Name = "ClimbIcons"
	for key in ItemArt.Meshes do
		local src = lib:FindFirstChild(key)
		if src and src:IsA("Model") then
			src:Clone().Parent = icons
		end
	end
	icons.Parent = ReplicatedStorage
end

function BaseCampService.start()
	shareIcons()
	Remotes.event("JobAction").OnServerEvent:Connect(jobAction)
	Remotes.event("ShopBuy").OnServerEvent:Connect(buy)
	local function hook(key: string, fn: (Player) -> ())
		local host = MountainBuilder.Prompts[key]
		local prompt = host and host:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Triggered:Connect(fn)
		end
	end
	hook("Jobs", function(player)
		openUi:FireClient(player, "Jobs", boardData(player))
	end)
	hook("Shop", function(player)
		openUi:FireClient(player, "Shop", { Owned = owned(player) })
	end)
	hookBottles()
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerAdded:Connect(onPlayer)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, p in Players:GetPlayers() do
				checkJob(p)
			end
		end
	end)
	task.spawn(function()
		while true do
			pcall(updateBoards)
			task.wait(5)
		end
	end)
end

return BaseCampService
