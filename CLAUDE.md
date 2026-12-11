# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A NixOS flake configuring two hosts - `pc` (the desktop) and `t490` (the laptop) - plus the plain-text
dotfiles it symlinks into `~/.config`.
No build system, no tests - the rebuild is the test.

## Commands

```sh
nh os switch          # rebuild + activate (nh is pinned to this flake in modules/system.nix)
nh os boot            # activate on next boot
nix flake update umbriel  # update one input; `nix flake update` updates all
nixpkgs-fmt modules/  # formatter; `nil` is the LSP
git submodule update --init  # config/nvim is a submodule (github.com/Metsker/nvim)
```

**A new `.nix` file must be `git add`ed before it takes effect** - flakes ignore untracked
files, so import-tree simply will not see it.

`nix flake check` is not wired up, but a full eval catches every module error:

```sh
nix eval .#nixosConfigurations.pc.config.system.build.toplevel.drvPath
nix eval .#nixosConfigurations.t490.config.system.build.toplevel.drvPath
```

## Two-layer architecture

**Nix layer** declares packages, services, and hardware. **Dotfile layer** is everything under `config/`.

Tracked configs are linked into `~/.config` with `mkOutOfStoreSymlink`, so edits to a tracked config
take effect immediately with no rebuild - restart the app, not the system. A rebuild is only needed when:

- adding a *new* symlink (a new `xdg.configFile` entry in some module)
- changing anything in a `.nix` file
- changing a script under `scripts/` (they are built into store paths, see below)

### Dendritic layout

`flake.nix` holds inputs and nothing else; it hands `modules/` to flake-parts via `import-tree`:

```nix
outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
```

Every `.nix` file under `modules/` is therefore a **flake-parts module**, auto-imported. No file
imports another by path, so files can be renamed and moved freely. Each one owns a **domain**
*across every layer it touches* - `modules/desktop/umbriel.nix` carries the compositor's NixOS
options, its overlay, the portal config and the `~/.config/umbriel` symlink together.

One file per domain, not per app - a new program joins the file its domain already owns:

| file | domain |
| --- | --- |
| `system.nix` | boot, nix settings, locale, networking, stateVersion |
| `hardware.nix` | GPU, firmware, audio, bluetooth, peripherals |
| `user.nix` | the account, home-manager wiring, the `dotfile` argument |
| `theming.nix` | GTK/Qt/cursor/icons, fonts |
| `desktop/session.nix` | noctalia, greetd, portals, screencast, voxtype, the wayland tool scripts |
| `desktop/umbriel.nix` | the compositor: umbriel |
| `shell.nix` | fish, monstar, alacritty, yazi, neovim, git |
| `dev.nix` | toolchain, playwright browsers, herdr, remote host bootstrap |
| `apps.nix` | browser, media, chat, art, notes |
| `files.nix` | the file manager (luciole) and its context-menu scripts |
| `vpn.nix` | mihomo as the tunnel |
| `passwords.nix` | GPG, gpg-agent and its pinentry, pass with its extensions |
| `agents.nix` | Claude Code, pi, opencode, antigravity-cli, and the MCP servers and skills they share |
| `webapps.nix`, `gaming.nix` | each big enough to stand alone |

Nesting is cosmetic - import-tree walks the whole tree, so `modules/hosts/` groups files without
changing anything.

Modules are stored under these names and assembled in `modules/hosts/<host>.nix`:

- `flake.modules.nixos.base` - host-agnostic NixOS
- `flake.modules.nixos.<host>` - one machine's hardware (pc: NVIDIA, OpenRGB, DDC; t490: Intel, power)
- `flake.modules.homeManager.metsker` - the user's home on every host, wired in by `modules/user.nix`
- `flake.modules.homeManager.pc` - home config only the desktop wants (DDC brightness, OpenRGB),
  wired in by `modules/hosts/pc.nix`

A domain file may contribute to a host's names too - `hardware.nix` puts OpenRGB and DDC under
`nixos.pc` and `homeManager.pc`, and the LACT GPU undervolt and the it87 sensor driver under
`nixos.pc`, rather than in a host file, because they belong to that file's domain.

Conventions that follow from this:

- `inputs` is in scope in every file; nothing is threaded through `specialArgs`.
- Home modules take a `dotfile` argument (`modules/user.nix`): `dotfile "umbriel"` is the
  out-of-store symlink to `config/umbriel`.
- A cachix substituter lives next to the input that needs it, not in one central list.
- Files whose path contains `_` are skipped by import-tree - that is why the generated
  `modules/hosts/_<host>-hardware.nix` files are not modules of their own.
- t490's disk layout is declared with disko in `modules/hosts/t490.nix`, so its hardware file
  carries no filesystems; nixos-anywhere `--generate-hardware-config` rewrites it on a reinstall.

### Scripts

`scripts/*.sh` are wrapped with `pkgs.writeShellApplication` in the owning module, with every dependency listed
in `runtimeInputs`. A script must never assume a binary is on PATH - add it to `runtimeInputs` instead.
`set -euo pipefail` and shellcheck are applied by the wrapper.

`scripts/wminfo.sh` is the only script that names a compositor. It answers four questions -
`boxes` (window rectangles for slurp), `focused-name`, `float-rules` and `float-rule` - and the
wayland tools (`screenshot`, `textpicker`, `clipboard`) plus noctalia's `window-info` plugin ask it
instead of branching on `XDG_CURRENT_DESKTOP` themselves.
A query the running compositor cannot answer returns nothing, and the caller decides what that
means: no boxes is no window snapping, no float rules is a right-click that reports it changed
nothing. `float-rule` is the one query that writes: it edits the compositor's own rule file and
reloads it, because a float rule has to survive the window it was read off.
Supporting another compositor is one more case block there.

The one exception is `window-info`'s focused window: it comes from noctalia's in-process
`noctalia.compositor.subscribe`, which reads umbriel's `windows` events directly, so on another
compositor that widget stays hidden until its watcher learns that compositor's event format.

`screenshot` and `textpicker` grab the whole screen the moment they start and crop that grab to the
selected region afterwards, rather than capturing once the region is drawn. On the NVIDIA blob an
output can end up without a cursor plane, and the compositor then composites the pointer into the
framebuffer, so every screencopy of that output carries it - umbriel hides it on the keypress
(`input.cursor.hide_when_typing`), which does not last past the mouse moving to select. wayfreeze is
only the still backdrop the region is drawn against.

### Overlays

Each overlay pins or patches an upstream package and carries a comment naming the
condition to drop it (a merged PR, a fixed issue). Keep that discipline: an overlay without an exit
condition becomes permanent.

## Desktop stack

One compositor, **umbriel**, with **noctalia** as the shell. Boot autologins into umbriel through
greetd's `initial_session` (in `session.nix`, next to the greeter it skips); the greeter is reached
by logging out.

noctalia is not part of the compositor's file - it lives in `modules/desktop/session.nix` on
`graphical-session.target`, which `start-umbriel`'s `umbriel.service` and `umbriel-session.target`
pull up. Adding another compositor means adding one file next to `umbriel.nix`.

- **umbriel** (`modules/desktop/umbriel.nix`). noctalia's own compositor, so the pairing needs no
  glue: its example config already carries noctalia's window and layer rules, and noctalia's
  `umbriel` theme template renders `~/.config/umbriel/noctalia.toml`, which `config.toml` pulls in
  through `[include]`. `config.toml` carries the include list, `[general]` and the odds and ends,
  and `input.toml`, `appearance.toml`, `layout.toml`, `rules.toml` and `keybinds.toml` carry the
  rest. `float-rules.toml` is written by `wminfo float-rule` and gitignored. Scrolling, dwindle and
  master layouts; nine static workspaces per output, reached as `workspace-switch --index <n> --output <output>`.
  `umbriel config validate` checks the config against the installed binary, and a rebuild only
  reaches the compositor after a re-login - until then its reload banner can flag keys the new
  binary accepts.
- **Per-host umbriel config.** Everything that names an output lives in
  `config/umbriel/hosts/<hostname>.toml`, included last by `config.toml` as `hosts/${HOSTNAME}.toml`:
  the `[output.*]` sections, pc's `input.touch.map_to_output` for the HDMI panel's USB touchscreen
  (wlroots applies the output's rotation itself), the workspace binds, `general.autostart` with the `at_startup` rules
  that place those apps. The default
  `layout.mode` lives there too, though it names no output: scrolling on both hosts for now. `HOSTNAME` is
  a session variable `umbriel.nix` sets from `networking.hostName`, so it reaches umbriel's
  environment only after a re-login, and a host without a file fails to load loudly.
  `HOSTNAME=t490 umbriel config validate` checks another host's file. Connector names collide
  across hosts (the laptop has a DP-1 and HDMI-A-2 too), which is why none of this is shared.
  pc names its monitors by connector: the ARZOPA on DP-2 (Mod+1..9) on the left and a 1080p
  panel on HDMI-A-1 (Mod+Alt+1..9) to its right, so moving a cable means renaming it in
  `hosts/pc.toml`; t490 pins Mod to eDP-1.
  `input.cursor.hide_when_typing` is on because pc's HDMI-A-2 gets no cursor plane from the NVIDIA
  blob - without it the composited pointer lands in every screenshot of that output.
- noctalia owns theming: its templates render color palettes into app configs at
  theme-switch time, and the rendered outputs are gitignored (`**/noctalia.*`, `**/themes/noctalia`).
  Edit the template (`config/noctalia/templates/`) or the noctalia settings, never the generated file.
  `config/umbriel/noctalia.toml` and `config/monstar/themes/noctalia` are generated. Its
  per-compositor features come from runtime detection, not from Nix: umbriel has a workspace
  backend, and a compositor it does not know falls to the `Unknown` path and shows no workspace
  module. `config/noctalia/settings.toml` is one file for both hosts - noctalia rewrites it at
  runtime, so it cannot be split; its per-output keys (lockscreen widgets, wallpapers) are inert on
  a host without that output.
- **monstar** is the terminal, built from a flake input. `modules/shell.nix` names it exactly
  once, in a file-level `terminal` binding, and spends that on `$TERMINAL` in
  `environment.sessionVariables` - swapping terminals is that one edit.
  Both compositors' keybinds spawn `$TERMINAL`, which works because their `spawn`/`exec` go
  through `sh`; noctalia reads it too, its own discovery list never naming monstar. A desktop entry's `Exec` is never
  shell-expanded, so entries needing a terminal set `Terminal=true` and let the launcher supply
  one instead of naming it. `SNACKS_GHOSTTY` is a session variable for the same reason: `-e nvim`
  starts no shell, and monstar answers the XTVERSION probe snacks.nvim gates on as itself, a name
  snacks does not know.
- `config/niri/` and `config/mango/` are inactive leftovers - neither compositor is installed.
  Do not treat them as live config or keep them in sync.

## Coding agents

`modules/agents.nix` owns Claude Code, pi, opencode and antigravity-cli. MCP servers are declared in one `writeText` JSON
that Claude, pi and antigravity read; do not add servers to `~/.claude.json` or with `pi mcp add` / `agy mcp add`.

Skills go into two folders: `~/.claude/skills`, the only one Claude Code reads, and `~/.agents/skills`,
which pi reads. Own skills live in `config/skills/` and are linked into both as out-of-store links, so
an edit needs no rebuild. Third-party skills come through agent-skills-nix (`programs.agent-skills`):
each skill repo is a `flake = false` input, so `nix flake update mattpocock-skills` bumps one, and its
skills are store copies. Its targets use `structure = "link"`, per-file `home.file` links, because the
default `rsync --delete` would claim the whole folder, which terminal-browser and Claude's claude.ai
sync (`synced/`) write into too. mattpocock's skills are the list its Claude plugin manifest ships,
installed flat; its `code-review` is renamed `mattpocock-code-review`, since Claude Code bundles a
`/code-review`. A skill that ships as a Claude plugin with hooks or commands stays a plugin in
`settings.json`.

pi's tracked files live in `config/pi/` and are linked into `~/.pi/agent` one by one; `auth.json`,
`sessions/` and the `npm/` tree its packages install into stay local. pi writes `settings.json` with a
plain `writeFileSync`, which follows the out-of-store symlink. Its `mcp.json` is the shared store file
and read-only, so `/mcp` cannot save exposure or enabled-state changes to a user-level server - a
project's `.pi/mcp.json` override still works. MCP is built into pi since 1.0; `pi-mcp-adapter` would
replace that built-in support and stop pi reading `mcp.json`.

### Claude Code

The MCP JSON reaches Claude through a `claude` wrapper (`--mcp-config=...`). `settings.json` is linked
with `ln -sf` in an activation script rather than `home.file`, because Claude Code rewrites it at
runtime and a read-only store symlink would break that. The tracked files live in `config/claude/`.

Mods (function-hook plugins) live in `config/claude/mods/`, one folder each, and are loaded by
`CLAUDE_CODE_PLUGIN_DIRS` in `settings.json`'s `env`, not by Nix, so they work on any machine and
hot-reload on save. `inline-images` draws a reply's `![alt](/abs/path)` lines as kitty graphics,
converting non-PNG files with `magick` from PATH; its `cellAspect` option (`pluginConfigs`) is the
terminal cell's height over width, since the mod API exposes no cell size. Claude Code only enables
those graphics when the terminal answers XTVERSION as kitty 0.28+ or Ghostty, which herdr does not,
so the same `env` sets `CLAUDE_CODE_FORCE_TERMINAL_IMAGES=1`.

**terminal-browser** is Chromium drawn over kitty graphics. Its CLI is the release tarball patched in
`agents.nix` (not in nixpkgs; bump version + hash there, `terminal-browser upgrade` cannot work here),
and its Claude plugin (`/browser`, plus an open/close tool for the model via `agentTool`) comes from
the `terminal-browser` marketplace in `settings.json`, running the CLI from PATH. The plugin's pane
gets mouse input in cells, so clicks can land a row off; `terminal-browser open --split right` opens
a herdr split with exact clicks instead, and is what its auto-linked `terminal-browser` skill uses.
On first run it links that skill into `~/.claude/skills` and `~/.agents/skills` itself. `kitty_graphics = true`
in `config/herdr/config.toml` is herdr's default, spelled out because terminal-browser otherwise
appends its own `[experimental]` copy through the symlink.

The `after` mod queues work behind the current task rather than behind the current turn:
`/after [--clear|--new|--compact] <task>` (no flag keeps the context) runs mid-turn, tells the model
to call its `task_done` tool once the work is really finished, and on the next idle clears or
compacts and submits the task. A queued slash command only waits for the turn to end, which a
question or a pause for background agents also does. The note reaches the model as a
`$.session.append` row, sent once whenever the head of the queue changes: it rides the next
request, behind a tool result mid-turn or with the next prompt, and never enters prompt history.
`--next` tracks turns itself because the session reads busy while a command runs.

Telegram pings are off by default and toggled per session by the `notify` mod's two commands
(both run mid-turn too): `/notify-session` pings every finished turn until it runs again, and
`/notify-once` pings the next finished turn only, plus any permission prompt before it. Either
leaves a flag at `$XDG_RUNTIME_DIR/claude-notify/<session id>` holding its mode, and the hook
`claude-notify` (`scripts/claude-notify.sh`) sends only for a session with that flag. It runs on
`Stop` and `PermissionRequest` rather than `Notification`, whose `idle_prompt` waits
`messageIdleNotifThresholdMs` (60 s) and `permission_prompt` a fixed 6 s; a `Stop` with background
agents still running is a pause and sends nothing. The hook deletes a `once` flag on the first real
`Stop`, and since it runs `async` the mod cannot wait for that, so its `classic.Stop` hook repeats
the background-agent check to clear the footer label. The mod deletes the flag when the session
ends, `/clear` included. Messages go through the Bot API's `sendRichMessage`, which renders
Claude's markdown as is; it refuses a whole message over an image URL it cannot fetch, so the hook
cuts local images down to their alt text, and anything else it refuses goes as plain text. The bot token and chat id live in `~/.claude/telegram-notify.env`,
outside the repo.

## Conventions

- Commit messages follow `config/skills/writing-commit-messages/SKILL.md`: kernel style,
  `subsystem: imperative summary`, a body only when the subject leaves a question
  open, and **no `Co-Authored-By` or attribution trailer**
  (this repo's rule overrides the default).
- Comments explain *why* a non-obvious workaround exists, and stay to one line per block.
