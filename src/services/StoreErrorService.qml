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
import Quickshell.Io
import "../"

QtObject {
    id: root

    property var _pendingErrors: []

    property var _notifyProc: Process {
        command: []
        running: false
    }

    // Let the notification server finish startup and batch simultaneous store
    // failures into one notification.
    property Timer _flushTimer: Timer {
        interval: 1200
        repeat: false
        onTriggered: root._flush()
    }

    function report(path, operation, detail) {
        var message = operation + " failed for " + path + ": " + detail
        root._pendingErrors = root._pendingErrors.concat([message])
        if (!root._flushTimer.running) root._flushTimer.start()
    }

    function _flush() {
        if (root._pendingErrors.length === 0) return
        if (root._notifyProc.running) {
            root._flushTimer.start()
            return
        }

        var errors = root._pendingErrors
        root._pendingErrors = []
        root._notifyProc.command = [
            "notify-send",
            "--app-name=" + Brand.displayName,
            "--urgency=critical",
            "--icon=dialog-error",
            errors.length === 1 ? "Shell data error" : "Shell data errors (" + errors.length + ")",
            errors.join("\n")
        ]
        root._notifyProc.running = true
    }
}
