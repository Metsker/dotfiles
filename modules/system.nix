{
  flake.modules.nixos.base = { pkgs, ... }: {
    boot.loader.systemd-boot.enable = true;
    boot.loader.systemd-boot.configurationLimit = 5;
    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.timeout = 1;

    boot.tmp.cleanOnBoot = true;

    boot.plymouth = {
      enable = true;
      theme = "seal_3";
      themePackages = [ (pkgs.adi1090x-plymouth-themes.override { selected_themes = [ "seal_3" ]; }) ];
    };

    boot.kernelParams = [ "quiet" ];
    boot.consoleLogLevel = 3;

    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
    nix.settings.auto-optimise-store = true;

    nixpkgs.config.allowUnfree = true;

    programs.nh = {
      enable = true;
      flake = "/home/metsker/dotfiles";
      clean = {
        enable = true;
        extraArgs = "--keep 3 --keep-since 7d";
      };
    };

    networking.networkmanager.enable = true;

    time.timeZone = "Europe/Kaliningrad";

    i18n.defaultLocale = "en_US.UTF-8";

    i18n.extraLocaleSettings = {
      LC_ADDRESS = "en_GB.UTF-8";
      LC_IDENTIFICATION = "en_GB.UTF-8";
      LC_MEASUREMENT = "en_GB.UTF-8";
      LC_MONETARY = "en_GB.UTF-8";
      LC_NAME = "en_GB.UTF-8";
      LC_NUMERIC = "en_GB.UTF-8";
      LC_PAPER = "en_GB.UTF-8";
      LC_TELEPHONE = "en_GB.UTF-8";
      LC_TIME = "en_GB.UTF-8";
    };

    environment.systemPackages = [ pkgs.wget ];

    programs.ssh.startAgent = true;

    system.stateVersion = "26.05";
  };

  flake.modules.homeManager.metsker = {
    home.stateVersion = "26.05";
  };
}
