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
import "../"

QtObject {
    id: root

    // Environment overrides (priority 1)
    readonly property string envInstallDir: Brand.env("INSTALL_DIR")
    readonly property string envConfigDir:  Brand.env("CONFIG_DIR")
    readonly property string envIsNix:      Brand.env("NIX")

    // Fallback detection (priority 2 & 3)
    readonly property string defaultInstallDir: Quickshell.env("HOME") + "/.local/src/" + Brand.dirName
    readonly property string defaultConfigDir:  Quickshell.env("HOME") + "/.config/" + Brand.dirName

    readonly property string installDir: (envInstallDir && envInstallDir !== "") ? envInstallDir : (Quickshell.shellDir !== "" ? Quickshell.shellDir : defaultInstallDir)
    readonly property string configDir:  (envConfigDir && envConfigDir !== "") ? envConfigDir : defaultConfigDir
    readonly property string userDataDir: configDir + "/src/user_data"

    readonly property bool isNix: envIsNix === "1" || installDir.indexOf("/nix/store") !== -1

    // Per-user runtime directory for temp files (cava configs, clipboard
    // previews). Lives under $XDG_RUNTIME_DIR (0700, tmpfs); create it with
    // `mkdir -p -m 700` before use.
    readonly property string runtimeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/" + Brand.slug

    // Detached shell command that restarts the running shell instance.
    readonly property string restartCommand: isNix
        ? "nohup bash -c 'sleep 0.3; if systemctl --user is-active " + Brand.slug + ".service &>/dev/null; then systemctl --user restart " + Brand.slug + ".service; else pkill -x quickshell 2>/dev/null; sleep 0.3; " + Brand.cliCommand + "; fi' >/dev/null 2>&1 &"
        : "nohup bash -c 'sleep 0.3; pkill -x quickshell 2>/dev/null; pkill -x qs 2>/dev/null; sleep 0.3; if command -v qs &>/dev/null; then qs -p \"" + installDir + "\"; else quickshell -p \"" + installDir + "\"; fi' >/dev/null 2>&1 &"
}
