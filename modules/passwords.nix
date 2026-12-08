{
  # GPG and the pass store it encrypts; the store is its own private git repo, not part of this flake.
  flake.modules.homeManager.metsker = { pkgs, ... }: {
    programs.gpg.enable = true;

    services.gpg-agent = {
      enable = true;
      # Qt6 like the other Qt apps, so it carries noctalia's palette; curses when there is no display.
      pinentry.package = pkgs.pinentry-qt;
    };

    programs.password-store = {
      enable = true;
      # Adds wl-copy to pass's own PATH for `pass -c`; the plain package carries only xclip.
      package = pkgs.pass-wayland.withExtensions (exts: [ exts.pass-otp exts.pass-import ]);
    };
  };
}
