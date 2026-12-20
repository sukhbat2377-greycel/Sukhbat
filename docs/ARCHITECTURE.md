# Architecture

## Layout

```
default.project.json   Rojo: src/shared -> ReplicatedStorage.Climb
                             src/server -> ServerScriptService.ClimbServer
                             src/client -> StarterPlayer.StarterPlayerScripts.ClimbClient
rokit.toml             toolchain pins (rojo)
selene.toml            lint config (std = roblox)
assets/icons/          gear icons rendered in Blender (PNG, transparent)
assets/portrait/       Dorj portrait (SVG source + PNG)
tools/blender/icons.py Blender script: models + toon/Freestyle renders of every item
tools/portrait/dorj_svg.py  SVG ink drawing of Dorj (cairosvg)
docs/                  vision, status, research, this file
```

## Boot order

**Server** (`src/server/init.server.lua`): require `Remotes` (creates the
RemoteEvents), `MountainBuilder.build()` (world + camps; terrain only if the
baked version is stale), then `start()` on Environment, Body, Injury,
Expedition, Cosmetics, BaseCamp, and finally Player (spawns players onto the
finished mountain).

**Client** (`src/client/init.client.lua`): `start()` on Hud, Screens,
EnvironmentController, Movement, Ropework, Voice, Sfx, Faces, Manga, Anims,
Wardrobe, Board, Instruments; then `Wardrobe.firstRun()` (character creator
for new players) followed by `Tutorial.start()`.

## Modules

### Shared (`ReplicatedStorage.Climb`)
| Module | Role |
| --- | --- |
| `Config` | **Every tuning number.** World origin, metres per stud (2.4), time scale (1 s = 1 game minute), walking, sliding, rope, body, weather, sounds, DataStore name. |
| `Physiology` | Pure functions: West pressure model, FiO2 with bottled O2, ventilation, alveolar gas eq., Severinghaus SpO2, heart rate, wind chill, frostbite time. |
| `Route` | Route profile points (z, x, y, width, wall, ridge) and named places/camps; `Route.meters(y)` converts height to altitude. |
| `Items` | Every carried/worn item with real weights; `Items.count/has/packKg/kgOf`. |
| `Remotes` | Declares every RemoteEvent/RemoteFunction (server creates, client waits). |
| `Cosmetics` | Wardrobe catalogue (slots, prices, unlocks, developer product map `PRODUCTS`). |
| `AnimeFace` | Draws anime eyes/brows/mouth with GUI on the head. |
| `ItemArt` | `ItemArt.picture(key)`: uploaded icon if `IconIds` has one, else a turning 3D viewport model. |
| `IconIds` | Asset ids of uploaded icons and portraits (empty now). |
| `Jobs`, `Outfitter` | Job board definitions and rupee upgrades. |

### Server (`ServerScriptService.ClimbServer`)
| Module | Role |
| --- | --- |
| `MountainBuilder` (1,750 lines, split it) | Height-field terrain around `Route`, icefall, crevasses, ladders, fixed ropes and anchors, camps, Base Camp props. Exposes `World`, `Camps`, `Spawn`, `Prompts`, `Summit`, `Markers`. |
| `BodyService` | Per-player body tick: SpO2, acclimatisation (during sleep), AMS/HACE/HAPE, energy, hydration, core temp, frostbite, O2 use, death causes. |
| `ExpeditionService` | Depot packing, mess, doctor, pitching tents, tent actions (sleep, melt, cook, cache), own rope, summit. |
| `InjuryService` | Validates fall/slide reports, applies injuries. |
| `EnvironmentService` | Weather state machine, wind, day/night, forecast. |
| `CosmeticsService` | Builds the character look (hair, hat/helmet, suit, goggles, scarf, pack, axe), receipts for Robux products. |
| `BaseCampService` | Rupees, jobs, outfitter purchases, Base Camp boards. |
| `PlayerService` | DataStore load/save, leaderstats, spawning at your tent. |
| `Assets` | Fit/wear helpers for meshes in `ServerStorage.ClimbAssets`, with fallback. |

### Client (`StarterPlayerScripts.ClimbClient`)
| Module | Role |
| --- | --- |
| `Movement` | Walk speed by surface/slope/load/oxygen, careful steps (Shift), slipping, sliding, self-arrest (F). |
| `Ropework` | Clip in (E), anchors, jumar/rappel, stepping onto steep faces (Space), placing protection. |
| `Hud`, `Instruments` | Vitals, place, messages, the instrument panel. |
| `Screens` | Depot, tent, doctor, pack screens; sleep fade; keys B, V, O, T, I. |
| `Board` | Job board and outfitter screens. |
| `Wardrobe`, `Faces` | Character creator / wardrobe (C), face animation. |
| `Manga` | Ink outlines, speed lines, katakana SFX, manga panels, ink mode (N). |
| `EnvironmentController` | Haze, snow, wind, breath, heartbeat, hypoxia vision. |
| `Anims`, `Sfx`, `Voice` | Animation ids, sound effects, inner-voice lines. |
| `Tutorial`, `Portrait` | Dorj's first-rotation tutorial and his portrait. |
| `State` | Small shared client state. |

## Remotes (`src/shared/Remotes.lua`)

Events: `Notify`, `OpenUi`, `SleepFade` (server → client);
`Activity`, `ReportFall`, `SetO2Flow`, `UseItem`, `DepotSet`, `TentAction`,
`PitchTent`, `TutorialStep`, `OwnRopeReset`, `SetLook`, `PreviewLook`,
`StudioGrant`, `JobAction`, `ShopBuy` (client → server).
Function: `PlaceProtection`.

## State in attributes

The server writes player state as attributes on the `Player`; the client
reads them for UI and effects. Main ones:

- Body: `SpO2`, `HeartRate`, `Energy`, `Hydration`, `CoreTemp`, `AMS`,
  `HACE`, `HAPE`, `Water`, `O2Litres`, `O2Flow`, `MaskOn`, `NifUntil`,
  `Injury_*`, `Died`, `DeathCause`, `Meters`, `Sheltered`, `WarmthSource`.
- Kit: `Item_<key>` (number, or boolean for worn items), `Kg_<key>`
  (lighter version bought), `PackKg`, `FuelGrams`, `RopeUsed`.
- Progress: `Summits`, `SummitsNoO2`, `TutorialStep`, `TutorialDone`,
  `SpawnTent`, `Credits` (rupees), `Upgrades`, `Job`, `JobStage`, `JobTo`,
  `JobKg`, `OldBottles`, `HasRadio`, `Look`, `LookSet`, `Owned`.
- World (on Workspace / Lighting / Terrain): `Weather`, `NextWeather`,
  `NextWeatherAt`, `WindKmh`, `WindDirection`, `WindStrength`,
  `WindChill`, `Night`, `Pressure`, `ClimbTerrainVersion`.

## Scale and units

- 1 stud of height = 2.4 m. Base Camp at `Config.WorldOrigin` (0, 0, 400),
  5,150 m. Summit ≈ 1,415 studs up, 8,546 m. +Z leads up the mountain.
- 1 real second = 1 game minute. A day is 24 real minutes.
- Weights are real kilograms; temperatures °C; flows L/min.

## Known technical debt

- `MountainBuilder.lua` is 1,750 lines: split into Terrain, Icefall,
  Ropes, Camps, BaseCamp modules.
- Falls are measured on the client and range-checked on the server; fine for
  co-op, not cheat-proof.
- No automated tests. Add TestEZ or Jest-Lua specs for `Physiology`,
  `Items.packKg` and job/outfitter validation, runnable from
  `run-in-roblox` or the Studio MCP.
- Assets made in Studio (`ClimbAssets`) are not versioned (`.rbxm` files
  are git-ignored). Keep Blender sources and FBX exports in
  `assets/blender/` and `assets/export/` so every mesh can be rebuilt.
