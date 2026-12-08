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
import Quickshell

// Single source of truth for every brand identifier in QML.
// Mirrors src/scripts/brand.sh and nix/brand.nix — change all three together
// when rebranding (see "Rebrand checklist" in AGENTS.md).
QtObject {
    id: root

    // ── Base identifiers ──────────────────────────────────────────────────────
    readonly property string displayName: "Brain Shell"   // human-facing name
    readonly property string dirName:     "Brain_Shell"   // ~/.config/<dirName>, ~/.cache/<dirName>, ~/.local/src/<dirName>
    readonly property string slug:        "brain-shell"   // layer namespaces, CLI wrapper, systemd unit
    readonly property string idPrefix:    "BrainShell"    // compositor / system object names
    readonly property string envPrefix:   "BRAIN_SHELL_"  // environment variables
    readonly property string repoUrl:     "https://github.com/difrost/Brain_Shell"

    // ── Derived identifiers (cross-file contracts) ────────────────────────────
    // Layer namespaces must match the layer rules in
    // src/config/autostart/BrainShell-hyprland.lua and the Home Manager module.
    readonly property string frameNamespace: layerNamespace("frame")
    function layerNamespace(suffix) { return root.slug + "-" + suffix }

    // Hyprland submap used while the keybind editor captures a combo; must
    // match the submap defined in the generated keybind Lua.
    readonly property string submapClean: root.idPrefix + "_clean"

    readonly property string mixerSink:         root.idPrefix + "Mixer"     // screen-recording null sink
    readonly property string hotspotConnection: root.idPrefix + "Hotspot"   // NetworkManager profile
    readonly property string keybindFile:       root.dirName + "Keybinds"   // + ".lua"
    readonly property string bindDescPrefix:    root.displayName + ": "     // marks our own Hyprland binds
    readonly property string cliCommand:        root.slug                   // Nix wrapper binary
    readonly property string defaultWallpaperPrefix: root.slug + "-default-"

    // Value of an environment variable in the brand namespace ("" if unset).
    function env(name) { return Quickshell.env(root.envPrefix + name) ?? "" }
}
