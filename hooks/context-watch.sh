#!/usr/bin/env bash
# Fire a toast ONCE per Claude Code session when conversation context first
# crosses CLAUDE_TOAST_CONTEXT_THRESHOLD tokens (default 500_000).
# Wired into the UserPromptSubmit hook by install.sh.
#
# Reads the hook payload from stdin:
#   { "session_id": "...", "transcript_path": "...", "cwd": "...", ... }
# Computes context size from the latest assistant message's usage block in
# the JSONL transcript, and POSTs a warning toast if over threshold.
set -euo pipefail

PORT="${CLAUDE_TOAST_PORT:-8765}"
URL="http://127.0.0.1:${PORT}/toast"
THRESHOLD="${CLAUDE_TOAST_CONTEXT_THRESHOLD:-500000}"
STATE_DIR="${HOME}/.claude-toast/state"
mkdir -p "$STATE_DIR"

command -v jq >/dev/null 2>&1 || exit 0

PAYLOAD="$(cat || true)"
[[ -z "$PAYLOAD" ]] && exit 0

TRANSCRIPT="$(printf '%s' "$PAYLOAD" | jq -r '.transcript_path // empty' 2>/dev/null || true)"
SESSION_ID="$(printf '%s' "$PAYLOAD" | jq -r '.session_id // empty' 2>/dev/null || true)"
CWD="$(printf '%s' "$PAYLOAD" | jq -r '.cwd // empty' 2>/dev/null || true)"
[[ -z "$TRANSCRIPT" || -z "$SESSION_ID" ]] && exit 0
[[ ! -f "$TRANSCRIPT" ]] && exit 0

SENTINEL="${STATE_DIR}/${SESSION_ID}.500k"
[[ -f "$SENTINEL" ]] && exit 0

# Latest assistant message's usage block from the JSONL transcript.
USAGE="$(jq -s '
  [.[] | select((.type // "") == "assistant" and (.message.usage // empty))]
  | (last // {})
  | (.message.usage // {})
' "$TRANSCRIPT" 2>/dev/null || true)"
[[ -z "$USAGE" || "$USAGE" == "null" || "$USAGE" == "{}" ]] && exit 0

CONTEXT_SIZE="$(printf '%s' "$USAGE" | jq -r '
  ((.input_tokens // 0)
   + (.cache_creation_input_tokens // 0)
   + (.cache_read_input_tokens // 0)
   + (.output_tokens // 0))
' 2>/dev/null || echo 0)"
[[ "$CONTEXT_SIZE" =~ ^[0-9]+$ ]] || exit 0
[[ "$CONTEXT_SIZE" -lt "$THRESHOLD" ]] && exit 0

FORMATTED="$(awk -v n="$CONTEXT_SIZE" 'BEGIN { printf "%.1fK", n/1000 }')"
THRESHOLD_FMT="$(awk -v n="$THRESHOLD" 'BEGIN { printf "%dK", n/1000 }')"
SHORT_ID="${SESSION_ID:0:8}"
if [[ -n "$CWD" ]]; then
  META="$(basename "$CWD") · ${SHORT_ID}"
else
  META="session ${SHORT_ID}"
fi

PAYLOAD_JSON="$(jq -nc \
  --arg title "Context past ${THRESHOLD_FMT}" \
  --arg body "Now at ${FORMATTED} tokens — consider /compact." \
  --arg meta "$META" \
  '{title:$title, body:$body, level:"warning", meta:$meta, duration:8}')"

curl -sS -X POST "$URL" \
  -H 'Content-Type: application/json' \
  -d "$PAYLOAD_JSON" \
  >/dev/null || true

touch "$SENTINEL"
