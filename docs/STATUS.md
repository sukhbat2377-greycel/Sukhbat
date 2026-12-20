# Status (as of 20 December 2026)

Honest state of the game at hand-off. About 12,000 lines of Luau in
`src/`, built in cloud sessions that could reach the owner's Studio only
some of the time. Update this page whenever you verify or fix something.

Legend: **[verified]** seen working in a Studio playtest ·
**[code only]** written and lint-clean, never run in Studio ·
**[broken]** known bug · **[missing]** asked for, not built yet.

## The live place

- Place id `89157914167868`, universe `10773926132`, open in Studio as
  "Climb" on the owner's PC.
- The owner's previous game, **Thin Air** (~8,000 lines, R6), is disabled
  and kept in `ServerStorage.ThinAirBackup`. Leave it alone.
- `ServerStorage.ClimbAssets` holds meshes made with Roblox's generator:
  `Tent`, `IceAxe`, `Pack`, `Helmet`, `Crampons`, `Rope`, `Stove`,
  `Boulder`, plus hair meshes `Hair_<Style>`. They are **not in git**.
  Code falls back to plain parts when one is missing.
- Terrain is baked at `TerrainVersion = 5`.
- Needs: avatar type **R15**, `Workspace.StreamingEnabled` **off**.

## Systems

| System | State | Notes |
| --- | --- | --- |
| Mountain terrain, route, camps 1–4, icefall ladders, fixed ropes | [verified] | Base Camp 5,150 m to summit 8,546 m. Looks better than the first tries but still reads as smooth Roblox terrain, not a real Himalayan face. |
| Walking: surface, slope, load, slipping, sliding, self-arrest (F) | [verified] basics | Tuning is first-guess. |
| Fixed ropes: clip (E), clip past anchors, jumar (W), rappel (S) | [verified] | |
| Own rope and protection (screws, pickets, pitons) | [verified] partly | Placing works; fall-catch needs more testing. |
| Body: SpO2, acclimatisation, AMS/HACE/HAPE, O2 bottles, food, water, cold, frostbite | [verified] runs | Model checked against published numbers (RESEARCH.md). Cooling was too fast once and was slowed. |
| Tents: pitch (T), sleep, melt snow, cook, cache, respawn | [verified] | |
| Tutorial with Dorj (first rotation) | [verified] early version | Later text and portrait changes are [code only]. |
| HUD, depot / tent / doctor / pack screens | [verified] older version | Replaced by the new instrument panel and restyled menus, which are [code only]. |
| Hypoxia vision, wind, breath, heartbeat, inner voice | [verified] | |
| Anime faces (GUI-drawn, blink, react to oxygen/cold/pain) | [verified] | Faces are drawn with GUI on the head; look is simple. |
| Character creator + wardrobe (C at Base Camp), 60 looks | [verified] boots | **[broken]** the turning preview showed the back of the climber. |
| Robux cosmetics | [missing] | Developer products were never created. `PRODUCTS` in `Cosmetics.lua` is empty, so nothing can be bought for real. In Studio, BUY grants the item for testing. |
| Manga layer: ink outlines, speed lines, katakana SFX, manga panels | [verified] boots | |
| Animations: heavy walk, idle, gasp, clip, jumar, pitch, shiver, summit | [verified] exist | Made with Studio's generator; ids in `Anims.lua`. Quality unknown. |
| Helmet fit | [code only] | Owner's screenshot showed the helmet floating above the head. New fit in `CosmeticsService.lua` (`HELMET_FIT`) never checked. |
| Base Camp rebuild: walk-in tents with painted signs (Mess, Outfitter, Expedition Office, Comms, Clinic), helipad, O2 table, lights, leaderboards, forecast board | [code only] | `BaseCampService.lua`, `MountainBuilder.lua`. Never seen in Studio. |
| Job board (load carries, rotations, old-bottle clean-up) paid in rupees | [code only] | `Jobs.lua`, `Board.lua`, `BaseCampService.lua`. |
| Outfitter (lighter gear for rupees) | [code only] | `Outfitter.lua`. |
| Instrument panel (oxygen, wind compass, weather + forecast, altitude strip, rupees, job) | [code only] | `Instruments.lua`. |
| Ink mode (N, black and white) | [code only] | |
| Item pictures | [code only] | 23 Blender renders in `assets/icons/`, **not uploaded**. `IconIds.lua` is empty, so menus show a turning 3D model fallback. |
| New Dorj portrait | [code only] | `assets/portrait/dorj*.png`, not uploaded. Honestly still too cartoony and western-comic; the owner wants a real manga look. Redo it. |
| Saving (DataStore `ClimbExpedition_v2`) | [code only] in Studio | Works only once API access is on and the place is published. |
| Mobile / gamepad controls | [missing] | Keyboard only. Most Roblox players are on phones. |

## Honest quality gap

Compared with the benchmark game the owner screenshotted (see
`ART_DIRECTION.md`), our build is behind on almost everything visual:

- **Characters** are blocky R15 bodies with a GUI face. The benchmark uses
  layered clothing and real-looking suits; the manga has detailed,
  heavily-inked faces and gear.
- **Base Camp** in our last screenshot was a flat blue-grey plain with a few
  small tents. The benchmark has big textured expedition tents, wooden
  signs, tables with gear, ladders, crates, rubble, prayer flags and real
  snowy peaks behind.
- **UI**: our panels are plain. The benchmark has a polished dark panel with
  orange accents, topographic-line background, item art and clear
  buttons. Ours must be at least that clear, in our own ink style.
- **Dorj and the icons** look like clip-art, not manga ink.

The mechanics and the realism model are ahead of the benchmark. The look is
the priority now.

## Files that are stale

- `/mnt/project-files/climb/Climb.rbxlx` (cloud) and any old `.rbxlx`
  builds are from the first day. Do not use them as the base. The real
  place is the one in the owner's Studio.
