# nix-build test.nix: is refused a wrong password, logs in through the real screen, turns the
# screens off and shuts down from it, and falls back to the text login when it is broken.
# --arg look DIR: what the session leaves for the screen (look.json, wall.jpg, face.font).
{
  pkgs ? import <nixpkgs> {},
  look ? null,
}:
let
  common = {
    pkgs,
    lib,
    ...
  }: {
    imports = [./greeter.nix];
    programs.hyprland.enable = true;
    programs.verre-greeter = {
      enable = true;
      user = "alice";
      session = "${pkgs.writeShellScript "session" "touch /tmp/in; sleep 600"}";
    };
    users.users.alice = {
      isNormalUser = true;
      password = "azerty9";
    };
    hardware.graphics.enable = true;
    systemd.tmpfiles.rules = lib.optionals (look != null) (map (f: "C /var/lib/verre-greeter/${f} 0644 - - - ${look}/${f}") ["look.json" "wall.jpg" "face.font"]);
    virtualisation = {
      memorySize = 3072;
      cores = 4;
      qemu.options = ["-vga none -device virtio-gpu-pci,xres=1920,yres=1080 -rtc base=2026-12-22T18:42:00"];
    };
  };
  test = name: machine: script:
    pkgs.testers.runNixOSTest {
      name = "verre-greeter-${name}";
      nodes.machine = {imports = [common machine];};
      testScript = script;
    };
in {
  login = test "login" {} ''
    import time

    machine.wait_until_succeeds("ls /tmp/tmp.*/alive", timeout=90)
    machine.sleep(6)
    machine.screenshot("screen")
    machine.send_chars("wrong", delay=0.05)
    machine.screenshot("ripple")
    machine.sleep(1)
    machine.screenshot("typed")
    machine.send_chars("\n")
    machine.sleep(1)
    machine.screenshot("checking")
    machine.sleep(4)
    machine.screenshot("refused")
    for word in ("two", "three"):
        machine.send_chars(word + "\n")
        machine.sleep(5)
    machine.screenshot("again")
    machine.fail("test -e /tmp/in")
    machine.send_chars("azerty9\n")
    time.sleep(0.45)
    machine.screenshot("accepted")
    machine.wait_until_succeeds("test -e /tmp/in", timeout=30)
    machine.succeed("test $(stat -c %U /tmp/in) = alice")
  '';

  # Everything four times slower, to see it.
  rest = test "rest" ({lib, ...}: {
    programs.verre-greeter.screensOff = 15;
    systemd.services.greetd.preStart = lib.mkIf (look != null) "sed -i 's/\"speed\": *[0-9.]*/\"speed\": 0.25/' /var/lib/verre-greeter/look.json";
  }) ''
    machine.wait_until_succeeds("ls /tmp/tmp.*/alive", timeout=90)
    for i in range(16):
        machine.screenshot(f"arrival{i:02}")
    shown = "for s in /run/user/*/hypr/*/; do XDG_RUNTIME_DIR=$(dirname $(dirname $s)) HYPRLAND_INSTANCE_SIGNATURE=$(basename $s) hyprctl monitors -j; done | grep dpmsStatus"
    machine.wait_until_succeeds(shown + " | grep false", timeout=60)
    machine.send_key("spc")
    machine.wait_until_succeeds(shown + " | grep true", timeout=10)
    machine.sleep(2)
    for _ in range(3):
        machine.send_key("tab")
    machine.sleep(2)
    machine.screenshot("power")
    machine.send_key("ret")
    machine.sleep(2)
    machine.screenshot("armed")
    machine.send_key("ret")
    machine.wait_for_shutdown()
  '';

  broken = test "broken" ({pkgs, ...}: {
    programs.verre-greeter.quickshell = pkgs.writeShellScriptBin "quickshell" "exit 1";
  }) ''
    machine.wait_until_succeeds("pgrep tuigreet", timeout=90)
    machine.sleep(2)
    machine.screenshot("fallback")
    machine.send_chars("alice\n")
    machine.sleep(2)
    machine.send_chars("azerty9\n")
    machine.wait_until_succeeds("test -e /tmp/in", timeout=30)
  '';
}
