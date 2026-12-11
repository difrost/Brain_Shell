/*
 * Brain Shell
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
import Quickshell.Hyprland
import "../"

// Single integration point with Hyprland (Lua configs only).
//
// - dispatch(expr): Lua dispatcher expression, e.g. hl.dsp.focus({...})
// - evalLua(expr):  runtime config change via `hyprctl eval` (argv, no shell)
// - reloadConfig(): debounced config reload requested by generated Lua writers
// - luaStr(v):      quote a value as a Lua string literal
//
// Settings applied with `hyprctl eval` are lost on every config reload, so
// the shell's desired state (gaps, frame blur, active border colour) lives
// here and is re-applied on startup and on every `configreloaded` event.
QtObject {
    id: root

    readonly property bool usingLua: Hyprland.usingLua

    // ── Primitives ────────────────────────────────────────────────────────────
    function luaStr(v) {
        return "\"" + String(v).replace(/\\/g, "\\\\").replace(/"/g, "\\\"")
                               .replace(/\n/g, "\\n").replace(/\r/g, "\\r") + "\""
    }

    function dispatch(expr) { Hyprland.dispatch(expr) }

    // `hyprctl eval` calls run sequentially from a queue.
    property var _queue: []
    property var _evalProc: Process {
        running: false
        onExited: root._next()
    }
    function _next() {
        if (root._evalProc.running || root._queue.length === 0) return
        root._evalProc.command = ["hyprctl", "eval", root._queue.shift()]
        root._evalProc.running = true
    }
    function evalLua(expr) {
        if (!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) return
        root._queue.push(expr)
        root._next()
    }

    // Config reload requests are debounced and serialized with each other.
    property bool _configReloadPending: false
    property var _configReloadProc: Process {
        command: ["hyprctl", "reload"]
        running: false
        stderr: StdioCollector { id: configReloadStderr }
        onExited: function(exitCode, exitStatus) {
            var detail = configReloadStderr.text.trim()
            if (exitCode !== 0 || detail !== "") {
                console.warn("[HyprService] hyprctl reload exited " + exitCode + ": " + detail)
            } else {
                console.info("[HyprService] Hyprland config reload completed")
            }
            if (root._configReloadPending) {
                root._configReloadPending = false
                root._configReloadTimer.restart()
            }
        }
    }
    property var _configReloadTimer: Timer {
        interval: 300
        repeat: false
        onTriggered: {
            if (root._configReloadProc.running) {
                root._configReloadPending = true
                return
            }
            root._configReloadProc.running = true
        }
    }
    function reloadConfig() {
        console.info("[HyprService] config reload requested")
        if (root._configReloadProc.running) {
            root._configReloadPending = true
            return
        }
        root._configReloadTimer.restart()
    }

    // ── Typed helpers ─────────────────────────────────────────────────────────
    function focusWorkspace(id)   { dispatch("hl.dsp.focus({ workspace = " + luaStr(id) + " })") }
    function toggleSpecial(name)  { dispatch("hl.dsp.workspace.toggle_special(" + luaStr(name) + ")") }
    function submap(name)         { dispatch("hl.dsp.submap(" + luaStr(name) + ")") }
    function focusWindow(address) {
        var a = String(address)
        if (a.indexOf("0x") !== 0) a = "0x" + a
        dispatch("hl.dsp.focus({ window = " + luaStr("address:" + a) + " })")
    }
    // Focus the first window whose class matches one of `keys` (app ids,
    // desktop entries, names; case-insensitive, substring either way).
    function focusAppWindow(keys) {
        var ks = (keys || []).filter(function(k) { return k })
                             .map(function(k) { return String(k).toLowerCase() })
        if (ks.length === 0) return false
        var tls = Hyprland.toplevels.values
        for (var i = 0; i < tls.length; i++) {
            var ipc = tls[i].lastIpcObject || {}
            var cls = String(ipc["class"] || ipc.initialClass || "").toLowerCase()
            if (cls === "") continue
            for (var k = 0; k < ks.length; k++) {
                if (cls === ks[k] || cls.indexOf(ks[k]) >= 0 || ks[k].indexOf(cls) >= 0) {
                    root.focusWindow(tls[i].address)
                    return true
                }
            }
        }
        return false
    }
    function setLayout(name)      { eval("hl.config({ general = { layout = " + luaStr(name) + " } })") }

    // ── Desired state ─────────────────────────────────────────────────────────
    property string activeBorder: ""     // "rrggbb" (set from the theme)
    property int    _savedGapsIn: -1     // user's gaps_in while focus mode overrides it

    function setActiveBorder(hex) {
        root.activeBorder = String(hex).replace("#", "")
        root._applyBorder()
    }

    function _applyBorder() {
        if (root.activeBorder === "") return
        evalLua("hl.config({ general = { [\"col.active_border\"] = { colors = { " + luaStr("rgb(" + root.activeBorder + ")") + " } } } })")
    }

    function _applyBlur() {
        evalLua("hl.layer_rule({ match = { namespace = " + luaStr("^" + Brand.frameNamespace + "$") + " }, blur = "
             + (PrefsService.bgBlur ? "true, ignore_alpha = 0.1" : "false") + " })")
    }

    // The shell's frame provides the outer spacing, so gaps_out is 0. In
    // focus mode the frame is hidden: gaps_in 0 / gaps_out 10, restoring the
    // user's gaps_in afterwards.
    function _applyGaps(readUserGaps) {
        if (ShellState.focusMode) {
            if (readUserGaps) { _gapsReadProc.running = true; return }
            evalLua("hl.config({ general = { gaps_in = 0, gaps_out = 10 } })")
        } else if (root._savedGapsIn >= 0) {
            evalLua("hl.config({ general = { gaps_in = " + root._savedGapsIn + ", gaps_out = 0 } })")
            root._savedGapsIn = -1
        } else {
            evalLua("hl.config({ general = { gaps_out = 0 } })")
        }
    }

    property var _gapsReadProc: Process {
        command: ["hyprctl", "getoption", "general:gaps_in", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var o = JSON.parse(text)
                    var v = o.int !== undefined ? o.int : parseInt(String(o.custom || "").trim())
                    if (!isNaN(v) && v > 0) root._savedGapsIn = v
                } catch (e) {
                    console.warn("[HyprService] could not read gaps_in:", e)
                }
                root._applyGaps(false)
            }
        }
    }

    function applyAll() {
        root._applyGaps(ShellState.focusMode)
        root._applyBlur()
        root._applyBorder()
    }

    property var _hyprConn: Connections {
        target: Hyprland
        function onRawEvent(event) {
            // A reload restores the user's config: re-read gaps_in if needed
            // and re-apply everything set at runtime.
            if (event.name === "configreloaded") root.applyAll()
        }
    }

    property var _stateConn: Connections {
        target: ShellState
        function onFocusModeChanged() { root._applyGaps(ShellState.focusMode) }
    }

    property var _prefsConn: Connections {
        target: PrefsService
        function onBgBlurChanged() { root._applyBlur() }
        function onLoaded()        { root._applyBlur() }
    }

    // Keybind editor capture: disable all normal binds while recording.
    property var _keybindConn: Connections {
        target: KeybindService
        function onIsCapturingChanged() {
            root.submap(KeybindService.isCapturing ? Brand.submapClean : "reset")
        }
        function onHyprlandReloadRequested() { root.reloadConfig() }
    }

    Component.onCompleted: applyAll()
}
