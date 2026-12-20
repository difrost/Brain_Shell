/*
 * Brain Shell
 * Copyright (C) 2026 Venkat Saahit Kamu (Brainitech)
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
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../../components"
import "../../"

// SysTray — StatusNotifier (AppIndicator) host in the right notch.
//
// Shows up to `maxVisibleItems` (PrefsService.trayMaxVisibleItems by default)
// icons directly in the notch. When more items exist than the threshold, the
// remaining items collapse behind the tray toggle button:
//   • "inline" (default): extra icons expand horizontally inside the right notch.
//   • "dropdown": extra icons open in a vertical PopupWindow list with labels.
// Setting `maxVisibleItems` to 0 collapses every item behind the toggle button.
//
// Left-click activates the item (or opens its menu when `onlyMenu` is set);
// right-click opens a shared context-menu PopupWindow driven by QsMenuOpener.
// HyprlandFocusGrab dismisses open popups when focus leaves, and any shell
// popup opening (Popups.anyOpen) closes open popups.
RowLayout {
    id: root
    property real localScale: 1.0
    property int maxVisibleItems: PrefsService.trayMaxVisibleItems
    property string overflowMode: PrefsService.trayOverflowMode

    readonly property bool isDropdownMode: overflowMode === "dropdown"
    readonly property var allItems: SystemTray.items.values
    readonly property int clampedMax: Math.max(0, maxVisibleItems)
    readonly property var visibleItems: allItems.slice(0, clampedMax)
    readonly property var overflowItems: allItems.slice(clampedMax)
    readonly property bool hasOverflow: overflowItems.length > 0

    spacing: Math.round(4 * localScale)
    visible: allItems.length > 0

    property bool overflowOpen: false
    property var activeMenuItem: null

    // Backing state kept alive while the context menu fades out.
    property var _menuItem: null
    property Item _menuAnchor: null
    property bool _menuFromPopup: false
    property bool _menuInOverflowBucket: false

    // Pending app to focus after left-click activation.
    property var _pendingFocusArgs: []

    function itemLabel(item) {
        if (!item) return ""
        if (item.tooltipTitle && item.tooltipTitle !== "") return item.tooltipTitle
        if (item.title && item.title !== "") return item.title
        if (item.id && item.id !== "") return item.id
        return "Application"
    }

    function closeMenu() {
        root.activeMenuItem = null
    }

    function closeAll() {
        root.activeMenuItem = null
        root.overflowOpen = false
    }

    function toggleMenu(item, anchorItem, fromPopup, inOverflowBucket) {
        if (!item || !item.hasMenu || !item.menu) return
        if (root.activeMenuItem === item) {
            root.closeMenu()
            return
        }
        if (root.isDropdownMode && !fromPopup) {
            root.overflowOpen = false
        }
        root._menuItem = item
        root._menuAnchor = anchorItem
        root._menuFromPopup = fromPopup
        root._menuInOverflowBucket = inOverflowBucket
        root.activeMenuItem = item
    }

    function activateItem(item, anchorItem, fromPopup, inOverflowBucket) {
        if (!item) return
        if (item.onlyMenu && item.hasMenu && item.menu) {
            root.toggleMenu(item, anchorItem, fromPopup, inOverflowBucket)
            return
        }
        item.activate()
        root._pendingFocusArgs = [item.id || "", item.title || ""]
        focusProc.restart()
        root.closeMenu()
        if (root.isDropdownMode) {
            root.overflowOpen = false
        }
    }

    onIsDropdownModeChanged: root.closeAll()

    onHasOverflowChanged: {
        if (!hasOverflow) {
            root.overflowOpen = false
        }
    }

    onClampedMaxChanged: {
        if (root.activeMenuItem !== null) {
            var stillInBucket = root._menuInOverflowBucket
                                ? root.overflowItems.indexOf(root.activeMenuItem) !== -1
                                : root.visibleItems.indexOf(root.activeMenuItem) !== -1
            if (!stillInBucket) {
                root.closeMenu()
            }
        }
    }

    onAllItemsChanged: {
        if (root.allItems.length === 0) {
            root.closeAll()
            return
        }
        if (root.activeMenuItem !== null && root.allItems.indexOf(root.activeMenuItem) === -1) {
            root.closeMenu()
        }
        if (root._menuItem !== null && root.allItems.indexOf(root._menuItem) === -1) {
            root._menuItem = null
        }
    }

    onOverflowOpenChanged: {
        if (overflowOpen) {
            if (root.isDropdownMode) {
                Popups.closeAll()
            }
        } else if (root._menuInOverflowBucket) {
            root.closeMenu()
        }
    }

    onActiveMenuItemChanged: {
        if (activeMenuItem !== null) {
            Popups.closeAll()
        }
    }

    Connections {
        target: Popups
        function onAnyOpenChanged() {
            if (Popups.anyOpen) {
                root.closeMenu()
                if (root.isDropdownMode) {
                    root.overflowOpen = false
                }
            }
        }
    }

    // After activating, focus the app's window (Lua dispatchers via
    // HyprService); short delay so a freshly shown window exists.
    Timer {
        id: focusProc
        interval: 150
        onTriggered: HyprService.focusAppWindow(root._pendingFocusArgs)
    }

    component TrayIcon: Image {
        id: iconImg
        property var trayItem: null
        property int iconSize: Math.round(16 * root.localScale)

        width: iconSize
        height: iconSize
        sourceSize.width: iconSize
        sourceSize.height: iconSize
        smooth: true

        // trayItem.icon is "" when the item exposes neither IconName nor
        // IconPixmap; a name missing from the theme fails to load. Both fall
        // back to a generic application icon.
        readonly property string fallbackIcon:
            Quickshell.iconPath("application-x-executable", true) || Quickshell.iconPath("image-missing")
        property bool failed: false

        source: (!failed && trayItem && trayItem.icon && trayItem.icon !== "") ? trayItem.icon : fallbackIcon
        onTrayItemChanged: failed = false
        onStatusChanged: if (status === Image.Error && source !== fallbackIcon) failed = true

        Connections {
            target: iconImg.trayItem
            ignoreUnknownSignals: true
            function onIconChanged() { iconImg.failed = false }
        }
    }

    component TrayIconBtn: Item {
        id: iconBtn
        required property var modelData
        property bool inOverflowBucket: false

        width: Math.round(26 * root.localScale)
        height: Math.round(26 * root.localScale)

        readonly property bool isMenuOpen: root.activeMenuItem === modelData

        Rectangle {
            anchors.fill: parent
            radius: Math.round(6 * root.localScale)
            color: iconHover.hovered || iconBtn.isMenuOpen
                   ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                   : "transparent"
        }

        TrayIcon {
            anchors.centerIn: parent
            trayItem: iconBtn.modelData
        }

        HoverHandler {
            id: iconHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onTapped: (eventPoint, button) => {
                if (button === Qt.LeftButton) {
                    root.activateItem(iconBtn.modelData, iconBtn, false, iconBtn.inOverflowBucket)
                } else if (button === Qt.RightButton) {
                    root.toggleMenu(iconBtn.modelData, iconBtn, false, iconBtn.inOverflowBucket)
                }
            }
        }
    }

    // ── Inline overflow icons (default "inline" mode) ─────────────────────────
    Item {
        id: inlineOverflowView
        Layout.alignment: Qt.AlignVCenter
        readonly property bool expanded: root.overflowOpen && !root.isDropdownMode && root.hasOverflow

        visible: Layout.preferredWidth > 0
        opacity: expanded ? 1 : 0
        clip: true
        Layout.preferredWidth: expanded ? inlineOverflowRow.implicitWidth : 0
        Layout.preferredHeight: Math.round(26 * root.localScale)

        Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.outCubic } }
        Behavior on Layout.preferredWidth { NumberAnimation { duration: Anim.transition; easing.type: Anim.outCubic } }

        Row {
            id: inlineOverflowRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Math.round(4 * root.localScale)

            Repeater {
                model: root.isDropdownMode ? [] : root.overflowItems

                delegate: TrayIconBtn {
                    inOverflowBucket: true
                }
            }
        }
    }

    // ── Always-visible inline tray icons (up to maxVisibleItems) ──────────────
    Row {
        id: inlineRow
        Layout.alignment: Qt.AlignVCenter
        visible: root.visibleItems.length > 0
        spacing: Math.round(4 * root.localScale)

        Repeater {
            model: root.visibleItems

            delegate: TrayIconBtn {
                inOverflowBucket: false
            }
        }
    }

    // ── Overflow toggle button ────────────────────────────────────────────────
    IconBtn {
        id: toggleBtn
        visible: root.hasOverflow
        localScale: root.localScale
        Layout.alignment: Qt.AlignVCenter
        text: root.overflowOpen ? "" : ""
        onClicked: root.overflowOpen = !root.overflowOpen
    }

    // ── Overflow list popup (optional "dropdown" mode) ────────────────────────
    HyprlandFocusGrab {
        id: overflowGrab
        windows: [overflowPopup, root.QsWindow.window]
        active: root.isDropdownMode && root.overflowOpen && root.activeMenuItem === null
        onCleared: root.overflowOpen = false
    }

    PopupWindow {
        id: overflowPopup
        visible: overflowBg.opacity > 0
        color: "transparent"

        anchor.item: toggleBtn
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.top: Math.round(Math.max(0, (Theme.notchHeightRight * root.localScale - toggleBtn.height) / 2))

        readonly property int pad: Math.round(8 * root.localScale)
        readonly property int rowHeight: Math.round(30 * root.localScale)
        readonly property int maxVisibleRows: 8

        implicitWidth: Math.round(210 * root.localScale)
        implicitHeight: Math.min(overflowCol.implicitHeight, maxVisibleRows * rowHeight) + pad * 2

        Rectangle {
            id: overflowBg
            anchors.fill: parent
            color: Theme.background
            radius: Theme.cornerRadius

            opacity: root.isDropdownMode && root.overflowOpen ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: Anim.transition
                    easing.type: Anim.globalCurve
                    easing.overshoot: Anim.globalOvershoot
                    easing.amplitude: Anim.globalAmplitude
                    easing.period: Anim.globalPeriod
                }
            }

            // Flatten top corners to merge seamlessly with the top bar notch style
            Rectangle {
                width: parent.width
                height: Theme.cornerRadius
                color: Theme.background
                anchors.top: parent.top
            }

            Flickable {
                id: overflowFlick
                anchors.fill: parent
                anchors.margins: overflowPopup.pad
                contentWidth: width
                contentHeight: overflowCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: overflowCol
                    width: overflowFlick.width

                    Repeater {
                        model: root.isDropdownMode ? root.overflowItems : []

                        delegate: Item {
                            id: overflowRow
                            required property var modelData
                            width: overflowCol.width
                            height: overflowPopup.rowHeight

                            readonly property bool isMenuOpen: root.activeMenuItem === modelData

                            Rectangle {
                                anchors.fill: parent
                                radius: Math.round(6 * root.localScale)
                                color: rowHover.hovered || overflowRow.isMenuOpen
                                       ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                       : "transparent"
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Math.round(8 * root.localScale)
                                anchors.rightMargin: Math.round(8 * root.localScale)
                                spacing: Math.round(8 * root.localScale)

                                TrayIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    trayItem: overflowRow.modelData
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: root.itemLabel(overflowRow.modelData)
                                    color: Theme.text
                                    font.pixelSize: Math.round(12 * root.localScale)
                                    elide: Text.ElideRight
                                }
                            }

                            HoverHandler {
                                id: rowHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onTapped: (eventPoint, button) => {
                                    if (button === Qt.LeftButton) {
                                        root.activateItem(overflowRow.modelData, overflowRow, true, true)
                                    } else if (button === Qt.RightButton) {
                                        root.toggleMenu(overflowRow.modelData, overflowRow, true, true)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Shared context menu popup ─────────────────────────────────────────────
    QsMenuOpener {
        id: menuOpener
        menu: root._menuItem ? root._menuItem.menu : null
    }

    HyprlandFocusGrab {
        id: menuGrab
        windows: root._menuFromPopup
                 ? [contextMenuPopup, overflowPopup, root.QsWindow.window]
                 : [contextMenuPopup, root.QsWindow.window]
        active: root.activeMenuItem !== null
        onCleared: {
            root.closeMenu()
            if (root._menuFromPopup) {
                root.overflowOpen = false
            }
        }
    }

    PopupWindow {
        id: contextMenuPopup
        visible: menuBg.opacity > 0 && root._menuAnchor !== null
        color: "transparent"

        onVisibleChanged: {
            if (!visible && root.activeMenuItem === null) {
                root._menuAnchor = null
                root._menuItem = null
            }
        }

        anchor.item: root._menuAnchor
        anchor.edges: root._menuFromPopup ? (Edges.Top | Edges.Left) : (Edges.Bottom | Edges.Right)
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.top: root._menuFromPopup ? 0 : Math.round(Math.max(0, (Theme.notchHeightRight * root.localScale - (root._menuAnchor ? root._menuAnchor.height : 0)) / 2))

        readonly property int pad: Math.round(8 * root.localScale)
        readonly property int minMenuWidth: Math.round(150 * root.localScale)
        readonly property int maxMenuWidth: Math.round(320 * root.localScale)
        readonly property int maxMenuHeight: Math.round(420 * root.localScale)

        implicitWidth: Math.max(minMenuWidth, Math.min(maxMenuWidth, menuCol.maxItemWidth + pad * 2))
        implicitHeight: Math.min(maxMenuHeight, menuCol.implicitHeight) + pad * 2

        Rectangle {
            id: menuBg
            anchors.fill: parent
            color: Theme.background
            radius: Theme.cornerRadius

            opacity: root.activeMenuItem !== null ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: Anim.transition
                    easing.type: Anim.globalCurve
                    easing.overshoot: Anim.globalOvershoot
                    easing.amplitude: Anim.globalAmplitude
                    easing.period: Anim.globalPeriod
                }
            }

            // Flatten top corners to merge seamlessly with the top bar notch
            // style when anchored below an inline icon.
            Rectangle {
                visible: !root._menuFromPopup
                width: parent.width
                height: Theme.cornerRadius
                color: Theme.background
                anchors.top: parent.top
            }

            Flickable {
                id: menuFlick
                anchors.fill: parent
                anchors.margins: contextMenuPopup.pad
                contentWidth: width
                contentHeight: menuCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: menuCol
                    width: menuFlick.width
                    property real maxItemWidth: 0

                    function recomputeWidth() {
                        var maxW = 0
                        for (var i = 0; i < menuRepeater.count; i++) {
                            var it = menuRepeater.itemAt(i)
                            if (it && it.naturalWidth > maxW) maxW = it.naturalWidth
                        }
                        maxItemWidth = maxW
                    }

                    Repeater {
                        id: menuRepeater
                        model: menuOpener.children
                        onCountChanged: Qt.callLater(menuCol.recomputeWidth)

                        delegate: Rectangle {
                            id: menuRow
                            required property var modelData
                            readonly property bool isSep: modelData.isSeparator
                            readonly property bool itemEnabled: modelData.enabled !== false
                            readonly property real naturalWidth: isSep ? 0 : menuText.implicitWidth + Math.round(16 * root.localScale)
                            onNaturalWidthChanged: Qt.callLater(menuCol.recomputeWidth)

                            width: menuCol.width
                            height: isSep ? Math.round(9 * root.localScale) : Math.round(30 * root.localScale)
                            color: itemHover.hovered && !isSep && itemEnabled ? Theme.active : "transparent"
                            radius: Math.round(4 * root.localScale)

                            Rectangle {
                                visible: menuRow.isSep
                                width: parent.width - Math.round(16 * root.localScale)
                                height: Math.round(1 * root.localScale)
                                color: Theme.border
                                anchors.centerIn: parent
                            }

                            Text {
                                id: menuText
                                visible: !menuRow.isSep
                                text: menuRow.modelData.text || ""
                                color: menuRow.itemEnabled
                                       ? (itemHover.hovered ? Theme.background : Theme.text)
                                       : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.4)
                                font.pixelSize: Math.round(12 * root.localScale)
                                elide: Text.ElideRight
                                width: Math.min(implicitWidth, menuRow.width - Math.round(16 * root.localScale))
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: Math.round(8 * root.localScale)
                            }

                            HoverHandler {
                                id: itemHover
                                enabled: !menuRow.isSep && menuRow.itemEnabled
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                enabled: !menuRow.isSep && menuRow.itemEnabled
                                onTapped: {
                                    menuRow.modelData.triggered()
                                    root.closeMenu()
                                    if (root._menuFromPopup) {
                                        root.overflowOpen = false
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
