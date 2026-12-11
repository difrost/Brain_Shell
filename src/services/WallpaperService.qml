/*
 * Brain Shell
 * Copyright (C) 2026 Venkat Saahit Kamu (Brainitech)
 * Copyright (C) 2026 Jacek Luczak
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
import "../"
import "../components"

// ============================================================
// WallpaperService — wallpaper list + apply pipeline
//
// Flow:
//   startup → _configStore load → _readConfig (sets currentWall etc.)
//                         → refresh() (populates wallpapers list)
//   apply(path)           → awww img + ln -sf ~/.curr_wall + matugen
//                         → saveConfig() (writes src/user_data/wallpaper.json)
// ============================================================

QtObject {
    id: root

    // ── Config path — src/user_data/wallpaper.json (relative to this file) ──────
	readonly property string configPath: ShellState.userDataDir + "/wallpaper.json"

    // ── State ─────────────────────────────────────────────────────────────────
    property var    wallpapers:   []
    property var    tempWalls:   []
    property string currentWall:  ""
    property string previewWall:  ""
    property string scheme:       "smart"
    property bool   applying:     false
    property string wallpaperDir: "~/Pictures/Wallpapers"

    readonly property var schemes: [
        "content", "tonal-spot", "fidelity", "fruit-salad", "neutral", "monochrome", "expressive", "rainbow", "vibrant", "smart"
    ]

    // Emitted when the full apply pipeline exits cleanly (exitCode === 0).
    signal wallpaperApplied(string path)

    // ── Thumbnails ────────────────────────────────────────────────────────────
    readonly property string thumbCacheDir: (Quickshell.env("XDG_CACHE_HOME") ? Quickshell.env("XDG_CACHE_HOME") : (Quickshell.env("HOME") + "/.cache")) + "/" + Brand.dirName + "/thumbnails"
    signal thumbnailsUpdated()

    function getThumbnail(filePath) {
        if (!filePath || filePath === "") return ""
        return root.thumbCacheDir + "/" + Qt.md5(filePath) + ".jpg"
    }

    function _generateThumbnails() {
        if (thumbProc.running) return
        var dir = root.wallpaperDir.replace(/^~/, Quickshell.env("HOME"))
        thumbProc.command = [
            "bash",
            Paths.installDir + "/src/scripts/generate_wallpaper_thumbnails.sh",
            dir,
            root.thumbCacheDir
        ]
        thumbProc.running = true
    }

    property Process thumbProc: Process {
        command: []
        onExited: function(code, status) {
            root.thumbnailsUpdated()
        }
    }

    // ── File listing ──────────────────────────────────────────────────────────
    function refresh() {
        if (listProc.running) return
        root.tempWalls = [] // Clear the temp array, not the live one yet
        listProc.running = true
    }

    property var listProc: Process {
        command: [
            "bash", "-c",
            "find '" + root.wallpaperDir.replace(/^~/, Quickshell.env("HOME")).replace(/'/g, "'\\''") + "' -maxdepth 1 -type f " +
            "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' " +
            "-o -iname '*.gif' -o -iname '*.webp' \\) | sort"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                var t = line.trim()
                if (t !== "") root.tempWalls.push(t)
            }
        }
        onExited: function() {
            var changed = (root.tempWalls.length !== root.wallpapers.length)
            if (!changed) {
                for (var i = 0; i < root.tempWalls.length; i++) {
                    if (root.tempWalls[i] !== root.wallpapers[i]) {
                        changed = true
                        break
                    }
                }
            }
            if (changed) {
                root.wallpapers = root.tempWalls
            }
            root._generateThumbnails()
        }
    }

    property var _themeConn: Connections {
        target: Theme
        function onActiveChanged() { root.updateBorders(); }
    }

    property var _prefsConn: Connections {
        target: PrefsService
        function onDarkModeChanged() {
            if (root.currentWall !== "") {
                root.apply(root.currentWall);
            }
        }
        function onDynamicThemeOverrideChanged() {
            root.updateBorders();
        }
    }

    // ── Config (atomic, debounced) — loaded on startup, then refresh() ────────
    property bool _configRead: false
    property var _configStore: JsonStore {
        path: root.configPath
        onLoaded: root._readConfig(text())
        onLoadFailed: function(error) { root._readConfig("") }
        onErrorReported: function(operation, path, details) {
            StoreErrorService.report(path, operation, details)
        }
    }

    function _readConfig(raw) {
        if (root._configRead) return        // only the initial load drives startup
        root._configRead = true
        if (raw && raw.trim() !== "") {
            try {
                var obj = JSON.parse(raw)
                if (obj.currentWall  && obj.currentWall  !== "") root.currentWall  = obj.currentWall
                if (obj.wallpaperDir && obj.wallpaperDir !== "") root.wallpaperDir = obj.wallpaperDir
                if (obj.scheme       && obj.scheme       !== "") root.scheme       = obj.scheme
            } catch (e) {
                root._configStore.reportError("parse", e)
            }
        }
        if (root.currentWall === "") {
            var defaultWall = Paths.installDir + "/src/assets/wallpapers/" + Brand.defaultWallpaperPrefix + "0.png"
            root.apply(defaultWall)
        }
        root.refresh()
    }

    function saveConfig() {
        root._configStore.save(JSON.stringify({
            currentWall:  root.currentWall,
            wallpaperDir: root.wallpaperDir,
            scheme:       root.scheme
        }))
    }

    // ── Apply pipeline ────────────────────────────────────────────────────────
    // Static apply script; all data arrives as positional arguments:
    //   $1 wallpaper path, $2 dark|light, $3 matugen scheme, $4 shell matugen
    //   config, $5 "1" to regenerate colors.
    // Exit codes: 0 ok, 1 wallpaper not applied, 2 applied but theming failed.
    // The second matugen run uses the user's own matugen config (other apps'
    // templates) and is optional.
    readonly property string _applyScript:
        "awww img --transition-type grow --transition-step 200 --transition-duration 1.2 " +
            "--transition-fps 60 --transition-pos bottom \"$1\" || exit 1\n" +
        "ln -sf \"$1\" ~/.curr_wall || exit 1\n" +
        "case \"$1\" in\n" +
        "  *.gif|*.GIF) rm -f ~/.curr_wall_static.jpg; magick \"$1[0]\" ~/.curr_wall_static.jpg || true ;;\n" +
        "  *) ln -sf \"$1\" ~/.curr_wall_static.jpg ;;\n" +
        "esac\n" +
        "[ \"$5\" = 1 ] || exit 0\n" +
        "static=\"$(readlink -f ~/.curr_wall_static.jpg)\"\n" +
        "matugen image \"$static\" -c \"$4\" -m \"$2\" --source-color-index 0 --type \"scheme-$3\" || exit 2\n" +
        "matugen image \"$static\" -m \"$2\" --source-color-index 0 --type \"scheme-$3\" >/dev/null 2>&1 || true\n"

    property string _prevWall: ""

    function apply(path) {
        if (root.applying || path === "") return
        root.applying    = true
        root._prevWall   = root.currentWall
        root.currentWall = path
        // The scheme comes from wallpaper.json; only accept known values.
        var scheme = root.schemes.indexOf(root.scheme) >= 0 ? root.scheme : "smart"
        applyProc.command = ["bash", "-c", root._applyScript, "_",
            path,
            PrefsService.darkMode ? "dark" : "light",
            scheme,
            Paths.installDir + "/src/config/matugen.toml",
            PrefsService.dynamicThemeOverride ? "0" : "1"]
        applyProc.running = true
    }

    property Process applyProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.applying = false
            if (exitCode === 0 || exitCode === 2) {
                if (exitCode === 2)
                    console.warn("[WallpaperService] wallpaper applied but matugen failed; colors unchanged")
                root.wallpaperApplied(root.currentWall)
                root.saveConfig()
                // Trigger border update after wallpaper application finishes
                updateBorders()
            } else {
                console.warn("[WallpaperService] failed to apply wallpaper (exit " + exitCode + "): " + root.currentWall)
                root.currentWall = root._prevWall
            }
        }
    }

    function updateBorders() {
        if (Theme.active && String(Theme.active).trim() !== "") HyprService.setActiveBorder(String(Theme.active))
    }


    Component.onCompleted: {
        if (Theme.active && String(Theme.active).trim() !== "") {
            updateBorders()
        }
    }
}
