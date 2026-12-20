# Art direction

## The feeling

Gritty black-and-white seinen manga about a lone climber: heavy ink,
screentone, hatching, white space for snow, black for rock and sky in a
storm. Big silent panels. Breath steaming. Faces drawn hard and thin from
cold and hypoxia. Wind-torn clouds. Under it, a real Himalayan peak with
real gear.

In 3D this means: a **realistic, high-contrast mountain** (good terrain
materials, PBR rock and ice, real lighting) with a **manga layer on top**
(ink outlines, screentone, panel framing at big moments, katakana sound
effects, an optional full black-and-white ink mode). UI is drawn like a
mountaineer's field notebook inked by a manga artist.

Study the mood of *The Climber* (Shin'ichi Sakamoto) for reference only:
how it frames solitude, scale, faces under strain, snow and storms. **Do not
reproduce its characters, panels or pages.** All art in the game is ours.

## The benchmark to beat

The owner sent screenshots of another Roblox K2 expedition simulator. Do
not copy its names, logo, layout or art; beat its quality. What it does
well:

- **Base Camp** on a real-looking rocky moraine with snowy peaks behind and
  a blue sky. Big canvas tents in strong colours (red, yellow, orange) with
  wrinkled, weathered textures; hand-painted wooden signs ("equipment",
  "search & rescue"); tables with oxygen bottles; rubbish bags, crates,
  ladders, rope lines, flags. Lots of small props make it feel lived in.
- **Instrument panel** bottom-right: dark rounded panel, small caps labels.
  Oxygen (on/off switch, bar with percent), wind (compass arrow, speed,
  direction), weather & time (clock, condition), altitude/direction
  (metres, cardinal, coordinates), information bars (health, stamina) and
  summit/points counters.
- **Left icon rail** for menus (gear, clothes, character, shop, settings,
  gifts).
- **Shop**: dark rounded window, orange tab buttons ("Ice Axes", "Gear"),
  rows with a clear item picture, name in orange, small stats
  (stamina/reach/slide), price, big Buy/Equip buttons, a subtle
  topographic-contour pattern in the background.
- **Quest list**: same window style, each quest with title, one-line
  description, a timer, an Accept button and the prize.
- **Characters** in full expedition suits (yellow/black down suits,
  helmets with headlamps).

Where it is weak and we win: generic Roblox UI fonts and orange-on-black
styling, no story or mood, no physiology, simple quests. We should match
its density and clarity and add the ink style, Dorj, the inner voice,
real oxygen and real danger.

## Our style rules

- **Palette**: snow white, rock black and warm grey, ink black `#141418`,
  paper `#F4F1EA`, one accent: expedition red `#C8281E` (tents, suits,
  warnings). Oxygen in cold cyan. Avoid rainbow UI.
- **UI**: paper/ink notebook panels, hand-drawn borders (9-slice images),
  screentone shading, a brush or condensed manga-style font
  (`Enum.Font` choices: `Bangers` for big SFX, `Michroma`/`Oswald`/`Sarpanch`
  for labels; test legibility). Every item row has a picture.
  Big, readable, works on a phone screen.
- **Icons**: each item drawn as an ink illustration with screentone
  shading, black outline, one flat accent colour. Same size, same angle,
  same line weight across the set. A newcomer must recognise the object
  without reading the name.
- **Portraits** (Dorj, the player's climber): manga bust, sharp ink lines,
  hatching, weathered skin, frost in the stubble, goggles pushed up,
  breath. Not cartoon, not chibi, not western comic.
- **Characters**: anime-styled heads and faces on realistic expedition
  suits. Prefer Roblox **layered clothing** and proper accessory
  attachments so gear sits on the body (fix: helmet must sit on the head).
- **World**: `Lighting.Technology = Future`, `Atmosphere` with haze that
  thickens with weather, `ColorCorrection`/`Bloom` subtle, `SunRays` on
  clear days. Terrain materials customised with `MaterialService` variants
  for rock, glacier ice, wind-packed snow and scree. Seracs and crevasse
  walls as meshes with SurfaceAppearance (blue ice), not smooth terrain.
  Prayer flags, fixed-rope anchors, old ropes, bits of rubbish (it is a
  real mountain).

## Pipeline

### Blender (on this PC)
- Use the **Blender MCP** (see `SETUP_WINDOWS.md`) so you can model, look at
  the viewport and render directly.
- Keep sources: `assets/blender/<name>.blend` (and the Python that builds
  it, if scripted). Export meshes as **FBX** (or glTF) to
  `assets/export/`, Y-up, scale 1 unit = 1 stud, apply transforms, under
  ~10k triangles per prop, one material with baked colour/normal/roughness
  textures for `SurfaceAppearance`.
- Icons: `tools/blender/icons.py` already models and renders every item
  with toon shading + Freestyle ink. It works but the result looks like
  clip-art. Push it toward manga ink: thicker variable Freestyle lines,
  halftone/screentone compositor pass, black-and-white with one accent,
  more accurate models (look up real product photos of each item).
  Output 512×512 PNG with transparent background to `assets/icons/`.
- Portraits: draw in Blender Grease Pencil (ink lines + fills) or as SVG
  (`tools/portrait/dorj_svg.py`). Render 1024×1024 and a "talking" frame.

### Getting art into Roblox
- **Images**: the Studio MCP has `upload_image` / `store_image`. Upload
  each PNG, then put the returned id in `src/shared/IconIds.lua` under the
  item key (and `DorjPortrait`, `DorjTalk`). Code already falls back when an
  id is missing.
- **Meshes**: Studio's **Import 3D** (File > Import 3D) on FBX. If you need
  to do it without clicks, the Roblox Open Cloud Assets API can upload FBX
  models with an API key the owner creates (ask first; never commit the
  key). Put imported models in `ServerStorage.ClimbAssets` under the name
  the code expects (`Assets.has(name)`).
- **Generated assets**: the Studio MCP `generate_mesh`,
  `generate_material`, `generate_animation` are fine for quick props and
  animations, in Edit mode only. Prefer Blender for anything the player
  looks at up close (helmet, axe, tents, Dorj).
- **Sound**: Creator Store audio via `search_asset` / `insert_asset`.
  Layer wind by altitude, crampon steps on ice, axe placements, jumar
  clicks, carabiner gates, tent fabric flapping, stove roar, breathing
  through a mask. Ids go in `Config.Sounds`.

### Checking the look
After every visual change: playtest, `screen_capture` from the same few
camera spots (Base Camp from the trail, the mess tent, the instrument
panel, the icefall ladder, Camp 2, the summit ridge) and compare with the
previous capture. Keep the captures in `docs/reference/local/` (ignored by
git) so you and the owner can see progress.
