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
import Quickshell.Hyprland
import "../../"
import "../../services"

// Workspaces — workspace icon capsule in the left notch.
//
// Renders one slot per workspace via WorkspaceService grouped paging
// (groupSize consecutive ids, group follows the focused workspace —
// ported from end-4/dots-hyprland's WorkspaceModel). Each slot shows the
// app icon of the workspace's biggest window (end-4's "icon-based
// workspace content" design); the icon IS the indicator — no dot.
//
// Slot state (iconSrc empty → falls back to a plain colored dot):
//   active   → focused workspace: only the app icon, scaled to (nearly)
//              the full notch height; inactive icons render smaller
//   urgent   → pulsing animation + urgent-colored ring behind the icon
//   occupied → icon shown; empty → dimmed dot
//
// Interactions:
//   click dot        → dispatchWorkspace(id)
//   mouse wheel      → cycle through *occupied* workspaces only
//   scratchpad open  → dots fade out, overlay covers capsule; clicking the
//                      overlay toggles the special workspace ("magic")
//
// dispatchWorkspace() uses Lua dispatchers (hl.dsp.*) via HyprService.
Rectangle {
    id: root
    
    property real localScale: 1.0
    // localScale (leftScale) already encodes notchHeightLeft, so the full
    // notch pixel height is notchReferenceHeight * localScale.
    readonly property int notchH:     Math.round(Theme.notchReferenceHeight * localScale)
    readonly property int vGap:       Math.round(3 * localScale)
    // Active icon fills the slot height (little gap from the notch top via
    // vGap); inactive icons and fallback dots are smaller.
    readonly property int slotH:      Math.max(1, notchH - 2 * vGap)
    readonly property int activeIcon: Math.max(iconSlot, slotH - Math.round(2 * localScale))
    readonly property int iconSlot:   Math.round(18 * localScale)
    // ── Workspace Dispatch (Lua dispatchers via HyprService) ───────────
    function dispatchWorkspace(wsTarget, isSpecialToggle = false) {
        if (isSpecialToggle) HyprService.toggleSpecial(wsTarget)
        else HyprService.focusWorkspace(wsTarget)
    }

    // --- 1. Capsule Container ---
    color: Theme.wsBackground
    radius: Math.round(Theme.wsRadius * localScale)

    // Auto-size
    width: workspaceRow.width + Math.round(Theme.wsPadding * 2 * localScale)
    height: slotH

    // --- 2. LOGIC: Raw Event Listener ---
    property bool isScratchpad: false
    
    property bool scrollBusy: false

    Timer {
        id: scrollCooldown
        interval: 300   // ms — tune up if still too fast, down if sluggish
        repeat:   false
        onTriggered: root.scrollBusy = false
    }
    
    // ---Wheel: cycle through occupied workspaces ---
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) {
            if (root.scrollBusy) return; // Ignore if still in cooldown
            root.scrollBusy = true;
            scrollCooldown.restart();
            // Fetch and sort occupied workspace IDs numerically
            // Special/named workspaces have negative ids; "workspace -N" would
            // be a relative jump, so only cycle through regular ones.
            let occupied = Hyprland.workspaces.values.map(w => w.id).filter(id => id > 0).sort((a, b) => a - b);
            if (occupied.length === 0) return; // Safety check

            let currentId = Hyprland.focusedWorkspace?.id || occupied[0];
            let idx = occupied.indexOf(currentId);
            if (idx === -1) idx = 0; // Fallback if current isn't in the array

            // Inverted scroll logic: Up (>0) goes to Next, Down (<0) goes to Prev
            if (event.angleDelta.y < 0) {
                idx = (idx + 1) % occupied.length;
            } else {
                idx = (idx - 1 + occupied.length) % occupied.length;
            }
            
            root.dispatchWorkspace(occupied[idx]);
        }
    }   
    Connections {
        target: Hyprland
        
        // Quickshell emits (name, data) for raw events
        function onRawEvent(event) {
            // 1. Handle Scratchpad Toggle
            if (event.name === "activespecial" || event.name === "activespecialv2") {
                // Event data format: "workspaceName,monitorName"
                // Example: "special:magic,eDP-1" or ",eDP-1" (closed)
                const wsName = event.data.split(',')[0];
                
                // If name is not empty, scratchpad is open.
                root.isScratchpad = (wsName !== "");
            }
            
            // 2. Reset when switching to a normal workspace
            if (event.name === "destroyworkspace") {
                root.isScratchpad = false;
            }
        }
    }
    
    
    // --- 3. Workspace Dots ---
    Row {
        id: workspaceRow
        anchors.centerIn: parent
        spacing: Math.round(Theme.wsSpacing * localScale)

        // Logic: Fade out dots when Scratchpad is active
        opacity: root.isScratchpad ? 0 : 1
        scale:   root.isScratchpad ? 0.8 : 1
        visible: opacity > 0 

        Behavior on opacity { NumberAnimation { duration: Anim.normal} }
        Behavior on scale   { NumberAnimation { duration: Anim.normal} }

        Repeater {
            model: WorkspaceService.groupSize
            delegate: Item {
                id: dot

                // Paged workspace id — remaps automatically when the
                // focused workspace crosses a group boundary.
                property int wsId: WorkspaceService.wsIdAt(index)
                property var ws: Hyprland.workspaces.values.find(w => w.id === wsId)
                property bool isActive: Hyprland.focusedWorkspace?.id === wsId
                property bool isOccupied: ws !== undefined
                property bool isUrgent:   ws !== undefined && ws.urgent
                property string iconSrc: WorkspaceService.appIconForWorkspace(wsId)
                readonly property bool hasIcon: iconSrc !== "" && isOccupied
                // Active workspace shows only its app icon at full slot
                // height; inactive icons render smaller.
                readonly property int iconSize: isActive ? root.activeIcon : root.iconSlot

                width:  iconSize
                height: root.slotH

                // --- Urgent ring behind the icon ---
                Rectangle {
                    anchors.centerIn: parent
                    width:  Math.min(dot.iconSize + Math.round(4 * localScale), root.slotH)
                    height: width
                    radius: height / 2
                    color: Theme.wsUrgent
                    visible: dot.isUrgent && dot.hasIcon

                    Behavior on color { ColorAnimation { duration: Anim.normal} }
                }

                // --- Fallback dot when the workspace has no icon ---
                Rectangle {
                    anchors.centerIn: parent
                    width:  dot.isActive ? root.activeIcon - Math.round(2 * localScale) : root.iconSlot
                    height: width
                    radius: height / 2
                    color: {
                        if (dot.isActive)                    return Theme.wsActive
                        if (dot.isUrgent)                    return Theme.wsUrgent
                        if (dot.isOccupied)                  return Theme.wsOccupied
                        return Theme.wsEmpty
                    }
                    visible: !dot.hasIcon

                    Behavior on color  { ColorAnimation  { duration: Anim.normal} }
                    Behavior on width  { NumberAnimation { duration: Anim.normal; easing.type: Anim.outBack; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod} }
                    Behavior on height { NumberAnimation { duration: Anim.normal; easing.type: Anim.outBack; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod} }
                }

                // --- App icon (biggest window on this workspace) ---
                Image {
                    anchors.centerIn: parent
                    width:  dot.iconSize
                    height: dot.iconSize
                    source: dot.iconSrc
                    visible: dot.hasIcon
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                }

                // --- Urgent pulse ---
                // Not for the active workspace: its icon already fills the
                // notch height and would be clipped when scaled; the urgent
                // ring still marks it.
                readonly property bool pulsing: dot.isUrgent && !dot.isActive
                SequentialAnimation {
                    running: dot.pulsing
                    loops:   Animation.Infinite

                    NumberAnimation {
                        target:   dot
                        property: "scale"
                        to:       1.35
                        duration: Anim.slower
                        easing.type: Anim.inOutSine
                    }
                    NumberAnimation {
                        target:   dot
                        property: "scale"
                        to:       1.0
                        duration: Anim.slower
                        easing.type: Anim.inOutSine
                    }
                }

                // Reset scale when the pulse stops
                onPulsingChanged: {
                    if (!dot.pulsing) dot.scale = 1.0
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.dispatchWorkspace(dot.wsId)
                }
            }
        }
    }

    // --- 4. Scratchpad Overlay ---
    Rectangle {
        id: overlay
        anchors.fill: parent
        radius: root.radius
        color: Theme.wsOverlay
        z: 99
        
        // Logic: Fade in overlay when Scratchpad is active
        visible: opacity > 0
        opacity: root.isScratchpad ? 1 : 0
        
        Behavior on opacity { NumberAnimation { duration: Anim.normal} }
        
        Text {
            anchors.centerIn: parent
            text: "" 
            color: Theme.text
            font.pixelSize: Math.round(14 * localScale)
        }
        
        MouseArea {
            anchors.fill: parent
            onClicked:  root.dispatchWorkspace("magic", true)
        }
    }
}
