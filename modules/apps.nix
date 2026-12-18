{ inputs, ... }:

{
  flake.modules.nixos.base = { pkgs, ... }: {
    programs.localsend = {
      enable = true;
      openFirewall = true;
    };

    environment.systemPackages = with pkgs; [
      unzip
      zip
      btop
    ];

    nixpkgs.overlays = [ inputs.helium.overlays.default ];
  };

  flake.modules.nixos.pc.nixpkgs.overlays = [
    (final: prev: {
      # Fix WebKitGTK dmabuf Protocol error 71 on NVIDIA; drop once fixed on wlroots.
      telegram-desktop = final.symlinkJoin {
        name = "telegram-desktop-${prev.telegram-desktop.version}";
        paths = [ prev.telegram-desktop ];
        nativeBuildInputs = [ final.makeWrapper ];
        postBuild = ''
          rm $out/bin/Telegram
          makeWrapper ${prev.telegram-desktop}/bin/Telegram $out/bin/Telegram \
            --set WEBKIT_DISABLE_DMABUF_RENDERER 1
          # Point D-Bus activation at the wrapped binary too.
          rm -rf $out/share/dbus-1
          mkdir -p $out/share/dbus-1/services
          substitute ${prev.telegram-desktop}/share/dbus-1/services/org.telegram.desktop.service \
            $out/share/dbus-1/services/org.telegram.desktop.service \
            --replace-fail "${prev.telegram-desktop}" "$out"
        '';
        inherit (prev.telegram-desktop) meta;
      };

      # Avoid stale VA-API frames on NVIDIA; drop after next Discord Electron update.
      discord = final.symlinkJoin {
        name = "discord-${prev.discord.version}";
        paths = [ prev.discord ];
        nativeBuildInputs = [ final.makeWrapper ];
        postBuild = ''
          rm $out/bin/Discord $out/bin/discord
          makeWrapper ${prev.discord}/bin/Discord $out/bin/Discord --set LIBVA_DRIVER_NAME none
          ln -s $out/bin/Discord $out/bin/discord
        '';
        inherit (prev.discord) meta;
      };
    })
  ];

  flake.modules.homeManager.metsker =
    { config, pkgs, ... }:
    let
      teal = "${config.home.homeDirectory}/dev/teal/build/teal";
      browser = "teal.desktop";
    in
    {
      imports = [ inputs.zen-browser.homeModules.default ];

      xdg.desktopEntries.teal = {
        name = "Teal";
        genericName = "Web Browser";
        exec = "${teal} %u";
        icon = "web-browser";
        categories = [
          "Network"
          "WebBrowser"
        ];
        mimeType = [
          "text/html"
          "application/xhtml+xml"
          "x-scheme-handler/http"
          "x-scheme-handler/https"
        ];
        actions = {
          new-window = {
            name = "New Window";
            exec = "${teal} --new-window";
          };
          private = {
            name = "New Private Window";
            exec = "${teal} --private";
          };
        };
      };

      programs.zen-browser = {
        enable = true;
        profiles.default.settings = {
          "toolkit.legacyUserProfileCustomizations.stylesheets" = false;
          "zen.theme.content-element-separation" = 0;
          "zen.view.experimental-no-window-controls" = true;
          "zen.widget.linux.transparency" = false;
          "browser.tabs.allow_transparent_browser" = true;
          "browser.tabs.hoverPreview.enabled" = true;
          # Force portal picker outside sandbox (default 2 is auto).
          "widget.use-xdg-desktop-portal.file-picker" = 1;
        };
      };

      home.packages = with pkgs; [
        helium
        imv
        mpv
        ffmpeg
        imagemagick
        telegram-desktop
        discord
        krita
        photocraft
        blender
        spotify
      ];

      xdg.mimeApps.defaultApplications = {
        "text/html" = browser;
        "application/xhtml+xml" = browser;
        "x-scheme-handler/http" = browser;
        "x-scheme-handler/https" = browser;
        "x-scheme-handler/about" = browser;
        "x-scheme-handler/unknown" = browser;

        "image/png" = "imv-dir.desktop";
        "image/jpeg" = "imv-dir.desktop";
        "image/gif" = "imv-dir.desktop";
        "image/webp" = "imv-dir.desktop";
        "image/bmp" = "imv-dir.desktop";
        "image/tiff" = "imv-dir.desktop";
        "image/svg+xml" = "imv-dir.desktop";
        "image/avif" = "imv-dir.desktop";
        "image/heif" = "imv-dir.desktop";
        "video/mp4" = "mpv.desktop";
        "video/webm" = "mpv.desktop";
        "video/x-matroska" = "mpv.desktop";
        "video/quicktime" = "mpv.desktop";
        "video/x-msvideo" = "mpv.desktop";
        "video/mpeg" = "mpv.desktop";
      };
    };
}
