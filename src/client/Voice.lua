-- The climber's inner voice. There is nobody else up here, so the game
-- speaks through the climber's own thoughts: short lines that surface when
-- the body is short of air, cold, thirsty, high up, alone in the dark, or
-- caught by the rope.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = require(script.Parent.State)

local Voice = {}

local player = Players.LocalPlayer

local LINES = {
	Walking = {
		"Step, breathe. Step, breathe. Breathe again.",
		"No one is watching. That is the point.",
		"The rope goes up into the cloud. I follow it.",
		"Down there they are eating dinner. Up here there is only the next step.",
		"Don't think about the top. Think about the next anchor.",
	},
	Gasping = {
		"Ten steps, then rest. Then eight.",
		"My lungs are working and nothing is coming in.",
		"Slow down. Nobody runs up here.",
	},
	Hypoxic = {
		"My thoughts come slowly, one at a time, like strangers.",
		"Was that my third rest, or my fifth?",
		"The edges of everything are grey.",
	},
	Headache = {
		"The headache again. Behind the eyes. Drink. Go slower.",
		"If it gets worse, I go down. That's the rule.",
	},
	Cold = {
		"I can't feel my toes. That is not a good sign.",
		"My fingers are slow. The cold makes them lie.",
		"Keep moving, or the cold will decide for me.",
	},
	Storm = {
		"The mountain is not angry. It doesn't know I'm here.",
		"Snow in my eyes. Follow the rope by touch.",
		"Wait it out, or go on. Either one can kill me.",
	},
	Night = {
		"Only the circle of my headlamp is real.",
		"The valley went dark hours ago. It's just me now.",
	},
	High = {
		"Every breath is a third of what it should be.",
		"Below me, cloud. Above me, nothing I have a name for.",
		"Why do I climb? The question gets quieter the higher I go.",
		"I passed a boot sticking out of the snow. I didn't look.",
	},
	Tent = {
		"The stove roars. Snow becomes water so slowly.",
		"The tent shakes all night. I count the gusts.",
		"Eat. Even if it tastes of nothing. Especially then.",
	},
	Thirsty = {
		"My mouth is dry. Every breath takes water away.",
		"When did I last drink? Drink.",
	},
	Hungry = {
		"My legs are empty. Eat something.",
	},
	Caught = {
		"The rope held. My feet didn't.",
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
	local core = player:GetAttribute("CoreTemp") or 37
	local sat = player:GetAttribute("SpO2") or 95
	local meters = State.Meters
	local moving = State.Exertion > 0.2
	if player:GetAttribute("Sheltered") then
		return "Tent"
	end
	if sat < 62 then
		return "Hypoxic"
	end
	if (player:GetAttribute("AMS") or 0) > 25 then
		return "Headache"
	end
	if State.Breath < 30 then
		return "Gasping"
	end
	if core < 35.8 or (player:GetAttribute("Frostbite") or 0) > 20 then
		return "Cold"
	end
	if (player:GetAttribute("Hydration") or 0) < -1.5 then
		return "Thirsty"
	end
	if (player:GetAttribute("Energy") or 2000) < 600 then
		return "Hungry"
	end
	if weather == "Storm" and meters > 5400 then
		return "Storm"
	end
	if night and meters > 5400 then
		return "Night"
	end
	if meters > 7300 and moving then
		return "High"
	end
	if moving and meters > 5300 then
		return "Walking"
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
