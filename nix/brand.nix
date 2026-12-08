# Brand identifiers for the Nix packaging (Brain Shell fork).
# Mirrors src/utils/Brand.qml and src/scripts/brand.sh — change all three
# together when rebranding (see "Rebrand checklist" in AGENTS.md).
let
  dirName = "Brain_Shell";
in
{
  displayName = "Brain Shell";
  inherit dirName;
  slug = "brain-shell";
  idPrefix = "BrainShell";
  envPrefix = "BRAIN_SHELL_";
  repoUrl = "https://github.com/difrost/Brain_Shell";
  keybindFile = dirName + "Keybinds.lua";
}
