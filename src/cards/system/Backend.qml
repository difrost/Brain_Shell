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
import "../../"
import "../../services/system"

// System card backend: owns all stats services once for the whole shell
// (previously one set per monitor, inside the view). They only poll while
// the System page is actually shown.
Item {
    id: root
    visible: false

    readonly property bool active: Popups.dashboardOpen && Popups.dashboardPage === "stats"

    readonly property alias cpu:     cpuSvc
    readonly property alias mem:     memSvc
    readonly property alias net:     netSvc
    readonly property alias thermal: thermalSvc
    readonly property alias fan:     fanSvc
    readonly property alias disk:    diskSvc
    readonly property alias envy:    envySvc
    readonly property alias cpuFreq: cpuFreqSvc
    readonly property alias gpu:     gpuSvc

    CpuService         { id: cpuSvc;     active: root.active }
    MemService         { id: memSvc;     active: root.active }
    NetService         { id: netSvc;     active: root.active }
    ThermalService     { id: thermalSvc; active: root.active }
    FanControl         { id: fanSvc;     active: root.active }
    DiskService        { id: diskSvc;    active: root.active }
    EnvyControlService { id: envySvc }
    CpuFreqService     { id: cpuFreqSvc; active: root.active }
    GpuService {
        id:       gpuSvc
        active:   root.active
        envyMode: envySvc.currentMode
    }
}
