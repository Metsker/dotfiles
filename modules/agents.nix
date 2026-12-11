{ inputs, ... }:

{
  flake.modules.nixos.base.nix.settings = {
    extra-substituters = [ "https://claude-code.cachix.org" ];
    extra-trusted-public-keys = [ "claude-code.cachix.org-1:YeXf2aNu7UTX8Vwrze0za1WEDS+4DuI2kVeWEE4fsRk=" ];
  };

  flake.modules.homeManager.metsker = { config, lib, pkgs, dotfile, ... }:
    let
      dotfiles = "${config.home.homeDirectory}/dotfiles/config";

      claude-code = inputs.claude-code.packages.${pkgs.stdenv.hostPlatform.system}.default;
      opencode-latest = inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.default;
      pi-latest = inputs.pi-nix.packages.${pkgs.stdenv.hostPlatform.system}.default;
      instructions = dotfile "AGENTS.md";

      # Self-bundled npm tarball; drop for pkgs.chrome-devtools-mcp once NixOS/nixpkgs#586799 lands.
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

      # Patched release tarball; bump version + hash here instead of self-updating.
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
        # Dlopened by Chromium, invisible to autoPatchelf.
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

      mcpConfig = pkgs.writeText "mcp.json" (builtins.toJSON {
        mcpServers = {
          # --isolated keeps profile out of store; fixed viewport for consistent screenshots.
          playwright = {
            command = "${pkgs.playwright-mcp}/bin/playwright-mcp";
            args = [ "--headless" "--isolated" "--viewport-size" "1440x900" ];
          };
          context7 = { command = "${pkgs.context7-mcp}/bin/context7-mcp"; args = [ ]; };

          # Reuse Playwright's patched NixOS Chromium instead of Puppeteer's download.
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

      # Per-skill out-of-store links so third-party tools can share the folders.
      ownSkills = lib.concatMap
        (name: map
          (dir: lib.nameValuePair "${dir}/${name}" { source = dotfile "skills/${name}"; })
          [ ".claude/skills" ".agents/skills" ])
        (builtins.attrNames
          (lib.filterAttrs (_: type: type == "directory") (builtins.readDir ../config/skills)));

      mattpocockSkills = map (lib.removePrefix "./skills/")
        (lib.importJSON "${inputs.mattpocock-skills}/.claude-plugin/plugin.json").skills;

      # =form required: --mcp-config is variadic and eats the subcommand otherwise.
      claude = pkgs.writeShellScriptBin "claude" ''
        exec ${claude-code}/bin/claude --mcp-config=${mcpConfig} "$@"
      '';

      claude-notify = pkgs.writeShellApplication {
        name = "claude-notify";
        runtimeInputs = [ pkgs.curl pkgs.jq pkgs.coreutils ];
        text = builtins.readFile ../scripts/claude-notify.sh;
      };

      offscreen = pkgs.writeShellApplication {
        name = "offscreen";
        runtimeInputs = with pkgs; [ umbriel wayvnc python3Packages.vncdotool grim wlr-randr dbus util-linux procps gnugrep coreutils ];
        text = builtins.readFile ../scripts/offscreen.sh;
      };
    in
    {
      imports = [ inputs.agent-skills.homeManagerModules.default ];

      programs.agent-skills = {
        enable = true;
        sources = {
          mattpocock = { path = inputs.mattpocock-skills; subdir = "skills"; };
          pixijs = { path = inputs.pixijs-skills; subdir = "skills"; };
          karpathy = { path = inputs.karpathy-skills; subdir = "skills"; };
          frontend-design = { path = inputs.claude-plugins-official; subdir = "plugins/frontend-design/skills"; };
        };
        skills.enableAll = [ "pixijs" "karpathy" "frontend-design" ];
        # Flatten mattpocock's nested categories for Claude Code.
        skills.explicit = lib.listToAttrs
          (map (path: lib.nameValuePair (baseNameOf path) { from = "mattpocock"; inherit path; })
            (lib.remove "engineering/code-review" mattpocockSkills)) // {
          # Renamed to avoid colliding with Claude Code's built-in /code-review.
          mattpocock-code-review = {
            from = "mattpocock";
            path = "engineering/code-review";
            transform = { original, ... }:
              builtins.replaceStrings [ "name: code-review\n" ] [ "name: mattpocock-code-review\n" ] original;
          };
        };
        # Per-file links; default rsync --delete would wipe unmanaged skills.
        targets = {
          claude = { enable = true; dest = ".claude/skills"; structure = "link"; };
          agents = { enable = true; dest = ".agents/skills"; structure = "link"; };
        };
      };

      # ln -sf survives Claude Code rewriting settings.json at runtime.
      home.activation.claudeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run mkdir -p "$HOME/.claude"
        run ln -sf "${dotfiles}/claude/settings.json" "$HOME/.claude/settings.json"
      '';

      xdg.configFile."opencode/AGENTS.md".source = instructions;

      home.file = lib.listToAttrs ownSkills // {
        ".claude/CLAUDE.md".source = instructions;
        ".claude/keybindings.json".source = dotfile "claude/keybindings.json";

        ".gemini/settings.json".source = dotfile "gemini/settings.json";
        ".gemini/AGENTS.md".source = instructions;
        ".gemini/config/AGENTS.md".source = instructions;
        # Read-only store link; edit mcpConfig instead of `agy mcp add`.
        ".gemini/config/mcp_config.json".source = mcpConfig;

        ".pi/agent/settings.json".source = dotfile "pi/settings.json";
        ".pi/agent/keybindings.json".source = dotfile "pi/keybindings.json";
        ".pi/agent/AGENTS.md".source = instructions;
        ".pi/agent/extensions".source = dotfile "pi/extensions";
        # Read-only store link; edit mcpConfig instead of `pi mcp add`.
        ".pi/agent/mcp.json".source = mcpConfig;
      };

      home.packages = with pkgs; [
        claude
        claude-notify
        offscreen
        terminal-browser

        pi-latest
        opencode-latest
        antigravity-cli
      ];

      programs.fish.shellAliases = {
        c = "claude";
        o = "opencode";
        a = "agy";
      };
    };
}
