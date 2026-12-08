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

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// Standalone app launcher: a full-screen overlay layer on one monitor with
// a centred panel. Closed by Esc (in the view), a click outside the panel,
// or launching an app. Created only while open (see ShellHost).
PanelWindow {
    id: win

    readonly property real localScale: Math.max(0.75, Math.min(1.5, (screen ? screen.height : 1080.0) / 1080.0))

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: Brand.layerNamespace("launcher")
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Click outside the panel closes the launcher.
    MouseArea {
        anchors.fill: parent
        onClicked: LauncherState.close()
    }

    Rectangle {
        id: panel
        anchors.centerIn: parent
        width:  Math.round(560 * win.localScale)
        height: Math.min(Math.round(620 * win.localScale), Math.round(win.height * 0.8))
        radius: Math.round(Theme.cornerRadius * 1.5 * win.localScale)
        color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, PrefsService.bgOpacity)
        border.color: Theme.border
        border.width: Math.max(1, Math.round(1 * win.localScale))

        // Swallow clicks so they don't reach the close area behind.
        MouseArea { anchors.fill: parent }

        LauncherView {
            anchors.fill: parent
            anchors.margins: Math.round(14 * win.localScale)
            localScale: win.localScale
        }
    }
}
