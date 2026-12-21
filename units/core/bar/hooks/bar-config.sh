#!/usr/bin/env bash
. "$(dirname "$(readlink -f "$0")")/../../../lib/hook.sh"

# bar.json: the bar's position, radius and gap, and `override` over the
# theme's own bar. Built from bar-position.json and bar-island.json when
# they are there, which are then kept as *.old. A bar.json from before
# `override` has its look moved into override.glass, the old file kept as
# bar.json.old: Glass looks as before, Ink and Tactique get their own bar.
dir="$REPO/config/hyprland/hypr"

result="$(python3 - "$dir" <<'PY'
import json, os, shutil, sys
d = sys.argv[1]
config = os.path.join(d, "bar.json")
personal = ("position", "gap", "radius")

def read(name):
    try:
        with open(os.path.join(d, name), encoding="utf-8") as f:
            v = json.load(f)
            return v if isinstance(v, dict) else {}
    except (OSError, ValueError):
        return {}

def dump(v, indent=""):
    """An object holding objects one key a line, the others on one line."""
    if isinstance(v, dict) and any(isinstance(x, dict) for x in v.values()):
        inner = indent + "  "
        rows = [f"{inner}{json.dumps(k)}: {dump(x, inner)}" for k, x in v.items()]
        return "{\n" + ",\n".join(rows) + "\n" + indent + "}"
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{json.dumps(k)}: {json.dumps(x, ensure_ascii=False)}" for k, x in v.items()) + " }" if v else "{}"
    return json.dumps(v, ensure_ascii=False)

def write(out):
    tmp = config + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(dump(out) + "\n")
    os.replace(tmp, config)

if os.path.lexists(config):
    try:
        with open(config, encoding="utf-8") as f:
            current = json.load(f)
    except (OSError, ValueError):
        print("kept")  # unreadable: the bar says why, nothing to move
        sys.exit()
    if not isinstance(current, dict) or "override" in current:
        print("kept")
        sys.exit()
    out = {k: current[k] for k in personal if k in current}
    look = {k: v for k, v in current.items() if k not in personal}
    out["override"] = {"glass": look} if look else {}
    shutil.copyfile(config, config + ".old")
    write(out)
    print("moved")
    sys.exit()

pos, isl = read("bar-position.json"), read("bar-island.json")
out = {"position": pos.get("position") if pos.get("position") in ("top", "bottom") else "top"}
if isl:
    shape = isl.get("shape") if isinstance(isl.get("shape"), dict) else {}
    fill = isl.get("fill") if isinstance(isl.get("fill"), dict) else {}
    text = isl.get("text") if isinstance(isl.get("text"), dict) else {}
    style = isl.get("style") if isinstance(isl.get("style"), str) else None
    out["override"] = {"glass": {
        "center": shape.get("style") or style or "island",
        "fill": {
            "colour": fill.get("colour", isl.get("background", "#2c2c2e")),
            "opacity": fill.get("opacity", isl.get("opacity", 0.2)),
            "blur": fill.get("blur", isl.get("blur", False)),
        },
        "text": {
            "mode": text.get("mode", isl.get("mode", "dynamic")),
            "colour": text.get("colour", isl["text"] if isinstance(isl.get("text"), str) else "#f2f2f7"),
        },
    }}
else:
    out["override"] = {}
write(out)
for name in ("bar-position.json", "bar-island.json"):
    p = os.path.join(d, name)
    if os.path.isfile(p):
        os.replace(p, p + ".old")
print("written")
PY
)"

case "$result" in
    moved) ok "bar.json: its look moved into override.glass (bar.json.old kept)" ;;
    written) ok "bar.json written" ;;
    *) ok "existing bar.json kept" ;;
esac
