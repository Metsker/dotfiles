{
  flake.modules.homeManager.metsker = { pkgs, ... }:
    let
      petitplanet = pkgs.writeShellApplication {
        name = "petitplanet";
        runtimeInputs = with pkgs; [
          umu-launcher
          _7zz-rar
          imagemagick
          coreutils
          gnugrep
        ];
        runtimeEnv.PETIT_DEFAULT_PROTON = "${pkgs.proton-ge-bin.steamcompattool}";
        text = builtins.readFile ../scripts/petitplanet.sh;
      };
    in
    {
      home.packages = [ petitplanet ];

      xdg.desktopEntries.petitplanet = {
        name = "Petit Planet";
        comment = "HoYoPlay launcher for Petit Planet (Proton)";
        exec = "petitplanet";
        icon = "petitplanet";
        categories = [ "Game" ];
        terminal = false;
        settings.StartupWMClass = "hyp.exe";
      };
    };
}
