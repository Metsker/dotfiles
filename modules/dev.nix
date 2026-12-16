{
  flake.modules.nixos.base = { pkgs, ... }: {
    # Build tiled with Qt6 for dark theming; drop once nixpkgs moves off libsForQt5.
    nixpkgs.overlays = [
      (final: prev: {
        tiled = (prev.tiled.override { libsForQt5 = final.qt6Packages; }).overrideAttrs (old: {
          # wrapQtAppsHook needs qtbase directly for qtPluginPrefix.
          buildInputs = old.buildInputs ++ [ final.qt6Packages.qtbase ];
        });
      })
    ];

    # Use nixpkgs' patched browsers; projects pin playwright@$PLAYWRIGHT_NIX_VERSION.
    environment.sessionVariables = {
      PLAYWRIGHT_BROWSERS_PATH = "${pkgs.playwright-driver.browsers}";
      PLAYWRIGHT_NIX_VERSION = pkgs.playwright-driver.version;
      PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1";
    };
  };

  flake.modules.homeManager.metsker = { pkgs, dotfile, ... }: {
    home.packages = with pkgs; [
      gcc
      gnumake
      ripgrep
      fzf
      fd
      jq
      tealdeer
      tree-sitter
      hyperfine

      nodejs
      bun
      typescript
      python3
      rustc
      cargo
      rustfmt
      rust-analyzer

      nil
      nixpkgs-fmt
      nix-search-tv
      lua-language-server
      stylua

      # Used by Claude Code's typescript-lsp plugin.
      typescript-language-server
      biome

      luau
      luau-lsp

      android-tools

      godot
      tiled
      oxipng
      gifski

      herdr

      # Steam's prebuilt Aseprite CLI (steam-run isolates /tmp); drop if Hydra caches pkgs.aseprite.
      (writeShellApplication {
        name = "aseprite";
        runtimeInputs = [ steam-run ];
        text = ''
          ase="$HOME/.local/share/Steam/steamapps/common/Aseprite/aseprite"
          if [ ! -x "$ase" ]; then
            echo "aseprite: not installed by Steam at $ase" >&2
            exit 1
          fi
          exec steam-run "$ase" "$@"
        '';
      })

      # Tiled only ships MIME types for .tmx/.tsx.
      (writeTextDir "share/mime/packages/tiled-project.xml" ''
        <?xml version="1.0" encoding="UTF-8"?>
        <mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
          <mime-type type="application/x-tiled-project">
            <comment>Tiled project</comment>
            <generic-icon name="application-x-tiled"/>
            <glob pattern="*.tiled-project"/>
            <sub-class-of type="application/json"/>
          </mime-type>
        </mime-info>
      '')
    ];

    xdg.mimeApps.defaultApplications = {
      "application/x-tiled-project" = "org.mapeditor.Tiled.desktop";
    };

    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;
    };

    xdg.configFile."herdr/config.toml".source = dotfile "herdr/config.toml";
    xdg.configFile."herdr/plugins/config/cloudmanic.herdr-plus".source =
      dotfile "herdr/plugins/config/cloudmanic.herdr-plus";
    # Fix agy 1.5.x two-line working footer; drop once upstream agy.toml updates past 2026.10.05.1.
    xdg.configFile."herdr/agent-detection/agy.toml".source =
      dotfile "herdr/agent-detection/agy.toml";

    # Gives herdr's app_id an icon so noctalia skips theme-dir scans.
    xdg.desktopEntries.herdr = {
      name = "herdr";
      exec = "herdr";
      terminal = true;
      icon = "utilities-terminal";
      noDisplay = true;
    };
  };
}
