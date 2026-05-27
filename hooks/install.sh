#!/usr/bin/env bash
# Idempotently patch ~/.claude/settings.json to install Claude Toast hooks.
# Adds a Notification hook that POSTs to the local ClaudeToast listener.
# (The Stop hook was removed — it fired on every assistant turn, which was noisy.
# Existing claude-toast Stop entries from prior installs are stripped below.)
set -euo pipefail

SETTINGS="${HOME}/.claude/settings.json"
PORT="${CLAUDE_TOAST_PORT:-8765}"
URL="http://127.0.0.1:${PORT}/toast"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NOTIFY_SCRIPT="${SCRIPT_DIR}/notify.sh"
CONTEXT_WATCH="${SCRIPT_DIR}/context-watch.sh"

mkdir -p "$(dirname "$SETTINGS")"
if [[ ! -f "$SETTINGS" ]]; then
  echo "{}" > "$SETTINGS"
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq is required (brew install jq)" >&2
  exit 1
fi

# Notification hook: fires when Claude Code wants to display a system notification
# (permission prompts, idle waits). Delegates to notify.sh so it can include
# the project folder + session id in the toast's meta line.
# The Stop hook is intentionally NOT installed — it fired on every assistant
# turn end, which was too noisy.
NOTIF_CMD="${NOTIFY_SCRIPT}"

# Context watcher: fires once per session when context first crosses
# CLAUDE_TOAST_CONTEXT_THRESHOLD tokens (default 500_000).
CONTEXT_CMD="${CONTEXT_WATCH}"
chmod +x "$NOTIFY_SCRIPT" "$CONTEXT_WATCH" 2>/dev/null || true

# Use jq to merge in our hooks without clobbering anything else.
TMP="$(mktemp)"
jq \
  --arg notif "$NOTIF_CMD" \
  --arg context "$CONTEXT_CMD" \
  '
  .hooks //= {} |
  .hooks.Notification //= [] |
  .hooks.Stop //= [] |
  .hooks.UserPromptSubmit //= [] |
  # Remove any prior ClaudeToast entries (markers: "claude-toast" / "claude-toast-context").
  # We still strip Stop entries so re-running this script cleans up older installs.
  .hooks.Notification |= [.[] | select((.matcher // "") != "claude-toast")] |
  .hooks.Stop |= [.[] | select((.matcher // "") != "claude-toast")] |
  .hooks.UserPromptSubmit |= [.[] | select((.matcher // "") != "claude-toast-context")] |
  .hooks.Notification += [{
    matcher: "claude-toast",
    hooks: [{ type: "command", command: $notif }]
  }] |
  .hooks.UserPromptSubmit += [{
    matcher: "claude-toast-context",
    hooks: [{ type: "command", command: $context }]
  }]
  ' "$SETTINGS" > "$TMP"
mv "$TMP" "$SETTINGS"

echo "installed Claude Toast hooks → $SETTINGS"
echo "POST target:        $URL"
echo "context-watch:      $CONTEXT_WATCH  (threshold: ${CLAUDE_TOAST_CONTEXT_THRESHOLD:-500000} tokens)"
