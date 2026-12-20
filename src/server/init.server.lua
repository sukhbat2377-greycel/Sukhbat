-- Climb server entry point.
-- Builds the mountain, then starts every service.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
require(Shared.Remotes) -- creates the RemoteEvents before anyone asks for them

local MountainBuilder = require(script.MountainBuilder)
local BodyService = require(script.BodyService)
local InjuryService = require(script.InjuryService)
local ExpeditionService = require(script.ExpeditionService)
local EnvironmentService = require(script.EnvironmentService)
local CosmeticsService = require(script.CosmeticsService)
local BaseCampService = require(script.BaseCampService)
local PlayerService = require(script.PlayerService)

if workspace.StreamingEnabled then
	warn(
		"[Climb] Workspace.StreamingEnabled is on. The game works, but far ropes and camps load late."
			.. " For the best result turn it off: Workspace > StreamingEnabled."
	)
end

local t0 = os.clock()
MountainBuilder.build()
print(string.format("[Climb] Mountain built in %.2fs", os.clock() - t0))

EnvironmentService.start()
BodyService.start()
InjuryService.start()
ExpeditionService.start()
CosmeticsService.start()
BaseCampService.start()
PlayerService.start() -- last: spawns players onto the finished mountain
