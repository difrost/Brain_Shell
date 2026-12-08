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
import Quickshell.Io
import Quickshell

// Backlight brightness. Reads sysfs in-process (no process per poll); sysfs
// attributes do not emit inotify events, so the value is re-read once per
// second. Writes still go through brightnessctl (no root needed). Machines
// without a backlight never poll.
QtObject {
    id: root

    property int  brightness: 0
    property bool available: false
    signal externalBrightnessChanged(int val)

    property string _device: ""           // e.g. "intel_backlight"
    property int    _max: 0
    property int    _lastWritten: -1      // percent we set ourselves

    function setBrightness(v) {
        if (v < 1) v = 1
        root._lastWritten = v
        root.brightness = v
        brightWrite.command = ["brightnessctl", "set", v + "%"]
        brightWrite.running = true
    }

    // ── Device discovery (once) ───────────────────────────────────────────────
    property var _detectProc: Process {
        command: ["sh", "-c", "ls /sys/class/backlight 2>/dev/null | head -n 1"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var dev = text.trim()
                if (dev === "") return
                root._device = dev
                root.available = true
            }
        }
    }

    property var _maxFile: FileView {
        path: root._device !== "" ? "/sys/class/backlight/" + root._device + "/max_brightness" : ""
        onLoaded: root._max = parseInt(text().trim()) || 0
    }

    property var _curFile: FileView {
        path: root._device !== "" ? "/sys/class/backlight/" + root._device + "/brightness" : ""
        onLoaded: {
            if (root._max <= 0) return
            var raw = parseInt(text().trim())
            if (isNaN(raw)) return
            var pct = Math.round(raw * 100 / root._max)
            if (pct === root.brightness) return
            // Rounding after our own write must not count as an external change.
            var ours = root._lastWritten >= 0 && Math.abs(pct - root._lastWritten) <= 1
            root.brightness = pct
            if (!ours) root.externalBrightnessChanged(pct)
            else root._lastWritten = -1
        }
    }

    property var brightWrite: Process {
        command: []
        running: false
        onRunningChanged: if (!running) root._curFile.reload()
    }

    property var pollTimer: Timer {
        interval: 1000
        repeat: true
        running: root.available
        onTriggered: if (!root.brightWrite.running) root._curFile.reload()
    }
}
