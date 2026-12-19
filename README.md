# Climb

A slow, serious mountain climbing game for Roblox. You climb alone up the
1,120-stud north face of **Kharaan Spire**, a fictional peak, one hand at a
time. You manage your forearm stamina, chalk, rope, protection, the cold and
the weather. Falls hurt. Long falls kill.

The mood is inspired by solo-climbing manga: a real-looking mountain of rock,
snow and ice, cold fog and wind, isolation, exhaustion and real danger. All
characters, places, story and art here are original.

## What is in the game

- **A real mountain.** The face rises out of a snowy valley between rock
  buttresses that step back as they climb, with snow lying on every step above
  the snowline and a ring of distant peaks fading into the haze. Holds are the
  rock itself, marked only by faint chalk from earlier climbers. The terrain is
  baked into the place once (the `ClimbTerrainVersion` attribute on Terrain);
  raise `MountainBuilder.TerrainVersion` to rebuild it.
- **Mood.** Grey, washed-out light, fog that thickens in bad weather, wind
  that grows louder with height, your own breathing when you tire, a heartbeat
  when you are hurt or freezing, and a quiet inner voice that speaks now and
  then. The HUD stays out of the way: the stamina bars show only while you
  climb, and your gear list only at the gear tarp or when you press I.

- **Hold-by-hold climbing.** Grab the wall with E, then reach with one hand at a
  time using WASD. There are six hold types: jug, edge, pinch, pocket, crimp
  and sloper. Each drains your stamina at a different rate, and steep and
  overhanging rock drains you faster.
- **Stamina and grip.** The white bar is your forearms. Hold R on two good holds
  to shake out. The grey bar is chalk: sweat wears it away, and C chalks up.
  When stamina hits zero you have about a second before your fingers open.
- **Dynos.** Space jumps for a hold out of normal reach. It is costly and can
  miss. One gap on the Headwall needs it.
- **Mantling.** Reach the lip of a ledge and you pull yourself over.
- **Falling and injury.** Short falls bruise you, medium falls sprain an
  ankle (you walk slower) or hurt a hand (you drain faster), and long falls are
  fatal. Crash pads, snow and a helmet soften a landing. Health does not
  regenerate by itself: press H at a first aid station or use a first aid kit.
- **Rope and protection.** Tie in at a belay station (two bolts and an orange sling) with G. Clip bolts
  with G, or hammer in your own pitons (F) on rock and ice screws on ice. The
  rope pays out as you climb and locks when you fall, so you drop twice your
  distance above your last clip. While hanging on the rope, W climbs it, S
  lowers you, and E grabs the wall again. The rope is 65 m long. Building
  the next belay starts a new pitch and returns your gear from the pitch below.
- **Ice.** The Blue Couloir has no holds. With ice axes, E and WASD swing the
  axes anywhere into the ice. Without crampons, ice drains you twice as fast.
- **Cold and altitude.** Air gets colder with height, at night and in bad
  weather, and wind chill makes it worse. Your body temperature falls: first
  your fingers go numb (worse grip, lower max stamina), then hypothermia sets
  in and costs health. A down jacket, tents, the ice cave and stoves warm you.
  On the Summit Ridge the thin air lowers your max stamina.
- **Weather and time.** The weather is shared by the server and moves between
  clear, overcast, wind, snow and storm. Storm gusts can rip at you. An in-game
  hour passes every real minute, and a headlamp switches on at night.
- **Guided tutorial.** Old guide Dorj walks you through the boulder, the lead
  wall (rope, bolts, pitons, falling on rope), the ice wall, and the gear. You
  can skip it.
- **The route and checkpoints.** The route goes Base Camp → The Apron (slab)
  → First Ledge → Grey Crack → Crack Ledge → The Roof (overhang) → Bivouac Ledge
  → Blue Couloir (ice) → Ice Cave → Headwall → Last Ledge → Summit Ridge →
  Summit. Each ledge is a checkpoint, a belay station and a first aid station.
  If you die, you respawn at the highest checkpoint you reached.
- **Progress.** Leaderstats show your best height in metres and your summit
  count. Checkpoint, gear, tutorial progress and best summit time are saved
  with DataStore.

## Controls

| Key | Action |
| --- | --- |
| E | Grab the wall, or catch a hold while falling |
| W A S D | Reach with one hand (on the rope: W climbs, S lowers) |
| Space | Dyno (jump for a far hold) |
| R (hold) | Shake out and rest |
| C | Chalk up |
| G | Tie in at a belay, or clip a bolt |
| F | Place a piton (rock) or an ice screw (ice) |
| X | Let go |
| H | Treat injuries |
| U | Untie from the rope |
| I | Check your gear |
| K | Show or hide the controls |

Gamepad and touch buttons are bound too.

## Putting it into your "Climb" place

The code is a [Rojo](https://rojo.space) project. Rojo syncs these files into
Roblox Studio.

1. **Install Rojo.** Use the Rojo extension for VS Code, or install
   [Rokit](https://github.com/rojo-rbx/rokit) and run `rokit install` in this
   folder. `rokit.toml` pins the Rojo version.
2. **Install the Rojo Studio plugin.** In VS Code, open the command palette
   and run "Rojo: Install Roblox Studio plugin". You can also run
   `rojo plugin install`.
3. **Start the server.** In this folder, run `rojo serve`, or use "Rojo: Start
   server" in VS Code.
4. **Connect.** Open your Climb place in Studio, open the Rojo plugin, and
   click **Connect**. The scripts appear in ReplicatedStorage, in
   ServerScriptService, and in StarterPlayer > StarterPlayerScripts.
5. **Change three settings in Studio:**
   - Game Settings > Avatar > set the avatar type to **R15**. Hands and feet
     are placed on holds with IK, which needs R15.
   - Select Workspace and turn off **StreamingEnabled**. This is recommended
     so that holds and anchors far away are always loaded.
   - Game Settings > Security > turn on **Enable Studio Access to API
     Services** so progress saves while you test. Saving only works after the
     place is published.
6. Press **Play**.

The mountain is built by script when the server starts, under
`workspace.ClimbWorld`, so nothing needs to be placed by hand. It sits at
`Config.WorldOrigin` (0, 0, 400). If it overlaps something already in your
place, change that value in `src/shared/Config.lua`.

If you don't want to use Rojo, run `rojo build -o Climb.rbxlx` and open the
file in Studio. You can then copy the three script folders into your own
place.

## Project layout

```
default.project.json     Rojo mapping
src/shared/              ReplicatedStorage.Climb
  Config.lua             all tuning numbers (stamina, falls, cold, rope, weather)
  RouteData.lua          route sections, lean angles, hold mix, checkpoints
  HoldTypes.lua          hold types and quality
  Remotes.lua            RemoteEvents / RemoteFunctions
src/server/              ServerScriptService.ClimbServer
  MountainBuilder.lua    generates the mountain, tutorial area and base camp
  PlayerService.lua      checkpoints, spawning, leaderstats, saving
  GearService.lua        gear table, pitons / screws, clipping, cleaning
  InjuryService.lua      falls, rope catches, injuries, first aid
  EnvironmentService.lua weather, day / night, body temperature
src/client/              StarterPlayerScripts.ClimbClient
  ClimbController.lua    climbing, stamina, grip, dynos, mantles, falling
  Rope.lua               rope, clips, fall arrest, rope ascending
  Rig.lua                IK for hands and feet
  Hud.lua                HUD, messages, inner monologue
  EnvironmentController.lua  haze, snow, headlamp, cold effects
  Tutorial.lua           guided tutorial with Dorj
```

## Known limits

- Hand and foot IK and the rope are drawn only on your own screen. Other
  players see your body move on the wall, but not your limbs or rope.
- Fall distance is measured on the client and checked against limits on the
  server. That is fine for a co-op climbing game, but it is not cheat-proof.
- There are no sounds yet, because sound needs asset IDs from your own
  account.
