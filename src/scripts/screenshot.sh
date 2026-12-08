#!/usr/bin/env bash

# shellcheck source=brand.sh
. "$(dirname "${BASH_SOURCE[0]}")/brand.sh"
TERMINAL_CMD="$(brand_env TERMINAL)"
TERMINAL_CMD="${TERMINAL_CMD:-kitty}"

DIR="$HOME/Pictures/Screenshots"
mkdir -p "$DIR"
FILE="$DIR/Screenshot-$(date +'%Y-%m-%d_%H-%M-%S').png"

if SLURP_ARGS="-b 00000000" grimblast --freeze copysave area "$FILE"; then
    ACTION=$(notify-send "Screenshot Captured" "Region saved to Pictures and clipboard" \
        -i "$FILE" \
        -t 600000 \
        --action="icat=View in Terminal" \
        --action="folder=Open Folder")

    case "$ACTION" in
        "icat")
            $TERMINAL_CMD --hold sh -c "kitten icat '$FILE'" > /dev/null 2>&1 &
            ;;
        "folder")
            $TERMINAL_CMD ranger --selectfile="$FILE" > /dev/null 2>&1 &
            ;;
    esac
fi
