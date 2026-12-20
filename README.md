# Climb

> Working on this with Claude Code? Start with [CLAUDE.md](CLAUDE.md) and
> [docs/HANDOFF_PROMPT.md](docs/HANDOFF_PROMPT.md).

A slow, serious high-altitude expedition game for Roblox. You climb an
8,546 m peak, the fictional **Kharaan Spire**, the way real expeditions do:
long walks on snow and ice, fixed ropes, ladders over crevasses, camps you
build yourself, and a body that runs short of oxygen the higher you go.

The mood is inspired by solo-climbing manga: isolation, exhaustion, cold and
real danger on a real-looking mountain. All characters, places, story and art
here are original. The numbers come from mountain medicine and expedition
practice; [docs/RESEARCH.md](docs/RESEARCH.md) lists the sources and the model.

## What is in the game

- **The mountain.** A 3,400 m route from Base Camp (5,150 m) through a moraine,
  an icefall of seracs and crevasses, a glacier basin, a steep ice face, a
  yellow rock band, a long snow slope, the shoulder, a summit ridge and a rock
  step. Terrain is baked into the place; one stud of height is 2.4 m.
- **Walking is the climb.** Your speed depends on the ground (snow, ice, rock,
  ladder rungs), crampons, your pack and, above all, oxygen. Every stud of
  height costs breath, and breath comes back only as fast as your blood
  saturation allows. High up you take a few steps and stand and breathe. Hold
  Shift for small careful steps.
- **Slipping and self-arrest.** Slopes steeper than a surface's grip angle can
  make you slip, more so going down, in gusts, and when you are hypoxic,
  exhausted or frostbitten. A slip turns into a slide; hold F with an ice axe
  to self-arrest. Too fast, and the axe rips out.
- **Fixed ropes.** E clips you in. You walk within reach of your cowtail; at
  each anchor you clip past it (E), which takes a few seconds, longer with
  frozen hands. Steep lines are climbed on the jumar (W) and descended on
  rappel (S). Clipped in, a slip is caught by the rope.
- **Your own protection.** Where there are no fixed lines, pack a rope,
  technical tools, ice screws, pickets and pitons. Space steps onto a steep
  face; E places protection (screw in ice, picket in snow, piton in rock) and
  clips your rope to it. Fall, and you drop twice your height above the last
  piece.
- **Oxygen.** Saturation (SpO2) comes from a physiological model: barometric
  pressure by altitude, inspired oxygen, ventilation, acclimatization and the
  oxygen-haemoglobin curve. Below about 75% colour drains and your vision
  closes in. Bottled oxygen (O cycles 0.5 to 4 L/min) makes 8,500 m feel like
  about 7,500 m; a bottle lasts about 10 hours at 2 L/min.
- **Acclimatization.** Your body adapts while you sleep: climb high, sleep
  low, no more than about 500 m higher each night. Push too fast and you get
  mountain sickness; ignore it and HAPE or HACE can follow. Dexamethasone and
  nifedipine buy time; only going down cures them. Above 6,500 m you slowly
  waste away; above 8,000 m is the death zone.
- **Food, water and cold.** You burn 3,000 to 5,000 kcal a day and lose
  litres of water just breathing. Eat bars (B), drink (V), melt snow and cook
  in a tent. Air cools 6.5 °C per km and wind chill makes it worse: your core
  temperature falls without a down suit or shelter, and frostbite takes
  fingers and toes.
- **Camps and logistics.** Pack at the Base Camp depot (watch the weight),
  eat at the mess tent, see the doctor. Pitch your own tent (T) at Camp 1 to
  4 or anywhere flat enough. In a tent you sleep, rest, melt snow, cook, and
  store supplies for later. You respawn at the last tent you slept in.
- **Guide.** Dorj, the old sirdar, walks you through a first rotation: pack,
  walk to the icefall, clip in, carry a load to Camp 1, pitch a tent, melt,
  cook, sleep, and come down. You can skip it.
- **Weather and time.** One real second is one expedition minute. Weather
  moves between clear, overcast, wind, snow and storm; the jet stream on the
  summit brings gusts that can knock you off your feet.
- **Progress.** Leaderstats show your highest altitude and summits. Summits,
  summits without bottled oxygen, best altitude, acclimatization (which fades
  while you are away) and frostbite are saved with DataStore.

## Controls

| Key | Action |
| --- | --- |
| W A S D | Walk; on a steep line W jumars up, S rappels down |
| Shift | Careful steps |
| E | Clip in, clip past an anchor, unclip; place protection on a face |
| Space | Step onto a steep face with technical tools |
| F (hold) | Self-arrest while sliding |
| B / V | Eat a bar / drink |
| O | Change the oxygen flow |
| T | Pitch your tent |
| I | Pack and medicine |
| H | Show or hide the controls |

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
   - Game Settings > Avatar > set the avatar type to **R15**.
   - Select Workspace and turn off **StreamingEnabled**. This is recommended
     so that far ropes, camps and tents are always loaded.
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
docs/RESEARCH.md         sources and how the body model works
src/shared/              ReplicatedStorage.Climb
  Config.lua             all tuning numbers
  Physiology.lua         pressure, inspired O2, saturation, heart rate, wind chill
  Route.lua              the route profile and named places
  Items.lua              everything you can carry, with real weights
  Remotes.lua            RemoteEvents / RemoteFunctions
src/server/              ServerScriptService.ClimbServer
  MountainBuilder.lua    terrain, icefall, camps, fixed ropes, ladders, Base Camp
  BodyService.lua        oxygen, acclimatization, illness, food, water, cold
  ExpeditionService.lua  depot, mess, doctor, tents, sleeping, own rope, summit
  InjuryService.lua      falls and slides
  EnvironmentService.lua weather, day and night
  PlayerService.lua      saving, leaderstats, spawning at your tent
  Assets.lua             generated meshes (tent, axe, boulders...)
src/client/              StarterPlayerScripts.ClimbClient
  Movement.lua           walking, breath, slipping, sliding, self-arrest
  Ropework.lua           fixed ropes, jumar, rappel, face climbing, protection
  Hud.lua                vitals, place, messages, thoughts
  Screens.lua            depot, tent, doctor, pack screens; sleep fade; keys
  EnvironmentController.lua  haze, snow, wind, breath, heartbeat, hypoxia vision
  Tutorial.lua           first rotation with Dorj
  Voice.lua              the climber's inner voice
  Sfx.lua                footsteps, gear, rockfall
```

## Known limits

- Fall and slide distances are measured on the client and checked against
  limits on the server. That is fine for a co-op game, but not cheat-proof.
- Time is compressed (a day is 24 real minutes) and the mountain is
  compressed (2.4 m of height per stud), so a full expedition takes hours, not
  weeks. Acclimatization rates are scaled to match.
