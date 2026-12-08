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
import Quickshell.Networking
import "../state"

// Network status for the bar and popups.
// - Wi-Fi (radio, SSID, signal): Quickshell.Networking, event-driven.
// - Ethernet + NetworkManager connectivity: one nmcli call every 3 s
//   (not exposed by the 0.3 Networking module).
// Bluetooth lives in BluetoothService.
QtObject {
    id: root

    // ── Wi-Fi ─────────────────────────────────────────────────────────────────
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property var  wifiDevice: {
        var devs = Networking.devices.values
        for (var i = 0; i < devs.length; i++)
            if (devs[i].type === DeviceType.Wifi) return devs[i]
        return null
    }
    readonly property var activeWifi: {
        if (!wifiDevice) return null
        var ns = wifiDevice.networks.values
        for (var i = 0; i < ns.length; i++) if (ns[i].connected) return ns[i]
        return null
    }
    readonly property string ssid: activeWifi ? activeWifi.name : ""
    // 0-100, 0 when not connected over Wi-Fi.
    readonly property int signal: activeWifi ? Math.round(activeWifi.signalStrength * 100) : 0

    function setWifiEnabled(on) { Networking.wifiEnabled = on }

    property var _wifiMirror: Binding {
        target: ShellState; property: "wifiOn"; value: root.wifiEnabled && !ShellState.hotspot
    }

    // ── Ethernet / connectivity ───────────────────────────────────────────────
    property bool   ethernet: false
    property string ethernetName: ""
    property string connectivity: ""

    property var masterPoll: Process {
        command: ["bash", "-c",
            "eth=$(nmcli -t -f TYPE,STATE,CONNECTION dev 2>/dev/null | grep -i 'ethernet:connected' | head -1 | cut -d: -f3-); " +
            "conn=$(nmcli -t -f CONNECTIVITY general 2>/dev/null | head -1); " +
            "echo \"${eth}|${conn}\""]
        running: false
        stdout: SplitParser {
            onRead: function(l) {
                var p = l.trim().split("|")
                if (p.length < 2) return
                root.ethernetName = p[0]
                root.ethernet = (p[0] !== "")
                if (p[1] !== "") root.connectivity = p[1].toLowerCase()
            }
        }
    }

    property var pollTimer: Timer {
        interval: 3000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.masterPoll.running = true
    }
}
