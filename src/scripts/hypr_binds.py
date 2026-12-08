#!/usr/bin/env python3
import json
import subprocess
import sys
import re
import os

MOD_BITS = {1: "SHIFT", 4: "CTRL", 8: "ALT", 64: "SUPER"}

def parse_mods(mask):
    parts = []
    for bit in [64, 4, 8, 1]:  # SUPER, CTRL, ALT, SHIFT
        if mask & bit:
            parts.append(MOD_BITS[bit])
    return " + ".join(parts)

def main():
    # Brand markers (slug, dir name, display name) are passed by KeybindService
    # so this script carries no brand literals.
    markers = [m.lower() for m in sys.argv[1:] if m]
    try:
        raw = subprocess.check_output(["hyprctl", "binds", "-j"], stderr=subprocess.DEVNULL).decode()
        live_binds = json.loads(raw)
    except Exception:
        print("[]")
        sys.exit(0)

    out = []
    for b in live_binds:
        dispatcher = b.get("dispatcher", "")
        arg = b.get("arg", "")
        desc = b.get("description", "")
        
        # Omit the shell's own bindings
        if "qs ipc" in arg or "quickshell ipc" in arg or any(m in arg.lower() for m in markers):
            continue
        if any(m in desc.lower() for m in markers):
            continue
            
        out.append({
            "modmask": b.get("modmask", 0),
            "mods_str": parse_mods(b.get("modmask", 0)),
            "key": b.get("key", ""),
            "dispatcher": dispatcher,
            "arg": arg,
            "description": desc,
            "submap": b.get("submap", ""),
            "submap_universal": b.get("submap_universal", False),
            "mouse": b.get("mouse", False)
        })
        
    print(json.dumps(out))

if __name__ == "__main__":
    main()
