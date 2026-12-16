# Adapted from https://github.com/TW527E/petitplanet-linux-proton for NixOS.

# Print the newest version-numbered folder name in $1 (e.g. 1.20.1.392).
hyp_version() {
  local d
  for d in "$1"/*/; do
    d="${d%/}"
    d="${d##*/}"
    if [[ $d =~ ^[0-9]+(\.[0-9]+)+$ ]]; then printf '%s\n' "$d"; fi
  done | sort -V | tail -n1
}

die() {
  echo "petitplanet: $*" >&2
  exit 1
}

ALLOW_ROOT="${PETIT_ALLOW_ROOT:-0}"
if [[ "${1:-}" == "--allow-root" ]]; then
  ALLOW_ROOT=1
  shift
fi

PETIT_HOME="${PETIT_HOME:-$HOME/Games/PetitPlanet}"
_override_game_dir="${PETIT_GAME_DIR:-}"
_override_proton="${PETIT_PROTON:-}"
_override_wayland="${PETIT_WAYLAND:-}"
if [[ -f "$PETIT_HOME/petitplanet.env" ]]; then
  # shellcheck source=/dev/null
  source "$PETIT_HOME/petitplanet.env"
fi
[[ -n "$_override_game_dir" ]] && PETIT_GAME_DIR="$_override_game_dir"
[[ -n "$_override_proton" ]] && PETIT_PROTON="$_override_proton"
[[ -n "$_override_wayland" ]] && PETIT_WAYLAND="$_override_wayland"
[[ "$ALLOW_ROOT" == 1 ]] && PETIT_ALLOW_ROOT=1

if [[ $EUID -eq 0 && "${PETIT_ALLOW_ROOT:-0}" != 1 ]]; then
  die "refusing to run as root (HOME=$HOME); re-run as regular user or pass --allow-root"
fi

PETIT_GAME_DIR="${PETIT_GAME_DIR:-$PETIT_HOME/games}"
PETIT_INSTALLER="${PETIT_INSTALLER:-$PETIT_HOME/installer/HoYoPlay_install.exe}"
PETIT_PROTON="${PETIT_PROTON:-$PETIT_DEFAULT_PROTON}"
WINEPREFIX_DIR="$PETIT_HOME/prefix"
HYP_DIR="$WINEPREFIX_DIR/drive_c/Program Files/HoYoPlay"
HYP_WIN='C:\Program Files\HoYoPlay'

prefix_pids() {
  local p pid comm
  for p in /proc/[0-9]*/environ; do
    pid="${p#/proc/}"
    pid="${pid%/environ}"
    [[ "$pid" -eq $$ || "$pid" -eq $PPID ]] && continue
    if tr '\0' '\n' < "$p" 2>/dev/null | grep -Fqx "WINEPREFIX=$WINEPREFIX_DIR"; then
      comm="$(cat "/proc/$pid/comm" 2>/dev/null || true)"
      printf '%s %s\n' "$pid" "$comm"
    fi
  done
}

# umu-run on NixOS uses a private /tmp tmpfs, so signal wineserver by /proc env.
kill_prefix() {
  local pid comm waited=0
  while read -r pid comm; do
    [[ "$comm" == "wineserver" ]] && kill -TERM "$pid" 2>/dev/null || true
  done < <(prefix_pids)

  while [[ $waited -lt 6 ]]; do
    [[ -z "$(prefix_pids)" ]] && return 0
    sleep 0.5
    waited=$((waited + 1))
  done

  while read -r pid _; do
    kill -TERM "$pid" 2>/dev/null || true
  done < <(prefix_pids)
  sleep 1
  while read -r pid _; do
    kill -KILL "$pid" 2>/dev/null || true
  done < <(prefix_pids)
}

if [[ "${1:-}" == "kill" ]]; then
  kill_prefix
  exit 0
fi

export WINEPREFIX="$WINEPREFIX_DIR"
export PROTONPATH="$PETIT_PROTON"
export STORE="none"
export PROTON_ENABLE_NVAPI=1
export PROTON_LOG_DIR="$PETIT_HOME/logs"
# Avoid mhypbase.dll startup crash when umu.exe is the parent process.
export UMU_USE_STEAM=1

# Keep the Steam shortcut ID so Steam Input binds to this game.
export GAMEID="umu-0"
if [[ ${SteamGameId:-} =~ ^[0-9]+$ ]]; then
  GAMEID="umu-$SteamGameId"
fi

# Steam injects container libs/overlay and cannot track native Wayland focus for Steam Input.
if [[ ${SteamGameId:-} =~ ^[1-9][0-9]*$ ]]; then
  unset LD_LIBRARY_PATH LD_PRELOAD
  [[ -z ${PETIT_WAYLAND:-} ]] && PETIT_WAYLAND=0
fi

# Explicitly unset when disabled because NixOS sets PROTON_ENABLE_WAYLAND=1 session-wide.
if [[ "${PETIT_WAYLAND:-1}" == 1 && -n "${WAYLAND_DISPLAY:-}" ]]; then
  export PROTON_ENABLE_WAYLAND=1
  export WAYLANDDRV_IME="${WAYLANDDRV_IME:-1}"
else
  unset PROTON_ENABLE_WAYLAND WAYLANDDRV_IME
fi

# Expose custom game dir inside Steam Linux Runtime for accurate free-space checks.
export PRESSURE_VESSEL_FILESYSTEMS_RW="$PETIT_GAME_DIR${PRESSURE_VESSEL_FILESYSTEMS_RW:+:$PRESSURE_VESSEL_FILESYSTEMS_RW}"

[[ -n "$PROTONPATH" && -x "$PROTONPATH/proton" ]] || die "Proton not found at $PROTONPATH"

# Symlink HoYoPlay's default games folder to PETIT_GAME_DIR (Wine picker rejects empty dirs).
link_game_dir() {
  mkdir -p "$PETIT_GAME_DIR" "$PROTON_LOG_DIR"
  [[ -d "$HYP_DIR" ]] || return 0
  local link="$HYP_DIR/games"
  if [[ -e "$link" && ! -L "$link" ]]; then
    echo "petitplanet: warning: $link is a real directory, games will not go to $PETIT_GAME_DIR" >&2
    return 0
  fi
  [[ -L "$link" && "$(readlink "$link" 2>/dev/null || true)" == "$PETIT_GAME_DIR" ]] || ln -sfn "$PETIT_GAME_DIR" "$link"
}

extract_icon() {
  local icons ico
  icons="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps"
  ico="$(
    for p in "$HYP_DIR"/*/ico/hyg_global.ico; do
      [[ -e "$p" ]] && printf '%s\n' "$p"
    done | sort -V | tail -n1
  )"
  if [[ -n "$ico" && ( ! -f "$icons/petitplanet.png" || "$ico" -nt "$icons/petitplanet.png" ) ]]; then
    mkdir -p "$icons"
    magick "${ico}[0]" -resize 256x256 "$icons/petitplanet.png" 2>/dev/null || true
  fi
}

# Official installer fails to unpack under Wine, so extract the 7z payload directly.
install_hoyoplay() {
  local src="${1:-}" exe="$PETIT_INSTALLER" ver
  if [[ -n "$src" ]]; then
    [[ -f "$src" ]] || die "installer not found: $src"
    mkdir -p "$PETIT_HOME/installer"
    if [[ "$(readlink -f "$src")" != "$(readlink -m "$exe")" ]]; then
      cp -f "$src" "$exe"
    fi
  fi
  [[ -f "$exe" ]] || die "installer not found: $exe (run: petitplanet install ~/Downloads/PetitPlanet_install_*.exe)"

  mkdir -p "$PETIT_HOME" "$PROTON_LOG_DIR"
  if [[ ! -f "$WINEPREFIX/system.reg" ]]; then
    echo "petitplanet: creating Wine prefix (first run downloads Steam Linux Runtime)..."
    umu-run "" >/dev/null 2>&1 || true
  fi

  mkdir -p "$HYP_DIR"
  7zz x -y "$exe" -o"$HYP_DIR" >/dev/null
  ver="$(hyp_version "$HYP_DIR")"
  [[ -n "$ver" ]] || die "unexpected installer contents (no version folder)"
  cp -f "$HYP_DIR/$ver/launcher.exe" "$HYP_DIR/launcher.exe"

  # Write InstallPath inside umu-run so Proton's wine runs in the FHS runtime.
  umu-run reg add \
    'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\HYP_1_0_global' \
    /v InstallPath /t REG_SZ /d "$HYP_WIN" /f >/dev/null

  link_game_dir
  extract_icon
  echo "HoYoPlay $ver installed to $HYP_DIR (games -> $PETIT_GAME_DIR)"
}

case "${1:-}" in
  install)
    shift
    install_hoyoplay "${1:-}"
    ;;
  run)
    shift
    [[ $# -gt 0 ]] || die "usage: petitplanet run <exe> [args...]"
    link_game_dir
    exec umu-run "$@"
    ;;
  tricks)
    shift
    [[ $# -gt 0 ]] || die "usage: petitplanet tricks <verb>..."
    exec umu-run winetricks "$@"
    ;;
  trace)
    export PROTON_LOG="+event,+win"
    [[ -f "$HYP_DIR/launcher.exe" ]] || install_hoyoplay
    link_game_dir
    exec umu-run "$HYP_DIR/launcher.exe"
    ;;
  info)
    umu_ver="$(umu-run --version 2>&1 || true)"
    umu_ver="${umu_ver%%$'\n'*}"
    hyp_ver="$(hyp_version "$HYP_DIR")"
    if [[ "${PROTON_ENABLE_WAYLAND:-0}" == 1 ]]; then
      wl_mode="native (IME=${WAYLANDDRV_IME:-0})"
    else
      wl_mode="XWayland"
    fi
    printf 'PETIT_HOME     %s\nPETIT_GAME_DIR %s\nProton         %s\numu            %s\nHoYoPlay       %s\nWayland        %s\n' \
      "$PETIT_HOME" "$PETIT_GAME_DIR" \
      "$(cat "$PROTONPATH/version" 2>/dev/null || echo unknown)" \
      "$umu_ver" "${hyp_ver:-not installed}" "$wl_mode"
    ;;
  "")
    [[ -f "$HYP_DIR/launcher.exe" ]] || install_hoyoplay
    link_game_dir
    exec umu-run "$HYP_DIR/launcher.exe"
    ;;
  *)
    die "usage: petitplanet [--allow-root] [install [exe]|run <exe>|tricks <verb>|kill|trace|info]"
    ;;
esac
