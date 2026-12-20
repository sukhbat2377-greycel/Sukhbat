---
description: Sync, playtest Climb in Studio, check errors, take screenshots, report
---
Playtest Climb in Roblox Studio through the Studio MCP and report what you see.

Focus: $ARGUMENTS

1. Make sure `rojo serve` is running and Studio shows the Climb place in Edit
   mode (`get_studio_state`). If Rojo isn't connected, say so and push only the
   scripts you changed with `multi_edit`.
2. Start play (`start_stop_play`). Wait for "[Climb] Mountain built" in
   `get_console_output`.
3. Read the console. List every error or warning from our scripts with file
   and line. Fix them in `src/` and re-test before going on.
4. Exercise the focus area with real input (`user_keyboard_input`,
   `user_mouse_input`, `character_navigation`). If no focus was given, walk
   from Base Camp to the icefall, open the depot (pack), the job board, the
   outfitter, the wardrobe (C), toggle ink mode (N), clip into the first
   fixed rope (E).
5. Take `screen_capture` shots of what you tested. Save the ones worth keeping
   under `docs/reference/local/ours/` with the date and spot in the name.
6. Stop play. Update `docs/STATUS.md` (mark what you verified, add new bugs).
7. Report to the owner in plain words: what works, what looks bad, what you
   fixed, what you'll do next. Attach or point to the screenshots.
