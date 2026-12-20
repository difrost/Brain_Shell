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
import "../"

// Material Symbols variable-font icon. Set `text` to the symbol's ligature
// name (e.g. "settings", "home") and `fill` (0..1) to morph between the
// outlined and filled variants. Requires a variable Material Symbols font
// ("Material Symbols Rounded" by default).
Text {
    id: root

    property string fontFamily: "Material Symbols Rounded"
    property real iconSize: 16
    // 0 = outlined, 1 = filled; also drives the interpolated font weight.
    property real fill: 0
    // Rounded and clamped to [0, 1] to reduce memory spikes from constant
    // font remapping and prevent out-of-range axis values.
    readonly property real truncatedFill: Math.round(Math.max(0, Math.min(1, fill)) * 10) / 10

    renderType: Text.NativeRendering

    font {
        hintingPreference: Font.PreferNoHinting
        family: root.fontFamily
        pixelSize: Math.round(root.iconSize)
        weight: Math.round(Font.Normal + (Font.DemiBold - Font.Normal) * root.truncatedFill)
        variableAxes: {
            "FILL": root.truncatedFill,
            "opsz": Math.max(20, Math.min(48, Math.round(root.iconSize)))
        }
    }

    Behavior on fill {
        NumberAnimation {
            duration: Anim.fast
            easing.type: Anim.outQuad
        }
    }
}
