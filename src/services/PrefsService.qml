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

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../components"

QtObject {
    id: root

    signal loaded()
    property bool _loaded: false

    property bool bootFocusMode: false
    property bool focusModeHoverExpand: true
    property string defaultDashboardTab: "home"   // page id (older prefs: tab label, see Pages.fromPref)
    property string defaultAudioTab: "Output"
    // "all": popups mirror on every monitor (default); "focused": only on
    // the monitor where they were triggered (pointer, else focused monitor).
    property string popupScreenMode: "all"
    property bool use24HourTime: false
    property bool alwaysShowBatteryPercentage: false
    property bool alwaysShowVolumePercentage: false

    // Anim
    property string animStyle: "slide"
    property real animSpeed: 1.0
    property string animCurve: "smooth"

    // ScreenRecService
    property string screenrecCaptureTarget: "region"
    property bool screenrecAudioMic: false
    property bool screenrecAudioSystem: false
    property int screenrecFramerate: 30
    property string screenrecBackend: "wf"   // wf | gsr | wlsr
    property string screenrecSaveDir: Quickshell.env("HOME") + "/Videos/screen_recordings"

    // Network (Hotspot)
    property string hotspotSsid: Brand.idPrefix
    property string hotspotPassword: "changeme1"

    // Sizing & Borders
    property int borderWidth: 6
    property int cornerRadius: 17

    // Per-module notch heights (px) — clamped to 24–50
    property int nhLeft: 32
    property int nhCenter: 32
    property int nhRight: 32
    property int notchHeightLeft: nhLeft
    property int notchHeightCenter: nhCenter
    property int notchHeightRight: nhRight
    onNhLeftChanged: { var v = Math.max(24, Math.min(50, nhLeft)); if (v !== nhLeft) nhLeft = v; if (root._loaded) root.saveConfig() }
    onNhCenterChanged: { var v = Math.max(24, Math.min(50, nhCenter)); if (v !== nhCenter) nhCenter = v; if (root._loaded) root.saveConfig() }
    onNhRightChanged: { var v = Math.max(24, Math.min(50, nhRight)); if (v !== nhRight) nhRight = v; if (root._loaded) root.saveConfig() }

    // Workspace icons shown per page in the left notch — clamped to 2–10
    property int workspaceGroupSize: 5
    onWorkspaceGroupSizeChanged: {
        var v = Math.max(2, Math.min(10, workspaceGroupSize))
        if (v !== workspaceGroupSize) workspaceGroupSize = v
        if (root._loaded) root.saveConfig()
    }

    // System tray icons shown directly in the right notch before collapsing
    // the rest behind the tray button — clamped to 0–10 (0 = all collapsed)
    property int trayMaxVisibleItems: 3
    // "inline": expand extra items inside the right notch (default)
    // "dropdown": show extra items in a dropdown popup list
    property string trayOverflowMode: "inline"
    onTrayMaxVisibleItemsChanged: {
        var v = Math.max(0, Math.min(10, trayMaxVisibleItems))
        if (v !== trayMaxVisibleItems) trayMaxVisibleItems = v
        if (root._loaded) root.saveConfig()
    }
    onTrayOverflowModeChanged: if (_loaded) saveConfig()

    // Popup Behavior
    property bool globalHoverMode: true
    property bool hoverDashboard: false
    property bool hoverNetwork: false
    property bool hoverAudio: false
    property bool hoverQuick: true
    property bool hoverArchMenu: false
    property bool hoverNotifications: false
    property bool hoverClipboard: false
    property bool hoverWallpaper: false
    
    property int hoverOpenDelay: 150
    property int hoverCloseDelay: 300

    property bool enableOsd: true
    property real osdDuration: 2.5
    property bool enableVisualiser: true

    property bool dynamicThemeOverride: false
    property bool darkMode: true
    property real bgOpacity: 1.0
    property bool bgBlur: false

    // Custom Theme Override Groups
    property string overrideBg: "#141311"
    property string overrideBorder: "#4a473c"
    property string overrideActive: "#f0e5bb"
    property string overrideIconFont: "#d3c9a1"
    property string overrideText: "#e6e2dd"
    property string overrideSubtext: "#ccc6b9"
    property string overrideIcon: "#e6e2dd"

    
    // Atomic, debounced persistence; a missing file means defaults.
    property var _configFile: DataStore {
        path: ShellState.userDataDir + "/shell_prefs.json"
        fallback: ({})
        validate: function(d) { return d !== null && typeof d === "object" && !Array.isArray(d) }
        onReady: function(data) { root._apply(data) }
    }

    function _apply(o) {
        try {
            if (o.bootFocusMode !== undefined) root.bootFocusMode = o.bootFocusMode
            if (o.focusModeHoverExpand !== undefined) root.focusModeHoverExpand = o.focusModeHoverExpand
            if (o.defaultDashboardTab !== undefined) root.defaultDashboardTab = o.defaultDashboardTab
            if (o.defaultAudioTab !== undefined) root.defaultAudioTab = o.defaultAudioTab
            if (o.popupScreenMode === "all" || o.popupScreenMode === "focused") root.popupScreenMode = o.popupScreenMode
            if (o.use24HourTime !== undefined) root.use24HourTime = o.use24HourTime
            if (o.alwaysShowBatteryPercentage !== undefined) root.alwaysShowBatteryPercentage = o.alwaysShowBatteryPercentage
            if (o.alwaysShowVolumePercentage !== undefined) root.alwaysShowVolumePercentage = o.alwaysShowVolumePercentage

            if (o.animStyle !== undefined) root.animStyle = o.animStyle
            if (o.animSpeed !== undefined) root.animSpeed = o.animSpeed
            if (o.animCurve !== undefined) root.animCurve = o.animCurve
            if (o.screenrecCaptureTarget !== undefined) root.screenrecCaptureTarget = o.screenrecCaptureTarget
            if (o.screenrecAudioMic !== undefined) root.screenrecAudioMic = o.screenrecAudioMic
            if (o.screenrecAudioSystem !== undefined) root.screenrecAudioSystem = o.screenrecAudioSystem
            if (o.screenrecFramerate !== undefined) root.screenrecFramerate = o.screenrecFramerate
            if (o.screenrecBackend !== undefined) root.screenrecBackend = o.screenrecBackend
            if (o.screenrecSaveDir !== undefined) root.screenrecSaveDir = o.screenrecSaveDir
            if (o.hotspotSsid !== undefined) root.hotspotSsid = o.hotspotSsid
            if (o.hotspotPassword !== undefined) root.hotspotPassword = o.hotspotPassword

            if (o.borderWidth !== undefined) root.borderWidth = o.borderWidth
            if (o.cornerRadius !== undefined) root.cornerRadius = o.cornerRadius
            if (o.notchHeightLeft !== undefined) root.nhLeft = o.notchHeightLeft
            if (o.notchHeightCenter !== undefined) root.nhCenter = o.notchHeightCenter
            if (o.notchHeightRight !== undefined) root.nhRight = o.notchHeightRight
            // int property: a non-number would throw and abort the rest of _apply
            if (typeof o.workspaceGroupSize === "number" && isFinite(o.workspaceGroupSize)) root.workspaceGroupSize = Math.round(o.workspaceGroupSize)
            if (typeof o.trayMaxVisibleItems === "number" && isFinite(o.trayMaxVisibleItems)) root.trayMaxVisibleItems = Math.round(o.trayMaxVisibleItems)
            if (o.trayOverflowMode === "inline" || o.trayOverflowMode === "dropdown") root.trayOverflowMode = o.trayOverflowMode

            if (o.globalHoverMode !== undefined) root.globalHoverMode = o.globalHoverMode
            if (o.hoverDashboard !== undefined) root.hoverDashboard = o.hoverDashboard
            if (o.hoverNetwork !== undefined) root.hoverNetwork = o.hoverNetwork
            if (o.hoverAudio !== undefined) root.hoverAudio = o.hoverAudio
            if (o.hoverQuick !== undefined) root.hoverQuick = o.hoverQuick
            if (o.hoverArchMenu !== undefined) root.hoverArchMenu = o.hoverArchMenu
            if (o.hoverNotifications !== undefined) root.hoverNotifications = o.hoverNotifications
            if (o.hoverClipboard !== undefined) root.hoverClipboard = o.hoverClipboard
            if (o.hoverWallpaper !== undefined) root.hoverWallpaper = o.hoverWallpaper

            if (o.hoverOpenDelay !== undefined) root.hoverOpenDelay = o.hoverOpenDelay
            if (o.hoverCloseDelay !== undefined) root.hoverCloseDelay = o.hoverCloseDelay

            if (o.enableOsd !== undefined) root.enableOsd = o.enableOsd
            if (o.osdDuration !== undefined) root.osdDuration = o.osdDuration
            if (o.enableVisualiser !== undefined) root.enableVisualiser = o.enableVisualiser

            if (o.dynamicThemeOverride !== undefined) root.dynamicThemeOverride = o.dynamicThemeOverride
            if (o.darkMode !== undefined) root.darkMode = o.darkMode
            if (o.bgOpacity !== undefined) root.bgOpacity = o.bgOpacity
            if (o.bgBlur !== undefined) root.bgBlur = o.bgBlur
            if (o.overrideBg !== undefined) root.overrideBg = o.overrideBg
            if (o.overrideBorder !== undefined) root.overrideBorder = o.overrideBorder
            if (o.overrideActive !== undefined) root.overrideActive = o.overrideActive
            if (o.overrideIconFont !== undefined) root.overrideIconFont = o.overrideIconFont
            if (o.overrideText !== undefined) root.overrideText = o.overrideText
            if (o.overrideSubtext !== undefined) root.overrideSubtext = o.overrideSubtext
            if (o.overrideIcon !== undefined) root.overrideIcon = o.overrideIcon
        } catch(e) {
            root._configFile.reportError("parse", e)
        }
        root._loaded = true
        root.loaded()
    }

    onBootFocusModeChanged: if (_loaded) saveConfig()
    onFocusModeHoverExpandChanged: if (_loaded) saveConfig()
    onDefaultDashboardTabChanged: if (_loaded) saveConfig()
    onDefaultAudioTabChanged: if (_loaded) saveConfig()
    onUse24HourTimeChanged: if (_loaded) saveConfig()
    onAlwaysShowBatteryPercentageChanged: if (_loaded) saveConfig()
    onAlwaysShowVolumePercentageChanged: if (_loaded) saveConfig()
    onAnimStyleChanged: if (_loaded) saveConfig()
    onAnimSpeedChanged: if (_loaded) saveConfig()
    onAnimCurveChanged: if (_loaded) saveConfig()
    onScreenrecCaptureTargetChanged: if (_loaded) saveConfig()
    onScreenrecAudioMicChanged: if (_loaded) saveConfig()
    onScreenrecAudioSystemChanged: if (_loaded) saveConfig()
    onScreenrecFramerateChanged: if (_loaded) saveConfig()
    onScreenrecBackendChanged: if (_loaded) saveConfig()
    onScreenrecSaveDirChanged: if (_loaded) saveConfig()
    onHotspotSsidChanged: if (_loaded) saveConfig()
    onHotspotPasswordChanged: if (_loaded) saveConfig()
    onBorderWidthChanged: if (_loaded) saveConfig()
    onCornerRadiusChanged: if (_loaded) saveConfig()
    onGlobalHoverModeChanged: if (_loaded) saveConfig()
    onHoverDashboardChanged: if (_loaded) saveConfig()
    onHoverNetworkChanged: if (_loaded) saveConfig()
    onHoverAudioChanged: if (_loaded) saveConfig()
    onHoverQuickChanged: if (_loaded) saveConfig()
    onHoverArchMenuChanged: if (_loaded) saveConfig()
    onHoverNotificationsChanged: if (_loaded) saveConfig()
    onHoverClipboardChanged: if (_loaded) saveConfig()
    onHoverWallpaperChanged: if (_loaded) saveConfig()
    onHoverOpenDelayChanged: if (_loaded) saveConfig()
    onHoverCloseDelayChanged: if (_loaded) saveConfig()
    onEnableOsdChanged: if (_loaded) saveConfig()
    onOsdDurationChanged: if (_loaded) saveConfig()
    onEnableVisualiserChanged: if (_loaded) saveConfig()
    onDynamicThemeOverrideChanged: if (_loaded) saveConfig()
    onDarkModeChanged: if (_loaded) saveConfig()
    onBgOpacityChanged: { if (bgOpacity >= 0.95 && bgBlur) { bgBlur = false } if (_loaded) saveConfig() }
    onOverrideBgChanged: if (_loaded) saveConfig()
    onOverrideBorderChanged: if (_loaded) saveConfig()
    onOverrideActiveChanged: if (_loaded) saveConfig()
    onOverrideIconFontChanged: if (_loaded) saveConfig()
    onOverrideTextChanged: if (_loaded) saveConfig()
    onOverrideSubtextChanged: if (_loaded) saveConfig()
    onOverrideIconChanged: if (_loaded) saveConfig()

    // Called from many change handlers. Build the JSON after the current
    // change has propagated (derived bindings such as notchHeight* may not be
    // re-evaluated yet inside a handler); Qt.callLater also coalesces bursts.
    function saveConfig() { Qt.callLater(root._writeConfig) }

    function _writeConfig() {
        var data = JSON.stringify({
            bootFocusMode: root.bootFocusMode,
            focusModeHoverExpand: root.focusModeHoverExpand,
            defaultDashboardTab: root.defaultDashboardTab,
            defaultAudioTab: root.defaultAudioTab,
            popupScreenMode: root.popupScreenMode,
            use24HourTime: root.use24HourTime,
            alwaysShowBatteryPercentage: root.alwaysShowBatteryPercentage,
            alwaysShowVolumePercentage: root.alwaysShowVolumePercentage,
            animStyle: root.animStyle,
            animSpeed: root.animSpeed,
            animCurve: root.animCurve,
            screenrecCaptureTarget: root.screenrecCaptureTarget,
            screenrecAudioMic: root.screenrecAudioMic,
            screenrecAudioSystem: root.screenrecAudioSystem,
            screenrecFramerate: root.screenrecFramerate,
            screenrecBackend: root.screenrecBackend,
            screenrecSaveDir: root.screenrecSaveDir,
            hotspotSsid: root.hotspotSsid,
            hotspotPassword: root.hotspotPassword,
            borderWidth: root.borderWidth,
            cornerRadius: root.cornerRadius,
            notchHeightLeft: root.nhLeft,
            notchHeightCenter: root.nhCenter,
            notchHeightRight: root.nhRight,
            workspaceGroupSize: root.workspaceGroupSize,
            trayMaxVisibleItems: root.trayMaxVisibleItems,
            trayOverflowMode: root.trayOverflowMode,
            globalHoverMode: root.globalHoverMode,
            hoverDashboard: root.hoverDashboard,
            hoverNetwork: root.hoverNetwork,
            hoverAudio: root.hoverAudio,
            hoverQuick: root.hoverQuick,
            hoverArchMenu: root.hoverArchMenu,
            hoverNotifications: root.hoverNotifications,
            hoverClipboard: root.hoverClipboard,
            hoverWallpaper: root.hoverWallpaper,
            hoverOpenDelay: root.hoverOpenDelay,
            hoverCloseDelay: root.hoverCloseDelay,
            enableOsd: root.enableOsd,
            osdDuration: root.osdDuration,
            enableVisualiser: root.enableVisualiser,
            dynamicThemeOverride: root.dynamicThemeOverride,
            darkMode: root.darkMode,
            bgOpacity: root.bgOpacity,
            bgBlur: root.bgBlur,
            overrideBg: root.overrideBg,
            overrideBorder: root.overrideBorder,
            overrideActive: root.overrideActive,
            overrideIconFont: root.overrideIconFont,
            overrideText: root.overrideText,
            overrideSubtext: root.overrideSubtext,
            overrideIcon: root.overrideIcon
        })
        _configFile.save(data)
    }
}
