-- Player state: checkpoints, spawning, leaderstats, saving.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local MountainBuilder = require(script.Parent.MountainBuilder)

local PlayerService = {}

local notify = Remotes.event("Notify")
local tutorialStep = Remotes.event("TutorialStep")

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

local SAVED_ATTRIBUTES = {
	"Checkpoint",
	"BestHeight",
	"Summits",
	"BestSummitTime",
	"TutorialStep",
	"TutorialDone",
	"Gear_Chalk",
	"Gear_Helmet",
	"Gear_Rope",
	"Gear_Quickdraws",
	"Gear_Pitons",
	"Gear_IceAxes",
	"Gear_Crampons",
	"Gear_IceScrews",
	"Gear_Jacket",
	"Gear_FirstAid",
}

local DEFAULTS = {
	Checkpoint = 0,
	BestHeight = 0,
	Summits = 0,
	BestSummitTime = 0,
	TutorialStep = 0,
	TutorialDone = false,
	Gear_Chalk = 0,
	Gear_Helmet = false,
	Gear_Rope = false,
	Gear_Quickdraws = 0,
	Gear_Pitons = 0,
	Gear_IceAxes = false,
	Gear_Crampons = false,
	Gear_IceScrews = 0,
	Gear_Jacket = false,
	Gear_FirstAid = 0,
}

function PlayerService.metersAt(heightStuds: number): number
	return math.floor(Config.BaseElevationMeters + heightStuds * Config.MetersPerStud)
end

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
	for _, key in SAVED_ATTRIBUTES do
		local value = DEFAULTS[key]
		if type(data) == "table" and data[key] ~= nil then
			value = data[key]
		end
		player:SetAttribute(key, value)
	end
	player:SetAttribute("BodyTemp", 37)
	player:SetAttribute("Injury_Ankle", false)
	player:SetAttribute("Injury_Hand", false)
end

local function save(player: Player)
	if not store then
		return
	end
	local data = {}
	for _, key in SAVED_ATTRIBUTES do
		data[key] = player:GetAttribute(key)
	end
	local ok, err = pcall(function()
		(store :: DataStore):SetAsync("p_" .. player.UserId, data)
	end)
	if not ok then
		warn("[Climb] Save failed for", player.Name, err)
	end
end

local function makeLeaderstats(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local height = Instance.new("IntValue")
	height.Name = "Best (m)"
	height.Value = PlayerService.metersAt(player:GetAttribute("BestHeight") or 0)
	height.Parent = stats
	local summits = Instance.new("IntValue")
	summits.Name = "Summits"
	summits.Value = player:GetAttribute("Summits") or 0
	summits.Parent = stats
	stats.Parent = player
	player:GetAttributeChangedSignal("BestHeight"):Connect(function()
		height.Value = PlayerService.metersAt(player:GetAttribute("BestHeight") or 0)
	end)
	player:GetAttributeChangedSignal("Summits"):Connect(function()
		summits.Value = player:GetAttribute("Summits") or 0
	end)
end

local function spawnCFrame(player: Player): CFrame
	local index = player:GetAttribute("Checkpoint") or 0
	-- new players always start at base camp for the tutorial
	if not player:GetAttribute("TutorialDone") then
		index = 0
	end
	local cp = MountainBuilder.Checkpoints[index] or MountainBuilder.Checkpoints[0]
	return cp.Spawn
end

local handled = setmetatable({}, { __mode = "k" })

local function onCharacter(player: Player, character: Model)
	if handled[character] then
		return
	end
	handled[character] = true
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid then
		return
	end
	-- no automatic health regeneration: injuries are treated, not waited out
	local regen = character:FindFirstChild("Health")
	if regen and regen:IsA("Script") then
		regen:Destroy()
	end
	player:SetAttribute("Injury_Ankle", false)
	player:SetAttribute("Injury_Hand", false)
	player:SetAttribute("BodyTemp", 37)
	task.defer(function()
		character:PivotTo(spawnCFrame(player) + Vector3.new(0, 1, 0))
	end)
	humanoid.Died:Connect(function()
		local cp = MountainBuilder.Checkpoints[player:GetAttribute("Checkpoint") or 0]
		notify:FireClient(player, "Rescued and carried to " .. (cp and cp.Name or "base camp") .. ".", "info")
	end)
end

local function onCheckpointTouched(index: number, info: any, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	local humanoid = (character :: Model):FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local current = player:GetAttribute("Checkpoint") or 0
	if index > current then
		player:SetAttribute("Checkpoint", index)
		local meters = PlayerService.metersAt(info.Height)
		notify:FireClient(player, string.format("%s  ·  %d m", info.Name, meters), "big")
		task.delay(2.5, function()
			notify:FireClient(player, info.Thought, "thought")
		end)
	end
	if info.Summit and not player:GetAttribute("OnSummit") then
		player:SetAttribute("OnSummit", true)
		player:SetAttribute("Summits", (player:GetAttribute("Summits") or 0) + 1)
		local started = player:GetAttribute("ClimbStart")
		local text = player.DisplayName .. " stood on the summit of the Spire."
		if started then
			local seconds = math.floor(workspace:GetServerTimeNow() - started)
			local best = player:GetAttribute("BestSummitTime") or 0
			if best == 0 or seconds < best then
				player:SetAttribute("BestSummitTime", seconds)
			end
			text ..= string.format(" (%d:%02d)", seconds // 60, seconds % 60)
		end
		notify:FireAllClients(text, "info")
		save(player)
	end
end

function PlayerService.start()
	for index, info in MountainBuilder.Checkpoints do
		info.Trigger.Touched:Connect(function(hit)
			onCheckpointTouched(index, info, hit)
		end)
		if info.Summit then
			info.Trigger.TouchEnded:Connect(function(hit)
				local character = hit:FindFirstAncestorOfClass("Model")
				local player = character and Players:GetPlayerFromCharacter(character)
				if player and hit.Name == "HumanoidRootPart" then
					player:SetAttribute("OnSummit", false)
				end
			end)
		end
	end

	tutorialStep.OnServerEvent:Connect(function(player, step)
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
	-- autosave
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
