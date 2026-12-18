{
  flake.modules.nixos.base = { lib, pkgs, ... }: {
    # Kept out of git/store because it holds the node password.
    services.mihomo = {
      enable = true;
      configFile = "/home/metsker/dotfiles/config/mihomo/config.yaml";
      tunMode = true;
      # Needed for PROCESS-NAME rules across users.
      processesInfo = true;
    };

    # Do not auto-start mihomo; AmneziaWG is the active VPN.
    systemd.services.mihomo.wantedBy = lib.mkForce [ ];

    # Module adds the root daemon the GUI requires.
    programs.amnezia-vpn.enable = true;

    # mihomo only reads geoip/geosite from its state dir.
    systemd.services.mihomo.serviceConfig.ExecStartPre = [
      "${pkgs.coreutils}/bin/ln -sfn ${pkgs.v2ray-geoip}/share/v2ray/geoip.dat /var/lib/private/mihomo/geoip.dat"
      "${pkgs.coreutils}/bin/ln -sfn ${pkgs.v2ray-domain-list-community}/share/v2ray/geosite.dat /var/lib/private/mihomo/geosite.dat"
    ];

    # Reapply resolved routing; mihomo's polkit call doesn't survive restarts.
    systemd.services.mihomo.serviceConfig.ExecStartPost =
      "-+${pkgs.writeShellScript "mihomo-resolved" ''
        for _ in {1..100}; do
          [ -e /sys/class/net/mihomo ] && break
          ${pkgs.coreutils}/bin/sleep 0.1
        done
        ${pkgs.systemd}/bin/resolvectl domain mihomo '~.'
        ${pkgs.systemd}/bin/resolvectl default-route mihomo true
        ${pkgs.systemd}/bin/resolvectl dns mihomo 198.18.0.2
      ''}";

    # TUN replies fail strict reverse-path checks.
    networking.firewall = {
      trustedInterfaces = [ "mihomo" ];
      checkReversePath = "loose";
    };
  };
}
