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
import Quickshell
import Quickshell.Io
import "../"
import "../components"
pragma Singleton

QtObject {
    id: root

    property var _data: ({})
    property bool _loaded: false

    // Atomic, debounced persistence (format unchanged).
    property var _fileView: JsonStore {
        path: ShellState.userDataDir + "/app_frecency.json"
        onLoaded: {
            var content = text()
            try {
                root._data = content.trim() === "" ? {} : JSON.parse(content)
            } catch (e) {
                root._fileView.reportError("parse", e)
                root._data = {}
            }
            root._loaded = true
        }
        onLoadFailed: function(error) { root._data = {}; root._loaded = true }
        onErrorReported: function(operation, path, details) {
            StoreErrorService.report(path, operation, details)
        }
    }

    function _save() {
        root._fileView.save(JSON.stringify(root._data))
    }

    function recordLaunch(appId) {
        if (!appId || !_loaded) return
        
        var now = Math.floor(Date.now() / 1000)
        var appData = root._data[appId] || { timestamps: [] }
        
        appData.timestamps.unshift(now)
        if (appData.timestamps.length > 10) {
            appData.timestamps = appData.timestamps.slice(0, 10)
        }
        
        root._data[appId] = appData
        _save()
    }

    function getScore(appId) {
        if (!appId || !_loaded || !root._data[appId]) return 0
        
        var now = Math.floor(Date.now() / 1000)
        var timestamps = root._data[appId].timestamps
        var score = 0
        
        for (var i = 0; i < timestamps.length; i++) {
            var age = now - timestamps[i]
            if (age < 14400)         score += 100
            else if (age < 86400)    score += 70
            else if (age < 259200)   score += 50
            else if (age < 604800)   score += 30
            else if (age < 1209600)  score += 10
            else                     score += 1
        }
        
        return score
    }

    function sortApps(appsArray) {
        if (!appsArray) return []
        
        return appsArray.slice().sort(function(a, b) {
            var scoreA = root.getScore(a.id)
            var scoreB = root.getScore(b.id)
            
            if (scoreA !== scoreB) {
                return scoreB - scoreA
            }
            
            var nameA = (a.name || "").toLowerCase()
            var nameB = (b.name || "").toLowerCase()
            return nameA.localeCompare(nameB)
        })
    }
}
