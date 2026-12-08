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
import Quickshell.Networking
import "../"

// Wi-Fi networks and connection handling (Quickshell.Networking over DBus).
// One instance for the whole shell: views request scanning while visible
// (reference-counted) and read plain-value snapshots. SSIDs and PSKs never
// reach a shell or a command line.
QtObject {
    id: root

    property var    networks:      []      // [{ ssid, signal (0-100), secured, inUse }]
    property var    needsPassword: ({})    // ssid -> true
    property string connectingTo:  ""
    property bool   scanning:      false   // short visual pulse after a scan request
    property bool   frozen:        false   // set by a view while a password row is open

    signal passwordRequired(string ssid)
    signal connectSucceeded(string ssid)

    readonly property var current: {
        for (var i = 0; i < networks.length; i++) if (networks[i].inUse) return networks[i]
        return null
    }
    readonly property var available: networks.filter(function(n) { return !n.inUse })

    readonly property bool enabled: NetworkService.wifiEnabled
    readonly property var  device:  NetworkService.wifiDevice

    // ── Scanning (only while at least one view wants it) ──────────────────────
    property int _scanRequests: 0
    function requestScan(on) {
        root._scanRequests = Math.max(0, root._scanRequests + (on ? 1 : -1))
        if (on) root.scan()
    }
    property var _scanBinding: Binding {
        target: root.device
        property: "scannerEnabled"
        value: root._scanRequests > 0 && root.enabled
        when: root.device !== null
    }

    function scan() {
        root.scanning = true
        _scanPulse.restart()
        _debounce.restart()
    }

    // ── Snapshot ──────────────────────────────────────────────────────────────
    function _isSecured(net) {
        return net.security !== WifiSecurityType.Open && net.security !== WifiSecurityType.Owe
    }

    function netFor(ssid) {
        if (!root.device) return null
        var vals = root.device.networks.values, best = null
        for (var i = 0; i < vals.length; i++) {
            var n = vals[i]
            if (n.name !== ssid) continue
            if (n.connected) return n
            if (!best || n.signalStrength > best.signalStrength) best = n
        }
        return best
    }

    function refresh() {
        if (root.frozen) return
        if (!root.device || !root.enabled) { root.networks = []; return }
        var vals = root.device.networks.values, best = {}
        for (var i = 0; i < vals.length; i++) {
            var n = vals[i]
            if (!n.name) continue
            var entry = { ssid: n.name, signal: Math.round(n.signalStrength * 100), secured: root._isSecured(n), inUse: n.connected }
            var cur = best[n.name]
            if (!cur || entry.inUse || (!cur.inUse && entry.signal > cur.signal)) best[n.name] = entry
        }
        root.networks = Object.keys(best).map(function(k) { return best[k] })
                                         .sort(function(a, b) { return b.signal - a.signal })
    }

    readonly property var _source: device ? device.networks.values : []
    on_SourceChanged:  _debounce.restart()
    onEnabledChanged:  _debounce.restart()
    onFrozenChanged:   if (!frozen) _debounce.restart()

    property var _debounce:  Timer { interval: 250; onTriggered: root.refresh() }
    // Signal / connection state change inside existing entries; in-process.
    property var _tick:      Timer { interval: 2000; repeat: true; running: root._scanRequests > 0 && root.enabled; onTriggered: root.refresh() }
    property var _scanPulse: Timer { interval: 3000; onTriggered: root.scanning = false }

    // ── Connection handling ───────────────────────────────────────────────────
    property var _pending: null

    function _finish() {
        root._pending = null
        root.connectingTo = ""
        _timeout.stop()
        _debounce.restart()
    }

    function _setNeedsPassword(ssid, on) {
        var np = Object.assign({}, root.needsPassword)
        if (on) np[ssid] = true
        else delete np[ssid]
        root.needsPassword = np
    }

    property var _pendingConn: Connections {
        target: root._pending
        ignoreUnknownSignals: true
        function onConnectedChanged() {
            if (!root._pending || !root._pending.connected) return
            var ssid = root.connectingTo
            root._setNeedsPassword(ssid, false)
            root._finish()
            root.connectSucceeded(ssid)
        }
        function onConnectionFailed(reason) {
            // NoSecrets covers both "no PSK stored" and "wrong PSK".
            var ssid = root.connectingTo
            root._finish()
            if (reason === ConnectionFailReason.NoSecrets) {
                root._setNeedsPassword(ssid, true)
                root.passwordRequired(ssid)
            }
        }
    }

    // Safety net in case the backend never reports a result.
    property var _timeout: Timer { interval: 45000; onTriggered: root._finish() }

    function _begin(ssid) {
        var n = root.netFor(ssid)
        if (!n) return null
        root.connectingTo = ssid
        root._pending = n
        _timeout.restart()
        return n
    }

    function connect(ssid) {
        var n = root._begin(ssid)
        if (n) n.connect()
    }

    function connectWithPassword(ssid, password) {
        root._setNeedsPassword(ssid, false)
        var n = root._begin(ssid)
        if (n) n.connectWithPsk(password)
    }

    function disconnect() {
        var n = root.current ? root.netFor(root.current.ssid) : null
        if (n) n.disconnect()
        _debounce.restart()
    }

    function forget(ssid) {
        var n = root.netFor(ssid)
        if (n) n.forget()
        root.needsPassword = ({})
        _debounce.restart()
    }

    function resetPrompts() {
        root.needsPassword = ({})
        root.connectingTo = ""
    }

    function setEnabled(on) { NetworkService.setWifiEnabled(on) }
}
