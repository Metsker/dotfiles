{ inputs, ... }:

{
  flake.modules.nixos.base = { config, pkgs, ... }: {
    imports = [ inputs.umbriel.nixosModules.default ];

    programs.umbriel.enable = true;
    programs.umbriel.package = pkgs.umbriel;

    # Included by config.toml as hosts/$HOSTNAME.toml.
    environment.sessionVariables.HOSTNAME = config.networking.hostName;

    # Expose pkgs.umbriel for script runtimeInputs.
    nixpkgs.overlays = [ inputs.umbriel.overlays.default ];

    # Keep umbriel's screencast portal; use luciole for file dialogs.
    xdg.portal.config.umbriel."org.freedesktop.impl.portal.FileChooser" = "luciole";
  };

  flake.modules.homeManager.metsker = { dotfile, ... }: {
    xdg.configFile.umbriel.source = dotfile "umbriel";
    xdg.configFile.xdg-desktop-portal-umbriel.source = dotfile "xdg-desktop-portal-umbriel";
  };
}
