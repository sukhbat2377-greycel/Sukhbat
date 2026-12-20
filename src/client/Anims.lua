-- Character animations made for Climb: a heavy uphill walk, an idle with
-- the chest heaving, hands on knees when you run out of breath, clipping a
-- carabiner, jumaring up a fixed line, kneeling to pitch a tent, hugging
-- your knees and shivering when cold, and the summit pose.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.State)

local Anims = {}

local player = Players.LocalPlayer

local IDS = {
	Walk = "rbxassetid://110942671575364",
	Idle = "rbxassetid://114331228722216",
	Gasp = "rbxassetid://135977685844424",
	Clip = "rbxassetid://122168903673103",
	Summit = "rbxassetid://107908381304446",
	Pitch = "rbxassetid://98875451182527",
	Jumar = "rbxassetid://82732700602237",
	Shiver = "rbxassetid://137825157733592",
}
Anims.Ids = IDS

local tracks: { [string]: AnimationTrack } = {}
local playing: string? = nil

local function load(animator: Animator, key: string, priority: Enum.AnimationPriority, looped: boolean)
	local a = Instance.new("Animation")
	a.AnimationId = IDS[key]
	local ok, track = pcall(function()
		return animator:LoadAnimation(a)
	end)
	if ok and track then
		track.Priority = priority
		track.Looped = looped
		tracks[key] = track
	else
		warn("[Climb] Could not load animation", key, track)
	end
end

-- The default Animate script picks its walk and idle from these values.
local function setDefaults(character: Model)
	local animate = character:WaitForChild("Animate", 10)
	if not animate then
		return
	end
	local function set(folderName: string, ids: { [string]: string })
		local f = animate:FindFirstChild(folderName)
		if not f then
			return
		end
		for name, id in ids do
			local a = f:FindFirstChild(name)
			if a and a:IsA("Animation") then
				a.AnimationId = id
			end
		end
	end
	set("walk", { WalkAnim = IDS.Walk })
	set("run", { RunAnim = IDS.Walk })
	set("idle", { Animation1 = IDS.Idle, Animation2 = IDS.Idle })
end

local function only(key: string?)
	if playing == key then
		return
	end
	if playing and tracks[playing] then
		tracks[playing]:Stop(0.3)
	end
	playing = key
	if key and tracks[key] then
		tracks[key]:Play(0.3)
	end
end

function Anims.play(key: string)
	local t = tracks[key]
	if t then
		t:Play(0.15)
	end
end

local function onCharacter(character: Model)
	tracks = {}
	playing = nil
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local animator = humanoid:WaitForChild("Animator", 10) :: Animator?
	if not animator then
		return
	end
	task.spawn(setDefaults, character)
	load(animator, "Gasp", Enum.AnimationPriority.Action, true)
	load(animator, "Clip", Enum.AnimationPriority.Action2, false)
	load(animator, "Summit", Enum.AnimationPriority.Action3, false)
	load(animator, "Pitch", Enum.AnimationPriority.Action, true)
	load(animator, "Jumar", Enum.AnimationPriority.Action, true)
	load(animator, "Shiver", Enum.AnimationPriority.Action, true)
end

function Anims.start()
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	local lastClipped = State.Clipped
	player:GetAttributeChangedSignal("Summits"):Connect(function()
		Anims.play("Summit")
	end)

	local gasping = false
	RunService.Heartbeat:Connect(function()
		local c = player.Character
		local humanoid = c and c:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		if State.Clipped ~= lastClipped then
			if State.Clipped then
				Anims.play("Clip")
			end
			lastClipped = State.Clipped
		end
		local moving = humanoid.MoveDirection.Magnitude > 0.1
		-- out of breath: stop, hands on knees, until it comes back
		if State.Breath < 12 and not moving then
			gasping = true
		elseif State.Breath > 45 or moving then
			gasping = false
		end
		local busy = State.Busy or (player:GetAttribute("Busy") :: string?)
		local core = player:GetAttribute("CoreTemp")
		local want: string? = nil
		if State.Mode == "Jumar" and moving then
			want = "Jumar"
		elseif busy == "Pitching the tent" or busy == "Placing protection" or busy == "Melting snow" then
			want = "Pitch"
		elseif gasping and State.Mode == "Walk" then
			want = "Gasp"
		elseif type(core) == "number" and core < 35.5 and not moving and State.Mode == "Walk" then
			want = "Shiver"
		end
		only(want)
	end)
end

return Anims
