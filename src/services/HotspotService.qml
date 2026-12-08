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
import Quickshell
import Quickshell.Io
import "../"

// Wi-Fi hotspot (nmcli). One instance for the shell; Quick Settings tiles
// read and toggle it.
Item {
    id: hotspotRoot
    visible: false

    property bool   hotspotOn:     false
    property bool   hotspotBusy:   false
    property bool   _hsWifiWasOff: false
    property string hotspotLabel:  ""
    property string _hsSSID:       PrefsService.hotspotSsid
    property string _hsPassword:   PrefsService.hotspotPassword
    property string _hsWifiIface:  "wlan0"

    readonly property bool wifiOn: NetworkService.wifiEnabled

    signal wifiStateChanged(bool on)
    signal requestWifiPoll()

    // Detect WiFi interface name
    Process {
        id: hsIfaceProc
        command: ["bash", "-c",
            "nmcli -g DEVICE,TYPE dev 2>/dev/null | awk -F: '$2==\"wifi\"{print $1; exit}'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var n = text.trim()
                if (n !== "") hotspotRoot._hsWifiIface = n
            }
        }
    }

    // Check if ethernet is connected
    Process {
        id: hsEthernetCheck
        command: ["bash", "-c",
            "nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -c 'ethernet:connected'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var hasEth = parseInt(text.trim()) > 0
                if (!hasEth) {
                    hotspotRoot.hotspotLabel = "Not on ethernet"
                    hotspotRoot.hotspotBusy  = false
                    return
                }
                // Remember whether wifi radio was off so we can restore it on stop
                hotspotRoot._hsWifiWasOff = !hotspotRoot.wifiOn
                hotspotRoot._hsDoStart()
            }
        }
    }

    // Check hotspot status
    Process {
        id: hotspotCheck
        command: ["bash", "-c",
            "nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -c 'wifi:connected'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                hsActiveCheckProc.running = false
                hsActiveCheckProc.running = true
            }
        }
    }

    Process {
        id: hsActiveCheckProc
        command: ["bash", "-c",
            "nmcli -t -f NAME,STATE,DEVICE con show --active 2>/dev/null" +
            " | awk -F: '$1~/[Hh]otspot/{found=1} END{print found+0}'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                hotspotRoot.hotspotOn     = parseInt(text.trim()) > 0
                ShellState.hotspot        = hotspotRoot.hotspotOn
                hotspotRoot.hotspotLabel  = hotspotRoot.hotspotOn ? "Active" : ""
            }
        }
    }

    // Start hotspot
    Process {
        id: hsStartProc
        command: []
        running: false
        onRunningChanged: if (!running) {
            hotspotRoot.hotspotBusy = false
            hsActiveCheckProc.running = false
            hsActiveCheckProc.running = true
        }
        onExited: function(code, status) {
            if (code === 0) {
                hotspotRoot.hotspotOn     = true
                hotspotRoot.hotspotLabel  = "Active"
                ShellState.hotspot        = true
            } else {
                hotspotRoot.hotspotOn     = false
                hotspotRoot.hotspotLabel  = "Failed"
                ShellState.hotspot        = false
                hsLabelResetTimer.restart()
            }
        }
    }

    // Process to turn off wifi radio when restoring state
    Process {
        id: hsWifiOffProc
        command: ["bash", "-c", "nmcli radio wifi off"]
        running: false
    }

    // Stop hotspot. Interface and connection name are positional args ($1, $2).
    readonly property var _stopCmd: ["bash", "-c",
        "nmcli device disconnect \"$1\" 2>/dev/null; nmcli con delete \"$2\" 2>/dev/null; true",
        "_", hotspotRoot._hsWifiIface, Brand.hotspotConnection]

    Process {
        id: hsStopProc
        command: hotspotRoot._stopCmd
        running: false
        onRunningChanged: if (!running) {
            hotspotRoot.hotspotBusy   = false
            hotspotRoot.hotspotOn     = false
            ShellState.hotspot        = false
            if (hotspotRoot._hsWifiWasOff) {
                hotspotRoot.wifiStateChanged(false)
                hsWifiOffProc.running = false
                hsWifiOffProc.running = true
                hotspotRoot._hsWifiWasOff = false
            } else {
                hotspotRoot.requestWifiPoll()
            }
        }
    }

    Timer {
        id: hsLabelResetTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (hotspotRoot.hotspotLabel === "Failed") hotspotRoot.hotspotLabel = ""
        }
    }

    // Ethernet disconnect watcher
    Process {
        id: hsEthernetLiveCheck
        command: ["bash", "-c",
            "nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -c 'ethernet:connected'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!hotspotRoot.hotspotOn || hotspotRoot.hotspotBusy) return
                var hasEth = parseInt(text.trim()) > 0
                if (!hasEth) {
                    hotspotRoot.hotspotLabel = "Ethernet lost"
                    hotspotRoot.hotspotBusy  = true
                    hsStopProc.command = hotspotRoot._stopCmd
                    hsStopProc.running = false
                    hsStopProc.running = true
                    hsLabelResetTimer.restart()
                }
            }
        }
    }

    // Start script: $1 = interface, $2 = connection name, $3 = SSID.
    // The PSK never appears on a command line (other users can read
    // /proc/*/cmdline): the hotspot is created with a generated password, then
    // the real PSK is fed to `nmcli connection edit` on stdin from $HS_PSK
    // (printf is a builtin, so no extra process sees it) and the connection
    // is re-activated.
    readonly property string _startScript:
        "nmcli radio wifi on 2>/dev/null; " +
        "sleep 1; " +
        "nmcli device disconnect \"$1\" 2>/dev/null; " +
        "nmcli con delete \"$2\" 2>/dev/null; " +
        "nmcli device wifi hotspot ifname \"$1\" ssid \"$3\" con-name \"$2\" >/dev/null 2>&1 || exit 1; " +
        "printf 'set wifi-sec.psk %s\\nsave persistent\\nquit\\n' \"$HS_PSK\" | nmcli connection edit \"$2\" >/dev/null 2>&1 || exit 1; " +
        "nmcli connection up \"$2\" >/dev/null 2>&1"

    function _hsDoStart() {
        hsStartProc.environment = { "HS_PSK": hotspotRoot._hsPassword }
        hsStartProc.command = ["bash", "-c", hotspotRoot._startScript, "_",
            hotspotRoot._hsWifiIface, Brand.hotspotConnection, hotspotRoot._hsSSID]
        hsStartProc.running = false
        hsStartProc.running = true
    }

    function toggle() {
        if (hotspotRoot.hotspotBusy) return
        if (hotspotRoot.hotspotOn) {
            hotspotRoot.hotspotBusy  = true
            hotspotRoot.hotspotLabel = ""
            hsStopProc.command = hotspotRoot._stopCmd
            hsStopProc.running = false
            hsStopProc.running = true
        } else {
            hotspotRoot.hotspotBusy  = true
            hotspotRoot.hotspotLabel = ""
            hsEthernetCheck.running = false
            hsEthernetCheck.running = true
        }
    }

    function poll() {
        hsActiveCheckProc.running = false
        hsActiveCheckProc.running = true
    }

    function checkEthernetLive() {
        hsEthernetLiveCheck.running = false
        hsEthernetLiveCheck.running = true
    }

    function init() {
        hotspotCheck.running      = true
        hsIfaceProc.running       = true
        hsActiveCheckProc.running = true
    }

    // Refresh state while the dashboard is open, and watch for ethernet loss
    // while the hotspot runs (it shares the uplink).
    Timer {
        interval: 5000; repeat: true
        running: Popups.dashboardOpen || hotspotRoot.hotspotOn
        onTriggered: {
            hotspotRoot.poll()
            if (hotspotRoot.hotspotOn && !hotspotRoot.hotspotBusy) hotspotRoot.checkEthernetLive()
        }
    }

    Component.onCompleted: init()
}
