{
  flake.modules.nixos.base = { pkgs, ... }: {
    programs.dconf.enable = true;
    gtk.iconCache.enable = true;

    fonts.packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      noto-fonts
      noto-fonts-color-emoji
      noto-fonts-cjk-sans
    ];
  };

  flake.modules.homeManager.metsker = { pkgs, ... }:
    let
      gtkCss = ''
        @import url("noctalia.css");

        * { border-radius: 0; }
        radio, scale slider, .circular, avatar { border-radius: 100%; }
      '';
    in
    {
      home.file.".local/share/fonts/JetBrainsMono".source =
        "${pkgs.nerd-fonts.jetbrains-mono}/share/fonts/truetype/NerdFonts/JetBrainsMono";

      home.pointerCursor = {
        enable = true;
        name = "Adwaita";
        package = pkgs.adwaita-icon-theme;
        size = 24;
        gtk.enable = true;
        x11.enable = true;
      };

      gtk = {
        enable = true;
        font = {
          name = "JetBrainsMono Nerd Font";
          size = 11;
          package = pkgs.nerd-fonts.jetbrains-mono;
        };
        theme = {
          name = "adw-gtk3-dark";
          package = pkgs.adw-gtk3;
        };
        iconTheme = {
          name = "Colloid-Dark";
          package = pkgs.colloid-icon-theme;
        };
        gtk3.extraCss = gtkCss;
        gtk4.extraCss = gtkCss;
      };

      qt = {
        enable = true;
        platformTheme.name = "kde";
        style = {
          name = "darkly";
          package = pkgs.darkly;
        };

        kde.settings = {
          kdeglobals = {
            General = {
              font = "JetBrainsMono Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1";
              fixed = "JetBrainsMono Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1";
              menuFont = "JetBrainsMono Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1";
              toolBarFont = "JetBrainsMono Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1";
              smallestReadableFont = "JetBrainsMono Nerd Font,9,-1,5,400,0,0,0,0,0,0,0,0,0,0,1";
            };
            WM.activeFont = "JetBrainsMono Nerd Font,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1";
            Icons.Theme = "Colloid-Dark";
          };
          darklyrc.Common.CornerRadius = 1;
        };
      };

      home.packages = [ pkgs.kdePackages.breeze-icons ];

      xdg.desktopEntries.systemsettings = {
        name = "System Settings";
        exec = "systemsettings";
        noDisplay = true;
      };
    };
}
