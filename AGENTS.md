# AGENTS.md

Notes for contributors and coding agents working on this fork of Brain Shell.

## Platform baseline

- Qt >= 6.6, Quickshell >= 0.3, Hyprland >= 0.55 with a **Lua** config (`hyprland.lua`).
- Hyprlang (`hyprland.conf`) is not supported. `hypridle.conf`, `hyprlock.conf` and the
  matugen `colors.conf` template stay hyprlang because those tools still read it.

## Running and verifying

- Run: `quickshell -p <repo>` (watch the log for `ReferenceError` / `TypeError`).
- Static checks (no Qt needed, also a hard CI step): `tools/check.sh`
  - `tools/check_qml.py`: bracket balance, singletons used but not registered or not
    importable, ids referenced across files
  - `tools/check_imports.py`: relative import directories exist, local component types
    are reachable from each file's imports
  - `tools/gates.sh [repo] [gate...]`: rule gates `brand`, `hyprlang`, `tmp`,
    `bashconcat`, `card`, `updater` (see Rules)
  - `bash -n` on all shell scripts, `py_compile` on `src/scripts/*.py`
- CI (`.github/workflows/ci.yml`) also runs `qmllint` (syntax hard, warnings
  report-only), `shellcheck` and Nix parse/eval checks.
- Development may happen on machines without Quickshell/qmllint/shellcheck (e.g. macOS):
  run `tools/check.sh`, review diffs, then test on a Linux/Hyprland machine.

## Architecture

- `src/windows/ShellHost.qml`: root; one `DynamicSurface` (morphing frame + notches)
  and strut windows per monitor, the confirm dialog, the launcher window.
- State singletons (`src/state`): `SurfaceState` (active surface/content and owning
  screen), `Popups` (popup registry: surfaces, pins, toggles, hover logic),
  `ShellState`, `IpcManager` (all IPC targets).
- Core services (`src/services`), one instance for the shell: `HyprService` (only
  Hyprland integration: Lua dispatchers, `hyprctl eval`, desired state re-applied on
  reload), `NetworkService`/`WifiService` (Quickshell.Networking), `BluetoothService`
  (Quickshell.Bluetooth), `VpnService`, `HotspotService`, `QuickTogglesService`,
  `PrefsService`, `WallpaperService`, `KeybindService`, ...
- Persistence: `services/DataStore.qml` (a `components/JsonStore.qml` that reports errors
  through `StoreErrorService`). It parses the file, hands consumers the data or their
  `fallback` via `onReady`, keeps unparseable files as `<file>.corrupt-<timestamp>`, refuses
  writes after a failed load and writes atomically + debounced. A missing file is a normal
  first run, not an error. Never write files with shell commands.
- Keybindings: `KeybindService` owns `keybinds.json` (overrides of its defaults;
  `{ mods: "", key: "" }` = unbound) and generates `ShellKeybindings.lua`, rewriting it and
  reloading Hyprland only when the content changes. Editors stage changes and call
  `applyChanges()` once; combos are compared with `comboKey()`. Every `dofile` of a
  generated or user-copied Lua file goes through `pcall`.
- Popups are created on first open (`components/LazyPopup.qml`); with
  `popupScreenMode: "focused"` each `DynamicSurface` uses its per-screen view
  (`sActiveContent`, `sIs*Expanded`) of `SurfaceState`.
- Dashboard pages are cards (`src/cards`, see below); the app launcher is standalone
  (`src/launcher`, IPC `launcher`).
- Temp files: `Paths.runtimeDir` (`$XDG_RUNTIME_DIR/<slug>`, created 0700).

## Rules

- **Brand:** never hardcode brand identifiers (name, `Brain_Shell` dir, `brain-shell` slug,
  `BrainShell` prefix, `BRAIN_SHELL_` env vars, repo URL). Use:
  - QML: `Brand` singleton (`src/utils/Brand.qml`, e.g. `Brand.displayName`, `Brand.env("X")`).
  - Shell: `. "$(dirname "${BASH_SOURCE[0]}")/brand.sh"` then `$BRAND_*` / `brand_env X`.
  - Nix: `import ./brand.nix` (or `../brand.nix`).
- **Shell commands:** never interpolate data into `bash -c` strings. Pass arguments via
  `Process.command` argv, or `["bash", "-c", "<static script using \"$1\">", "_", arg]`.
  A line that only concatenates constants gets a `// shell-safe: <reason>` marker.
- **Hyprland:** Lua configs only, everything through `HyprService` (no `hyprctl keyword`,
  no hyprlang dispatcher syntax).
- **Popups:** register new popups in `Popups.registry`; open/close via
  `Popups.togglePopup/openPopup/notchClick`, not by hand.
- **Licence headers (AGPL-3.0):** never remove existing copyright notices from upstream code.
  Files derived from upstream code (modified, moved or split out of upstream files) keep the
  original notice and add `Copyright (C) 2026 Jacek Luczak`. Files written entirely in this
  fork carry only `Copyright (C) 2026 Jacek Luczak` with the same AGPL header.

## Dashboard cards

Dashboard pages live in `src/cards/<id>/` (`home`, `system`, `tasks`, `config`):
`View.qml` is the page (layout only), `Backend.qml` (where present) owns the page's
state and services once for the whole shell, other files are the card's widgets.
`src/cards/Pages.qml` is the registry (id, IPC target, icon, label, width, pinned);
add a page there and in `Dashboard.qml`. Views must not own processes, timers or file
I/O; cards may use core services, core services never depend on cards.

## Rebrand checklist

When the fork gets its new name:

1. Update the values in the three brand sources (keep them identical):
   `src/utils/Brand.qml`, `src/scripts/brand.sh`, `nix/brand.nix`.
2. Update static files that external tools or users read directly (they cannot use the brand
   layer): `flake.nix` `description`, `src/config/matugen.toml`, `src/config/hypridle.conf`,
   `src/config/hyprlock.conf`, `src/config/autostart/*` (including the file names),
   `src/config/brain-shell-colors.json.example` (file name), `src/assets/wallpapers/brain-shell-default-*`
   (file names, see `Brand.defaultWallpaperPrefix`).
3. Update the product line (` * Brain Shell`) in file headers; keep the copyright lines.
4. Update the bootstrap brand block at the top of `install.sh` (used by `curl | bash` runs before
   a checkout exists; must mirror `brand.sh`), the installer banner art, README (URLs, badges),
   CONTRIBUTING and CI workflow names. `dots-extra/install-arch.sh` sources `brand.sh` itself.
5. Add a one-time migration for existing users: move `~/.config/<old dir>`,
   `~/.cache/<old dir>`, `~/.local/src/<old dir>`; regenerate the keybind Lua and the autostart
   Lua (copied files in `~/.config/<dir>` are never overwritten); Nix users change
   `programs.<old slug>` to `programs.<new slug>`.
