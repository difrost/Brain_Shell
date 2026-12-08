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
import "../"
import "../theme"
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    id: inputManager

    required property real localScale
    // Whether this screen shows the active popup (popupScreenMode). Only the
    // owning screen may close it on hover-leave.
    property bool owns: true
    required property QtObject surfaceShape
    required property Item clickShield
    required property bool screenRecord
    required property bool screenRecording
    required property bool optionsExpanded


    required property bool isTopHovered
    required property bool isRightHovered
    required property bool isLeftCenterHovered
    required property bool isRightCenterHovered
    required property bool isBottomCenterHovered
    required property bool isBottomRightHovered
    focus: SurfaceState.activeSurface !== "none" || (screenRecord && !screenRecording)

    // --- INPUT & EVENT SHIELDING ---
    // Items have no activeFocusItem; the attached Window property does.
    readonly property bool hasActiveTextInput: Window.activeFocusItem !== null && Window.activeFocusItem !== undefined && typeof Window.activeFocusItem.cursorPosition === "number"
    readonly property bool isInputActive: Popups.isInputActive || hasActiveTextInput

    function pinActiveSurface() {
        Popups.setPinned(SurfaceState.activeContent, true)
    }

    onIsInputActiveChanged: {
        if (isInputActive) {
            pinActiveSurface()
        }
    }

    // --- GLOBAL HOVER MANAGER ---
    property bool _anyTriggerHovered: Popups.anyTriggerHovered
    
    property bool _activeSurfaceHovered: {
        if (SurfaceState.activeSurface === "top") return isTopHovered;
        if (SurfaceState.activeSurface === "leftCenter") return isLeftCenterHovered;
        if (SurfaceState.activeSurface === "right") return isRightHovered;
        if (SurfaceState.activeSurface === "rightCenter") return isRightCenterHovered;
        if (SurfaceState.activeSurface === "bottomCenter") return isBottomCenterHovered;
        if (SurfaceState.activeSurface === "bottomRight") return isBottomRightHovered;
        return false;
    }

    on_AnyTriggerHoveredChanged: {
        if (_anyTriggerHovered) {
            hoverCloseTimer.stop()
            hoverOpenTimer.restart()
        } else {
            hoverOpenTimer.stop()
            if (!_activeSurfaceHovered && inputManager.owns) hoverCloseTimer.restart()
        }
    }

    on_ActiveSurfaceHoveredChanged: {
        if (!_anyTriggerHovered && !_activeSurfaceHovered) {
            hoverCloseTimer.restart()
        } else {
            hoverCloseTimer.stop()
        }
    }

    Timer {
        id: hoverOpenTimer
        interval: Popups.hoverOpenDelay
        onTriggered: {
            if (inputManager.isInputActive) return;
            if (Date.now() - SurfaceState.lastCloseTime < 400) return;
            var target = Popups.hoverTarget()
            if (target !== "") { Popups.closeAll(); SurfaceState.open(Popups.registry[target].surface, target) }
        }
    }

    Timer {
        id: hoverCloseTimer
        interval: Popups.hoverCloseDelay
        onTriggered: {
            if (inputManager.isInputActive || !inputManager.owns) return;
            if (!_anyTriggerHovered && !_activeSurfaceHovered && !Popups.colorPickerActive) {
                if (Popups.isPinned(SurfaceState.activeContent)) return;
                SurfaceState.close();
            }
        }
    }

    // --- MASK PROXIES ---
    
    Item { 
        id: leftCenterNotchMask
        width: surfaceShape.lcnDepth > 1 ? surfaceShape.lcnDepth : Math.max(1, surfaceShape.frameThickness)
        height: surfaceShape.lcnDepth > 1 ? surfaceShape.lcnHeight : Math.round(200 * inputManager.localScale)
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        MouseArea { 
            anchors.fill: parent
            onClicked: Popups.notchClick("archMenu")
        }
        HoverHandler {
            onHoveredChanged: Popups.archMenuTriggerHovered = hovered
        }
    }
    Item { 
        id: rightCenterNotchMask
        width: surfaceShape.rcnDepth > 1 ? surfaceShape.rcnDepth : Math.max(1, surfaceShape.frameThickness)
        height: surfaceShape.rcnDepth > 1 ? surfaceShape.rcnHeight : Math.round(200 * inputManager.localScale)
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        MouseArea { 
            anchors.fill: parent
            onClicked: {
                if (Popups.audioOpen && Popups.audioAllowHover) {
                    Popups.audioPinned = !Popups.audioPinned
                    return
                }
                if (SurfaceState.activeContent === "quick" && Popups.quickAllowHover) {
                    Popups.quickPinned = !Popups.quickPinned
                    return
                }
                if (!Popups.audioAllowHover && !Popups.quickAllowHover) {
                    if (Popups.audioOpen) {
                        SurfaceState.toggle("rightCenter", "audio")
                    } else if (SurfaceState.activeContent === "quick") {
                        SurfaceState.toggle("rightCenter", "quick")
                    } else {
                        SurfaceState.toggle("rightCenter", "quick")
                        Popups.quickPinned = true
                    }
                }
            }
        }
        HoverHandler {
            onHoveredChanged: {
                Popups.quickTriggerHovered = Popups.audioOpen ? false : hovered  
                Popups.audioTriggerHovered = hovered
            }
        }
        Connections {
            target: Popups
            function onAudioOpenChanged() {
                Popups.quickTriggerHovered = Popups.audioOpen ? false : inputManager.isRightCenterHovered
            }
        }
    }
    Item { 
        id: bottomCenterNotchMask
        width: surfaceShape.bcnDepth > 1 ? surfaceShape.bcnWidth : Math.round(300 * inputManager.localScale)
        height: surfaceShape.bcnDepth > 1 ? surfaceShape.bcnDepth : Math.max(1, surfaceShape.frameThickness)
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        MouseArea { 
            anchors.fill: parent
            onClicked: Popups.notchClick("wallpaper")
        }
        HoverHandler {
            onHoveredChanged: Popups.wallpaperTriggerHovered = hovered
        }
    }
    Item { 
        id: bottomRightNotchMask
        width: surfaceShape.brnDepth > 1 ? surfaceShape.brnWidth : Math.round(200 * inputManager.localScale)
        height: surfaceShape.brnDepth > 1 ? surfaceShape.brnDepth : Math.max(1, surfaceShape.frameThickness)
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        MouseArea { 
            anchors.fill: parent
            onClicked: Popups.notchClick("clipboard")
        }
        HoverHandler {
            onHoveredChanged: Popups.clipboardTriggerHovered = hovered
        }
    }


    // --- GLOBAL ESCAPE HANDLER ---
    Keys.onEscapePressed: {
        if (Popups.miniPlayerOpen) {
            Popups.miniPlayerOpen = false
            return
        }
        if (inputManager.optionsExpanded) {
            ScreenRecService.optionsExpanded = false
        } else if (inputManager.screenRecord && !inputManager.screenRecording) {
            ScreenRecService.cancelSetup()
        }
        SurfaceState.close()
    }

    // --- HYPRLAND EVENT DISMISS ---
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "workspace" || event.name === "activemonitor" || event.name === "activespecial" || event.name === "openwindow") {
                if (inputManager.isInputActive) return;
                Popups.miniPlayerOpen = false
                SurfaceState.close()
            }
        }
    }
}
