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
import Quickshell.Hyprland
import "../"

QtObject {
    id: root
    
    // Physical state of the morphing surfaces
    property string activeSurface: "none" // "none", "top", "left", "right", "bottom"
    property string activeContent: "none" // "dashboard", "archMenu", "audio", "network", "notifications"

    // Global toggle logic
    // ── Screen ownership (PrefsService.popupScreenMode) ─────────────────────
    // Screen the active popup belongs to; "" = every screen ("all" mode).
    property string activeScreen: ""
    // Last screen whose frame the pointer is over (set by DynamicSurface).
    property string pointerScreen: ""
    property bool   pointerInside: false

    function notePointer(screenName, inside) {
        if (inside) { root.pointerScreen = screenName; root.pointerInside = true }
        else if (root.pointerScreen === screenName) root.pointerInside = false
    }

    readonly property bool perScreen: PrefsService.popupScreenMode === "focused"

    // Screen a new popup should open on: where the pointer is, else the
    // focused Hyprland monitor (IPC / keybinds).
    function targetScreen() {
        if (root.pointerInside && root.pointerScreen !== "") return root.pointerScreen
        return Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }

    // Whether screen `name` shows the active popup.
    function ownedBy(name) {
        return !root.perScreen || root.activeScreen === "" || root.activeScreen === name
    }

    // Whether the active popup is on the screen a new request targets
    // (a toggle on another screen moves the popup instead of closing it).
    function onTargetScreen() {
        return !root.perScreen || root.activeScreen === root.targetScreen()
    }

    function toggle(surface, content) {
        if (activeSurface === surface && activeContent === content && root.onTargetScreen()) {
            close()
        } else {
            open(surface, content)
        }
    }

    function open(surface, content) {
        if (ShellState.screenRecord && !ScreenRecService.recording) return
        root.activeScreen  = root.perScreen ? root.targetScreen() : ""
        root.activeSurface = surface
        root.activeContent = content
    }

    property real lastCloseTime: 0

    function close() {
        lastCloseTime = Date.now()
        root.activeSurface = "none"
        root.activeContent = "none"
    }

    // Helper booleans for property binding
    readonly property bool isTopExpanded: activeSurface === "top"
    readonly property bool isRightExpanded: activeSurface === "right"
    // Additional morphing borders
    readonly property bool isLeftCenterExpanded: activeSurface === "leftCenter"
    readonly property bool isRightCenterExpanded: activeSurface === "rightCenter"
    readonly property bool isBottomCenterExpanded: activeSurface === "bottomCenter"
    readonly property bool isBottomRightExpanded: activeSurface === "bottomRight"
}
