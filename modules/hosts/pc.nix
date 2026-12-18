{ config, inputs, ... }:

{
  flake.modules.nixos.pc = { config, ... }: {
    imports = [ ./_pc-hardware.nix ];

    networking.hostName = "pc";

    boot.initrd.luks.devices."luks-da92cd42-5072-4b32-9bdb-cd6ab64ff710".device =
      "/dev/disk/by-uuid/da92cd42-5072-4b32-9bdb-cd6ab64ff710";

    services.xserver.videoDrivers = [ "nvidia" ];

    # Let i2c_piix4 claim ACPI-reserved SMBus for OpenRGB and it87.
    boot.kernelParams = [ "acpi_enforce_resources=lax" ];

    hardware.nvidia = {
      modesetting.enable = true;
      nvidiaSettings = false;
      # RTX 5060 (Blackwell) requires the open kernel modules.
      open = true;
      package = config.boot.kernelPackages.nvidiaPackages.latest;
    };

    # Skip Mesa EGL probe on single-GPU NVIDIA (~25 ms faster startup).
    environment.sessionVariables.__EGL_VENDOR_LIBRARY_FILENAMES = "/run/opengl-driver/share/glvnd/egl_vendor.d/10_nvidia.json";
  };

  flake.nixosConfigurations.pc = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      config.flake.modules.nixos.base
      config.flake.modules.nixos.pc
      { home-manager.users.metsker.imports = [ config.flake.modules.homeManager.pc ]; }
    ];
  };
}
