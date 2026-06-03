{
  description = "Crowdstrike Falcon Sensor for NixOS (from local .deb)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = {
    self,
    nixpkgs,
    ...
  }: let
    systems = [ "x86_64-linux" "aarch64-linux" ];
    forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f system);

    # For the primary amd64 deb, packages are most useful on x86_64-linux.
    # aarch64 users should swap the src in falcon-sensor-unwrapped.nix.
    mkPkgs = system: import nixpkgs {
      inherit system;
      config.allowUnfree = true;
      overlays = [
        self.overlays.default
      ];
    };
  in {
    packages = forAllSystems (system: let
      pkgs = mkPkgs system;
    in rec {
      default = falcon-sensor;
      inherit (pkgs) falcon-sensor falcon-sensor-unwrapped;
    });

    overlays.default = import ./overlay.nix;

    nixosModules.default = import ./nixos-module.nix { falcon-sensor-overlay = self.overlays.default; };

    # Example usage in your flake:
    #   inputs.falcon-sensor.url = "path:/home/.../crowdstrike-falcon-nix";
    #   modules = [ falcon-sensor.nixosModules.default ];
    #
    # Then in configuration:
    #   services.falcon-sensor = {
    #     enable = true;
    #     cid = "YOUR-CID-HERE";
    #     aph = "proxy.example.com";   # optional
    #     tags = [ "env:prod" "role:web" ];  # optional
    #     # kernelPackages = null;  # or pin a known-good one
    #   };
  };
}
