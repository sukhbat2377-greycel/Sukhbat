# Hand-off prompt for Claude Code

Paste everything inside the box below into Claude Code the first time you
start it in the `Climb` folder (see `SETUP_WINDOWS.md` for how to get
there). After that, Claude Code reads `CLAUDE.md` by itself, so later you
can just say what you want.

---

```text
You're taking over "Climb", my Roblox game. It's in this folder (a Rojo
project) and the live place is open in my Roblox Studio on this PC. Before
you, cloud Claude sessions built it over two days, but they could only reach
my Studio some of the time and never had Blender on my machine. You have
both. I want you to make this the best-looking, most realistic mountaineering
game on Roblox.

What the game is: a slow, serious, realistic Himalayan expedition on a
made-up 8,546 m peak (the Kharaan Spire), with the gritty black-and-white
ink mood of the manga "The Climber". It is NOT wall climbing with handholds.
It's long hard walks on slippery snow, ice and rock, ladders over
crevasses, fixed ropes you clip into and jumar up, protection you place
yourself, camps where you pitch a tent, sleep, eat, melt snow and warm up,
and a body that runs out of oxygen based on real physiology research. Anime
character creator, cheap looks for about 5 Robux, but every piece of gear you
need is free. Everything original: no copying the manga or other games.

Step 1. Read everything first:
  CLAUDE.md, docs/VISION.md, docs/STATUS.md, docs/ARCHITECTURE.md,
  docs/ART_DIRECTION.md, docs/ROADMAP.md, docs/SETUP_WINDOWS.md,
  docs/RESEARCH.md. Then skim src/ so you know the code.
  VISION.md is what I asked for, in my words. It wins over anything else.

Step 2. Check the tools on this PC (docs/SETUP_WINDOWS.md): git, rokit/rojo,
  selene, the Roblox Studio MCP, Blender and the Blender MCP. Run /mcp to see
  which servers are connected. If something is missing, tell me exactly what
  to click or run, one short step at a time (I'm not a programmer), or do it
  yourself where you can. Ask me before installing anything not listed there.

Step 3. Before changing anything in Studio, look around the live place with
  the Studio MCP (search_game_tree / inspect_instance) and confirm what's in
  it: the baked terrain, ServerStorage.ClimbAssets (meshes and hair that are
  NOT in git) and ServerStorage.ThinAirBackup (my old game). Never delete
  those. Never replace my place with a fresh build.

Step 4. Do roadmap milestone M0: connect Rojo, playtest, fix every console
  error, and check every feature STATUS.md marks "code only" with real key
  presses and screenshots. Fix the floating helmet and the wardrobe preview
  that shows the back of the character. Save the place, commit to the branch
  claude/project-thread-r7lhar, and show me the screenshots with a short
  plain summary of what works and what still looks bad.

Step 5. Then keep going down docs/ROADMAP.md (M1 Base Camp and mountain
  look, M2 characters, M3 manga-ink UI with a picture for every item and a
  much better Dorj portrait, M4 animation and sound, and so on). Use Blender
  for anything players look at up close. My reference screenshots (the other
  K2 game I want to beat, and manga pages for mood) are in
  docs/reference/local/ if I've put them there; if that folder is empty,
  ask me for them. Beat that game's quality with our own designs.

How to work with me:
- Do the work, don't ask permission for normal stuff (code, syncing,
  playtests, commits on the branch). Ask first before publishing the game,
  creating Robux products, deleting anything in my place, or installing new
  software.
- After every feature, playtest it and show me screenshots. Tell me honestly
  if something still looks bad. Use /playtest.
- Keep docs/STATUS.md and docs/ROADMAP.md up to date as you go, so the next
  session knows where you are.
- Talk to me in short, plain sentences. Tell me what to look at when I press
  Play.

Start with Steps 1 to 3 now, then tell me what you found and your plan for
M0 before you start fixing.
```
