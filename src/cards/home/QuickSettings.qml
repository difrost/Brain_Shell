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

import Quickshell
import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../../"
import "../../components"
import "../../components/sliders"
import "../../services/"

// Right column — brightness slider + scrollable quick-settings grid.

Panel {
    id: root
    padding: 0
    focus: true

    property real localScale: 1.0

    // ─────────────────────────────────────────────────────────────────────────
    //  Wi-Fi
    // ─────────────────────────────────────────────────────────────────────────
    // Wi-Fi and Bluetooth state come from NetworkService / BluetoothService
    // (Quickshell.Networking / Quickshell.Bluetooth over DBus, no polling).
    readonly property bool   wifiOn:   NetworkService.wifiEnabled
    readonly property string wifiSSID: NetworkService.ssid
    function _wifiToggle() {
        if (HotspotService.hotspotOn || HotspotService.hotspotBusy) return
        NetworkService.setWifiEnabled(!NetworkService.wifiEnabled)
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Bluetooth
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool   btOn:     BluetoothService.powered
    readonly property string btDevice: BluetoothService.connectedName
    function _btToggle() { BluetoothService.setPowered(!BluetoothService.powered) }

    // ─────────────────────────────────────────────────────────────────────────
    //  Night light / Caffeine / Airplane (QuickTogglesService)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool nightLightOn: QuickTogglesService.nightLightOn
    readonly property bool caffeineOn:   QuickTogglesService.caffeineOn
    readonly property bool airplaneOn:   QuickTogglesService.airplaneOn
    function _nightLightToggle() { QuickTogglesService.toggleNightLight() }
    function _caffeineToggle()   { QuickTogglesService.toggleCaffeine() }
    function _airplaneToggle()   { QuickTogglesService.toggleAirplane() }

    // ─────────────────────────────────────────────────────────────────────────
    //  Do Not Disturb
    // ─────────────────────────────────────────────────────────────────────────
    function _dndToggle() {
        ShellState.dnd = !ShellState.dnd
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Focus Mode — gaps are handled by HyprService (single path with IPC)
    // ─────────────────────────────────────────────────────────────────────────
    function _focusToggle() { ShellState.toggleFocusMode() }

    // ─────────────────────────────────────────────────────────────────────────
    //  Color Picker
    // ─────────────────────────────────────────────────────────────────────────
    property string pickerFormat: "HEX"
    property var sysThemeProc: Process {}

    function _pickerLaunch() {
        Popups.colorPickerActive = true;
        var fmt = root.pickerFormat;
        
        pickerProc.command = ["bash", "-c",
            "geom=$(slurp -p -b 00000000 -c 00000000 2>/dev/null) || exit 0; " +
            "rgb=$(grim -g \"$geom\" -t ppm - 2>/dev/null | tail -c 3 | od -An -t u1) || exit 0; " +
            "res=$(echo \"$rgb\" | awk -v fmt=\"" + fmt + "\" '{" +
            "  r=$1+0; g=$2+0; b=$3+0; " +
            "  if(fmt==\"RGB\") printf \"rgb(%d, %d, %d)\",r,g,b; " +
            "  else if(fmt==\"HSL\"){ " +
            "    rf=r/255;gf=g/255;bf=b/255; mx=rf;mn=rf; " +
            "    if(gf>mx)mx=gf; if(bf>mx)mx=bf; if(gf<mn)mn=gf; if(bf<mn)mn=bf; " +
            "    l=(mx+mn)/2; if(mx==mn){h=0;sv=0} else { d=mx-mn; " +
            "    sv=(l>0.5)?d/(2-mx-mn):d/(mx+mn); " +
            "    if(mx==rf)h=(gf-bf)/d+(gf<bf?6:0); else if(mx==gf)h=(bf-rf)/d+2; else h=(rf-gf)/d+4; h=h/6; } " +
            "    printf \"hsl(%d, %d%%, %d%%)\",int(h*360+0.5),int(sv*100+0.5),int(l*100+0.5); " +
            "  } else { " +
            "    printf \"#%02x%02x%02x\",r,g,b; " +
            "  } " +
            "}'); " +
            "if [ -n \"$res\" ]; then " +
            "  printf '%s' \"$res\" | { if command -v wl-copy >/dev/null 2>&1; then setsid -f wl-copy; else wl-copy; fi; }; " +
            "  echo \"$res\"; " +
            "fi"
        ];
        
        pickerProc.running = false;
        pickerProc.running = true;
    }
    property var pickerProc: Process {
        onExited: Popups.colorPickerActive = false
    }


    // ─────────────────────────────────────────────────────────────────────────
    //  UI
    // ─────────────────────────────────────────────────────────────────────────
    Column {
        anchors { fill: parent; margins: Math.round(12 * localScale) }
        spacing: 0

        // ── Integrated Brightness Slider ──────────────────────────────────────
        QuickBrightnessSlider {
            width: parent.width
            localScale: root.localScale
        }

        Rectangle {
            width: parent.width; height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
        }
        Item { width: parent.width; height: Math.round(8 * localScale) }

        Text {
            id: qsLbl; width: parent.width
            text: "QUICK SETTINGS"; font.pixelSize: Math.round(9 * localScale); font.weight: Font.Bold
            color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.55)
        }
        Item { width: parent.width; height: Math.round(8 * localScale) }

        // ── Tile grid ─────────────────────────────────────────────────────────
        Item {
            width:  parent.width
            height: root.height - Math.round(12 * localScale) - Math.round(52 * localScale) - 1 - Math.round(8 * localScale) - qsLbl.height - Math.round(8 * localScale)

            Flickable {
                id: flick
                anchors.fill:   parent
                contentWidth:   width
                contentHeight:  tileGrid.implicitHeight + Math.round(8 * localScale)
                clip:           true
                boundsBehavior: Flickable.StopAtBounds

                Grid {
                    id: tileGrid
                    width: flick.width
                    columns: 2; spacing: Math.round(6 * localScale)

                    readonly property real btnW: (width - spacing) / 2
                    readonly property real btnH: btnW * 0.85

                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: root.wifiOn && !HotspotService.hotspotOn
                        icon: (root.wifiOn && !HotspotService.hotspotOn) ? "󰤨" : "󰤭"; label: "Wi-Fi"
                        sublabel: (root.wifiOn && !HotspotService.hotspotOn) && root.wifiSSID !== "" ? root.wifiSSID : (HotspotService.hotspotOn ? "Used by Hotspot" : "")
                        onToggled: root._wifiToggle()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: root.btOn; icon: root.btOn ? "󰂱" : "󰂲"; label: "Bluetooth"
                        sublabel: root.btOn && root.btDevice !== "" ? root.btDevice : ""
                        onToggled: root._btToggle()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: root.airplaneOn; icon: "󰀝"; label: "Airplane Mode"
                        onToggled: root._airplaneToggle()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: HotspotService.hotspotOn || HotspotService.hotspotBusy
                        icon: "󰀃"
                        label: "Hotspot"
                        sublabel: HotspotService.hotspotLabel
                        onToggled: HotspotService.toggle()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: root.nightLightOn; icon: "󰖐"; label: "Night Light"
                        onToggled: root._nightLightToggle()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: root.caffeineOn; icon: "󰅶"; label: "Caffeine"
                        onToggled: root._caffeineToggle()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: ShellState.focusMode
                        icon: ShellState.focusMode ? "󱃕" : "󰍻"; label: "Focus Mode"
                        onToggled: root._focusToggle()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: ShellState.dnd; icon: ShellState.dnd ? "󰂛" : "󰂚"
                        label: "Do Not Disturb"
                        onToggled: root._dndToggle()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on:    ShellState.screenRecord || ScreenRecService.recording
                        icon:  ScreenRecService.recording ? "⏹" : "󰻂"
                        label: ScreenRecService.recording ? "Recording" : "Screen Capture"
                        onToggled: {
                            if (ScreenRecService.recording) {
                                ScreenRecService.stopRecording()
                            } else if (ShellState.screenRecord) {
                                ScreenRecService.cancelSetup()
                            } else {
                                capturePicker.toggle()
                            }
                        }
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on:       filterPicker.currentFilter !== ""
                        icon:     "󱡓"
                        label:    "Filter"
                        sublabel: filterPicker.currentFilter !== "" ? filterPicker.currentFilter : ""
                        onToggled: filterPicker.open()
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: false
                        icon: "󰈊"
                        label: "Picker"
                        sublabel: root.pickerFormat
                        onToggled: root._pickerLaunch()
                        onRightToggled: {
                            if (root.pickerFormat === "HEX") root.pickerFormat = "RGB";
                            else if (root.pickerFormat === "RGB") root.pickerFormat = "HSL";
                            else root.pickerFormat = "HEX";
                        }
                    }
                    QuickToggleTile {
                        width: tileGrid.btnW; height: tileGrid.btnH
                        localScale: root.localScale
                        on: PrefsService.darkMode
                        icon: PrefsService.darkMode ? "󰔎" : "󰖨"
                        label: "Theme Mode"
                        sublabel: PrefsService.darkMode ? "Dark Scheme" : "Light Scheme"
                        onToggled: {
                            PrefsService.darkMode = !PrefsService.darkMode
                            PrefsService.saveConfig()
                            sysThemeProc.command = ["bash", "-c", "gsettings set org.gnome.desktop.interface color-scheme " + (PrefsService.darkMode ? "'prefer-dark'" : "'prefer-light'")]  // shell-safe: constant values only
                            sysThemeProc.running = false; sysThemeProc.running = true
                            if (WallpaperService.currentWall !== "") {
                                WallpaperService.apply(WallpaperService.currentWall)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Floating Subcomponent Pickers ─────────────────────────────────────────
    QuickFilterPicker {
        id: filterPicker
        localScale: root.localScale
    }

    QuickScreenCapturePicker {
        id: capturePicker
        localScale: root.localScale
    }

    TapHandler {
        enabled: filterPicker.isOpen || capturePicker.isOpen
        onTapped: {
            filterPicker.close()
            capturePicker.close()
        }
    }
}
