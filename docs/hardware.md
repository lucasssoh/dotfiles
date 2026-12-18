# Hardware detection

The `hardware` unit installs the drivers and tools for the CPU and GPU. The profiles and package lists are in [`scripts/lib/hardware.sh`](../scripts/lib/hardware.sh).

To see what it finds without installing anything:

```bash
./scripts/hardware-detect.sh             # full report: packages, codec swaps, things to do by hand
./scripts/hardware-detect.sh --packages  # just the package names
./scripts/hardware-detect.sh --notes     # just the things to do by hand
./scripts/hardware-detect.sh --json      # for scripts
```

## Profiles

| Profile | Matches | Adds |
|---|---|---|
| Intel, recent | Gen8 (Broadwell) and newer by name, and any model ≥ `0x8C` (Tiger Lake onwards) | The iHD VAAPI driver, oneVPL, `intel_gpu_top`, `thermald` |
| Intel, older | Older Intel chips, or ones it doesn't recognise | `thermald` |
| AMD | Any AMD chip. Zen is family ≥ `0x17` | `radeontop` |
| Every machine | | SOF audio firmware, `power-profiles-daemon`, `fwupd`, `vainfo` and `vulkaninfo`, sensor and inventory tools, `powertop` and `turbostat` |

## Codec swaps

For H.264 and HEVC decoding in hardware, the unit turns on RPM Fusion (free and nonfree) and swaps three packages:

| Fedora package | Replaced by |
|---|---|
| `ffmpeg-free` | `ffmpeg` |
| `libva-intel-media-driver` | `intel-media-driver` |
| `mesa-va-drivers` | `mesa-va-drivers-freeworld` |

Restart Firefox and mpv afterwards. A warning shows if `vainfo` still reports no H.264 decoding. The list is `hw_codec_swaps` in `hardware.sh`.

## Things to do by hand

Listed at the end of the install, to do by hand:

- Lenovo's battery conservation mode. The bar's [power drawer](bar/power.md) switches it too;
- the NVIDIA proprietary driver;
- `i915.enable_dpcd_backlight`, to make the brightness keys work on OLED screens.

## UGREEN dock

The dock's USB hubs never go to sleep, so a keyboard or mouse receiver plugged into it is always seen. Other USB devices still sleep when idle.

## Kiwi Ears Coda

The `kiwi-coda-peq` unit lets the browser reach the DAC, so its equalizer can be set at [equalizer.kiwiears.com](https://equalizer.kiwiears.com/). The curve is stored in the DAC.

The DAC also announces a small keyboard, which the system ignores: it has no buttons, and when it restarts after a preset is applied it could leave a key stuck down.

The volume is set by the computer, down to 1 %. The DAC stays at 60 out of 100, set again each time it is plugged in. To change that level, edit [`90-kiwi-ears-coda.rules`](../config/hyprland/udev/90-kiwi-ears-coda.rules) and run `cc-pkg-mng install kiwi-coda-peq`.

## Measuring power

Run `powertop` or `turbostat` as root. On Meteor Lake, trust `turbostat` over `powertop` for package C-state figures.

## When it runs

It runs with every install, and again after an `upgrade` or an edit that changes the profiles in `hardware.sh`. To run it by hand:

```bash
cc-pkg-mng install hardware
```

If some packages fail to install, they're listed at the end.
