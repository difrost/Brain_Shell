{
  # Must stay a string literal (flake requirement) — update when rebranding.
  description = "Brain Shell - Modular session shell for Hyprland";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      brand = import ./nix/brand.nix;

      # Only targets Linux (Wayland/Hyprland requirement).
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      # Single pkgs instance per system (no repeated imports).
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = nixpkgs.legacyPackages.${system};
          }
        );
    in
    {
      packages = forAllSystems (
        { pkgs, ... }:
        let
          pkg = pkgs.callPackage ./nix/package.nix {
            runtimeDeps = import ./nix/deps.nix pkgs;
          };
        in
        {
          ${brand.slug} = pkg;
          default = pkg;
        }
      );

      apps = forAllSystems (
        { system, ... }:
        let
          app = {
            type = "app";
            program = "${self.packages.${system}.default}/bin/${brand.slug}";
          };
        in
        {
          default = app;
          ${brand.slug} = app;
        }
      );

      devShells = forAllSystems (
        { pkgs, ... }:
        {
          default = pkgs.mkShell {
            packages = (import ./nix/deps.nix pkgs) ++ [
              pkgs.nixfmt-rfc-style
            ];
            shellHook = ''
              export QT_QPA_PLATFORMTHEME=qt6ct
              export ${brand.envPrefix}CONFIG_DIR="$HOME/.config/${brand.dirName}"
            '';
          };
        }
      );

      formatter = forAllSystems ({ pkgs, ... }: pkgs.nixfmt-rfc-style);

      overlays.default = final: _prev: {
        ${brand.slug} = self.packages.${final.stdenv.hostPlatform.system}.default;
      };

      nixosModules.default = import ./nix/modules/nixos.nix self;
      homeManagerModules = {
        default = import ./nix/modules/home-manager.nix self;
        ${brand.slug} = import ./nix/modules/home-manager.nix self;
      };
    };
}
