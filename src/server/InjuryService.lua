-- Falls, rope catches, injuries and first aid.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local MountainBuilder = require(script.Parent.MountainBuilder)

local InjuryService = {}

local notify = Remotes.event("Notify")
local lastReport: { [Player]: number } = {}
local lastTreat: { [Player]: number } = {}

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function hurt(player: Player, amount: number)
	local humanoid = humanoidOf(player)
	if humanoid and humanoid.Health > 0 then
		humanoid:TakeDamage(amount)
	end
end

local FALL_THOUGHTS = {
	"Too far. The ground was always going to win.",
	"For a moment, nothing held me.",
	"The mountain did not notice.",
}

local function onFall(player: Player, distance: any, cushion: any, ropeImpact: any)
	if type(distance) ~= "number" or distance ~= distance then
		return
	end
	local now = os.clock()
	if lastReport[player] and now - lastReport[player] < 0.4 then
		return
	end
	lastReport[player] = now
	distance = math.clamp(distance, 0, 3000)
	cushion = if type(cushion) == "number" then math.clamp(cushion, Config.Fall.CrashPadFactor, 1) else 1
	local f = Config.Fall
	local factor = cushion
	if player:GetAttribute("Gear_Helmet") then
		factor *= f.HelmetFactor
	end
	local effective = distance * factor

	-- caught by the rope
	if type(ropeImpact) == "number" and ropeImpact > f.RopeImpactSafeSpeed then
		local over = math.min(ropeImpact - f.RopeImpactSafeSpeed, 200)
		hurt(player, over * 0.6)
		if over > 30 and not player:GetAttribute("Injury_Hand") and math.random() < 0.5 then
			player:SetAttribute("Injury_Hand", true)
			notify:FireClient(player, "The rope catches hard and you slam into the wall. Your hand is hurt.", "warn")
		else
			notify:FireClient(player, "The rope bites. You swing into the wall.", "warn")
		end
		return
	end

	if effective < f.SafeDistance then
		return
	elseif effective < f.BruiseDistance then
		hurt(player, 6 + (effective - f.SafeDistance) * 0.8)
		notify:FireClient(player, "Hard landing. Nothing broken.", "info")
	elseif effective < f.SprainDistance then
		hurt(player, 22 + (effective - f.BruiseDistance) * 1.1)
		player:SetAttribute("Injury_Ankle", true)
		notify:FireClient(player, "Your ankle folds under you. Sprained. (H to treat)", "warn")
	elseif effective < f.FatalDistance then
		hurt(player, 45 + (effective - f.SprainDistance) * 1.3)
		player:SetAttribute("Injury_Ankle", true)
		if math.random() < 0.6 then
			player:SetAttribute("Injury_Hand", true)
		end
		notify:FireClient(player, "A bad fall. Everything hurts. (H to treat)", "warn")
	else
		local humanoid = humanoidOf(player)
		if humanoid then
			humanoid.Health = 0
		end
		notify:FireClient(player, FALL_THOUGHTS[math.random(1, #FALL_THOUGHTS)], "thought")
	end
end

local function nearFirstAid(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local world = MountainBuilder.World
	if not root or not world then
		return false
	end
	for _, prop in (world:FindFirstChild("Props") :: Folder):GetChildren() do
		if prop:IsA("BasePart") and prop:GetAttribute("FirstAid") and (prop.Position - root.Position).Magnitude < 14 then
			return true
		end
	end
	return false
end

local function onTreat(player: Player)
	local now = os.clock()
	if lastTreat[player] and now - lastTreat[player] < 3 then
		return
	end
	lastTreat[player] = now
	local humanoid = humanoidOf(player)
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local hurtNow = player:GetAttribute("Injury_Ankle")
		or player:GetAttribute("Injury_Hand")
		or humanoid.Health < humanoid.MaxHealth
	if not hurtNow then
		notify:FireClient(player, "Nothing to treat.", "info")
		return
	end
	if nearFirstAid(player) then
		-- full treatment at a station
		humanoid.Health = humanoid.MaxHealth
		player:SetAttribute("Injury_Ankle", false)
		player:SetAttribute("Injury_Hand", false)
		notify:FireClient(player, "Strapped, cleaned and rested. Good as you'll get up here.", "info")
	elseif (player:GetAttribute("Gear_FirstAid") or 0) > 0 then
		player:SetAttribute("Gear_FirstAid", player:GetAttribute("Gear_FirstAid") - 1)
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + 35)
		player:SetAttribute("Injury_Ankle", false)
		player:SetAttribute("Injury_Hand", false)
		notify:FireClient(player, "You tape the injury tight. It will hold for now.", "info")
	else
		notify:FireClient(player, "No first aid kit. Reach a checkpoint station.", "warn")
	end
end

function InjuryService.start()
	Remotes.event("ReportFall").OnServerEvent:Connect(onFall)
	Remotes.event("TreatInjury").OnServerEvent:Connect(onTreat)
	Players.PlayerRemoving:Connect(function(player)
		lastReport[player] = nil
		lastTreat[player] = nil
	end)
end

return InjuryService
