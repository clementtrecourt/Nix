{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  # Sur work : connexion automatique aux pages Diffmed avec les identifiants de la page Confluence ouverte.
  extensions =
    [./helium-instant]
    ++ lib.optional (config.networking.hostName == "work") ./helium-diffmed-login;
  # Helium ignore ~/.config/chrome-flags.conf (mécanisme du lanceur Arch) : les flags doivent vivre ici.
  # Pas de --password-store : changer de trousseau rend illisibles les cookies et mots de passe déjà chiffrés.
  helium =
    (inputs.helium-flake.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
      flags = [
        "--ozone-platform=wayland" # sans ça Helium tourne en XWayland (NIXOS_OZONE_WL n'est pas défini)
        "--enable-wayland-ime"
        "--no-first-run"
        "--ignore-gpu-blocklist"
        "--enable-gpu-rasterization"
        "--enable-zero-copy"
        "--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,VaapiIgnoreDriverChecks,TouchpadOverscrollHistoryNavigation"
        # Pré-rend les liens survolés (Speculation Rules) : un clic s'ouvre en ~20 ms au lieu de ~150 ms.
        "--disable-features=DisableLoadExtensionCommandLineSwitch"
        "--load-extension=${lib.concatMapStringsSep "," (e: "${e}") extensions}"
      ];
    }).overrideAttrs (old: {
      # Le wrapper binaire ne développe pas ce ''${...} : Helium le reçoit tel quel, comme une URL de plus.
      preFixup =
        builtins.replaceStrings
        [''--add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto}}"'']
        [""]
        old.preFixup;
    });
in {
  environment.systemPackages = [helium];

  # Décodage vidéo par l'iGPU Intel (UHD 770) : sans ce pilote VA-API, tout passe par le CPU.
  hardware.graphics.extraPackages = [pkgs.intel-media-driver];

  # Helium lit les politiques Chromium dans /etc/chromium/policies/managed (programs.chromium toucherait aussi Brave).
  environment.etc."chromium/policies/managed/helium-speed.json".text = builtins.toJSON {
    NetworkPredictionOptions = 0; # précharge et pré-rend les pages probables (barre d'adresse, liens)
    # L'économiseur de mémoire (réglé sur agressif) vide les onglets en fond : y revenir recharge la page.
    HighEfficiencyModeEnabled = false;
    # Qwant : résultats affichés en ~250 ms contre ~890 ms pour Brave Search (mesuré sur work).
    # Imposé car une politique "recommandée" ne remplace pas un moteur déjà choisi dans le profil.
    DefaultSearchProviderEnabled = true;
    DefaultSearchProviderName = "Qwant";
    DefaultSearchProviderKeyword = "qwant.com";
    DefaultSearchProviderSearchURL = "https://www.qwant.com/?q={searchTerms}";
    DefaultSearchProviderSuggestURL = "https://api.qwant.com/v3/suggest/?q={searchTerms}&client=opensearch";
  };
}
