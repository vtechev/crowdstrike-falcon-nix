{ falcon-sensor-overlay }:
{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  cfg = config.services.falcon-sensor;
in {
  options = {
    services.falcon-sensor = {
      enable = mkEnableOption (mdDoc "Crowdstrike Falcon Sensor");

      kernelPackages = mkOption {
        default = null;
        defaultText = literalExpression "null";
        type = types.nullOr types.raw;
        description = ''
          falcon-sensor has a whitelist of supported kernels. Set this to a kernel package set
          (e.g. `pkgs.linuxKernel.packages.linux_6_12`) to force a compatible kernel, or leave
          as null to use your system's default (you are then responsible for ensuring compatibility
          or the sensor may run in reduced-functionality mode).
        '';
      };

      cid = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Customer ID (CID) for your Crowdstrike Falcon Sensor. Passed to falconctl -s --cid.";
        example = "ABCD1234-5678-90EF-GHIJ-KLMNOPQRSTUV";
      };

      aph = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = ''
          Application Proxy Host (APH). Passed via `falconctl -s --aph=...` in the service pre-start.
          Set this if your environment requires an application proxy to reach the Crowdstrike cloud.
        '';
        example = "proxy.example.com";
      };

      tags = mkOption {
        type = types.listOf types.str;
        default = [];
        description = ''
          List of sensor grouping tags (also referred to as system tags in some contexts).
          These are passed as a comma-separated list to `falconctl -s --tags=... -f`.
          Allowed characters per sensor: alphanumerics, /, -, _, @, .
        '';
        example = [ "datacenter:us-east" "role:web" "env:prod" ];
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      nixpkgs.overlays = [
        falcon-sensor-overlay
      ];

      environment.systemPackages = [
        pkgs.falcon-sensor
      ];

      systemd = {
        tmpfiles.settings = {
          "10-falcon-sensor" = {
            "/opt/CrowdStrike" = {
              d = {
                group = "root";
                user = "root";
                mode = "0770";
              };
            };
          };
        };

        services.falcon-sensor = {
          enable = true;
          description = "Crowdstrike Falcon Sensor";
          unitConfig.DefaultDependencies = false;
          after = [ "local-fs.target" "systemd-tmpfiles-setup.service" ];
          # requiresMountsFor = [ "/opt" "/var" ];
          conflicts = [ "shutdown.target" ];
          before = [ "sysinit.target" "shutdown.target" ];
          serviceConfig = {
            StandardOutput = "journal";
            ExecStartPre = [
              (pkgs.writeShellScript "falcon-sensor-prestart" ''
                #!${pkgs.runtimeShell}
                set -euo pipefail

                mkdir -p /opt/CrowdStrike
                # Symlink the current version's binaries and support files into the persistent /opt location.
                # Data files (falconstore, Registry*.bin, etc.) live outside the store and are preserved.
                ln -sfn ${pkgs.falcon-sensor-unwrapped}/opt/CrowdStrike/* /opt/CrowdStrike/ || true

                FALCONCTL="${pkgs.falcon-sensor}/bin/falconctl"

                ${optionalString (cfg.cid != null) ''
                  echo "Configuring Falcon CID..."
                  $FALCONCTL -s --cid="${cfg.cid}" -f
                ''}

                ${optionalString (cfg.aph != null) ''
                  echo "Configuring Falcon APH..."
                  $FALCONCTL -s --aph="${cfg.aph}"
                ''}

                ${optionalString (cfg.tags != []) ''
                  TAGS="${concatStringsSep "," cfg.tags}"
                  echo "Configuring Falcon grouping tags: $TAGS"
                  $FALCONCTL -s --tags="$TAGS" -f
                ''}

                # Verification (non-fatal if not yet fully registered)
                $FALCONCTL -g --cid || true
              '')
            ];
            ExecStart = "${pkgs.falcon-sensor}/bin/falcond";
            User = "root";
            Type = "forking";
            PIDFile = "/run/falcond.pid";
            Restart = "on-failure";
            TimeoutStopSec = "60s";
            KillMode = "control-group";
            KillSignal = "SIGTERM";
            Delegate = "yes";
          };
          wantedBy = [ "multi-user.target" ];
        };
      };
    }

    (mkIf (cfg.kernelPackages != null) {
      boot.kernelPackages = mkForce cfg.kernelPackages;
    })
  ]);
}
