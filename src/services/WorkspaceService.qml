/*
 * Brain Shell
 * Copyright (C) 2026 Venkat Saahit Kamu (Brainitech)
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published
 * by the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../"

// WorkspaceService — Hyprland client/window tracking + workspace paging.
//
// Ported (trimmed) from end-4/dots-hyprland's HyprlandData + AppSearch:
//   • windowList      — `hyprctl clients -j`, refreshed on Hyprland events
//   • biggestWindow() — largest-area window on a workspace (by pixel area)
//   • groupStart/wsIdAt — end-4 style grouped paging: only `groupSize`
//     consecutive workspaces are shown; the group follows the focused
//     workspace so workspaces > groupSize remain reachable
//   • appIconForWorkspace() — resolves the biggest window's app icon to an
//     Image.source string (DesktopEntries lookup → substitutions →
//     icon-theme existence checks → heuristicLookup → "")
QtObject {
    id: root

    // ── Grouped paging ───────────────────────────────────────────────────────
    // Configurable via PrefsService.workspaceGroupSize (clamped 2–10 there).
    readonly property int groupSize: Math.max(2, Math.min(10, PrefsService.workspaceGroupSize))

    readonly property int groupStart: {
        var wsId = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
        if (wsId < 1) wsId = 1   // special workspaces report non-positive ids
        return Math.floor((wsId - 1) / groupSize) * groupSize + 1
    }

    function wsIdAt(index) { return groupStart + index }

    // ── Client window list ───────────────────────────────────────────────────
    property var windowList: []

    function biggestWindow(wsId) {
        var best = null
        var bestArea = 0
        for (var i = 0; i < windowList.length; i++) {
            var w = windowList[i]
            var ws = w.workspace
            if (!ws || ws.id !== wsId) continue
            // Ignore special/scratchpad workspaces ("special:*" names)
            if (String(ws.name || "").indexOf("special:") === 0) continue
            var size = w.size || [0, 0]
            var area = size[0] * size[1]
            if (area > bestArea) { bestArea = area; best = w }
        }
        return best
    }

    // ── Icon resolution (AppSearch.guessIcon port) ───────────────────────────
    property var _iconCache: ({})

    function iconExists(iconName) {
        if (!iconName || iconName.length === 0) return false
        return Quickshell.iconPath(iconName, true).length > 0
    }

    readonly property var _substitutions: ({
        "code-url-handler": "visual-studio-code",
        "Code": "visual-studio-code",
        "gnome-tweaks": "org.gnome.tweaks",
        "pavucontrol-qt": "pavucontrol",
        "footclient": "foot",
        "wps": "wps-office2019-kprometheus",
        "wpsoffice": "wps-office2019-kprometheus",
    })

    readonly property var _regexSubstitutions: [
        { regex: /^steam_app_(\d+)$/, replace: "steam_icon_$1" },
        { regex: /Minecraft.*/,          replace: "minecraft" },
        { regex: /.*polkit.*/,           replace: "system-lock-screen" },
        { regex: /gcr.prompter/,         replace: "system-lock-screen" },
    ]

    function guessIconName(str) {
        if (!str || str.length === 0) return ""

        // Quickshell's desktop entry lookup
        var entry = DesktopEntries.byId(str)
        if (entry && entry.icon) return entry.icon

        // Normal substitutions
        if (_substitutions[str]) return _substitutions[str]
        var lower = str.toLowerCase()
        if (_substitutions[lower]) return _substitutions[lower]

        // Regex substitutions
        for (var i = 0; i < _regexSubstitutions.length; i++) {
            var r = _regexSubstitutions[i]
            var replaced = str.replace(r.regex, r.replace)
            if (replaced !== str) return replaced
        }

        // Direct icon-theme hits, then progressively looser guesses
        if (iconExists(str)) return str
        if (iconExists(lower)) return lower

        // Reverse-domain tail: com.visualstudio.code -> code
        var parts = str.split(".")
        var tail = parts.length > 1 ? parts[parts.length - 1] : str
        if (iconExists(tail)) return tail
        var tailLower = tail.toLowerCase()
        if (iconExists(tailLower)) return tailLower

        var kebab = lower.replace(/\s+/g, "-")
        if (iconExists(kebab)) return kebab
        var kebab2 = lower.replace(/_/g, "-")
        if (iconExists(kebab2)) return kebab2

        // Last resort: Quickshell's heuristic desktop-entry lookup
        var heur = DesktopEntries.heuristicLookup(str)
        if (heur && heur.icon) return heur.icon

        return ""
    }

    // Returns an Image.source-ready string for the biggest window on wsId,
    // or "". Uses the same resolution scheme as AppLauncher.qml:
    // "image://icon/<name>" for theme icons, "file://<path>" for absolute
    // paths. Memoized per window class; bindings re-evaluate on windowList.
    function appIconForWorkspace(wsId) {
        var win = biggestWindow(wsId)
        if (!win) return ""
        var cls = win.initialClass || win.class || ""
        if (!cls) return ""
        if (_iconCache[cls] !== undefined) return _iconCache[cls]
        var name = guessIconName(cls)
        var src = ""
        if (name !== "") {
            if (name.startsWith("/")) {
                src = "file://" + name
            } else if (Quickshell.hasThemeIcon(name)) {
                src = "image://icon/" + name
            } else {
                var p = Quickshell.iconPath(name)
                src = p !== "" ? "file://" + p : ""
            }
        }
        _iconCache[cls] = src
        return src
    }

    // ── hyprctl clients refresh ───────────────────────────────────────────────
    property bool _refreshPending: false

    function scheduleRefresh() {
        _refreshPending = true
        clientsDebounce.restart()
    }

    Component.onCompleted: scheduleRefresh()

    property var _hyprConn: Connections {
        target: Hyprland
        function onRawEvent(event) {
            // Layer/screencast events can't change the client list
            if (["openlayer", "closelayer", "screencast"].includes(event.name)) return
            root.scheduleRefresh()
        }
    }

    property var clientsDebounce: Timer {
        interval: 150
        onTriggered: {
            if (!root._refreshPending) return
            root._refreshPending = false
            if (!clientsProc.running) clientsProc.running = true
        }
    }

    property var clientsProc: Process {
        command: ["hyprctl", "clients", "-j"]
        running: false

        stdout: StdioCollector {
            id: collector
            onStreamFinished: {
                try {
                    root.windowList = JSON.parse(collector.text)
                } catch (e) {
                    // malformed JSON — keep previous list
                }
            }
        }
    }
}
