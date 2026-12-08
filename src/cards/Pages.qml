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

pragma Singleton
import QtQuick

// Dashboard page (future "Card") registry — the single place that knows
// which pages exist. Dashboard tabs, page widths, IPC targets, the default
// tab preference and the keybind defaults all derive from this list.
//
//   id     — stable page id (Popups.dashboardPage, prefs, Card folder name)
//   ipc    — IPC target toggling the page (public API used by keybinds)
//   label  — tab label; legacy value of the default-tab preference
//   width  — content width in px at localScale 1
//   pinned — cannot be disabled once Cards can be toggled (Config)
QtObject {
    id: root

    readonly property var list: [
        { id: "home",     ipc: "dashboard-home",     icon: "󰋜", label: "Home",   width: 900, pinned: false },
        { id: "stats",    ipc: "dashboard-stats",    icon: "󰻠", label: "System", width: 900, pinned: false },
        { id: "kanban",   ipc: "dashboard-kanban",   icon: "󰄬", label: "Tasks",  width: 900, pinned: false },
        { id: "config",   ipc: "dashboard-config",   icon: "󰒓", label: "Config", width: 900, pinned: true  }
    ]

    readonly property string defaultId: "home"

    readonly property var ids:    list.map(function(p) { return p.id })
    readonly property var labels: list.map(function(p) { return p.label })
    // TabSwitcher model
    readonly property var tabs:   list.map(function(p) { return { key: p.id, icon: p.icon, label: p.label } })

    function indexOf(id) { return root.ids.indexOf(id) }
    function byId(id)    { var i = root.indexOf(id); return i >= 0 ? root.list[i] : null }
    function widthOf(id) { var p = root.byId(id); return p ? p.width : 900 }
    function labelOf(id) { var p = root.byId(id); return p ? p.label : "" }

    // Default-tab preference: accepts a page id (current format) or a tab
    // label (older prefs stored "System", "Tasks", ...).
    function fromPref(value) {
        if (root.indexOf(value) >= 0) return value
        var i = root.labels.indexOf(value)
        return i >= 0 ? root.list[i].id : root.defaultId
    }
    function idOfLabel(label) {
        var i = root.labels.indexOf(label)
        return i >= 0 ? root.list[i].id : root.defaultId
    }
}
