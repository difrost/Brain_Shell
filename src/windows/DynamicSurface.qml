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
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../"
import "../theme"
import "../popups/"
import "../components"
import "../modules/Right/"
import "../modules/Center/"
import "../modules/Left/"

// A morphing Wayland window layer for the unified screen frame
PanelWindow {
    id: root
    // --- CLICK SHIELD ---
    // ── Per-screen view of the surface state ──────────────────────────────────
    // With popupScreenMode "focused" only the screen that owns the active
    // popup expands, shows it and grabs the keyboard; other screens behave as
    // if nothing is open. In "all" mode every screen mirrors it.
    // ── Per-notch content scale ───────────────────────────────────────────────
    // Notch contents (icons, text, spacing, padding, min/max widths) scale with
    // the notch height; Theme.notchReferenceHeight (32 px) is the unchanged size.
    readonly property real leftScale:   localScale * Theme.notchHeightLeft   / Theme.notchReferenceHeight
    readonly property real centerScale: localScale * Theme.notchHeightCenter / Theme.notchReferenceHeight
    readonly property real rightScale:  localScale * Theme.notchHeightRight  / Theme.notchReferenceHeight

    // Left notch geometry targets (un-animated). The fill width must be derived
    // from the target, not the animated SurfaceShape.leftNotchWidth, so both
    // animate in lockstep instead of chaining Behaviors.
    readonly property bool leftNotchCollapsed: ShellState.focusMode && !(PrefsService.focusModeHoverExpand && (fmLeftHov.hovered || leftNotchHover.hovered))
    readonly property real leftNotchOpenWidth: Math.max(Math.round(Theme.lNotchMinWidth * root.leftScale), Math.min(Math.round(Theme.lNotchMaxWidth * root.leftScale), leftContent.implicitWidth + Math.round(Theme.notchPadding * 2 * root.leftScale)))
    readonly property real leftNotchTargetWidth: leftNotchCollapsed ? 0.001 : leftNotchOpenWidth

    readonly property bool   ownsPopup:              SurfaceState.ownedBy(screen ? screen.name : "")
    readonly property string sActiveSurface:         ownsPopup ? SurfaceState.activeSurface : "none"
    readonly property string sActiveContent:         ownsPopup ? SurfaceState.activeContent : "none"
    readonly property bool   sIsTopExpanded:         ownsPopup && SurfaceState.isTopExpanded
    readonly property bool   sIsRightExpanded:       ownsPopup && SurfaceState.isRightExpanded
    readonly property bool   sIsLeftCenterExpanded:  ownsPopup && SurfaceState.isLeftCenterExpanded
    readonly property bool   sIsRightCenterExpanded: ownsPopup && SurfaceState.isRightCenterExpanded
    readonly property bool   sIsBottomCenterExpanded: ownsPopup && SurfaceState.isBottomCenterExpanded
    readonly property bool   sIsBottomRightExpanded: ownsPopup && SurfaceState.isBottomRightExpanded

    // Track which screen the pointer is on (events only arrive inside the
    // input mask: frame edges and notches), so popups open where triggered.
    Item {
        anchors.fill: parent
        HoverHandler {
            onHoveredChanged: SurfaceState.notePointer(root.screen ? root.screen.name : "", hovered)
        }
    }

    ClickShield { id: clickShield; owns: root.ownsPopup }
    readonly property real localScale: Math.max(0.75, Math.min(1.5, (screen ? screen.height : 1080.0) / 1080.0))

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    
    exclusionMode: ExclusionMode.Ignore
    
    color: "transparent"

    // --- INPUT MANAGER ---
    SurfaceInputManager {
        id: inputManager
        anchors.fill: parent
        localScale: root.localScale
        surfaceShape: surfaceShape
        clickShield: clickShield
        owns: root.ownsPopup
        screenRecord: ShellState.screenRecord
        screenRecording: ScreenRecService.recording
        optionsExpanded: ScreenRecService.optionsExpanded
        isTopHovered: leftNotchHover.hovered || centerNotchHover.hovered || rightNotchHover.hovered
        isRightHovered: rightNotchHover.hovered
        isLeftCenterHovered: leftCenterNotchHover.hovered
        isRightCenterHovered: rightCenterNotchHover.hovered
        isBottomCenterHovered: bottomCenterNotchHover.hovered
        isBottomRightHovered: bottomRightNotchHover.hovered
    }
    
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: Brand.frameNamespace
    WlrLayershell.keyboardFocus: (root.sActiveSurface !== "none" || (ShellState.screenRecord && !ScreenRecService.recording)) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Frame blur comes from a single mechanism: the Hyprland layer rule set
    // by HyprService (ignore_alpha keeps it to the drawn frame). A
    // full-window BackgroundEffect region would request blur for the whole
    // screen on compositors that support it.

    // Mask logic: Combine frame borders + active notches + click shield. 
    mask: Region {
        Region { item: clickShield.isActive ? clickShield : null }
        
        // Top and Bottom frame borders. The top strip is only the frame
        // thickness: in focus mode the top strut shrinks to the border, and a
        // taller strip would swallow clicks on the top edge of every window.
        Region { x: 0; y: 0; width: root.width; height: Math.max(1, surfaceShape.frameThickness) }
        Region { x: 0; y: root.height - Math.max(1, surfaceShape.frameThickness); width: root.width; height: Math.max(1, surfaceShape.frameThickness) }
        
        // Left and Right frame borders
        Region { x: 0; y: 0; width: Math.max(1, surfaceShape.frameThickness); height: root.height }
        Region { x: root.width - Math.max(1, surfaceShape.frameThickness); y: 0; width: Math.max(1, surfaceShape.frameThickness); height: root.height }
        
        // Top Notches (drawn below/inside the frame border, hence the + t)
        Region { x: 0; y: 0; width: surfaceShape.frameThickness + surfaceShape.leftNotchWidth; height: surfaceShape.frameThickness + surfaceShape.leftNotchHeight }
        Region { x: root.width / 2 - surfaceShape.centerNotchWidth / 2; y: 0; width: surfaceShape.centerNotchWidth; height: surfaceShape.frameThickness + surfaceShape.centerNotchHeight }
        Region { x: root.width - surfaceShape.frameThickness - surfaceShape.rightNotchWidth; y: 0; width: surfaceShape.frameThickness + surfaceShape.rightNotchWidth; height: surfaceShape.frameThickness + surfaceShape.rightNotchHeight }
        // Top Center 1px fallback region (active when borderWidth === 0 or focusMode)
        Region { x: Math.round(root.width / 2 - (160 * root.localScale) / 2); y: 0; width: Math.round(160 * root.localScale); height: 1 }
        
        // Side Notches
        Region { x: 0; y: root.height / 2 - (surfaceShape.lcnDepth > 1 ? surfaceShape.lcnHeight : Math.round(200 * root.localScale)) / 2; width: surfaceShape.lcnDepth > 1 ? surfaceShape.lcnDepth : Math.max(1, surfaceShape.frameThickness); height: surfaceShape.lcnDepth > 1 ? surfaceShape.lcnHeight : Math.round(200 * root.localScale) }
        Region { x: root.width - (surfaceShape.rcnDepth > 1 ? surfaceShape.rcnDepth : Math.max(1, surfaceShape.frameThickness)); y: root.height / 2 - (surfaceShape.rcnDepth > 1 ? surfaceShape.rcnHeight : Math.round(200 * root.localScale)) / 2; width: surfaceShape.rcnDepth > 1 ? surfaceShape.rcnDepth : Math.max(1, surfaceShape.frameThickness); height: surfaceShape.rcnDepth > 1 ? surfaceShape.rcnHeight : Math.round(200 * root.localScale) }
        
        // Bottom Notches
        Region { x: root.width / 2 - (surfaceShape.bcnDepth > 1 ? surfaceShape.bcnWidth : Math.round(300 * root.localScale)) / 2; y: root.height - (surfaceShape.bcnDepth > 1 ? surfaceShape.bcnDepth : Math.max(1, surfaceShape.frameThickness)); width: surfaceShape.bcnDepth > 1 ? surfaceShape.bcnWidth : Math.round(300 * root.localScale); height: surfaceShape.bcnDepth > 1 ? surfaceShape.bcnDepth : Math.max(1, surfaceShape.frameThickness) }
        Region { x: root.width - (surfaceShape.brnDepth > 1 ? surfaceShape.brnWidth : Math.round(200 * root.localScale)); y: root.height - (surfaceShape.brnDepth > 1 ? surfaceShape.brnDepth : Math.max(1, surfaceShape.frameThickness)); width: surfaceShape.brnDepth > 1 ? surfaceShape.brnWidth : Math.round(200 * root.localScale); height: surfaceShape.brnDepth > 1 ? surfaceShape.brnDepth : Math.max(1, surfaceShape.frameThickness) }
    }

    // --- TOP CENTER 1PX FALLBACK TRIGGER ---
    Item {
        id: topCenterTapTrigger
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: Math.round(160 * root.localScale)
        height: 1
        visible: !root.sIsTopExpanded && (Theme.borderWidth === 0 || ShellState.focusMode)
        z: 9999

        TapHandler {
            onTapped: Popups.openPopup("dashboard")
        }
    }

    // --- VECTOR GEOMETRY ---
    // Focus Mode Independent Hitboxes
    Item {
        id: fmLeftTrigger
        anchors { left: parent.left; top: parent.top; leftMargin: Math.round(Theme.borderWidth * root.localScale) }
        width: root.leftNotchOpenWidth
        height: Math.round(Theme.notchHeightLeft * root.localScale)
        visible: ShellState.focusMode
        z: -1
        HoverHandler { id: fmLeftHov }
    }
    Item {
        id: fmCenterTrigger
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top }
        width: Math.max(Math.round(Theme.cNotchMinWidth * root.centerScale), Math.min(Math.round(Theme.cNotchMaxWidth * root.centerScale), centerContent.implicitWidth + Math.round(Theme.notchPadding * 2 * root.centerScale)))
        height: Math.round(Theme.notchHeightCenter * root.localScale)
        visible: ShellState.focusMode
        z: -1
        HoverHandler { id: fmCenterHov; onHoveredChanged: Popups.dashboardTriggerHovered = hovered }
        TapHandler {
            onTapped: Popups.openPopup("dashboard")
        }
    }
    Item {
        id: fmRightTrigger
        anchors { right: parent.right; top: parent.top; rightMargin: Math.round(Theme.borderWidth * root.localScale) }
        width: Math.max(Math.round(Theme.rNotchMinWidth * root.rightScale), Math.min(Math.round(Theme.rNotchMaxWidth * root.rightScale), rightContent.implicitWidth + Math.round(Theme.notchPadding * 2 * root.rightScale)))
        height: Math.round(Theme.notchHeightRight * root.localScale)
        visible: ShellState.focusMode
        z: -1
        HoverHandler { id: fmRightHov }
    }

    SurfaceShape {
        id: surfaceShape
        anchors.fill: parent
        localScale: root.localScale
        
        rcnDepth: { 
            if (!root.sIsRightCenterExpanded) return 0.001; 
            if (root.sActiveContent === "audio") return (audioPopupLoader.item ? audioPopupLoader.item.popupWidth : 0); 
            if (root.sActiveContent === "quick") return (quickControlPopupLoader.item ? quickControlPopupLoader.item.popupWidth : 0); 
            return Math.round(Theme.popupMaxWidth * root.localScale); 
        } 
        rcnHeight: { 
            if (!root.sIsRightCenterExpanded) return 0.001; 
            if (root.sActiveContent === "audio") return (audioPopupLoader.item ? audioPopupLoader.item.popupHeight : 0); 
            if (root.sActiveContent === "quick") return (quickControlPopupLoader.item ? quickControlPopupLoader.item.popupHeight : 0); 
            return Math.round(Theme.popupMaxHeight * root.localScale); 
        }
        brnWidth: {
            if (!root.sIsBottomRightExpanded) return innerRadius;
            if (root.sActiveContent === "clipboard") return (clipboardPopupLoader.item ? clipboardPopupLoader.item.popupWidth : 0) + Math.round(Theme.cornerRadius * root.localScale);
            return Math.round(Theme.popupMaxWidth * root.localScale);
        }
        lcnDepth: { 
            if (!root.sIsLeftCenterExpanded) return 0.001; 
            if (root.sActiveContent === "archMenu") return (archMenuPopupLoader.item ? archMenuPopupLoader.item.popupWidth : 0) + Math.round(Theme.cornerRadius * root.localScale); 
            return Math.round(Theme.popupMaxWidth * root.localScale); 
        } 
        lcnHeight: { 
            if (!root.sIsLeftCenterExpanded) return 0.001; 
            if (root.sActiveContent === "archMenu") return (archMenuPopupLoader.item ? archMenuPopupLoader.item.popupHeight : 0) + Math.round(Theme.cornerRadius * root.localScale * 2); 
            return Math.round(Theme.popupMaxHeight * root.localScale); 
        }
        bcnWidth: { 
            if (!root.sIsBottomCenterExpanded) return 0.001; 
            if (root.sActiveContent === "wallpaper") return (wallpaperPopupLoader.item ? wallpaperPopupLoader.item.popupWidth : 0) + Math.round(Theme.cornerRadius * root.localScale * 2); 
            return Math.round(Theme.popupMaxWidth * root.localScale); 
        } 
        bcnDepth: { 
            if (!root.sIsBottomCenterExpanded) return 0.001; 
            if (root.sActiveContent === "wallpaper") return (wallpaperPopupLoader.item ? wallpaperPopupLoader.item.popupHeight : 0) + Math.round(Theme.cornerRadius * root.localScale); 
            return Math.round(Theme.popupMaxHeight * root.localScale); 
        }
        brnDepth: {
            if (!root.sIsBottomRightExpanded) return 0.001;
            if (root.sActiveContent === "clipboard") return (clipboardPopupLoader.item ? clipboardPopupLoader.item.popupHeight : 0) + Math.round(Theme.cornerRadius * root.localScale);
            return Math.round(Theme.popupMaxHeight * root.localScale);
        }
        
        leftNotchWidth: root.leftNotchTargetWidth
        leftNotchFillWidth: Math.min(leftContent.filledWidth, root.leftNotchTargetWidth)
        leftNotchHeight: root.leftNotchCollapsed ? surfaceShape.innerRadius : Math.round(Theme.notchHeightLeft * root.localScale)
        centerNotchWidth: (ShellState.focusMode && !(PrefsService.focusModeHoverExpand && (fmCenterHov.hovered || centerNotchHover.hovered)) && !root.sIsTopExpanded && !ShellState.screenRecord && !ScreenRecService.recording && !Popups.miniPlayerOpen) ? 0.001 : (root.sIsTopExpanded ? Math.round(Popups.dashboardPageWidth * root.localScale) : Math.max(Math.round(Theme.cNotchMinWidth * root.centerScale), Math.min(Math.round(Theme.cNotchMaxWidth * root.centerScale), centerContent.implicitWidth + Math.round(Theme.notchPadding * 2 * root.centerScale))))
        centerNotchHeight: {
            if (ShellState.focusMode && !(PrefsService.focusModeHoverExpand && (fmCenterHov.hovered || centerNotchHover.hovered)) && !root.sIsTopExpanded && !ShellState.screenRecord && !ScreenRecService.recording && !Popups.miniPlayerOpen) return 0.001;
            if (root.sIsTopExpanded) return Math.round(Theme.dashboardHeight * root.localScale);
            if (Popups.miniPlayerOpen) return Math.round(Theme.notchHeightCenter * root.localScale) + miniPlayerView.height + Math.round(16 * root.localScale);
            if (ShellState.screenRecord && !ScreenRecService.recording && ScreenRecService.optionsExpanded) return Math.round(Theme.notchHeightCenter * root.localScale) + screenRecOptionsPopupView.height + Math.round(16 * root.localScale);
            return Math.round(Theme.notchHeightCenter * root.localScale);
        }
        rightNotchWidth: {
            if (ShellState.focusMode && !(PrefsService.focusModeHoverExpand && (fmRightHov.hovered || rightNotchHover.hovered)) && !root.sIsRightExpanded && !Popups.notificationToastOpen) return 0.001;
            if (!root.sIsRightExpanded) {
                if (Popups.notificationToastOpen) return notificationToastView.toastWidth + Math.round(Theme.cornerRadius * root.localScale);
                return Math.max(Math.round(Theme.rNotchMinWidth * root.rightScale), Math.min(Math.round(Theme.rNotchMaxWidth * root.rightScale), rightContent.implicitWidth + Math.round(Theme.notchPadding * 2 * root.rightScale)));
            }
            if (root.sActiveContent === "network") return Math.round(Theme.networkPopupWidth * root.localScale) + Math.round(Theme.cornerRadius * root.localScale);
            if (root.sActiveContent === "notifications") return (notifsPopupLoader.item ? notifsPopupLoader.item.popupWidth : 0) + Math.round(Theme.cornerRadius * root.localScale);
            return Math.round(Theme.popupMaxWidth * root.localScale);
        }
        rightNotchHeight: {
            if (ShellState.focusMode && !(PrefsService.focusModeHoverExpand && (fmRightHov.hovered || rightNotchHover.hovered)) && !root.sIsRightExpanded && !Popups.notificationToastOpen) return surfaceShape.innerRadius;
            if (!root.sIsRightExpanded) {
                if (Popups.notificationToastOpen) return notificationToastView.targetHeight;
                return Math.round(Theme.notchHeightRight * root.localScale);
            }
            if (root.sActiveContent === "network") return Math.round(648 * root.localScale);
            if (root.sActiveContent === "notifications") return (notifsPopupLoader.item ? notifsPopupLoader.item.targetHeight : 0);
            return Math.round(Theme.popupMaxHeight * root.localScale);
        }
        
        // Geometry animates with smooth CUBIC curve (never detaches)
    }
    
    
    // --- NOTCH CONTENT ---
    Item {
        id: leftNotchArea
        HoverHandler { id: leftNotchHover }
        width: surfaceShape.leftNotchWidth
        height: surfaceShape.leftNotchHeight
        anchors.left: parent.left
        anchors.leftMargin: Math.round(Theme.borderWidth * root.localScale)
        anchors.top: parent.top
        anchors.topMargin: Math.round(Theme.borderWidth * root.localScale)
        clip: true
        
        opacity: (ShellState.focusMode && !(PrefsService.focusModeHoverExpand && (fmLeftHov.hovered || leftNotchHover.hovered)) && !root.sIsTopExpanded) ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
        
        Item {
            id: leftNotchHead
            width: parent.width
            height: Math.round(Theme.notchHeightLeft * root.localScale)
            anchors.top: parent.top
            
            // Left-anchored at notchPadding so LeftContent.filledWidth matches
            // the real LayoutDisplayer edge regardless of notch min/max clamping.
            LeftContent {
                localScale: root.leftScale
                id: leftContent
                fillFlare: surfaceShape.flareRadius
                anchors.left: parent.left
                anchors.leftMargin: Math.round(Theme.notchPadding * root.leftScale)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    Item {
        id: centerNotchArea
        HoverHandler { id: centerNotchHover }
        width: surfaceShape.centerNotchWidth
        height: surfaceShape.centerNotchHeight
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(Theme.borderWidth * root.localScale)
        clip: true
        
        // Mirrors the centerNotchWidth condition (including the mini player).
        opacity: (ShellState.focusMode && !(PrefsService.focusModeHoverExpand && (fmCenterHov.hovered || centerNotchHover.hovered)) && !root.sIsTopExpanded && !ShellState.screenRecord && !ScreenRecService.recording && !Popups.miniPlayerOpen) ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
        
        Item {
            id: centerNotchHead
            width: parent.width
            height: Math.round(Theme.notchHeightCenter * root.localScale)
            anchors.top: parent.top
            
            CenterContent {
                localScale: root.centerScale
                id: centerContent
                anchors.centerIn: parent
            }
        }

        LazyPopup {
            id: dashboardLoader
            content: "dashboard"
            activeContent: root.sActiveContent
            anchors.fill: parent
            sourceComponent: Dashboard {
                localScale: root.localScale
                screen: root.screen
            
                opacity: root.sActiveContent === "dashboard" ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            }
        }
    ScreenRecOptionsPopup {
        id: screenRecOptionsPopupView
        localScale: root.localScale
        x: ScreenRecService.popupTargetX + (ScreenRecService.popupTargetWidth / 2) - (width / 2) - parent.x
        y: Math.round(8 * root.localScale) + Math.round(Theme.notchHeightCenter * root.localScale)
        z: 999
    }
    MiniPlayer {
        id: miniPlayerView
        localScale: root.localScale
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(8 * root.localScale) + Math.round(Theme.notchHeightCenter * root.localScale)
        z: 998
    }
    }


    Item {
        id: rightNotchArea
        HoverHandler { id: rightNotchHover }
        width: surfaceShape.rightNotchWidth
        height: surfaceShape.rightNotchHeight
        anchors.right: parent.right
        anchors.rightMargin: Math.round(Theme.borderWidth * root.localScale)
        anchors.top: parent.top
        anchors.topMargin: Math.round(Theme.borderWidth * root.localScale)
        clip: true
        
        opacity: (ShellState.focusMode && !(PrefsService.focusModeHoverExpand && (fmRightHov.hovered || rightNotchHover.hovered)) && !root.sIsRightExpanded && !Popups.notificationToastOpen) ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
        
        Item {
            id: rightNotchHead
            width: parent.width
            height: Math.round(Theme.notchHeightRight * root.localScale)
            anchors.top: parent.top
            
            RightContent {
                localScale: root.rightScale
                expanded: root.sIsRightExpanded
                id: rightContent
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: Math.round(Theme.notchPadding * root.rightScale)
            }
        }

        LazyPopup {
            id: networkPopupLoader
            content: "network"
            activeContent: root.sActiveContent
            anchors.fill: parent
            sourceComponent: NetworkPopup {
                localScale: root.localScale
                screen: root.screen
            
                opacity: root.sActiveContent === "network" ? 1 : 0

            
                visible: opacity > 0

            
                Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            }
        }

        LazyPopup {
            id: notifsPopupLoader
            content: "notifications"
            activeContent: root.sActiveContent
            anchors.fill: parent
            sourceComponent: NotificationsPopup {
                localScale: root.localScale
            
                opacity: root.sActiveContent === "notifications" ? 1 : 0

            
                visible: opacity > 0

            
                Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            }
        }

        NotificationToast {
            id: notificationToastView
            localScale: root.localScale
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            
            opacity: Popups.notificationToastOpen && !Popups.notificationsOpen ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
        }
    }

    Item {
        id: leftCenterNotchArea
        HoverHandler { id: leftCenterNotchHover }
        width: surfaceShape.lcnDepth
        height: surfaceShape.lcnHeight
        anchors.left: parent.left
        anchors.leftMargin: Math.round(Theme.borderWidth * root.localScale)
        anchors.verticalCenter: parent.verticalCenter

        LazyPopup {
            id: archMenuPopupLoader
            content: "archMenu"
            activeContent: root.sActiveContent
            anchors.fill: parent
            sourceComponent: ArchMenu {
                localScale: root.localScale
                opacity: root.sActiveContent === "archMenu" ? 1 : 0

                visible: opacity > 0

                Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            }
        }
    }

    Item {
        id: rightCenterNotchArea
        HoverHandler { id: rightCenterNotchHover }
        width: surfaceShape.rcnDepth
        height: surfaceShape.rcnHeight
        anchors.right: parent.right
        anchors.rightMargin: Math.round(Theme.borderWidth * root.localScale)
        anchors.verticalCenter: parent.verticalCenter

        LazyPopup {
            id: audioPopupLoader
            content: "audio"
            activeContent: root.sActiveContent
            anchors.fill: parent
            sourceComponent: AudioPopup {
                localScale: root.localScale
                opacity: root.sActiveContent === "audio" ? 1 : 0

                visible: opacity > 0

                Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            }
        }

        LazyPopup {
            id: quickControlPopupLoader
            content: "quick"
            activeContent: root.sActiveContent
            anchors.fill: parent
            sourceComponent: QuickControl {
                localScale: root.localScale
                opacity: root.sActiveContent === "quick" ? 1 : 0

                visible: opacity > 0

                Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            }
        }
    }

    Item {
        id: bottomCenterNotchArea
        HoverHandler { id: bottomCenterNotchHover }
        width: surfaceShape.bcnWidth
        height: surfaceShape.bcnDepth
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(Theme.borderWidth * root.localScale)

        LazyPopup {
            id: wallpaperPopupLoader
            content: "wallpaper"
            activeContent: root.sActiveContent
            anchors.fill: parent
            sourceComponent: WallpaperPopup {
                localScale: root.localScale
                opacity: root.sActiveContent === "wallpaper" ? 1 : 0

                visible: opacity > 0

                Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            }
        }
    }

    Item {
        id: bottomRightNotchArea
        HoverHandler { id: bottomRightNotchHover }
        width: surfaceShape.brnWidth
        height: surfaceShape.brnDepth
        anchors.right: parent.right
        anchors.rightMargin: Math.round(Theme.borderWidth * root.localScale)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(Theme.borderWidth * root.localScale)

        LazyPopup {
            id: clipboardPopupLoader
            content: "clipboard"
            activeContent: root.sActiveContent
            anchors.fill: parent
            sourceComponent: ClipboardPopup {
                localScale: root.localScale
                opacity: root.sActiveContent === "clipboard" ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Anim.transition; easing.type: Anim.globalCurve; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod } }
            }
        }
    }

}