# Monocode Native (hardbeat920/monocode, tags native-v*) : la réécriture GPUI
# (Rust natif, sans webview) de MonoCode, en preview. C'est elle qui a le look
# "verre" des captures officielles. Partage la base de données de MonoCode
# (~/.local/share/com.monocode.desktop), installée à côté de la version Tauri.
#
# Compilée depuis les sources (pas l'AppImage) pour un seul patch : en amont, le
# verre est désactivé en dur sous Linux (GLASS_PLATFORM = macOS/Windows), faute
# de flou garanti par le compositeur. Ici niri floute derrière la fenêtre
# (règle `dev.usemono.gpui` dans home/niri.nix), donc on l'active.
# Réglage : Settings > Appearance > Body glass (thème sombre) + Sidebar opacity.
#
# Version épinglée dans source.json, mise à jour par update.sh (lancé par nrs).
{
  lib,
  rustPlatform,
  fetchFromGitHub,
  makeDesktopItem,
  copyDesktopItems,
  pkg-config,
  dbus,
  fontconfig,
  freetype,
  libxkbcommon,
  libxcb,
  libx11,
  wayland,
  vulkan-loader,
  libGL,
  sqlite,
  zstd,
}: let
  source = lib.importJSON ./source.json;
in
  rustPlatform.buildRustPackage rec {
    pname = "monocode-native";
    inherit (source) version cargoHash;

    src = fetchFromGitHub {
      owner = "hardbeat920";
      repo = "monocode";
      rev = "native-v${version}";
      inherit (source) hash;
    };

    cargoRoot = "crates/monocode-gpui";
    buildAndTestSubdir = cargoRoot;
    cargoBuildFlags = ["-p" "monocode-gpui"];
    doCheck = false;

    # Le patch : verre autorisé sous Linux (update.sh vérifie que la ligne existe).
    postPatch = ''
      substituteInPlace crates/monocode-gpui/src/theme.rs \
        --replace-fail 'cfg!(any(target_os = "macos", target_os = "windows"))' 'true'
    '';

    nativeBuildInputs = [pkg-config copyDesktopItems];
    buildInputs = [dbus fontconfig freetype libxkbcommon libxcb libx11 wayland sqlite zstd];

    env = {
      MONOCODE_NATIVE_VERSION = version;
      ZSTD_SYS_USE_PKG_CONFIG = true;
    };

    desktopItems = [
      (makeDesktopItem {
        name = pname;
        desktopName = "Monocode Native";
        exec = "monocode-gpui %F";
        icon = pname;
        categories = ["Development"];
        startupWMClass = "dev.usemono.gpui";
      })
    ];

    postInstall = ''
      install -Dm444 public/monocode.png $out/share/icons/hicolor/256x256/apps/${pname}.png
    '';

    # GPUI charge Vulkan, Wayland et EGL à l'exécution (dlopen).
    postFixup = ''
      patchelf --add-rpath ${lib.makeLibraryPath [vulkan-loader wayland libGL libxkbcommon]} $out/bin/monocode-gpui
    '';

    meta = {
      description = "Monocode Native : réécriture GPUI (preview) de MonoCode, verre activé sous Linux";
      homepage = "https://github.com/hardbeat920/monocode";
      license = lib.licenses.mit;
      platforms = ["x86_64-linux"];
      mainProgram = "monocode-gpui";
    };
  }
