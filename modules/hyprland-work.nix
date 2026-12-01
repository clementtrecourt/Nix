{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  fork = inputs.cykler-caelestia;
  system = pkgs.stdenv.hostPlatform.system;
  baseShell = fork.packages.${system}.with-cli;
  imagePlugin = baseShell.plugin.overrideAttrs (old: {
    patches = (old.patches or []) ++ [./caelestia/halftone.patch];
  });
  shell = baseShell.overrideAttrs (old: {
    buildInputs = map (dep: if dep.outPath == baseShell.plugin.outPath then imagePlugin else dep) old.buildInputs;
    passthru = old.passthru // {plugin = imagePlugin;};
    patches = (old.patches or []) ++ [./caelestia/wallpaper-navigation.patch];
    postInstall = (old.postInstall or "") + ''
      ${pkgs.qt6.qtshadertools}/bin/qsb --qt6 -o "$out/share/caelestia-shell/modules/wallpaperselector/wallpaper-slice.frag.qsb" \
        ${./caelestia/wallpaper-slice.frag}
    '';
  });
  cli = fork.inputs.caelestia-cli.packages.${system}.default;
  lock = pkgs.writeShellScript "caelestia-lock-work" ''
    ${lib.getExe shell} ipc call lock lock
    for attempt in {1..20}; do
      if [[ "$(${lib.getExe shell} ipc call lock isLocked)" == true ]]; then
        exit 0
      fi
      sleep 0.1
    done
    exit 1
  '';
  hyprshade = pkgs.hyprshade.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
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

  home-manager.users.clem = {config, ...}: let
    scheme = "${config.xdg.stateHome}/caelestia/scheme.json";
    hyprPalette = "${config.xdg.configHome}/hypr/scheme/current.lua";
    hyprColors = ../home/hyprland-caelestia-colors.lua;
    qtPluginPrefix = pkgs.qt6.qtbase.qtPluginPrefix;
    applyHyprColors = pkgs.writeShellScript "hyprland-caelestia-colors" ''
      exec ${lib.getExe' pkgs.hyprland "hyprctl"} eval "$(<${hyprColors})"
    '';
    kittyTheme = pkgs.writeShellScript "kitty-caelestia-theme" ''
      case ":''${XDG_CURRENT_DESKTOP:-}:" in
        *:Hyprland:*) ;;
        *) exit 0 ;;
      esac

      if [[ -r ${lib.escapeShellArg scheme} ]]; then
        ${lib.getExe pkgs.jq} -r '
          def color($name; $value):
            select($value | type == "string" and test("^#?[a-fA-F0-9]{6}$"))
            | "\($name) #\($value | ltrimstr("#"))";
          .colours as $palette |
          color("foreground"; $palette.onSurface),
          color("background"; $palette.surface),
          color("cursor"; $palette.secondary),
          color("selection_background"; $palette.secondary),
          color("selection_foreground"; $palette.onSecondary),
          (range(16) as $index | color("color\($index)"; $palette["term\($index)"]))
        ' ${lib.escapeShellArg scheme}
      fi
    '';
  in {
    imports = [../home/caelestia/sync.nix];

    # Le CLI Caelestia écrit les palettes GTK et Qt lors des changements de thème.
    gtk.gtk3.extraCss = lib.mkForce "";
    gtk.gtk4.extraCss = lib.mkForce "";
    programs.zed-editor.userSettings.theme = lib.mkForce "Caelestia";

    xdg.configFile."uwsm/env-hyprland".text = ''
      export QT_QPA_PLATFORMTHEME=qtengine
      export QT_STYLE_OVERRIDE=Darkly
      export QT_PLUGIN_PATH="${pkgs.qtengine}/${qtPluginPrefix}:${pkgs.darkly}/${qtPluginPrefix}''${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
    '';
    xdg.configFile."hypr/caelestia-colors.lua".source = hyprColors;

    systemd.user.paths.hyprland-caelestia-colors = {
      Unit = {
        Description = "Surveille les couleurs Caelestia pour Hyprland";
        ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
        PartOf = ["graphical-session.target"];
      };
      Path.PathChanged = hyprPalette;
      Install.WantedBy = ["graphical-session.target"];
    };

    programs.kitty.extraConfig = lib.mkAfter "geninclude ${kittyTheme}";
    systemd.user.paths.kitty-caelestia = {
      Unit = {
        Description = "Surveille la palette Caelestia pour Kitty";
        ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
        PartOf = ["graphical-session.target"];
      };
      Path.PathChanged = scheme;
      Install.WantedBy = ["graphical-session.target"];
    };
    home.packages = [shell cli shade pkgs.fuzzel pkgs.grim pkgs.slurp];
    xdg.configFile."hypr/hyprland.lua".source = ../home/hyprland-work.lua;

    systemd.user.services = {
      hyprland-caelestia-colors = {
        Unit.Description = "Applique les couleurs Caelestia aux bordures Hyprland";
        Service = {
          Type = "oneshot";
          ExecStart = applyHyprColors;
        };
      };
      kitty-caelestia = {
        Unit.Description = "Recharge les couleurs Caelestia dans Kitty";
        Service = {
          Type = "oneshot";
          ExecStart = "${lib.getExe' pkgs.procps "pkill"} -USR1 -x ([.]kitty-wrapped|kitty)";
          SuccessExitStatus = [1];
        };
      };
      perso-shell.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=niri";
      swayidle.Unit.ConditionEnvironment = lib.mkForce ["WAYLAND_DISPLAY" "XDG_CURRENT_DESKTOP=niri"];
      hyprshade.Unit.ConditionEnvironment = "XDG_CURRENT_DESKTOP=niri";
      caelestia = {
        Unit = {
          Description = "Cykler Caelestia";
          ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
          PartOf = ["graphical-session.target"];
        };
        Service = {
          ExecStart = "${lib.getExe shell}";
          Restart = "on-failure";
          Environment = "QT_QPA_PLATFORM=wayland";
        };
        Install.WantedBy = ["graphical-session.target"];
      };
      caelestia-idle = {
        Unit = {
          Description = "Verrouillage Caelestia après 10 minutes ou avant la veille";
          ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
          PartOf = ["graphical-session.target"];
          After = ["caelestia.service"];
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
