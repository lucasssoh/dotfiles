#!/usr/bin/env bash
# Install the Kiwi Ears Coda's udev rule and apply it to a Coda already plugged in.
. "$(dirname "$(readlink -f "$0")")/../../../lib/hook.sh"

RULE_SRC="$REPO/config/hyprland/udev/90-kiwi-ears-coda.rules"
RULE_DST="/etc/udev/rules.d/90-kiwi-ears-coda.rules"

[ -f "$RULE_SRC" ] || { echo "missing rule: $RULE_SRC" >&2; exit 1; }

as_root install -Dm644 "$RULE_SRC" "$RULE_DST"
as_root udevadm control --reload-rules
# hidraw for WebHID, input so its keyboard is ignored.
as_root udevadm trigger --subsystem-match=hidraw --attr-match=idVendor=31b2 || true
as_root udevadm trigger --subsystem-match=input --attr-match=idVendor=31b2 || true
ok "udev rule installed"
