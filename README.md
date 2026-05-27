# Claude Toast

A macOS menu-bar agent that replaces Claude Code's default system notification banner with a custom-styled floating toast in the top-right of your screen.

## Architecture

- **Agent app** (`LSUIElement=true`, no Dock icon) sits in the menu bar.
- **HTTP listener** on `127.0.0.1:8765` (configurable via `CLAUDE_TOAST_PORT`) accepts `POST /toast` requests.
- **Borderless floating windows** stack top-right and host a SwiftUI `ToastView`.
- **Hook scripts** patch `~/.claude/settings.json` so Claude Code's Notification + Stop hooks `curl` the local listener.

## Build

Requires Xcode command-line tools, [xcodegen](https://github.com/yonaskolb/XcodeGen), and `jq`.

```bash
cd /Users/amastro/Projects/claude-toast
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
  "icon":     "sf-symbol-name",                         // optional
  "progress": 0.0,                                      // optional, 0..1, renders a progress bar
  "duration": 5.0                                       // optional, seconds, default 5
}
```

The listener binds to `127.0.0.1` only and rejects requests whose `Host` header is not `127.0.0.1`, `localhost`, or `::1`.

## Install Claude Code hooks

```bash
./hooks/install.sh    # idempotent
./hooks/uninstall.sh
```

The installer adds entries under `hooks.Notification` and `hooks.Stop` in `~/.claude/settings.json`, marked with `matcher: "claude-toast"`. Shape:

```json
{
  "hooks": {
    "Notification": [
      {
        "matcher": "claude-toast",
        "hooks": [{ "type": "command", "command": "curl -sS -X POST http://127.0.0.1:8765/toast ..." }]
      }
    ],
    "Stop": [
      {
        "matcher": "claude-toast",
        "hooks": [{ "type": "command", "command": "curl -sS -X POST http://127.0.0.1:8765/toast ..." }]
      }
    ]
  }
}
```

## Design

The visible toast styling is owned by `design/ToastMockup.swift` and described in `DESIGN.md` (both produced by the ui-designer). Integration: copy `design/ToastMockup.swift` over `Sources/ToastView.swift`, rebuild.
