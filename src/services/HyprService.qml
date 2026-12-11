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
// - dispatch(expr):  Lua dispatcher expression, e.g. hl.dsp.focus({...})
// - evalLua(expr):   runtime config change via `hyprctl eval` (argv, no shell)
// - reloadConfig():  debounced, serialized `hyprctl reload`
// - queryBinds(cb):  live binds (`hyprctl binds -j`), passed to cb as an array
// - luaStr(v):       quote a value as a Lua string literal
// - activeSubmap:    current submap ("" for the global one)
//
// Settings applied with `hyprctl eval` are lost on every config reload, so
// the shell's desired state (gaps, frame blur, active border colour) lives
// here and is re-applied on startup and on every `configreloaded` event.
QtObject {
    id: root

    readonly property bool usingLua: Hyprland.usingLua
    readonly property bool available: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")

    // Emitted after Hyprland reloaded its config (ours or anyone else's).
    signal configReloaded()

    property string activeSubmap: ""

    // ── Primitives ────────────────────────────────────────────────────────────
    function luaStr(v) {
        return "\"" + String(v).replace(/\\/g, "\\\\").replace(/"/g, "\\\"")
                               .replace(/\n/g, "\\n").replace(/\r/g, "\\r") + "\""
    }

    function dispatch(expr) { Hyprland.dispatch(expr) }

    // `hyprctl eval` calls run from a queue. Everything queued while a call
    // is running goes out as one chunk; each statement is isolated with
    // pcall so one failure does not skip the others, and the errors are
    // raised together at the end so hyprctl reports them.
    property var _queue: []
    property string _evalChunk: ""
    property var _evalProc: Process {
        running: false
        stdout: StdioCollector { id: evalStdout }
        stderr: StdioCollector { id: evalStderr }
        onExited: function(exitCode, exitStatus) {
            var out = (evalStdout.text + " " + evalStderr.text).trim()
            if (exitCode !== 0 || /error/i.test(out))
                console.warn("[HyprService] hyprctl eval failed (" + exitCode + "): " + out + "\n  chunk: " + root._evalChunk)
            root._next()
        }
    }
    function _next() {
        if (root._evalProc.running || root._queue.length === 0) return
        var exprs = root._queue
        root._queue = []
        var chunk = exprs[0]
        if (exprs.length > 1) {
            chunk = "local __errs = {}\n" + exprs.map(function(e) {
                return "do local ok, err = pcall(function() " + e + " end); if not ok then __errs[#__errs + 1] = tostring(err) end end"
            }).join("\n") + "\nif #__errs > 0 then error(table.concat(__errs, \"; \")) end"
        }
        root._evalChunk = chunk
        root._evalProc.command = ["hyprctl", "eval", chunk]
        root._evalProc.running = true
    }
    function evalLua(expr) {
        if (!root.available) return
        root._queue = root._queue.concat([expr])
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
        if (!root.available) return
        console.info("[HyprService] config reload requested")
        if (root._configReloadProc.running) {
            root._configReloadPending = true
            return
        }
        root._configReloadTimer.restart()
    }

    // ── Queries ───────────────────────────────────────────────────────────────
    // Calls arriving while a query runs share its result.
    property var _bindsCallbacks: []
    property var _bindsProc: Process {
        command: ["hyprctl", "binds", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var list = []
                try {
                    var parsed = JSON.parse(text)
                    if (Array.isArray(parsed)) list = parsed
                } catch (e) {
                    console.warn("[HyprService] could not parse hyprctl binds:", e)
                }
                var cbs = root._bindsCallbacks
                root._bindsCallbacks = []
                for (var i = 0; i < cbs.length; i++) cbs[i](list)
            }
        }
    }
    function queryBinds(callback) {
        if (!root.available) { callback([]); return }
        root._bindsCallbacks = root._bindsCallbacks.concat([callback])
        if (!root._bindsProc.running) root._bindsProc.running = true
    }

    // Leaves `name` if Hyprland is still in it (e.g. the shell restarted
    // while the keybind editor held the capture submap).
    property string _leaveSubmap: ""
    property var _submapProc: Process {
        command: ["hyprctl", "submap"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var current = text.trim()
                if (current !== "" && current === root._leaveSubmap) {
                    console.info("[HyprService] leaving stale submap " + current)
                    root.submap("reset")
                }
            }
        }
    }
    function leaveSubmapIfActive(name) {
        if (!root.available || !name) return
        root._leaveSubmap = name
        root._submapProc.running = true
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
    // desktop entries, names; case-insensitive). Exact matches win; a
    // substring match (either way) needs at least 3 characters on the
    // shorter side so short classes like "st" do not match everything.
    function focusAppWindow(keys) {
        var ks = (keys || []).filter(function(k) { return k })
                             .map(function(k) { return String(k).toLowerCase() })
        if (ks.length === 0) return false
        var tls = Hyprland.toplevels.values
        var classes = []
        for (var i = 0; i < tls.length; i++) {
            var ipc = tls[i].lastIpcObject || {}
            classes.push(String(ipc["class"] || ipc.initialClass || "").toLowerCase())
        }
        function find(match) {
            for (var t = 0; t < tls.length; t++) {
                if (classes[t] === "") continue
                for (var k = 0; k < ks.length; k++) {
                    if (match(classes[t], ks[k])) { root.focusWindow(tls[t].address); return true }
                }
            }
            return false
        }
        return find(function(cls, key) { return cls === key })
            || find(function(cls, key) {
                   if (Math.min(cls.length, key.length) < 3) return false
                   return cls.indexOf(key) >= 0 || key.indexOf(cls) >= 0
               })
    }
    function setLayout(name)      { root.evalLua("hl.config({ general = { layout = " + luaStr(name) + " } })") }

    // ── Desired state ─────────────────────────────────────────────────────────
    property string activeBorder: ""     // "rrggbb" (set from the theme)
    property var    _savedGapsIn: null   // user's gaps_in (number or "t r b l") while focus mode overrides it
    property var    _appliedBlur: null   // blur value applied since the last reload

    function setActiveBorder(hex) {
        root.activeBorder = String(hex).replace("#", "")
        root._applyBorder()
    }

    function _applyBorder() {
        if (root.activeBorder === "") return
        root.evalLua("hl.config({ general = { [\"col.active_border\"] = { colors = { " + luaStr("rgb(" + root.activeBorder + ")") + " } } } })")
    }

    // Layer rules added at runtime cannot be removed, so only add one when
    // the value actually changes; a config reload clears them all.
    function _applyBlur() {
        var blur = !!PrefsService.bgBlur
        if (root._appliedBlur === blur) return
        root._appliedBlur = blur
        root.evalLua("hl.layer_rule({ match = { namespace = " + luaStr("^" + Brand.frameNamespace + "$") + " }, blur = "
             + (blur ? "true, ignore_alpha = 0.1" : "false") + " })")
    }

    // The shell's frame provides the outer spacing, so gaps_out is 0. In
    // focus mode the frame is hidden: gaps_in 0 / gaps_out 10, restoring the
    // user's gaps_in afterwards.
    function _applyGaps(readUserGaps) {
        if (ShellState.focusMode) {
            if (readUserGaps) { _gapsReadProc.running = true; return }
            root.evalLua("hl.config({ general = { gaps_in = 0, gaps_out = 10 } })")
        } else if (root._savedGapsIn !== null) {
            var v = typeof root._savedGapsIn === "number" ? String(root._savedGapsIn) : luaStr(root._savedGapsIn)
            root.evalLua("hl.config({ general = { gaps_in = " + v + ", gaps_out = 0 } })")
            root._savedGapsIn = null
        } else {
            root.evalLua("hl.config({ general = { gaps_out = 0 } })")
        }
    }

    // gaps_in is a CSS-style gap: "custom" holds "t r b l"; keep per-side
    // values as a string and collapse uniform ones to a number.
    function _parseGaps(o) {
        if (o.int !== undefined) return o.int > 0 ? o.int : null
        var parts = String(o.custom || "").trim().split(/\s+/).map(function(p) { return parseInt(p) })
        if (parts.length === 0 || parts.some(isNaN)) return null
        if (parts.every(function(p) { return p === parts[0] })) return parts[0] > 0 ? parts[0] : null
        return parts.join(" ")
    }

    property var _gapsReadProc: Process {
        command: ["hyprctl", "getoption", "general:gaps_in", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var v = root._parseGaps(JSON.parse(text))
                    if (v !== null) root._savedGapsIn = v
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
            if (event.name === "configreloaded") {
                // A reload restores the user's config and drops runtime
                // rules: re-read gaps_in if needed and re-apply everything.
                root._appliedBlur = null
                root.applyAll()
                root.configReloaded()
            } else if (event.name === "submap") {
                root.activeSubmap = event.data === "reset" ? "" : event.data
            }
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

    Component.onCompleted: applyAll()
}
