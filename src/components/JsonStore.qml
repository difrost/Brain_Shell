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

// Persistent text/JSON file with atomic, debounced writes.
//
//   JsonStore {
//       path: ShellState.userDataDir + "/tasks.json"
//       onLoaded: root._parse(text())
//       onLoadFailed: (err) => root._parse("")   // e.g. FileNotFound
//   }
//   store.save(JSON.stringify(obj))   // debounced
//   store.saveNow(text)               // immediate
//
// Writes go through FileView.setText() with atomicWrites (temp file +
// rename), so a crash or restart mid-write never leaves a truncated file;
// parent directories are created as needed. Pending writes are flushed when
// the store is destroyed (shell reload/quit).
FileView {
    id: store

    signal errorReported(string operation, string path, string details)
    
    property int debounce: 300
    property string _pending: ""
    property bool _dirty: false

    atomicWrites: true
    printErrors: false

    function save(text) {
        store._pending = text
        store._dirty = true
        _timer.restart()
    }

    function saveNow(text) {
        store._pending = text
        store._dirty = true
        store.flush()
    }

    function flush() {
        _timer.stop()
        if (!store._dirty || store.path === "") return
        store._dirty = false
        store.setText(store._pending)
    }

    function reportError(operation, detail) {
        var message = String(detail)
        console.warn("[JsonStore] failed to " + operation + " " + store.path + ": " + message)
        store.errorReported(operation, store.path, message)
    }

    property var _errorConnections: Connections {
        target: store
        function onLoadFailed(error) {
            store.reportError("load", FileViewError.toString(error))
        }
        function onSaveFailed(error) {
            store.reportError("save", FileViewError.toString(error))
        }
    }

    property Timer _timer: Timer {
        interval: store.debounce
        onTriggered: store.flush()
    }

    Component.onDestruction: store.flush()
}
