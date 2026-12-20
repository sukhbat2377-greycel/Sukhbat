-- Falls and slides. Health is not regenerated on the mountain: injuries
-- heal only with rest in a tent or at Base Camp.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Remotes = require(Shared.Remotes)

local InjuryService = {}

local notify = Remotes.event("Notify")
local lastReport: { [Player]: number } = {}

local FALL_THOUGHTS = {
	"For a moment, nothing held me.",
	"The mountain did not notice.",
	"Too far. The snow was always going to win.",
}

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- drop: studs fallen through the air; speed: impact speed; rocky: hit rock
local function onFall(player: Player, drop: any, speed: any, rocky: any)
	if type(drop) ~= "number" or type(speed) ~= "number" or drop ~= drop or speed ~= speed then
		return
	end
	local now = os.clock()
	if lastReport[player] and now - lastReport[player] < 0.4 then
		return
	end
	lastReport[player] = now
	local humanoid = humanoidOf(player)
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	drop = math.clamp(drop, 0, 3000)
	speed = math.clamp(speed, 0, 400)
	-- energy of the impact, as a drop height
	local severity = math.max(drop, speed * speed / (2 * workspace.Gravity))
	if rocky ~= true then
		severity *= 0.7 -- snow absorbs some of it
	end
	if player:GetAttribute("Item_Helmet") then
		severity *= 0.85
	end
	if severity < 12 then
		return
	elseif severity < 24 then
		humanoid:TakeDamage(8 + (severity - 12))
		notify:FireClient(player, "Hard landing. Nothing broken.", "info")
	elseif severity < 42 then
		humanoid:TakeDamage(25 + (severity - 24) * 1.3)
		player:SetAttribute("Injury_Ankle", true)
		notify:FireClient(player, "Your ankle folds under you. Every step down will hurt now.", "warn")
	elseif severity < 65 then
		humanoid:TakeDamage(50 + (severity - 42) * 1.5)
		player:SetAttribute("Injury_Ankle", true)
		notify:FireClient(player, "A bad fall. Something cracked.", "warn")
	else
		player:SetAttribute("DeathCause", "fall")
		humanoid.Health = 0
		notify:FireClient(player, FALL_THOUGHTS[math.random(1, #FALL_THOUGHTS)], "thought")
	end
end

-- Rest in a tent heals.
function InjuryService.heal(player: Player, amount: number)
	local humanoid = humanoidOf(player)
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
		if amount >= 50 then
			player:SetAttribute("Injury_Ankle", false)
		end
	end
end

function InjuryService.start()
	Remotes.event("ReportFall").OnServerEvent:Connect(onFall)
	Players.PlayerRemoving:Connect(function(player)
		lastReport[player] = nil
	end)
end

return InjuryService
