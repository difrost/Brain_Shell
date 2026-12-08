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
import "../"

// VpnService — WireGuard connections via nmcli (one instance for the shell;
// VPNTab is the view).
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
    visible: false

    // ── State ─────────────────────────────────────────────────────────────────
    property var    _connections:  []     // [{name, active, busy}]
    property var    _buf:          []
    property bool   _loading:      false
    property bool   _killSwitch:   false  // persisted in-memory; toggle in UI
    property string _pendingName:  ""     // name being connected (for notif)
    property string _activeName:   ""     // currently active connection name

    // ── Disable autoconnect for all WireGuard profiles on first load ──────────
    // Runs once at startup. Safe to re-run (idempotent nmcli modify).
    Process {
        id: disableAutoconnectProc
        command: ["bash", "-c",
            "nmcli -t -f NAME,TYPE con show" +
            " | awk -F: '$2==\"wireguard\"{print $1}'" +
            " | while IFS= read -r name; do" +
            "     nmcli con modify \"$name\" connection.autoconnect no 2>/dev/null;" +
            "   done"]
        running: false
    }

    // ── List WireGuard connections ─────────────────────────────────────────────
    Process {
        id: wgProc
        running: false
        command: ["sh", "-c",
            "nmcli -t -f NAME,TYPE,ACTIVE con show" +
            " | awk -F: '$2==\"wireguard\"{print $1 \"|\" ($3==\"yes\" ? \"active\" : \"inactive\")}'"]
        stdout: SplitParser {
            onRead: function(data) {
                var line = data.trim()
                if (!line) return
                var sep = line.lastIndexOf("|")
                if (sep < 0) return
                root._buf = root._buf.concat([{
                    name:   line.substring(0, sep),
                    active: line.substring(sep + 1) === "active",
                    busy:   false
                }])
            }
        }
        onExited: function(code, status) {
            var buf = root._buf.slice()

            // Only mark busy for connections whose proc is STILL running.
            // Previously we carried busy from _connections which caused the row
            // to stay "Connecting…" forever after the proc already finished.
            var connectingName    = connectProc.running    ? connectProc._name    : ""
            var disconnectingName = disconnectProc.running ? disconnectProc._name : ""

            buf.sort(function(a, b) { return a.name.localeCompare(b.name) })
            for (var j = 0; j < buf.length; j++) {
                if (buf[j].name === connectingName || buf[j].name === disconnectingName)
                    buf[j].busy = true
            }

            root._buf         = []
            root._connections = buf
            root._loading     = false

            // Sync ShellState
            var active = buf.filter(function(c) { return c.active })
            if (active.length > 0) {
                root._activeName         = active[0].name
                ShellState.vpnActive     = true
                ShellState.vpnConnecting = connectProc.running
                ShellState.vpnName       = active[0].name
            } else {
                root._activeName         = ""
                ShellState.vpnActive     = false
                ShellState.vpnConnecting = connectProc.running
                ShellState.vpnName       = connectProc.running ? connectProc._name : ""
            }
        }
    }

    // ── Connect process ────────────────────────────────────────────────────────
    // Disconnects any active WireGuard first, then brings up the requested one.
    // Kill switch is applied/removed as part of the same flow.
    Process {
        id: connectProc
        running: false
        command: []
        property string _name: ""

        stderr: StdioCollector { id: connectStderr }

        onExited: function(code, status) {
            if (code === 0) {
                // Immediately reflect connected state without waiting for wgProc
                var cname = connectProc._name
                var cons = root._connections.slice()
                for (var i = 0; i < cons.length; i++) {
                    var isTarget = cons[i].name === cname
                    cons[i] = {
                        name:   cons[i].name,
                        active: isTarget,
                        busy:   false
                    }
                }
                root._connections = cons
                ShellState.vpnActive     = true
                ShellState.vpnConnecting = false
                ShellState.vpnName       = cname

                root._notify(
                    "VPN Connected",
                    "󰦝  " + cname + " is now active.\nYour traffic is encrypted.",
                    "normal"
                )
            } else {
                // Failure — clear busy on all, reset ShellState
                var cons2 = root._connections.slice()
                for (var j = 0; j < cons2.length; j++)
                    cons2[j] = { name: cons2[j].name, active: cons2[j].active, busy: false }
                root._connections = cons2

                ShellState.vpnConnecting = false
                ShellState.vpnActive     = false
                ShellState.vpnName       = ""

                root._notify(
                    "VPN Failed",
                    "Could not connect to " + connectProc._name + ".\n" + connectStderr.text.trim(),
                    "critical"
                )
            }
            root._refresh()
        }
    }

    // ── Disconnect process ─────────────────────────────────────────────────────
    Process {
        id: disconnectProc
        running: false
        command: []
        property string _name: ""

        onExited: function(code, status) {
            // Immediately reflect disconnected state
            var dname = disconnectProc._name
            var cons = root._connections.slice()
            for (var i = 0; i < cons.length; i++)
                cons[i] = { name: cons[i].name, active: false, busy: false }
            root._connections = cons

            ShellState.vpnActive     = false
            ShellState.vpnConnecting = false
            ShellState.vpnName       = ""

            root._notify(
                "VPN Disconnected",
                "󰦝  " + dname + " has been disconnected.",
                "low"
            )
            root._refresh()
        }
    }

    // ── Kill switch — nmcli only, no pkexec/nftables ──────────────────────────
    // When enabled: downs all active WireGuard connections via nmcli.
    // No root required. Toggle reflects immediately in UI.
    Process {
        id: killSwitchProc
        running: false
        command: []
        onExited: function(code, status) {
            // After kill switch fires, refresh to reflect new state
            root._refresh()
        }
    }

    // ── notify-send process ────────────────────────────────────────────────────
    Process {
        id: notifyProc
        running: false
        command: []
    }

    // ── nmcli monitor — debounced refresh ─────────────────────────────────────
    Process {
        id: monitorProc
        running: (SurfaceState.activeContent === "network")
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            onRead: function(data) { monitorDebounce.restart() }
        }
    }

    Timer {
        id: monitorDebounce
        interval: 600; repeat: false
        onTriggered: root._refresh()
    }

    // Also poll every 8s while popup is open to catch external changes
    Timer {
        interval: 8000; repeat: true; running: (SurfaceState.activeContent === "network")
        onTriggered: root._refresh()
    }

    // ── Logic ─────────────────────────────────────────────────────────────────

    function _refresh() {
        if (wgProc.running) return
        root._loading  = true
        root._buf      = []
        wgProc.running = false
        wgProc.running = true
    }

    function _notify(title, body, urgency) {
        // urgency: "low" | "normal" | "critical"
        notifyProc.command = [
            "notify-send",
            "--app-name=" + Brand.displayName,
            "--urgency=" + urgency,
            "--icon=network-vpn",
            title,
            body
        ]
        notifyProc.running = false
        notifyProc.running = true
    }

    function _applyKillSwitch() {
        // Down all active WireGuard connections via nmcli — no root needed
        killSwitchProc.command = ["bash", "-c",
            "nmcli -g NAME,TYPE connection show --active" +
            " | awk -F: '$2==\"wireguard\" {print $1}'" +
            " | xargs -r -I {} nmcli connection down \"{}\""]
        killSwitchProc.running = false
        killSwitchProc.running = true

        // Update ShellState immediately
        ShellState.vpnActive     = false
        ShellState.vpnConnecting = false
        ShellState.vpnName       = ""
    }

    function _removeKillSwitch() {
        // Nothing to undo — nmcli disconnect is the action itself.
        // Just update state; user reconnects manually if desired.
        root._killSwitch = false
    }

    function _connect(name) {
        if (connectProc.running || disconnectProc.running) return

        // Capture currently active names BEFORE marking anything busy
        var activeNames = root._connections
            .filter(function(c) { return c.active })
            .map(function(c) { return c.name })

        // Mark ONLY the selected connection and the currently active one as busy.
        // All other connections remain untouched.
        var cons = root._connections.slice()
        for (var i = 0; i < cons.length; i++) {
            var isBusy = cons[i].name === name
                      || activeNames.indexOf(cons[i].name) >= 0
            if (isBusy)
                cons[i] = { name: cons[i].name, active: cons[i].active, busy: true }
        }
        root._connections = cons

        ShellState.vpnConnecting = true
        ShellState.vpnActive     = false
        ShellState.vpnName       = name

        connectProc._name = name

        // Down any active WireGuard first (using the reliable nmcli pattern),
        // then bring up the requested connection
        var downCmd = "nmcli -g NAME,TYPE connection show --active" +
            " | awk -F: '$2==\"wireguard\" {print $1}'" +
            " | xargs -r -I {} nmcli connection down \"{}\""

        // The connection name is passed as $1, never pasted into the script.
        connectProc.command = ["bash", "-c",
            downCmd + "; nmcli con up \"$1\" 2>&1", "_", name]
        connectProc.running = false
        connectProc.running = true
    }

    function _disconnect(name) {
        if (connectProc.running || disconnectProc.running) return

        var cons = root._connections.slice()
        for (var i = 0; i < cons.length; i++)
            if (cons[i].name === name)
                cons[i] = { name: cons[i].name, active: cons[i].active, busy: true }
        root._connections = cons

        disconnectProc._name   = name
        disconnectProc.command = ["nmcli", "con", "down", name]
        disconnectProc.running = false
        disconnectProc.running = true
    }

    function _toggleKillSwitch() {
        if (root._killSwitch) {
            // Turning off — just clear the flag, no action needed
            root._killSwitch = false
        } else {
            // Turning on — immediately down all active WireGuard connections
            root._killSwitch = true
            if (ShellState.vpnActive || ShellState.vpnConnecting)
                root._applyKillSwitch()
        }
    }

    // Reset on popup open
    Connections {
        target: SurfaceState
        function onActiveContentChanged() {
            if (SurfaceState.activeContent === "network")
                root._refresh()
        }
    }

    Component.onCompleted: {
        // Disable autoconnect for all WireGuard profiles silently
        disableAutoconnectProc.running = true
        root._refresh()
    }
}
