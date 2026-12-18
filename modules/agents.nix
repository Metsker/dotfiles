{ inputs, ... }:

let
  agent = "agy";
in
{
  flake.modules.nixos.base = {
    environment.sessionVariables.AGENT = agent;
    nix.settings = {
      extra-substituters = [ "https://cache.numtide.com" ];
      extra-trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
    };
  };

  flake.modules.homeManager.metsker =
    {
      config,
      lib,
      pkgs,
      dotfile,
      ...
    }:
    let
      llm-agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
      linkTo =
        source: paths:
        lib.genAttrs paths (_: {
          inherit source;
        });

      skillDirs = {
        agents = ".agents/skills";
        antigravity = ".gemini/config/skills";
      };

      mcpConfig =
        let
          # Self-bundled npm tarball; drop for pkgs.chrome-devtools-mcp once NixOS/nixpkgs#586799 lands.
          chromeDevtoolsMcp = pkgs.fetchzip {
            url = "https://registry.npmjs.org/chrome-devtools-mcp/-/chrome-devtools-mcp-1.13.0.tgz";
            hash = "sha256-Tq62vmf6Z2OxG7cQ+PYuI5OYrBVeUbfkGGPXFrhb3L8=";
          };
        in
        pkgs.writeText "mcp.json" (
          builtins.toJSON {
            mcpServers = {
              # --isolated keeps profile out of store; fixed viewport for consistent screenshots.
              playwright = {
                command = "${pkgs.playwright-mcp}/bin/playwright-mcp";
                args = [
                  "--headless"
                  "--isolated"
                  "--viewport-size"
                  "1440x900"
                ];
              };
              context7 = {
                command = "${pkgs.context7-mcp}/bin/context7-mcp";
                args = [ ];
              };
              # Reuse Playwright's patched NixOS Chromium instead of Puppeteer's download.
              chrome-devtools = {
                command = "${pkgs.nodejs}/bin/node";
                args = [
                  "${chromeDevtoolsMcp}/out/Default/gen/src/bin/chrome-devtools-mcp.js"
                  "--headless"
                  "--isolated"
                  "--executablePath=${pkgs.playwright-driver.browsers}/chromium-${pkgs.playwright-driver.browsersJSON.chromium.revision}/chrome-linux64/chrome"
                  "--viewport=1440x900"
                  "--usageStatistics=false"
                ];
              };
            };
          }
        );

      # Per-skill out-of-store links so third-party tools can share the folders.
      ownSkills = lib.listToAttrs (
        lib.concatMap
          (
            name:
            map (dir: lib.nameValuePair "${dir}/${name}" { source = dotfile "skills/${name}"; }) (
              lib.attrValues skillDirs
            )
          )
          (builtins.attrNames (lib.filterAttrs (_: t: t == "directory") (builtins.readDir ../config/skills)))
      );
    in
    {
      imports = [ inputs.agent-skills.homeManagerModules.default ];

      programs.agent-skills = {
        enable = true;
        sources = {
          mattpocock = {
            path = inputs.mattpocock-skills;
            subdir = "skills";
          };
          pixijs = {
            path = inputs.pixijs-skills;
            subdir = "skills";
          };
          karpathy = {
            path = inputs.karpathy-skills;
            subdir = "skills";
          };
          frontend-design = {
            path = inputs.claude-plugins-official;
            subdir = "plugins/frontend-design/skills";
          };
          modern-web-guidance = {
            path = inputs.modern-web-guidance;
            subdir = "skills";
          };
        };
        skills = {
          enableAll = [
            "pixijs"
            "karpathy"
            "frontend-design"
          ];
          # Pick only modern-web-guidance from the repo, skipping chrome-extensions.
          enable = [ "modern-web-guidance" ];
          # Flatten mattpocock's nested categories.
          explicit =
            let
              paths = map (lib.removePrefix "./skills/") (lib.importJSON "${inputs.mattpocock-skills}/.claude-plugin/plugin.json")
              .skills;
            in
            lib.listToAttrs (
              map (
                path:
                lib.nameValuePair (baseNameOf path) {
                  from = "mattpocock";
                  inherit path;
                }
              ) (lib.remove "engineering/code-review" paths)
            )
            // {
              # Renamed to avoid colliding with built-in /code-review commands.
              mattpocock-code-review = {
                from = "mattpocock";
                path = "engineering/code-review";
                transform =
                  { original, ... }:
                  builtins.replaceStrings [ "name: code-review\n" ] [ "name: mattpocock-code-review\n" ] original;
              };
            };
        };
        # Per-file links; default rsync --delete would wipe unmanaged skills.
        targets = lib.mapAttrs (_: dest: {
          enable = true;
          inherit dest;
          structure = "link";
        }) skillDirs;
      };

      # ln -sf survives agents atomically rewriting runtime config files.
      home.activation.agentRuntimeConfigs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        cfg="${config.home.homeDirectory}/dotfiles/config"
        run mkdir -p "$HOME/.config/opencode" "$HOME/.gemini/antigravity-cli" "$HOME/.gemini/config"
        run ln -sf "$cfg/opencode/opencode.json" "$HOME/.config/opencode/opencode.json"
        run ln -sf "$cfg/agy/settings.json" "$HOME/.gemini/antigravity-cli/settings.json"
        run ln -sf "$cfg/agy/config.json" "$HOME/.gemini/config/config.json"
      '';

      home.file =
        ownSkills
        // linkTo (dotfile "AGENTS.md") [
          ".config/opencode/AGENTS.md"
          ".gemini/AGENTS.md"
          ".gemini/config/AGENTS.md"
          ".pi/agent/AGENTS.md"
        ]
        # Read-only store links; edit mcpConfig instead of `pi mcp add` / `agy mcp add`.
        // linkTo mcpConfig [
          ".gemini/config/mcp_config.json"
          ".pi/agent/mcp.json"
        ]
        // {
          ".gemini/antigravity-cli/keybindings.json".source = dotfile "agy/keybindings.json";
          ".gemini/settings.json".source = dotfile "gemini/settings.json";
          ".pi/agent/settings.json".source = dotfile "pi/settings.json";
          ".pi/agent/keybindings.json".source = dotfile "pi/keybindings.json";
          ".pi/agent/extensions".source = dotfile "pi/extensions";
        };

      home.packages = with pkgs; [
        # Force Kitty graphics; monstar and herdr don't answer XTVERSION as kitty/Ghostty.
        (writeShellScriptBin "agy" ''
          AGY_CLI_GRAPHICS="''${AGY_CLI_GRAPHICS:-kitty}" exec ${llm-agents.antigravity-cli}/bin/agy "$@"
        '')
        (writeShellApplication {
          name = "tg-notify";
          runtimeInputs = [
            curl
            jq
            coreutils
          ];
          text = builtins.readFile ../scripts/tg-notify.sh;
        })
        (writeShellApplication {
          name = "offscreen";
          runtimeInputs = [
            umbriel
            wayvnc
            python3Packages.vncdotool
            grim
            wlr-randr
            dbus
            pulseaudio
            util-linux
            procps
            gnugrep
            coreutils
          ];
          text = builtins.readFile ../scripts/offscreen.sh;
        })

        llm-agents.pi
        llm-agents.qmd
        llm-agents.opencode
      ];

      programs.fish.shellAliases = {
        o = "opencode";
        a = "agy";
      };
    };
}
