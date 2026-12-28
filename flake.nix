{
  description = "nixman: manage a NixOS config repo and its fleet";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    # The agenix CLI that `nixman secret` / `nixman reencrypt` run
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, agenix }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (pkgs: rec {
        nixman = pkgs.callPackage ./default.nix { agenix = agenix.packages.${pkgs.stdenv.hostPlatform.system}.default; };
        default = nixman;
      });

      # Nix helpers for a config repo that follows nixman's layout: nixman.lib.mkLib { root = ./.; }
      lib.mkLib = import ./lib;

      # Installs nixman and adds the programs.nixman.* options (paths, aliases, fleet hub)
      nixosModules.default = { lib, pkgs, ... }: {
        imports = [ ./module.nix ];
        programs.nixman.agenixPackage = lib.mkDefault agenix.packages.${pkgs.stdenv.hostPlatform.system}.default;
      };
      nixosModules.nixman = self.nixosModules.default;

      checks = forAllSystems (pkgs: { nixman = self.packages.${pkgs.system}.nixman; });
    };
}
