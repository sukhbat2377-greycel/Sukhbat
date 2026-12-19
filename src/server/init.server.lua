-- Climb server entry point.
-- Builds the mountain, then starts every service.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Climb")
require(Shared.Remotes) -- creates the RemoteEvents before anyone asks for them

local MountainBuilder = require(script.MountainBuilder)
local PlayerService = require(script.PlayerService)
local GearService = require(script.GearService)
local InjuryService = require(script.InjuryService)
local EnvironmentService = require(script.EnvironmentService)

if workspace.StreamingEnabled then
	warn(
		"[Climb] Workspace.StreamingEnabled is on. The game works, but far holds and anchors load late."
			.. " For the best result turn it off: Workspace > StreamingEnabled."
	)
end

local t0 = os.clock()
MountainBuilder.build()
print(string.format("[Climb] Mountain built in %.2fs", os.clock() - t0))

GearService.start()
InjuryService.start()
EnvironmentService.start()
PlayerService.start() -- last: spawns players onto the finished mountain
