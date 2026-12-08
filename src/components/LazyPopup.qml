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

// Creates its popup the first time `content` becomes the active surface
// content, then keeps it (state, scroll position, close animation). Popups
// that are never opened on a screen are never created there.
Loader {
    property string content: ""
    // The owning window passes its per-screen view of the active content.
    property string activeContent: SurfaceState.activeContent
    property bool _loaded: false
    readonly property bool _wanted: activeContent === content
    // `active` depends only on _loaded (no binding loop with _wanted)
    on_WantedChanged: if (_wanted) _loaded = true
    Component.onCompleted: if (_wanted) _loaded = true
    active: _loaded
}
