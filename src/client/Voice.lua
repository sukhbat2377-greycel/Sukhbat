-- The climber's inner voice. There is nobody else up here, so the game
-- speaks through the climber's own thoughts: short lines that surface when
-- the body is tired, cold, high up, alone in the dark, or caught by the rope.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Config = require(Shared.Config)
local State = require(script.Parent.State)

local Voice = {}

local player = Players.LocalPlayer

local LINES = {
	Climbing = {
		"Hand. Foot. Hand. Nothing else exists.",
		"No one is watching. That is the point.",
		"If I stop thinking, my hands know the way.",
		"The rock is cold, and it does not lie.",
		"Every hold is a small decision. I keep making them.",
		"Down there they are eating dinner. Up here there is only the next move.",
	},
	Tired = {
		"My forearms are burning. Find a rest or let go.",
		"Breathe out. Loosen the grip. Only as hard as you need.",
		"Shaking. Find something big. Anything.",
		"Not yet. Not here.",
	},
	Cold = {
		"I can't feel the rock anymore. Only its shape.",
		"My fingers are slow. The cold makes them lie.",
		"Keep moving, or the cold will decide for me.",
	},
	Storm = {
		"The mountain is not angry. It doesn't know I'm here.",
		"Snow in my eyes. Climb by touch.",
		"Wait it out, or go on. Either one can kill me.",
	},
	Night = {
		"Only the circle of my headlamp is real.",
		"The valley lights went out an hour ago. It's just me now.",
	},
	High = {
		"The air is thin. Every move costs two breaths.",
		"Below me, cloud. Above me, nothing I have a name for.",
		"Why do I climb? The question gets quieter the higher I go.",
	},
	Camp = {
		"Check the knots. Then check them again.",
		"The wall is up there in the dark. It will still be there in the morning.",
	},
	Caught = {
		"The rope held. My hands didn't.",
		"Still here. Breathe.",
	},
	Hurt = {
		"It hurts. Good. Pain means I'm still here.",
		"Strap it, and keep going. Or go down. Decide.",
	},
}

local used: { [string]: { [number]: boolean } } = {}
local nextAt = 0

local function pick(kind: string): string?
	local list = LINES[kind]
	if not list then
		return nil
	end
	used[kind] = used[kind] or {}
	local seen = used[kind]
	local options = {}
	for i in list do
		if not seen[i] then
			table.insert(options, i)
		end
	end
	if #options == 0 then
		table.clear(seen)
		for i in list do
			table.insert(options, i)
		end
	end
	local i = options[math.random(1, #options)]
	seen[i] = true
	return list[i]
end

local function say(kind: string, cooldown: number?)
	local line = pick(kind)
	if line then
		State.fire("Message", line, "thought")
		nextAt = os.clock() + (cooldown or math.random(70, 130))
	end
end

local function situation(): string?
	local weather = ReplicatedStorage:GetAttribute("Weather")
	local night = ReplicatedStorage:GetAttribute("Night") == true
	local body = player:GetAttribute("BodyTemp") or 37
	local mode = State.Mode
	local h = State.Height
	if mode == "Climbing" and State.Stamina < State.MaxStamina * 0.25 then
		return "Tired"
	end
	if body < Config.Climate.NumbTemp then
		return "Cold"
	end
	if weather == "Storm" and h > 80 then
		return "Storm"
	end
	if night and h > 30 then
		return "Night"
	end
	if h > 600 and (mode == "Climbing" or mode == "Hanging") then
		return "High"
	end
	if mode == "Climbing" and h > 40 then
		return "Climbing"
	end
	if mode == "Ground" and h < 5 and player:GetAttribute("NearWarmth") then
		return "Camp"
	end
	return nil
end

function Voice.start()
	nextAt = os.clock() + 45
	State.on("Flag", function(name)
		if name == "Caught" then
			task.delay(1.5, say, "Caught", 50)
		end
	end)
	for _, key in { "Injury_Ankle", "Injury_Hand" } do
		player:GetAttributeChangedSignal(key):Connect(function()
			if player:GetAttribute(key) then
				task.delay(2.5, say, "Hurt", 50)
			end
		end)
	end
	task.spawn(function()
		while true do
			task.wait(2)
			if os.clock() >= nextAt then
				local kind = situation()
				if kind then
					say(kind)
				end
			end
		end
	end)
end

return Voice
