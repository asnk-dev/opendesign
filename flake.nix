{
  description = "opendesign: Nix packaging for the OpenDesign desktop client";

  nixConfig = {
    extra-substituters = [
      "https://opendesign.cachix.org"
      "https://cache.asnk.io"
    ];
    extra-trusted-public-keys = [
      "opendesign.cachix.org-1:Caa435jF1S8I4XBFWauT5jPd0X92SVDyzXNj/VraSss="
      "cache.asnk.io:DKhl0+cwd1dbzpuDbpVkpAAZPOqRES6HxuUSRXEitgA="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/master";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      packageFor = system: nixpkgs.legacyPackages.${system}.callPackage ./package.nix { };
    in
    {
      packages = forAllSystems (
        system:
        let
          package = packageFor system;
        in
        {
          default = package;
          open-design = package;
        }
      );

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          package = self.packages.${system}.open-design;
          module = pkgs.callPackage ./tests/module-check.nix {
            nixosModule = ./nixos-module.nix;
            inherit (nixpkgs.lib) nixosSystem;
            package = self.packages.${system}.open-design;
          };
          home-manager = pkgs.callPackage ./tests/home-manager-check.nix {
            homeManagerModule = ./home-manager-module.nix;
            inherit (home-manager.lib) homeManagerConfiguration;
            package = self.packages.${system}.open-design;
          };
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);

      overlays.default = final: _prev: {
        open-design = final.callPackage ./package.nix { };
      };

      nixosModules.default =
        { lib, pkgs, ... }:
        {
          imports = [ ./nixos-module.nix ];
          programs.open-design.package = lib.mkDefault (
            self.packages.${pkgs.stdenv.hostPlatform.system}.open-design
          );
        };
      nixosModules.open-design = self.nixosModules.default;

      homeModules.default =
        { lib, pkgs, ... }:
        {
          imports = [ ./home-manager-module.nix ];
          programs.open-design.package = lib.mkDefault (
            self.packages.${pkgs.stdenv.hostPlatform.system}.open-design
          );
        };
      homeModules.open-design = self.homeModules.default;
    };
}
