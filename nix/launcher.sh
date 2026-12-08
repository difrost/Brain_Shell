#!/usr/bin/env bash
# @share@ is replaced with the package share dir by nix/package.nix.
SHARE_DIR="@share@"
# shellcheck source=../src/scripts/brand.sh
. "$SHARE_DIR/src/scripts/brand.sh"

if [ -z "$(brand_env CONFIG_DIR)" ]; then
    export "${BRAND_ENV_PREFIX}CONFIG_DIR=$HOME/.config/$BRAND_DIR_NAME"
fi

if [ "$1" = "ipc" ]; then
    shift
    exec quickshell ipc -p "$SHARE_DIR" "$@"
fi

if [ -x "$SHARE_DIR/src/scripts/init_user_dir.sh" ]; then
    "$SHARE_DIR/src/scripts/init_user_dir.sh" || true
fi

# Ensure daemons are killed when shell exits.
cleanup() {
    kill $(jobs -p) 2>/dev/null || true
}
trap cleanup EXIT TERM INT

# Start session daemons.
WALLPAPER_DAEMON="$(brand_env WALLPAPER_DAEMON)"
WALLPAPER_DAEMON="${WALLPAPER_DAEMON:-awww}"
if [ "$WALLPAPER_DAEMON" = "awww" ]; then
    pgrep -x awww-daemon >/dev/null || awww-daemon &
else
    pgrep -x "$WALLPAPER_DAEMON" >/dev/null || $WALLPAPER_DAEMON &
fi
pgrep -x hypridle >/dev/null || hypridle &
pgrep -f "cliphist store" >/dev/null || {
    wl-paste --type text --watch cliphist store &
    wl-paste --type image --watch cliphist store &
}

if [[ "$XDG_CURRENT_DESKTOP" == *"Hyprland"* ]]; then
    if systemctl --user list-unit-files hyprpolkitagent.service >/dev/null 2>&1; then
        systemctl --user is-active hyprpolkitagent.service >/dev/null 2>&1 || systemctl --user start hyprpolkitagent
    elif command -v hyprpolkitagent >/dev/null 2>&1; then
        pgrep -x hyprpolkitagent >/dev/null || hyprpolkitagent &
    fi
fi

quickshell -p "$SHARE_DIR" "$@"
