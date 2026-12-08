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
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "../"
import "../components"
import "../services"
import "../launcher"
import Quickshell.Services.Pipewire

// The new unified root for the morphing UI
ShellRoot {
    id: screenRoot
    
    property var _keybinds: KeybindService
    property var _ipc:      IpcManager
    property var _hypr:     HyprService
    property var _bt:       BluetoothService   // keeps ShellState.btPowered/btConnected live
    property var _net:      NetworkService
    property var _vpn:      VpnService         // bar VPN indicator state
    property var _hotspot:  HotspotService     // ShellState.hotspot at startup

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            // HyprService re-applies gaps, blur and border colour itself.
            if (event.name === "configreloaded") screenRoot._checkHyprlandLua()
        }
    }

    // ── Platform guard ────────────────────────────────────────────────────────
    // Supported platform: Quickshell >= 0.3, Qt >= 6.6, Hyprland with a Lua
    // config. Unsupported setups get a log line and a critical notification.
    property bool _luaWarned: false

    Process { id: guardNotify; running: false }

    function _platformWarn(title, body) {
        console.warn("[platform] " + title + ": " + body)
        guardNotify.command = ["notify-send", "-u", "critical", "-a", Brand.displayName, title, body]
        guardNotify.running = true
    }

    // Hyprland.usingLua is false until the Hyprland module has initialized,
    // so this only runs after the boot guard and on config reloads.
    function _checkHyprlandLua() {
        if (_luaWarned || !Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) return
        if (Hyprland.usingLua === false) {
            _luaWarned = true
            _platformWarn("Unsupported Hyprland config",
                Brand.displayName + " requires Hyprland with a Lua config (~/.config/hypr/hyprland.lua). Hyprlang (hyprland.conf) is not supported.")
        }
    }

    Component.onCompleted: {
        if (typeof Quickshell.hasVersion !== "function" || !Quickshell.hasVersion(0, 3))
            _platformWarn("Unsupported Quickshell", Brand.displayName + " requires Quickshell 0.3 or newer.")
    }

    // ── OSD Triggers ──────────────────────────────────────────────────────────
    property bool _isBooting: true
    Timer {
        id: bootGuardTimer
        interval: 3000
        running: true
        repeat: false
        onTriggered: {
            screenRoot._isBooting = false
            screenRoot._checkHyprlandLua()
        }
    }

    Timer {
        id: osdCloseTimer
        interval: Math.max(100, Math.min(5000, PrefsService.osdDuration * 1000))
        repeat: false
        onTriggered: {
            if (SurfaceState.activeContent === "quick" && !Popups.quickPinned && !Popups.quickTriggerHovered) {
                SurfaceState.close()
            }
        }
    }

    function _triggerOsd() {
        if (_isBooting || !PrefsService.enableOsd) return;
        if (SurfaceState.activeContent === "none" || SurfaceState.activeContent === "notifications" || SurfaceState.activeContent === "quick") {
            if (SurfaceState.activeContent !== "quick") SurfaceState.open("rightCenter", "quick")
            osdCloseTimer.restart()
        }
    }

    Connections {
        target: BrightnessService
        function onExternalBrightnessChanged(val) {
            _triggerOsd()
        }
    }

    property var _sinkAudio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
    Connections {
        target: _sinkAudio
        ignoreUnknownSignals: true
        function onVolumeChanged() { _triggerOsd() }
        function onMutedChanged() { _triggerOsd() }
    }

    // Standalone app launcher: one window, on the focused monitor, created
    // only while open (IPC "launcher toggle").
    LazyLoader {
        active: LauncherState.open
        LauncherWindow {
            screen: {
                var name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
                var ss = Quickshell.screens
                for (var i = 0; i < ss.length; i++) if (ss[i].name === name) return ss[i]
                return ss.length > 0 ? ss[0] : null
            }
        }
    }

    Variants {
        model: Quickshell.screens
        
        // Wrap everything in a standard Component for multi-monitor support
        delegate: Component {
            Item {
                required property var modelData
                readonly property var screen: modelData
                readonly property real localScale: Math.max(0.75, Math.min(1.5, (screen ? screen.height : 1080.0) / 1080.0))
                
                // --- EXCLUSIVE ZONE STRUTS ---
                // Using phantom windows to seamlessly push active Hyprland windows inward
                // without requiring the user to manually edit hyprland.conf gaps.
                StrutWindow { 
                    screen: modelData; 
                    edge: "top"; 
                    reserveSpace: ShellState.focusMode ? Math.round(Theme.borderWidth * localScale) * 2 : Math.round(Theme.maxNotchHeight * localScale) + Math.round(Theme.borderWidth * localScale) * 2 
                    Behavior on reserveSpace { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
                }
                StrutWindow { screen: modelData; edge: "bottom"; reserveSpace: Math.round(Theme.borderWidth * localScale) * 2 }
                StrutWindow { screen: modelData; edge: "left"; reserveSpace: Math.round(Theme.borderWidth * localScale) * 2 }
                StrutWindow { screen: modelData; edge: "right"; reserveSpace: Math.round(Theme.borderWidth * localScale) * 2 }
                
                // The morphing unified screen frame
                DynamicSurface {
                    screen: modelData
                }
                
                ConfirmDialog { screen: modelData }
            }
        }
    }
}
