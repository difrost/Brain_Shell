#!/usr/bin/env bash
#
# Brain Shell
# Copyright (C) 2026 Venkat Saahit Kamu (Brainitech)
# Copyright (C) 2026 Jacek Luczak
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU Affero General Public License as published
# by the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU Affero General Public License for more details.
#
# You should have received a copy of the GNU Affero General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#

# Non-destructive self-initialization of user mutable configuration directory.
# Safe to run on every launch (idempotent).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
# shellcheck source=brand.sh
. "$SCRIPT_DIR/brand.sh"
LOG_TAG="[$BRAND_DIR_NAME]"

CONFIG_DIR="$(brand_env CONFIG_DIR)"
CONFIG_DIR="${CONFIG_DIR:-$HOME/.config/$BRAND_DIR_NAME}"

INSTALL_DIR="$(brand_env INSTALL_DIR)"
if [ -z "$INSTALL_DIR" ]; then
    POSSIBLE_DIR="$(cd "$SCRIPT_DIR/../.." >/dev/null 2>&1 && pwd)"
    if [ -f "$POSSIBLE_DIR/shell.qml" ]; then
        INSTALL_DIR="$POSSIBLE_DIR"
    else
        INSTALL_DIR="$HOME/.local/src/$BRAND_DIR_NAME"
    fi
fi

VERSION_MARKER="$CONFIG_DIR/.init_done_v0.2.0"

# Check if already initialized for this version
if [ -f "$VERSION_MARKER" ]; then
    exit 0
fi

# 1. Create target directories
mkdir -p "$CONFIG_DIR/src/user_data" "$CONFIG_DIR/matugen" 2>/dev/null || {
    echo "$LOG_TAG Warning: Failed to create directories in $CONFIG_DIR" >&2
}

# 2. Copy templates if missing (non-destructive)
copy_template() {
    local src="$1"
    local dst="$2"
    if [ ! -f "$dst" ]; then
        if [ -f "$src" ]; then
            cp "$src" "$dst" 2>/dev/null || {
                echo "$LOG_TAG Warning: Failed to copy template $src to $dst" >&2
            }
        else
            echo "$LOG_TAG Notice: Template $src not found" >&2
        fi
    fi
}

copy_template "$INSTALL_DIR/src/config/hypridle.conf" "$CONFIG_DIR/hypridle.conf"
copy_template "$INSTALL_DIR/src/config/hyprlock.conf" "$CONFIG_DIR/hyprlock.conf"
copy_template "$INSTALL_DIR/src/config/matugen.toml"  "$CONFIG_DIR/matugen.toml"
copy_template "$INSTALL_DIR/src/config/$BRAND_COLORS_EXAMPLE" "$CONFIG_DIR/$BRAND_COLORS_EXAMPLE"
copy_template "$INSTALL_DIR/src/config/colors.conf.template" "$CONFIG_DIR/colors.conf.template"
copy_template "$INSTALL_DIR/src/config/autostart/$BRAND_AUTOSTART_FILE" "$CONFIG_DIR/$BRAND_AUTOSTART_FILE"

# 3. Hyprland configuration (Lua only; hyprland.conf is not supported)
HYPR_DIR="$HOME/.config/hypr"
HYPR_CONF="$HYPR_DIR/hyprland.conf"
HYPR_LUA="$HYPR_DIR/hyprland.lua"
AUTOSTART_MARKER="${BRAND_AUTOSTART_FILE%.lua}"

# 4. Touch initial user state files if missing
touch_state() {
    local file="$1"
    if [ ! -f "$file" ]; then
        if [[ "$file" == *.json ]]; then
            echo '{}' > "$file" 2>/dev/null || {
                echo "$LOG_TAG Warning: Failed to initialize state file $file" >&2
            }
        else
            touch "$file" 2>/dev/null || {
                echo "$LOG_TAG Warning: Failed to initialize state file $file" >&2
            }
        fi
    fi
}

touch_state "$CONFIG_DIR/src/user_data/shell_prefs.json"
touch_state "$CONFIG_DIR/src/user_data/wallpaper.json"
touch_state "$CONFIG_DIR/src/user_data/tasks.json"
touch_state "$CONFIG_DIR/$BRAND_KEYBIND_FILE"

# Lua snippet that loads the autostart integration from the config dir.
lua_integration_block() {
    cat <<EOF

-- >>> $BRAND_DISPLAY_NAME Autostart & Integration >>>
local bs_config_dir = os.getenv("${BRAND_ENV_PREFIX}CONFIG_DIR")
if not bs_config_dir or bs_config_dir == "" then
    bs_config_dir = os.getenv("HOME") .. "/.config/$BRAND_DIR_NAME"
end
local bs_autostart = bs_config_dir .. "/$BRAND_AUTOSTART_FILE"
local f = io.open(bs_autostart, "r")
if f then
    f:close()
    local ok, err = pcall(dofile, bs_autostart)
    if not ok then print("$BRAND_DISPLAY_NAME: failed to load " .. bs_autostart .. ": " .. tostring(err)) end
end
-- <<< $BRAND_DISPLAY_NAME Autostart & Integration <<<
EOF
}

# 5. Smart Hyprland integration (inject source line or seed default config)
if [ -f "$HYPR_LUA" ]; then
    if [ -w "$HYPR_LUA" ] && ! grep -q "$AUTOSTART_MARKER" "$HYPR_LUA" 2>/dev/null; then
        lua_integration_block >> "$HYPR_LUA"
    fi
elif [ -f "$HYPR_CONF" ]; then
    # Hyprlang configs are not supported; leave the user's config untouched.
    echo "$LOG_TAG Warning: $HYPR_CONF found but no hyprland.lua. $BRAND_DISPLAY_NAME requires a Lua Hyprland config; see the README migration notes." >&2
elif [ ! -e "$HYPR_CONF" ] && [ ! -e "$HYPR_LUA" ]; then
    # No Hyprland config found — seed the curated Lua template.
    HYPR_TEMPLATE="$INSTALL_DIR/src/config/hypr_template"
    if [ -d "$HYPR_TEMPLATE" ]; then
        mkdir -p "$HYPR_DIR" 2>/dev/null || true
        cp -r "$HYPR_TEMPLATE/"* "$HYPR_DIR/" 2>/dev/null || {
            echo "$LOG_TAG Warning: Failed to seed Hyprland config from template" >&2
        }

        # Inject the autostart into the newly created template
        if [ -w "$HYPR_LUA" ]; then
            lua_integration_block >> "$HYPR_LUA"
        fi
    fi
fi

# 6. Copy default wallpapers if missing (non-destructive)
WALLPAPER_DIR="${XDG_PICTURES_DIR:-$HOME/Pictures}/Wallpapers"
mkdir -p "$WALLPAPER_DIR" 2>/dev/null || true
if [ -d "$INSTALL_DIR/src/assets/wallpapers" ]; then
    cp -n -r "$INSTALL_DIR/src/assets/wallpapers"/* "$WALLPAPER_DIR/" 2>/dev/null || true
fi

# 7. Mark initialization complete
touch "$VERSION_MARKER" 2>/dev/null || true

exit 0
