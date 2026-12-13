text="$(tesseract stdin stdout --oem 1 --psm 6 -l "${OCR_LANGS:-eng}" --dpi 300 -c preserve_interword_spaces=1 2>/dev/null)"

[ -n "$text" ] || exit 1

printf '%s' "$text" | wl-copy
notify-send "󰴑    Copied text from selection to clipboard"
