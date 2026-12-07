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
import "../../"

// Clock — right-notch time display.
//
// Self-contained Text that refreshes every second via a Timer and follows
// PrefsService.use24HourTime (12h vs 24h format). Text highlights with
// Theme.active on hover.
Text {
    id: clock
    property real localScale: 1.0

    color: clockHov.hovered ? Theme.active : Theme.text
    Behavior on color { ColorAnimation { duration: Anim.color} }
    font.bold: false
    anchors.verticalCenter: parent.verticalCenter
    font.pixelSize: Math.round(16 * localScale)

    HoverHandler { id: clockHov }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: updateText()
    }

    function updateText() {
        let now = new Date()
        let tf = PrefsService.use24HourTime ? "hh:mm" : "h:mm ap"
        text = Qt.formatDateTime(now, tf)
    }

    Connections {
        target: PrefsService
        function onUse24HourTimeChanged() { updateText() }
    }

    Component.onCompleted: updateText()
}
