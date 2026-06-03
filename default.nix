# Convenience for classic `nix-build` / `import` users (no flakes) as well as
# straight use from a plain configuration.nix (no flake required).
#
# Packages (works with nix-build, nix-env, etc.):
#   nix-build -A falcon-sensor
#   nix-build -A falcon-sensor-unwrapped
#
# Full module + services in a plain configuration.nix (recommended non-flake path):
#   { config, pkgs, ... }:
#   let
#     falcon = import /path/to/this/dir { };   # or a tarball / channel path
#   in {
#     imports = [ falcon.nixosModule ];
#     services.falcon-sensor = {
#       enable = true;
#       cid = "YOUR-CID-HERE";
#       # aph, tags, kernelPackages etc. optional
#     };
#   };
#
# The nixosModule value already includes the overlay (the module injects
# nixpkgs.overlays automatically when enabled), so you usually do not need
# a separate nixpkgs.overlays line.
{ system ? builtins.currentSystem }:

let
  pkgs = import <nixpkgs> {
    inherit system;
    config.allowUnfree = true;
    overlays = [ (import ./overlay.nix) ];
  };
  overlay = import ./overlay.nix;
in
{
  inherit (pkgs) falcon-sensor falcon-sensor-unwrapped;
  default = pkgs.falcon-sensor;

  # For straight configuration.nix usage (and symmetry with flake.nixosModules.default)
  inherit overlay;
  nixosModule = import ./nixos-module.nix { falcon-sensor-overlay = overlay; };
}
