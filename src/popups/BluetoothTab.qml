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

import QtQuick
import Quickshell.Io
import "../"
import "../components"
import "network"

Item {
    id: root

    property real localScale: 1.0
    property var    _allDevices:  []      // [{ mac, name, paired, connected, iconType }]
    readonly property bool _scanning:  BluetoothService.discovering
    readonly property bool _btPowered: BluetoothService.powered
    property string _actionMac:   ""
    property bool   _actionWant:  false   // connected state the pending action aims for
    property string _removeMac:   ""
    property string _removingMac: ""
    property string _pairingMac:  ""

    readonly property var _paired: {
        var r = []
        for (var i = 0; i < _allDevices.length; i++)
            if (_allDevices[i].paired) r.push(_allDevices[i])
        return r
    }
    readonly property var _available: {
        var r = []
        for (var i = 0; i < _allDevices.length; i++)
            if (!_allDevices[i].paired) r.push(_allDevices[i])
        return r
    }

    function _iconFromName(name) {
        var n = name.toLowerCase()
        if (n.match(/head(phone|set)|earphone|earpad|airpod|buds|wf-|wh-|ep-|tws/)) return "headphone"
        if (n.match(/speaker|soundbar|boom|jbl|bose|harman|charge|flip|pulse/))      return "speaker"
        if (n.match(/keyboard|kbd/))                                                   return "keyboard"
        if (n.match(/mouse|trackpad|trackball|mx master|mx anywhere/))                return "mouse"
        if (n.match(/phone|iphone|android|galaxy|pixel|oneplus|xperia|redmi/))        return "phone"
        if (n.match(/macbook|laptop|thinkpad|xps|zenbook|surface/))                   return "laptop"
        if (n.match(/watch|band|garmin|fitbit|amazfit|mi band|polar/))                return "watch"
        if (n.match(/controller|gamepad|dualshock|dualsense|xbox|joycon|steam/))      return "gamepad"
        if (n.match(/tv |television|bravia|smart-tv/))                                 return "tv"
        return "default"
    }

    Connections {
        target: SurfaceState
        function onActiveContentChanged() {
            if ((SurfaceState.activeContent === "network") && root.visible) {
                root._pairingMac  = ""
                root._removeMac   = ""
                root._removingMac = ""
                root._actionMac   = ""
                root._loadDevices()
            } else if (root._scanning && SurfaceState.activeContent !== "network") {
                BluetoothService.setDiscovering(false)
            }
        }
    }

    // Snapshot of BluetoothService.devices as plain values for the view. Not
    // refreshed while a PIN is being entered so the row is not recreated.
    function _loadDevices() {
        if (root._pairingMac !== "") return
        var ds = BluetoothService.devices, devs = []
        for (var i = 0; i < ds.length; i++) {
            var d = ds[i]
            var name = BluetoothService.displayName(d)
            devs.push({ mac: d.address, name: name, paired: d.paired, connected: d.connected,
                        iconType: root._iconFromName(name) })
            if (root._actionMac !== "" && d.address === root._actionMac && d.connected === root._actionWant)
                root._actionMac = ""
        }
        if (root._removingMac !== "" && !BluetoothService.find(root._removingMac)) root._removingMac = ""
        root._allDevices = devs
    }

    readonly property var _deviceSource: BluetoothService.devices
    on_DeviceSourceChanged: refreshDebounce.restart()
    on_BtPoweredChanged: refreshDebounce.restart()
    Timer { id: refreshDebounce; interval: 250; onTriggered: root._loadDevices() }
    // Connection state changes inside existing devices (in-process, no polling of bluetoothctl).
    Timer { interval: 1500; repeat: true; running: root.visible && root._btPowered; onTriggered: root._loadDevices() }
    // Pending connect/disconnect/remove give up after a while.
    Timer { id: actionTimeout; interval: 20000; onTriggered: { root._actionMac = ""; root._removingMac = ""; root._loadDevices() } }
    // Discovery started from this tab stops after 10 s (like the old scan).
    Timer { id: scanTimeout; interval: 10000; onTriggered: BluetoothService.setDiscovering(false) }

    // PIN pairing (bluetoothctl script, see _pair()).
    Process {
        id: actionProc
        command: []
        running: false
        onRunningChanged: if (!running) { root._actionMac = ""; root._loadDevices() }
    }

    Process { id: bluemanProc; command: ["blueman-manager"]; running: false }

    function _setPower(on) {
        if (!on) BluetoothService.setDiscovering(false)
        BluetoothService.setPowered(on)
    }

    function _startScan() {
        if (!root._btPowered) return
        if (root._scanning) { BluetoothService.setDiscovering(false); scanTimeout.stop(); return }
        BluetoothService.setDiscovering(true)
        scanTimeout.restart()
    }

    // MAC addresses come from BlueZ; validate before use.
    function _validMac(mac) { return /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(mac) }

    function _connect(mac) {
        var d = root._validMac(mac) ? BluetoothService.find(mac) : null
        if (!d) return
        root._actionMac = mac; root._actionWant = true
        root._pairingMac = ""
        actionTimeout.restart()
        d.connect()
    }

    function _disconnect(mac) {
        var d = root._validMac(mac) ? BluetoothService.find(mac) : null
        if (!d) return
        root._actionMac = mac; root._actionWant = false
        actionTimeout.restart()
        d.disconnect()
    }

    // Pairing is scripted through interactive bluetoothctl (Quickshell 0.3 has
    // no pairing agent). $1 = MAC, $2 = PIN/passkey or "yes" to confirm. The
    // PIN is restricted to alphanumerics so it cannot inject extra
    // bluetoothctl commands (e.g. via a newline).
    function _pair(mac, pin) {
        if (!root._validMac(mac)) return
        if (pin !== "" && !/^[A-Za-z0-9]{1,16}$/.test(pin)) return
        root._actionMac = mac; root._pairingMac = ""
        actionProc.command = ["bash", "-c",
            "(echo 'default-agent'; echo \"trust $1\"; echo \"pair $1\"; sleep 1; echo \"$2\"; sleep 4) | timeout 12 bluetoothctl 2>/dev/null",
            "_", mac, pin !== "" ? pin : "yes"]
        actionProc.running = false; actionProc.running = true
    }

    function _remove(mac) {
        var d = root._validMac(mac) ? BluetoothService.find(mac) : null
        root._removeMac = ""
        if (!d) return
        root._removingMac = mac
        actionTimeout.restart()
        d.forget()
    }

    Component.onCompleted: _loadDevices()

    // ── Main layout ───────────────────────────────────────────────────────────
    Column {
        anchors.fill: parent; spacing: 0

        // Header
        Item {
            width: parent.width; height: Math.round(40 * localScale)

            Text {
                anchors { left: parent.left; leftMargin: Math.round(2 * localScale); verticalCenter: parent.verticalCenter }
                text: "Bluetooth"; font.pixelSize: Math.round(15 * localScale); font.weight: Font.Bold; color: Theme.text
            }

            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Math.round(8 * localScale)

                // Power toggle
                Rectangle {
                    width: Math.round(32 * localScale); height: Math.round(32 * localScale); radius: Math.round(8 * localScale)
                    color: pwrH.hovered
                        ? (root._btPowered ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.18) : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.18))
                        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                    border.color: root._btPowered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10) : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.30)
                    border.width: Math.max(1, Math.round(1 * localScale))
                    Behavior on color        { ColorAnimation { duration: Anim.color } }
                    Behavior on border.color { ColorAnimation { duration: Anim.color } }
                    Text {
                        anchors.centerIn: parent
                        text: "⏻"
                        font.pixelSize: Math.round(14 * localScale)
                        color: root._btPowered ? (pwrH.hovered ? Theme.error : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.32)) : Theme.active
                        Behavior on color { ColorAnimation { duration: Anim.color } }
                    }
                    HoverHandler { id: pwrH; cursorShape: Qt.PointingHandCursor }
                    MouseArea { anchors.fill: parent; onClicked: root._setPower(!root._btPowered) }
                }

                // Settings — blueman-manager
                Rectangle {
                    width: Math.round(32 * localScale); height: Math.round(32 * localScale); radius: Math.round(8 * localScale)
                    color: settH.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.03)
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10)
                    border.width: Math.max(1, Math.round(1 * localScale))
                    Behavior on color { ColorAnimation { duration: Anim.fast } }
                    Text {
                        anchors.centerIn: parent
                        text: "󰒓"
                        font.pixelSize: Math.round(14 * localScale)
                        color: settH.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.75) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.30)
                        Behavior on color { ColorAnimation { duration: Anim.fast } }
                    }
                    HoverHandler { id: settH; cursorShape: Qt.PointingHandCursor }
                    MouseArea { anchors.fill: parent; onClicked: { bluemanProc.running = false; bluemanProc.running = true } }
                }

                // Scan / Stop pill — disabled when adapter is off
                Rectangle {
                    width: scanRow.implicitWidth + Math.round(20 * localScale)
                    height: Math.round(30 * localScale)
                    radius: Math.round(15 * localScale)
                    opacity: root._btPowered ? 1.0 : 0.35
                    Behavior on opacity { NumberAnimation { duration: Anim.normal } }
                    color: root._scanning
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.18)
                        : scanH.hovered && root._btPowered
                            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.12)
                            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                    border.color: root._scanning
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.48)
                        : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.28)
                    border.width: Math.max(1, Math.round(1 * localScale))
                    Behavior on color { ColorAnimation { duration: Anim.color } }
                    Row {
                        id: scanRow
                        anchors.centerIn: parent
                        spacing: Math.round(7 * localScale)
                        Rectangle {
                            width: Math.round(7 * localScale)
                            height: Math.round(7 * localScale)
                            radius: Math.round(4 * localScale)
                            anchors.verticalCenter: parent.verticalCenter
                            color: root._scanning ? Theme.active : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55)
                            Behavior on color { ColorAnimation { duration: Anim.color } }
                            SequentialAnimation on opacity { 
                                running: root._scanning
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.15; duration: Anim.slower }
                                NumberAnimation { to: 1.0; duration: Anim.slower }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root._scanning ? "Stop" : "Scan"
                            font.pixelSize: Math.round(12 * localScale)
                            font.weight: Font.Medium
                            color: root._scanning ? Theme.active : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.6)
                            Behavior on color { ColorAnimation { duration: Anim.color } }
                        }
                    }
                    HoverHandler { id: scanH; cursorShape: root._btPowered ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    MouseArea { anchors.fill: parent; onClicked: if (root._btPowered) root._startScan() }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) }
        Item      { width: parent.width; height: Math.round(8 * localScale) }

        // Scan animation strip
        Item {
            width: parent.width; height: root._scanning ? Math.round(90 * localScale) : 0; clip: true
            Behavior on height { NumberAnimation { duration: Anim.mediumSlow; easing.type: Anim.outCubic; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            ScanRings {
                anchors.centerIn: parent
                width: Math.round(52 * localScale)
                height: Math.round(52 * localScale)
                centerGlyph: "󰂯"
                glyphSize: Math.round(14 * localScale)
                running: root._scanning
                localScale: root.localScale
            }
            Text {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Math.round(6 * localScale) }
                text: "Scanning for devices…"; font.pixelSize: Math.round(10 * localScale); color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.50)
            }
        }

        Flickable {
            width: parent.width
            height: parent.height - Math.round(49 * localScale) - (root._scanning ? Math.round(90 * localScale) : 0)
            contentWidth: width; contentHeight: devCol.height
            clip: true; boundsBehavior: Flickable.StopAtBounds
            Behavior on height { NumberAnimation { duration: Anim.mediumSlow; easing.type: Anim.outCubic; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }

            Column {
                id: devCol
                width: parent.width
                height: implicitHeight
                spacing: Math.round(4 * localScale)

                Item {
                    width: parent.width
                    height: visible ? pLbl.implicitHeight + Math.round(4 * localScale) : 0
                    visible: root._paired.length > 0
                    Text {
                        id: pLbl
                        text: "PAIRED"
                        font.pixelSize: Math.round(9 * localScale)
                        font.weight: Font.Bold
                        font.letterSpacing: 1.2
                        color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.5)
                    }
                }

                Repeater {
                    model: root._paired
                    delegate: BluetoothDeviceRow {
                        required property var modelData
                        width: devCol.width - Math.round(2 * localScale)
                        x: Math.round(1 * localScale)
                        device: modelData
                        isPaired: true
                        localScale: root.localScale
                        inAction: root._actionMac === modelData.mac
                        inRemove: root._removingMac === modelData.mac
                        isPairingOpen: root._pairingMac === modelData.mac
                        isRemovePending: root._removeMac === modelData.mac

                        onConnectClicked: function(mac) { root._connect(mac) }
                        onDisconnectClicked: function(mac) { root._disconnect(mac) }
                        onToggleRemove: function(mac) {
                            root._pairingMac = ""
                            root._removeMac = (root._removeMac === mac) ? "" : mac
                        }
                        onCancelRemove: root._removeMac = ""
                        onConfirmRemove: function(mac) { root._remove(mac) }
                        onTogglePairing: function(mac) {
                            root._removeMac = ""
                            root._pairingMac = (root._pairingMac === mac) ? "" : mac
                        }
                        onCancelPairing: root._pairingMac = ""
                        onConfirmPair: function(mac, pin) { root._pair(mac, pin) }
                    }
                }

                Item {
                    width: parent.width
                    height: Math.round(10 * localScale)
                    visible: root._paired.length > 0 && root._available.length > 0
                }

                Item {
                    width: parent.width
                    height: visible ? aLbl.implicitHeight + Math.round(4 * localScale) : 0
                    visible: root._available.length > 0
                    Text {
                        id: aLbl
                        text: root._scanning ? "DISCOVERED" : "AVAILABLE"
                        font.pixelSize: Math.round(9 * localScale)
                        font.weight: Font.Bold
                        font.letterSpacing: 1.2
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                    }
                }

                Repeater {
                    model: root._available
                    delegate: BluetoothDeviceRow {
                        required property var modelData
                        width: devCol.width - Math.round(2 * localScale)
                        x: Math.round(1 * localScale)
                        device: modelData
                        isPaired: false
                        localScale: root.localScale
                        inAction: root._actionMac === modelData.mac
                        inRemove: root._removingMac === modelData.mac
                        isPairingOpen: root._pairingMac === modelData.mac
                        isRemovePending: root._removeMac === modelData.mac

                        onConnectClicked: function(mac) { root._connect(mac) }
                        onDisconnectClicked: function(mac) { root._disconnect(mac) }
                        onToggleRemove: function(mac) {
                            root._pairingMac = ""
                            root._removeMac = (root._removeMac === mac) ? "" : mac
                        }
                        onCancelRemove: root._removeMac = ""
                        onConfirmRemove: function(mac) { root._remove(mac) }
                        onTogglePairing: function(mac) {
                            root._removeMac = ""
                            root._pairingMac = (root._pairingMac === mac) ? "" : mac
                        }
                        onCancelPairing: root._pairingMac = ""
                        onConfirmPair: function(mac, pin) { root._pair(mac, pin) }
                    }
                }

                // Empty state
                Item {
                    width: parent.width; height: Math.round(120 * localScale)
                    visible: !root._scanning && root._allDevices.length === 0 && root._btPowered
                    Column {
                        anchors.centerIn: parent; spacing: Math.round(10 * localScale)
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰂯"; font.pixelSize: Math.round(32 * localScale); color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "No devices found"; font.pixelSize: Math.round(12 * localScale); color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.2) }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Tap Scan to discover nearby devices"; font.pixelSize: Math.round(10 * localScale); color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14) }
                    }
                }

                Item { width: parent.width; height: Math.round(8 * localScale) }
            }
        }
    }

    // ── Bluetooth off overlay ─────────────────────────────────────────────────
    Item {
        anchors { fill: parent; topMargin: Math.round(49 * localScale) }
        visible: !root._btPowered
        z: 2

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.95)
        }

        Column {
            anchors.centerIn: parent
            spacing: Math.round(16 * localScale)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "󰂲"
                font.pixelSize: Math.round(42 * localScale)
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Bluetooth is off"
                font.pixelSize: Math.round(14 * localScale)
                font.weight: Font.Medium
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.30)
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: enableRow.implicitWidth + Math.round(24 * localScale)
                height: Math.round(34 * localScale)
                radius: Math.round(17 * localScale)
                color: enableH.hovered
                    ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.22)
                    : Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.12)
                border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.40)
                border.width: Math.max(1, Math.round(1 * localScale))
                Behavior on color { ColorAnimation { duration: Anim.color } }

                Row {
                    id: enableRow
                    anchors.centerIn: parent
                    spacing: Math.round(8 * localScale)

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰂯"
                        font.pixelSize: Math.round(14 * localScale)
                        color: Theme.active
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Turn On"
                        font.pixelSize: Math.round(12 * localScale)
                        font.weight: Font.Medium
                        color: Theme.active
                    }
                }

                HoverHandler { id: enableH; cursorShape: Qt.PointingHandCursor }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root._setPower(true)
                }
            }
        }
    }
}
