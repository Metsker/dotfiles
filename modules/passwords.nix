{
  flake.modules.homeManager.metsker = { pkgs, ... }: {
    programs.gpg.enable = true;

    services.gpg-agent = {
      enable = true;
      # Qt6 pinentry for noctalia theming.
      pinentry.package = pkgs.pinentry-qt;
    };

    programs.password-store = {
      enable = true;
      # Includes wl-copy for `pass -c`.
      package = pkgs.pass-wayland.withExtensions (exts: [
        exts.pass-otp
        exts.pass-import
      ]);
    };
  };
}
