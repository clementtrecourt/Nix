# nix-build test.nix: logs in through the real screen, is refused a wrong password, and falls
# back to the text login when the screen is broken.
{pkgs ? import <nixpkgs> {}}:
pkgs.testers.runNixOSTest {
  name = "verre-greeter";
  nodes = let
    common = {pkgs, ...}: {
      imports = [./greeter.nix];
      programs.hyprland.enable = true;
      programs.verre-greeter = {
        enable = true;
        user = "alice";
        session = "touch /tmp/in; sleep 600";
      };
      users.users.alice = {
        isNormalUser = true;
        password = "azerty9";
      };
      hardware.graphics.enable = true;
      virtualisation = {
        memorySize = 3072;
        cores = 4;
        qemu.options = ["-vga none -device virtio-gpu-pci,xres=1280,yres=800"];
      };
    };
  in {
    machine = common;
    broken = {pkgs, ...}: {
      imports = [common];
      programs.verre-greeter.quickshell = pkgs.writeShellScriptBin "quickshell" "exit 1";
    };
  };
  testScript = ''
    start_all()
    machine.wait_for_unit("greetd.service")
    machine.wait_until_succeeds("ls /tmp/tmp.*/alive", timeout=90)
    machine.sleep(3)
    machine.screenshot("screen")
    machine.send_chars("wrong\n")
    machine.sleep(5)
    machine.screenshot("refused")
    machine.fail("test -e /tmp/in")
    machine.send_chars("azerty9\n")
    machine.wait_until_succeeds("test -e /tmp/in", timeout=30)
    machine.succeed("test $(stat -c %U /tmp/in) = alice")
    broken.wait_until_succeeds("pgrep tuigreet", timeout=90)
    broken.sleep(2)
    broken.screenshot("fallback")
    broken.send_chars("alice\n")
    broken.sleep(2)
    broken.send_chars("azerty9\n")
    broken.wait_until_succeeds("test -e /tmp/in", timeout=30)
  '';
}
