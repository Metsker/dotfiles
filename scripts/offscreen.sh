usage='usage: offscreen start <dir> <app> [args...] | input <dir> <vncdo actions...> | size <dir> <WxH> [scale] | shot <dir> [png] | wm <dir> <umbriel args...> | env <dir> | stop <dir>'
cmd=${1:?$usage}
dir=${2:?$usage}
shift 2

# Runs a GUI app in its own contained headless umbriel, driven over wayvnc; state lives in <dir>.
#
#   start <dir> <app> [args...]  start umbriel, wayvnc, null pulseaudio and the app on a private D-Bus; prints the display path
#   input <dir> <actions...>     vncdo actions: move X Y, click 1, type 'text', key enter, pause 0.5, ...
#   size <dir> <WxH> [scale]     resize the output, 1280x720 at scale 1 at start
#   shot <dir> [png]             screenshot to png, <dir>/shot.png by default; prints the path
#   wm <dir> <umbriel args...>   ask this umbriel: windows --json, focused-window, msg window-focus-right, ...
#   env <dir>                    exports that make later commands clients of this instance, for eval
#   stop <dir>                   stop the app, wayvnc, pulseaudio and umbriel

runtime=$(cat "$dir/runtime" 2>/dev/null || true)

# The comm check keeps a recycled PID from being taken for umbriel.
alive() {
  local pid comm
  pid=$(cat "$dir/umbriel.pid" 2>/dev/null) || return 1
  comm=$(cat "/proc/$pid/comm" 2>/dev/null) || return 1
  [[ $comm == *umbriel* ]] && [ -s "$dir/display" ]
}

need_umbriel() {
  alive || { echo "offscreen: no umbriel runs from $dir, start one first" >&2; exit 1; }
}

# Runs a command as a client of this instance, never of the user's session.
client() {
  local display
  display=$(cat "$dir/display")
  env -u DISPLAY -u WAYLAND_SOCKET -u DBUS_SESSION_BUS_ADDRESS \
    -u PULSE_RUNTIME_PATH -u PULSE_COOKIE -u PIPEWIRE_REMOTE -u ALSA_CARD \
    XDG_RUNTIME_DIR="$runtime" WAYLAND_DISPLAY="$display" UMBRIEL_SOCKET="$runtime/umbriel-$display.sock" \
    PULSE_SERVER="unix:$runtime/pulse/native" PULSE_CLIENTCONFIG="$runtime/pulse-client.conf" \
    PIPEWIRE_RUNTIME_DIR="$runtime" ALSA_CONFIG_PATH="$runtime/alsa.conf" JACK_NO_START_SERVER=1 "$@"
}

stop_all() {
  local name pgid mount
  local pgids=()
  for name in app keyboard wayvnc pulse umbriel; do
    pgid=$(cat "$dir/$name.pid" 2>/dev/null || true)
    if [ -n "$pgid" ]; then pgids+=("$pgid"); fi
    rm -f "$dir/$name.pid"
  done
  # Each part was started in its own session, so its PID names its process group.
  if [ ${#pgids[@]} -gt 0 ]; then
    for pgid in "${pgids[@]}"; do kill -- "-$pgid" 2>/dev/null || true; done
    for _ in $(seq 50); do
      pgrep -g "$(IFS=,; echo "${pgids[*]}")" >/dev/null || break
      sleep 0.1
    done
    for pgid in "${pgids[@]}"; do kill -KILL -- "-$pgid" 2>/dev/null || true; done
  fi
  if [ -n "$runtime" ] && [ -d "$runtime" ]; then
    # FUSE daemons on the private bus (gvfs, the document portal) mount here; never delete through a mount.
    while read -r mount; do
      fusermount3 -u -z "$mount" || true
    done < <(cut -d' ' -f2 /proc/mounts | grep -F -- "$runtime/" || true)
    rm -rf --one-file-system "$runtime"
  fi
  rm -f "$dir/runtime" "$dir/display"
  runtime=
}

# wait_for <pid> <log> <what> <command...>: wait until the command succeeds, or fail with the log once pid dies.
wait_for() {
  local pid=$1 log=$2 what=$3
  shift 3
  for _ in $(seq 100); do
    "$@" && return 0
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  stop_all
  echo "offscreen: no $what, end of $log:" >&2
  grep -v -e 'INF' -e '\[INFO\]' "$log" | tail -n 5 >&2 || true
  exit 1
}

# Records umbriel's display once both its Wayland and IPC sockets exist.
find_display() {
  local socket
  for socket in "$runtime"/wayland-*; do
    if [ -S "$socket" ] && [ -S "$runtime/umbriel-${socket##*/}.sock" ]; then
      echo "${socket##*/}" >"$dir/display"
      return 0
    fi
  done
  return 1
}

# umbriel's defaults, except that every window stays visible, nothing else starts, and borders match the user's.
write_config() {
  printf '[general]\nautostart = []\nxwayland = false\nshow_cheatsheet = false\n\n[layout]\nmode = "dwindle"\n\n[appearance]\nborder_width = 2\ncorner_radius = 0\n' \
    >"$dir/umbriel.toml"
}

# Null-only ALSA and no-autospawn Pulse configs keep audio off hardware and the host session.
write_audio_config() {
  printf 'pcm.!default { type null }\npcm.null { type null }\npcm.sysdefault { type null }\npcm.plug { @args [ SLAVE ] @args.SLAVE { type string } type null }\n' \
    >"$runtime/alsa.conf"
  printf 'autospawn = no\nenable-shm = no\n' >"$runtime/pulse-client.conf"
}

case "$cmd" in
  start)
    [ $# -gt 0 ] || { echo "$usage" >&2; exit 2; }
    if alive; then
      echo "offscreen: an umbriel already runs from $dir, stop it first" >&2
      exit 1
    fi
    mkdir -p "$dir/state" "$dir/bin"
    # A crashed run can leave process groups and a runtime directory behind.
    stop_all
    # A scratchpad path is too long for a unix socket, so sockets live in a short directory.
    runtime=$(mktemp -d "${XDG_RUNTIME_DIR:?}/offscreen.XXXXXX")
    echo "$runtime" >"$dir/runtime"
    # Failing stand-ins, in case umbriel's session setup ever finds the user's systemd or D-Bus.
    for stub in systemctl dbus-update-activation-environment; do
      printf '#!/bin/sh\nexit 1\n' >"$dir/bin/$stub"
      chmod +x "$dir/bin/$stub"
    done
    write_config
    write_audio_config
    # Its own runtime directory, no session bus and no service variables keep umbriel off the user's session.
    setsid env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u UMBRIEL_SOCKET \
      -u NOTIFY_SOCKET -u SYSTEMD_EXEC_PID -u MANAGERPID -u INVOCATION_ID \
      PATH="$dir/bin:$PATH" XDG_RUNTIME_DIR="$runtime" XDG_STATE_HOME="$dir/state" \
      DBUS_SYSTEM_BUS_ADDRESS="unix:path=$runtime/no-system-bus" \
      WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_HEADLESS_OUTPUTS=1 \
      umbriel -c "$dir/umbriel.toml" </dev/null >"$dir/umbriel.log" 2>&1 &
    echo $! >"$dir/umbriel.pid"
    wait_for $! "$dir/umbriel.log" "umbriel socket" find_display
    # A private null-sink PulseAudio gives Pulse clients a silent clock instead of falling back to hardware.
    setsid env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS \
      -u PULSE_SERVER -u PULSE_RUNTIME_PATH -u PULSE_COOKIE -u PULSE_CLIENTCONFIG \
      XDG_RUNTIME_DIR="$runtime" XDG_CONFIG_HOME="$runtime/pulse-config" XDG_STATE_HOME="$dir/state" \
      pulseaudio --daemonize=no --exit-idle-time=-1 --disable-shm=yes --disallow-exit=yes \
      --use-pid-file=no --log-target=stderr -n \
      -L "module-native-protocol-unix auth-anonymous=1 auth-cookie-enabled=0" \
      -L "module-null-sink sink_name=null sink_properties=device.description=Null" \
      </dev/null >"$dir/pulse.log" 2>&1 &
    echo $! >"$dir/pulse.pid"
    wait_for $! "$dir/pulse.log" "PulseAudio socket" test -S "$runtime/pulse/native"
    # -S keeps wayvnc's control socket apart from other agents'.
    client setsid wayvnc -u -S "$runtime/vncctl.sock" "$runtime/vnc.sock" </dev/null >"$dir/wayvnc.log" 2>&1 &
    echo $! >"$dir/wayvnc.pid"
    wait_for $! "$dir/wayvnc.log" "VNC socket" test -S "$runtime/vnc.sock"
    # A headless seat has a keyboard only while a VNC client is connected; this one keeps it for focus and text input.
    setsid vncdo -s "$runtime/vnc.sock" pause 86400 </dev/null >"$dir/keyboard.log" 2>&1 &
    echo $! >"$dir/keyboard.pid"
    # A private session bus keeps the app's portals and single-instance checks off the user's session.
    client XDG_CURRENT_DESKTOP=umbriel XDG_SESSION_TYPE=wayland setsid dbus-run-session -- "$@" \
      </dev/null >"$dir/app.log" 2>&1 &
    echo $! >"$dir/app.pid"
    # A missing or crashing app shows up as its bus session ending at once.
    sleep 0.5
    if ! kill -0 "$(cat "$dir/app.pid")" 2>/dev/null; then
      stop_all
      echo "offscreen: the app exited, end of $dir/app.log:" >&2
      tail -n 5 "$dir/app.log" >&2
      exit 1
    fi
    echo "$runtime/$(cat "$dir/display")"
    ;;
  input)
    need_umbriel
    # wayvnc makes a new pointer per connection; the pause lets the app bind it before the first click.
    vncdo -s "$runtime/vnc.sock" pause 0.3 "$@"
    ;;
  size)
    need_umbriel
    mode=(--output HEADLESS-1 --custom-mode "${1:?$usage}")
    if [ $# -gt 1 ]; then mode+=(--scale "$2"); fi
    client wlr-randr "${mode[@]}"
    ;;
  shot)
    need_umbriel
    png=${1:-$dir/shot.png}
    # grim, not vncdo capture, which dropped the connection.
    client grim "$png"
    echo "$png"
    ;;
  wm)
    need_umbriel
    # No arguments or a flag would start another compositor instead of asking this one.
    if [ $# -eq 0 ] || [[ $1 == -* ]]; then
      echo "$usage" >&2
      exit 2
    fi
    client umbriel "$@"
    ;;
  env)
    if alive; then
      display=$(cat "$dir/display")
      printf 'export XDG_RUNTIME_DIR=%q WAYLAND_DISPLAY=%q UMBRIEL_SOCKET=%q PULSE_SERVER=%q PULSE_CLIENTCONFIG=%q PIPEWIRE_RUNTIME_DIR=%q ALSA_CONFIG_PATH=%q JACK_NO_START_SERVER=1; unset DISPLAY WAYLAND_SOCKET DBUS_SESSION_BUS_ADDRESS PULSE_RUNTIME_PATH PULSE_COOKIE PIPEWIRE_REMOTE ALSA_CARD\n' \
        "$runtime" "$display" "$runtime/umbriel-$display.sock" "unix:$runtime/pulse/native" "$runtime/pulse-client.conf" "$runtime" "$runtime/alsa.conf"
    else
      # A dead end, so clients after a failed start err instead of reaching the user's session.
      echo 'export XDG_RUNTIME_DIR=/nonexistent/offscreen WAYLAND_DISPLAY=/nonexistent/offscreen UMBRIEL_SOCKET=/nonexistent/offscreen PULSE_SERVER=unix:/nonexistent/offscreen PULSE_CLIENTCONFIG=/nonexistent/offscreen PIPEWIRE_RUNTIME_DIR=/nonexistent/offscreen ALSA_CONFIG_PATH=/nonexistent/offscreen JACK_NO_START_SERVER=1; unset DISPLAY WAYLAND_SOCKET DBUS_SESSION_BUS_ADDRESS PULSE_RUNTIME_PATH PULSE_COOKIE PIPEWIRE_REMOTE ALSA_CARD'
      echo "offscreen: no umbriel runs from $dir" >&2
      exit 1
    fi
    ;;
  stop)
    stop_all
    ;;
  *)
    echo "$usage" >&2
    exit 2
    ;;
esac
