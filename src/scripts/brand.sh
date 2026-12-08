# shellcheck shell=bash
#
# Brain Shell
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
# Single source of truth for brand identifiers in shell scripts. Source it:
#   . "$(dirname "${BASH_SOURCE[0]}")/brand.sh"
# Mirrors src/utils/Brand.qml and nix/brand.nix — change all three together.
# Must stay compatible with bash 3.2.

BRAND_DISPLAY_NAME="Brain Shell"
BRAND_DIR_NAME="Brain_Shell"
BRAND_SLUG="brain-shell"
BRAND_ID_PREFIX="BrainShell"
BRAND_ENV_PREFIX="BRAIN_SHELL_"
BRAND_REPO_URL="https://github.com/difrost/Brain_Shell"

# Derived identifiers (keep in sync with Brand.qml)
BRAND_KEYBIND_FILE="${BRAND_DIR_NAME}Keybinds.lua"
BRAND_AUTOSTART_FILE="${BRAND_ID_PREFIX}-hyprland.lua"
BRAND_COLORS_EXAMPLE="${BRAND_SLUG}-colors.json.example"

# brand_env NAME -> value of ${BRAND_ENV_PREFIX}NAME (empty if unset)
brand_env() {
    local var="${BRAND_ENV_PREFIX}$1"
    printf '%s' "${!var:-}"
}
