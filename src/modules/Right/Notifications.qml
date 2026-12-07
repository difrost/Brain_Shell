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
import "../../components"
import "../../"
import "../../services/"

// Notifications — right-notch bell button.
//
// Icon reflects notification state: muted (DND) → bell-off glyph, unread
// notifications → filled bell, otherwise → outline bell. Count comes from
// the NotificationService singleton; DND state from ShellState.dnd.
//
// Click toggles the NotificationsPopup surface ("right"/"notifications")
// and pins it; hover feeds Popups.notificationsTriggerHovered so the notch
// can react to the pointer.
IconBtn {
    text: ShellState.dnd
          ? "󰂛"
          : NotificationService.count > 0 ? "󰂚" : "󰂜"

    onClicked: {
        var next = !Popups.notificationsOpen
        Popups.closeAll()
        SurfaceState.toggle("right", "notifications")
        if (next) Popups.notificationsPinned = true
    }

    HoverHandler {
        onHoveredChanged: Popups.notificationsTriggerHovered = hovered
    }
}