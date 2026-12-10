{ config, inputs, ... }:

{
  flake.modules.nixos.base = {
    imports = [ inputs.home-manager.nixosModules.home-manager ];

    users.users.metsker = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
    };

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "backup";
      users.metsker.imports = [ config.flake.modules.homeManager.metsker ];
    };
  };

  flake.modules.homeManager.metsker = { config, ... }: {
    home.username = "metsker";
    home.homeDirectory = "/home/metsker";

    # Out-of-store symlink to config/<path>.
    _module.args.dotfile = path:
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/config/${path}";

    xdg.mimeApps.enable = true;

    # Point Steam desktop shortcuts where the launcher scans.
    xdg.userDirs = {
      enable = true;
      desktop = "${config.home.homeDirectory}/.local/share/applications";
    };
  };
}
