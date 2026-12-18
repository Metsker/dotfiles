{
  flake.modules.homeManager.metsker =
    { config, pkgs, ... }:
    let
      notesDir = "${config.home.homeDirectory}/notes";

      notesSync = pkgs.writeShellApplication {
        name = "notes-sync";
        runtimeInputs = with pkgs; [
          git
          zk
          util-linux
          libnotify
          coreutils
          inetutils
        ];
        text = ''
          set -euo pipefail

          notes_dir="''${ZK_NOTEBOOK_DIR:-${notesDir}}"
          lock_file="''${XDG_RUNTIME_DIR:-/tmp}/notes-sync.lock"

          if [ ! -d "$notes_dir/.git" ]; then
            echo "notes-sync: $notes_dir is not a git repo" >&2
            exit 0
          fi

          exec 9>"$lock_file"
          if ! flock -n 9; then
            echo "notes-sync: already running" >&2
            exit 0
          fi

          cd "$notes_dir"

          # Skip while a manual git operation is in progress.
          git_dir="$(git rev-parse --git-dir)"
          if [ -d "$git_dir/rebase-merge" ] || [ -d "$git_dir/rebase-apply" ] \
            || [ -f "$git_dir/MERGE_HEAD" ] || [ -f "$git_dir/CHERRY_PICK_HEAD" ] \
            || [ -f "$git_dir/REVERT_HEAD" ] || [ -f "$git_dir/BISECT_LOG" ] \
            || [ -n "$(git ls-files -u)" ] || ! git symbolic-ref -q HEAD >/dev/null; then
            echo "notes-sync: git operation in progress, skipping" >&2
            exit 0
          fi

          # Commit local edits first so offline work is never lost.
          if [ -n "$(git status --porcelain)" ]; then
            git add -A
            git commit -q -m "sync($(hostname)): $(date '+%Y-%m-%d %H:%M')" || true
          fi

          # Skip remote sync quietly when offline.
          if ! git fetch -q origin main 2>/dev/null; then
            exit 0
          fi

          if ! git rebase -q origin/main; then
            git rebase --abort 2>/dev/null || true
            notify-send -u normal "Notes sync conflict" "Run 'git pull --rebase' in ~/notes to resolve." 2>/dev/null || true
            exit 1
          fi

          if [ -n "$(git rev-list origin/main..HEAD)" ]; then
            git push -q origin main
          fi

          if [ -d "$notes_dir/.zk" ]; then
            zk index --notebook-dir "$notes_dir" --quiet || true
          fi
        '';
      };

      notesWatch = pkgs.writeShellApplication {
        name = "notes-watch";
        runtimeInputs = with pkgs; [
          inotify-tools
          util-linux
          coreutils
          notesSync
        ];
        text = ''
          set -euo pipefail

          notes_dir="''${ZK_NOTEBOOK_DIR:-${notesDir}}"
          lock_file="''${XDG_RUNTIME_DIR:-/tmp}/notes-sync.lock"
          exclude_re='(/\.git(/|$)|/\.zk/notebook\.db|\.swp$|~$|/\.DS_Store$)'

          # Pull remote edits once at login.
          notes-sync || true

          while true; do
            if [ ! -d "$notes_dir/.git" ]; then
              sleep 10
              continue
            fi

            inotifywait -q -r \
              -e close_write,moved_to,moved_from,delete,create \
              --exclude "$exclude_re" \
              "$notes_dir" >/dev/null || continue

            # Skip events produced by an already running notes-sync.
            if ! flock -n "$lock_file" true; then
              flock "$lock_file" true
              sleep 0.5
              continue
            fi

            # Debounce rapid saves before committing and syncing.
            while inotifywait -q -r -t 3 \
              -e close_write,moved_to,moved_from,delete,create \
              --exclude "$exclude_re" \
              "$notes_dir" >/dev/null; do
              :
            done

            notes-sync || true
          done
        '';
      };
    in
    {
      programs.git.settings.credential."https://git.metsker.dev".helper = "store";

      home.packages = [
        pkgs.zk
        notesSync
      ];

      home.sessionVariables = {
        ZK_NOTEBOOK_DIR = notesDir;
        ZK_JOURNAL_DIR = "${notesDir}/Journal";
      };

      systemd.user.services.notes-watch = {
        Unit = {
          Description = "Watch ~/notes and sync edits with Git";
          After = [ "network-online.target" ];
        };
        Service = {
          ExecStart = "${notesWatch}/bin/notes-watch";
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };
    };
}
