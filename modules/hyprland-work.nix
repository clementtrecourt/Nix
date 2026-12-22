# Session Hyprland (UWSM) avec le shell Verre (home/verre.nix). niri garde DMS / perso.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # Vibrance (saturation douce) en continu sous Hyprland ; la nuit, Verre ajoute son filtre (hyprsunset).
  vibrance = "0.35"; # force du shader (amont : 0.15)
  hyprshade = pkgs.hyprshade.overrideAttrs (old: {
    postInstall =
      (old.postInstall or "")
      + ''
        substituteInPlace "$out/share/hyprshade/shaders/vibrance.glsl" \
          --replace-fail 'const float VIB_VIBRANCE = 0.15;' 'const float VIB_VIBRANCE = ${vibrance};'
      '';
  });
  # Nom distinct du hyprshade de niri (home/hyprshade.nix), lancé par hyprland-noctalia.lua.
  shade = pkgs.writeShellScriptBin "hyprshade-work" ''
    exec ${lib.getExe hyprshade} "$@"
  '';
in {
  # « Ouvrir un fichier » et « Enregistrer sous » de toutes les applis : l'explorateur de Verre
  # (home/verre/files/portal.py), GTK en secours s'il ne répond pas.
  imports = [../home/verre/nix/portal.nix];

  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };
  services.displayManager.defaultSession = "hyprland-uwsm";
  systemd.services.greetd.environment.XDG_DATA_DIRS = "${config.services.displayManager.sessionData.desktops}/share:/run/current-system/sw/share";

  # Services de la session (Wi-Fi, profils d'énergie, batterie : modules/common.nix),
  # trousseau pour les secrets, portails pour le sélecteur de fichiers.
  services.gnome.gnome-keyring.enable = true;
  # Écran de verrouillage de Verre (Lock.qml) : mot de passe du compte, comme swaylock.
  security.pam.services.verre = {};
  xdg.portal.extraPortals = [
    pkgs.kdePackages.xdg-desktop-portal-kde
    pkgs.xdg-desktop-portal-gtk
  ];

  home-manager.users.clem = {lib, ...}: {
    imports = [../home/verre.nix];
    home.packages = [shade];

    # Les services de la session niri ne tournent pas sous Hyprland.
    systemd.user.services = {
      perso-shell.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=niri";
      swayidle.Unit.ConditionEnvironment = lib.mkForce ["WAYLAND_DISPLAY" "XDG_CURRENT_DESKTOP=niri"];
      hyprshade.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=niri";
    };
  };
}
