-- Climb client entry point.

local Hud = require(script.Hud)
local Screens = require(script.Screens)
local Movement = require(script.Movement)
local Ropework = require(script.Ropework)
local EnvironmentController = require(script.EnvironmentController)
local Tutorial = require(script.Tutorial)
local Voice = require(script.Voice)
local Sfx = require(script.Sfx)

Hud.start()
Screens.start()
EnvironmentController.start()
Movement.start()
Ropework.start()
task.spawn(Tutorial.start)
Voice.start()
Sfx.start()
