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
text="$HOSTNAME: ${cwd/#"$HOME"/\~}"

if [ "$event" = Stop ]; then
  last=$(jq -r '.last_assistant_message // ""
    | if length > 1500 then .[:1500] + "..." else . end' <<<"$input")
  text+=$'\nDone.\n\n'"$last"
else
  text+=$'\n'"Claude needs your permission to use $(jq -r '.tool_name // "a tool"' <<<"$input")."
fi

curl -fsS --max-time 10 -o /dev/null \
  --data-urlencode "chat_id=$TELEGRAM_CHAT_ID" \
  --data-urlencode "text=$text" \
  "https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/sendMessage"
