{
  flake.modules.homeManager.metsker = { config, lib, pkgs, ... }:
    let
      iconDir = "${config.xdg.dataHome}/icons/webapps";

      apps = {
        tldraw = {
          url = "https://tldraw.com/";
          name = "tldraw";
        };
        brain = {
          url = "https://notes.metsker.dev/brain";
          name = "Brain";
        };
        gamedev = {
          url = "https://notes.metsker.dev/gamedev";
          name = "Gamedev";
        };
      };

      iconSrc = app:
        if app ? iconUrl then app.iconUrl
        else "https://www.google.com/s2/favicons?domain=${app.url}&sz=128";

      # Chromium app_id: chrome-<host>__<path with / as _>-Default.
      appId = url:
        let
          rest = lib.removePrefix "https://" url;
          host = builtins.head (lib.splitString "/" rest);
          path = lib.removePrefix "/" (lib.removePrefix host rest);
        in
        "chrome-${host}__${lib.replaceStrings [ "/" ] [ "_" ] path}-Default";
    in
    {
      home.packages = [
        (pkgs.writeShellApplication {
          name = "webapp";
          runtimeInputs = [ pkgs.helium ];
          text = builtins.readFile ../scripts/webapp.sh;
        })
      ];

      xdg.desktopEntries = lib.mapAttrs
        (id: app: {
          name = app.name or id;
          exec = "webapp ${app.url}";
          icon = app.icon or "${iconDir}/${id}.png";
          # Matches the window to this entry so icon lookup doesn't miss.
          settings.StartupWMClass = appId app.url;
        })
        apps;

      # Fetch missing icons at activation (delete .png to refresh).
      home.activation.webappIcons = lib.hm.dag.entryAfter [ "writeBoundary" ] (
        lib.concatStringsSep "\n" (lib.mapAttrsToList
          (id: app: lib.optionalString (!(app ? icon)) ''
            if [ ! -s "${iconDir}/${id}.png" ]; then
              run mkdir -p "${iconDir}"
              run ${lib.getExe pkgs.curl} -fsSL -o "${iconDir}/${id}.png" "${iconSrc app}" || true
              if [ ! -s "${iconDir}/${id}.png" ]; then
                rm -f "${iconDir}/${id}.png"
                warnEcho "webapps: no icon for '${id}' - set its iconUrl (try https://dashboardicons.com)"
              fi
            fi
          '')
          apps)
      );
    };
}
