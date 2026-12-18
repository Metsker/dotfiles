{
  flake.modules.nixos.base = {
    programs.steam.enable = true;

    environment.sessionVariables.PROTON_ENABLE_WAYLAND = "1";
    # Global HUD; desktop apps opt out in MangoHud.conf.
    environment.sessionVariables.MANGOHUD = "1";
  };

  flake.modules.homeManager.metsker =
    {
      lib,
      pkgs,
      dotfile,
      ...
    }:
    {
      home.packages = with pkgs; [
        mangohud
        openmw
        prismlauncher
        faugus-launcher
        vintagestory
        osu-lazer-bin
      ];

      # Steam's container strips PATH and injects pressure-vessel libs/overlay.
      home.file.".local/bin/steam-openmw".source = lib.getExe (
        pkgs.writeShellApplication {
          name = "steam-openmw";
          runtimeInputs = [ pkgs.openmw ];
          text = ''
            unset LD_LIBRARY_PATH LD_PRELOAD
            exec openmw
          '';
        }
      );

      xdg.configFile.MangoHud.source = dotfile "MangoHud";
    };
}
