# Login shells read /etc/profile.d in order, and openssh-askpass (pulled
# in by KDE) sets its own SSH_ASKPASS there, over the one hyprland.lua
# gives: ssh and git in a terminal asked in its window instead of on the
# bar's card. Named to come last, this puts Sésame's back, in a Hyprland
# session only.
if [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] && [ -x "$HOME/.local/bin/sesame-askpass" ]; then
    SSH_ASKPASS="$HOME/.local/bin/sesame-askpass"
    SSH_ASKPASS_REQUIRE=prefer
    export SSH_ASKPASS SSH_ASKPASS_REQUIRE
fi
