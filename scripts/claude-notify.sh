# Claude Code Stop and PermissionRequest hook: sends finished turns and permission prompts to a Telegram bot.

input=$(cat)
# A turn that ends on running background agents is a pause - they wake the session again.
agents=$(jq '[.background_tasks[]? | select(.type != "shell" and .type != "monitor")] | length' <<<"$input")
[ "$agents" = 0 ] || exit 0
# Off unless the notify mod's /notify-once or /notify-session left a flag for this session.
session=$(jq -r '.session_id // ""' <<<"$input")
flag="${XDG_RUNTIME_DIR:-/tmp}/claude-notify/$session"
[ -e "$flag" ] || exit 0
event=$(jq -r '.hook_event_name // ""' <<<"$input")
# A once flag is spent by the first finished turn, sent or not, so the mod's footer can drop it at once.
if [ "$event" = Stop ] && [ "$(<"$flag")" = once ]; then rm -f "$flag"; fi

env_file="$HOME/.claude/telegram-notify.env"
[ -r "$env_file" ] || exit 0
# shellcheck source=/dev/null
. "$env_file"

cwd=$(jq -r '.cwd // ""' <<<"$input")
text="**$HOSTNAME** \`${cwd/#"$HOME"/\~}\`"

if [ "$event" = Stop ]; then
  # Telegram refuses a whole rich message over an image it cannot fetch, so a local one keeps only its alt text.
  last=$(jq -r '.last_assistant_message // ""
    | gsub("!\\[(?<alt>[^]]*)\\]\\((?!https?://)[^)]*\\)"; if .alt == "" then "" else "*\(.alt)*" end)
    | if length > 3500 then .[:3500] + "..." else . end' <<<"$input")
  text+=$'\nDone.\n\n'"$last"
else
  text+=$'\n'"Claude needs your permission to use $(jq -r 'if .tool_name then "`\(.tool_name)`" else "a tool" end' <<<"$input")."
fi

api="https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN"
# The home line resets some new connections mid-handshake, so a send retries before it gives up.
send() {
  curl -fsS --max-time 5 --retry 2 --retry-all-errors --retry-max-time 5 -o /dev/null \
    --data-urlencode "chat_id=$TELEGRAM_CHAT_ID" "$@"
}
# A rich message renders Claude's markdown as is; anything it still refuses goes as plain text.
send --data-urlencode "rich_message=$(jq -n --arg md "$text" '{markdown: $md}')" "$api/sendRichMessage" ||
  send --data-urlencode "text=$text" "$api/sendMessage"
