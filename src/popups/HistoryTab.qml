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
import QtQuick.Controls
import Quickshell.Io
import "../"

Item {
    id: root
    function grabFocus() { mainList.forceActiveFocus() }
    property real localScale: 1.0

    readonly property var pinned:  ClipboardService.pinned  ?? []
    readonly property var history: ClipboardService.entries ?? []

    // ── Flat unified model ─────────────────────────────────────────────────────
    readonly property var flatModel: {
        var result = []
        var pins   = root.pinned
        var hist   = root.history

        // Build fast-lookup set of pinned previews/texts for O(1) dedup
        var lookup = {}
        for (var k = 0; k < pins.length; k++) {
            if (pins[k].preview) lookup[pins[k].preview] = true
            if (pins[k].text)    lookup[pins[k].text]    = true
        }

        // Pinned section (top)
        for (var pi = 0; pi < pins.length; pi++) {
            result.push({
                kind:     "pinned",
                text:     pins[pi].text    ?? "",
                preview:  pins[pi].preview ?? pins[pi].text ?? "",
                storedId: pins[pi].id      ?? "",
                isImage:  false
            })
        }

        // History section
        for (var hi = 0; hi < hist.length; hi++) {
            var e = hist[hi]
            if (!e.isImage && (lookup[e.preview] || lookup[(e.preview ?? "").trim()])) continue
            result.push({
                kind:    "entry",
                id:      e.id,
                preview: e.preview,
                isImage: e.isImage ?? false
            })
        }

        return result
    }

    Column {
        anchors.fill: parent
        spacing: 0

        // ── Header ─────────────────────────────────────────────────────────────
        Item {
            id: header
            width:  parent.width
            height: Math.round(72 * localScale)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Math.round(3 * localScale)
                text:           "Clipboard"
                font.pixelSize: Math.round(14 * localScale)
                font.weight:    Font.DemiBold
                color:          Theme.text
            }

            // Clear unpinned history button
            Rectangle {
                anchors {
                    right: parent.right
                    top: parent.top
                    rightMargin: Math.round(4 * localScale)
                    topMargin: Math.round(2 * localScale)
                }
                width:  clearRow.implicitWidth + Math.round(14 * localScale)
                height: Math.round(26 * localScale); radius: Math.round(8 * localScale)
                color: clearH.hovered
                    ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.18)
                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                border.color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, clearH.hovered ? 0.38 : 0.12)
                border.width: 1
                Behavior on color        { ColorAnimation { duration: Anim.mediumFast} }
                Behavior on border.color { ColorAnimation { duration: Anim.mediumFast} }

                Row {
                    id: clearRow
                    anchors.centerIn: parent
                    spacing: Math.round(5 * localScale)
                    Text {
                        text: "󰩺"; font.pixelSize: Math.round(12 * localScale)
                        color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.80)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "Clear"; font.pixelSize: Math.round(10 * localScale)
                        color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.80)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                HoverHandler { id: clearH; cursorShape: Qt.PointingHandCursor }
                MouseArea { anchors.fill: parent; onClicked: ClipboardService.wipeHistory() }
            }

            Row {
                anchors {
                    left: parent.left
                    bottom: parent.bottom
                    leftMargin: Math.round(6 * localScale)
                    bottomMargin: Math.round(5 * localScale)
                }
                spacing: Math.round(6 * localScale)

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Max"
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.55)
                    font.pixelSize: Math.round(10 * localScale)
                }

                SpinBox {
                    id: maxItemsSpin
                    from: ClipboardService.minMaxItems
                    to: ClipboardService.maxMaxItems
                    value: ClipboardService.maxItems
                    editable: true
                    stepSize: 1
                    enabled: ClipboardService.retentionReady
                    width: Math.round(76 * localScale)
                    height: Math.round(26 * localScale)
                    onValueModified: ClipboardService.setMaxItems(value)

                    background: Rectangle {
                        radius: Math.round(6 * localScale)
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                        border.width: 1
                        border.color: maxItemsSpin.activeFocus
                            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55)
                            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                    }

                    contentItem: TextInput {
                        text: maxItemsSpin.displayText
                        color: maxItemsSpin.enabled ? Theme.text : Theme.subtext
                        font.pixelSize: Math.round(10 * localScale)
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        readOnly: !maxItemsSpin.editable || !maxItemsSpin.enabled
                        validator: maxItemsSpin.validator
                        inputMethodHints: Qt.ImhDigitsOnly
                        selectByMouse: true
                        onAccepted: {
                            var n = Number(text)
                            if (isFinite(n) && n >= ClipboardService.minMaxItems
                                    && n <= ClipboardService.maxMaxItems) {
                                maxItemsSpin.value = Math.round(n)
                                ClipboardService.setMaxItems(Math.round(n))
                            } else {
                                text = maxItemsSpin.displayText
                            }
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "items"
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.55)
                    font.pixelSize: Math.round(10 * localScale)
                }

                Rectangle {
                    id: untilClearButton
                    property bool selected: ClipboardService.retentionDays === 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(82 * localScale)
                    height: Math.round(26 * localScale)
                    radius: Math.round(6 * localScale)
                    color: selected
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.14)
                        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                    border.width: 1
                    border.color: selected
                        ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.45)
                        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                    Text {
                        anchors.centerIn: parent
                        text: "Until Clear"
                        color: untilClearButton.selected ? Theme.active : Theme.subtext
                        font.pixelSize: Math.round(9 * localScale)
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: ClipboardService.retentionReady
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ClipboardService.toggleRetentionUntilClear()
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Retain"
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.55)
                    font.pixelSize: Math.round(10 * localScale)
                }

                SpinBox {
                    id: retentionSpin
                    from: 1
                    to: ClipboardService.maxRetentionDays
                    value: ClipboardService.lastFiniteRetentionDays
                    editable: true
                    stepSize: 1
                    enabled: ClipboardService.retentionReady
                             && ClipboardService.retentionDays > 0
                    width: Math.round(76 * localScale)
                    height: Math.round(26 * localScale)
                    onValueModified: ClipboardService.setRetentionDays(value)

                    background: Rectangle {
                        radius: Math.round(6 * localScale)
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                        border.width: 1
                        border.color: retentionSpin.activeFocus
                            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55)
                            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                    }

                    contentItem: TextInput {
                        text: retentionSpin.displayText
                        color: retentionSpin.enabled ? Theme.text : Theme.subtext
                        font.pixelSize: Math.round(10 * localScale)
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        readOnly: !retentionSpin.editable || !retentionSpin.enabled
                        validator: retentionSpin.validator
                        inputMethodHints: Qt.ImhDigitsOnly
                        selectByMouse: true
                        onAccepted: {
                            var days = Number(text)
                            if (isFinite(days) && days >= 1 && days <= ClipboardService.maxRetentionDays) {
                                retentionSpin.value = Math.round(days)
                                ClipboardService.setRetentionDays(Math.round(days))
                            } else {
                                text = retentionSpin.displayText
                            }
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "days"
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.55)
                    font.pixelSize: Math.round(10 * localScale)
                }
            }
        }

        // Divider
        Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.07) }

        // ── Content ────────────────────────────────────────────────────────────
        Item {
            width:  parent.width
            height: parent.height - header.height - 1

            // Loading state
            Column {
                anchors.centerIn: parent; spacing: 10
                visible: (ClipboardService.loading ?? false)
                         && root.history.length === 0
                         && root.pinned.length  === 0
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "○"; font.pixelSize: 22; color: Theme.active
                    SequentialAnimation on opacity {
                        running: parent.visible; loops: Animation.Infinite
                        NumberAnimation { to: 0.15; duration: Anim.verySlow}
                        NumberAnimation { to: 1.0;  duration: Anim.verySlow}
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Loading…"; font.pixelSize: 12; color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.25)
                }
            }

            // Empty state
            Column {
                anchors.centerIn: parent; spacing: 10
                visible: !(ClipboardService.loading ?? false)
                         && root.history.length === 0
                         && root.pinned.length  === 0
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "󰅍"; font.pixelSize: 32; color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.08)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Clipboard is empty"; font.pixelSize: 12; color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.20)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Copy something to get started"; font.pixelSize: 10; color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.13)
                }
            }

            // ── List ───────────────────────────────────────────────────────────
            ListView {
                id: mainList
                anchors {
                    fill:         parent
                    topMargin:    6
                    leftMargin:   2
                    rightMargin:  12
                    bottomMargin: 4
                }
                clip:                true
                spacing:             4
                boundsBehavior:      Flickable.StopAtBounds
                visible:             root.flatModel.length > 0
                model:               root.flatModel
                focus:               true
                keyNavigationEnabled: true
                keyNavigationWraps:  true

                // Point to the detached scrollbar below
                ScrollBar.vertical: vbar

                // Smooth repositioning when items are removed
                displaced: Transition {
                    NumberAnimation { property: "y"; duration: Anim.normal; easing.type: Anim.outCubic; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod}
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        SurfaceState.close()
                        event.accepted = true
                        return
                    }
                    var item = root.flatModel[mainList.currentIndex]
                    if (!item) return
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        if (item.kind === "pinned")
                            ClipboardService.copyText(item.text || item.preview)
                        else
                            ClipboardService.copyEntry(item.id)
                        SurfaceState.close()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                        if (mainList.currentItem) mainList.currentItem.deleteRow()
                        event.accepted = true
                    } else if (event.key === Qt.Key_P) {
                        if (mainList.currentItem && !item.isImage) mainList.currentItem.togglePin()
                        event.accepted = true
                    }
                }

                delegate: ClipRow {
                    required property var modelData
                    required property int index
                    width: mainList.width - 4

                    highlighted: index === mainList.currentIndex
                    isPinned:    modelData.kind === "pinned"
                    entryId:     modelData.kind === "pinned" ? (modelData.storedId ?? "") : (modelData.id ?? "")
                    previewText: modelData.preview ?? ""
                    fullText:    modelData.kind === "pinned" ? (modelData.text ?? "") : ""
                    isImage:     modelData.isImage ?? false
                }
            }

            // ── External Scrollbar placed at the absolute edge ────────────────
            ScrollBar {
                id: vbar
                anchors {
                    top:    parent.top
                    bottom: parent.bottom
                    right:  parent.right
                    topMargin: 6
                    bottomMargin: 4
                }
                policy: ScrollBar.AsNeeded
                contentItem: Rectangle {
                    implicitWidth:  4
                    implicitHeight: 10
                    radius:         2
                    color:          Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
                }
            }
        }
    }


// ── ClipRow ────────────────────────────────────────────────────────────────────
component ClipRow: Item {
    id: row

    // ── Click/Double-click: copy + close popup ───────────────
    MouseArea {
        anchors.fill: parent
        propagateComposedEvents: true
        onClicked: (mouse) => {
            if (row.isPinned) ClipboardService.copyText(row.fullText || row.previewText)
            else             ClipboardService.copyEntry(row.entryId)
            SurfaceState.close()
            mouse.accepted = true
        }
        onDoubleClicked: (mouse) => {
            if (row.isPinned) ClipboardService.copyText(row.fullText || row.previewText)
            else             ClipboardService.copyEntry(row.entryId)
            SurfaceState.close()
            mouse.accepted = true
        }
    }


    property bool   isPinned:    false
    property bool   highlighted: false
    property string entryId:     ""   // cliphist row id (for history) or storedId (for pinned)
    property string previewText: ""   // cliphist list preview string
    property string fullText:    ""   // full decoded text (pinned items only)
    property bool   isImage:     false

    function deleteRow() {
        row._removing = true
        delayedAction.isPinned = row.isPinned
        delayedAction.entryId  = row.entryId
        delayedAction.fullText = row.fullText
        delayedAction.restart()
    }

    function togglePin() {
        if (row.isPinned) ClipboardService.unpinById(row.entryId, row.fullText)
        else              ClipboardService.pinEntry(row.entryId, row.previewText)
    }

    // Image preview: decoded once per entry id into the per-user runtime dir
    // (0700) and reused while the file exists. $1 = dir, $2 = cliphist id.
    property string _imgPath: ""

    property var _imgDecodeProc: Process {
        command: []
        running: false
        onExited: function(code) {
            if (code === 0) row._imgPath = Paths.runtimeDir + "/clip_prev_" + row.entryId
        }
    }

    Component.onCompleted: {
        if (row.isImage && /^\d+$/.test(row.entryId)) {
            _imgDecodeProc.command = ["bash", "-c",
                "mkdir -p -m 700 \"$1\" || exit 1; " +
                "[ -s \"$1/clip_prev_$2\" ] || cliphist decode \"$2\" > \"$1/clip_prev_$2\" 2>/dev/null",
                "_", Paths.runtimeDir, row.entryId]
            _imgDecodeProc.running = true
        }
    }

    // Collapse height to zero for animated removal
    property bool _removing: false

    height:  _removing ? 0 : (card.height + 2)
    opacity: _removing ? 0 : 1
    clip: true

    Behavior on height  { NumberAnimation { duration: Anim.normal; easing.type: Anim.inCubic} }
    Behavior on opacity { NumberAnimation { duration: Anim.mediumFast} }

    // ── Card ──────────────────────────────────────────────────────────────────
    Rectangle {
        id: card
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1 }

        height: Math.max(row.isImage ? 66 : 42, innerRow.height + 18)
        radius: 9

        color: row.isPinned
            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, (rHov.hovered || row.highlighted) ? 0.10 : 0.055)
            : (rHov.hovered || row.highlighted) ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.065) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.024)

        border.color: row.isPinned
            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, (rHov.hovered || row.highlighted) ? 0.30 : 0.18)
            : row.highlighted
                ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.50)
                : rHov.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.13) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.065)
        border.width: 1

        Behavior on color        { ColorAnimation { duration: Anim.color} }
        Behavior on border.color { ColorAnimation { duration: Anim.color} }

        // ── Inner layout ──────────────────────────────────────────────────────
        Row {
            id: innerRow
            anchors {
                left:           parent.left;  leftMargin:  10
                right:          parent.right; rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            spacing: 8
            height: Math.max(row.isImage ? 56 : 22, previewLabel.implicitHeight)

            // Left: image thumbnail -OR- text glyph
            Item {
                id:     leftSlot
                width:  row.isImage ? 74 : 18
                height: innerRow.height
                anchors.verticalCenter: parent.verticalCenter

                // ── Image thumbnail ───────────────────────────────────────────
                Rectangle {
                    visible: row.isImage
                    anchors {
                        left: parent.left; top: parent.top
                        bottom: parent.bottom; right: parent.right
                        rightMargin: 6
                    }
                    radius: 6
                    color:  Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                    clip:   true

                    Image {
                        id: thumbImg
                        anchors.fill: parent
                        source:   row._imgPath !== "" ? ("file://" + row._imgPath) : ""
                        fillMode: Image.PreserveAspectCrop
                        smooth:   true
                        asynchronous: true
                        opacity: thumbImg.status === Image.Ready ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: Anim.mediumSlow; easing.type: Anim.outCubic; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod} }
                    }

                    // Placeholder while loading / no path yet
                    Item {
                        anchors.fill: parent
                        visible: thumbImg.status !== Image.Ready

                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(Theme.text.r,Theme.text.g,Theme.text.b,0.03)
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "🖼"; font.pixelSize: 18; opacity: 0.22
                        }
                    }
                }

                // ── Text icon glyph ───────────────────────────────────────────
                Text {
                    visible: !row.isImage
                    anchors.verticalCenter: parent.verticalCenter
                    text:           "󰅍"
                    font.pixelSize: 12
                    color:          Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
                }
            }

            // ── Preview text / image label ─────────────────────────────────────
            Text {
                id: previewLabel
                width: innerRow.width
                       - leftSlot.width
                       - actionsRow.implicitWidth
                       - innerRow.spacing * 2
                       - 2
                anchors.verticalCenter: parent.verticalCenter

                text: row.isImage ? "Image" : row.previewText
                font.pixelSize:   12
                color: row.isImage
                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.28)
                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.78)
                font.italic:      row.isImage
                elide:            Text.ElideRight
                maximumLineCount: 2
                wrapMode:         Text.WordWrap
            }

            // ── Action buttons (appear on hover) ──────────────────────────────
            Row {
                id: actionsRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                opacity: rHov.hovered || row.highlighted ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Anim.mediumFast} }

                // Copy
                ActionBtn {
                    icon: "󰆏"
                    onClicked: {
                        if (row.isPinned) ClipboardService.copyText(row.fullText || row.previewText)
                        else             ClipboardService.copyEntry(row.entryId)
                        SurfaceState.close()
                    }
                }

                // Pin / Unpin  (hidden for image entries — images can't be pinned)
                ActionBtn {
                    icon:    row.isPinned ? "󰐄" : "󰐃"
                    active:  row.isPinned
                    visible: !row.isImage
                    onClicked: {
                        if (row.isPinned)
                            ClipboardService.unpinById(row.entryId, row.fullText)
                        else
                            ClipboardService.pinEntry(row.entryId, row.previewText)
                    }
                }

                // Delete / fully remove
                ActionBtn {
                    icon:   "󰩺"
                    danger: true
                    onClicked: {
                        row._removing = true
                        delayedAction.isPinned = row.isPinned
                        delayedAction.entryId  = row.entryId
                        delayedAction.fullText = row.fullText
                        delayedAction.restart()
                    }
                }
            }
        }

        // ── Pin badge: small circle in the top-right corner ───────────────────
        Rectangle {
            visible: row.isPinned
            anchors { top: parent.top; right: parent.right; topMargin: 5; rightMargin: 4 }
            width: 18; height: 18; radius: 8
            color: Theme.active

            Text {
                anchors.centerIn: parent
                text: " 󰐃"; font.pixelSize: 8; font.weight: Font.Bold
                color: Qt.rgba(0, 0, 0, 0.65)
            }

            scale: row.isPinned ? 1.0 : 0.0
            Behavior on scale { NumberAnimation { duration: Anim.normal; easing.type: Anim.outBack} }
        }
    }

    HoverHandler { id: rHov }



    // Fires after the collapse animation completes so the list reflows smoothly
    Timer {
        id: delayedAction
        property bool   isPinned: false
        property string entryId:  ""
        property string fullText: ""
        interval: 220
        onTriggered: {
            if (isPinned) {
                // Remove from pin list by stored id — the row index would be
                // stale by the time this fires (pins may have been added or
                // removed in the meantime).
                ClipboardService.unpinById(entryId, fullText)
                if (entryId !== "") ClipboardService.deleteEntry(entryId)
            } else {
                if (entryId !== "") ClipboardService.deleteEntry(entryId)
            }
        }
    }
}


// ── ActionBtn ──────────────────────────────────────────────────────────────────
component ActionBtn: Rectangle {
    id: ab
    property string icon:   ""
    property bool   active: false
    property bool   danger: false
    signal clicked()

    width: 26; height: 26; radius: 7

    color: ab.danger
        ? (aH.hovered ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.20) : "transparent")
        : ab.active
            ? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.22)
            : (aH.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.11) : "transparent")

    Behavior on color { ColorAnimation { duration: Anim.color} }

    // Subtle scale-up on hover
    transform: Scale {
        origin.x: 13; origin.y: 13
        xScale: aH.hovered ? 1.10 : 1.0
        yScale: aH.hovered ? 1.10 : 1.0
        Behavior on xScale { NumberAnimation { duration: Anim.color; easing.type: Anim.outCubic; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod} }
        Behavior on yScale { NumberAnimation { duration: Anim.color; easing.type: Anim.outCubic; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod} }
    }

    Text {
        anchors.centerIn: parent
        text:           ab.icon
        font.pixelSize: 13
        color: ab.danger
            ? (aH.hovered ? Theme.error : Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.50))
            : ab.active
                ? Theme.active
                : (aH.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.88) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.38))
        Behavior on color { ColorAnimation { duration: Anim.color} }
    }

    HoverHandler { id: aH; cursorShape: Qt.PointingHandCursor }
    MouseArea    { anchors.fill: parent; onClicked: ab.clicked() }
}
}
