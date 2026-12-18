{ config, inputs, ... }:

{
  flake.modules.nixos.t490 = { pkgs, ... }: {
    imports = [
      ./_t490-hardware.nix
      inputs.disko.nixosModules.disko
    ];

    # Layout for nixos-anywhere; passwordFile is only read at install time.
    disko.devices.disk.main = {
      type = "disk";
      device = "/dev/nvme0n1";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          luks = {
            size = "100%";
            content = {
              type = "luks";
              name = "crypted";
              passwordFile = "/tmp/secret.key";
              settings.allowDiscards = true;
              content = {
                type = "filesystem";
                format = "ext4";
                mountpoint = "/";
              };
            };
          };
        };
      };
    };

    zramSwap.enable = true;

    networking.hostName = "t490";

    # iHD VA-API driver for UHD 620 hardware video decode.
    hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];

    # Override ThinkPad EC power throttling under load.
    services.throttled.enable = true;

    services.power-profiles-daemon.enable = true;
    services.fwupd.enable = true;
  };

  flake.nixosConfigurations.t490 = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      config.flake.modules.nixos.base
      config.flake.modules.nixos.t490
    ];
  };
}
