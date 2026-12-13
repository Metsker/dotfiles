{
  flake.modules.nixos.base = {
    programs.steam.enable = true;

    environment.sessionVariables.PROTON_ENABLE_WAYLAND = "1";
    # Global HUD; desktop apps opt out in MangoHud.conf.
    environment.sessionVariables.MANGOHUD = "1";
  };

  flake.modules.homeManager.metsker = { lib, pkgs, dotfile, ... }: {
    home.packages = with pkgs; [
      mangohud
      openmw
      prismlauncher
      lutris
      umu-launcher # required by Lutris for Proton
      vintagestory
      osu-lazer-bin
    ];

    # Scanned by both Steam and Lutris.
    home.file.".local/share/Steam/compatibilitytools.d/${pkgs.proton-ge-bin.version}".source =
      pkgs.proton-ge-bin.steamcompattool;

    # Steam's container strips PATH and injects pressure-vessel libs/overlay.
    home.file.".local/bin/steam-openmw".source = lib.getExe (pkgs.writeShellApplication {
      name = "steam-openmw";
      runtimeInputs = [ pkgs.openmw ];
      text = ''
        unset LD_LIBRARY_PATH LD_PRELOAD
        exec openmw
      '';
    });

    xdg.configFile.MangoHud.source = dotfile "MangoHud";
  };
}
