# Session Hyprland du PC Work avec le shell Prism (Rust).
# Retour à Caelestia : tag `avant-prism` ou branche `caelestia` du dépôt.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  prism = pkgs.callPackage ../pkgs/prism {src = inputs.prism;};
  ctl = lib.getExe' prism "prism-ctl";
  # Verrouille puis attend que l'écran soit vraiment verrouillé (avant la veille).
  lock = pkgs.writeShellScript "prism-lock-work" ''
    ${ctl} lock lock
    for attempt in {1..20}; do
      if [[ "$(${ctl} lock status)" == locked* ]]; then
        exit 0
      fi
      sleep 0.1
    done
    exit 1
  '';
  hyprshade = pkgs.hyprshade.overrideAttrs (old: {
    postInstall =
      (old.postInstall or "")
      + ''
        substituteInPlace "$out/share/hyprshade/shaders/blue-light-filter.glsl" \
          --replace-fail 'const float temperature = 2600.0;' 'const float temperature = 4500.0;'
      '';
  });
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

  # Service PAM du verrouillage : prism-lock utilise /etc/pam.d/prism s'il existe.
  security.pam.services.prism = {};
  # Polices des thèmes Prism (Pixelify Sans, Water Brush, Baloo 2).
  fonts.packages = [prism];

  home-manager.users.clem = {config, ...}: let
    colors = "${config.xdg.configHome}/prism/colors.json";
    hyprColors = ../home/hyprland-prism-colors.lua;
    applyHyprColors = pkgs.writeShellScript "hyprland-prism-colors" ''
      exec ${lib.getExe' pkgs.hyprland "hyprctl"} eval "$(<${hyprColors})"
    '';
    qtPluginPrefix = pkgs.qt6.qtbase.qtPluginPrefix;
  in {
    xdg.configFile."uwsm/env-hyprland".text = ''
      export QT_QPA_PLATFORMTHEME=qtengine
      export QT_STYLE_OVERRIDE=Darkly
      export QT_PLUGIN_PATH="${pkgs.qtengine}/${qtPluginPrefix}:${pkgs.darkly}/${qtPluginPrefix}''${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
    '';
    xdg.configFile."hypr/hyprland.lua".source = ../home/hyprland-work.lua;
    xdg.configFile."hypr/prism-colors.lua".source = hyprColors;

    # Palette Material You tirée du fond d'écran : Prism appelle matugen à chaque
    # changement de fond, matugen écrit ~/.config/prism/colors.json.
    xdg.configFile."matugen/config.toml".text = ''
      [config]

      [templates.prism-rust]
      input_path = "${prism}/share/prism/deploy/matugen/prism-colors.json"
      output_path = "${colors}"
    '';

    home.packages = [prism shade pkgs.matugen pkgs.grim pkgs.slurp];

    systemd.user.paths.hyprland-prism-colors = {
      Unit = {
        Description = "Surveille la palette Prism pour Hyprland";
        ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
        PartOf = ["graphical-session.target"];
      };
      Path.PathChanged = colors;
      Install.WantedBy = ["graphical-session.target"];
    };

    systemd.user.services = {
      hyprland-prism-colors = {
        Unit.Description = "Applique les couleurs Prism aux bordures Hyprland";
        Service = {
          Type = "oneshot";
          ExecStart = applyHyprColors;
        };
      };
      perso-shell.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=niri";
      swayidle.Unit.ConditionEnvironment = lib.mkForce ["WAYLAND_DISPLAY" "XDG_CURRENT_DESKTOP=niri"];
      hyprshade.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=niri";
      # Repris de deploy/prismd.service, limité à Hyprland (Niri garde son shell).
      prismd = {
        Unit = {
          Description = "Prism Desktop Shell Daemon";
          Documentation = "https://github.com/Hellcat5011/prism";
          ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
          PartOf = ["graphical-session.target"];
          After = ["graphical-session.target"];
          Wants = ["xdg-desktop-autostart.target"];
          Before = ["xdg-desktop-autostart.target"];
        };
        Service = {
          ExecStart = lib.getExe prism;
          Restart = "always";
          RestartSec = "1s";
        };
        Install.WantedBy = ["graphical-session.target"];
      };
      prism-idle = {
        Unit = {
          Description = "Verrouillage Prism après 10 minutes ou avant la veille";
          ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
          PartOf = ["graphical-session.target"];
          After = ["prismd.service"];
        };
        Service.ExecStart = "${lib.getExe pkgs.swayidle} -w timeout 600 ${lock} before-sleep ${lock}";
        Install.WantedBy = ["graphical-session.target"];
      };
      hyprshade-work = {
        Unit = {
          Description = "Filtre de lumière bleue Hyprland";
          ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${lib.getExe shade} auto";
        };
      };
    };
    systemd.user.timers.hyprshade-work = {
      Timer = {
        inherit (config.systemd.user.timers.hyprshade.Timer) OnCalendar AccuracySec;
      };
      Install.WantedBy = ["timers.target"];
    };
  };
}
