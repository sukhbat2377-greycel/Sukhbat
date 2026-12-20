-- Draws an anime face on every character's head (and on Dorj), and keeps
-- it alive: blinking, and an expression that follows the climber's body.
-- Gasping when saturation crashes or the heart races, gritted teeth on hard
-- ground, blushing and shivering in the cold, a smile in a warm tent,
-- screwed-shut eyes when hurt, closed eyes asleep.
--
-- Faces are drawn on SurfaceGuis kept in PlayerGui, so other players'
-- faces react too: their saturation, heart rate and core temperature are
-- player attributes everyone can read.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
local AnimeFace = require(Shared.AnimeFace)
local State = require(script.Parent.State)

local Faces = {}

local player = Players.LocalPlayer
local folder: Folder

type Entry = { Model: Model, Gui: SurfaceGui, Face: any, LookJson: string, Owner: Player? }
local entries: { [Model]: Entry } = {}

local function decode(s: any): { [string]: string }?
	if type(s) ~= "string" then
		return nil
	end
	local ok, v = pcall(HttpService.JSONDecode, HttpService, s)
	return if ok and type(v) == "table" then v else nil
end

local function remove(model: Model)
	local e = entries[model]
	if e then
		e.Gui:Destroy()
		entries[model] = nil
	end
end

local function track(model: Model, owner: Player?)
	if entries[model] then
		return
	end
	local head = model:FindFirstChild("Head") :: BasePart?
	local json = model:GetAttribute("Look")
	if not head or type(json) ~= "string" then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face_" .. model.Name
	gui.Face = Enum.NormalId.Front
	gui.Adornee = head
	gui.CanvasSize = Vector2.new(200, 200)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.LightInfluence = 0.75
	gui.MaxDistance = 90
	gui.ZOffset = 1
	gui.ResetOnSpawn = false
	gui.Parent = folder
	local face = AnimeFace.new(gui, decode(json))
	entries[model] = { Model = model, Gui = gui, Face = face, LookJson = json, Owner = owner }
	model.AncestryChanged:Connect(function(_, parent)
		if not parent then
			remove(model)
		end
	end)
	head.AncestryChanged:Connect(function(_, parent)
		if not parent then
			remove(model)
		end
	end)
end

local function watch(model: Model, owner: Player?)
	model:GetAttributeChangedSignal("Look"):Connect(function()
		local e = entries[model]
		local json = model:GetAttribute("Look")
		if e then
			if json ~= e.LookJson and type(json) == "string" then
				e.LookJson = json
				e.Face:set(decode(json) or {})
			end
		else
			track(model, owner)
		end
	end)
	track(model, owner)
end

local function num(p: Player, key: string, default: number): number
	local v = p:GetAttribute(key)
	return if type(v) == "number" then v else default
end

-- What the face shows for a player right now.
local function expression(p: Player, model: Model): string
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.MaxHealth > 0 and humanoid.Health / humanoid.MaxHealth < 0.45 then
		return "Hurt"
	end
	if p:GetAttribute("Sleeping") then
		return "Sleep"
	end
	local spo2 = num(p, "SpO2", 95)
	local hr = num(p, "HeartRate", 70)
	local core = num(p, "CoreTemp", 37)
	if p == player then
		if State.Breath < 25 then
			return "Gasp"
		end
		if State.Mode == "Face" or State.Mode == "Jumar" or State.Mode == "Slide" then
			return "Determined"
		end
	end
	if spo2 < 68 or hr > 150 then
		return "Gasp"
	end
	if core < 35.8 then
		return "Cold"
	end
	if p:GetAttribute("Sheltered") then
		return "Smile"
	end
	if hr > 125 then
		return "Determined"
	end
	return "Neutral"
end

function Faces.start()
	folder = Instance.new("Folder")
	folder.Name = "ClimbFaces"
	folder.Parent = player:WaitForChild("PlayerGui")

	local function onPlayer(p: Player)
		p.CharacterAdded:Connect(function(c)
			watch(c, p)
		end)
		if p.Character then
			watch(p.Character, p)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		if p.Character then
			remove(p.Character)
		end
	end)

	-- Dorj and any other dressed NPC
	task.spawn(function()
		local world = workspace:WaitForChild("ClimbWorld", 60)
		local props = world and world:WaitForChild("Props", 60)
		local guide = props and props:WaitForChild("Guide Dorj", 60)
		if guide and guide:IsA("Model") then
			watch(guide, nil)
		end
	end)

	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		acc += dt
		local think = acc > 0.5
		if think then
			acc = 0
		end
		for model, e in entries do
			e.Face:update()
			if think then
				if e.Owner then
					e.Face:expr(expression(e.Owner, model))
				else
					e.Face:expr("Neutral")
				end
			end
		end
	end)
end

return Faces
