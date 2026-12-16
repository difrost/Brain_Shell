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
import Quickshell
import Quickshell.Io
import "../"

QtObject {
    id: root

    property var  entries: []
    property var  pinned:  []
    property bool loading: false

    readonly property string _settingsPath:
        ShellState.userDataDir + "/clipboard_settings.json"
    readonly property int maxRetentionDays: 36500
    readonly property int lastFiniteRetentionDays: _lastFiniteRetentionDays
    property int retentionDays: 0
    property int _lastFiniteRetentionDays: 30
    property bool retentionReady: false

    // cliphist wipe -older-than requires cliphist >= 0.8.0; older versions
    // ignore unknown wipe arguments and erase the whole history, so finite
    // retention stays clamped to "Until Clear" until the version check
    // proves support.
    property bool _olderThanSupported: false
    property bool _versionChecked: false

    // cliphist -max-items caps the stored history; enforced by `cliphist
    // store` on every copy, so it is applied through the cliphist config
    // file (~/.config/cliphist/config, "max-items <n>" per line).
    readonly property int minMaxItems: 10
    readonly property int maxMaxItems: 500
    property int maxItems: 50

    readonly property string _cliphistConfigDir:
        (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
        + "/cliphist"
    readonly property string _cliphistConfigPath: _cliphistConfigDir + "/config"
    property bool _cliphistConfigReady: false
    property string _cliphistConfigText: ""

    property var _settingsStore: DataStore {
        path: root._settingsPath
        fallback: ({})
        validate: function(d) { return d !== null && typeof d === "object" && !Array.isArray(d) }
        onReady: function(data) { root._applySettings(data) }
    }

    function _applySettings(data) {
        if (typeof data.lastFiniteRetentionDays === "number"
                && Number.isInteger(data.lastFiniteRetentionDays)
                && data.lastFiniteRetentionDays >= 1
                && data.lastFiniteRetentionDays <= root.maxRetentionDays) {
            root._lastFiniteRetentionDays = data.lastFiniteRetentionDays
        }
        if (typeof data.retentionDays === "number"
                && Number.isInteger(data.retentionDays)
                && data.retentionDays >= 0
                && data.retentionDays <= root.maxRetentionDays) {
            root.retentionDays = data.retentionDays
        }
        if (typeof data.maxItems === "number"
                && Number.isInteger(data.maxItems)
                && data.maxItems >= root.minMaxItems
                && data.maxItems <= root.maxMaxItems) {
            root.maxItems = data.maxItems
        }
        if (root.retentionDays > 0)
            root._lastFiniteRetentionDays = root.retentionDays

        root.retentionReady = true
        root._kickRetention()
        root._syncCliphistMaxItems()
    }

    function setRetentionDays(value) {
        var parsed = Number(value)
        if (isNaN(parsed) || !isFinite(parsed)) return
        var days = Math.max(0, Math.min(root.maxRetentionDays, Math.round(parsed)))
        if (days > 0) root._lastFiniteRetentionDays = days
        if (days === root.retentionDays && root.retentionReady) return

        root.retentionDays = days
        if (!root.retentionReady) return

        root._persistSettings()
        root._kickRetention()
    }

    function setMaxItems(value) {
        var parsed = Number(value)
        if (isNaN(parsed) || !isFinite(parsed)) return
        var n = Math.max(root.minMaxItems, Math.min(root.maxMaxItems, Math.round(parsed)))
        if (n === root.maxItems) return

        root.maxItems = n
        if (root.retentionReady) root._persistSettings()
        root._syncCliphistMaxItems()
    }

    function _persistSettings() {
        root._settingsStore.saveJson({
            retentionDays: root.retentionDays,
            lastFiniteRetentionDays: root._lastFiniteRetentionDays,
            maxItems: root.maxItems
        })
    }

    function _kickRetention() {
        if (!root.retentionReady || root.retentionDays <= 0) return
        if (!root._versionChecked) return
        if (!root._olderThanSupported) {
            root.retentionDays = 0
            return
        }
        root._retentionDebounce.restart()
    }

    function _onVersionChecked() {
        if (!root._olderThanSupported)
            console.warn("[ClipboardService] cliphist >= 0.8.0 is required for timed "
                         + "retention ('wipe -older-than'); older versions ignore the "
                         + "flag and would erase the whole history. Retention is "
                         + "disabled until entries are cleared manually.")
        root._kickRetention()
    }

    function toggleRetentionUntilClear() {
        root.setRetentionDays(root.retentionDays === 0 ? root._lastFiniteRetentionDays : 0)
    }

    readonly property string _pinsPath:
        ShellState.userDataDir + "/clipboard_pins.json"

    // ── Pins: persistence (atomic, debounced) ─────────────────────────────────
    property var _pinsStore: DataStore {
        path: root._pinsPath
        fallback: []
        validate: function(d) { return Array.isArray(d) }
        onReady: function(data) { root.pinned = data }
    }

    function _savePins() {
        root._pinsStore.saveJson(root.pinned)
    }

    // ── History: list ──────────────────────────────────────────────────────────
    property var _partialEntries: []
    // Set by onExited: a run that was terminated (e.g. by load() restarting
    // the poll) or crashed must not commit its possibly truncated partial
    // list — that would flash a half-empty history at the user.
    property bool _listExitClean: false

    property var _listProc: Process {
        command: ["bash", "-c", "cliphist list 2>/dev/null"]
        running: false

        stdout: SplitParser {
            onRead: function(line) {
                if (line.trim() === "") return
                var tabIdx = line.indexOf("\t")
                if (tabIdx < 0) return
                var id      = line.substring(0, tabIdx).trim()
                var preview = line.substring(tabIdx + 1).trim()
                if (id === "" || preview === "") return
                var isImage = preview.indexOf("binary data") >= 0 ||
                              preview.startsWith("[[") ||
                              preview.indexOf("image/") >= 0
                root._partialEntries.push({ id: id, preview: preview, isImage: isImage })
            }
        }

        onExited: function(exitCode, exitStatus) {
            // exitStatus 0 = QProcess::NormalExit (the enum reaches QML as
            // its int value; the QProcess type itself is not registered).
            root._listExitClean = exitStatus === 0 && exitCode === 0
        }

        onRunningChanged: {
            if (running) {
                root._partialEntries = []
                root._listExitClean = false
                root.loading = true
            } else {
                if (root._listExitClean) {
                    // Only replace the model when the history actually changed:
                    // reassigning rebuilds every delegate (scroll/selection reset,
                    // image previews reloaded) on each 5 s poll.
                    var next = root._partialEntries
                    var same = next.length === root.entries.length
                    for (var i = 0; same && i < next.length; i++)
                        same = next[i].id === root.entries[i].id && next[i].preview === root.entries[i].preview
                    if (!same) root.entries = next.slice()
                }
                root._partialEntries = []
                root.loading = false
            }
        }
    }

    function load() {
        if (_listProc.running) _listProc.running = false
        _listProc.running = true
    }

    function _pruneHistory() {
        if (!root.retentionReady || root.retentionDays <= 0
                || !root._olderThanSupported) return
        if (root._pruneProc.running) {
            root._prunePending = true
            return
        }
        root._pruneProc.command = [
            "cliphist", "wipe", "-older-than", String(root.retentionDays * 24) + "h"
        ]
        root._pruneProc.running = true
    }

    // ── Copy ───────────────────────────────────────────────────────────────────
    // cliphist ids are numeric; anything else is rejected before it reaches
    // a command.
    function _validId(id) { return /^\d+$/.test(String(id)) }

    property var _copyProc: Process { command: []; running: false }

    function copyEntry(id) {
        if (!root._validId(id)) return
        // Refuse ids that are no longer in the model: decoding a stale id
        // (e.g. after an external `cliphist wipe`) would feed wl-copy empty
        // stdin and silently clear the user's clipboard.
        var known = false
        for (var i = 0; i < root.entries.length; i++) {
            if (String(root.entries[i].id) === String(id)) { known = true; break }
        }
        if (!known) return
        _copyProc.command = ["bash", "-c", "cliphist decode \"$1\" 2>/dev/null | wl-copy", "_", String(id)]
        _copyProc.running = false
        _copyProc.running = true
    }

    // Text goes to wl-copy on stdin: exact bytes, never on a command line.
    property var _copyTextProc: Process {
        command: ["wl-copy"]
        running: false
        stdinEnabled: true
        property string pending: ""
        onStarted: { write(pending); stdinEnabled = false }
    }

    function copyText(t) {
        _copyTextProc.running = false
        _copyTextProc.pending = t
        _copyTextProc.stdinEnabled = true
        _copyTextProc.running = true
    }

    // ── Delete ─────────────────────────────────────────────────────────────────
    property var _deleteProc: Process {
        command: []
        running: false
        onRunningChanged: if (!running) root.load()
    }

    function deleteEntry(id) {
        if (!root._validId(id)) return
        // $1 = cliphist id, $2 = runtime dir (cached image preview)
        _deleteProc.command = ["bash", "-c",
            "cliphist list 2>/dev/null | awk -F'\\t' -v id=\"$1\" '$1==id' | cliphist delete 2>/dev/null; " +
            "rm -f \"$2/clip_prev_$1\"",
            "_", String(id), Paths.runtimeDir]
        _deleteProc.running = false
        _deleteProc.running = true
    }

    // ── Pin ────────────────────────────────────────────────────────────────────
    // Pin data format: { text, preview, id, timestamp }
    // - text:      full decoded content (used for copyText)
    // - preview:   cliphist list preview (used for dedup in the flat model)
    // - id:        cliphist row ID at pin time (used for deleteEntry; may be stale after wipe)
    // - timestamp: epoch ms

    property var  _pinQueue: []
    property bool _isDecodingPin: false

    property var _decodeProc: Process {
        command: []
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                // Pin the decoded content as-is: trimming would lose outer
                // whitespace and make copying the pin inexact. Only a truly
                // empty decode (entry vanished, e.g. external wipe) is skipped.
                var decoded = text
                if (decoded !== "" && root._pinQueue.length > 0) {
                    var currentItem = root._pinQueue[0]
                    var list = root.pinned.filter(function(p) { return p.text !== decoded })
                    list.unshift({
                        text:      decoded,
                        preview:   currentItem.preview,
                        id:        currentItem.id,
                        timestamp: new Date().getTime()
                    })
                    root.pinned = list
                    root._savePins()
                }

                if (root._pinQueue.length > 0) {
                    root._pinQueue.shift()
                }

                root._isDecodingPin = false
                root._processNextPin()
            }
        }
    }

    function pinEntry(id, preview) {
        if (!root._validId(id)) return
        root._pinQueue.push({ id: id, preview: preview })
        root._processNextPin()
    }

    function _processNextPin() {
        if (root._isDecodingPin || root._pinQueue.length === 0) return

        root._isDecodingPin = true
        var nextItem = root._pinQueue[0]

        _decodeProc.command = ["cliphist", "decode", String(nextItem.id)]
        _decodeProc.running = false
        _decodeProc.running = true
    }

    // Unpin by the cliphist row id stored at pin time. The id is the stable
    // key: row indices shift when the list reflows or the poll replaces the
    // model, so an index captured before a delayed action fires can point at
    // the wrong pin. When no id is available (legacy/corrupt pins) fall back
    // to matching by text, which is unique because pins dedup by text.
    function unpinById(id, text) {
        var keyId = String(id ?? "")
        var list = root.pinned.filter(function(p) {
            if (keyId !== "") return String(p.id ?? "") !== keyId
            return String(p.text ?? "") !== String(text ?? "")
        })
        if (list.length === root.pinned.length) return
        root.pinned = list
        root._savePins()
    }

    // ── Wipe unpinned history ──────────────────────────────────────────────────
    readonly property var _wipeCmd: ["bash", "-c",
        "cliphist wipe 2>/dev/null; rm -f \"$1\"/clip_prev_*", "_", Paths.runtimeDir]

    property var _wipeProc: Process {
        command: root._wipeCmd
        running: false
        onRunningChanged: if (!running) root.load()
    }

    function wipeHistory() {
        root._retentionDebounce.stop()
        _wipeProc.running = false
        _wipeProc.running = true
    }

    // A previous release installed this unit with ExecStop=cliphist wipe.
    // Replace only that known unit with a no-op before disabling it, so the
    // next logout cannot erase history after this version has been upgraded.
    property var _legacyWipeUnit: FileView {
        path: Quickshell.env("HOME") + "/.config/systemd/user/cliphist-wipe.service"
        preload: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            if (Paths.isNix) return
            var oldText = text()
            if (oldText.indexOf("Description=Wipe cliphist history on logout/shutdown") < 0
                    || !/^ExecStop=.*cliphist.*\bwipe\b/m.test(oldText)) return
            setText("[Unit]\nDescription=Clipboard history retention managed by "
                    + Brand.displayName + "\n\n"
                    + "[Service]\nType=oneshot\nRemainAfterExit=true\n"
                    + "ExecStart=/usr/bin/true\nExecStop=/usr/bin/true\n\n"
                    + "[Install]\nWantedBy=default.target\n")
        }
        onSaved: {
            if (!Paths.isNix) root._legacyWipeReloadProc.running = true
        }
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound && !Paths.isNix)
                console.warn("[ClipboardService] could not inspect legacy cliphist-wipe unit: "
                             + FileViewError.toString(error))
        }
    }

    property var _legacyWipeReloadProc: Process {
        command: ["systemctl", "--user", "daemon-reload"]
        running: false
        onExited: function(exitCode) {
            if (exitCode === 0) root._legacyWipeDisableProc.running = true
            else console.warn("[ClipboardService] systemd daemon-reload failed while migrating cliphist-wipe")
        }
    }

    property var _legacyWipeDisableProc: Process {
        command: ["systemctl", "--user", "disable", "cliphist-wipe.service"]
        running: false
    }

    property var _pruneProc: Process {
        command: []
        running: false
        onExited: function(exitCode, exitStatus) {
            if (exitStatus !== 0 || exitCode !== 0)
                console.warn("[ClipboardService] retention cleanup failed (exit "
                             + exitCode + ")")
        }
        onRunningChanged: {
            if (running) return
            root.load()
            if (root._prunePending) {
                root._prunePending = false
                root._retentionDebounce.restart()
            }
        }
    }
    property bool _prunePending: false

    property var _retentionDebounce: Timer {
        interval: 500
        repeat: false
        onTriggered: root._pruneHistory()
    }

    property var _retentionTimer: Timer {
        interval: 24 * 60 * 60 * 1000
        running: true
        repeat: true
        onTriggered: root._pruneHistory()
    }

    property var _versionProc: Process {
        command: ["cliphist", "version"]
        running: false
        stdout: SplitParser {
            onRead: function(line) {
                if (root._versionChecked) return
                var m = /^version\t(\d+)\.(\d+)/.exec(line)
                if (!m) return
                root._olderThanSupported =
                    parseInt(m[1], 10) > 0 || parseInt(m[2], 10) >= 8
                root._versionChecked = true
                root._onVersionChecked()
            }
        }
        onExited: function(exitCode, exitStatus) {
            // cliphist missing or failed to report a version: keep pruning
            // disabled rather than risk an argument-less `wipe`.
            if (root._versionChecked) return
            root._versionChecked = true
            root._olderThanSupported = false
            root._onVersionChecked()
        }
    }

    // cliphist config is "key value" lines; only the max-items line is
    // managed, every other line is preserved verbatim.
    function _mergedCliphistConfig(base) {
        var out = []
        var found = false
        var lines = base.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i]
            if (/^[ \t]*max-items([ \t]+|[ \t]*$)/.test(line)) {
                if (!found) {
                    out.push("max-items " + root.maxItems)
                    found = true
                }
                continue
            }
            out.push(line)
        }
        if (!found) {
            while (out.length > 0 && out[out.length - 1].trim() === "") out.pop()
            out.push("max-items " + root.maxItems)
            out.push("")
        }
        return out.join("\n")
    }

    function _syncCliphistMaxItems() {
        if (!root._cliphistConfigReady) return
        var merged = root._mergedCliphistConfig(root._cliphistConfigText)
        if (merged === root._cliphistConfigText) return
        root._cliphistConfigText = merged
        root._cliphistConfig.setText(merged)
    }

    property var _cliphistConfig: FileView {
        path: root._cliphistConfigPath
        preload: false
        atomicWrites: true
        printErrors: false
        onLoaded: {
            root._cliphistConfigText = text()
            root._cliphistConfigReady = true
            root._syncCliphistMaxItems()
        }
        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[ClipboardService] could not read cliphist config: "
                             + FileViewError.toString(error))
                return
            }
            root._cliphistConfigText = ""
            root._cliphistConfigReady = true
            root._syncCliphistMaxItems()
        }
        onSaveFailed: function(error) {
            console.warn("[ClipboardService] could not update cliphist config: "
                         + FileViewError.toString(error))
        }
    }

    // FileView does not create missing parent directories.
    property var _cliphistConfigMkdir: Process {
        command: ["mkdir", "-p", root._cliphistConfigDir]
        running: false
        onExited: function(exitCode) {
            if (exitCode === 0) root._cliphistConfig.reload()
            else console.warn("[ClipboardService] could not create " + root._cliphistConfigDir)
        }
    }

    // ── Init ───────────────────────────────────────────────────────────────────
    Component.onCompleted: {
        _versionProc.running = true
        _cliphistConfigMkdir.running = true
        load()
    }

    // Reload when popup opens; poll every 5 s while open
    property var _popupConnection: Connections {
        target: Popups
        function onClipboardOpenChanged() {
            if (Popups.clipboardOpen) root.load()
        }
    }

    property var _pollTimer: Timer {
        interval: 5000
        running:  Popups.clipboardOpen
        repeat:   true
        onTriggered: root.load()
    }
}
