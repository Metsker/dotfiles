tmp="$(mktemp --suffix=.png)"
cleanup() {
  rm -f "$tmp"
  return 0
}
trap cleanup EXIT

cat > "$tmp"
[ -s "$tmp" ] || exit 0

outfile="${NOCTALIA_SCREENSHOT_PATH:-${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots/$(date +%Y-%m-%d_%H-%M-%S).png}"

# noctalia advertises "actions", so notify-send blocks and prints the clicked action key.
action="$(notify-send -a screenshot -i "$tmp" -t 10000 \
  "Screenshot copied to clipboard" "Edit to annotate, or save it as is" -A "edit=Edit" -A "save=Save" || true)"

case "$action" in
  save)
    mkdir -p "$(dirname "$outfile")"
    cp "$tmp" "$outfile"
    notify-send -a screenshot -i "$outfile" "Screenshot saved" "$outfile"
    ;;
  edit)
    # --no-pipe-to-command stops Done from re-entering this hook; annotate loads the file before returning.
    noctalia msg annotate --no-pipe-to-command "$tmp"
    ;;
esac
