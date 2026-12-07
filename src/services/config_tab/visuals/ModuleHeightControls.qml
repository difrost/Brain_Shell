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
import "../../../components"
import "../../../"

Item {
    id: root
    property real localScale: 1.0

    width: parent ? parent.width : 400
    height: heightGroup.height

    SettingsGroup {
        id: heightGroup
        width: parent.width
        localScale: root.localScale
        title: "Module Heights"
        description: "Individual notch heights for Left, Center, and Right modules (24–50 px each, step 4)."

        SettingsSlider {
            localScale: root.localScale
            text: "Left Module"
            description: "Height of the left notch (contains Control Panel, Workspaces, Layout)."
            from: 24; to: 50; stepSize: 4; value: PrefsService.nhLeft
            defaultValue: 40
            onValueChanged: { if (value !== PrefsService.nhLeft) { PrefsService.nhLeft = value } }
            valueSuffix: "px"
        }

        SettingsDivider { localScale: root.localScale }

        SettingsSlider {
            localScale: root.localScale
            text: "Center Module"
            description: "Height of the center notch (contains title bar, media visualiser, screen-rec controls)."
            from: 24; to: 50; stepSize: 4; value: PrefsService.nhCenter
            defaultValue: 40
            onValueChanged: { if (value !== PrefsService.nhCenter) { PrefsService.nhCenter = value } }
            valueSuffix: "px"
        }

        SettingsDivider { localScale: root.localScale }

        SettingsSlider {
            localScale: root.localScale
            text: "Right Module"
            description: "Height of the right notch (contains Network, Audio, Battery, Clock, SysTray, Notifications)."
            from: 24; to: 50; stepSize: 4; value: PrefsService.nhRight
            defaultValue: 40
            onValueChanged: { if (value !== PrefsService.nhRight) { PrefsService.nhRight = value } }
            valueSuffix: "px"
        }
    }
}
