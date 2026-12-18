{
  flake.modules.nixos.base = { pkgs, ... }: {
    hardware.graphics.enable = true;
    hardware.enableRedistributableFirmware = true;

    programs.solaar = {
      enable = true;
      userService.enable = true;
    };

    environment.etc."libinput/local-overrides.quirks".text = ''
      [Logitech MX Anywhere 3S]
      MatchName=Logitech MX Anywhere 3S
      AttrEventCode=-REL_WHEEL_HI_RES;-REL_HWHEEL_HI_RES;
    '';

    # 70- runs before uaccess; extraRules lands in 99-local.rules.
    services.udev.packages = [
      (pkgs.writeTextDir "lib/udev/rules.d/70-xvx-mu68.rules" ''
        SUBSYSTEM=="hidraw", ATTRS{idVendor}=="fffe", ATTRS{idProduct}=="00ae", TAG+="uaccess"
      '')
    ];

    # ALWAYS_POLL for MU68 2.4G dongle to prevent radio stalls.
    boot.kernelParams = [ "usbhid.quirks=0x0c45:0xfefe:0x400" ];

    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      wireplumber.enable = true;
    };

    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
    };

    services.upower.enable = true;
  };

  flake.modules.homeManager.metsker = {
    # Daemon required for noctalia preset loading.
    services.easyeffects.enable = true;
  };

  flake.modules.nixos.pc =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      # Out-of-tree it87 for IT8689E sensors (needs pc.nix's acpi_enforce_resources=lax).
      boot.extraModulePackages = [ config.boot.kernelPackages.it87 ];
      boot.kernelModules = [ "it87" ];

      # SMU mailbox for runtime Curve Optimizer offsets.
      hardware.cpu.amd.ryzen-smu.enable = true;

      # Cap weak cores 3/7 (CPUs 3,11,7,15) that fail Prime95 at full boost.
      systemd.tmpfiles.settings."10-cpu-boost-cap" =
        lib.mapAttrs'
          (
            cpu: mhz:
            lib.nameValuePair "/sys/devices/system/cpu/cpu${cpu}/cpufreq/scaling_max_freq" {
              w.argument = "${toString mhz}000";
            }
          )
          {
            "3" = 4700;
            "11" = 4700;
            "7" = 4600;
            "15" = 4600;
          };

      # Per-core CO offsets (Prime95 floor + 2); BIOS stays at 0.
      systemd.services.curve-optimizer = {
        description = "Per-core Curve Optimizer offsets";
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-modules-load.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${
            lib.getExe (
              pkgs.writeShellApplication {
                name = "curve-optimizer";
                runtimeInputs = [ pkgs.coreutils ];
                text = builtins.readFile ../scripts/curve-optimizer.sh;
              }
            )
          } ${
            lib.concatMapStringsSep " " toString [
              (-1)
              (-18)
              (-17)
              0
              (-18)
              (-14)
              (-14)
              0
            ]
          }";
        };
      };
      # Runtime SMU offsets do not always survive suspend.
      powerManagement.resumeCommands = "${config.systemd.package}/bin/systemctl restart curve-optimizer.service";

      # Undervolt: 2700 MHz @ ~915 mV under 123 W cap.
      services.lact = {
        enable = true;
        settings = {
          version = 7;
          daemon = {
            log_level = "info";
            admin_group = "wheel";
            disable_clocks_cleanup = false;
          };
          apply_settings_timer = 5;
          gpus."10DE:2D05-19DA:1780-0000:07:00.0" = {
            fan_control_enabled = false;
            power_cap = 123.0;
            min_core_clock = 180;
            max_core_clock = 2700;
            gpu_clock_offsets."0" = 300;
          };
          current_profile = null;
          auto_switch_profiles = false;
        };
      };

      services.hardware.openrgb = {
        enable = true;
        startupProfile = "off";
      };

      hardware.i2c.enable = true;
      # Seat ACL drops before logout, when ddc-brightness saves.
      users.users.metsker.extraGroups = [ "i2c" ];
    };

  flake.modules.homeManager.pc =
    { pkgs, dotfile, ... }:
    let
      ddc-brightness = pkgs.writeShellApplication {
        name = "ddc-brightness";
        runtimeInputs = [
          pkgs.ddcutil
          pkgs.coreutils
          pkgs.gawk
        ];
        text = builtins.readFile ../scripts/ddc-brightness.sh;
      };
    in
    {
      xdg.configFile.OpenRGB.source = dotfile "openrgb";

      home.packages = [
        pkgs.ddcutil
        ddc-brightness
      ];

      # Restore before noctalia reads brightness or races on i2c.
      systemd.user.services.ddc-brightness = {
        Unit = {
          Description = "Carry DDC monitor brightness across power cycles";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
          Before = [ "noctalia.service" ];
        };
        Service = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${ddc-brightness}/bin/ddc-brightness restore";
          ExecStop = "${ddc-brightness}/bin/ddc-brightness save";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
}
