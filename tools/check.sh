#!/usr/bin/env bash
# Run all static checks that work without Qt/Quickshell (also in CI).
# Usage: tools/check.sh [repo]
repo="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
rc=0
python3 "$repo/tools/check_qml.py" "$repo"       || rc=1
python3 "$repo/tools/check_imports.py" "$repo"   || rc=1
"$repo/tools/gates.sh" "$repo"                   || rc=1
for f in "$repo"/src/scripts/*.sh "$repo"/install.sh "$repo"/dots-extra/*.sh "$repo"/nix/launcher.sh "$repo"/tools/*.sh; do
    bash -n "$f" || { echo "bash -n failed: $f"; rc=1; }
done
for f in "$repo"/src/scripts/*.py; do
    [ -e "$f" ] || continue
    python3 -m py_compile "$f" 2>&1 || rc=1
done
find "$repo/src/scripts" -name __pycache__ -type d -exec rm -rf {} + 2>/dev/null
exit $rc
