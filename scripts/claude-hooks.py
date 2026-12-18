#!/usr/bin/env python3
"""Connect Claude Code to Mauro Notch, or disconnect it again.

    scripts/claude-hooks.py install   ~/.claude ~/.claude-personal
    scripts/claude-hooks.py uninstall ~/.claude ~/.claude-personal

Only hooks that call the notch are added or removed; everything else in
settings.json stays as it is. A backup is written next to it first.
"""
import json
import os
import secrets
import shutil
import sys
from pathlib import Path

PORT = 48127
MARKER = f"http://127.0.0.1:{PORT}/hook"
HEADER_FILE = Path.home() / ".config/mauro-notch/header"

# Always silent and successful, so Claude Code never notices when the app is closed.
COMMAND = (
    "/usr/bin/curl -q -s -m 1 --noproxy '*' -o /dev/null "
    '-H "@$HOME/.config/mauro-notch/header" -H "Expect:" '
    '-H "Content-Type: application/json" '
    '-H "X-Notch-Project: ${CLAUDE_PROJECT_DIR##*/}" '
    '-H "X-Notch-Dir: $CLAUDE_PROJECT_DIR" '
    # The app the session runs in, so a click can jump back to it.
    '-H "X-Notch-App: $__CFBundleIdentifier" '
    f"--data-binary @- {MARKER} 2>/dev/null || true"
)

# event -> (matcher, run in background)
EVENTS = {
    "UserPromptSubmit": (None, False),
    "Notification": (
        "permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input|idle_prompt", False),
    # Before each tool, to show what Claude is doing right now.
    "PreToolUse": (None, True),
    "PostToolUse": (None, True),
    "PostToolUseFailure": (None, True),
    "Stop": (None, False),
    "StopFailure": (None, False),
    "SessionEnd": (None, False),
}


def ensure_token():
    if HEADER_FILE.exists():
        return
    HEADER_FILE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    fd = os.open(HEADER_FILE, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(f"X-Notch-Token: {secrets.token_hex(24)}\n")


def without_notch(settings):
    hooks = settings.get("hooks", {})
    for event in list(hooks):
        groups = []
        for group in hooks[event]:
            kept = [h for h in group.get("hooks", []) if MARKER not in h.get("command", "")]
            if kept or not group.get("hooks"):
                groups.append({**group, "hooks": kept})
        if groups:
            hooks[event] = groups
        else:
            del hooks[event]
    if "hooks" in settings and not hooks:
        del settings["hooks"]


def add_notch(settings):
    hooks = settings.setdefault("hooks", {})
    for event, (matcher, background) in EVENTS.items():
        hook = {"type": "command", "command": COMMAND, "timeout": 2}
        if background:
            hook["async"] = True
        group = {"hooks": [hook]}
        if matcher:
            group = {"matcher": matcher, **group}
        hooks.setdefault(event, []).append(group)


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in ("install", "uninstall"):
        sys.exit(__doc__)
    if sys.argv[1] == "install":
        ensure_token()
    for folder in sys.argv[2:]:
        path = Path(folder).expanduser() / "settings.json"
        if not path.parent.is_dir():
            sys.exit(f"{path.parent} does not exist")
        settings = json.loads(path.read_text()) if path.exists() else {}
        if path.exists():
            shutil.copy2(path, path.with_name("settings.json.before-notch"))
        without_notch(settings)
        if sys.argv[1] == "install":
            add_notch(settings)
        temp = path.with_name("settings.json.notch-tmp")
        temp.write_text(json.dumps(settings, indent=2, ensure_ascii=False) + "\n")
        temp.replace(path)
        print(f"{sys.argv[1]}: {path}")


if __name__ == "__main__":
    main()
