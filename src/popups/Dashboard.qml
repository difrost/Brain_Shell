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
import "../components"
import "../cards/home"   as Home
import "../cards/system" as System
import "../cards/tasks"  as Tasks
import "../cards/config" as Config
import "../"

// Dashboard — PanelWindow required for TextInput keyboard focus on Wayland.
// Uses WlrKeyboardFocus.Exclusive so TextInputs inside pages receive key events.
//
// Positioning mirrors the original PopupWindow behaviour: the sizer's top sits
// exactly at the notch-bar bottom (topMargin: Theme.notchHeight), so there is
// no vertical offset compared to the PopupWindow version.

Item {
    id: root
    Keys.onEscapePressed: if (!Popups.colorPickerActive) SurfaceState.close()
    onOpacityChanged: { if (opacity === 1) forceActiveFocus() }

    property var screen

    // ── Context-Aware Scaling ─────────────────────────────────────────────────
    // Multiplier based on screen height relative to 1080p, clamped to prevent
    // extreme scaling on ultra-high or ultra-low resolution displays.
    property real localScale: 1.0

            readonly property int animDuration: Anim.transition

    property string page: Popups.dashboardPage

    // ── Per-page content widths (from the Pages registry) ─────────────────────
    function _applyPageWidth(p) {
        Popups.dashboardPageWidth = Pages.widthOf(p)
    }

    onPageChanged: _applyPageWidth(page)

    readonly property real scaledPageWidth: Math.min(Popups.dashboardPageWidth * localScale, (screen ? screen.width : 1920) * 0.95)

    

    



    // ── Sizer ─────────────────────────────────────────────────────────────────
    // topMargin: Theme.notchHeight places the sizer top exactly at the notch
    // bottom — identical to where PopupWindow put it. No fh subtraction, which
    // was the source of the vertical offset in the text-working variant.
    Item {
        id: hoverContainer
        MouseArea { 
            anchors.fill: parent 
            onClicked: Popups.dashboardPinned = true
        }
        anchors.fill: parent

        Item {
            id: sizer
            anchors.fill: parent
            clip: true
            

        // ── Content ───────────────────────────────────────────────────────────
        Item {
            id: content
            anchors {
                fill:         parent
                topMargin:    Math.round(8 * localScale)
                leftMargin:   Math.round(8 * localScale)
                rightMargin:  Math.round(8 * localScale)
                bottomMargin: Math.round(8 * localScale)
            }

            opacity: (SurfaceState.activeContent === "dashboard") ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: (SurfaceState.activeContent === "dashboard")
                        ? root.animDuration * 0.5
                        : root.animDuration * 0.15
                }
            }

            Column {
                anchors.fill: parent
                spacing: 0

                // ── Tab bar ───────────────────────────────────────────────────
                TabSwitcher {
                    id: tabBar
                    localScale:  root.localScale
                    orientation: "horizontal"
                    width:       parent.width
                    currentPage: root.page
                    model: Pages.tabs
                    onPageChanged: function(key) { Popups.dashboardPage = key }
                }

                // ── Page area ─────────────────────────────────────────────────
                Item {
                    id: pageArea
                    focus: true
                    clip:  true
                    
                    width:  parent.width
                    height: parent.height - tabBar.height
                    
                    property int pageIdx: Math.max(0, Pages.indexOf(root.page))
                    
                    property int oldIdx: pageIdx
                    property int newIdx: pageIdx
                    property real progress: 1.0
                    
                    NumberAnimation {
                        id: progressAnim
                        target: pageArea
                        property: "progress"
                        from: 0.0
                        to: 1.0
                        duration: Anim.style === "none" ? 0 : Anim.transition
                        easing.type: Anim.outCubic; easing.overshoot: Anim.globalOvershoot; easing.amplitude: Anim.globalAmplitude; easing.period: Anim.globalPeriod
                    }
                    
                    onPageIdxChanged: {
                        oldIdx = newIdx;
                        newIdx = pageIdx;
                        progress = 0.0;
                        if (Anim.style !== "none") progressAnim.restart();
                        else progress = 1.0;
                    }

                    component SlidePage: Item {
                        id: slide
                        property int myIdx
                        property bool isCurrent: myIdx === pageArea.pageIdx
                        // The page is created the first time it is shown, then kept.
                        property Component page
                        property bool _loaded: false
                        readonly property bool _wanted: isCurrent && Popups.dashboardOpen
                        on_WantedChanged: if (_wanted) _loaded = true
                        Component.onCompleted: if (_wanted) _loaded = true
                        Loader {
                            anchors.fill: parent
                            active: slide._loaded
                            sourceComponent: slide.page
                        }
                        property real parallaxFactor: Anim.style === "parallax" ? 0.3 : 1.0
                        
                        property bool isIncoming: myIdx === pageArea.newIdx
                        property bool isOutgoing: myIdx === pageArea.oldIdx
                        property int slideDir: pageArea.newIdx > pageArea.oldIdx ? 1 : -1
                        
                        width: parent.width; height: parent.height
                        
                        x: {
                            if (Anim.style === "none" || Anim.style === "fade" || Anim.style === "scale" || Anim.style === "rise") return 0;
                            if (isIncoming) {
                                return slideDir * root.scaledPageWidth * (1.0 - pageArea.progress);
                            } else if (isOutgoing) {
                                return -slideDir * root.scaledPageWidth * parallaxFactor * pageArea.progress;
                            } else {
                                return myIdx < pageArea.newIdx ? -root.scaledPageWidth : root.scaledPageWidth;
                            }
                        }
                        
                        opacity: {
                            if (Anim.style === "none" || Anim.style === "slide") return 1.0;
                            if (Anim.style === "scale" || Anim.style === "rise") { if (isIncoming) return pageArea.progress; if (isOutgoing) return 1.0 - pageArea.progress; return 0.0; }
                            if (isIncoming) return pageArea.progress;
                            if (isOutgoing) return 1.0 - pageArea.progress;
                            return 0.0;
                        }
                        
                        y: {
                            if (Anim.style === "rise") {
                                if (isIncoming) return 30 * (1.0 - pageArea.progress);
                                if (isOutgoing) return -30 * pageArea.progress;
                            }
                            return 0;
                        }
                        
                        scale: {
                            if (Anim.style === "scale" || Anim.style === "rise") {
                                if (isIncoming) return 0.95 + 0.05 * pageArea.progress;
                                if (isOutgoing) return 1.0 + 0.05 * pageArea.progress;
                            }
                            return 1.0;
                        }
                        
                        visible: isCurrent || (isOutgoing && pageArea.progress < 1.0)
                    }

                    SlidePage {
                        myIdx: Pages.indexOf("home")
                        page: Component { Home.View { localScale: root.localScale } }
                    }

                    SlidePage {
                        myIdx: Pages.indexOf("stats")
                        page: Component { System.View { localScale: root.localScale } }
                    }

                    SlidePage {
                        myIdx: Pages.indexOf("kanban")
                        page: Component { Tasks.View { localScale: root.localScale } }
                    }

                    SlidePage {
                        myIdx: Pages.indexOf("config")
                        page: Component { Config.View { localScale: root.localScale } }
                    }

                    Keys.onEscapePressed: if (!Popups.colorPickerActive) SurfaceState.close()
                }
            }
        }
        }
    }
}
