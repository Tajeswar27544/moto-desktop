# moto-desktop

Turn a Motorola phone into a Linux desktop with [scrcpy](https://github.com/Genymobile/scrcpy).

`moto-desktop` starts scrcpy with a virtual display, detects the display it just
created (by its `scrcpy` display name, so other sessions are left alone) and
opens Motorola's desktop UI on it. `moto-drawer` summons the app drawer on the
running desktop, so it can be bound to a key (`SUPER + D` on Hyprland/Omarchy).

## Requirements

- A Motorola phone with Smart Connect / Ready For (secondary display support)
- Linux with `adb` (`android-tools`) and `scrcpy`
- Optional: `curl` (Motorola icon), ImageMagick (icon sizes), `notify-send`,
  `update-desktop-database`, `gtk-update-icon-cache`, Hyprland (for the keybind)

## Install

One line:

```bash
curl -fsSL https://raw.githubusercontent.com/Tajeswar27544/moto-desktop/main/moto-desktop-install.sh | bash
```

Or from a clone:

```bash
git clone https://github.com/Tajeswar27544/moto-desktop
cd moto-desktop
./moto-desktop-install.sh
```

The installer writes, for the current user:

| Path | Purpose |
|---|---|
| `~/.local/bin/moto-desktop` | scrcpy launcher (opens the Motorola desktop) |
| `~/.local/bin/moto-drawer` | opens the app drawer on the running display |
| `~/.local/share/applications/moto-desktop.desktop` | app menu entry |
| `~/.local/share/icons/hicolor/*/apps/moto-desktop.png` | icon |
| `~/.config/hypr/bindings.lua` | `SUPER + D` binding, only if the file exists |

## Usage

- Launch **Motorola Desktop** from the app menu, or run `moto-desktop`.
- `moto-desktop home` opens the dock home instead of the app drawer.
- `moto-desktop own` runs our own desktop launcher
  ([moto-desktop-launcher](https://github.com/Tajeswar27544/moto-desktop-launcher))
  in freeform desktop mode instead of Motorola's launcher.
- Press `SUPER + D` to open the app drawer while the desktop is running.

## Configuration

Edit the top of `~/.local/bin/moto-desktop`:

```bash
DISPLAY_RESOLUTION="1920x1080"
DISPLAY_DENSITY="240"
VIDEO_BITRATE="30M"
```

The installer accepts `MOTO_DRAWER_KEY` to use another key:

```bash
MOTO_DRAWER_KEY="SUPER + SHIFT + D" ./moto-desktop-install.sh
```

If the key is already bound, the installer warns and leaves your bindings alone.

## Uninstall

```bash
./moto-desktop-install.sh uninstall
```

## Notes

- Tested on a Motorola moto g86 power 5G (Android 16) with Omarchy/Hyprland.
- The phone must be connected over USB with debugging enabled.
