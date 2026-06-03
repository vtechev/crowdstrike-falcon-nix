# crowdstrike-falcon-nix

Nix flake (and plain `configuration.nix`) + NixOS module to install and run the Crowdstrike Falcon sensor from a **local** `.deb` package.

The module's systemd service configures the sensor (CID, APH, grouping tags) via `falconctl` in `ExecStartPre` before launching `falcond`.

## Provided packages

- `falcon-sensor-unwrapped`: the extracted + patchelf'd contents of the `.deb` (full `/opt/CrowdStrike` tree in the store).
- `falcon-sensor`: FHS-wrapped `falconctl`, `falcond`, and `falcon-kernel-check` (what you usually want in `PATH`).

## Usage (as a flake input)

Add to your `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    falcon-sensor = {
      url = "github:your-org/crowdstrike-falcon-nix"; # or path:./path/to/this/dir
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, falcon-sensor, ... }@inputs: {
    nixosConfigurations.yourhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        ./configuration.nix
        falcon-sensor.nixosModules.default
      ];
    };
  };
}
```

Enable and configure in your NixOS config:

```nix
{ config, ... }:

{
  services.falcon-sensor = {
    enable = true;

    # Required for the sensor to talk to the cloud
    cid = "ABCD1234-5678-90EF-GHIJ-KLMNOPQRSTUV";

    # Optional: application proxy
    aph = "proxy.corp.example.com";

    # Optional: sensor grouping tags (comma-separated under the hood)
    tags = [
      "datacenter:us-east"
      "role:web"
      "env:prod"
    ];

    # Optional: force a kernel known to be on Falcon's whitelist.
    # Leave null (the default) and manage compatibility yourself.
    # kernelPackages = pkgs.linuxKernel.packages.linux_6_12;
  };
}
```

After `nixos-rebuild`, check:

```sh
systemctl status falcon-sensor
falconctl -g --cid
falconctl -g --aph
falconctl -g --tags
falconctl -g --rfm-state   # expect rfm-state=false when happy
journalctl -u falcon-sensor -xe
```

## Swapping the .deb (different version or architecture)

1. Place your new `falcon-sensor_<ver>_<arch>.deb` in the root of this repo (or wherever you keep the flake).
2. Edit `falcon-sensor-unwrapped.nix` and change the `src = ./...` line to your filename.
3. (If cross-arch) also update `meta.platforms` in the same file and adjust `flake.nix` `packages` / `systems` as desired.
4. Rebuild.

Both an `amd64` (primary target) and `arm64` example `.deb` are present in this directory. The code defaults to the amd64 one.

## How it works (high level)

- `unwrapped` derivation uses `dpkg-deb -x` + `autoPatchelfHook` (with openssl/libnl/zlib) to produce a store path containing the vendor layout.
- `falcon-sensor` wraps the critical entrypoints (`falconctl`, `falcond`, ...) in `buildFHSEnv` so the proprietary binaries find their runtime libraries and satisfy any dlopen expectations.
- The NixOS module:
  - Creates `/opt/CrowdStrike` via `systemd-tmpfiles`.
  - On service start, `ExecStartPre` does `ln -sfn` of the current store version's files into the live `/opt/CrowdStrike`, then runs the requested `falconctl -s` commands (CID/APH/tags), then starts the daemon.
  - This is the declarative equivalent of the interactive `falconctl` steps you would run after a traditional `dpkg -i`.

The persistent state (config store, logs, etc.) lives in the real filesystem under `/opt` and `/var/log`, exactly as the vendor expects.

## Kernel compatibility

Falcon sensors only support a specific set of kernels. If your running kernel is not on the list the sensor will usually start but enter Reduced Functionality Mode (RFM). Use the `kernelPackages` option or ensure your kernel is supported. `falcon-kernel-check` (from the package) can be useful for diagnostics.

## Usage from a plain configuration.nix (no flakes)

The module and overlay are fully usable without flakes (e.g. classic NixOS setups using `configuration.nix`, channels, or manual `NIX_PATH` imports).

Add something like this to your `configuration.nix`:

```nix
{ config, pkgs, ... }:

let
  # Adjust the path to wherever you keep (or fetch) this repository.
  # Common options: a sibling directory, /etc/nixos/crowdstrike-falcon-nix,
  # or a tarball fetch.
  falcon = import /etc/nixos/crowdstrike-falcon-nix { };
in
{
  imports = [
    falcon.nixosModule
  ];

  services.falcon-sensor = {
    enable = true;

    # Required
    cid = "ABCD1234-5678-90EF-GHIJ-KLMNOPQRSTUV";

    # Optional
    aph = "proxy.corp.example.com";
    tags = [
      "datacenter:us-east"
      "role:web"
      "env:prod"
    ];
    # kernelPackages = ...;  # see the option docs
  };

  # The packages are also available if you want them explicitly:
  # environment.systemPackages = [ falcon.falcon-sensor ];
}
```

Because `nixosModule` (the pre-applied module) injects the overlay itself when `enable = true`, you normally do **not** need a separate `nixpkgs.overlays = [ falcon.overlay ];` line.

After `nixos-rebuild switch`, the same `systemctl status`, `falconctl -g ...` commands as in the flake example apply.

Both the `amd64` and `arm64` example `.debs` live in the directory; the code references the amd64 one by default.

## Non-NixOS / package-only usage

You can still `nix build .#falcon-sensor` (on a matching architecture) and then manually run the wrapped `falconctl` / manage your own service unit. The module (shown above) is the recommended path for NixOS.

## License / notes

- The sensor itself is proprietary and unfree.
- This packaging is community-maintained / for educational / operational convenience. See the sensor EULA and your Crowdstrike subscription.
- Originally inspired by work from mrcjkb, benley, and others in the NixOS community.

## Development

```sh
nix build .#falcon-sensor
nix build .#falcon-sensor-unwrapped
nix flake check
```

To inspect the pre-start script that does the configuration:

```sh
nix eval --raw .#nixosConfigurations.yourhost.config.systemd.services.falcon-sensor.serviceConfig.ExecStartPre --apply 'x: builtins.toString x' 2>/dev/null || \
  grep -r falconctl -- /etc/systemd/system/*falcon* || \
  journalctl -u falcon-sensor --no-pager | head
```
