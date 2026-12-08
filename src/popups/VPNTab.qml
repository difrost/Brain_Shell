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

// VPNTab — view for WireGuard connections (logic in VpnService).
//
// Rules:
//  • Only one connection active at a time. Requesting a new one disconnects
//    the current first (in the same bash command so there is no gap).
//  • No autoconnect: all WireGuard profiles have connection.autoconnect disabled
//    on first load to prevent boot reconnect.
//  • Kill switch: adds an nftables rule that drops all non-WireGuard traffic
//    while a VPN is active. Removed cleanly on disconnect.
//  • Notifications: notify-send on connect, disconnect, and failure.
//  • ShellState.vpnActive / vpnConnecting / vpnName reflect current status
//    so the bar icon can react.

Item {
    id: root

    property real localScale: 1.0

    // Connections, kill switch and nmcli monitoring live in VpnService.
    readonly property var  _connections: VpnService._connections
    readonly property bool _loading:     VpnService._loading
    readonly property bool _killSwitch:  VpnService._killSwitch
    function _refresh()            { VpnService._refresh() }
    function _connect(name)        { VpnService._connect(name) }
    function _disconnect(name)     { VpnService._disconnect(name) }
    function _toggleKillSwitch()   { VpnService._toggleKillSwitch() }

    // ── Layout ────────────────────────────────────────────────────────────────
    Column {
        anchors.fill: parent; spacing: 0

        // Header
        Item {
            width: parent.width; height: Math.round(40 * localScale)

            Text {
                anchors { left: parent.left; leftMargin: Math.round(2 * localScale); verticalCenter: parent.verticalCenter }
                text: "VPN"; font.pixelSize: Math.round(15 * localScale); font.weight: Font.Bold; color: Theme.text
            }

            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Math.round(8 * localScale)

                // Kill switch toggle
                Rectangle {
                    height: Math.round(28 * localScale); radius: Math.round(14 * localScale)
                    width: ksRow.implicitWidth + Math.round(18 * localScale)
                    color: root._killSwitch
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.18)
                        : ksH.hovered ? Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.08) : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.04)
                    border.color: root._killSwitch
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.40)
                        : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.10)
                    border.width: Math.max(1, Math.round(1 * localScale))
                    Behavior on color        { ColorAnimation { duration: Anim.color} }
                    Behavior on border.color { ColorAnimation { duration: Anim.color} }

                    Row {
                        id: ksRow; anchors.centerIn: parent; spacing: Math.round(6 * localScale)

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰒃"; font.pixelSize: Math.round(13 * localScale)
                            color: root._killSwitch ? Theme.active : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.40)
                            Behavior on color { ColorAnimation { duration: Anim.color} }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Kill Switch"; font.pixelSize: Math.round(11 * localScale); font.weight: Font.Medium
                            color: root._killSwitch ? Theme.active : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.45)
                            Behavior on color { ColorAnimation { duration: Anim.color} }
                        }
                    }

                    HoverHandler { id: ksH; cursorShape: Qt.PointingHandCursor }
                    MouseArea { anchors.fill: parent; onClicked: root._toggleKillSwitch() }
                }

                // Refresh
                Rectangle {
                    width: Math.round(32 * localScale); height: Math.round(32 * localScale); radius: Math.round(8 * localScale)
                    color: rfH.hovered ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.15) : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.05)
                    border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.28)
                    border.width: Math.max(1, Math.round(1 * localScale))
                    Behavior on color { ColorAnimation { duration: Anim.color} }

                    Text {
                        id: rfIcon; anchors.centerIn: parent; text: "󰑐"; font.pixelSize: Math.round(15 * localScale)
                        color: root._loading
                            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.4)
                            : Theme.active
                        Behavior on color { ColorAnimation { duration: Anim.mediumFast} }
                        RotationAnimator {
                            target: rfIcon; from: 0; to: 360; duration: Anim.megaSlow
                            loops: Animation.Infinite; running: root._loading
                            easing.type: Anim.linear
                        }
                    }
                    HoverHandler { id: rfH; cursorShape: Qt.PointingHandCursor }
                    MouseArea { anchors.fill: parent; onClicked: if (!root._loading) root._refresh() }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.07) }
        Item      { width: parent.width; height: Math.round(8 * localScale) }

        // Connection list
        Flickable {
            width: parent.width; height: parent.height - Math.round(49 * localScale)
            contentWidth: width; contentHeight: conCol.height
            clip: true; boundsBehavior: Flickable.StopAtBounds

            Column {
                id: conCol; width: parent.width; height: implicitHeight; spacing: Math.round(6 * localScale)

                // Active section
                Item {
                    width: parent.width; height: visible ? aLbl.implicitHeight + Math.round(4 * localScale) : 0
                    visible: root._connections.some(function(c) { return c.active })
                    Text {
                        id: aLbl; text: "ACTIVE"
                        font.pixelSize: Math.round(9 * localScale); font.weight: Font.Bold; font.letterSpacing: 1.2
                        color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.5)
                    }
                }

                Repeater {
                    model: root._connections.filter(function(c) { return c.active })
                    delegate: VPNRow {
                        required property var modelData
                        width: conCol.width - Math.round(2 * localScale); x: Math.round(1 * localScale); con: modelData
                    }
                }

                Item {
                    width: parent.width; height: Math.round(6 * localScale)
                    visible: root._connections.some(function(c) { return c.active })
                          && root._connections.some(function(c) { return !c.active })
                }

                // Available section
                Item {
                    width: parent.width; height: visible ? iLbl.implicitHeight + Math.round(4 * localScale) : 0
                    visible: root._connections.some(function(c) { return !c.active })
                    Text {
                        id: iLbl; text: "AVAILABLE"
                        font.pixelSize: Math.round(9 * localScale); font.weight: Font.Bold; font.letterSpacing: 1.2
                        color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.25)
                    }
                }

                Repeater {
                    model: root._connections.filter(function(c) { return !c.active })
                    delegate: VPNRow {
                        required property var modelData
                        width: conCol.width - Math.round(2 * localScale); x: Math.round(1 * localScale); con: modelData
                    }
                }

                // Empty state
                Item {
                    width: parent.width; height: Math.round(180 * localScale)
                    visible: !root._loading && root._connections.length === 0
                    Column {
                        anchors.centerIn: parent; spacing: Math.round(12 * localScale)
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰦝"; font.pixelSize: Math.round(36 * localScale); color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.08) }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "No WireGuard connections"; font.pixelSize: Math.round(13 * localScale); color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.2) }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Import a config to get started:"; font.pixelSize: Math.round(10 * localScale); color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.14); horizontalAlignment: Text.AlignHCenter }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: codeText.implicitWidth + Math.round(24 * localScale); height: Math.round(26 * localScale); radius: Math.round(6 * localScale)
                            color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.05); border.color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.10); border.width: Math.max(1, Math.round(1 * localScale))
                            Text {
                                id: codeText; anchors.centerIn: parent
                                text: "nmcli con import type wireguard file <conf>"
                                font.pixelSize: Math.round(9 * localScale); font.family: "JetBrains Mono"
                                color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.5)
                            }
                        }
                    }
                }

                // Loading state
                Item {
                    width: parent.width; height: Math.round(80 * localScale)
                    visible: root._loading && root._connections.length === 0
                    Column {
                        anchors.centerIn: parent; spacing: Math.round(8 * localScale)
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "○"; font.pixelSize: Math.round(20 * localScale); color: Theme.active
                            SequentialAnimation on opacity {
                                running: root._loading && root._connections.length === 0
                                loops:   Animation.Infinite
                                NumberAnimation { to: 0.15; duration: Anim.verySlow}
                                NumberAnimation { to: 1.0;  duration: Anim.verySlow}
                            }
                        }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Loading…"; font.pixelSize: Math.round(11 * localScale); color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.25) }
                    }
                }

                Item { width: parent.width; height: Math.round(8 * localScale) }
            }
        }
    }

    // ── VPN connection row ────────────────────────────────────────────────────
    component VPNRow: Item {
        id: vRow
        required property var con   // { name, active, busy }
        height: Math.round(54 * localScale)

        property bool _wasActive: false
        onConChanged: {
            if (con.active && !_wasActive) pulseAnim.restart()
            _wasActive = con.active
        }

        // Card background
        Rectangle {
            id: card; anchors.fill: parent; radius: Math.round(Theme.cornerRadius * localScale)
            color: vRow.con.active
                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.08)
                : vHov.hovered ? Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.04) : "transparent"
            border.color: vRow.con.active
                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.22)
                : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.07)
            border.width: Math.max(1, Math.round(1 * localScale))
            Behavior on color        { ColorAnimation { duration: Anim.normal} }
            Behavior on border.color { ColorAnimation { duration: Anim.normal} }

            SequentialAnimation {
                id: pulseAnim; running: false
                ColorAnimation { target: card; to: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.30); duration: Anim.mediumFast}
                ColorAnimation { target: card; to: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.08); duration: Anim.verySlow; easing.type: Anim.outCubic; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod}
            }
        }

        Row {
            anchors { left: parent.left; leftMargin: Math.round(12 * localScale); verticalCenter: parent.verticalCenter }
            spacing: Math.round(12 * localScale)

            // Shield glyph
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰦝"; font.pixelSize: Math.round(20 * localScale)
                color: vRow.con.active
                    ? Theme.active
                    : vRow.con.busy
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.5)
                        : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.28)
                Behavior on color { ColorAnimation { duration: Anim.normal} }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter; spacing: Math.round(4 * localScale)

                Text {
                    text: vRow.con.name; font.pixelSize: Math.round(13 * localScale)
                    font.weight: vRow.con.active ? Font.Medium : Font.Normal
                    color: vRow.con.active ? Theme.text : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.65)
                    width: Math.round(160 * localScale); elide: Text.ElideRight
                }
                Text {
                    font.pixelSize: Math.round(10 * localScale)
                    text: vRow.con.busy
                        ? (vRow.con.active ? "Disconnecting…" : "Connecting…")
                        : vRow.con.active ? "Connected" : "Disconnected"
                    color: vRow.con.busy
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.60)
                        : vRow.con.active ? Theme.active : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.32)
                    Behavior on color { ColorAnimation { duration: Anim.normal} }
                }
            }
        }

        // Right: spinner or status dot
        Item {
            anchors { right: parent.right; rightMargin: Math.round(12 * localScale); verticalCenter: parent.verticalCenter }
            width: Math.round(28 * localScale); height: Math.round(28 * localScale)

            Text {
                anchors.centerIn: parent; visible: vRow.con.busy
                text: "○"; font.pixelSize: Math.round(16 * localScale); color: Theme.active
                SequentialAnimation on opacity {
                    running: vRow.con.busy; loops: Animation.Infinite
                    NumberAnimation { to: 0.15; duration: Anim.slower}
                    NumberAnimation { to: 1.0;  duration: Anim.slower}
                }
            }

            Rectangle {
                anchors.centerIn: parent; visible: !vRow.con.busy
                width: Math.round(10 * localScale); height: Math.round(10 * localScale); radius: Math.round(5 * localScale)
                color: vRow.con.active
                    ? Theme.active
                    : vHov.hovered ? Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.35) : Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.18)
                Behavior on color { ColorAnimation { duration: Anim.normal} }
            }
        }

        HoverHandler { id: vHov; cursorShape: Qt.PointingHandCursor }
        MouseArea {
            anchors.fill: parent
            enabled: !vRow.con.busy
            onClicked: vRow.con.active
                ? root._disconnect(vRow.con.name)
                : root._connect(vRow.con.name)
        }
    }
}
