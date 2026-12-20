# CLAUDE.md: Climb (Roblox)

You are working on **Climb**, a Roblox game: a slow, serious, realistic
Himalayan expedition on a fictional 8,546 m peak, the **Kharaan Spire**,
with the gritty black-and-white ink mood of solo-climbing manga. The owner
is Suhbat. They are a player and designer, not a programmer: they give
direction by voice, in casual language, and judge the game by playing it
and by screenshots.

Read these before you change anything:

| File | What it tells you |
| --- | --- |
| `docs/VISION.md` | What the game must be. Every requirement the owner has given, in their words. **This wins over everything else.** |
| `docs/STATUS.md` | What exists, what has been checked in Studio, what is broken or unfinished. |
| `docs/ARCHITECTURE.md` | Module map, remotes, attributes, data flow, the baked terrain. |
| `docs/ART_DIRECTION.md` | The look: manga ink, the quality bar to beat, the Blender pipeline. |
| `docs/ROADMAP.md` | The prioritised work list. Start at the top. |
| `docs/SETUP_WINDOWS.md` | Tooling on this PC: git, Rokit, Rojo, Studio MCP, Blender MCP. |
| `docs/RESEARCH.md` | The physiology model and its sources. Keep the numbers honest. |

## Hard rules

1. **Original content only.** The mood comes from the manga *The Climber*
   (Kokou no Hito) and the quality bar from another Roblox expedition game
   the owner screenshotted. Never copy characters, names, art, UI layouts,
   logos or text from either. Our peak, our guide (Dorj, an old sirdar),
   our camps, our UI.
2. **Mountaineering, not wall climbing.** No grab-the-coloured-hold climbing,
   ever. The climb is walking, slipping, fixed ropes, placing protection,
   camps, cold and oxygen. The owner rejected wall climbing twice.
3. **Realism comes from research.** Any number that touches the body
   (oxygen, pressure, cold, food, water, acclimatisation, illness) must come
   from a real source. Add the source to `docs/RESEARCH.md`. Do not invent
   physiology.
4. **Fair monetisation.** Every piece of gear you need to summit is free.
   Robux buys looks only (most items about 5 R$, a few 10 R$). Rupees, the
   in-game money, are earned only by playing and buy lighter gear, never for
   Robux. Never add pay-to-win, loot boxes or timers you pay to skip.
5. **Never lose the owner's work.** The live place in Studio holds things
   that are not in git: the baked terrain, `ServerStorage.ClimbAssets`
   (generated meshes and hair), `ServerStorage.ThinAirBackup` (the owner's
   old game). Do not delete them. Do not sync into a fresh empty place and
   publish it over the real one. Save the place (Ctrl+S or the MCP
   `save_place` tool) after a session that changed it.
6. **Ask before anything outside this folder that can't be undone:**
   publishing the place to Roblox, creating developer products or spending
   Robux, deleting Studio content, installing software system-wide.
   Everything else (editing code, syncing, playtesting, committing on a
   branch) just do, and tell the owner what you did.
7. **Show, don't claim.** The owner cannot read code. After each feature,
   playtest it in Studio through the MCP and take screenshots
   (`screen_capture`). Report what you saw, including what still looks bad.
   The `/playtest` command (`.claude/commands/playtest.md`) is the routine.

## How the code gets into the game

- This is a **Rojo** project. `default.project.json` maps
  `src/shared` → `ReplicatedStorage.Climb`, `src/server` →
  `ServerScriptService.ClimbServer`, `src/client` →
  `StarterPlayer.StarterPlayerScripts.ClimbClient`.
- Normal loop: `rojo serve` running in this folder, Studio open on the
  **Climb** place, Rojo plugin connected. Edits to `src/` appear in Studio
  live. Rojo only owns those three folders; everything else in the place
  (terrain, ServerStorage, Lighting) is left alone.
- If Rojo is not connected, you can still push a single script through the
  Studio MCP (`multi_edit`, or `execute_luau` that sets `.Source`), but the
  repo stays the source of truth: change the file here first, then push.
- Studio MCP gotchas learned the hard way:
  - `generate_mesh` / `generate_material` only work in **Edit** mode, not
    while a playtest is running.
  - In Edit mode `require` caches modules. To test a changed module from
    `execute_luau`, require a parented `:Clone()` of it.
  - `screen_capture` shows a black 3D view when Studio is minimised. Ask the
    owner to keep Studio visible (it can be behind other windows on some
    setups, but not minimised).
  - DataStore errors in Studio are normal until Game Settings > Security >
    "Enable Studio Access to API Services" is on and the place is published.
  - The terrain is baked. `workspace.Terrain` has the attribute
    `ClimbTerrainVersion`; if it differs from
    `MountainBuilder.TerrainVersion` the server rebuilds the terrain on
    start, which takes about a minute. Bump the version only when you mean
    to re-carve the mountain, then save the place so the bake is kept.

## Code conventions

- Luau with type annotations (`--!strict` is not on yet; keep new code
  type-clean anyway). Tabs for indentation. StyLua defaults.
- Lint with `selene src` (config in `selene.toml`, std `roblox`). Check the
  build with `rojo build -o build.rbxlx` (output is git-ignored).
- Every tuning number goes in `src/shared/Config.lua`, not inline.
- Every RemoteEvent / RemoteFunction is declared in `src/shared/Remotes.lua`.
  The server validates every client request (amounts, distances, ownership).
- Player state lives in attributes on the `Player` (see ARCHITECTURE).
  The server writes them; the client reads them for UI.
- Comments explain *why*, in plain English. Keep files under ~800 lines;
  split by feature when they grow (MountainBuilder is already too big).
- Assets: image and mesh ids go in one place each (`src/shared/IconIds.lua`
  for gear icons and portraits, `ServerStorage.ClimbAssets` for meshes).
  Code must fall back gracefully when an asset is missing.

## Git

- Work on a branch, never directly on `main`. At hand-off the newest work
  is on `claude/project-thread-r7lhar` (the whole game plus these docs;
  it builds on `claude/project-thread-5q8n7i`, pull request #1). Keep
  committing there, or on a new branch from it, until the owner merges to
  `main`. Commit in small, described steps. Push when a feature works in
  Studio.
- Never commit `.rbxl` / `.rbxlx` place files, API keys, or the owner's
  reference screenshots (`docs/reference/local/` is ignored).

## Talking to the owner

Short, plain sentences. Lead with what changed in the game and what they
should look at when they press Play. Name keys and places, not functions.
If something is a guess or untested, say so. They like ambition: when you
see a way to make it look or feel much better, do it, then show them.
