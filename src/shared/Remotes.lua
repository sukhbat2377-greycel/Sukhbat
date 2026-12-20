-- One place that defines every RemoteEvent / RemoteFunction.
-- The server creates them, clients wait for them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENTS = {
	"Notify", -- server -> client: text, kind ("thought" | "info" | "warn" | "big")
	"OpenUi", -- server -> client: screen name, data
	"SleepFade", -- server -> client: hours, summary text
	"Activity", -- client -> server: exertion 0..1, mode
	"ReportFall", -- client -> server: drop in studs, impact speed, landed on rock
	"SetO2Flow", -- client -> server: index into Config.Body.O2Flows
	"UseItem", -- client -> server: "Bar" | "Drink" | "Dex" | "Nifedipine"
	"DepotSet", -- client -> server: item key, wanted count / worn
	"TentAction", -- client -> server: tent model, action, argument
	"PitchTent", -- client -> server
	"TutorialStep", -- client -> server: step index reached
	"OwnRopeReset", -- client -> server: pull your own rope and protection down
	"SetLook", -- client -> server: { slot = item id } to wear (owned items only)
	"PreviewLook", -- client -> server: try a look on for 30 s in the wardrobe
	"StudioGrant", -- client -> server: Studio only, give a Robux item for testing
	"JobAction", -- client -> server: "accept", job id | "drop"
	"ShopBuy", -- client -> server: outfitter upgrade id
}

local FUNCTIONS = {
	"PlaceProtection", -- client -> server: position, normal -> anchor index or nil, message
}

local Remotes = {}

local folder: Folder
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild("ClimbRemotes")
	if existing then
		folder = existing :: Folder
	else
		folder = Instance.new("Folder")
		folder.Name = "ClimbRemotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in EVENTS do
		if not folder:FindFirstChild(name) then
			local e = Instance.new("RemoteEvent")
			e.Name = name
			e.Parent = folder
		end
	end
	for _, name in FUNCTIONS do
		if not folder:FindFirstChild(name) then
			local f = Instance.new("RemoteFunction")
			f.Name = name
			f.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("ClimbRemotes") :: Folder
end

function Remotes.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function Remotes.func(name: string): RemoteFunction
	return folder:WaitForChild(name) :: RemoteFunction
end

return Remotes
