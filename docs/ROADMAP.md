# Roadmap

Work top to bottom. Each milestone ends with a playtest, screenshots shown
to the owner, a saved place and a commit. Tick items off here as you go,
and move verified items to **[verified]** in `STATUS.md`.

## M0. Connect and verify what's already written

The last four commits were never run in Studio. Do this first.

- [ ] Tooling working (`docs/SETUP_WINDOWS.md`): Rojo connected to the
      Climb place, Studio MCP and Blender MCP visible in `/mcp`.
- [ ] Look around the live place with `search_game_tree` before changing
      anything: confirm `ServerStorage.ClimbAssets`, `ThinAirBackup`, the
      terrain version attribute. Do not delete anything.
- [ ] Sync with Rojo. Playtest. Read `get_console_output`; fix every error
      and warning from our scripts.
- [ ] Check each [code only] feature in STATUS.md with real key presses
      (`user_keyboard_input`) and screenshots: Base Camp rebuild, job board,
      outfitter, instrument panel, ink mode (N), item pictures fallback,
      Dorj portrait, tutorial.
- [ ] **Helmet** sits on the head over the hair, on every hairstyle, from
      front, side and back. Screenshot proof.
- [ ] **Wardrobe preview** shows the climber's face, not their back.
- [ ] Save the place. Commit. Send the owner the screenshots.

## M1. Base Camp and mountain look (beat the benchmark)

See `ART_DIRECTION.md`. The owner's top complaint is visual quality.

- [ ] Model in Blender: big expedition dome and mess tents (canvas with
      wrinkles and wear, guy lines), painted wooden signs, folding tables,
      oxygen bottle racks, crates, barrels, ladders, stone tent platforms,
      prayer flag lines, a helipad, a puja altar (chorten), rubbish bags.
      Import into `ServerStorage.ClimbAssets` and use them from
      `MountainBuilder` / `BaseCampService` (keep part fallbacks).
- [ ] Terrain: custom `MaterialService` variants for moraine rock, scree,
      glacier ice, wind-packed snow. Real Himalayan backdrop peaks and a
      proper sky. `Lighting.Technology = Future`, tuned `Atmosphere`.
- [ ] Icefall: serac and crevasse meshes in blue ice, aluminium ladders
      lashed together, fixed lines with real anchors (pickets, screws).
- [ ] Camps 1–4: platforms cut into slopes, old tents, cached bottles,
      tattered fixed ropes.
- [ ] Screenshot set from fixed camera spots; compare before/after.

## M2. Characters

- [ ] Expedition down suits as layered clothing or fitted meshes (red,
      yellow, black, orange variants), boots, harness, pack, helmet,
      goggles, oxygen mask that actually sit on the body.
- [ ] Anime heads that read as manga: better eyes, brows, mouth shapes,
      frost and sunburn states; hair meshes that fit with a helmet on.
- [ ] Dorj as a 3D NPC at Base Camp (older Sherpa sirdar, weathered face,
      red down jacket), matching his portrait.

## M3. UI in manga ink, with a picture for every item

- [ ] Redraw all item icons in manga ink style in Blender (see
      ART_DIRECTION), upload with `upload_image`, fill `IconIds.lua`.
- [ ] New Dorj portrait (manga bust, two frames) and a portrait for the
      player's climber in dialogues.
- [ ] Instrument panel: oxygen (flow, bottle litres, SpO2), wind compass and
      speed, weather and clock and forecast, altitude and direction, body
      bars (energy, water, warmth), rupees. Readable at a glance, at least
      as clear as the benchmark's, in our ink style.
- [ ] Left menu rail with icons (pack, wardrobe, jobs, outfitter, map,
      settings).
- [ ] Depot, pack, tent, doctor, job board, outfitter: one consistent
      window style, item picture + name + one-line explanation + weight on
      every row.
- [ ] Works on phone screens (`UIScale`, touch-sized buttons).

## M4. Animation and sound

- [ ] Animations: tired uphill walk with axe, step-rest-breathe, kick-step
      on steep snow, front-pointing, jumaring, clipping past an anchor,
      rappel, self-arrest roll, falling, pitching a tent, crawling into a
      tent, cooking, shivering, summit. Use `generate_animation` or keyframe
      them; check each from three angles.
- [ ] Sound pass: layered wind by altitude and weather, crampons on ice vs
      snow vs rock, axe placements, jumar clicks, carabiners, tent fabric
      flapping, stove roar, mask breathing, distant avalanches, heartbeat.

## M5. Cosmetics for Robux (ask the owner first)

- [ ] With the owner's go-ahead, create the developer products (about
      5 R$, a few 10 R$) for the paid looks in `Cosmetics.lua`, fill
      `PRODUCTS`, test purchases in Studio's test mode, test
      `ProcessReceipt` idempotency and saving of owned items.
- [ ] Make paid looks worth buying: Blender-made suits, axes, packs,
      helmets with real detail. Free basics still look decent.

## M6. First-time player experience

- [ ] A newcomer reaches Camp 1 in the first session without reading a
      wiki: Dorj's tutorial shows each tool's picture as he names it.
- [ ] Clear death and turn-back feedback (why you died, what to pack next
      time), a manga panel for each big moment.
- [ ] Settings: ink mode, HUD size, voice lines on/off, camera.

## M7. Mobile and gamepad

- [ ] Touch buttons for clip (E), self-arrest (F), careful steps (Shift),
      eat/drink, oxygen flow, tent; gamepad mapping. Use
      `ContextActionService`.

## M8. Depth

- [ ] Weather events: storms that pin you in a tent, jet-stream summit
      windows on the forecast board, serac falls in the icefall, small
      avalanches on loaded slopes.
- [ ] Co-op: rope teams, helping a sick climber down, sharing a tent.
- [ ] More jobs: fixing ropes for the expedition, rescue, clean-up.
- [ ] Badges and leaderboards (summits, no-O2 summits, fastest rotation).

## M9. Polish and publish (owner decides when)

- [ ] Performance on a low-end phone: part counts, terrain size, effects.
- [ ] Thumbnail and icon in the manga style.
- [ ] Publish only when the owner says so.

## Tech debt (do alongside)

- [ ] Split `MountainBuilder.lua` into smaller modules.
- [ ] Unit tests for `Physiology`, `Items.packKg`, jobs, outfitter, receipts.
- [ ] Keep Blender sources in `assets/blender/` so meshes can be rebuilt.
