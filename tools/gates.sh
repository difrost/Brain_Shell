#!/usr/bin/env bash
# Repository rule gates (grep based). Usage: tools/gates.sh [repo] [gate...]
# Gates (default: all): brand hyprlang tmp bashconcat card updater
# Exit 1 if any gate fails. Rules are documented in AGENTS.md.
repo="${1:-.}"; [ $# -gt 0 ] && shift
cd "$repo" || exit 2
[ $# -eq 0 ] && set -- brand hyprlang tmp bashconcat card updater
rc=0

# hit LABEL OUTPUT — runs in the main shell so a failure sticks in rc.
hit() {
    if [ -n "$2" ]; then
        echo "GATE FAIL [$1]"; printf '%s\n' "$2" | sed 's/^/  /'; rc=1
    else
        echo "gate ok   [$1]"
    fi
}

# The upstream self-updater and v0.2.0 migration were removed.
gate_updater() {
    grep -rnE 'UpdateService|UpdatePopup|MigrationService|MigrationOverlay|migrate_v0|autoUpdate|isLegacyPath' \
        src shell.qml nix flake.nix 2>/dev/null
}

# Literal brand identifiers outside the brand sources and the static files
# listed in the AGENTS.md rebrand checklist.
gate_brand() {
    grep -rnE 'Brain Shell|Brain_Shell|brain-shell|BrainShell|brain_shell|BRAIN_SHELL_|Brainitech/' \
        src shell.qml nix flake.nix install.sh dots-extra 2>/dev/null \
      | grep -vE '^(src/utils/Brand\.qml|src/scripts/brand\.sh|nix/brand\.nix):' \
      | grep -vE '^install\.sh:1[3-7]:BRAND_' \
      | grep -vE ':[0-9]+:( \*|#) Brain Shell$' \
      | grep -vE ':[0-9]+:#  Brain Shell' \
      | grep -vE 'src/assets/wallpapers/' \
      | grep -vE '^src/config/(hypridle\.conf|hyprlock\.conf|matugen\.toml|autostart/)' \
      | grep -vE '^flake\.nix:3:'
}

# Lua-only Hyprland: no hyprlang code paths (mentions in messages are fine).
gate_hyprlang() {
    grep -rnE 'hyprctl keyword|configProvider|CONFIG_TYPE|Keybinds\.conf|_genConf|conf\.d/|"dispatch", "(workspace|submap|focus)' \
        src nix 2>/dev/null
}

# Temp files go to Paths.runtimeDir ($XDG_RUNTIME_DIR, 0700), not /tmp.
gate_tmp() {
    grep -rn '/tmp' src --include=*.qml --include=*.sh 2>/dev/null \
      | grep -v 'XDG_RUNTIME_DIR") || "/tmp"'
}

# No data concatenated into bash -c scripts; pass it as "$1"... Lines that
# only concatenate constants carry a "// shell-safe: <reason>" marker.
gate_bashconcat() {
    grep -rnE '"(ba)?sh", "-c",[^]]*"\s*\+\s*[A-Za-z_(]' src --include=*.qml 2>/dev/null \
      | grep -v 'shell-safe:'
}

# Card views are layout only; only the dashboard host imports cards.
gate_card() {
    grep -rnE '^\s*(Process|FileView|JsonStore)\s*\{' src/cards/*/View.qml 2>/dev/null
    grep -rnE -A3 '^\s*Timer\s*\{' src/cards/*/View.qml 2>/dev/null | grep -E 'repeat:\s*true'
    grep -rnE 'import\s+"[^"]*cards/' src --include=*.qml 2>/dev/null | grep -vE '^src/(cards/|popups/Dashboard\.qml)'
}

for g in "$@"; do
    case "$g" in
        brand|hyprlang|tmp|bashconcat|card|updater) hit "$g" "$(gate_$g)" ;;
        *) echo "unknown gate $g"; rc=2 ;;
    esac
done
exit $rc
