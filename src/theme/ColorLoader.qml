/*
 * Brain Shell
 * Copyright (C) 2026 Venkat Saahit Kamu (Brainitech)
 * Copyright (C) 2026 Jacke Luczak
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
import Quickshell.Io
import "../"

// ============================================================
// ColorsLoader — watches <Paths.configDir>/matugen/colors.json
// and exposes parsed color properties.
// ============================================================

QtObject {
    id: root
    
    property bool overrideMode: false

    // ── Parsed colors (with fallbacks matching original palette) ──────────────
    property color background: "#141311"
    property color active:     "#4a473c"
    property color text:       "#f0e5bb"
    property color subtext:    "#d3c9a1"
    property color icon:       "#e6e2dd"
    property color border:     "#ccc6b9"
    property color iconFont:   "#e6e2dd"

    // ── File watcher ──────────────────────────────────────────────────────────
    property var _file: FileView {
        id: colorsFile
        path: Paths.configDir + "/matugen/colors.json"
        watchChanges: true
        onFileChanged: reloadTimer.restart()
        onLoaded: root._parse(colorsFile.text())
    }

    // matugen replaces the file in seven steps; coalesce the change events
    // so a reload never discards a load tha is still in flight.
    property var _reloadTimer: Timer {
        id: reloadTimer
        interval: 100
        onTriggered: colorsFile.reload()
    }

    // ── Parser ────────────────────────────────────────────────────────────────
    function _adjustLightMode() {
        if (!PrefsService.darkMode && !root.overrideMode) {
            root.background = Qt.darker(root.background, 1.12)
            root.border = Qt.rgba(root.text.r, root.text.g, root.text.b, 0.25)
            root.subtext = Qt.rgba(root.text.r, root.text.g, root.text.b, 0.75)
            root.iconFont = root.active
        }
    }

    function _parse(raw) {
        if (!raw || raw.trim() === "") return
        if (root.overrideMode) {
            root._loadOverrides()
            return
        }
        try {
            var obj = JSON.parse(raw)
            if (obj.background) root.background = obj.background
            if (obj.active)     root.active     = obj.active
            if (obj.text)       { root.text = obj.text; root.icon = obj.text }
            if (obj.subtext)    root.subtext    = obj.subtext
            if (obj.border)     root.border     = obj.border
            if (obj.iconFont)   root.iconFont   = obj.iconFont
        } catch (e) {
            // Malformed JSON — keep fallback values
        }
        _adjustLightMode()
    }

    function _loadOverrides() {
        root.background = PrefsService.overrideBg
        root.active     = PrefsService.overrideActive
        root.text       = PrefsService.overrideText
        root.border     = PrefsService.overrideBorder
        root.subtext    = PrefsService.overrideSubtext
        root.icon       = PrefsService.overrideIcon
        root.iconFont   = PrefsService.overrideIconFont
    }
    
    onOverrideModeChanged: {
        if (overrideMode) {
            _loadOverrides()
        } else {
            _parse(colorsFile.text())
        }
    }

    property var _con: Connections {
        target: PrefsService
        function onDarkModeChanged()          { if (!root.overrideMode) root._parse(colorsFile.text()) }
        function onOverrideBgChanged()        { if (root.overrideMode) root._loadOverrides() }
        function onOverrideBorderChanged()    { if (root.overrideMode) root._loadOverrides() }
        function onOverrideActiveChanged()    { if (root.overrideMode) root._loadOverrides() }
        function onOverrideIconFontChanged()  { if (root.overrideMode) root._loadOverrides() }
        function onOverrideTextChanged()      { if (root.overrideMode) root._loadOverrides() }
        function onOverrideSubtextChanged()   { if (root.overrideMode) root._loadOverrides() }
        function onOverrideIconChanged()      { if (root.overrideMode) root._loadOverrides() }
    }
}
