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

// ─────────────────────────────────────────────────────────────
// IpcManager — centralized entry point for all external IPC signals.
//
// Moving handlers here ensures that on multi-monitor setups (where
// TopBar/PopupLayer are duplicated) only ONE handler reacts to a signal.
// ─────────────────────────────────────────────────────────────

QtObject {
    id: root

    // ── Popup toggles ────────────────────────────────────────
    // All go through the Popups registry (surface, page, pin handling).
    // Target names are public API used by keybinds; keep them stable.

    // ── Launcher (standalone overlay) ────────────────────────
    property var launcher: IpcHandler {
        target: "launcher"
        function toggle() { LauncherState.toggle() }
        function open()   { LauncherState.show() }
        function close()  { LauncherState.close() }
    }
    // Compatibility: the launcher used to be the dashboard's Apps page.
    property var dashboardLauncherCompat: IpcHandler {
        target: "dashboard-launcher"
        function toggle() { LauncherState.toggle() }
    }

    // One handler per dashboard page, generated from the Pages registry.
    property var dashboardPages: Instantiator {
        model: Pages.list
        // IpcHandler publishes its own properties over IPC, and `var` cannot
        // cross IPC, so the model data lives on a wrapper object instead.
        delegate: QtObject {
            id: page
            required property var modelData
            readonly property string pageId: modelData.id
            property var handler: IpcHandler{
                target: page.modelData.ipc
                function toggle() { Popups.togglePopup("dashboard", page.pageId) }
            } 
        }
    }

    property var audioOut: IpcHandler {
        target: "audioOut-toggle"
        function toggle() { Popups.togglePopup("audio", "output") }
    }

    property var audioMix: IpcHandler {
        target: "audioMix-toggle"
        function toggle() { Popups.togglePopup("audio", "mixer") }
    }

    property var audioIn: IpcHandler {
        target: "audioIn-toggle"
        function toggle() { Popups.togglePopup("audio", "input") }
    }

    property var wifiToggle: IpcHandler {
        target: "wifi-toggle"
        function toggle() { Popups.togglePopup("network", "wifi") }
    }

    property var btToggle: IpcHandler {
        target: "bluetooth-toggle"
        function toggle() { Popups.togglePopup("network", "bluetooth") }
    }

    property var vpnToggle: IpcHandler {
        target: "vpn-toggle"
        function toggle() { Popups.togglePopup("network", "vpn") }
    }

    property var hotspotToggle: IpcHandler {
        target: "hotspot-toggle"
        function toggle() { Popups.togglePopup("network", "hotspot") }
    }

    property var notification: IpcHandler {
        target: "notification-toggle"
        function toggle() { Popups.togglePopup("notifications") }
    }

    property var clipboard: IpcHandler {
        target: "clipboard-toggle"
        function toggle() { Popups.togglePopup("clipboard") }
    }

    property var wallpaper: IpcHandler {
        target: "wallpaper-toggle"
        function toggle() { Popups.togglePopup("wallpaper") }
    }

    property var archMenu: IpcHandler {
        target: "PowerMenu-toggle"
        function toggle() { Popups.togglePopup("archMenu") }
    }

    property var screenRec: IpcHandler {
        target: "screenrec-on"
        function toggle() {
            if (ScreenRecService.recording) {
                 ScreenRecService.stopRecording()
             } else if (ShellState.screenRecord) {
                 ScreenRecService.cancelSetup()
             } else {
                 Popups.closeAll()
                 ShellState.screenRecord = true
             }
        }
    }

    property var focusMode: IpcHandler {
        target: "focus-toggle"
        function toggle() {
            ShellState.toggleFocusMode()
        }
    }


    property var _lockProc: Process {
        command: ["loginctl", "lock-session"]
        running: false
    }

    property var lockSession: IpcHandler {
        target: "lock-session"
        function toggle() {
            _lockProc.running = false
            _lockProc.running = true
        }
    }

    property var _screenshotProc: Process {
        command: ["bash", Paths.installDir + "/src/scripts/screenshot.sh"]
        running: false
    }

    property var screenshot: IpcHandler {
        target: "screenshot-toggle"
        function toggle() {
            _screenshotProc.running = false
            _screenshotProc.running = true
        }
    }

    function screenshotDelayed() {
        Popups.closeAll()
        _screenshotTimer.restart()
    }

    property var _screenshotTimer: Timer {
        interval: Anim.transition + 100
        repeat: false
        onTriggered: {
            _screenshotProc.running = false
            _screenshotProc.running = true
        }
    }

}
