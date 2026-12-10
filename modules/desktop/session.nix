{ inputs, ... }:

{
  flake.modules.nixos.base = { pkgs, ... }: {
    imports = [ inputs.noctalia-greeter.nixosModules.default ];

    nix.settings.extra-substituters = [ "https://noctalia.cachix.org" ];
    nix.settings.extra-trusted-public-keys = [
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];

    services.displayManager.noctalia-greeter.enable = true;

    # Autologin on boot; logging out returns to the greeter.
    services.greetd.settings.initial_session = {
      command = "${pkgs.umbriel}/bin/start-umbriel";
      user = "metsker";
    };

    # Don't wait 90s on logout for Electron apps ignoring SIGTERM.
    systemd.user.settings.Manager.DefaultTimeoutStopSec = "10s";

    # Enable native Wayland in nixpkgs Electron/Chromium wrappers.
    environment.sessionVariables.NIXOS_OZONE_WL = "1";

    xdg.portal.extraPortals = [ inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    # Make Qt apps use the portal instead of KDE's built-in dialog.
    environment.sessionVariables.PLASMA_INTEGRATION_USE_PORTAL = "1";

    programs.gpu-screen-recorder.enable = true;

    # voxtype reads push-to-talk directly from /dev/input.
    users.users.metsker.extraGroups = [ "input" ];
  };

  # Whisper turbo on pc; session var so CLI transcribe matches.
  flake.modules.nixos.pc.environment.sessionVariables.VOXTYPE_ENGINE = "whisper";

  # Vulkan build only includes whisper, not ONNX engines.
  flake.modules.homeManager.pc = { pkgs, ... }: {
    voxtype.package = pkgs.voxtype-vulkan;
  };

  flake.modules.homeManager.metsker = { config, lib, pkgs, dotfile, ... }: {
    imports = [{
      options.voxtype.package = lib.mkOption { type = lib.types.package; default = pkgs.voxtype-onnx; };
    }];

    xdg.configFile.voxtype.source = dotfile "voxtype";

    programs.noctalia = {
      enable = true;
      systemd.enable = true;
    };

    home.file.".local/state/noctalia/settings.toml".source = dotfile "noctalia/settings.toml";

    systemd.user.services.voxtype = {
      Unit = {
        Description = "Voxtype push-to-talk dictation daemon";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${config.voxtype.package}/bin/voxtype daemon";
        Restart = "on-failure";
        RestartSec = 3;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    home.packages = with pkgs; let
      # Compositor query shim used by the tools below.
      wminfo = writeShellApplication {
        name = "wminfo";
        runtimeInputs = [ jq gnused gnugrep coreutils umbriel ];
        text = builtins.readFile ../../scripts/wminfo.sh;
      };
      # Desktop layout with Cyrillic (nixpkgs defaults to phone).
      wvkbd-deskintl = wvkbd.overrideAttrs {
        makeFlags = [ "LAYOUT=deskintl" ];
        # Clamp wl_compositor to 5 for umbriel; drop once wvkbd > 0.21 fixes it.
        postPatch = ''
          substituteInPlace main.c --replace-fail \
            '&wl_compositor_interface, 6)' '&wl_compositor_interface, version < 6 ? version : 6)'
        '';
      };
    in
    [
      wminfo
      config.voxtype.package

      (writeShellApplication {
        name = "screenshot";
        runtimeInputs = [ grim slurp satty wayfreeze wl-clipboard libnotify imagemagick wlr-randr jq wminfo ];
        text = builtins.readFile ../../scripts/screenshot.sh;
      })
      (writeShellApplication {
        name = "colorpicker";
        runtimeInputs = [ wayfreeze hyprpicker ];
        text = builtins.readFile ../../scripts/colorpicker.sh;
      })
      (writeShellApplication {
        name = "textpicker";
        runtimeInputs = [ wayfreeze slurp grim tesseract wl-clipboard libnotify imagemagick wlr-randr jq wminfo ];
        text = builtins.readFile ../../scripts/textpicker.sh;
      })
      (writeShellApplication {
        name = "clipboard";
        runtimeInputs = [ wtype wminfo ];
        text = builtins.readFile ../../scripts/clipboard.sh;
      })
      (writeShellApplication {
        name = "record";
        runtimeInputs = [ config.programs.noctalia.package procps gnused ];
        text = builtins.readFile ../../scripts/record.sh;
      })
      (writeShellApplication {
        name = "voxtype-postprocess";
        runtimeInputs = [ ];
        text = builtins.readFile ../../scripts/voxtype-postprocess.sh;
      })
      wvkbd-deskintl

      hyprpicker
      slurp
      wl-clipboard
      libnotify
    ];
  };
}
