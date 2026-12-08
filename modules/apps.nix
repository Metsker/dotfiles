{ inputs, ... }:

# Everyday desktop applications: browser, media, chat, art, notes.
# The ones that carry real weight of their own live next door - vpn.nix, agents.nix,
# webapps.nix, gaming.nix, and the file manager in files.nix.
{
  flake.modules.nixos.base = { pkgs, lib, ... }: {
    # openFirewall punches 53317 tcp+udp; the firewall is on by default, and without
    # that hole discovery finds nothing and an incoming transfer never connects.
    programs.localsend = {
      enable = true;
      openFirewall = true;
    };

    environment.systemPackages = with pkgs; [
      unzip
      zip
      p7zip # engrampa shells out to 7z for 7z/zip-with-password archives
      unar # engrampa shells out to lsar/unar for rar
      btop
    ];

    # mkBefore so pc's VA-API wrapper further down wraps the patched discord.
    nixpkgs.overlays = lib.mkBefore [
      # Not in nixpkgs; pkgs.helium for both the browser below and webapps.nix.
      inputs.helium.overlays.default

      # 1.0.171 finds its modules only through build_info.json's localModulesRoot; drop once nixos-unstable carries NixOS/nixpkgs#596428 (merged 2026-12-02).
      (final: prev: {
        discord = prev.discord.override {
          unwrappedDiscord = prev.discord.unwrappedDiscord.overrideAttrs (old: {
            nativeBuildInputs = old.nativeBuildInputs ++ [ final.jq ];
            postInstall = (old.postInstall or "") + ''
              for app in $out/opt/*/; do
                jq --arg root "''${app}modules" '. + { disableUpdater: true, localModulesRoot: $root }' \
                  "$app/resources/build_info.json" > build_info.json
                install -m444 build_info.json "$app/resources/build_info.json"
              done
            '';
          });
        };
      })
    ];
  };

  # NVIDIA-only fixes, so t490's Intel GPU keeps the dmabuf renderer and hardware decode.
  flake.modules.nixos.pc.nixpkgs.overlays = [
    (final: prev: {
      # Telegram's miniapp webview dies with "Error 71 (Protocol error)" on NVIDIA - webkitgtk's
      # dmabuf renderer cannot import NVIDIA's buffers into this wlroots session.
      # Drop once that renderer survives an NVIDIA wlroots session.
      telegram-desktop = prev.telegram-desktop.overrideAttrs (old: {
        qtWrapperArgs = old.qtWrapperArgs ++ [ "--set" "WEBKIT_DISABLE_DMABUF_RENDERER" "1" ];
      });

      # Discord reads its VA surfaces without syncing, so nvidia-vaapi-driver 0.0.18 hands it stale
      # frames and streams stutter; software decode here only. Drop after the next Discord update (#455 was fixed in Discord's Electron, not the driver).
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

  flake.modules.homeManager.metsker = { config, pkgs, ... }:
    let
      # The dev build is the daily browser: it reads ~/dev/teal/data in place.
      teal = "${config.home.homeDirectory}/dev/teal/build/teal";
      # Named for the window's app_id, so launchers and the bar match its windows to this entry.
      browser = "teal.desktop";
    in
    {
      imports = [ inputs.zen-browser.homeModules.default ];

      xdg.desktopEntries.teal = {
        name = "Teal";
        genericName = "Web Browser";
        exec = "${teal} %u";
        icon = "web-browser";
        categories = [ "Network" "WebBrowser" ];
        mimeType = [ "text/html" "application/xhtml+xml" "x-scheme-handler/http" "x-scheme-handler/https" ];
        actions = {
          new-window = { name = "New Window"; exec = "${teal} --new-window"; };
          private = { name = "New Private Window"; exec = "${teal} --private"; };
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
          # Default 2 (auto) only picks the portal when sandboxed; 1 forces it, so uploads get the portal picker.
          "widget.use-xdg-desktop-portal.file-picker" = 1;
        };
      };

      home.packages = with pkgs; [
        helium
        engrampa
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

        "application/zip" = "engrampa.desktop";
        "application/x-7z-compressed" = "engrampa.desktop";
        "application/vnd.rar" = "engrampa.desktop";
        "application/x-tar" = "engrampa.desktop";
        "application/x-compressed-tar" = "engrampa.desktop";
        "application/x-xz-compressed-tar" = "engrampa.desktop";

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
