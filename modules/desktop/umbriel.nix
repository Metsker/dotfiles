{
  flake.modules.nixos.base = { config, ... }: {
    programs.umbriel.enable = true;

    # Included by config.toml as hosts/$HOSTNAME.toml.
    environment.sessionVariables.HOSTNAME = config.networking.hostName;

    # Keep umbriel's screencast portal; use luciole for file dialogs.
    xdg.portal.config.umbriel."org.freedesktop.impl.portal.FileChooser" = "luciole";
  };

  flake.modules.homeManager.metsker = { dotfile, ... }: {
    xdg.configFile.umbriel.source = dotfile "umbriel";
    xdg.configFile.xdg-desktop-portal-umbriel.source = dotfile "xdg-desktop-portal-umbriel";
  };
}
