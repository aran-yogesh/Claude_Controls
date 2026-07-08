#!/bin/bash
# Claude Code Notification hook: macOS banner that, when clicked,
# focuses the terminal app the session is running in.
# Reads the hook's JSON payload on stdin.

input=$(cat)
msg=$(printf '%s' "$input" | jq -r '.message // "Claude Code needs your attention"')
dir=$(basename "$(printf '%s' "$input" | jq -r '.cwd // "?"')")

# Map the launching terminal (inherited env) to its app bundle id
case "$TERM_PROGRAM" in
  WarpTerminal)   bundle="dev.warp.Warp-Stable" ;;
  iTerm.app)      bundle="com.googlecode.iterm2" ;;
  Apple_Terminal) bundle="com.apple.Terminal" ;;
  vscode)         bundle="com.microsoft.VSCode" ;;
  cursor)         bundle="com.todesktop.230313mzl4w4u92" ;;
  ghostty)        bundle="com.mitchellh.ghostty" ;;
  kitty)          bundle="net.kovidgoyal.kitty" ;;
  *)              bundle="" ;;
esac

# Prefer the native helper app (UNUserNotificationCenter: clicks relaunch it
# and it focuses the target terminal). Fallbacks below are click-less.
notifier="$HOME/Applications/ClaudeNotifier.app/Contents/MacOS/ClaudeNotifier"
if [ -x "$notifier" ]; then
  "$notifier" --message "$msg" --subtitle "Session: $dir" --bundle "$bundle" &
  exit 0
fi

tn=$(command -v terminal-notifier || echo /opt/homebrew/bin/terminal-notifier)
if [ -x "$tn" ]; then
  # click runs `open` to focus the terminal app; also drops a marker for debugging
  "$tn" -title "Claude Code" -subtitle "Session: $dir" -message "$msg" \
    -sound Glass ${bundle:+-execute "open -b $bundle; date > /tmp/claude-click-proof"} -group "claude-$dir"
else
  # Fallback: plain (non-clickable) notification
  osascript -e 'on run argv' \
    -e 'display notification (item 1 of argv) with title "Claude Code" subtitle ("Session: " & item 2 of argv) sound name "Glass"' \
    -e 'end run' "$msg" "$dir"
fi
