# Claude Toast

A macOS menu-bar agent that replaces Claude Code's default system notification banner with a custom-styled floating toast in the top-right of your screen.

## Architecture

- **Agent app** (`LSUIElement=true`, no Dock icon) sits in the menu bar.
- **HTTP listener** on `127.0.0.1:8765` (configurable via `CLAUDE_TOAST_PORT`) accepts `POST /toast` requests.
- **Borderless floating windows** stack top-right and host a SwiftUI `ToastView`.
- **Hook scripts** patch `~/.claude/settings.json` so Claude Code's `Notification` and `UserPromptSubmit` hooks forward to the local listener (the Stop hook is intentionally not installed — it fires on every assistant turn end and is too noisy).

## Build

Requires Xcode command-line tools, [xcodegen](https://github.com/yonaskolb/XcodeGen), and `jq`.

```bash
cd claude-toast
xcodegen generate
xcodebuild -project ClaudeToast.xcodeproj -scheme ClaudeToast -configuration Release \
  -derivedDataPath build SYMROOT=build/Products build
```

The built bundle lives at `build/Products/Release/ClaudeToast.app`.

## Run

```bash
open build/Products/Release/ClaudeToast.app
```

A bell icon appears in the menu bar. Menu items:

- **Test toast** — fires a sample success toast
- **Mute** — drops incoming POSTs while toggled on
- **Quit** — exits

## Manual test

```bash
curl -X POST http://127.0.0.1:8765/toast \
  -H 'Content-Type: application/json' \
  -d '{"title":"Hello","body":"From curl","level":"success"}'
```

Expected: `HTTP/1.1 204 No Content` and a toast appears in the top-right.

## Payload schema

```jsonc
{
  "title":    "string",                                 // required
  "body":     "string",                                 // required
  "level":    "info" | "success" | "warning" | "error", // required
  "icon":     "sf-symbol-name",                         // optional, overrides level default
  "progress": 0.0,                                      // optional, 0..1, renders a progress bar
  "duration": 5.0,                                      // optional, seconds, default 5
  "meta":     "string"                                  // optional, shown as the project/session label (e.g. "my-repo · a1b2c3d4")
}
```

The listener binds to `127.0.0.1` only and rejects requests whose `Host` header is not `127.0.0.1`, `localhost`, or `::1`.

## Install Claude Code hooks

```bash
./hooks/install.sh    # idempotent — re-running cleans up old entries
./hooks/uninstall.sh
```

The installer patches `~/.claude/settings.json` with two hooks, both marked with a unique `matcher` so they can be cleanly removed:

| Hook event | Matcher | Script | What it does |
|---|---|---|---|
| `Notification` | `claude-toast` | `hooks/notify.sh` | Forwards permission prompts / idle waits to the toast listener, including the project folder + short session id as `meta`. |
| `UserPromptSubmit` | `claude-toast-context` | `hooks/context-watch.sh` | Fires a `warning` toast **once per session** when the conversation transcript first crosses `CLAUDE_TOAST_CONTEXT_THRESHOLD` tokens (default `500000`). State sentinel at `~/.claude-toast/state/<session_id>.500k`. |

Both scripts pass project + session info through to the toast `meta` field, so you can see *which* Claude session generated *which* notification.

## Design

The visible toast styling is owned by `design/ToastMockup.swift` and described in `DESIGN.md` (both produced by the ui-designer). Integration: copy `design/ToastMockup.swift` over `Sources/ToastView.swift`, rebuild.
