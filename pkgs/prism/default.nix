# Prism : shell Wayland natif en Rust (barre, dock, launcher, notifications,
# widgets, écran de verrouillage). https://github.com/Hellcat5011/prism
#
# Le dépôt n'a pas de flake : on reprend le PKGBUILD Arch (deploy/arch/PKGBUILD).
# La source est l'entrée `prism` du flake (épinglée sur un tag de version) :
#   nix flake update prism     après avoir changé le tag dans flake.nix.
{
  lib,
  src,
  rustPlatform,
  pkg-config,
  wrapGAppsHook3,
  wayland,
  libxkbcommon,
  cairo,
  pango,
  glib,
  gdk-pixbuf,
  gtk3,
  pam,
  ffmpeg,
  pipewire,
  librsvg,
  webp-pixbuf-loader,
  # Programmes appelés à l'exécution (cf. `prism-ctl deps`)
  wireplumber,
  xdg-utils,
  fontconfig,
  matugen,
  curl,
  pulseaudio,
  brightnessctl,
  ddcutil,
  tesseract,
  wtype,
  python3,
  wl-clipboard,
}:
rustPlatform.buildRustPackage {
  pname = "prism-shell";
  version = (lib.importTOML "${src}/Cargo.toml").workspace.package.version;
  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  nativeBuildInputs = [
    pkg-config
    rustPlatform.bindgenHook # bindings FFmpeg et PipeWire
    wrapGAppsHook3
  ];

  buildInputs = [
    wayland
    libxkbcommon
    cairo
    pango
    glib
    gdk-pixbuf
    gtk3
    pam
    ffmpeg
    pipewire
    librsvg
    webp-pixbuf-loader
  ];

  # Prism ne lance les applis dans leur propre scope systemd (pour qu'un redémarrage
  # de prismd ne les tue pas) que s'il trouve systemd-run dans /usr/bin ou /bin.
  postPatch = ''
    substituteInPlace crates/prism-common/src/apps.rs \
      --replace-fail 'Path::new("/usr/bin/systemd-run").exists()' \
                     'Path::new("/run/current-system/sw/bin/systemd-run").exists()'
  '';

  doCheck = false;

  # Comme le PKGBUILD : le reste de l'installation sous share/prism, lu par
  # find_script via <exe>/../share/prism.
  postInstall = ''
    install -dm755 $out/share/prism/scripts
    install -m644 scripts/*.py $out/share/prism/scripts/
    install -m755 scripts/*.sh $out/share/prism/scripts/
    install -Dm644 assets/wallpapers/prism.png $out/share/prism/wallpapers/prism.png
    cp -r --no-preserve=ownership deploy $out/share/prism/deploy
    rm -rf $out/share/prism/deploy/arch $out/share/prism/deploy/fonts \
      $out/share/prism/deploy/package-*.sh $out/share/prism/deploy/install.sh
    patchShebangs $out/share/prism/scripts

    install -Dm644 assets/logo/prism-app.svg $out/share/icons/hicolor/scalable/apps/prism.svg
    install -Dm644 deploy/prism-settings.desktop $out/share/applications/prism-settings.desktop
    install -Dm644 man/prism-ctl.1 $out/share/man/man1/prism-ctl.1
    for font in PixelifySans WaterBrush Baloo2; do
      install -Dm644 deploy/fonts/$font.ttf $out/share/fonts/truetype/prism/$font.ttf
    done
  '';

  # PATH en suffixe : les programmes du système restent prioritaires.
  preFixup = ''
    gappsWrapperArgs+=(--suffix PATH : ${lib.makeBinPath [
      wireplumber
      pipewire
      xdg-utils
      glib
      fontconfig
      matugen
      ffmpeg
      curl
      pulseaudio
      brightnessctl
      ddcutil
      tesseract
      wtype
      python3
      wl-clipboard
      librsvg
    ]})
  '';

  meta = {
    description = "Native Rust Wayland desktop shell";
    homepage = "https://github.com/Hellcat5011/prism";
    license = with lib.licenses; [gpl3Plus ofl];
    platforms = lib.platforms.linux;
    mainProgram = "prismd";
  };
}
