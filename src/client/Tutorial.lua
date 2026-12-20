-- Guided first rotation with Dorj, the old sirdar at Base Camp. Each step
-- has an objective and a check; progress is saved on the server.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Remotes = require(Shared.Remotes)
local Cosmetics = require(Shared.Cosmetics)
local AnimeFace = require(Shared.AnimeFace)
local State = require(script.Parent.State)

local Tutorial = {}

local player = Players.LocalPlayer
local tutorialStep = Remotes.event("TutorialStep")

local function attr(name: string): any
	return player:GetAttribute(name)
end

local function near(markerName: string, radius: number): boolean
	local world = workspace:FindFirstChild("ClimbWorld")
	local markers = world and world:FindFirstChild("Markers")
	local marker = markers and markers:FindFirstChild(markerName)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not marker or not root then
		return false
	end
	return ((marker :: BasePart).Position - (root :: BasePart).Position).Magnitude < radius
end

local function flag(name: string): boolean
	return State.Flags[name] ~= nil and State.Flags[name] ~= false
end

local function count(key: string): number
	local v = attr("Item_" .. key)
	if type(v) == "boolean" then
		return if v then 1 else 0
	end
	return if type(v) == "number" then v else 0
end

-- Each step: what Dorj says, the objective, where to go, and the check.
-- The order follows a real first rotation: pack, walk in, learn the ropes
-- in the icefall, carry a load to Camp 1, sleep there, and come back down.
local STEPS = {
	{
		Say = "Welcome to Base Camp. 5,150 metres. Half the air of the sea, and you feel it already: look at your oxygen saturation, top left. Come, sit by the kitchen.",
		Goal = "Walk to Dorj by the kitchen",
		Marker = "Guide",
		Done = function()
			return near("Guide", 12)
		end,
	},
	{
		Say = "Nobody carries everything at once. First trip: a tent, a sleeping bag, a stove, gas and some food for Camp 1. Open the depot under the blue tarp and pack. Watch the weight. Every kilo costs breath.",
		Goal = "At the depot, pack a tent, sleeping bag, stove, gas and a meal",
		Marker = "Depot",
		Done = function()
			return count("Tent") > 0 and count("SleepingBag") > 0 and count("Stove") > 0 and count("Fuel") > 0 and count("Meal") > 0
		end,
	},
	{
		Say = "The icefall. The glacier breaks up as it falls, and the seracs can go any time. Go early, while it's cold, and don't stop under them. On ice, hold Shift and take small steps.",
		Goal = "Walk up the moraine to the foot of the icefall",
		Marker = "Icefall",
		Done = function()
			return near("Icefall", 40) or near("FirstRope", 20)
		end,
	},
	{
		Say = "From here you clip into the fixed rope. Always. Stand by the first anchor and press E. If you slip, the rope holds you. If you're not clipped, nothing does.",
		Goal = "Clip into the fixed rope (E at the anchor)",
		Marker = "FirstRope",
		Done = function()
			return flag("Clipped")
		end,
	},
	{
		Say = "At each anchor, clip your second carabiner past it before you unclip the first. Press E at the anchor. It takes a few seconds, more with big gloves. Steep sections: W pushes the jumar up the rope.",
		Goal = "Clip past an anchor (E)",
		Marker = "FirstRope",
		Done = function()
			return flag("Changeover")
		end,
	},
	{
		Say = "Ladders over the crevasses: crampon points on the rungs, hands on the ropes, don't look down. Follow the ropes up through the icefall to Camp 1. Drink on the way (V). Eat (B).",
		Goal = "Climb through the icefall to Camp 1 (about 5,950 m)",
		Marker = "Camp 1",
		Done = function()
			return near("Camp 1", 60)
		end,
	},
	{
		Say = "Find flat snow on the platform, away from the other tents, and pitch yours: press T and stand still. In wind it takes longer.",
		Goal = "Pitch your tent at Camp 1 (T)",
		Marker = "Camp 1",
		Done = function()
			return flag("Pitched")
		end,
	},
	{
		Say = "Inside. First the stove, then snow, then more snow. A litre takes a long time. Then cook, even if you aren't hungry. Up here nobody is.",
		Goal = "In your tent (E): melt snow, then cook a meal",
		Marker = "Camp 1",
		Done = function()
			return flag("Melted") and flag("Cooked")
		end,
	},
	{
		Say = "Now sleep. The body adapts at night: each night at a new height, it makes more red blood cells and breathes deeper. Climb high, sleep low, and never more than 500 metres higher each night.",
		Goal = "Sleep in your tent at Camp 1",
		Marker = "Camp 1",
		Done = function()
			return flag("SleptHigh")
		end,
	},
	{
		Say = "Good. Your tent stays, with whatever you left in it. Now down to Base Camp: rest, eat, let the body catch up. Then up again, higher: Camp 2 at 6,500, the face to Camp 3, then Camp 4 at nearly 8,000. Above that, every hour kills you a little. Bottled oxygen helps (O). Go down at the first sign of a headache that won't stop, or stumbling. Nobody will carry you.",
		Goal = "Go back down to Base Camp and rest",
		Marker = "BaseTent",
		Done = function()
			return near("BaseTent", 30)
		end,
	},
}

local gui: ScreenGui
local sayLabel: TextLabel
local goalLabel: TextLabel
local waypoint: BillboardGui
local waypointPart: BasePart
local current = 1
local dorjFace: any = nil

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "ClimbTutorial"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function rescale()
		local size = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min(size.Y / 820, size.X / 1280), 0.55, 1)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -16, 0, 52)
	panel.Size = UDim2.new(0, 500, 0, 176)
	panel.BackgroundColor3 = Color3.fromRGB(252, 250, 244)
	panel.BorderSizePixel = 0
	panel.Rotation = -0.8
	panel.Parent = gui
	local ink = Instance.new("UIStroke")
	ink.Thickness = 4
	ink.Color = Color3.fromRGB(20, 16, 22)
	ink.Parent = panel

	-- Dorj's portrait, drawn like a manga panel inset
	local inset = Instance.new("Frame")
	inset.Position = UDim2.new(0, 12, 0, 12)
	inset.Size = UDim2.new(0, 104, 0, 120)
	inset.BackgroundColor3 = Color3.fromRGB(214, 226, 238)
	inset.BorderSizePixel = 0
	inset.ClipsDescendants = true
	inset.Parent = panel
	local insetInk = Instance.new("UIStroke")
	insetInk.Thickness = 3
	insetInk.Color = Color3.fromRGB(20, 16, 22)
	insetInk.Parent = inset
	local dorjLook = Cosmetics.Dorj
	local faceBack = Instance.new("Frame")
	faceBack.AnchorPoint = Vector2.new(0.5, 0.5)
	faceBack.Position = UDim2.fromScale(0.5, 0.62)
	faceBack.Size = UDim2.fromOffset(84, 100)
	faceBack.BackgroundColor3 = Cosmetics.get(dorjLook, "Skin").Color or Color3.new(0.6, 0.4, 0.3)
	faceBack.BorderSizePixel = 0
	faceBack.Parent = inset
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(0.45, 0)
	fc.Parent = faceBack
	local hat = Instance.new("Frame")
	hat.AnchorPoint = Vector2.new(0.5, 0.5)
	hat.Position = UDim2.fromScale(0.5, 0.2)
	hat.Size = UDim2.fromOffset(104, 52)
	hat.BackgroundColor3 = Cosmetics.get(dorjLook, "Hat").Color or Color3.new(0.4, 0.25, 0.15)
	hat.BorderSizePixel = 0
	hat.Parent = inset
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0.5, 0)
	hc.Parent = hat
	local faceHolder = Instance.new("Frame")
	faceHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	faceHolder.Position = UDim2.fromScale(0.5, 0.64)
	faceHolder.Size = UDim2.fromOffset(128, 128)
	faceHolder.BackgroundTransparency = 1
	faceHolder.ZIndex = 2
	faceHolder.Parent = inset
	dorjFace = AnimeFace.new(faceHolder, dorjLook)
	dorjFace:expr("Smile")
	RunService.RenderStepped:Connect(function()
		if gui.Enabled and dorjFace then
			dorjFace:update()
		end
	end)

	local who = Instance.new("TextLabel")
	who.BackgroundTransparency = 1
	who.Position = UDim2.new(0, 130, 0, 8)
	who.Size = UDim2.new(1, -144, 0, 22)
	who.Font = Enum.Font.Bangers
	who.TextSize = 22
	who.TextColor3 = Color3.fromRGB(200, 40, 50)
	who.TextXAlignment = Enum.TextXAlignment.Left
	who.Text = "DORJ"
	who.Parent = panel

	sayLabel = Instance.new("TextLabel")
	sayLabel.BackgroundTransparency = 1
	sayLabel.Position = UDim2.new(0, 130, 0, 32)
	sayLabel.Size = UDim2.new(1, -144, 0, 92)
	sayLabel.Font = Enum.Font.Antique
	sayLabel.TextSize = 18
	sayLabel.TextWrapped = true
	sayLabel.TextColor3 = Color3.fromRGB(24, 20, 26)
	sayLabel.TextXAlignment = Enum.TextXAlignment.Left
	sayLabel.TextYAlignment = Enum.TextYAlignment.Top
	sayLabel.Parent = panel

	goalLabel = Instance.new("TextLabel")
	goalLabel.BackgroundTransparency = 1
	goalLabel.Position = UDim2.new(0, 130, 1, -44)
	goalLabel.Size = UDim2.new(1, -244, 0, 36)
	goalLabel.Font = Enum.Font.GothamBold
	goalLabel.TextSize = 14
	goalLabel.TextWrapped = true
	goalLabel.TextColor3 = Color3.fromRGB(30, 110, 60)
	goalLabel.TextXAlignment = Enum.TextXAlignment.Left
	goalLabel.Parent = panel

	local skip = Instance.new("TextButton")
	skip.AnchorPoint = Vector2.new(1, 1)
	skip.Position = UDim2.new(1, -10, 1, -10)
	skip.Size = UDim2.new(0, 96, 0, 26)
	skip.BackgroundColor3 = Color3.fromRGB(236, 232, 224)
	skip.TextColor3 = Color3.fromRGB(24, 20, 26)
	skip.Font = Enum.Font.GothamMedium
	skip.TextSize = 13
	skip.Text = "Skip tutorial"
	skip.Parent = panel
	local sc = Instance.new("UICorner")
	sc.CornerRadius = UDim.new(0, 6)
	sc.Parent = skip
	skip.Activated:Connect(function()
		current = #STEPS + 1
		tutorialStep:FireServer(99)
		gui.Enabled = false
		waypoint.Enabled = false
	end)

	waypointPart = Instance.new("Part")
	waypointPart.Name = "TutorialWaypoint"
	waypointPart.Anchored = true
	waypointPart.CanCollide = false
	waypointPart.CanQuery = false
	waypointPart.CanTouch = false
	waypointPart.Transparency = 1
	waypointPart.Size = Vector3.one
	waypointPart.Parent = workspace.CurrentCamera
	waypoint = Instance.new("BillboardGui")
	waypoint.Size = UDim2.new(0, 160, 0, 50)
	waypoint.AlwaysOnTop = true
	waypoint.StudsOffset = Vector3.new(0, 4, 0)
	waypoint.Adornee = waypointPart
	waypoint.Parent = gui
	local mark = Instance.new("TextLabel")
	mark.BackgroundTransparency = 1
	mark.Size = UDim2.fromScale(1, 1)
	mark.Font = Enum.Font.GothamBold
	mark.TextSize = 22
	mark.TextColor3 = Color3.fromRGB(150, 220, 160)
	mark.TextStrokeTransparency = 0.5
	mark.Text = "▼"
	mark.Parent = waypoint
end

local function show(index: number)
	local s = STEPS[index]
	if not s then
		gui.Enabled = false
		waypoint.Enabled = false
		return
	end
	sayLabel.Text = '"' .. s.Say .. '"'
	goalLabel.Text = string.format("%d/%d  %s", index, #STEPS, s.Goal)
	local world = workspace:FindFirstChild("ClimbWorld")
	local markers = world and world:FindFirstChild("Markers")
	local marker = markers and markers:FindFirstChild(s.Marker)
	if marker then
		waypointPart.CFrame = (marker :: BasePart).CFrame
		waypoint.Enabled = true
	else
		waypoint.Enabled = false
	end
end

function Tutorial.start()
	if attr("TutorialDone") == nil then
		player:GetAttributeChangedSignal("TutorialDone"):Wait()
	end
	if attr("TutorialDone") then
		return
	end
	build()
	player:GetAttributeChangedSignal("Busy"):Connect(function()
		if attr("Busy") == "Melting snow" then
			State.flag("Melted")
		end
	end)
	player:GetAttributeChangedSignal("MealsCooked"):Connect(function()
		State.flag("Cooked")
	end)
	State.on("Flag", function(name)
		if name == "Slept" and State.Meters > 5700 then
			State.flag("SleptHigh")
		end
	end)
	-- resume where the player left off (step N done = start at N+1)
	current = math.clamp((attr("TutorialStep") or 0) + 1, 1, #STEPS)
	show(current)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 0.25 or current > #STEPS then
			return
		end
		accumulator = 0
		local s = STEPS[current]
		local ok, done = pcall(s.Done)
		if ok and done then
			tutorialStep:FireServer(current)
			current += 1
			if current > #STEPS then
				tutorialStep:FireServer(99)
				State.fire("Message", "First rotation done. The rest of the mountain is yours.", "big")
				show(current)
			else
				show(current)
			end
		end
	end)
end

return Tutorial
