- You are on NixOS, use nix-shell to install whatever you need for the task.
- Prefer simple symbols ('-', not '—').
- Prefer American English spelling (color, not colour).
- Comments in the code should short, no longer than 1 line per block.
- Correct my English mistakes (grammar, word choice, spelling), ignore capitalization and punctuation, but only when there is something to correct. Use markdown to highlight the mistakes.
- When asking something with options use harness tools.
- Never kill processes by name pattern (`pkill -f`, `killall`), only a PID you started.
`screenshot-send` in a prompt means: finish the work, then capture the result in the state that shows the change, save the PNG to the scratchpad, check it with Read, and show it inline in the reply.
- Close the Playwright MCP browser (`browser_close`) as soon as you are done with it.
- To read files from a GitHub repo without cloning it, use `ghgrab agent tree <url>` (JSON listing; a `/tree/<branch>/<dir>` URL narrows it) and `ghgrab agent download --json --out <dir> <url> <paths>...` (named paths land flat in `<dir>/<repo>/`; `--subtree <path>` keeps the layout); it reads the `gh` token by itself.
- To open a GUI window to test something, use `offscreen`, never the user's screens; headless Playwright needs none of this. It runs the app in its own headless umbriel (defaults with a dwindle layout, no autostart or Xwayland) and drives it over wayvnc, so several agents can test at once. Pass the scratchpad as `<dir>`, since every Bash call is a new shell. The app gets a private D-Bus and runtime directory, so it reaches neither the user's running apps nor their speakers; still give apps with a profile lock (Firefox, Chromium) their own profile. Every window stays visible, tiled. Any other client of the instance (a second app, grim, a launcher) runs after `eval "$(offscreen env <dir>)"` in the same command, chained with `&&` or under `set -e`, since the shell's own `WAYLAND_DISPLAY` is the user's session:
  ```sh
  offscreen start <dir> some-app --flag  # prints the display path; logs land in <dir>
  offscreen input <dir> move 215 182 click 1 type 'some text' key enter  # vncdo actions; wtype and wlrctl lose keys
  offscreen wm <dir> windows --json  # umbriel's CLI for this instance: focused-window, msg window-focus-right, ...
  offscreen size <dir> 2560x1440 1.25  # 1280x720 at scale 1 at start
  offscreen shot <dir>  # prints the PNG path
  offscreen stop <dir>
  ```
