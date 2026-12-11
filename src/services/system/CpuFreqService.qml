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

import QtQuick
import Quickshell.Io

// Kernel CPU governor and average current frequency, polled while `active`.
//
// Exposes:
//   string activeProfile — "performance" | "powersave" (dominant governor)
//   string curFreqStr    — average frequency e.g. "2.40 GHz"

QtObject {
    id: root

    property string activeProfile: "powersave"
    property string curFreqStr:    "— GHz"

    // ── Governor reader (all cores) ───────────────────────────────────────────
    // Picks dominant governor, then maps it to "performance" or "powersave".
    property var _govProc: Process {
        command: ["sh", "-c", "cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n").filter(function(l) { return l !== "" })
                if (lines.length === 0) return

                var counts = {}
                for (var i = 0; i < lines.length; i++) {
                    var g = lines[i].trim()
                    counts[g] = (counts[g] || 0) + 1
                }

                var dominant = lines[0].trim()
                var max = 0
                var keys = Object.keys(counts)
                for (var j = 0; j < keys.length; j++) {
                    if (counts[keys[j]] > max) {
                        max = counts[keys[j]]
                        dominant = keys[j]
                    }
                }

                root.activeProfile = (dominant === "performance") ? "performance" : "powersave"
            }
        }
    }

    // ── Current frequency reader (all cores) ─────────────────────────────────
    // scaling_cur_freq is in kHz. Average across all cores → format as GHz.
    property var _freqProc: Process {
        command: ["sh", "-c", "cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n").filter(function(l) { return l !== "" })
                if (lines.length === 0) return

                var sum = 0
                for (var i = 0; i < lines.length; i++)
                    sum += parseFloat(lines[i].trim())

                var avgGhz = (sum / lines.length) / 1e6
                root.curFreqStr = avgGhz.toFixed(2) + " GHz"
            }
        }
    }

    // ── Poll timer ────────────────────────────────────────────────────────────
    property bool active: true
    property var _pollTimer: Timer {
        interval: 2000
        running:  root.active
        repeat:   true
        onTriggered: root._poll()
    }

    function _poll() {
        _govProc.running  = false
        _govProc.running  = true
        _freqProc.running = false
        _freqProc.running = true
    }

    Component.onCompleted: _poll()
}
