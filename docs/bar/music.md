# Music

Your music player, one key away: Spotify, or any other.

Press `Super + M`. The first time, choose your player in the list. After that, the key shows it, or puts it away when it's in front. The music goes on.

| Where | What it does |
|---|---|
| Playback keys | Drive what's playing. When nothing is, your player. With no player open, Play starts yours |
| [Centre island](island.md) | Shows the track. Click to play or pause, right-click to open the player |
| Chip, among the [open apps](launchers.md) | Dimmed when the player runs without a window. Click it for the track, the controls, Open and Quit |

To choose another player:

```bash
~/.config/hypr/scripts/music.py pick
```

## Settings

The choice is kept in `~/.config/hypr/music.json`. Only `desktop` is required:

```json
{ "desktop": "com.spotify.Client" }
```

| Key | Sets | Default |
|---|---|---|
| `desktop` | The player's desktop entry | required |
| `label` | Its name in the bar | the entry's name |
| `icon` | An icon name, or the path of an image | the entry's icon |
| `class` | Its window's class, as `hyprctl clients` shows it | from the entry |
| `process` | Its process's name | from the entry |
| `player` | Its name in `playerctl -l`, when the drawer doesn't show the track | none |
| `toggle` | The command `Super + M` runs, for a player that hides by itself | none |
| `background` | The command that starts it without a window, when you log in | none |
| `actions` | More rows in its drawer | none |

An action has a `label`, a `command` and, if you like, a `glyph` from [MingCute](https://www.mingcute.com):

```json
{
  "desktop": "com.spotify.Client",
  "actions": [
    { "label": "Copy title", "command": "playerctl -p spotify metadata title | wl-copy" }
  ]
}
```

The bar applies the file when you save it. [Demo mode](index.md#demo-mode) hides the chip.
