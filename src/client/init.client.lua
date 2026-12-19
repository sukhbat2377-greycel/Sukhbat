-- Climb client entry point.

local Hud = require(script.Hud)
local ClimbController = require(script.ClimbController)
local EnvironmentController = require(script.EnvironmentController)
local Tutorial = require(script.Tutorial)
local Voice = require(script.Voice)

Hud.start()
EnvironmentController.start()
ClimbController.start()
task.spawn(Tutorial.start)
Voice.start()
