# NixOS module — system-level configuration.
self:
{
  config,
  pkgs,
  lib,
  ...
}:
let
  brand = import ../brand.nix;
  cfg = config.programs.${brand.slug};
  system = pkgs.stdenv.hostPlatform.system;
in
{
  imports = [
    (lib.mkRemovedOptionModule [ "programs" brand.slug "configFormat" ]
      "Only Lua Hyprland configs (Hyprland 0.55+) are supported.")
  ];

  options.programs.${brand.slug} = {
    enable = lib.mkEnableOption "${brand.displayName} session";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${system}.default;
      defaultText = lib.literalExpression "${brand.slug}.packages.\${system}.default";
      description = "The ${brand.displayName} package to install.";
    };

    terminal = lib.mkOption {
      type = lib.types.str;
      default = "kitty";
      description = "Terminal emulator used by ${brand.displayName} keybinds.";
    };

    wallpaperDaemon = lib.mkOption {
      type = lib.types.enum [
        "awww"
        "hyprpaper"
        "swaybg"
      ];
      default = "awww";
      description = "Wallpaper daemon to use with ${brand.displayName}.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.programs.hyprland.enable;
        message = "programs.${brand.slug} requires programs.hyprland.enable = true.";
      }
    ];

    environment.systemPackages = (import ../deps.nix pkgs) ++ [ cfg.package ];

    programs.hyprland.enable = lib.mkDefault true;
    security.polkit.enable = lib.mkDefault true;
    hardware.bluetooth.enable = lib.mkDefault true;
    networking.networkmanager.enable = lib.mkDefault true;

    fonts.packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      nerd-fonts.symbols-only
      material-symbols
    ];

    environment.variables = {
      QT_QPA_PLATFORMTHEME = "qt6ct";
      "${brand.envPrefix}TERMINAL" = cfg.terminal;
      "${brand.envPrefix}WALLPAPER_DAEMON" = cfg.wallpaperDaemon;
    };

    services.pipewire = {
      enable = lib.mkDefault true;
      alsa.enable = lib.mkDefault true;
      pulse.enable = lib.mkDefault true;
    };
    services.blueman.enable = lib.mkDefault true;
    services.upower.enable = lib.mkDefault true;

    xdg.portal = {
      enable = lib.mkDefault true;
      extraPortals = [
        pkgs.xdg-desktop-portal-hyprland
        pkgs.xdg-desktop-portal-gtk
      ];
    };
  };
}
