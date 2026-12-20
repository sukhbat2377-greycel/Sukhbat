-- Players: saved progress, leaderboard, where you spawn, and what a death
-- costs you.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Items = require(Shared.Items)
local BodyService = require(script.Parent.BodyService)
local ExpeditionService = require(script.Parent.ExpeditionService)
local CosmeticsService = require(script.Parent.CosmeticsService)
local BaseCampService = require(script.Parent.BaseCampService)

local PlayerService = {}

local notify = Remotes.event("Notify")

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[Climb] DataStore unavailable, progress will not be saved:", result)
	end
end

-- What carries over between sessions. Acclimatization fades while you are
-- away (about 50 m a real hour), frostbite does not.
local SAVED = {
	"Summits",
	"SummitsNoO2",
	"BestMeters",
	"TutorialStep",
	"TutorialDone",
	"Acclim",
	"Frostbite",
	"Owned", -- JSON list of bought looks
	"Look", -- JSON: what you wear
	"LookSet", -- went through the character creator
	"Credits", -- rupees earned working for the expedition
	"Upgrades", -- JSON list of lighter gear bought at the outfitter
}

local function load(player: Player)
	local data = nil
	if store then
		local ok, result = pcall(function()
			return (store :: DataStore):GetAsync("p_" .. player.UserId)
		end)
		if ok then
			data = result
		else
			warn("[Climb] Load failed for", player.Name, result)
		end
	end
	BodyService.reset(player, false)
	ExpeditionService.giveStartingKit(player)
	player:SetAttribute("Summits", 0)
	player:SetAttribute("SummitsNoO2", 0)
	player:SetAttribute("BestMeters", Config.BaseCampMeters)
	player:SetAttribute("TutorialStep", 0)
	player:SetAttribute("TutorialDone", false)
	player:SetAttribute("Credits", 0)
	if type(data) == "table" then
		for _, key in SAVED do
			if data[key] ~= nil then
				player:SetAttribute(key, data[key])
			end
		end
		if type(data.SavedAt) == "number" and type(data.Acclim) == "number" then
			local hours = (os.time() - data.SavedAt) / 3600
			player:SetAttribute("Acclim", math.max(Config.Body.AcclimStart, data.Acclim - 50 * hours))
		end
	end
	player:SetAttribute("DataLoaded", true)
end

local function save(player: Player): boolean
	if not store then
		return false
	end
	if player:GetAttribute("DataLoaded") ~= true then
		return false -- never overwrite saved progress with defaults
	end
	local data = { SavedAt = os.time() }
	for _, key in SAVED do
		data[key] = player:GetAttribute(key)
	end
	local ok, err = pcall(function()
		(store :: DataStore):SetAsync("p_" .. player.UserId, data)
	end)
	if not ok then
		warn("[Climb] Save failed for", player.Name, err)
	end
	return ok
end

local function makeLeaderstats(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local best = Instance.new("IntValue")
	best.Name = "Highest (m)"
	best.Parent = stats
	local summits = Instance.new("IntValue")
	summits.Name = "Summits"
	summits.Parent = stats
	local function refresh()
		best.Value = math.floor(player:GetAttribute("BestMeters") or 0)
		summits.Value = player:GetAttribute("Summits") or 0
	end
	refresh()
	stats.Parent = player
	player:GetAttributeChangedSignal("BestMeters"):Connect(refresh)
	player:GetAttributeChangedSignal("Summits"):Connect(refresh)
end

local handled = setmetatable({}, { __mode = "k" })

local function onCharacter(player: Player, character: Model)
	if handled[character] then
		return
	end
	handled[character] = true
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	-- no automatic health regeneration: rest heals, walking doesn't
	local regen = character:FindFirstChild("Health")
	if regen and regen:IsA("Script") then
		regen:Destroy()
	end
	player:SetAttribute("Injury_Ankle", false)
	local cf, where = ExpeditionService.spawnFor(player)
	task.defer(function()
		character:PivotTo(cf + Vector3.new(0, 1, 0))
	end)
	if player:GetAttribute("Died") then
		player:SetAttribute("Died", false)
		task.delay(2, function()
			notify:FireClient(
				player,
				if where == "Base Camp"
					then "They brought you down to Base Camp. You don't remember the descent."
					else "You wake in your tent at " .. where .. ", shaking. Someone dragged you here.",
				"thought"
			)
		end)
	end
	humanoid.Died:Connect(function()
		player:SetAttribute("Died", true)
		-- what was in your pack stays on the mountain; the body recovers
		-- slowly; acclimatization and frostbite stay with you
		for key, def in Items.Defs do
			if not def.Worn then
				player:SetAttribute(Items.attr(key), 0)
			end
		end
		player:SetAttribute("O2Litres", 0)
		player:SetAttribute("O2Flow", 0)
		player:SetAttribute("Water", 0.5)
		player:SetAttribute("Energy", 1500)
		player:SetAttribute("Hydration", -1)
		player:SetAttribute("CoreTemp", 36.5)
		player:SetAttribute("AMS", 0)
		player:SetAttribute("HACE", 0)
		player:SetAttribute("HAPE", 0)
		player:SetAttribute("Fatigue", 60)
		player:SetAttribute("PackKg", Items.packKg(player))
	end)
end

function PlayerService.start()
	CosmeticsService.save = save
	BaseCampService.save = save
	Remotes.event("TutorialStep").OnServerEvent:Connect(function(player, step)
		if type(step) ~= "number" then
			return
		end
		step = math.floor(step)
		if step > (player:GetAttribute("TutorialStep") or 0) and step <= 99 then
			player:SetAttribute("TutorialStep", step)
		end
		if step >= 99 then
			player:SetAttribute("TutorialDone", true)
		end
	end)

	local function onPlayer(player: Player)
		load(player)
		makeLeaderstats(player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerRemoving:Connect(save)
	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			save(player)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(120)
			for _, player in Players:GetPlayers() do
				save(player)
			end
		end
	end)
end

return PlayerService
