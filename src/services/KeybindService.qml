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

QtObject {
    id: root

    signal hyprlandReloadRequested()

    readonly property string _shellDir: Paths.installDir
    readonly property string _configDir: Paths.configDir
    readonly property string _luaPath:  _configDir + "/" + Brand.keybindFile
    // Existing user-owned autostart copies may still source this old generated path.
    readonly property string _legacyLuaPath: Paths.defaultConfigDir + "/" + Brand.dirName + "Keybinds.lua"
    readonly property string _jsonPath: Paths.userDataDir + "/keybinds.json"

    // JSON is the editable source of truth; Hyprland consumes generated Lua.
    // Parsing the small overriede JSON is cheaper and safer than editing Lua.

    // ── Capture gate ──────────────────────────────────────────────────────────
    // Set true by KeybindsPage while a combo is being recorded.
    // In your state handler (ShellState / Popups), observe this and dispatch:
    //   true  →  hyprctl dispatch submap, clean
    //   false →  hyprctl dispatch submap, reset
    property bool isCapturing: false

    // ── Defaults ──────────────────────────────────────────────────────────────
    readonly property var _defaults: ({
        "dashboard-home":     { mods: "SUPER",        key: "D",      label: "Dashboard: Home",      group: "Dashboard"      },
        "dashboard-stats":    { mods: "CTRL + SHIFT",  key: "ESCAPE", label: "Dashboard: System",    group: "Dashboard"      },
        "dashboard-kanban":   { mods: "SUPER",        key: "Z",      label: "Dashboard: Tasks",     group: "Dashboard"      },
        "launcher":           { mods: "SUPER",        key: "Q",      label: "App Launcher",         group: "Popups"         },
        "dashboard-config":   { mods: "SUPER",        key: "C",      label: "Dashboard: Config",    group: "Dashboard"      },
        "PowerMenu-toggle":   { mods: "SUPER",        key: "ESCAPE", label: "Power Menu",            group: "Popups"         },
        "notification-toggle":{ mods: "SUPER",        key: "N",      label: "Notifications",        group: "Popups"         },
        "wallpaper-toggle":   { mods: "SUPER",        key: "W",      label: "Wallpaper",            group: "Popups"         },
        "clipboard-toggle":   { mods: "SUPER",        key: "V",      label: "Clipboard",            group: "Popups"         },
        "wifi-toggle":        { mods: "SUPER + ALT",   key: "W",      label: "Network: Wi-Fi",       group: "Network Tabs"   },
        "bluetooth-toggle":   { mods: "SUPER + ALT",   key: "B",      label: "Network: Bluetooth",   group: "Network Tabs"   },
        "vpn-toggle":         { mods: "SUPER + ALT",   key: "G",      label: "Network: VPN",         group: "Network Tabs"   },
        "hotspot-toggle":     { mods: "SUPER + ALT",   key: "H",      label: "Network: Hotspot",     group: "Network Tabs"   },
        "audioOut-toggle":    { mods: "SUPER",        key: "A",      label: "Audio: Output",        group: "Audio Tabs"     },
        "audioIn-toggle":     { mods: "SUPER + ALT",   key: "I",      label: "Audio: Input",         group: "Audio Tabs"     },
        "audioMix-toggle":    { mods: "SUPER",        key: "M",      label: "Audio: Mixer",         group: "Audio Tabs"     },
        "focus-toggle":       { mods: "SUPER",        key: "B",      label: "Focus Mode",           group: "Quick Settings" },
        "lock-session":       { mods: "SUPER",        key: "X",      label: "Lock Screen",          group: "Quick Settings" },
        "screenshot-toggle":  { mods: "",             key: "PRINT",  label: "Screenshot",           group: "Quick Settings" },
        "screenrec-on":       { mods: "ALT",          key: "F9",     label: "Screen Record",        group: "Quick Settings" },
    })

    property var keybinds: ({})

    // ── Hyprland binds cache ──────────────────────────────────────────────────
    // Refreshed each time a BindRow enters capture mode.
    property var _hyprBinds: []

    property var _hyprBindsProc: Process {
        // Brand markers let the script skip the shell's own binds.
        command: ["python3", Paths.installDir + "/src/scripts/hypr_binds.py",
                  Brand.slug, Brand.dirName, Brand.displayName]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try   { root._hyprBinds = JSON.parse(text.trim()) }
                catch (e) { root._hyprBinds = [] }
            }
        }
    }

    function loadHyprBinds() {
        _hyprBindsProc.running = false
        _hyprBindsProc.running = true
    }

    // Converts "SUPER + SHIFT" → Hyprland modmask integer
    function _modsToMask(modsStr) {
        var mask = 0
        var parts = modsStr.toUpperCase().split("+")
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i].trim()
            if      (p === "SUPER") mask |= 64
            else if (p === "SHIFT") mask |= 1
            else if (p === "CTRL")  mask |= 4
            else if (p === "ALT")   mask |= 8
        }
        return mask
    }

    function _isModKey(key) {
        if (!key) return false
        var u = key.toUpperCase().trim()
        return u === "SUPER_L" || u === "SUPER_R" ||
               u === "ALT_L"   || u === "ALT_R"   ||
               u === "CONTROL_L" || u === "CONTROL_R" ||
               u === "SHIFT_L" || u === "SHIFT_R" ||
               u === "SUPER"   || u === "ALT"     ||
               u === "CTRL"    || u === "SHIFT"
    }

    function _modForModKey(key) {
        if (!key) return ""
        var u = key.toUpperCase().trim()
        if (u === "SUPER_L" || u === "SUPER_R" || u === "SUPER") return "SUPER"
        if (u === "ALT_L" || u === "ALT_R" || u === "ALT" || u === "ALTGR") return "ALT"
        if (u === "CONTROL_L" || u === "CONTROL_R" || u === "CTRL_L" || u === "CTRL_R" || u === "CTRL") return "CTRL"
        if (u === "SHIFT_L" || u === "SHIFT_R" || u === "SHIFT") return "SHIFT"
        return ""
    }

    function _normalizeKey(key) {
        if (!key) return ""
        var s = key.trim()
        var u = s.toUpperCase()
        if (u === "UNKNOWN")                                      return ""
        if (u === "SUPER_L" || u === "SUPER")                     return "SUPER_L"
        if (u === "SUPER_R")                                      return "SUPER_R"
        if (u === "ALT_L" || u === "ALT")                         return "Alt_L"
        if (u === "ALT_R" || u === "ALTGR")                       return "Alt_R"
        if (u === "CONTROL_L" || u === "CTRL_L" || u === "CTRL") return "Control_L"
        if (u === "CONTROL_R" || u === "CTRL_R")                  return "Control_R"
        if (u === "SHIFT_L" || u === "SHIFT")                     return "Shift_L"
        if (u === "SHIFT_R")                                      return "Shift_R"
        return u
    }

    function _effectiveMods(mods, key) {
        if ((!mods || mods === "") && root._isModKey(key)) {
            return root._modForModKey(key)
        }
        return mods || ""
    }

    // Returns a short description of the conflicting Hyprland bind, or "".
    // Own shell binds (arg contains "qs ipc") are filtered out.
    function wouldConflictHypr(action, mods, key) {
        var mask = _modsToMask(root._effectiveMods(mods, key))
        var k    = root._normalizeKey(key).toLowerCase()
        for (var i = 0; i < root._hyprBinds.length; i++) {
            var b = root._hyprBinds[i]
            if (b.submap !== "") continue  // ignore submaps
            if (b.mouse)         continue  // ignore mouse binds
            if (b.arg && (b.arg.indexOf("qs ipc") >= 0 || b.arg.indexOf("quickshell ipc") >= 0 || b.arg.indexOf(Brand.cliCommand + " ipc") >= 0)) continue // standard shell binds
            if (b.description && b.description.toLowerCase().indexOf(Brand.displayName.toLowerCase()) >= 0) continue // modular lua binds
            
            if (b.modmask === mask && (b.key || "").toLowerCase() === k) {
                if (b.description && b.description.trim() !== "") return b.description
                if (b.dispatcher === "__lua") return "Lua Bind (No Description)"
                var desc = b.dispatcher || ""
                if (b.arg) desc += ": " + b.arg.substring(0, 36)
                return desc || "Hyprland bind"
            }
        }
        return ""
    }

    readonly property var _comboMap: {
        var m = {}
        var ks = Object.keys(root.keybinds)
        for (var i = 0; i < ks.length; i++) {
            var b = root.keybinds[ks[i]]
            if (!b || !b.key || b.key === "") continue
            var combo = root._modsToMask(root._effectiveMods(b.mods, b.key)) + "+" + root._normalizeKey(b.key).toUpperCase()
            if (!m[combo]) m[combo] = [ks[i]]
            else           m[combo] = m[combo].concat([ks[i]])
        }
        return m
    }

    function isDuplicate(action) {
        var b = root.keybinds[action]
        if (!b || !b.key || b.key === "") return false
        var combo = root._modsToMask(root._effectiveMods(b.mods, b.key)) + "+" + root._normalizeKey(b.key).toUpperCase()
        return !!(root._comboMap[combo] && root._comboMap[combo].length > 1)
    }

    function conflictsWith(action) {
        var b = root.keybinds[action]
        if (!b || !b.key || b.key === "") return ""
        var combo = root._modsToMask(root._effectiveMods(b.mods, b.key)) + "+" + root._normalizeKey(b.key).toUpperCase()
        var list = root._comboMap[combo]
        if (!list || list.length < 2) return ""
        for (var i = 0; i < list.length; i++) {
            if (list[i] !== action) {
                var o = root.keybinds[list[i]]
                return o ? o.label : list[i]
            }
        }
        return ""
    }

    function wouldConflict(action, mods, key) {
        if (!key || key === "") return ""
        var mask = root._modsToMask(root._effectiveMods(mods, key))
        var k = root._normalizeKey(key).toUpperCase()
        var ks = Object.keys(root.keybinds)
        for (var i = 0; i < ks.length; i++) {
            if (ks[i] === action) continue
            var b = root.keybinds[ks[i]]
            if (b && b.key && root._modsToMask(root._effectiveMods(b.mods, b.key)) === mask && root._normalizeKey(b.key).toUpperCase() === k)
                return b.label || ks[i]
        }
        return ""
    }

    // ── Load ──────────────────────────────────────────────────────────────────
    // keybinds.json (overrides only) and the generated Lua binds file, both
    // written atomically.
    property bool _bindsLoaded: false
    property var _jsonStore: JsonStore {
        path: root._jsonPath
        onLoaded: root._applyLoaded(text())
        onLoadFailed: function(error) { root._applyLoaded("{}") }
        onErrorReported: function(operation, path, details) {
            StoreErrorService.report(path, operation, details)
        }
    }
    property var _luaFile: FileView {
        path: root._luaPath
        preload: false
        atomicWrites: true
        printErrors: false
        onSaved: {
            console.info("[KeybindService] saved generated binds to " + root._luaPath)
            root.hyprlandReloadRequested()
        }
        onSaveFailed: function(error) {
            root._reportLuaSaveFailure(root._luaPath, error)
        }
    }
    property var _compatLuaFile: FileView {
        path: root._legacyLuaPath
        preload: false
        atomicWrites: true
        printErrors: false
        onSaved: root.reload()
        onSaveFailed: function(error) {
            root._reportLuaSaveFailure(root._legacyLuaPath, error)
            root.hyprlandReloadRequested()
         }
    }

    function _applyLoaded(raw) {
        if (root._bindsLoaded) return
        root._bindsLoaded = true
        var merged = {}
        var defs   = root._defaults
        var dkeys  = Object.keys(defs)
        for (var i = 0; i < dkeys.length; i++) {
            var dk = dkeys[i]
            merged[dk] = { mods: defs[dk].mods, key: defs[dk].key,
                           label: defs[dk].label, group: defs[dk].group }
                }
                try {
                    var saved = JSON.parse(raw.trim() || "{}")
                    // The launcher used to be the dashboard's Apps page.
                    if (saved["dashboard-launcher"] && !saved["launcher"]) saved["launcher"] = saved["dashboard-launcher"]
                    var sk = Object.keys(saved)
                    for (var j = 0; j < sk.length; j++) {
                        var s = sk[j]
                        if (!merged[s]) continue
                        if (saved[s].mods !== undefined) merged[s].mods = saved[s].mods
                        if (saved[s].key  !== undefined) merged[s].key  = root._normalizeKey(saved[s].key)
                    }
                } catch(e) {
                    root._jsonStore.reportError("parse", e)
                }
                root.keybinds = merged
                root._writeFiles()
    }

    // ── Save / Reload ─────────────────────────────────────────────────────────
    function save() {
        var out  = {}
        var defs = root._defaults
        var ks   = Object.keys(root.keybinds)
        for (var i = 0; i < ks.length; i++) {
            var k = ks[i]
            if (!defs[k]) continue
            var b = root.keybinds[k]
            if (!b || !b.key || b.key === "" || b.key.toUpperCase() === "UNKNOWN") continue
            if (b.mods !== defs[k].mods || b.key !== defs[k].key)
                out[k] = { mods: b.mods, key: b.key }
        }
        root._jsonStore.save(JSON.stringify(out, null, 2))
        root._writeFiles()
    }

    // Persist to disk and reload Hyprland in one call
    function saveAndReload() {
        // The write path emits a request; HyprService performs reload.
        save()
    }

    function _reportLuaSaveFailure(path, error) {
        var detail = FileViewError.toString(error)
        console.warn("[KeybindService] failed to save Lua keybind file " + path + ": " + detail)
        StoreErrorService.report(path, "save", detail)
    }

    // Updates in-memory only — does NOT persist.
    // Callers responsible for invoking saveAndReload() when ready.
    function updateBinding(action, newMods, newKey) {
        var old = root.keybinds[action]
        if (!old) return
        var m = newMods.toUpperCase().trim()
        var k = root._normalizeKey(newKey)
        if (k === "") return
        if (root.wouldConflict(action, m, k) !== "") return
        var copy     = Object.assign({}, root.keybinds)
        copy[action] = { mods: m, key: k, label: old.label, group: old.group }
        root.keybinds = copy
    }

    // Reset is always immediate — reverts to default and reloads right away
    function resetBinding(action) {
        var def = root._defaults[action]
        if (!def) return
        updateBinding(action, def.mods, def.key)
        saveAndReload()
    }

	// Allows the UI to explicitly unbind an action (or preserve installer unbinds)
    function unbindBinding(action) {
        var old = root.keybinds[action]
        if (!old) return
        
        var copy = Object.assign({}, root.keybinds)
        copy[action] = { mods: "", key: "", label: old.label, group: old.group }
        root.keybinds = copy
        
        saveAndReload()
    }

    // ── File generation ───────────────────────────────────────────────────────

    // Write the generated Lua atomically and schedule a fallback reload. The
    // saved callbacks restart the timer once both files have reached disk.
    function _writeFiles() {
        console.info("[KeybindService] writing generated binds to " + root._luaPath)
        root._luaFile.setText(_genLua())
        root._compatLuaFile.setText(_legacyLuaLoader())
        root.hyprlandReloadRequested()
    }

    function _legacyLuaLoader() {
        var luaPath = root._luaPath.replace(/\\/g, "\\\\").replace(/"/g, "\\\"")
        return [
            "-- Compatibility forwarder for older installed autostart files.",
            "local keybind_path = \"" + luaPath + "\"",
            "local file = io.open(keybind_path, \"r\")",
            "if file then file:close(); dofile(keybind_path) end"
        ].join("\n")
    }

    function _grouped() {
        var groups = {}; var order = []
        var ks = Object.keys(root.keybinds)
        for (var i = 0; i < ks.length; i++) {
            var k = ks[i]; var b = root.keybinds[k]
            if (!b || b.mods === undefined || !b.key || b.key === "" || b.key.toUpperCase() === "UNKNOWN") continue
            var g = b.group || "Other"
            if (!groups[g]) { groups[g] = []; order.push(g) }
            var entry = { k: k, mods: b.mods, key: b.key, label: b.label }
            groups[g].push(entry)
        }
        return { groups: groups, order: order }
    }

    function _genLua() {
        var sd   = root._shellDir.replace(/"/g, "\\\"")
        var data = _grouped()
        
        var lines = [
            "-- ==============================================================================",
            "-- " + Brand.displayName + " Keybinds",
            "-- Auto-generated by Quickshell. Do not edit manually.",
            "-- ==============================================================================",
            ""
        ]

        if (!Paths.isNix) {
            lines.push("local shell = \"" + sd + "\"")
            lines.push("")
        }

        lines.push("-- ==============================================================================")
        lines.push("-- Capture Submap (Disables all normal binds during recording)")
        lines.push("-- ==============================================================================")
        lines.push("hl.define_submap(\"" + Brand.submapClean + "\", function()")
        lines.push("    -- Emergency exit in case the shell crashes during capture")
        lines.push("    hl.bind(\"CTRL + ESCAPE\", function()")
        lines.push("        hl.dispatch(hl.dsp.exec_cmd(\"notify-send '" + Brand.displayName + "' 'Emergency Exit: Keybinds re-enabled.'\"))")
        lines.push("        hl.dispatch(hl.dsp.submap(\"reset\"))")
        lines.push("    end, { description = \"Emergency return to global submap\" })")
        lines.push("end)")
        lines.push("")
        lines.push("-- ==============================================================================")
        lines.push("-- User Defined Bindings")
        lines.push("-- ==============================================================================")
        lines.push("")
        
        for (var gi = 0; gi < data.order.length; gi++) {
            var g = data.order[gi]
            lines.push("-- " + g)
            var entries = data.groups[g]
            for (var ei = 0; ei < entries.length; ei++) {
                var e = entries[ei]
                var isModOnly = (e.mods === "" && root._isModKey(e.key))
                var luaBindStr = isModOnly
                    ? (root._modForModKey(e.key) + " + " + e.key)
                    : ((e.mods !== "") ? (e.mods + " + " + e.key) : e.key)
                var descLabel = (e.label || e.k).replace(/"/g, "\\\"")
                var opts = isModOnly
                    ? "{ description = \"" + Brand.bindDescPrefix + descLabel + "\", release = true }"
                    : "{ description = \"" + Brand.bindDescPrefix + descLabel + "\" }"
                var execCmd = Paths.isNix
                    ? ("hl.dsp.exec_cmd(\"" + Brand.cliCommand + " ipc call " + e.k + " toggle\")")
                    : ("hl.dsp.exec_cmd(\"qs ipc -p \" .. shell .. \" call " + e.k + " toggle\")")
                lines.push("hl.bind(\"" + luaBindStr + "\", " + execCmd + ", " + opts + ")")
            }
            lines.push("")
        }
        return lines.join("\n")
    }


}
