{ inputs, ... }:

{
  flake.modules.nixos.base = {
    # Needed by luciole for removable drives, Trash, and remote folders.
    services.udisks2.enable = true;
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
