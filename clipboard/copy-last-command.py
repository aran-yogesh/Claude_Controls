#!/usr/bin/env python3
"""Copy the last shell command Claude wrote into the macOS clipboard.

Runs as a Stop hook. Reads the session transcript, finds the newest
assistant message, pulls the last ```bash-style fenced block out of it,
and pipes that text to pbcopy so the user can just paste it.
"""
import json, re, subprocess, sys

SHELL_LANGS = {"", "bash", "sh", "zsh", "shell", "console", "shellsession", "terminal"}
FENCE = re.compile(r"^[ \t]*```([a-zA-Z0-9_+-]*)[ \t]*\n(.*?)^[ \t]*```", re.S | re.M)
# Lines that are prose accidentally wrapped in a bare fence, not runnable commands.
NOT_A_COMMAND = re.compile(r"^\s*(#|//|\{|\[|<)")


def last_assistant_text(transcript_path):
    """Return the text of the most recent assistant message, or empty string."""
    try:
        with open(transcript_path) as f:
            lines = f.readlines()
    except OSError:
        return ""
    for line in reversed(lines):
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        if entry.get("type") != "assistant":
            continue
        parts = [
            b.get("text", "")
            for b in entry.get("message", {}).get("content", [])
            if isinstance(b, dict) and b.get("type") == "text"
        ]
        text = "\n".join(p for p in parts if p).strip()
        if text:
            return text
    return ""


def last_shell_block(text):
    """Return the last fenced code block that looks like shell commands."""
    for lang, body in reversed(FENCE.findall(text)):
        if lang.lower() not in SHELL_LANGS:
            continue
        body = body.strip()
        if body and not NOT_A_COMMAND.match(body):
            return body
    return ""


def main():
    """Read hook input, copy the command, and tell the user what was copied."""
    try:
        payload = json.load(sys.stdin)
    except ValueError:
        return
    command = last_shell_block(last_assistant_text(payload.get("transcript_path", "")))
    if not command:
        return
    subprocess.run(["pbcopy"], input=command, text=True, check=False)
    preview = command if len(command) <= 70 else command[:67] + "..."
    print(json.dumps({"systemMessage": f"clipboard: {preview.splitlines()[0]}"}))


main()
