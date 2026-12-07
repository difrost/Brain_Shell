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
import "../"
import "../../components"
import "../../popups/dashboard_tabs"
import "../../"

// Dashboard Home tab — layout only.
//
//  ┌───────────────────────────┬──────────────┐
//  │ CalendarCard              │              │
//  │                           │ QuickSettings│
//  ├───────────────────────────┤ (brightness  │
//  │ PlayerCard (Media Widget) │  + toggles)  │
//  └───────────────────────────┴──────────────┘

Item {
    id: root

    property real localScale: 1.0

    readonly property int colW:     Math.round(210 * localScale)
    readonly property int gap:      Math.round(8 * localScale)

    // ── Left / center columns ────────────────────────────────────────────────
    Item {
        id: centerCol
        anchors {
            left:  parent.left
            right: rightCard.left; rightMargin: root.gap
            top:   parent.top;     bottom:      parent.bottom
            topMargin: root.gap
        }

        CalendarCard {
            id: calendarCard
            localScale: root.localScale
            height: Math.round(260 * localScale)
            anchors { left: parent.left; right: parent.right; top: parent.top }
        }

        PlayerCard {
            localScale: root.localScale
            anchors {
                left:   parent.left;  right:  parent.right
                top:    calendarCard.bottom; topMargin: root.gap
                bottom: parent.bottom
            }
        }
    }

    // ── Right column — QuickSettings fills full height ────────────────────────
    QuickSettings {
        id: rightCard
        localScale: root.localScale
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: root.gap }
        width: root.colW
    }
}
