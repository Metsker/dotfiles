{ inputs, ... }:

# Coding agents - Claude Code, pi, opencode - and the declarative MCP servers they share
# (one read-only JSON file), with each agent's config symlinks and packages.
{
  # No nixpkgs.follows on the input, so this cache actually hits.
  flake.modules.nixos.base.nix.settings = {
    extra-substituters = [ "https://claude-code.cachix.org" ];
    extra-trusted-public-keys = [ "claude-code.cachix.org-1:YeXf2aNu7UTX8Vwrze0za1WEDS+4DuI2kVeWEE4fsRk=" ];
  };

  flake.modules.homeManager.metsker = { config, lib, pkgs, dotfile, ... }:
    let
      dotfiles = "${config.home.homeDirectory}/dotfiles/config";

      # sadjow/claude-code-nix: hourly-updated build, cached at claude-code.cachix.org.
      claude-code = inputs.claude-code.packages.${pkgs.stdenv.hostPlatform.system}.default;

      # Built from the release tag rather than nixpkgs' copy, which trails by weeks.
      opencode-latest = inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.default;

      pi-latest = inputs.pi-nix.packages.${pkgs.stdenv.hostPlatform.system}.default;
      instructions = dotfile "AGENTS.md";
      # Not in nixpkgs, but the npm package declares no dependencies at all - it ships its
      # own bundle - so the tarball plus a node wrapper is the entire build. Drop for
      # pkgs.chrome-devtools-mcp once NixOS/nixpkgs#586799 lands.
      chrome-devtools-mcp = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = "chrome-devtools-mcp";
        version = "1.13.0";
        src = pkgs.fetchurl {
          url = "https://registry.npmjs.org/chrome-devtools-mcp/-/chrome-devtools-mcp-${finalAttrs.version}.tgz";
          hash = "sha256-kVjEtKh5LLUirkb3buqpSRzgRhajrpcimhYnfgKkrqQ=";
        };
        nativeBuildInputs = [ pkgs.makeWrapper ];
        dontBuild = true;
        installPhase = ''
          runHook preInstall
          mkdir -p $out/lib/chrome-devtools-mcp
          cp -r . $out/lib/chrome-devtools-mcp/
          makeWrapper ${pkgs.nodejs}/bin/node $out/bin/chrome-devtools-mcp \
            --add-flags $out/lib/chrome-devtools-mcp/out/Default/gen/src/bin/chrome-devtools-mcp.js
          runHook postInstall
        '';
      });

      # Release tarball, Electron patched like electron-bin; bump version + hash here, since `terminal-browser upgrade` cannot run.
      terminal-browser = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = "terminal-browser";
        version = "0.16.3";
        src = pkgs.fetchurl {
          url = "https://terminal-browser.sh/install/dl/stable/v${finalAttrs.version}/terminal-browser-linux-x64.tar.gz";
          hash = "sha256-tmGZ9H7BiwCkdCPMgJXcBomOrtDE8keiUs/OdjiOoVE=";
        };
        nativeBuildInputs = with pkgs; [ autoPatchelfHook makeWrapper wrapGAppsHook3 ];
        buildInputs = with pkgs; [
          alsa-lib
          at-spi2-atk
          cairo
          cups
          dbus
          expat
          gdk-pixbuf
          glib
          gtk3
          nss
          nspr
          pango
          systemd
          libdrm
          libgbm
          libxkbcommon
          libxshmfence
          stdenv.cc.cc.lib
          libx11
          libxcb
          libxcomposite
          libxdamage
          libxext
          libxfixes
          libxrandr
        ];
        # Chromium dlopens these, so no NEEDED entry tells autoPatchelf about them.
        appendRunpaths = [
          (lib.makeLibraryPath (with pkgs; [ libGL vulkan-loader libnotify pipewire libpulseaudio libsecret pciutils ]))
        ];
        dontBuild = true;
        dontWrapGApps = true;
        installPhase = ''
          runHook preInstall
          mkdir -p $out/libexec/terminal-browser
          cp -r . $out/libexec/terminal-browser/
          ln -sf ${lib.getLib pkgs.vulkan-loader}/lib/libvulkan.so.1 $out/libexec/terminal-browser/electron/libvulkan.so.1
          runHook postInstall
        '';
        preFixup = ''
          makeWrapper $out/libexec/terminal-browser/bin/terminal-browser $out/bin/terminal-browser \
            "''${gappsWrapperArgs[@]}" \
            --set TERMINAL_BROWSER_NO_TELEMETRY 1
        '';
      });

      # Single declarative source of truth for MCP servers: Claude loads it via --mcp-config,
      # pi reads it as its user-level mcp.json - both take the same mcpServers shape.
      mcpConfig = pkgs.writeText "mcp.json" (builtins.toJSON {
        mcpServers = {
          # --isolated keeps Playwright's profile out of the read-only store.
          # --viewport-size so a screenshot comes out the same size in every
          # session rather than at whatever the browser happened to open at - and
          # so nothing has to resize a tab before it has one, which is its own
          # small trap. Browsers come from dev.nix, which points every
          # playwright on the machine at the set this package already uses.
          playwright = {
            command = "${pkgs.playwright-mcp}/bin/playwright-mcp";
            args = [ "--headless" "--isolated" "--viewport-size" "1440x900" ];
          };
          context7 = { command = "${pkgs.context7-mcp}/bin/context7-mcp"; args = [ ]; };

          # Playwright answers what the DOM says, which for a game drawing into one canvas
          # is nothing at all. This one answers why a frame took 40ms: performance traces,
          # CPU throttling, console and network. Playwright's patched Chrome is passed because the
          # Chrome puppeteer would otherwise fetch is dynamically linked against libraries
          # on no path here - the same trap dev.nix documents for Playwright's browsers.
          chrome-devtools = {
            command = "${chrome-devtools-mcp}/bin/chrome-devtools-mcp";
            args = [
              "--headless"
              "--isolated"
              "--executablePath=${pkgs.playwright-driver.browsers}/chromium-${pkgs.playwright-driver.browsersJSON.chromium.revision}/chrome-linux64/chrome"
              "--viewport=1440x900"
              "--usageStatistics=false"
            ];
          };
        };
      });

      # Own skills stay out-of-store links, so edits apply without a rebuild; one per skill, since
      # terminal-browser and Claude's claude.ai sync write into the same folders.
      ownSkills = lib.concatMap
        (name: map
          (dir: lib.nameValuePair "${dir}/${name}" { source = dotfile "skills/${name}"; })
          [ ".claude/skills" ".agents/skills" ])
        (builtins.attrNames
          (lib.filterAttrs (_: type: type == "directory") (builtins.readDir ../config/skills)));

      # The skills mattpocock's Claude plugin ships, taken from its own manifest.
      mattpocockSkills = map (lib.removePrefix "./skills/")
        (lib.importJSON "${inputs.mattpocock-skills}/.claude-plugin/plugin.json").skills;

      # Wrap claude so every launch loads the Nix-managed servers; merges with project .mcp.json.
      # =form is required: --mcp-config is variadic and the space form swallows the subcommand.
      claude = pkgs.writeShellScriptBin "claude" ''
        exec ${claude-code}/bin/claude --mcp-config=${mcpConfig} "$@"
      '';

      # Notification hook in settings.json: pings Telegram when Claude goes idle or asks for permission.
      claude-notify = pkgs.writeShellApplication {
        name = "claude-notify";
        runtimeInputs = [ pkgs.curl pkgs.jq pkgs.coreutils ];
        text = builtins.readFile ../scripts/claude-notify.sh;
      };

      # GUI testing for agents: the app runs in a contained headless umbriel and takes input over wayvnc.
      offscreen = pkgs.writeShellApplication {
        name = "offscreen";
        runtimeInputs = with pkgs; [ umbriel wayvnc python3Packages.vncdotool grim wlr-randr dbus util-linux procps gnugrep coreutils ];
        text = builtins.readFile ../scripts/offscreen.sh;
      };
    in
    {
      imports = [ inputs.agent-skills.homeManagerModules.default ];

      # Third-party skills, copied into the store from pinned inputs; own skills stay on ownSkills.
      # ~/.agents/skills is the folder pi reads; Claude Code reads only its own.
      programs.agent-skills = {
        enable = true;
        sources = {
          mattpocock = { path = inputs.mattpocock-skills; subdir = "skills"; };
          pixijs = { path = inputs.pixijs-skills; subdir = "skills"; };
          karpathy = { path = inputs.karpathy-skills; subdir = "skills"; };
          frontend-design = { path = inputs.claude-plugins-official; subdir = "plugins/frontend-design/skills"; };
        };
        skills.enableAll = [ "pixijs" "karpathy" "frontend-design" ];
        # Explicit, so mattpocock's nested categories install flat, the way Claude Code looks for them.
        skills.explicit = lib.listToAttrs
          (map (path: lib.nameValuePair (baseNameOf path) { from = "mattpocock"; inherit path; })
            (lib.remove "engineering/code-review" mattpocockSkills)) // {
          # Renamed, since Claude Code bundles a /code-review of its own.
          mattpocock-code-review = {
            from = "mattpocock";
            path = "engineering/code-review";
            transform = { original, ... }:
              builtins.replaceStrings [ "name: code-review\n" ] [ "name: mattpocock-code-review\n" ] original;
          };
        };
        # link is per-file home.file links: the default rsync --delete would own the whole folder.
        targets = {
          claude = { enable = true; dest = ".claude/skills"; structure = "link"; };
          agents = { enable = true; dest = ".agents/skills"; structure = "link"; };
        };
      };

      # ln -sf tolerates Claude Code overwriting settings.json at runtime; home.file would collide.
      home.activation.claudeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run mkdir -p "$HOME/.claude"
        run ln -sf "${dotfiles}/claude/settings.json" "$HOME/.claude/settings.json"
      '';

      xdg.configFile."opencode/AGENTS.md".source = instructions;

      home.file = lib.listToAttrs ownSkills // {
        ".claude/CLAUDE.md".source = instructions;
        ".claude/keybindings.json".source = dotfile "claude/keybindings.json";

        # pi writes settings.json through the link, so the out-of-store symlink survives its rewrites.
        ".pi/agent/settings.json".source = dotfile "pi/settings.json";
        ".pi/agent/keybindings.json".source = dotfile "pi/keybindings.json";
        ".pi/agent/AGENTS.md".source = instructions;
        ".pi/agent/extensions".source = dotfile "pi/extensions";
        # Read-only, so `pi mcp add` and /mcp's saved toggles fail - add servers to mcpConfig instead.
        ".pi/agent/mcp.json".source = mcpConfig;
      };

      home.packages = with pkgs; [
        claude # wrapped claude-code with --mcp-config
        claude-notify
        offscreen
        playwright-mcp # bundles its own NixOS chromium
        context7-mcp
        chrome-devtools-mcp
        terminal-browser # the terminal-browser Claude plugin in settings.json runs it from PATH

        pi-latest
        opencode-latest
        antigravity-cli
      ];

      programs.fish.shellAliases.c = "claude";
    };
}
