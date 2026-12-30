#!/usr/bin/env python3
"""The music player the bar and the keys drive.

    music.py pick    choose it in fuzzel (the first Super+M)
    music.py start   start it with no window, at login, when it can

The choice is ~/.config/hypr/music.json. The bar reads it, and its keys are
described in quickshell/bar/services/MusicState.qml. `pick` writes the
desktop entry alone, the rest comes from it, and keeps the previous file as
music.json.old. It exits 1 when nothing was chosen.
"""

import configparser
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

HOME = Path.home()
CONFIG = HOME / ".config/hypr/music.json"


def read_config():
    try:
        data = json.loads(CONFIG.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def players():
    """(name, desktop id) of every installed music player, by name."""
    data_home = os.environ.get("XDG_DATA_HOME") or HOME / ".local/share"
    data_dirs = (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    found = {}
    for base in [data_home, *data_dirs]:
        apps = Path(base) / "applications"
        for path in sorted(apps.rglob("*.desktop")):
            app_id = "-".join(path.relative_to(apps).with_suffix("").parts)
            if app_id in found:  # an earlier directory wins, even to hide it
                continue
            entry = configparser.RawConfigParser(strict=False, interpolation=None)
            entry.optionxform = str
            try:
                entry.read(path, encoding="utf-8")
                main = entry["Desktop Entry"]
            except (configparser.Error, KeyError, UnicodeDecodeError):
                continue
            kinds = set(main.get("Categories", "").split(";"))
            hidden = "true" in (main.get("NoDisplay"), main.get("Hidden"))
            # A player of sound: not a mixer, an editor or a video player.
            music = "Audio" in kinds and kinds & {"Player", "Music"} and not kinds & {"Video", "TV"}
            found[app_id] = main.get("Name", app_id) if music and not hidden else None
    return sorted(((name, i) for i, name in found.items() if name), key=lambda e: e[0].lower())


def pick():
    entries = players()
    if not entries:
        subprocess.run(["notify-send", "-a", "Music", "No music player installed"])
        return 1
    current = str(read_config().get("desktop", "")).removesuffix(".desktop")
    lines = [f"{i}\t{'*' if app_id == current else ' '} {name}" for i, (name, app_id) in enumerate(entries)]
    proc = subprocess.run(
        ["fuzzel", "--dmenu", "--with-nth", "2", "--only-match", "--prompt", "Music player  "],
        input="\n".join(lines), text=True, capture_output=True,
    )
    try:
        app_id = entries[int(proc.stdout.split("\t", 1)[0])][1]
    except (ValueError, IndexError):
        return 1
    if app_id == current:  # its own settings stay
        CONFIG.touch()
        return 0
    if CONFIG.exists():
        os.replace(CONFIG, CONFIG.with_name("music.json.old"))
    fd, tmp = tempfile.mkstemp(dir=CONFIG.parent, prefix=".music.json.")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(json.dumps({"desktop": app_id}, indent=2) + "\n")
    os.chmod(tmp, 0o644)
    os.replace(tmp, CONFIG)
    return 0


def start():
    command = read_config().get("background")
    if isinstance(command, str) and command:
        os.environ["PATH"] = f"{HOME}/.local/bin:{os.environ.get('PATH', '/usr/bin')}"
        os.execvp("sh", ["sh", "-c", command])
    return 0


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command == "pick":
        sys.exit(pick())
    if command == "start":
        sys.exit(start())
    print("usage: music.py pick | start", file=sys.stderr)
    sys.exit(2)
