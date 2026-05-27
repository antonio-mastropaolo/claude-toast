#!/usr/bin/env bash
# Remove Claude Toast hooks from ~/.claude/settings.json. Idempotent.
set -euo pipefail

SETTINGS="${HOME}/.claude/settings.json"
if [[ ! -f "$SETTINGS" ]]; then
  echo "no settings file at $SETTINGS — nothing to do"
  exit 0
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq is required (brew install jq)" >&2
  exit 1
fi

TMP="$(mktemp)"
jq '
  if .hooks then
    .hooks.Notification = ((.hooks.Notification // []) | map(select((.matcher // "") != "claude-toast"))) |
    .hooks.Stop = ((.hooks.Stop // []) | map(select((.matcher // "") != "claude-toast"))) |
    .hooks.UserPromptSubmit = ((.hooks.UserPromptSubmit // []) | map(select((.matcher // "") != "claude-toast-context")))
  else . end
' "$SETTINGS" > "$TMP"
mv "$TMP" "$SETTINGS"

echo "removed Claude Toast hooks from $SETTINGS"
