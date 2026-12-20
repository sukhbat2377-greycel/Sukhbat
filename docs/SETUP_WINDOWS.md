# Setting up on the owner's Windows PC

Everything below runs in **PowerShell** (the prompt starts with `PS C:\`).
You do not need to run it as Administrator. After each install that adds a
new command, close PowerShell and open a new window so the command is found.

Claude Code: if any step below is missing on this PC, do it for the owner,
explaining each step in one line. Ask before installing something that is
not on this list.

## 1. Git and Claude Code

```powershell
winget install --id Git.Git -e
irm https://claude.ai/install.ps1 | iex
```

Open a new PowerShell window, then check:

```powershell
git --version
claude --version
```

Git for Windows also gives Claude Code a Bash shell, which it works best with.

## 2. Get the game's code

```powershell
cd $HOME\Documents
git clone https://github.com/sukhbat2377-greycel/sukhbat.git Climb
cd Climb
git checkout claude/project-thread-r7lhar
```

That branch has the whole game plus this hand-off folder. Once it is merged
into `main`, use `main` instead.

## 3. Rojo (puts the code into Studio)

```powershell
Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
```

New window, then in the `Climb` folder:

```powershell
rokit install            # installs the Rojo version pinned in rokit.toml
rokit add Kampfkarren/selene      # linter
rokit add JohnnyMorganz/StyLua    # formatter
rojo plugin install      # installs the Rojo plugin into Roblox Studio
```

Daily use: run `rojo serve` in the `Climb` folder and leave it running. In
Studio open the **Climb** place, open the Rojo plugin (Plugins tab) and
click **Connect**. Code changes now appear in Studio by themselves.

Rojo only replaces the three script folders (`ReplicatedStorage.Climb`,
`ServerScriptService.ClimbServer`, `StarterPlayerScripts.ClimbClient`). The
terrain, `ServerStorage` and everything else in the place stay as they are.

## 4. Roblox Studio MCP (lets Claude Code see and drive Studio)

1. Open Roblox Studio and the **Climb** place.
2. Open the **Assistant** panel. Click **…** > **Manage MCP Servers**. Turn
   on **Enable Studio as MCP server**.
3. Under **Quick connect**, turn on **Claude Code**. (If Claude Code isn't
   listed, restart Studio after installing Claude Code.)
4. If quick connect doesn't work, add it by hand:

   ```powershell
   claude mcp add --scope user roblox-studio -- cmd.exe /c "$env:LOCALAPPDATA\Roblox\mcp.bat"
   ```

5. Check: start `claude` in the `Climb` folder and type `/mcp`. You should
   see the Studio server connected. In Studio, the Manage MCP Servers page
   shows a green dot.

Studio's MCP tools include `execute_luau`, `script_read`, `multi_edit`,
`search_game_tree`, `inspect_instance`, `start_stop_play`,
`get_console_output`, `screen_capture`, `user_keyboard_input`,
`user_mouse_input`, `character_navigation`, `generate_mesh`,
`generate_material`, `generate_animation`, `search_asset`, `insert_asset`,
`upload_image`, `store_image`, `save_place`. Docs:
https://create.roblox.com/docs/studio/mcp

Keep the Studio window **open and not minimised**, or screenshots of the
3D view come back black.

## 5. Game settings in Studio (once)

- Game Settings > Avatar: avatar type **R15**.
- Workspace > **StreamingEnabled** off.
- Game Settings > Security: **Enable Studio Access to API Services** on
  (so saving works in playtests; the place must be published once).

## 6. Blender and the Blender MCP (for models, icons, portraits)

```powershell
winget install --id BlenderFoundation.Blender -e
winget install --id astral-sh.uv -e
```

New window, then:

```powershell
claude mcp add --scope user blender -- uvx mcp-for-blender
uvx mcp-for-blender install-addon
```

In Blender: Edit > Preferences > Add-ons, enable **MCP for Blender**. In the
3D viewport press **N**, open the **MCP for Blender** tab and click **Start
MCP Server**. Blender must be open with the server started while Claude Code
uses it. Project page: https://github.com/ahujasid/blender-mcp (if the
package name has changed, follow its README).

Blender can also run headless from scripts:
`& "C:\Program Files\Blender Foundation\Blender 4.x\blender.exe" -b -P tools\blender\icons.py`
(check the installed version folder).

## 7. Python for the helper scripts (optional)

`tools/portrait/dorj_svg.py` uses `cairosvg`, which needs the Cairo library
and is awkward on Windows. Prefer redrawing portraits in Blender (Grease
Pencil). If you do need Python: `winget install --id Python.Python.3.12 -e`.

## Starting a session

```powershell
cd $HOME\Documents\Climb
rojo serve          # in one window, leave it running
claude              # in a second window
```

Then paste the hand-off prompt (`docs/HANDOFF_PROMPT.md`) the first time.
Later sessions: just say what you want; Claude Code reads `CLAUDE.md` by
itself.
