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

import QtQuick
import Quickshell.Io

// Persistent JSON file: load-state tracking, corrupt-file backups and
// atomic, debounced writes. Use DataStore (services/) to get errors reported
// to the user; this component stays free of service dependencies.
//
//   DataStore {
//       path: Paths.userDataDir + "/tasks.json"
//       fallback: ({ tasks: [] })
//       validate: function(d) { return Array.isArray(d.tasks) }
//       onReady: function(data) { root._apply(data) }
//   }
//   store.saveJson(obj)      // debounced
//   store.saveJsonNow(obj)   // immediate
//
// ready(data) fires once per path with the parsed file, or with a copy of
// `fallback` when the file cannot be used:
//   missing  file absent or empty: normal first run, not reported, writable
//   corrupt  invalid JSON or rejected by `validate`: the original text is
//            copied to <path>.corrupt-<timestamp> first; writable once the
//            backup is on disk, never writable if the backup fails
//   failed   unreadable (permissions, I/O): reported, never writable, so the
//            fallback cannot replace a file that may still hold user data
// Writes requested before the load resolves are held and flushed once the
// store is writable. A failed write is retried once. A write still pending
// when the store is destroyed (shell reload/quit) is flushed synchronously.
FileView {
    id: store

    signal ready(var data)
    signal errorReported(string operation, string path, string detail)

    property var fallback: ({})
    property var validate: null          // optional function(data) -> bool
    property int debounce: 300

    // "loading" | "ready" | "missing" | "corrupt" | "failed"
    readonly property string loadStatus: _status
    readonly property bool writable: _status === "ready" || _status === "missing"
                                     || (_status === "corrupt" && _backupDone)

    property string _status: "loading"
    property string _resolvedPath: ""
    property bool _backupDone: false
    property string _pending: ""
    property string _pendingPath: ""
    property bool _dirty: false
    property bool _refusalReported: false
    property int _retries: 0

    atomicWrites: true
    printErrors: false

    // ── Writing ───────────────────────────────────────────────────────────────
    function saveJson(value)    { store.save(JSON.stringify(value, null, 2)) }
    function saveJsonNow(value) { store.saveNow(JSON.stringify(value, null, 2)) }

    function save(text) {
        if (!store._queue(text)) return
        _timer.restart()
    }

    function saveNow(text) {
        if (!store._queue(text)) return
        store.flush()
    }

    function _queue(text) {
        if (store._status === "failed") {
            if (!store._refusalReported) {
                store._refusalReported = true
                store.reportError("save", "not saved because the file could not be loaded")
            }
            return false
        }
        store._pending = text
        store._pendingPath = store.path
        store._dirty = true
        return true
    }

    // Writes the pending text now if the store is writable; otherwise it
    // stays pending until the load (or the corrupt-file backup) resolves.
    function flush() {
        _timer.stop()
        if (!store._dirty || store.path === "" || !store.writable) return
        store._dirty = false
        store.setText(store._pending)
    }

    function reportError(operation, detail) {
        store._report(operation, store.path, String(detail))
    }

    function _report(operation, path, message) {
        console.warn("[JsonStore] failed to " + operation + " " + path + ": " + message)
        store.errorReported(operation, path, message)
    }

    // ── Loading ───────────────────────────────────────────────────────────────
    function _copy(v) { return v === undefined ? undefined : JSON.parse(JSON.stringify(v)) }

    function _onLoaded() {
        if (store._resolvedPath === store.path) return    // own writes, repeated loads
        store._resolvedPath = store.path
        var raw = store.text()
        if (raw.trim() === "") { store._resolve("missing", store._copy(store.fallback)); return }
        var data
        try {
            data = JSON.parse(raw)
            if (store.validate && !store.validate(data)) throw new Error("unexpected content")
        } catch (e) {
            store._backup(raw, String(e))
            store._resolve("corrupt", store._copy(store.fallback))
            return
        }
        store._resolve("ready", data)
    }

    function _onLoadFailed(error) {
        if (store._resolvedPath === store.path) return
        store._resolvedPath = store.path
        if (error === FileViewError.FileNotFound) {
            store._resolve("missing", store._copy(store.fallback))
            return
        }
        store.reportError("load", FileViewError.toString(error) + "; changes will not be saved")
        store._resolve("failed", store._copy(store.fallback))
    }

    function _resolve(status, data) {
        store._status = status
        store.ready(data)
        store.flush()
    }

    // Keeps the unusable original next to the store before anything can
    // overwrite it.
    function _backup(raw, reason) {
        store._backupDone = false
        _backupFile.reason = reason
        _backupFile.path = store.path + ".corrupt-" + Qt.formatDateTime(new Date(), "yyyyMMdd-hhmmss")
        _backupFile.setText(raw)
    }

    property FileView _backupFile: FileView {
        property string reason: ""
        preload: false
        atomicWrites: true
        printErrors: false
        onSaved: {
            store._backupDone = true
            store.reportError("parse", reason + "; the original was kept as " + path)
            store.flush()
        }
        onSaveFailed: function(error) {
            store._status = "failed"
            store.reportError("parse", reason + "; backing it up to " + path + " failed ("
                              + FileViewError.toString(error) + "), changes will not be saved")
        }
    }

    property var _selfConnections: Connections {
        target: store
        function onLoaded()            { store._onLoaded() }
        function onLoadFailed(error)   { store._onLoadFailed(error) }
        function onSaved()             { store._retries = 0 }
        function onSaveFailed(error) {
            var detail = FileViewError.toString(error)
            if (store._retries < 1) {
                // Retry once with the newest pending text (or this one).
                store._retries++
                if (!store._dirty) store._dirty = true
                _retryTimer.restart()
                console.warn("[JsonStore] write to " + store.path + " failed (" + detail + "), retrying")
                return
            }
            store._retries = 0
            store.reportError("save", detail)
        }
        // A new path is a new file: drop a write meant for the old one and
        // load again before writing.
        function onPathChanged() {
            if (store._dirty && store._pendingPath !== "" && store._pendingPath !== store.path) {
                store._dirty = false
                _timer.stop()
                store._report("save", store._pendingPath, "the file path changed before a pending write; the write was dropped")
            }
            store._status = "loading"
            store._resolvedPath = ""
            store._backupDone = false
            store._refusalReported = false
        }
    }

    property Timer _timer: Timer {
        interval: store.debounce
        onTriggered: store.flush()
    }

    property Timer _retryTimer: Timer {
        interval: 2000
        onTriggered: store.flush()
    }

    Component.onDestruction: {
        if (!store._dirty || !store.writable || store.path === "") return
        store.blockWrites = true    // async writes may not finish during teardown
        store.flush()
    }
}
