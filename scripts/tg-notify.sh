# Sends a markdown notification to a Telegram bot (reads credentials from telegram-notify.env).

cwd="$PWD"
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd)
      [ $# -ge 2 ] || { echo "tg-notify: --cwd requires an argument" >&2; exit 1; }
      cwd="$2"
      shift 2
      ;;
    --cwd=*)
      cwd="${1#--cwd=}"
      shift
      ;;
    --)
      shift
      break
      ;;
    *)
      break
      ;;
  esac
done

if [ $# -lt 1 ]; then
  echo "usage: tg-notify [--cwd DIR] <title> [body]" >&2
  exit 1
fi

title="$1"
shift
if [ $# -gt 0 ]; then
  body="$*"
elif [ ! -t 0 ]; then
  body=$(cat)
else
  body=""
fi

env_file="${XDG_CONFIG_HOME:-$HOME/.config}/telegram-notify.env"
[ -r "$env_file" ] || env_file="$HOME/.claude/telegram-notify.env"
[ -r "$env_file" ] || exit 0
# shellcheck source=/dev/null
. "$env_file"

host="${HOSTNAME:-$(uname -n)}"
text="**$host** \`${cwd/#"$HOME"/\~}\`"$'\n'"$title"

if [ -n "$body" ]; then
  # Telegram rejects rich messages with local image paths, so keep only alt text.
  clean=$(jq -rn --arg body "$body" '$body
    | gsub("!\\[(?<alt>[^]]*)\\]\\((?!https?://)[^)]*\\)"; if .alt == "" then "" else "*\(.alt)*" end)
    | if length > 3500 then .[:3500] + "..." else . end')
  text+=$'\n\n'"$clean"
fi

api="https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN:?missing TELEGRAM_BOT_TOKEN}"
# Retry transient handshake resets on the home connection.
send() {
  curl -fsS --max-time 5 --retry 2 --retry-all-errors --retry-max-time 5 -o /dev/null \
    --data-urlencode "chat_id=${TELEGRAM_CHAT_ID:?missing TELEGRAM_CHAT_ID}" "$@"
}
# Fall back to plain text if Telegram rejects the markdown payload.
send --data-urlencode "rich_message=$(jq -n --arg md "$text" '{markdown: $md}')" "$api/sendRichMessage" ||
  send --data-urlencode "text=$text" "$api/sendMessage"
