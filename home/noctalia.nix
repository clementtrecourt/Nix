# Shell Noctalia (v5, nightly) sous Hyprland, sur home et work.
#
# - Version : input `noctalia` (branche cachix = dernier commit de main déjà compilé),
#   mis à jour à chaque nrs / nrt / nrb.
# - Lancement : par Hyprland au démarrage (hyprland.start dans hyprland-noctalia.lua),
#   pas de service systemd : la session niri garde son propre shell.
# - Réglages : la base déclarative ci-dessous va dans ~/.config/noctalia/config.toml ;
#   ce qu'on change dans Réglages Noctalia est écrit dans
#   ~/.local/state/noctalia/settings.toml et passe par-dessus.
{
  inputs,
  pkgs,
  ...
}: {
  imports = [inputs.noctalia.homeModules.default];

  programs.noctalia = {
    enable = true;
    # Commandes appelées par Noctalia (lanceur, captures, presse-papiers…)
    extraPackages = with pkgs; [wl-clipboard libnotify];
    settings = {
      # Verrouillage après 10 minutes (comme avant), écran éteint une minute plus tard.
      idle.behavior = {
        lock = {
          enabled = true;
          timeout = 600;
          action = "lock";
        };
        screen-off = {
          enabled = true;
          timeout = 660;
          action = "screen_off";
        };
      };
      # Remplace hyprshade : filtre lumière bleue à 4500 K de 18 h à 7 h.
      location = {
        custom_schedule = true;
        sunset = "18:00";
        sunrise = "07:00";
      };
      nightlight = {
        enabled = true;
        temperature_night = 4500;
      };
    };
  };

  xdg.configFile."hypr/hyprland.lua".source = ./hyprland-noctalia.lua;
}
