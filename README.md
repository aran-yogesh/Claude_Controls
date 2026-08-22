# claude-controls

Small utilities for controlling and monitoring [Claude Code](https://claude.com/claude-code) sessions on macOS.

## notifier — clickable permission notifications

When a Claude Code session asks for permission (or sits waiting for input) while
you're working in another app, you get a macOS notification with the project
name — and **clicking it focuses the terminal running that session**.

Works with Warp, iTerm2, Terminal.app, VS Code, Cursor, Ghostty, and kitty.

### Why a custom Swift app?

Every off-the-shelf CLI notifier (`terminal-notifier`, Hammerspoon's
`hs.notify`, `alerter`) is built on Apple's deprecated `NSUserNotification`
API. On recent macOS (26+), their banners either don't render or their click
events are silently dropped — so "click to focus" is impossible with them.

The only mechanism that works is the modern `UNUserNotificationCenter` API,
which requires a real app bundle. So `notifier/main.swift` (~100 lines) is a
tiny background app: it wakes up to post the notification and exits; when you
click the banner, macOS relaunches it and it focuses the terminal that owns
the session. No menu bar icon, no background process.

### How it fits together

```
Claude Code permission prompt
        │  Notification hook (settings.json)
        ▼
claude-notify.sh        reads hook JSON, maps $TERM_PROGRAM → app bundle id
        │
        ▼
ClaudeNotifier.app      posts banner via UNUserNotificationCenter
        │  (user clicks)
        ▼
macOS relaunches the app → it focuses the terminal (NSWorkspace)
```

### Install

Requires Xcode Command Line Tools (`xcode-select --install`).

```bash
# 1. Build the app
cd notifier
mkdir -p ~/Applications/ClaudeNotifier.app/Contents/{MacOS,Resources}
cp Info.plist ~/Applications/ClaudeNotifier.app/Contents/
swiftc -O main.swift -o ~/Applications/ClaudeNotifier.app/Contents/MacOS/ClaudeNotifier

# optional: generate the app icon (orange starburst)
swift make_icon.swift icon_1024.png
mkdir -p AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s icon_1024.png --out AppIcon.iconset/icon_${s}x${s}.png
  sips -z $((s*2)) $((s*2)) icon_1024.png --out AppIcon.iconset/icon_${s}x${s}@2x.png
done
iconutil -c icns AppIcon.iconset -o ~/Applications/ClaudeNotifier.app/Contents/Resources/AppIcon.icns

codesign --force -s - ~/Applications/ClaudeNotifier.app

# 2. Install the hook script
cp claude-notify.sh ~/.claude/claude-notify.sh
chmod +x ~/.claude/claude-notify.sh
```

Then add the hook to `~/.claude/settings.json`:

```json
{
  "hooks": {
    "Notification": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "bash ~/.claude/claude-notify.sh 2>/dev/null || true"
          }
        ]
      }
    ]
  }
}
```

On the first notification, macOS asks to allow notifications from
"Claude Notifier" — click Allow.

### Notes

- Clicking focuses the right terminal **app**; jumping to the exact tab isn't
  possible in Warp (no scripting API for tab selection).
- If your terminal isn't in the `case "$TERM_PROGRAM"` map in
  `claude-notify.sh`, add its bundle id (find it with
  `osascript -e 'id of app "YourTerminal"'`).
- The app is ad-hoc signed, so it only runs on the machine that built it —
  that's why the install step compiles from source.

## statusline — context & session info in your prompt footer

A custom status line showing the model name, live context-window usage
(parsed from the session transcript, with 1M-context model detection),
session duration, and current directory — color-coded.

### Install

```bash
cp statusline/statusline-command.sh ~/.claude/statusline-command.sh
chmod +x ~/.claude/statusline-command.sh
```

Then in `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash ~/.claude/statusline-command.sh"
  }
}
```

## clipboard — copy the command Claude just gave you

Claude prints a shell command, you type `ccc`, it's on your clipboard. Paste
and run.

Selecting it by hand doesn't work well: the terminal injects newlines at the
column width, so a long command pastes back **broken**. This reads the command
out of the session transcript instead, so it arrives intact.

```
$ ccc
copied: du -sh ~/Downloads/* | sort -rh | head -10
```

### How it fits together

```
copy-last-command.py
        │
        ├─ stdin is a tty  → newest ~/.claude/projects/*/*.jsonl
        └─ stdin is JSON   → transcript_path from the hook payload
        │
        ├─ newest assistant message
        ├─ last ```bash / ```sh / ```zsh / ```shell fenced block
        ▼
      pbcopy
```

Blocks tagged anything else (`json`, `python`, …) are skipped, so a reply
ending in a config example still gives you the command above it.

### Install

```bash
mkdir -p ~/.claude/hooks
cp clipboard/copy-last-command.py ~/.claude/hooks/
chmod +x ~/.claude/hooks/copy-last-command.py
echo 'alias ccc="python3 ~/.claude/hooks/copy-last-command.py"' >> ~/.zshrc
```

Open a new shell and `ccc` works. No `settings.json` changes, nothing to reload.

### Running it as a hook instead

The same script works as a `Stop` hook, copying automatically after every reply
with no `ccc` needed:

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "python3 ~/.claude/hooks/copy-last-command.py 2>/dev/null || true",
            "timeout": 5
          }
        ]
      }
    ]
  }
}
```

Worth knowing before you do: it fires on *every* turn and silently replaces
whatever you had on the clipboard, including things you copied from elsewhere
and still wanted. `ccc` on demand avoids that, which is why it's the default
here.

### Notes

- A reply with no shell command leaves the clipboard untouched.
- Several commands in one reply — you get the **last** one.
- Only the newest assistant message is searched.
- Missing transcript or malformed input exits silently, never interrupting a session.
