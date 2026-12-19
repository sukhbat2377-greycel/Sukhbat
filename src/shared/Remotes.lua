-- One place that defines every RemoteEvent / RemoteFunction.
-- The server creates them, clients wait for them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENTS = {
	"ReportFall", -- client -> server: distance, cushionFactor, ropeImpactSpeed
	"ClipAnchor", -- client -> server: anchor part
	"UseChalk", -- client -> server
	"TreatInjury", -- client -> server
	"TutorialStep", -- client -> server: step index reached
	"Notify", -- server -> client: text, kind ("thought" | "info" | "warn" | "big")
	"ResetRope", -- server -> client: your placed protection was cleaned
}

local FUNCTIONS = {
	"PlaceProtection", -- client -> server: position, normal -> anchor part or nil, message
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
