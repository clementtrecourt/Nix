# Zeron (zeronsh/zeron) : poste de pilotage natif pour agents de code
# (Claude Code, Codex, Cursor, OpenCode…). Archive Linux officielle, binaires
# Rust précompilés, patchés pour NixOS.
# Version épinglée dans source.json, mise à jour par update.sh (lancé par nrs) ;
# l'auto-mise à jour interne n'est pas possible depuis le store.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeDesktopItem,
  copyDesktopItems,
  alsa-lib,
  zlib,
  wayland,
  libxkbcommon,
  libGL,
  vulkan-loader,
  libx11,
  libxcursor,
  libxi,
  gtk3,
  cairo,
  enchant,
}: let
  source = lib.importJSON ./source.json;
in
  stdenv.mkDerivation rec {
    pname = "zeron";
    inherit (source) version;

    src = fetchurl {
      url = "https://github.com/zeronsh/zeron/releases/download/v${version}/zeron-${version}-linux-x86_64.tar.gz";
      inherit (source) hash;
    };

    nativeBuildInputs = [autoPatchelfHook copyDesktopItems];
    buildInputs = [alsa-lib zlib stdenv.cc.cc.lib];

    # Fenêtre, rendu et saisie chargés à l'exécution (dlopen).
    runtimeDependencies = [wayland libxkbcommon libGL vulkan-loader libx11 libxcursor libxi gtk3 cairo enchant];

    dontConfigure = true;
    dontBuild = true;

    # zeron cherche zeron-engine, ui/ et plugins-builtin/ à côté de lui : on garde
    # l'arborescence et bin/zeron n'est qu'un lien (pas de wrapper).
    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/zeron $out/bin
      cp -r . $out/lib/zeron/
      rm $out/lib/zeron/install.sh
      ln -s $out/lib/zeron/zeron $out/bin/zeron
      install -Dm444 zeron.png $out/share/icons/hicolor/1024x1024/apps/zeron.png
      runHook postInstall
    '';

    desktopItems = [
      (makeDesktopItem {
        name = "zeron";
        desktopName = "Zeron";
        genericName = "Coding Agent Controller";
        exec = "zeron %u";
        icon = "zeron";
        categories = ["Development" "Utility"];
        startupWMClass = "zeron";
        mimeTypes = ["x-scheme-handler/zeron"];
      })
    ];

    meta = {
      description = "Zeron : poste de pilotage natif pour agents de code";
      homepage = "https://github.com/zeronsh/zeron";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux"];
      mainProgram = "zeron";
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    };
  }
