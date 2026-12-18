#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
RULE_SRC="$DOTFILES_DIR/config/hyprland/udev/90-kiwi-ears-coda.rules"
RULE_DST="/etc/udev/rules.d/90-kiwi-ears-coda.rules"

[ -f "$RULE_SRC" ] || { echo "missing rule: $RULE_SRC" >&2; exit 1; }

install -Dm644 "$RULE_SRC" "$RULE_DST"
echo "installed $RULE_DST"

if command -v udevadm >/dev/null 2>&1; then
  udevadm control --reload-rules
  # Re-apply to an already-plugged Coda (idVendor 31b2): hidraw for WebHID,
  # input so its keyboard is ignored.
  udevadm trigger --subsystem-match=hidraw --attr-match=idVendor=31b2 2>/dev/null || true
  udevadm trigger --subsystem-match=input --attr-match=idVendor=31b2 2>/dev/null || true
fi

echo "udev reloaded. Replug the Kiwi Ears Coda once if the browser still cannot see it."
