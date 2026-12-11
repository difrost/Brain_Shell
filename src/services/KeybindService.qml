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

// Shell keybindings.
//
// keybinds.json (overrides of `defaults` only; { mods: "", key: "" } is an
// explicit unbind) is the editable source of truth. Hyprland consumes the
// generated ShellKeybindings.lua; it is rewritten (and Hyprland reloaded)
// only when its content changes.
//
// A combo is identified by comboKey(mods, key): the modifier mask plus the
// upper-cased key. Changes are applied as one transaction (applyChanges), so
// swaps work and any other action left on a combo taken by a changed one is
// unbound.
QtObject {
    id: root

    // Hyprland left the capture submap on its own (emergency exit, config
    // reload) while a combo was being recorded; the editor should stop.
    signal captureAborted()

    readonly property string _luaPath:  Paths.configDir + "/" + Brand.keybindFile
    // Autostart copies from older releases source this path; it gets a
    // forwarder to the current file if it exists.
    readonly property string _legacyLuaPath: Paths.defaultConfigDir + "/" + Brand.dirName + "Keybinds.lua"
    readonly property string _jsonPath: Paths.userDataDir + "/keybinds.json"

    // ── Defaults ──────────────────────────────────────────────────────────────
    // Keys are IPC targets (IpcManager), each called with `toggle`.
    readonly property var defaults: ({
        "dashboard-home":     { mods: "SUPER",        key: "D",      label: "Dashboard: Home",      group: "Dashboard"      },
        "dashboard-stats":    { mods: "CTRL + SHIFT", key: "ESCAPE", label: "Dashboard: System",    group: "Dashboard"      },
        "dashboard-kanban":   { mods: "SUPER",        key: "Z",      label: "Dashboard: Tasks",     group: "Dashboard"      },
        "launcher":           { mods: "SUPER",        key: "Q",      label: "App Launcher",         group: "Popups"         },
        "dashboard-config":   { mods: "SUPER",        key: "C",      label: "Dashboard: Config",    group: "Dashboard"      },
        "PowerMenu-toggle":   { mods: "SUPER",        key: "ESCAPE", label: "Power Menu",           group: "Popups"         },
        "notification-toggle":{ mods: "SUPER",        key: "N",      label: "Notifications",        group: "Popups"         },
        "wallpaper-toggle":   { mods: "SUPER",        key: "W",      label: "Wallpaper",            group: "Popups"         },
        "clipboard-toggle":   { mods: "SUPER",        key: "V",      label: "Clipboard",            group: "Popups"         },
        "wifi-toggle":        { mods: "SUPER + ALT",  key: "W",      label: "Network: Wi-Fi",       group: "Network Tabs"   },
        "bluetooth-toggle":   { mods: "SUPER + ALT",  key: "B",      label: "Network: Bluetooth",   group: "Network Tabs"   },
        "vpn-toggle":         { mods: "SUPER + ALT",  key: "G",      label: "Network: VPN",         group: "Network Tabs"   },
        "hotspot-toggle":     { mods: "SUPER + ALT",  key: "H",      label: "Network: Hotspot",     group: "Network Tabs"   },
        "audioOut-toggle":    { mods: "SUPER",        key: "A",      label: "Audio: Output",        group: "Audio Tabs"     },
        "audioIn-toggle":     { mods: "SUPER + ALT",  key: "I",      label: "Audio: Input",         group: "Audio Tabs"     },
        "audioMix-toggle":    { mods: "SUPER",        key: "M",      label: "Audio: Mixer",         group: "Audio Tabs"     },
        "focus-toggle":       { mods: "SUPER",        key: "B",      label: "Focus Mode",           group: "Quick Settings" },
        "lock-session":       { mods: "SUPER",        key: "X",      label: "Lock Screen",          group: "Quick Settings" },
        "screenshot-toggle":  { mods: "",             key: "PRINT",  label: "Screenshot",           group: "Quick Settings" },
        "screenrec-on":       { mods: "ALT",          key: "F9",     label: "Screen Record",        group: "Quick Settings" },
    })

    // Emergency exit bound inside the capture submap; cannot be assigned.
    readonly property var _reserved: ({ mods: "CTRL", key: "ESCAPE", label: "Emergency exit (reserved)" })

    // action -> { mods, key, label, group }; mods/key normalized, key "" = unbound.
    property var keybinds: ({})
    property bool loaded: false

    // ── Capture gate ──────────────────────────────────────────────────────────
    // Set by the keybind editor while a combo is being recorded: all normal
    // binds are disabled through the capture submap.
    property bool isCapturing: false
    property bool _inCaptureSubmap: false

    onIsCapturingChanged: {
        root._inCaptureSubmap = false
        HyprService.submap(root.isCapturing ? Brand.submapClean : "reset")
        if (root.isCapturing) root.refreshHyprBinds()
    }

    property var _hyprConn: Connections {
        target: HyprService
        function onActiveSubmapChanged() {
            if (!root.isCapturing) return
            if (HyprService.activeSubmap === Brand.submapClean) root._inCaptureSubmap = true
            else if (root._inCaptureSubmap) root.captureAborted()
        }
        function onConfigReloaded() { root.refreshHyprBinds() }
    }

    // ── Normalization ─────────────────────────────────────────────────────────
    readonly property var _modBits:    ({ SUPER: 64, CTRL: 4, ALT: 8, SHIFT: 1 })
    readonly property var _modOrder:   ["SUPER", "CTRL", "ALT", "SHIFT"]
    readonly property var _modAliases: ({
        SUPER: "SUPER", WIN: "SUPER", META: "SUPER", LOGO: "SUPER", MOD4: "SUPER",
        CTRL: "CTRL", CONTROL: "CTRL", ALT: "ALT", MOD1: "ALT", SHIFT: "SHIFT"
    })

    // "super+shift" -> "SUPER + SHIFT" (canonical order); null if invalid.
    function normalizeMods(mods) {
        if (typeof mods !== "string") return null
        var seen = {}
        var parts = mods.split("+")
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i].trim().toUpperCase()
            if (p === "") continue
            var m = root._modAliases[p]
            if (!m) return null
            seen[m] = true
        }
        return root._modOrder.filter(function(m) { return seen[m] }).join(" + ")
    }

    // Keysym name (upper-cased; modifier keys keep their xkb spelling) or
    // code:<n>. "" means unbound, null means not a valid Hyprland key.
    function normalizeKey(key) {
        if (typeof key !== "string") return null
        var u = key.trim().toUpperCase()
        if (u === "" || u === "UNKNOWN")                          return ""
        if (u === "SUPER_L" || u === "SUPER")                     return "SUPER_L"
        if (u === "SUPER_R")                                      return "SUPER_R"
        if (u === "ALT_L" || u === "ALT")                         return "Alt_L"
        if (u === "ALT_R" || u === "ALTGR")                       return "Alt_R"
        if (u === "CONTROL_L" || u === "CTRL_L" || u === "CTRL") return "Control_L"
        if (u === "CONTROL_R" || u === "CTRL_R")                  return "Control_R"
        if (u === "SHIFT_L" || u === "SHIFT")                     return "Shift_L"
        if (u === "SHIFT_R")                                      return "Shift_R"
        if (/^CODE:[0-9]+$/.test(u))                              return "code:" + u.substring(5)
        if (!/^[A-Z0-9_]+$/.test(u))                              return null
        return u
    }

    function isModKey(key) { return root._modForModKey(key) !== "" }

    function _modForModKey(key) {
        var u = String(key || "").toUpperCase()
        if (u === "SUPER_L" || u === "SUPER_R")       return "SUPER"
        if (u === "ALT_L" || u === "ALT_R")           return "ALT"
        if (u === "CONTROL_L" || u === "CONTROL_R")   return "CTRL"
        if (u === "SHIFT_L" || u === "SHIFT_R")       return "SHIFT"
        return ""
    }

    function _mask(mods) {
        var n = root.normalizeMods(mods) || ""
        var mask = 0
        if (n !== "") n.split(" + ").forEach(function(m) { mask |= root._modBits[m] })
        return mask
    }

    // A bare modifier key (e.g. SUPER_L) is bound as "SUPER + SUPER_L" on release.
    function _effectiveMods(mods, key) {
        var m = root.normalizeMods(mods) || ""
        return (m === "" && root.isModKey(key)) ? root._modForModKey(key) : m
    }

    // Canonical identity of a combo: "<modmask>+<KEY>"; "" when unbound/invalid.
    function comboKey(mods, key) {
        var k = root.normalizeKey(key)
        if (!k) return ""
        return root._mask(root._effectiveMods(mods, k)) + "+" + k.toUpperCase()
    }

    // ── Conflicts ─────────────────────────────────────────────────────────────
    // `state` is a keybinds-like map (see overlay()).
    function conflictsIn(state, action, mods, key) {
        var combo = root.comboKey(mods, key)
        if (combo === "") return []
        return Object.keys(state).filter(function(a) {
            var b = state[a]
            return a !== action && b && root.comboKey(b.mods, b.key) === combo
        })
    }

    function conflictIn(state, action, mods, key) {
        var list = root.conflictsIn(state, action, mods, key)
        if (list.length === 0) return ""
        var b = root.keybinds[list[0]]
        return b ? b.label : list[0]
    }

    function reservedConflict(mods, key) {
        var combo = root.comboKey(mods, key)
        return combo !== "" && combo === root.comboKey(root._reserved.mods, root._reserved.key) ? root._reserved.label : ""
    }

    // Description of a non-shell Hyprland bind on the same combo, or "".
    function hyprConflict(mods, key) {
        var k = root.normalizeKey(key)
        if (!k) return ""
        var mask = root._mask(root._effectiveMods(mods, k))
        var kl = k.toLowerCase()
        for (var i = 0; i < root.hyprBinds.length; i++) {
            var b = root.hyprBinds[i]
            if (b.mouse || (b.submap && !b.submap_universal)) continue
            if (b.modmask !== mask || String(b.key || "").toLowerCase() !== kl) continue
            if (b.description) return b.description
            if (b.dispatcher === "__lua") return "Lua bind (no description)"
            var desc = b.dispatcher || ""
            if (b.arg) desc += ": " + String(b.arg).substring(0, 36)
            return desc || "Hyprland bind"
        }
        return ""
    }

    // keybinds with `changes` ({ action: { mods, key } }) applied; invalid
    // changes are ignored.
    function overlay(changes) {
        var out = Object.assign({}, root.keybinds)
        Object.keys(changes || {}).forEach(function(a) {
            var cur = out[a]
            if (!cur) return
            var e = root._normalizeEntry(changes[a])
            if (!e) return
            out[a] = { mods: e.mods, key: e.key, label: cur.label, group: cur.group }
        })
        return out
    }

    function _normalizeEntry(e) {
        if (!e || typeof e !== "object") return null
        var k = root.normalizeKey(e.key)
        var m = root.normalizeMods(e.mods === undefined ? "" : e.mods)
        if (k === null || m === null) return null
        return { mods: k === "" ? "" : m, key: k }
    }

    // ── Hyprland binds (read-only list and conflict source) ───────────────────
    property var hyprBinds: []
    property bool hyprBindsReady: false

    function refreshHyprBinds() {
        HyprService.queryBinds(function(list) {
            root.hyprBinds = list.filter(function(b) { return !root._isOwnBind(b) })
            root.hyprBindsReady = true
        })
    }

    // Binds generated by this service (current and older releases).
    function _isOwnBind(b) {
        var desc = String(b.description || "")
        if (desc.indexOf(Brand.bindDescPrefix) === 0) return true
        if (desc.toLowerCase().indexOf(Brand.displayName.toLowerCase()) >= 0) return true
        var arg = String(b.arg || "")
        return arg.indexOf("qs ipc") >= 0 || arg.indexOf("quickshell ipc") >= 0
            || arg.indexOf(Brand.cliCommand + " ipc") >= 0
    }

    // ── Editing ───────────────────────────────────────────────────────────────
    // Applies staged changes ({ action: { mods, key } }, key "" unbinds) as
    // one transaction, persists them and regenerates the Lua. Any other
    // action left on a combo now taken by a changed action is unbound.
    // Returns the actions unbound that way.
    function applyChanges(changes) {
        if (!root.loaded) return []
        var next = root.overlay(changes)
        var taken = {}
        Object.keys(changes || {}).forEach(function(a) {
            if (!next[a]) return
            var c = root.comboKey(next[a].mods, next[a].key)
            if (c !== "") taken[c] = a
        })
        var displaced = []
        Object.keys(next).forEach(function(a) {
            if (changes[a] !== undefined) return
            var c = root.comboKey(next[a].mods, next[a].key)
            if (c !== "" && taken[c] !== undefined) {
                next[a] = { mods: "", key: "", label: next[a].label, group: next[a].group }
                displaced.push(a)
            }
        })
        root.keybinds = next
        root._persist()
        root._writeLua()
        return displaced
    }

    function resetBinding(action) {
        var def = root.defaults[action]
        if (!def) return []
        var c = {}
        c[action] = { mods: def.mods, key: def.key }
        return root.applyChanges(c)
    }

    function unbindBinding(action) {
        var c = {}
        c[action] = { mods: "", key: "" }
        return root.applyChanges(c)
    }

    // ── Persistence ───────────────────────────────────────────────────────────
    property var _store: DataStore {
        path: root._jsonPath
        fallback: ({})
        validate: function(d) { return d !== null && typeof d === "object" && !Array.isArray(d) }
        onReady: function(data) { root._applyLoaded(data) }
    }

    function _defaultEntry(action) {
        return root._normalizeEntry(root.defaults[action])
    }

    function _applyLoaded(saved) {
        var merged = {}
        Object.keys(root.defaults).forEach(function(a) {
            var d = root._defaultEntry(a)
            merged[a] = { mods: d.mods, key: d.key, label: root.defaults[a].label, group: root.defaults[a].group }
        })
        // The launcher used to be the dashboard's Apps page.
        if (saved["dashboard-launcher"] && !saved["launcher"]) saved["launcher"] = saved["dashboard-launcher"]
        var invalid = []
        Object.keys(saved).forEach(function(a) {
            if (!merged[a]) return
            var e = root._normalizeEntry(saved[a])
            if (!e) { invalid.push(a); return }
            merged[a].mods = e.mods
            merged[a].key  = e.key
        })
        if (invalid.length > 0)
            root._store.reportError("parse", "ignored invalid entries (defaults used): " + invalid.join(", "))
        root.keybinds = merged
        root.loaded = true
        root._writeLua()
    }

    function _persist() {
        var out = {}
        Object.keys(root.defaults).forEach(function(a) {
            var b = root.keybinds[a]
            var d = root._defaultEntry(a)
            if (b && (b.mods !== d.mods || b.key !== d.key)) out[a] = { mods: b.mods, key: b.key }
        })
        root._store.saveJson(out)
    }

    // ── Generated Lua ─────────────────────────────────────────────────────────
    // The file on disk is read first so an unchanged configuration is never
    // rewritten (and Hyprland never reloaded) on shell start.
    property bool _luaRead: false
    property string _luaOnDisk: ""

    property var _luaFile: FileView {
        path: root._luaPath
        atomicWrites: true
        printErrors: false
        onLoaded: root._luaReadDone(text())
        onLoadFailed: function(error) { root._luaReadDone("") }
        onSaved: {
            console.info("[KeybindService] saved generated binds to " + root._luaPath)
            HyprService.reloadConfig()
        }
        onSaveFailed: function(error) {
            root._luaOnDisk = ""      // unknown now: write again next time
            root._reportLuaSaveFailure(root._luaPath, error)
        }
    }

    function _luaReadDone(text) {
        if (root._luaRead) return
        root._luaRead = true
        root._luaOnDisk = text
        root._writeLua()
    }

    function _writeLua() {
        // An unreadable keybinds.json must not turn the user's binds into defaults.
        if (!root.loaded || !root._luaRead || root._store.loadStatus === "failed") return
        var text = root._genLua()
        if (text === root._luaOnDisk) return
        root._luaOnDisk = text
        console.info("[KeybindService] writing generated binds to " + root._luaPath)
        root._luaFile.setText(text)
    }

    // Constant content, so written at most once (when an old file exists).
    property bool _legacyChecked: false
    property var _legacyFile: FileView {
        path: root._legacyLuaPath !== root._luaPath ? root._legacyLuaPath : ""
        atomicWrites: true
        printErrors: false
        onLoaded: {
            if (root._legacyChecked) return
            root._legacyChecked = true
            var want = root._legacyLuaLoader()
            if (text() !== want) setText(want)
        }
        onSaved: {
            console.info("[KeybindService] saved legacy keybind forwarder to " + root._legacyLuaPath)
            HyprService.reloadConfig()
        }
        onSaveFailed: function(error) { root._reportLuaSaveFailure(root._legacyLuaPath, error) }
    }

    function _legacyLuaLoader() {
        function L(v) { return HyprService.luaStr(v) }
        return [
            "-- Compatibility forwarder for autostart files from older releases.",
            "local path = " + L(root._luaPath),
            "local f = io.open(path, \"r\")",
            "if f then",
            "    f:close()",
            "    local ok, err = pcall(dofile, path)",
            "    if not ok then print(" + L(Brand.displayName + ": failed to load ") + " .. path .. \": \" .. tostring(err)) end",
            "end",
            ""
        ].join("\n")
    }

    function _reportLuaSaveFailure(path, error) {
        var detail = FileViewError.toString(error)
        console.warn("[KeybindService] failed to save Lua keybind file " + path + ": " + detail)
        StoreErrorService.report(path, "save", detail)
    }

    // POSIX single-quoted shell word (exec_cmd runs through a shell).
    function _shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }

    readonly property string _ipcPrefix: Paths.isNix
        ? Brand.cliCommand + " ipc call"
        : "qs ipc -p " + root._shq(Paths.installDir) + " call"

    function _genLua() {
        function L(v) { return HyprService.luaStr(v) }
        var lines = [
            "-- ==============================================================================",
            "-- " + Brand.displayName + " Keybinds",
            "-- Auto-generated by " + Brand.displayName + ". Do not edit; use the keybind editor.",
            "-- ==============================================================================",
            "",
            "-- Capture submap: disables all normal binds while the editor records a combo.",
            "hl.define_submap(" + L(Brand.submapClean) + ", function()",
            "    -- Emergency exit in case the shell crashes during capture",
            "    hl.bind(" + L(root._reserved.mods + " + " + root._reserved.key) + ", function()",
            "        hl.dispatch(hl.dsp.exec_cmd(" + L("notify-send " + root._shq(Brand.displayName) + " "
                                                      + root._shq("Emergency exit: keybinds re-enabled.")) + "))",
            "        hl.dispatch(hl.dsp.submap(\"reset\"))",
            "    end, { description = " + L(Brand.bindDescPrefix + "Emergency return to global submap") + " })",
            "end)",
            ""
        ]

        var groups = {}, order = []
        Object.keys(root.defaults).forEach(function(a) {
            var b = root.keybinds[a]
            if (!b || b.key === "") return
            var g = b.group || "Other"
            if (!groups[g]) { groups[g] = []; order.push(g) }
            groups[g].push(a)
        })

        order.forEach(function(g) {
            lines.push("-- " + g)
            groups[g].forEach(function(a) {
                var b = root.keybinds[a]
                var modOnly = b.mods === "" && root.isModKey(b.key)
                var mods = modOnly ? root._modForModKey(b.key) : b.mods
                var combo = mods !== "" ? mods + " + " + b.key : b.key
                var opts = "{ description = " + L(Brand.bindDescPrefix + (b.label || a))
                         + (modOnly ? ", release = true" : "") + " }"
                lines.push("hl.bind(" + L(combo) + ", hl.dsp.exec_cmd("
                           + L(root._ipcPrefix + " " + a + " toggle") + "), " + opts + ")")
            })
            lines.push("")
        })
        return lines.join("\n")
    }

    Component.onCompleted: {
        HyprService.leaveSubmapIfActive(Brand.submapClean)
        root.refreshHyprBinds()
    }
}
