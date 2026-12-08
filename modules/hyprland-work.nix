# Session Hyprland (UWSM) avec le shell Noctalia (home/noctalia.nix). niri garde DMS / perso.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # Vibrance (saturation douce) en continu sous Hyprland ; la nuit, Noctalia ajoute son filtre.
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
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };
  services.displayManager.defaultSession = "hyprland-uwsm";
  systemd.services.greetd.environment.XDG_DATA_DIRS = "${config.services.displayManager.sessionData.desktops}/share:/run/current-system/sw/share";

  # Services que Noctalia utilise (Wi-Fi, profils d'énergie, batterie : modules/common.nix),
  # trousseau pour les secrets, portails pour le sélecteur de fichiers.
  services.gnome.gnome-keyring.enable = true;
  xdg.portal.extraPortals = [
    pkgs.kdePackages.xdg-desktop-portal-kde
    pkgs.xdg-desktop-portal-gtk
  ];

  home-manager.users.clem = {lib, ...}: {
    imports = [../home/noctalia.nix];
    home.packages = [shade];

    # Couleurs kitty tirées du fond d'écran : Noctalia (template "kitty") écrit
    # themes/noctalia.conf à chaque changement de fond, mais kitty.conf est en
    # lecture seule (home-manager) et n'incluait que les couleurs fixes de
    # perso-shell. On l'inclut après elles (include absent = ignoré par kitty).
    programs.kitty.extraConfig = lib.mkAfter ''
      include themes/noctalia.conf
    '';
    # Recharge les kitty ouverts quand Noctalia réécrit le thème
    # (sous NixOS le processus s'appelle .kitty-wrapped).
    systemd.user.paths.kitty-noctalia-reload = {
      Unit.Description = "Surveille le thème kitty généré par Noctalia";
      Path.PathChanged = "%h/.config/kitty/themes/noctalia.conf";
      Install.WantedBy = ["default.target"];
    };

    # Les services de la session niri ne tournent pas sous Hyprland.
    systemd.user.services = {
      perso-shell.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=niri";
      swayidle.Unit.ConditionEnvironment = lib.mkForce ["WAYLAND_DISPLAY" "XDG_CURRENT_DESKTOP=niri"];
      hyprshade.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=niri";
      kitty-noctalia-reload = {
        Unit.Description = "Recharge les couleurs de kitty après un changement de fond d'écran";
        Service = {
          Type = "oneshot";
          ExecStart = "${pkgs.procps}/bin/pkill -USR1 -x .kitty-wrapped";
          SuccessExitStatus = "0 1";
        };
      };
    };
  };
}
