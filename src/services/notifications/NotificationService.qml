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
import Quickshell.Services.Notifications
import "../../"

// ─────────────────────────────────────────────────────────────
// NotificationService — global singleton
// ─────────────────────────────────────────────────────────────

NotificationServer {
    id: root

    bodyMarkupSupported:   true
    bodySupported:         true
    actionsSupported:      true
    keepOnReload:          true
    
    signal notificationAdded(var notification)
    
    property var list: []
    readonly property int count: list.length

    property bool _ready: false
    
    property Timer _startupTimer: Timer {
        interval: 500 
        running: true
        onTriggered: root._ready = true
    }
    
    // Expiry timer template (compiled once instead of per notification).
    property Component _expireTimer: Component {
        Timer { running: true; repeat: false }
    }

    // Upper bound for the history; the oldest notifications are dismissed.
    readonly property int maxNotifications: 200

    onNotification: function(n) {
        n.tracked = true

        if (root.list.includes(n)) return

        // Connect before any early return: notifications received during DND
        // must still leave the list when they are closed or dismissed.
        n.onClosed.connect(function() {
            root.list = root.list.filter(function(x) { return x !== n })
        })

        var next = [n, ...root.list]
        if (next.length > root.maxNotifications) {
            var dropped = next.slice(root.maxNotifications)
            next = next.slice(0, root.maxNotifications)
            for (var i = 0; i < dropped.length; i++) dropped[i].dismiss()
        }
        root.list = next

        if (ShellState.dnd) return

        if (root._ready) {
            root.notificationAdded(n)
        }

        if (n.expireTimeout > 0) {
            var ms = Math.round(n.expireTimeout < 1000 ? n.expireTimeout * 1000 : n.expireTimeout)
            var timer = root._expireTimer.createObject(root, { interval: ms })
            var done = false
            var cleanup = function() {
                if (done) return
                done = true
                timer.stop()
                timer.destroy()
            }
            timer.triggered.connect(function() {
                if (n && n.tracked) n.expire()
                cleanup()
            })
            n.onClosed.connect(cleanup)
        }
    }

    function dismissAll() {
        if (!root.list) return
        const list = [...root.list]
        for (const n of list) n.dismiss()
    }
}
