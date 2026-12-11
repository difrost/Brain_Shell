-- Brain Shell — Hyprland integration (Lua format)
-- Require this file from your hyprland.lua:
--   require("path.to.BrainShell-hyprland")
--
-- On NixOS with the Home Manager module and systemd.enable = true, Brain Shell
-- and its daemons are managed by systemd user services — omit the exec_cmd
-- calls in the hyprland.start block and keep only the layer_rule entries.

-- Daemon autostarts (omit this block on NixOS when using the HM module)
hl.on("hyprland.start", function()
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("command -v brain-shell >/dev/null 2>&1 && brain-shell || qs -p " .. os.getenv("HOME") .. "/.local/src/Brain_Shell")
    hl.exec_cmd("bash -c 'if systemctl --user list-unit-files hyprpolkitagent.service >/dev/null 2>&1; then systemctl --user start hyprpolkitagent; elif command -v hyprpolkitagent >/dev/null 2>&1; then hyprpolkitagent; fi'")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)

-- Layer rules — always required regardless of install method
hl.layer_rule({
    match   = { namespace = "^brain-shell.*" },
    no_anim = true,
})

hl.layer_rule({
    match        = { namespace = "selection" },
    no_anim      = true,
    ignore_alpha = 1,
})

-- Dynamic keybinds managed by Brain Shell's visual keybind editor
local config_dir = os.getenv("BRAIN_SHELL_CONFIG_DIR")
if not config_dir or config_dir == "" then
    config_dir = os.getenv("HOME") .. "/.config/Brain_Shell"
end
local kb_path = config_dir .. "/ShellKeybindings.lua"
local f = io.open(kb_path, "r")
if f then
    f:close()
    -- A broken keybind file must not stop the rest of the Hyprland config.
    local ok, err = pcall(dofile, kb_path)
    if not ok then print("Brain Shell: failed to load " .. kb_path .. ": " .. tostring(err)) end
end
