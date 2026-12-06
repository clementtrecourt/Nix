# vDS : DualSense en Bluetooth avec toutes les fonctions USB
# (haptiques HD, haut-parleur, jack casque, micro).
# ATTENTION : vdsd doit posséder les canaux HID Bluetooth, donc le plugin
# "input" de bluetoothd est désactivé -> plus de souris/claviers Bluetooth
# (l'audio Bluetooth, casques/enceintes, continue de marcher).
{
  config,
  pkgs,
  ...
}: let
  vdsPkgs = pkgs.callPackage ../pkgs/vds {
    inherit (config.boot.kernelPackages) kernel;
    kernelModuleMakeFlags = config.boot.kernelPackages.kernelModuleMakeFlags or [];
  };
in {
  boot.extraModulePackages = [vdsPkgs.kernelModule];
  boot.kernelModules = ["vds_hcd"];
  boot.extraModprobeConfig = "options vds_hcd max_port=2";

  # bluetoothd sans le plugin input (cf. README-LINUX.md de vDS)
  hardware.bluetooth.disabledPlugins = ["input"];

  systemd.services.vdsd = {
    description = "vDS userspace daemon";
    after = ["bluetooth.service"];
    wants = ["bluetooth.service"];
    wantedBy = ["multi-user.target"];
    path = [pkgs.kmod];
    serviceConfig = {
      # "-" : non bloquant (le module est déjà chargé via boot.kernelModules,
      # et après un rebuild sans reboot modprobe ne le trouve pas)
      ExecStartPre = "-${pkgs.kmod}/bin/modprobe vds_hcd";
      ExecStart = "${vdsPkgs.vds}/bin/vdsd";
      StateDirectory = "vds";
      Restart = "on-failure";
      RestartSec = "1s";
    };
  };

  services.udev.packages = [vdsPkgs.vds];
  services.pipewire.wireplumber.configPackages = [vdsPkgs.vds];
  environment.systemPackages = [vdsPkgs.vds];
}
