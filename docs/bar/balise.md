# Balise

Wi-Fi, Bluetooth, Ethernet and screen settings, in a drawer of the bar.

<picture><source media="(prefers-color-scheme: dark)" srcset="../screenshots/balise-dark.webp"><img src="../screenshots/balise.webp" alt="The Balise drawer"></picture>

## Open it

Click the network icon, in the right-hand group of the bar. From a key or a script:

```bash
qs -c bar ipc call bar toggleBalise
```

## In the drawer

| Tile | Does |
|---|---|
| Wi-Fi | Lists the networks in range. Pick one to join it |
| Bluetooth | Lists the paired devices and the ones nearby |
| Ethernet | Shows the wired connection |
| Brightness | The slider on the right. On an external screen, the screen's own brightness, if it supports DDC/CI |
| Night mode | Warms the colours. Also on `Super + N`. See [displays](../session/displays.md#night-mode) |
| HDR | Turns HDR on or off for the screen the drawer is on. See [displays](../session/displays.md#hdr) |
| *Screen name* | On an external screen that supports DDC/CI: its brightness, warmth, colour preset, and turning it off |
| Dark mode | Switches the shell, GTK apps and browsers between light and dark. A light and dark [wallpaper](../session/wallpapers.md) follows |
| Screenshot | Takes one. See [Screenshot](../tools/screenshot.md) |

A setting that needs administrator rights asks for the password, on [Sésame](../tools/sesame.md)'s card.

## External screens

With the [`lueur`](../units.md) unit, the brightness keys, the slider and the screen's row set an external screen through DDC/CI. If nothing shows, turn on DDC/CI in the screen's own menu.

From a terminal:

```bash
lueur list                        # the screens and their settings
lueur set brightness 60           # 0–100; also contrast, warmth
lueur set preset "6500 K"
lueur set input HDMI-1 DP-1       # an input, on the screen at DP-1
```

While Lueur runs, it alone talks to the screens: `ddcutil` waits.

## Share a Wi-Fi network

A saved network, as a QR code in the terminal:

```bash
balise wifi-share <ssid>
```

## Limits

Balise doesn't manage VPNs.
