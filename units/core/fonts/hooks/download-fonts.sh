#!/usr/bin/env bash
# Nerd Fonts and MiSans Latin into ~/.local/share/fonts, when absent.
. "$(dirname "$(readlink -f "$0")")/../../../lib/hook.sh"

FONT_DIR="$HOME/.local/share/fonts"
mkdir -p "$FONT_DIR"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
added=0

# archive name (Nerd Fonts release) -> family name it installs. Cascadia
# Code ships as "CaskaydiaCove": matched by the archive name, it was never
# found and got downloaded again on every run.
declare -A FAMILY=(
    [JetBrainsMono]="JetBrainsMono Nerd Font"
    [Iosevka]="Iosevka Nerd Font"
    [CascadiaCode]="CaskaydiaCove Nerd Font"
)
for font in JetBrainsMono Iosevka CascadiaCode; do
    if fc-list : family | grep -iF "${FAMILY[$font]}" >/dev/null; then
        info "$font already installed"
        continue
    fi
    info "downloading $font Nerd Font"
    curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${font}.zip" -o "$tmp/$font.zip"
    mkdir -p "$FONT_DIR/$font"
    unzip -oq "$tmp/$font.zip" -d "$FONT_DIR/$font"
    added=1
done

# MiSans Latin: the UI font of the bar, Fuzzel, Roue and Prisme. Only the
# static TTFs are kept.
if fc-list : family | grep -i "MiSans Latin" >/dev/null; then
    info "MiSans Latin already installed"
else
    info "downloading MiSans Latin"
    curl -fsSL "https://hyperos.mi.com/font-download/MiSans_Latin.zip" -o "$tmp/misans.zip"
    mkdir -p "$FONT_DIR/MiSansLatin"
    unzip -oqj "$tmp/misans.zip" "MiSans Latin/ttf/*.ttf" -d "$FONT_DIR/MiSansLatin"
    added=1
fi

# Fredoka, the rounded face of the cartoon shell theme. Pinned to a commit
# and checked by sha256: the file is a variable TTF (width + weight), so a
# future upstream edit would otherwise change every cartoon title silently.
FREDOKA_COMMIT="eda3fe521878f70de0e2d91fd6d800f93f8c4758"
FREDOKA_SHA256="2ba02e68b152868aef9ba28e24b3648c7d457fe6f25c761f2c2c53fb61a73fc8"
if fc-list : family | grep -iF "Fredoka" >/dev/null; then
    info "Fredoka already installed"
else
    info "downloading Fredoka"
    curl -fsSL "https://raw.githubusercontent.com/google/fonts/$FREDOKA_COMMIT/ofl/fredoka/Fredoka%5Bwdth,wght%5D.ttf" -o "$tmp/Fredoka.ttf"
    echo "$FREDOKA_SHA256  $tmp/Fredoka.ttf" | sha256sum -c -
    mkdir -p "$FONT_DIR/Fredoka"
    cp "$tmp/Fredoka.ttf" "$FONT_DIR/Fredoka/Fredoka.ttf"
    added=1
fi

# Chakra Petch, the chamfered face of the themes that cut their corners
# (Braise, Volt, Abysse, Arcade). Static TTFs, the four weights the shell
# uses, pinned like Fredoka.
CHAKRA_COMMIT="eda3fe521878f70de0e2d91fd6d800f93f8c4758"
CHAKRA_SHA256=(
    "Regular 98fcd638baa5c81ff0316b7538ce330ee3b23b1302726de3526d5933a8ecf986"
    "Medium d480f4f97405fac3600652e2e14fd0b14339031c0af4da11582994878f04d919"
    "SemiBold 45264de3204ddbd5fb3e14a2402acd5c630d16650ae5fc221d2c52da46a6734b"
    "Bold 65fbf76d95651697275e19db4d717c0e95a789ddd3476478b05292104db278a0"
)
if fc-list : family | grep -iF "Chakra Petch" >/dev/null; then
    info "Chakra Petch already installed"
else
    info "downloading Chakra Petch"
    mkdir -p "$FONT_DIR/ChakraPetch"
    for entry in "${CHAKRA_SHA256[@]}"; do
        weight="${entry%% *}"
        sum="${entry#* }"
        curl -fsSL "https://raw.githubusercontent.com/google/fonts/$CHAKRA_COMMIT/ofl/chakrapetch/ChakraPetch-$weight.ttf" -o "$tmp/ChakraPetch-$weight.ttf"
        echo "$sum  $tmp/ChakraPetch-$weight.ttf" | sha256sum -c -
        cp "$tmp/ChakraPetch-$weight.ttf" "$FONT_DIR/ChakraPetch/ChakraPetch-$weight.ttf"
    done
    added=1
fi

[ "$added" = 1 ] && fc-cache -f "$FONT_DIR"
ok "fonts in place"
