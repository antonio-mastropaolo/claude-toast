#!/usr/bin/env bash
# Forward a Claude Code Notification hook event to the local ClaudeToast listener.
# Pulls the title/message from the hook payload (with env-var + default fallbacks)
# and ALWAYS includes the project folder + short session id in `meta` so the
# operator can see which project the notification came from.
set -euo pipefail

PORT="${CLAUDE_TOAST_PORT:-8765}"
URL="http://127.0.0.1:${PORT}/toast"

command -v jq >/dev/null 2>&1 || exit 0

PAYLOAD="$(cat || true)"

TITLE=""
MSG=""
CWD=""
SESSION_ID=""
if [[ -n "$PAYLOAD" ]]; then
  TITLE="$(printf '%s' "$PAYLOAD" | jq -r '.title // .notification.title // empty' 2>/dev/null || true)"
  MSG="$(printf '%s' "$PAYLOAD" | jq -r '.message // .notification.message // empty' 2>/dev/null || true)"
  CWD="$(printf '%s' "$PAYLOAD" | jq -r '.cwd // empty' 2>/dev/null || true)"
  SESSION_ID="$(printf '%s' "$PAYLOAD" | jq -r '.session_id // empty' 2>/dev/null || true)"
fi

TITLE="${TITLE:-${CLAUDE_NOTIFICATION_TITLE:-Claude Code}}"
MSG="${MSG:-${CLAUDE_NOTIFICATION_MESSAGE:-Claude needs your attention.}}"

PROJECT=""
[[ -n "$CWD" ]] && PROJECT="$(basename "$CWD")"
SHORT_ID="${SESSION_ID:0:8}"

if [[ -n "$PROJECT" && -n "$SHORT_ID" ]]; then
  META="${PROJECT} · ${SHORT_ID}"
elif [[ -n "$PROJECT" ]]; then
  META="$PROJECT"
elif [[ -n "$SHORT_ID" ]]; then
  META="session ${SHORT_ID}"
else
  META="claude-code"
fi

PAYLOAD_JSON="$(jq -nc \
  --arg title "$TITLE" \
  --arg body  "$MSG" \
  --arg meta  "$META" \
  '{title:$title, body:$body, level:"info", meta:$meta}')"

curl -sS -X POST "$URL" \
  -H 'Content-Type: application/json' \
  -d "$PAYLOAD_JSON" \
  >/dev/null || true
