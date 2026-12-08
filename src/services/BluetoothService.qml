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
import Quickshell
import Quickshell.Bluetooth
import "../"

// Bluetooth state from Quickshell.Bluetooth (BlueZ over DBus). Replaces the
// bluetoothctl polling that ran in three places (bar, Quick Settings,
// Bluetooth tab). PIN pairing still uses bluetoothctl in BluetoothTab
// because Quickshell 0.3 has no pairing agent.
QtObject {
    id: root

    readonly property var  adapter:     Bluetooth.defaultAdapter
    readonly property bool available:   adapter !== null
    readonly property bool powered:     adapter ? adapter.enabled : false
    readonly property bool discovering: adapter ? adapter.discovering : false
    readonly property var  devices:     adapter ? adapter.devices.values : []

    readonly property var connectedDevices: devices.filter(function(d) { return d.connected })
    readonly property string connectedName:
        connectedDevices.length > 0 ? root.displayName(connectedDevices[0]) : ""

    function displayName(d) { return d.name || d.deviceName || d.address }

    function find(mac) {
        var ds = root.devices
        for (var i = 0; i < ds.length; i++)
            if (String(ds[i].address).toUpperCase() === String(mac).toUpperCase()) return ds[i]
        return null
    }

    function setPowered(on)     { if (root.adapter) root.adapter.enabled = on }
    function setDiscovering(on) { if (root.adapter) root.adapter.discovering = on }

    // Bar / Quick Settings indicators read these ShellState mirrors.
    property var _poweredMirror: Binding {
        target: ShellState; property: "btPowered"; value: root.powered
    }
    property var _connectedMirror: Binding {
        target: ShellState; property: "btConnected"; value: root.connectedDevices.length > 0
    }
}
