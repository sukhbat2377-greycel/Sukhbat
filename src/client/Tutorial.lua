-- Guided tutorial with the old guide at base camp. Each step has an
-- objective and a check; progress is saved on the server.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local Remotes = require(Shared.Remotes)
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

-- Each step: what Dorj says, the objective, where to go, and the check.
local STEPS = {
	{
		Say = "So. You want the north face. Come here, by the stove. Sit for a moment.",
		Goal = "Walk to Dorj by the kitchen stove",
		Marker = "Guide",
		Done = function()
			return near("Guide", 12)
		end,
	},
	{
		Say = "Chalk and a helmet first. Everything is laid out on the tarp. Take what you need, or hold T to pack it all.",
		Goal = "Take the chalk bag and helmet from the tarp",
		Marker = "GearRack",
		Done = function()
			return (attr("Gear_Chalk") or 0) > 0 and attr("Gear_Helmet") == true
		end,
	},
	{
		Say = "Start small. The boulder past the camp. Stand under it and press E to take hold of the rock.",
		Goal = "Grab the boulder (E)",
		Marker = "Boulder",
		Done = function()
			return State.Mode == "Climbing" and near("Boulder", 22)
		end,
	},
	{
		Say = "W, A, S, D move one hand at a time. Look for the chalk: other climbers held those. Big edges you can hang on. Round ones take everything you have. Climb to the top and pull over the lip.",
		Goal = "Reach the top of the boulder",
		Marker = "Boulder",
		Done = function()
			return flag("Mantled")
		end,
	},
	{
		Say = "The white bar is your forearms. On two good holds, hold R to shake out. C to chalk when the grey bar runs low. Try both on the wall.",
		Goal = "Rest with R for a moment and chalk up with C while climbing",
		Marker = "Boulder",
		Done = function()
			return flag("Rested") and flag("Chalked")
		end,
	},
	{
		Say = "Now let go. Press X above the pad. Learn how the ground feels. Up there, it is the last thing you feel.",
		Goal = "Let go (X) and drop onto the crash pad",
		Marker = "Boulder",
		Done = function()
			return flag("Fell")
		end,
	},
	{
		Say = "Real walls need rope. Take the rope, the quickdraws and the pitons.",
		Goal = "Take a rope, quickdraws and pitons",
		Marker = "GearRack",
		Done = function()
			return attr("Gear_Rope") == true and (attr("Gear_Quickdraws") or 0) > 0 and (attr("Gear_Pitons") or 0) > 0
		end,
	},
	{
		Say = "The tall wall. See the anchor with the orange sling at its foot? Press G there to tie in.",
		Goal = "Tie in at the lead wall's belay (G)",
		Marker = "LeadWall",
		Done = function()
			return flag("TiedIn")
		end,
	},
	{
		Say = "Climb. Press G next to each bolt to clip it. Press F to hammer in a piton of your own. Your fall is only as short as your last clip.",
		Goal = "Clip a bolt (G) and place a piton (F)",
		Marker = "LeadWall",
		Done = function()
			return flag("ClippedBolt") and flag("Placed")
		end,
	},
	{
		Say = "Now trust it. Climb above your last piece and let go. W climbs the rope, S lowers you, E grabs the wall again.",
		Goal = "Fall onto the rope (X above a clip)",
		Marker = "LeadWall",
		Done = function()
			return flag("Caught")
		end,
	},
	{
		Say = "Higher up, the rock turns to ice. Take the axes and crampons, then try the frozen waterfall. E and WASD swing the axes anywhere on the ice.",
		Goal = "Take ice axes and crampons, and climb the ice wall",
		Marker = "IceWall",
		Done = function()
			return flag("IceClimbed") and attr("Gear_Crampons") == true
		end,
	},
	{
		Say = "Last thing. The cold up there kills slowly. Take the down jacket and ice screws. Tents and fires warm you. H treats injuries. A first aid kit lets you do it anywhere.",
		Goal = "Take the down jacket, ice screws and first aid kit",
		Marker = "GearRack",
		Done = function()
			return attr("Gear_Jacket") == true and (attr("Gear_IceScrews") or 0) > 0 and (attr("Gear_FirstAid") or 0) > 0
		end,
	},
	{
		Say = "That is all I can teach. The route starts at the foot of the north face, between the two buttresses. Clip the first anchor and go. Nobody will come for you.",
		Goal = "Walk to the start of the route",
		Marker = "RouteStart",
		Done = function()
			return near("RouteStart", 14)
		end,
	},
}

local gui: ScreenGui
local sayLabel: TextLabel
local goalLabel: TextLabel
local waypoint: BillboardGui
local waypointPart: BasePart
local current = 1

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
	panel.AnchorPoint = Vector2.new(0, 1)
	panel.Position = UDim2.new(0, 24, 1, -110)
	panel.Size = UDim2.new(0, 460, 0, 176)
	panel.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
	panel.BackgroundTransparency = 0.3
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = panel

	local who = Instance.new("TextLabel")
	who.BackgroundTransparency = 1
	who.Position = UDim2.new(0, 14, 0, 8)
	who.Size = UDim2.new(1, -28, 0, 18)
	who.Font = Enum.Font.GothamBold
	who.TextSize = 14
	who.TextColor3 = Color3.fromRGB(230, 180, 90)
	who.TextXAlignment = Enum.TextXAlignment.Left
	who.Text = "DORJ"
	who.Parent = panel

	sayLabel = Instance.new("TextLabel")
	sayLabel.BackgroundTransparency = 1
	sayLabel.Position = UDim2.new(0, 14, 0, 28)
	sayLabel.Size = UDim2.new(1, -28, 0, 96)
	sayLabel.Font = Enum.Font.SourceSansItalic
	sayLabel.TextSize = 18
	sayLabel.TextWrapped = true
	sayLabel.TextColor3 = Color3.fromRGB(240, 240, 236)
	sayLabel.TextXAlignment = Enum.TextXAlignment.Left
	sayLabel.TextYAlignment = Enum.TextYAlignment.Top
	sayLabel.Parent = panel

	goalLabel = Instance.new("TextLabel")
	goalLabel.BackgroundTransparency = 1
	goalLabel.Position = UDim2.new(0, 14, 1, -44)
	goalLabel.Size = UDim2.new(1, -120, 0, 36)
	goalLabel.Font = Enum.Font.GothamMedium
	goalLabel.TextSize = 14
	goalLabel.TextWrapped = true
	goalLabel.TextColor3 = Color3.fromRGB(150, 220, 160)
	goalLabel.TextXAlignment = Enum.TextXAlignment.Left
	goalLabel.Parent = panel

	local skip = Instance.new("TextButton")
	skip.AnchorPoint = Vector2.new(1, 1)
	skip.Position = UDim2.new(1, -10, 1, -10)
	skip.Size = UDim2.new(0, 96, 0, 26)
	skip.BackgroundColor3 = Color3.fromRGB(50, 50, 55)
	skip.TextColor3 = Color3.fromRGB(220, 220, 215)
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
				State.fire("Message", "Tutorial complete. The mountain is yours.", "big")
				show(current)
			else
				show(current)
			end
		end
	end)
end

return Tutorial
