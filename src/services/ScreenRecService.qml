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
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland   // focusedMonitor for fullscreen capture
import "../"

// ScreenRecService — owns all screen recording state.
//
// Audio routing (fixed):
//   none        → no -a flag; launch directly
//   mic only    → pactl get-default-source → pass directly to wf-recorder
//   system only → the mixer null sink (Brand.mixerSink) + loopback from sink.monitor
//   both        → the mixer null sink (Brand.mixerSink) + loopback from sink.monitor
//                 + loopback from default source (mic)
//
// The null sink is torn down after every recording (saved or discarded).
// Notifications are sent via notify-send with action buttons (requires
// libnotify ≥ 0.8 and a daemon that supports actions, e.g. dunst/mako).

QtObject {
    id: root

    property real popupTargetX: 0
    property real popupTargetWidth: 0
    
    
    
    

    // ── Backends ──────────────────────────────────────────────────────────────
    // wf-recorder is the default; the other two are useful when it struggles
    // (gpu-screen-recorder for GPU encoding, wl-screenrec as a lighter
    // alternative). The chosen binary is also what stop/discard signals.
    readonly property var backends: [
        { id: "wf",   label: "wf-recorder",  binary: "wf-recorder" },
        { id: "gsr",  label: "GPU Recorder", binary: "gpu-screen-recorder" },
        { id: "wlsr", label: "wl-screenrec", binary: "wl-screenrec" },
    ]

    readonly property string backendBinary: {
        var b = root.backends.find(function(x) { return x.id === PrefsService.screenrecBackend })
        return b ? b.binary : "wf-recorder"
    }

    // Which backend binaries are actually installed. The options panel dims the
    // ones that are missing, and startRecording() refuses to launch them rather
    // than silently producing nothing.
    property var backendAvailable: ({})
    readonly property bool selectedBackendAvailable:
        root.backendAvailable[PrefsService.screenrecBackend] !== false

    function backendLabelFor(id) {
        var b = root.backends.find(function(x) { return x.id === id })
        return b ? b.label : id
    }

    function probeBackends() {
        _probeProc.running = false
        _probeProc.running = true
    }

    property var _probeProc: Process {
        running: true
        command: ["bash", "-c",
            "for b in wf-recorder gpu-screen-recorder wl-screenrec; do " +
            "command -v \"$b\" >/dev/null 2>&1 && echo \"$b 1\" || echo \"$b 0\"; done"]
        stdout: StdioCollector {
            id: probeOut
            onStreamFinished: {
                var map = {}
                var byBinary = {}
                for (var i = 0; i < root.backends.length; i++)
                    byBinary[root.backends[i].binary] = root.backends[i].id
                var lines = probeOut.text.trim().split("\n")
                for (var j = 0; j < lines.length; j++) {
                    var parts = lines[j].trim().split(" ")
                    if (parts.length === 2 && byBinary[parts[0]] !== undefined)
                        map[byBinary[parts[0]]] = parts[1] === "1"
                }
                root.backendAvailable = map
            }
        }
    }

    // ── Display helpers ───────────────────────────────────────────────────────
    readonly property var _captureIcons:  ({ screen: "󰍹", window: "󱂬", region: "󰩭" })
    readonly property var _captureLabels: ({ screen: "Screen", window: "Window", region: "Region" })
    readonly property string captureIcon:  _captureIcons[PrefsService.screenrecCaptureTarget]  ?? "󰍹"
    readonly property string captureLabel: _captureLabels[PrefsService.screenrecCaptureTarget] ?? "Screen"

    readonly property string audioLabel: {
        if (PrefsService.screenrecAudioMic && PrefsService.screenrecAudioSystem) return "Mic + Sys"
        if (PrefsService.screenrecAudioMic)                return "Mic"
        if (PrefsService.screenrecAudioSystem)             return "Sys"
        return "Non"
    }

    // ── Expansion state ─────────────────────────
    property bool optionsExpanded: false
    
    property var _expandTimer: Timer {
        interval: 250
        onTriggered: root.optionsExpanded = true
    }
    
    property var _closeTimer: Timer {
        interval: 100
        onTriggered: root.optionsExpanded = false
    }
    
    function requestExpand() {
        _closeTimer.stop()
        if (!optionsExpanded) _expandTimer.restart()
    }
    
    function keepExpanded() {
        _closeTimer.stop()
        _expandTimer.stop()
        root.optionsExpanded = true
    }
    
    function scheduleClose() {
        _expandTimer.stop()
        _closeTimer.restart()
    }

    // ── Recording state ───────────────────────────────────────────────────────
    property bool   recording:      false
    property int    elapsed:        0
    property string _currentFile:   ""   // tracked so discard can delete it
    property bool   _discarding:    false // true when discardRecording() was called
    property bool   _usingNullSink: false // true while the mixer null sink is active

    readonly property string elapsedDisplay: {
        var m = Math.floor(elapsed / 60)
        var s = elapsed % 60
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    }

    property var _elapsedTimer: Timer {
        interval: 1000
        running:  root.recording
        repeat:   true
        onTriggered: root.elapsed++
    }

    // ── Audio bars — 6 bars, always active during recording ───────────────────
    property var audioBars: [0, 0, 0, 0, 0, 0]


    // ── Recording process ─────────────────────────────────────────────────────
    property string _pendingGeometry: ""
    property string _resolvedAudioDevice: ""

    property var _windowPickerProc: Process {
        command: []
        running: false
        stdout: StdioCollector {
            id: windowPickerOut
            onStreamFinished: {
                var g = windowPickerOut.text.trim()
                if (root._validGeometry(g)) root._pendingGeometry = g
            }
        }
        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0 && root._pendingGeometry !== "")
                root._resolveAudio()
            else
                root._pendingGeometry = ""
        }
    }

    property var _regionPickerProc: Process {
        command: []
        running: false
        stdout: StdioCollector {
            id: regionPickerOut
            onStreamFinished: {
                var g = regionPickerOut.text.trim()
                if (root._validGeometry(g)) root._pendingGeometry = g
            }
        }
        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0 && root._pendingGeometry !== "")
                root._resolveAudio()
            else
                root._pendingGeometry = ""
        }
    }

    // Step 1: resolve/set up audio device, then launch.
    // Reads the resolved device name from stdout (last non-empty line).
    property var _audioDeviceProc: Process {
        command: []
        running: false
        stdout: SplitParser {
            onRead: function(line) {
                var s = line.trim()
                if (s !== "") root._resolvedAudioDevice = s
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._launch()
        }
    }

    // ── Audio resolution ──────────────────────────────────────────────────────
    //
    // none:        call _launch() immediately — no audio device, no null sink.
    // mic only:    get default PulseAudio source; pass straight to the recorder.
    // system only: create the mixer null sink (Brand.mixerSink), route sink.monitor into it.
    // both:        create the mixer null sink (Brand.mixerSink), route sink.monitor AND
    //              default source (mic) into it via two loopback modules.
    //
    // Only modules that reference our own sink are ever unloaded; the user's
    // other loopback / null-sink modules are left alone.

    // Unloads every module whose arguments reference the sink named $1.
    readonly property string _unloadOwnModules:
        "pactl list short modules 2>/dev/null " +
        "| awk -v a=\"sink_name=$1\" -v b=\"sink=$1\" 'index($0, a) || index($0, b) { print $1 }' " +
        "| while read -r id; do pactl unload-module \"$id\" 2>/dev/null; done"

    // $1 = sink name, $2 = "1" to also route the default mic. Prints the
    // device to record from as the last line.
    readonly property string _mixerScript:
        _unloadOwnModules + "\n" +
        "pactl load-module module-null-sink sink_name=\"$1\" >/dev/null || exit 1\n" +
        "sleep 0.3\n" +
        "pactl load-module module-loopback sink=\"$1\" source=\"$(pactl get-default-sink).monitor\" >/dev/null\n" +
        "if [ \"$2\" = 1 ]; then pactl load-module module-loopback sink=\"$1\" source=\"$(pactl get-default-source)\" >/dev/null; fi\n" +
        "printf '%s.monitor\\n' \"$1\"\n"

    function _resolveAudio() {
        root._resolvedAudioDevice = ""
        root._usingNullSink       = false

        if (!PrefsService.screenrecAudioMic && !PrefsService.screenrecAudioSystem) {
            // No audio — skip device resolution entirely
            root._launch()
            return
        }

        if (PrefsService.screenrecAudioMic && !PrefsService.screenrecAudioSystem) {
            // Mic only — use the default source directly; no null sink needed
            _audioDeviceProc.command = ["pactl", "get-default-source"]
            _audioDeviceProc.running = false
            _audioDeviceProc.running = true
            return
        }

        // System audio (alone or combined with mic) — needs the mixer null sink
        root._usingNullSink = true
        _audioDeviceProc.command = ["bash", "-c", root._mixerScript, "_",
            Brand.mixerSink, PrefsService.screenrecAudioMic ? "1" : "0"]
        _audioDeviceProc.running = false
        _audioDeviceProc.running = true
    }

    // ── Null-sink teardown — run after every recording ends ───────────────────
    property var _cleanupAudioProc: Process { command: []; running: false }

    function _teardownNullSink() {
        if (!root._usingNullSink) return
        root._usingNullSink = false
        _cleanupAudioProc.command = ["bash", "-c", root._unloadOwnModules, "_", Brand.mixerSink]
        _cleanupAudioProc.running = false
        _cleanupAudioProc.running = true
    }

    // ── Notification process ──────────────────────────────────────────────────
    // Uses notify-send --wait + --action (libnotify ≥ 0.8 required).
    // Saved recording: shows "View Folder" (xdg-open dir) and "Open in MPV".
    property var _notifyProc: Process { command: []; running: false }

    // $1 = recording file, $2 = backend binary (for the error message).
    // The backend exiting is not proof it worked — a missing binary or an
    // unsupported codec dies immediately and writes nothing — so check the
    // file actually landed before claiming "Saved".
    readonly property string _savedNotifyScript:
        "if [ -s \"$1\" ]; then\n" +
        "  ACTION=$(notify-send --app-name ScreenRec --icon video-x-generic " +
              "--action 'view=View Folder' --action 'open=Open in MPV' --wait 'Recording Saved' \"$1\")\n" +
        "  case \"$ACTION\" in\n" +
        "    view) xdg-open \"$(dirname \"$1\")\" ;;\n" +
        "    open) mpv \"$1\" ;;\n" +
        "  esac\n" +
        "else\n" +
        "  rm -f \"$1\"\n" +
        "  notify-send --app-name ScreenRec --icon dialog-error -u critical 'Recording Failed' " +
              "\"$2 did not produce a file. Check that it is installed and supports your GPU/codec.\"\n" +
        "fi\n"

    // ── Recorder process ──────────────────────────────────────────────────────
    property var _recProc: Process {
        command: []
        running: false
        onExited: function(exitCode, exitStatus) {
            var savedFile = root._currentFile   // capture before it is cleared

            root.recording        = false
            root.elapsed          = 0
            root._pendingGeometry = ""
            root._currentFile     = ""
            root._cavaRecProc.running = false
            root.audioBars        = [0, 0, 0, 0, 0, 0]
            ShellState.screenRecord = false

            // Always tear down the null sink (no-op when mic-only or no-audio)
            root._teardownNullSink()

            if (root._discarding && savedFile !== "") {
                _notifyProc.command = ["bash", "-c",
                    "rm -f \"$1\" && notify-send --app-name ScreenRec --icon video-x-generic " +
                    "'Recording Discarded' 'The recording was deleted.'", "_", savedFile]
                _notifyProc.running = false
                _notifyProc.running = true
                root._discarding = false
            } else if (!root._discarding && savedFile !== "") {
                _notifyProc.command = ["bash", "-c", root._savedNotifyScript, "_", savedFile, root.backendBinary]
                _notifyProc.running = false
                _notifyProc.running = true
            }
        }
    }

    // Recorder argv (no shell parsing of any value). The caller wraps it in a
    // small script that creates the save directory and then execs the
    // backend, so _recProc.processId is the recorder itself and
    // _signalBackend() can SIGINT it directly.
    function _buildArgv() {
        var saveDir = PrefsService.screenrecSaveDir.replace(/^~/, Quickshell.env("HOME")).replace(/\/+$/, "")
        var ts  = Qt.formatDateTime(new Date(), "yyyyMMdd_HHmmss")
        var file = saveDir + "/" + ts + ".mp4"
        root._currentFile = file

        var fps = String(PrefsService.screenrecFramerate > 0 ? PrefsService.screenrecFramerate : 30)
        var hasAudio = (PrefsService.screenrecAudioMic || PrefsService.screenrecAudioSystem)
                       && root._resolvedAudioDevice !== ""
        var geom = root._pendingGeometry
        // Fullscreen capture must name an output: wl-screenrec requires --output
        // whenever more than one display is connected, and gpu-screen-recorder's
        // "screen" target grabs the first enumerated monitor rather than the
        // focused one. Both take the Hyprland monitor name.
        var monitor = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : (Hyprland.monitors.length > 0 ? Hyprland.monitors[0].name : "")
        var argv

        if (PrefsService.screenrecBackend === "gsr") {
            argv = ["gpu-screen-recorder", "-f", fps, "-k", "h264", "-cursor", "yes", "-o", file]
            if (geom !== "") {
                // "X,Y WxH" -> WxH+X+Y
                var parts = geom.split(" ")
                argv = argv.concat(["-w", "region", "-region", parts[1] + "+" + parts[0].replace(",", "+")])
            } else {
                argv = argv.concat(["-w", monitor !== "" ? monitor : "screen"])
            }
            // gpu-screen-recorder only accepts PulseAudio/PipeWire nodes under a
            // "device:" prefix; a bare node name is rejected or records silence.
            if (hasAudio) argv = argv.concat(["-a", "device:" + root._resolvedAudioDevice])
        } else if (PrefsService.screenrecBackend === "wlsr") {
            argv = ["env", "-u", "LIBVA_DRIVER_NAME", "wl-screenrec", "-f", file, "-b", "2 MB", "--max-fps", fps]
            if (geom !== "")          argv = argv.concat(["-g", geom])
            else if (monitor !== "")  argv = argv.concat(["--output", monitor])
            if (hasAudio) argv = argv.concat(["--audio", "--audio-device", root._resolvedAudioDevice])
        } else {
            argv = ["wf-recorder", "-c", "libx264",
                    "-x", "yuv420p",
                    "-r", fps,                       // Configurable FPS
                    "-p", "preset=fast",             // Faster encoding speed
                    "-p", "crf=20",                  // Balanced quality/medium size
                    "-p", "profile=main",            // Maximum web/Discord compatibility
                    "-p", "color_range=tv",          // Fixes washed out blacks/whites
                    "-p", "colorspace=bt709",        // Tags the correct HD color matrix
                    "-p", "color_primaries=bt709",
                    "-p", "color_trc=bt709",
                    "-f", file]
            if (geom !== "") argv = argv.concat(["-g", geom])
            // Use --audio=DEVICE (matches wf-recorder working script convention)
            if (hasAudio) argv.push("--audio=" + root._resolvedAudioDevice)
        }
        return { dir: saveDir, argv: argv }
    }

    function _launch() {
        var r = root._buildArgv()
        _recProc.command = ["bash", "-c", "mkdir -p \"$1\" && shift && exec \"$@\"", "_", r.dir].concat(r.argv)
        _recProc.running = false
        _recProc.running = true
        root.recording   = true
        root.elapsed     = 0
        root.optionsExpanded = false
        if (root._resolvedAudioDevice !== "")
            _startCavaWithSource(root._resolvedAudioDevice)
    }

    // slurp prints "X,Y WxH"; anything else is rejected before it reaches the recorder.
    function _validGeometry(g) { return /^-?\d+,-?\d+ \d+x\d+$/.test(g) }

    function startRecording() {
        // Refuse rather than launch a backend that is not installed: the process
        // would exit instantly and the only feedback would be the generic
        // "Recording Failed" toast after the fact.
        if (!root.selectedBackendAvailable) {
            _notifyProc.command = ["notify-send", "--app-name", "ScreenRec",
                "--icon", "dialog-error", "-u", "critical", "Recording Backend Missing",
                root.backendBinary + " is not installed. Pick another backend or install it."]
            _notifyProc.running = false
            _notifyProc.running = true
            return
        }
        root.optionsExpanded = false
        root._pendingGeometry = ""
        root._discarding      = false
        if (PrefsService.screenrecCaptureTarget === "screen") {
            root._resolveAudio()
        } else if (PrefsService.screenrecCaptureTarget === "window") {
            _windowPickerProc.command = [
                "bash", "-c",
                "hyprctl clients -j | python3 -c \"" +
                "import sys,json; ws=json.load(sys.stdin); " +
                "[print(str(w['at'][0])+','+str(w['at'][1])+' '+str(w['size'][0])+'x'+str(w['size'][1])) " +
                "for w in ws if w['mapped']]\" | slurp"
            ]
            _windowPickerProc.running = false
            _windowPickerProc.running = true
        } else {
            _regionPickerProc.command = [
                "bash", "-c",
                "hyprctl monitors -j | python3 -c \"" +
                "import sys,json; ms=json.load(sys.stdin); " +
                "[print(str(m['x'])+','+str(m['y'])+' '+str(m['width'])+'x'+str(m['height'])) for m in ms]\" | slurp"
            ]
            _regionPickerProc.running = false
            _regionPickerProc.running = true
        }
    }

    // SIGINT the recorder directly by pid. _launch() execs the backend so it
    // replaces the bash wrapper, making _recProc.processId the backend itself.
    // pkill by name cannot work here: Linux caps /proc/pid/comm at 15 chars, so
    // "gpu-screen-recorder" (19) never matches, and pkill -f would also hit
    // unrelated command lines containing the binary name.
    function _signalBackend() {
        if (_recProc.processId) _recProc.signal(2)   // SIGINT
    }

    function stopRecording() {
        root._signalBackend()
    }

    function discardRecording() {
        root._discarding = true
        // Interrupt the backend; _recProc.onExited will see _discarding=true
        // and handle deleting the file and showing the discarded notification.
        root._signalBackend()
    }


    function cancelSetup() {
        root.optionsExpanded = false
        ShellState.screenRecord = false
    }


    // ── Cava — runs during recording, source mirrors wf-recorder's audio ──────
    property var _cavaRecProc: Process {
        command: []
        running: false
        stdout: SplitParser {
            onRead: function(line) {
                if (!root.recording) return
                var t = line.trim()
                if (t === "") return
                if (t.endsWith(";")) t = t.slice(0, -1)
                var parts = t.split(";")
                if (parts.length !== 12) return
                var bars = []
                for (var i = 0; i < 12; i++) bars.push(parseInt(parts[i]) || 0)
                root.audioBars = bars
            }
        }
    }

    function _startCavaWithSource(src) {
        var config =
            "[general]\nbars = 12\nframerate = 20\nnoise_reduction = 77\n\n" +
            "[output]\nmethod = raw\nraw_target = /dev/stdout\n" +
            "data_format = ascii\nascii_max_range = 100\n" +
            "bar_delimiter = 59\nframe_delimiter = 10\n\n" +
            "[input]\nmethod = pulse\nsource = " + src + "\n"

        // $1 = runtime dir, $2 = config text
        _cavaRecProc.command = ["bash", "-c",
            "mkdir -p -m 700 \"$1\" && printf '%s\\n' \"$2\" > \"$1/cava_rec.ini\" && " +
            "exec cava -p \"$1/cava_rec.ini\" 2>/dev/null",
            "_", Paths.runtimeDir, config]
        _cavaRecProc.running = false
        _cavaRecProc.running = true
    }
}
