# Convenience for classic `nix-build` / `import` users (no flakes).
# Example:
#   nix-build -A falcon-sensor
#   nix-build -A falcon-sensor-unwrapped
{ system ? builtins.currentSystem }:

let
  pkgs = import <nixpkgs> {
    inherit system;
    config.allowUnfree = true;
    overlays = [ (import ./overlay.nix) ];
  };
in
{
  inherit (pkgs) falcon-sensor falcon-sensor-unwrapped;
  default = pkgs.falcon-sensor;
}
