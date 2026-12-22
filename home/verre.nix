# Shell Verre (Quickshell) sous Hyprland, sur home et work : cadre noir, infos dans les coins,
# tiroirs (lanceur, presse-papiers, fonds, alimentation, réglages), verrouillage, notifications,
# captures, filtre de lumière bleue, verrouillage après inactivité.
#
# - Sources : home/verre (shell) et home/verre/backdrop (fonds d'écran + marges des fenêtres,
#   processus à part pour que les animations à 144 Hz ne redessinent pas les fonds).
#   Liées en direct au dépôt : une modification de ~/Nix/home/verre se recharge sans nrs.
# - Lancement : par Hyprland (hyprland.start dans hyprland-noctalia.lua), raccourcis dans ce
#   même fichier (hl.dsp.global "verre:…").
# - Réglages modifiés dans le shell : ~/.config/verre/settings.json.
# - Couleurs : Verre écrit ~/.config/hypr/verre.lua (bordures) et ~/.config/kitty/themes/verre.conf
#   à chaque changement de fond, et recharge les deux.
# - Verrouillage : module PAM « verre » (modules/hyprland-work.nix).
{
  config,
  lib,
  pkgs,
  ...
}: let
  repo = "${config.home.homeDirectory}/Nix/home/verre";
  link = config.lib.file.mkOutOfStoreSymlink;
in {
  xdg.configFile = {
    "hypr/hyprland.lua".source = ./hyprland-noctalia.lua;
    "quickshell/verre".source = link repo;
    "quickshell/verre-backdrop".source = link "${repo}/backdrop";
  };

  # Outils appelés par le shell (control/verre.py, Night.qml, raccourci pipette).
  home.packages = with pkgs; [
    quickshell
    grim # captures « Écran » / « Fenêtre » du tiroir
    wf-recorder # vidéo
    wl-clipboard
    cliphist
    vips # miniatures et copies à la taille de l'écran du sélecteur de fonds
    hyprpicker
    hyprsunset # filtre de lumière bleue
    fd # fichiers dans le lanceur
    mpvpaper # fonds animés : vidéos
    linux-wallpaperengine # fonds animés : scènes Wallpaper Engine (licence Steam requise)
    # `verre run make`, `verre progress 40`, `verre timer 25`, `verre mode focus`…
    # Explorateur de fichiers de Verre (home/verre/files) : `files`, `files ~/Downloads`, Super+E.
    (writeShellScriptBin "files" ''exec sh ${repo}/files/open.sh "$@"'')
    (writeShellScriptBin "verre" ''exec ${python3}/bin/python3 ${repo}/control/cli.py "$@"'')
  ];

  xdg.desktopEntries.verre-files = {
    name = "Files";
    comment = "Browse, find and move files";
    exec = "files %u";
    icon = "system-file-manager";
    categories = ["System" "FileManager"];
    mimeType = ["inode/directory"];
    settings.StartupWMClass = "verre-files";
  };
  xdg.mimeApps.defaultApplications."inode/directory" = ["verre-files.desktop"];

  # Couleurs de kitty tirées du fond d'écran (include absent = ignoré par kitty).
  programs.kitty.extraConfig = lib.mkAfter ''
    include themes/verre.conf
  '';
}
