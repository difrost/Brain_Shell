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

pragma Singleton
import QtQuick
import "../"

QtObject {
    id: root
    property bool _ignoreDefaultTab: false
    property var activeExpandedButton: null

    // ── Per-popup open state ───────────────────────────────────────────────────
    readonly property bool audioOpen: SurfaceState.activeContent === "audio"
    onAudioOpenChanged: {
        if (!audioOpen) {
            _ignoreDefaultTab = false
        }
        if (audioOpen && !_ignoreDefaultTab) {
            let opt = PrefsService.defaultAudioTab
            if (opt === "Input") audioPage = "input"
            else if (opt === "Mixers") audioPage = "mixer"
            else audioPage = "output"
        }
    }
    
    readonly property bool networkOpen: SurfaceState.activeContent === "network"
    readonly property bool batteryOpen: SurfaceState.activeContent === "battery"
    readonly property bool notificationsOpen: SurfaceState.activeContent === "notifications"
    readonly property bool archMenuOpen: SurfaceState.activeContent === "archMenu"
    readonly property bool dashboardOpen: SurfaceState.activeContent === "dashboard"
    onDashboardOpenChanged: {
        if (!dashboardOpen && activeExpandedButton) {
            activeExpandedButton.expanded = false
            activeExpandedButton = null
        }
        if (!dashboardOpen) {
            _ignoreDefaultTab = false
        }
        if (dashboardOpen && !_ignoreDefaultTab) {
            dashboardPage = Pages.fromPref(PrefsService.defaultDashboardTab)
        }
    }
    
    readonly property bool wallpaperOpen: SurfaceState.activeContent === "wallpaper"
    property bool notificationToastOpen: false
    readonly property bool quickOpen: SurfaceState.activeContent === "quick"
    readonly property bool clipboardOpen: SurfaceState.activeContent === "clipboard"
    property bool colorPickerActive: false
    property bool miniPlayerOpen: false
    
    // ── Per-popup pinned state (ignores hover-leave) ──────────────────────────
    property bool audioPinned:         false
    property bool networkPinned:       false
    property bool notificationsPinned: false
    property bool archMenuPinned:      false
    property bool dashboardPinned:     false
    property bool wallpaperPinned:     false
    property bool quickPinned:         false
    property bool clipboardPinned:     false

    // ── Dashboard — per-page state ───────────────────────────────────────────
    property int    dashboardPageWidth: 900
    property string dashboardPage:      "home"
    property bool   tasksInteractionActive: false

    // ── Input & Modal Interaction Shielding ───────────────────────────────────
    property bool   isInputFocused: false
    readonly property bool isInputActive: isInputFocused || tasksInteractionActive || colorPickerActive

    // ── Audio popup — per-page state ─────────────────────────────────────────
    property string audioPage: "output"

    // ── Network popup — per-page content (string key) ─────────────────────────
    property string networkPage: "wifi"

    // ── Per-popup trigger hover state ─────────────────────────────────────────
    property bool archMenuTriggerHovered:      false
    property bool audioTriggerHovered:         false
    property bool networkTriggerHovered:       false
    property bool notificationsTriggerHovered: false
    property bool wallpaperTriggerHovered:     false
    property bool quickTriggerHovered:         false
    property bool dashboardTriggerHovered:     false
    property bool clipboardTriggerHovered:     false

    // ── Hover allowance settings ──────────────────────────────────────────────
    property bool audioAllowHover:         PrefsService.globalHoverMode && PrefsService.hoverAudio
    property bool archMenuAllowHover:      PrefsService.globalHoverMode && PrefsService.hoverArchMenu
    property bool wallpaperAllowHover:     PrefsService.globalHoverMode && PrefsService.hoverWallpaper
    property bool clipboardAllowHover:     PrefsService.globalHoverMode && PrefsService.hoverClipboard
    property bool notificationsAllowHover: PrefsService.globalHoverMode && PrefsService.hoverNotifications
    property bool quickAllowHover:         PrefsService.globalHoverMode && PrefsService.hoverQuick
    property bool dashboardAllowHover:     PrefsService.globalHoverMode && PrefsService.hoverDashboard
    property bool networkAllowHover:     PrefsService.globalHoverMode && PrefsService.hoverNetwork

    // ── Universal popup behavior settings ─────────────────────────────────────
    property int  slideDuration:   Anim.transition
    property int  hoverCloseDelay: PrefsService.hoverCloseDelay          // delay after hover leaves before closing
    property int  hoverOpenDelay:  PrefsService.hoverOpenDelay           // delay before hover opens

    // ── Confirm dialog ────────────────────────────────────────────────────────
    property bool   confirmOpen:    false
    property string confirmTitle:   ""
    property string confirmMessage: ""
    property string confirmLabel:   "Confirm"
    property string confirmAction:  ""
    property string confirmCancelLabel: "Cancel"
    property string confirmGfxMode: ""
    property bool   confirmRunning: false

    function showConfirm(title, message, label, action, gfxMode, cancelLabel) {
        confirmTitle   = title
        confirmMessage = message
        confirmLabel   = label
        confirmAction  = action
        confirmGfxMode = gfxMode ?? ""
        confirmCancelLabel = cancelLabel ?? "Cancel"
        closeAll()
        confirmOpen    = true
    }

    function cancelConfirm() {
        confirmOpen    = false
        confirmAction  = ""
        confirmGfxMode = ""
    }

    // ── Global state ──────────────────────────────────────────────────────────
    signal actionConfirmed(string action)

    readonly property bool anyOpen: audioOpen || networkOpen || batteryOpen
                                    || notificationsOpen || archMenuOpen
                                    || dashboardOpen || wallpaperOpen || quickOpen
                                    || clipboardOpen

    // ── Popup registry ────────────────────────────────────────────────────────
    // One entry per pinnable popup: the surface it opens on and, for tabbed
    // popups, the property holding its page. Each key also names the
    // <key>Open / <key>Pinned / <key>TriggerHovered / <key>AllowHover
    // properties above, which views keep binding to.
    readonly property var registry: ({
        dashboard:     { surface: "top",          pageProp: "dashboardPage" },
        audio:         { surface: "rightCenter",  pageProp: "audioPage" },
        network:       { surface: "right",        pageProp: "networkPage" },
        notifications: { surface: "right" },
        clipboard:     { surface: "bottomRight" },
        wallpaper:     { surface: "bottomCenter" },
        archMenu:      { surface: "leftCenter" },
        quick:         { surface: "rightCenter" }
    })

    // Priority when several hover triggers are active at once.
    readonly property var hoverOrder: ["dashboard", "archMenu", "audio", "network", "notifications", "wallpaper", "quick", "clipboard"]

    function isPopup(content)        { return root.registry[content] !== undefined }
    function triggerHovered(content) { return root.isPopup(content) && root[content + "TriggerHovered"] === true }
    readonly property bool anyTriggerHovered: {
        for (var i = 0; i < root.hoverOrder.length; i++)
            if (root[root.hoverOrder[i] + "TriggerHovered"]) return true
        return false
    }
    // Popup a hover should open now (first hovered trigger that allows hover), or "".
    function hoverTarget() {
        for (var i = 0; i < root.hoverOrder.length; i++) {
            var c = root.hoverOrder[i]
            if (root.triggerHovered(c) && root.allowHover(c)) return c
        }
        return ""
    }
    function isOpen(content)         { return SurfaceState.activeContent === content }
    function isPinned(content)       { return root.isPopup(content) && root[content + "Pinned"] === true }
    function setPinned(content, on)  { if (root.isPopup(content)) root[content + "Pinned"] = on }
    function allowHover(content)     { return root.isPopup(content) && root[content + "AllowHover"] === true }

    // Open `content` (optionally on `page`) and pin it, or close it when it
    // is already open on that page; another page just switches tabs. Used
    // by IPC and keybinds.
    function togglePopup(content, page) {
        var e = root.registry[content]
        if (!e) return
        var hasPage = page !== undefined && e.pageProp !== undefined
        // An explicit page overrides the "default tab" preference.
        root._ignoreDefaultTab = hasPage
        if (root.isOpen(content) && SurfaceState.onTargetScreen()) {
            if (hasPage && root[e.pageProp] !== page) root[e.pageProp] = page
            else SurfaceState.close()
        } else {
            root.closeAll()
            if (hasPage) root[e.pageProp] = page
            SurfaceState.open(e.surface, content)
            root.setPinned(content, true)
        }
        root._ignoreDefaultTab = false
    }

    // Open `content` and pin it (no-op toggle semantics).
    function openPopup(content) {
        var e = root.registry[content]
        if (!e) return
        root.closeAll()
        SurfaceState.open(e.surface, content)
        root.setPinned(content, true)
    }

    // Click on a notch trigger. Hover mode: toggles the pin of the open
    // popup. Click mode: toggles the popup, pinned when it opens.
    function notchClick(content) {
        var e = root.registry[content]
        if (!e) return
        var openHere = root.isOpen(content) && SurfaceState.onTargetScreen()
        if (openHere && root.allowHover(content)) {
            root.setPinned(content, !root.isPinned(content))
            return
        }
        if (!root.allowHover(content)) {
            var opening = !openHere
            SurfaceState.toggle(e.surface, content)
            if (opening) root.setPinned(content, true)
        }
    }

    function resetPins() {
        for (var k in root.registry) root[k + "Pinned"] = false
    }

    // Pins belong to one opening of a popup. Reset them whenever the active
    // content changes (including close via Escape / click-outside), so a
    // stale pin cannot keep the next opening (e.g. the volume OSD) open.
    // Callers pin after SurfaceState.open(), so their pin survives.
    property var _pinReset: Connections {
        target: SurfaceState
        function onActiveContentChanged() { root.resetPins() }
    }

    function closeAll() {
        SurfaceState.close()
        isInputFocused      = false
        miniPlayerOpen      = false
        resetPins()
    }
}
