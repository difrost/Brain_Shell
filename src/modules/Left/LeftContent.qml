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

// LeftContent — left-notch content row of the top bar.
//
// Rendered inside the left notch area of DynamicSurface.qml, between the
// left frame border and the center notch. Hosts the "control" widgets in
// left-to-right order:
//   ControlPanel   — OS logo button, opens the ArchMenu popup
//   LayoutDisplayer— active tiling-layout indicator/cycler
//   Workspaces     — numbered workspace dots + scratchpad overlay
//
// All children share `localScale` (screen scale x notch height / reference
// height, set by DynamicSurface) and are
// vertically centered; horizontal positioning is handled by the parent
// notch area, so this Row must NOT center itself (see note below).
Row {
	id: root
	property real localScale: 1.0
	height:  parent.height
	spacing: Math.round(5 * localScale)
	// Note: Do NOT add anchors.centerIn: parent here. TopBar handles that.

	// Filled notch background ends at LayoutDisplayer's right edge;
	// Workspaces sits in the transparent remainder of the notch
	// (SurfaceShape.leftNotchFillWidth).
	// Assumes the parent left-anchors this Row at notchPadding.
	readonly property real filledWidth: Math.round(Theme.notchPadding * localScale)
		+ controlPanel.width + spacing + layoutDisplayer.width
	// Width of the concave flare SurfaceShape draws right of the fill edge;
	// Workspaces starts after it so it never sits on the filled flare.
	property real fillFlare: 0

	// 1. Arch Icon (Power Menu Trigger)
	ControlPanel{
		id: controlPanel
		localScale: parent.localScale
		anchors.verticalCenter: parent.verticalCenter
	}

	// 2. LayoutDisplay
	LayoutDisplayer {
		id: layoutDisplayer
		localScale: parent.localScale
		anchors.verticalCenter: parent.verticalCenter
	}

	// Extra gap so Workspaces clears the fill flare (Row adds `spacing`
	// on both sides of this spacer).
	Item {
		width: Math.max(0, root.fillFlare - root.spacing)
		height: 1
		visible: width > 0
	}

	// 3. Workspaces
	Workspaces {
		localScale: parent.localScale
		anchors.verticalCenter: parent.verticalCenter
	}

}
