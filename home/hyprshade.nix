# hyprshade sous niri, partie utilisateur (niri patché : modules/hyprshade).
#
# Le vrai hyprshade (nixpkgs) avec toutes ses commandes :
#   hyprshade ls | on <shader> | off | toggle [shader] | current | auto
# Shaders fournis : blue-light-filter (réglé à `temperature`), vibrance,
# grayscale, invert-colors. Shaders perso : ~/.config/hyprshade/shaders/*.glsl
# (ou ~/.config/hypr/shaders), mêmes conventions que sous Hyprland.
#
# Le shader actif est écrit dans ~/.config/niri/hyprshade.kdl (inclus par
# config.kdl, rechargé à chaud) ; il est donc conservé d'une session à l'autre,
# puis recalé sur le planning à l'ouverture de session (hyprshade auto).
#
# Ne pas lancer `hyprshade install` : le planning systemd est déclaré ici.
{
  lib,
  pkgs,
  ...
}: let
  # Température du filtre lumière bleue, en kelvins (amont : 2600 K)
  temperature = 4500;

  # Hyprshade inclut la borne de fin. Les plages se suivent sans chevauchement.
  shades = [
    {
      name = "vibrance";
      start = "07:00:00";
      end = "17:59:59.999999";
    }
    {
      name = "blue-light-filter";
      start = "18:00:00";
      end = "06:59:59.999999";
    }
  ];

  hyprshade = pkgs.callPackage ../modules/hyprshade/package.nix {inherit temperature;};

  # Heures TOML non quotées (hyprshade attend des datetime.time) : écrit à la main
  configToml =
    lib.concatMapStrings (s: ''
      [[shades]]
      name = "${s.name}"
      start_time = ${s.start}
      end_time = ${s.end}

    '')
    shades;
in {
  home.packages = [hyprshade];

  xdg.configFile."hyprshade/config.toml".text = configToml;

  # Raccourci repris de l'ancienne config Hyprland
  xdg.configFile."niri/binds-hyprshade.kdl".text = ''
    binds {
        Mod+Shift+B hotkey-overlay-title="Filtre lumière bleue" { spawn "hyprshade" "toggle" "blue-light-filter"; }
    }
  '';

  # Équivalent déclaratif de `hyprshade install` + application à l'ouverture de session
  systemd.user.services.hyprshade = {
    Unit = {
      Description = "Applique le shader d'écran prévu (hyprshade auto)";
      After = ["graphical-session.target"];
      PartOf = ["graphical-session.target"];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${lib.getExe hyprshade} auto";
    };
    Install.WantedBy = ["graphical-session.target"];
  };

  systemd.user.timers.hyprshade = {
    Unit.Description = "Applique le shader d'écran selon le planning";
    Timer = {
      OnCalendar = map (s: "*-*-* ${s.start}") shades;
      AccuracySec = "1s";
    };
    Install.WantedBy = ["timers.target"];
  };
}
