#!/usr/bin/env bash
# Motorola Desktop installer
#
# Sets up a scrcpy-based "desktop mode" for a Motorola phone (Smart Connect /
# Ready For) for the current user:
#   - ~/.local/bin/moto-desktop   (scrcpy launcher, opens the Motorola desktop)
#   - ~/.local/bin/moto-drawer    (opens the app drawer on the running display)
#   - ~/.local/share/applications/moto-desktop.desktop
#   - ~/.local/share/icons/hicolor/*/apps/moto-desktop.png
#   - SUPER + D keybind (only if ~/.config/hypr/bindings.lua exists)
#
# Requires: adb + scrcpy to actually run it (the installer itself needs neither).
# Optional: curl (icon download), ImageMagick (icon sizes), notify-send,
#           update-desktop-database, gtk-update-icon-cache, Hyprland.
#
# Usage: ./moto-desktop-install.sh [install|uninstall]
#        MOTO_DRAWER_KEY="SUPER + SHIFT + D" ./moto-desktop-install.sh
#        (the key used for the app-drawer shortcut; default SUPER + D)

set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "error: run as your desktop user, not root (it installs into \$HOME)" >&2
    exit 1
fi

BIN_DIR="$HOME/.local/bin"
APP_DIR="$HOME/.local/share/applications"
ICON_BASE="$HOME/.local/share/icons/hicolor"
DESKTOP_FILE="$APP_DIR/moto-desktop.desktop"
HYPR_BINDINGS="$HOME/.config/hypr/bindings.lua"
ICON_URL="https://dashboardicons.com/api/icons/external/simpleicons/motorola/brand.png"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

uninstall() {
    rm -f "$BIN_DIR/moto-desktop" "$BIN_DIR/moto-drawer" "$DESKTOP_FILE"
    rm -f "$ICON_BASE"/*/apps/moto-desktop.png
    if [[ -f "$HYPR_BINDINGS" ]]; then
        sed -i -e '/moto-drawer/d' -e '/Motorola app drawer on the scrcpy/d' "$HYPR_BINDINGS"
    fi
    if command -v update-desktop-database >/dev/null; then
        update-desktop-database "$APP_DIR" || true
    fi
    if command -v gtk-update-icon-cache >/dev/null; then
        gtk-update-icon-cache -f -t "$ICON_BASE" >/dev/null || true
    fi
    if command -v hyprctl >/dev/null; then
        hyprctl reload >/dev/null || true
    fi
    echo "Removed Motorola Desktop."
}

install_all() {
    local pkgs=()
    command -v adb >/dev/null || pkgs+=("android-tools")
    command -v scrcpy >/dev/null || pkgs+=("scrcpy")
    if ((${#pkgs[@]})); then
        if command -v omarchy >/dev/null; then
            echo "warning: missing ${pkgs[*]} - install with: omarchy pkg add ${pkgs[*]}" >&2
        else
            echo "warning: missing ${pkgs[*]} - install them with your package manager" >&2
        fi
    fi

    mkdir -p "$BIN_DIR" "$APP_DIR" \
        "$ICON_BASE/128x128/apps" "$ICON_BASE/256x256/apps" "$ICON_BASE/512x512/apps"

    cat > "$BIN_DIR/moto-desktop" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

# Uninstall this launcher and everything it installed.
if [[ "${1:-}" == "uninstall" || "${1:-}" == "--uninstall" ]]; then
    rm -f "$HOME/.local/bin/moto-desktop" "$HOME/.local/bin/moto-drawer"
    rm -f "$HOME/.local/share/applications/moto-desktop.desktop"
    rm -f "$HOME/.local/share/icons/hicolor"/*/apps/moto-desktop.png
    if [[ -f "$HOME/.config/hypr/bindings.lua" ]]; then
        sed -i -e '/moto-drawer/d' -e '/Motorola app drawer on the scrcpy/d' \
            "$HOME/.config/hypr/bindings.lua"
        if command -v hyprctl >/dev/null 2>&1; then
            hyprctl reload >/dev/null 2>&1 || true
        fi
    fi
    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
    fi
    if command -v gtk-update-icon-cache >/dev/null 2>&1; then
        gtk-update-icon-cache -f -t "$HOME/.local/share/icons/hicolor" >/dev/null 2>&1 || true
    fi
    echo "Motorola Desktop uninstalled."
    exit 0
fi

# Configuration
DISPLAY_RESOLUTION="1920x1080"
DISPLAY_DENSITY="240"
VIDEO_BITRATE="30M"

# What to open on the new display:
#   drawer - Motorola app drawer (menu), the default
#   home   - Motorola secondary-display home (dock + app drawer)
START_MODE="${1:-drawer}"

# Motorola launcher details
LAUNCHER_PACKAGE="com.motorola.launcher3"
LAUNCHER_HOME="com.motorola.launcher3/com.android.launcher3.secondarydisplay.SecondaryDisplayLauncher"
APP_DRAWER_ACTION="com.motorola.launcher3.secondarydisplay.action.SECONDARY_DISPLAY_APP_DRAWER2"

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send "Motorola Desktop" "$1"
    fi
}

# Display IDs of all scrcpy virtual displays, sorted numerically.
scrcpy_display_ids() {
    adb shell dumpsys display 2>/dev/null |
        sed -n 's/.*DisplayInfo{"scrcpy", displayId \([0-9]*\).*/\1/p' |
        sort -un || true
}

# Remember scrcpy displays that already exist (e.g. another running session),
# so we target the display this script creates.
EXISTING_DISPLAY_IDS=" $(scrcpy_display_ids | tr '\n' ' ') "

# Start scrcpy
scrcpy \
    --new-display="${DISPLAY_RESOLUTION}/${DISPLAY_DENSITY}" \
    --video-bit-rate="${VIDEO_BITRATE}" \
    --gamepad=uhid \
    --keep-active &

SCRCPY_PID=$!

cleanup() {
    kill "$SCRCPY_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# Wait for scrcpy to create its virtual display
DISPLAY_ID=""
for _ in {1..30}; do
    for id in $(scrcpy_display_ids); do
        if [[ "$EXISTING_DISPLAY_IDS" != *" $id "* ]]; then
            DISPLAY_ID="$id"
        fi
    done
    if [[ -n "$DISPLAY_ID" ]]; then
        break
    fi
    sleep 1
done

# Open the Motorola desktop on the new display
if [[ -n "$DISPLAY_ID" ]]; then
    case "$START_MODE" in
        drawer)
            adb shell am start \
                --display "$DISPLAY_ID" \
                -a "$APP_DRAWER_ACTION" \
                -p "$LAUNCHER_PACKAGE"
            ;;
        *)
            adb shell am start \
                --display "$DISPLAY_ID" \
                -n "$LAUNCHER_HOME"
            ;;
    esac
else
    echo "Error: Could not detect the scrcpy display." >&2
    notify "Could not detect the scrcpy display."
fi

# Keep the script alive while scrcpy is running
wait "$SCRCPY_PID"
SCRIPT

    cat > "$BIN_DIR/moto-drawer" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

# Opens the Motorola app drawer on the newest scrcpy virtual display.
# Meant to be bound to a key (SUPER + D) while moto-desktop is running.

LAUNCHER_PACKAGE="com.motorola.launcher3"
APP_DRAWER_ACTION="com.motorola.launcher3.secondarydisplay.action.SECONDARY_DISPLAY_APP_DRAWER2"

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send "Motorola Desktop" "$1"
    fi
}

scrcpy_display_ids() {
    adb shell dumpsys display 2>/dev/null |
        sed -n 's/.*DisplayInfo{"scrcpy", displayId \([0-9]*\).*/\1/p' |
        sort -un || true
}

DISPLAY_ID="$(scrcpy_display_ids | tail -n 1)"

if [[ -z "$DISPLAY_ID" ]]; then
    notify "No scrcpy desktop display is running."
    exit 1
fi

adb shell am start \
    --display "$DISPLAY_ID" \
    -a "$APP_DRAWER_ACTION" \
    -p "$LAUNCHER_PACKAGE" >/dev/null
SCRIPT

    chmod 755 "$BIN_DIR/moto-desktop" "$BIN_DIR/moto-drawer"

    # Icon: download once, install into the hicolor theme by name.
    icon_name="phone" # fallback if the download fails
    if command -v curl >/dev/null && curl -fsSL "$ICON_URL" -o "$TMP_DIR/motorola.png"; then
        if command -v magick >/dev/null; then
            for size in 128 256 512; do
                magick "$TMP_DIR/motorola.png" -resize "${size}x${size}" \
                    "$ICON_BASE/${size}x${size}/apps/moto-desktop.png"
            done
        else
            cp "$TMP_DIR/motorola.png" "$ICON_BASE/256x256/apps/moto-desktop.png"
        fi
        icon_name="moto-desktop"
    fi

    cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Motorola Desktop
Comment=Launch the Motorola desktop through scrcpy
Exec=$BIN_DIR/moto-desktop
Icon=$icon_name
Terminal=false
Categories=Utility;
StartupNotify=false
EOF

    if command -v update-desktop-database >/dev/null; then
        update-desktop-database "$APP_DIR" || true
    fi
    if command -v gtk-update-icon-cache >/dev/null; then
        gtk-update-icon-cache -f -t "$ICON_BASE" >/dev/null || true
    fi

    # Optional Hyprland (Omarchy) keybinding: SUPER+D opens the drawer.
    local drawer_key="${MOTO_DRAWER_KEY:-SUPER + D}"
    local binding_added=false
    if [[ -f "$HYPR_BINDINGS" ]]; then
        if grep -q 'moto-drawer' "$HYPR_BINDINGS"; then
            : # already installed
        elif command -v omarchy >/dev/null &&
            omarchy menu keybindings --print 2>/dev/null | grep -qiF "$drawer_key"; then
            echo "warning: $drawer_key is already bound - not adding the drawer shortcut." >&2
            echo "         Re-run with MOTO_DRAWER_KEY='<another key>' to use a different key." >&2
        else
            cat >> "$HYPR_BINDINGS" <<EOF

-- Open the Motorola app drawer on the scrcpy desktop display (moto-desktop).
o.bind("$drawer_key", "Motorola app drawer", "$BIN_DIR/moto-drawer")
EOF
            binding_added=true
        fi
    fi
    if command -v hyprctl >/dev/null; then
        hyprctl reload >/dev/null || true
    fi

    echo "Installed:"
    echo "  $BIN_DIR/moto-desktop"
    echo "  $BIN_DIR/moto-drawer"
    echo "  $DESKTOP_FILE"
    if [[ "$icon_name" == "moto-desktop" ]]; then
        echo "  $ICON_BASE/*/apps/moto-desktop.png"
    fi
    if [[ "$binding_added" == true ]]; then
        echo "  $drawer_key binding in $HYPR_BINDINGS"
    fi
}

case "${1:-install}" in
    install) install_all ;;
    uninstall | --uninstall) uninstall ;;
    *)
        echo "usage: $0 [install|uninstall]" >&2
        exit 2
        ;;
esac
