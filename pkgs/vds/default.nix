# vDS (Virtual DualSense) : https://github.com/hurryman2212/vds
# Fait voir une DualSense Bluetooth comme une manette USB : haptiques HD,
# haut-parleur, jack, micro, gâchettes adaptatives.
# `vds` = démon vdsd + vdsctl ; `kernelModule` = module noyau vds_hcd.
{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  pkg-config,
  bluez,
  dbus,
  libopus,
  systemd,
  kernel ? null,
  kernelModuleMakeFlags ? [],
}: let
  version = "0.4.0-rc1-unstable-2026-07-25";
  src = fetchFromGitHub {
    owner = "hurryman2212";
    repo = "vds";
    rev = "ec531599dfdd02e14ce68efd8c0d2dcb439894a5";
    hash = "sha256-Lw+CUzRKYGYLyy0rfphFXaWKSYpPS6mnuKDHnDu48/w=";
  };
  # Pas de .git dans le store : on fige la version
  postPatch = ''
    printf '#!/bin/sh\necho ${version}\n' > generate-version.sh
    chmod +x generate-version.sh
    patchShebangs generate-version.sh
  '';
  meta = {
    description = "Bluetooth DualSense bridge exposing USB-only features (haptics, audio)";
    homepage = "https://github.com/hurryman2212/vds";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
in {
  vds = stdenv.mkDerivation {
    pname = "vds";
    inherit version src postPatch meta;
    nativeBuildInputs = [cmake pkg-config];
    buildInputs = [bluez dbus libopus systemd];
    postInstall = ''
      install -Dm644 $src/99-vds-dualsense-udev.rules $out/lib/udev/rules.d/99-vds-dualsense-udev.rules
      install -Dm644 $src/99-vds-dualsense-wireplumber.conf \
        $out/share/wireplumber/wireplumber.conf.d/99-vds-dualsense-wireplumber.conf
    '';
  };

  kernelModule = stdenv.mkDerivation {
    pname = "vds-hcd";
    version = "${version}-${kernel.version}";
    inherit src postPatch;
    sourceRoot = "source/module";
    postUnpack = "chmod -R u+w source";
    hardeningDisable = ["pic" "format"];
    nativeBuildInputs = kernel.moduleBuildDependencies;
    makeFlags =
      kernelModuleMakeFlags
      ++ [
        "KERNELRELEASE=${kernel.modDirVersion}"
        "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
        "VDS_VERSION=${version}"
        "INSTALL_MOD_PATH=${placeholder "out"}"
        "INSTALL_MOD_DIR=extra"
        "DEPMOD=true"
      ];
    buildFlags = ["all"];
    # modules_install de kbuild signe le module et écrit le vds_hcd.ko.cer
    # attendu par l'agrégateur de modules NixOS
    installFlags = ["-C" "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build" "M=$(PWD)"];
    installTargets = ["modules_install"];
    meta = meta // {description = "vDS virtual USB host controller kernel module";};
  };
}
