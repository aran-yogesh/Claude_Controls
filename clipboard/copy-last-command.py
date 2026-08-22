#!/usr/bin/env python3
"""Copy the last shell command Claude wrote into the macOS clipboard.

Run it by hand (`ccc`) and it reads your newest session transcript; run it as a
Claude Code hook and it reads the transcript named on stdin. Either way it finds
the last ```bash-style fenced block and pipes it to pbcopy.
"""
import glob, json, os, re, subprocess, sys

SHELL_LANGS = {"bash", "sh", "zsh", "shell"}
FENCE = re.compile(r"^[ \t]*```([a-zA-Z0-9_+-]*)[ \t]*\n(.*?)^[ \t]*```", re.S | re.M)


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
        text = "\n".join(
            b.get("text", "")
            for b in entry.get("message", {}).get("content", [])
            if isinstance(b, dict) and b.get("type") == "text"
        ).strip()
        if text:
            return text
    return ""


def last_shell_block(text):
    """Return the last fenced code block tagged as a shell language."""
    for lang, body in reversed(FENCE.findall(text)):
        if lang.lower() in SHELL_LANGS and body.strip():
            return body.strip()
    return ""


def newest_transcript():
    """Return the path of the most recently written session transcript."""
    files = glob.glob(os.path.expanduser("~/.claude/projects/*/*.jsonl"))
    return max(files, key=os.path.getmtime) if files else ""


def transcript_from_stdin(raw):
    """Return the transcript path named in a hook's JSON payload, or empty."""
    try:
        return json.loads(raw).get("transcript_path", "")
    except ValueError:
        return ""


def main():
    """Copy the last command, from hook input on stdin or the newest transcript."""
    raw = "" if sys.stdin.isatty() else sys.stdin.read()
    path = transcript_from_stdin(raw) if raw.strip() else newest_transcript()
    command = last_shell_block(last_assistant_text(path))
    if not command:
        return
    subprocess.run(["pbcopy"], input=command, text=True, check=False)
    preview = command.splitlines()[0][:70]
    # Hooks parse stdout as JSON; a human wants plain text.
    print(json.dumps({"systemMessage": f"clipboard: {preview}"}) if raw else f"copied: {preview}")


main()
