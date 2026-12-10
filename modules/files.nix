{ inputs, ... }:

{
  # The file manager: luciole.
  flake.modules.nixos.base = { pkgs, ... }: {
    # GVfs's volume monitor mounts removable drives through udisks2, which only Plasma and GNOME switch on themselves.
    services.udisks2.enable = true;

    # Luciole's Trash and remote folders go through GIO, which finds them only with GVfs running.
    services.gvfs.enable = true;
  };

  flake.modules.homeManager.metsker = { lib, pkgs, ... }:
    let
      extractAndTrash = pkgs.writeShellApplication {
        name = "extract-and-trash";
        runtimeInputs = with pkgs; [ unar glib libnotify coreutils ];
        text = builtins.readFile ../scripts/extract-and-trash.sh;
      };
    in
    {
      home.packages = [
        inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default
        # Provides 7zz with RAR support on PATH for luciole's encrypted RAR handling.
        pkgs._7zz-rar
      ];

      # Luciole's Scripts submenu has no file-type filter, so this shows for every selection; a non-archive is reported, not touched.
      xdg.dataFile."luciole/scripts/Extract and trash archive".source = "${extractAndTrash}/bin/extract-and-trash";

      xdg.mimeApps.defaultApplications = lib.genAttrs [
        "inode/directory"
        "application/zip"
        "application/x-7z-compressed"
        "application/vnd.rar"
        "application/x-rar"
        "application/x-rar-compressed"
        "application/x-tar"
        "application/x-compressed-tar"
        "application/x-bzip2-compressed-tar"
        "application/x-xz-compressed-tar"
        "application/x-zstd-compressed-tar"
      ]
        (_: "dev.noctalia.luciole.desktop");
    };
}
