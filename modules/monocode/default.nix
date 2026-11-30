# MonoCode (hardbeat920/monocode) : GUI pour agents de code (Claude Code, Codex…).
# App de production React/Tauri, AppImage officielle des releases stables vX.Y.Z
# (la preview "Native" GPUI, native-v*, partage la même base de données : non suivie).
# Version épinglée dans source.json, mise à jour par update.sh (lancé par nrs).
{
  pkgs,
  lib,
  ...
}: let
  source = lib.importJSON ./source.json;
  pname = "monocode";
  inherit (source) version;

  src = pkgs.fetchurl {
    url = "https://github.com/hardbeat920/monocode/releases/download/v${version}/MonoCode_${version}_amd64.AppImage";
    inherit (source) hash;
  };

  contents = pkgs.appimageTools.extract {inherit pname version src;};
in
  pkgs.appimageTools.wrapType2 {
    inherit pname version src;

    # L'AppImage Tauri n'embarque pas WebKitGTK : fourni dans l'environnement FHS.
    extraPkgs = p:
      with p; [
        webkitgtk_4_1
        libsoup_3
        gtk3
        glib-networking
        gst_all_1.gstreamer
        gst_all_1.gst-plugins-base
        gst_all_1.gst-plugins-good
      ];

    extraInstallCommands = ''
      install -Dm444 ${contents}/MonoCode.desktop $out/share/applications/monocode.desktop
      cp -r ${contents}/usr/share/icons $out/share/icons
      chmod -R u+w $out/share/icons
    '';

    meta = {
      description = "MonoCode : une interface pour tous vos agents de code";
      homepage = "https://github.com/hardbeat920/monocode";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux"];
      mainProgram = "monocode";
    };
  }
