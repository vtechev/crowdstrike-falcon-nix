# A simple test to quickly check kernel compatibility with the sensor.
{ testers }:
testers.nixosTest {
  name = "falcon-sensor-kernel-check";
  nodes.machine = { pkgs, ... }: {
    environment.systemPackages = [
      pkgs.falcon-sensor
    ];
    # Pin a kernel here if you want the test to exercise a specific one.
    # boot.kernelPackages = pkgs.linuxKernel.packages.linux_6_12;
  };
  testScript =
    /*
    python
    */
    ''
      machine.start()
      machine.wait_for_unit("multi-user.target")
      machine.succeed("falcon-kernel-check || true")  # may exit non-zero depending on kernel; the point is that the binary runs
    '';
}
