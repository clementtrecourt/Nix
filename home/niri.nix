# Niri + DMS : config de base (inspirée du niri.kdl de référence DMS).
# Niri lui-même est installé côté système (programs.niri dans modules/common.nix).
#
# Ordre de chargement de ~/.config/niri/config.kdl :
#   1. ce fichier (input, layout, règles)
#   2. binds-dms.kdl     : raccourcis du modèle DMS (versionné avec l'input `dms`)
#   3. binds-island.kdl  : raccourcis "dynamic island" (surchargent les précédents)
#   4. dms/*.kdl         : fichiers générés par DMS (couleurs, layout, animations...),
#                          modifiables depuis Réglages DMS, donc jamais gérés par Nix.
{
  config,
  inputs,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  # Écrans de la machine : même KDL que le greeter (modules/display.nix)
  outputsKdl = osConfig.my.display.niriOutputsKdl;

  # Affiche les écrans actuels au format my.display.outputs, à coller dans la config de l'hôte
  displaySnippet = pkgs.writeShellApplication {
    name = "display-snippet";
    runtimeInputs = [pkgs.jq];
    text = ''
      niri msg --json outputs | jq -r '
        def tr: {"Normal":"normal","_90":"90","_180":"180","_270":"270","Flipped":"flipped",
                 "Flipped90":"flipped-90","Flipped180":"flipped-180","Flipped270":"flipped-270"}[.] // "normal";
        def fmt: tostring | if test("\\.") then . else . + ".0" end;
        "  my.display.outputs = {",
        (to_entries[] | .value as $o
          | ($o.modes[$o.current_mode // 0]) as $m
          | (if $o.serial != null and $o.make != "Unknown"
             then "\($o.make) \($o.model) \($o.serial)" else $o.name end) as $id
          | "    # \($o.name) : \($o.make) \($o.model)",
            "    \"\($id)\" = {",
            (if $o.logical == null then "      enable = false;" else
              "      mode = \"\($m.width)x\($m.height)@\(($m.refresh_rate / 1000 * 1000 | round) / 1000)\";",
              "      scale = \($o.logical.scale | fmt);",
              "      position = { x = \($o.logical.x); y = \($o.logical.y); };",
              (if ($o.logical.transform | tr) != "normal" then "      transform = \"\($o.logical.transform | tr)\";" else empty end),
              (if $o.vrr_enabled then "      vrr = true;" else empty end)
            end),
            "    };"),
        "  };"'
    '';
  };

  dmsEmbedded = "${inputs.dms}/core/internal/config/embedded";

  # Raccourcis officiels DMS, terminal remplacé par kitty
  dmsBinds = pkgs.runCommand "niri-binds-dms.kdl" {} ''
    substitute ${dmsEmbedded}/niri-binds.kdl $out \
      --replace-fail '{{TERMINAL_COMMAND}}' 'kitty'
  '';

  # Bordure "verre" : mêmes couleurs que le thème DMS, mais translucides avec un
  # reflet en dégradé. Template matugen à nous, que DMS rend à chaque changement
  # de thème (il fusionne ~/.config/matugen/dms/configs/*.toml) vers
  # niri/glass-colors.kdl, inclus APRÈS dms/colors.kdl pour le surcharger.
  # Opacité en hex sur 2 chiffres : ff = 100 %, b3 = 70 %, 80 = 50 %, 4d = 30 %, 26 = 15 %.
  glassTemplate = pkgs.writeText "niri-glass-colors.kdl" ''
    // Généré par DMS depuis home/niri.nix (glassTemplate), ne pas éditer.
    layout {
        focus-ring {
            active-gradient   from="{{colors.primary.default.hex}}b3" to="{{colors.primary.default.hex}}26" angle=135 in="oklch"
            inactive-gradient from="{{colors.outline.default.hex}}4d" to="{{colors.outline.default.hex}}10" angle=135 in="oklch"
            urgent-color      "{{colors.error.default.hex}}b3"
        }
    }
  '';

  perso = config.my.shell.backend == "perso";
  call = args: ''spawn "${pkgs.quickshell}/bin/qs" "-c" "perso" "ipc" "call" ${lib.concatMapStringsSep " " builtins.toJSON args};'';
  toggle = panel: call ["panels" "toggle" panel];
  static = ["layout" "animations" "windowrules" "input" "cursor" "alttab" "colors"];

  island = activity: ''spawn "dms" "ipc" "call" "island" "toggle" "${activity}";'';
in {
  xdg.configFile."xkb/symbols/us_qwerty-fr".source = "${inputs.qwerty-fr}/linux/us_qwerty-fr";

  xdg.configFile."niri/binds-dms.kdl" = lib.mkIf (!perso) {source = dmsBinds;};
  xdg.configFile."matugen/dms/configs/niri-glass.toml" = lib.mkIf (!perso) {
    text = ''
      [templates.niriglass]
      input_path = '${glassTemplate}'
      output_path = '${config.xdg.configHome}/niri/glass-colors.kdl'
    '';
  };
  xdg.configFile."niri/outputs.kdl".text = outputsKdl;
  home.packages = [displaySnippet];

  # Un raccourci par activité de l'île, comme sur la vidéo de référence
  xdg.configFile."niri/binds-island.kdl" = lib.mkIf (!perso) {
    text = ''
      binds {
          Mod+Space hotkey-overlay-title="Island: Spotlight" { ${island "launcher"} }
          Mod+M     hotkey-overlay-title="Island: Média" { ${island "media"} }
          Mod+D     hotkey-overlay-title="Island: Dashboard" { spawn "dms" "ipc" "call" "dash" "toggle" ""; }
          Mod+Y     hotkey-overlay-title="Island: Fonds d'écran" { ${island "wallpaper"} }
          Mod+A     hotkey-overlay-title="Island: Spotlight" { ${island "launcher"} }
          Mod+Shift+A hotkey-overlay-title="Island: Centre de contrôle" { ${island "controlcenter"} }
          Mod+Ctrl+N hotkey-overlay-title="Island: Notifications" { ${island "notificationcenter"} }
          Mod+B     hotkey-overlay-title="Island: Météo" { ${island "weather"} }
          Mod+V     hotkey-overlay-title="Island: Presse-papiers" { ${island "clipboard"} }
          Mod+Escape hotkey-overlay-title="Island: Fermer" { spawn "dms" "ipc" "call" "island" "close"; }

          // Écran "d'en face" : niri choisit le moniteur suivant, aucun nom d'écran en dur
          // (avec 2 écrans = l'autre ; avec 3+ = tour à tour). Le focus suit la fenêtre.
          Mod+Shift+O hotkey-overlay-title="Fenêtre vers l'autre écran" { move-window-to-monitor-next; }
          Mod+Ctrl+O  hotkey-overlay-title="Focus sur l'autre écran" { focus-monitor-next; }

          // Actions DMS déplacées (Mod+Escape / Mod+Shift+P sont pris ci-dessus)
          Mod+Ctrl+Escape allow-inhibiting=false hotkey-overlay-title="Suspendre les raccourcis (VM, jeux)" { toggle-keyboard-shortcuts-inhibit; }
          Mod+Ctrl+P hotkey-overlay-title="Éteindre les écrans" { power-off-monitors; }

          // Habitudes conservées de l'ancienne config
          Mod+E hotkey-overlay-title="Yazi" { spawn "kitty" "-e" "yazi"; }
          Print { screenshot; }
          Mod+P { screenshot; }
          Mod+Shift+P { screenshot-window; }
      }
    '';
  };

  xdg.configFile."niri/niri-static" = lib.mkIf perso {source = ./niri-static;};
  xdg.configFile."niri/binds-perso.kdl" = lib.mkIf perso {
    text = ''
      include "niri-static/binds-base.kdl"

      binds {
          Mod+Space repeat=false { ${toggle "launcher"} }
          Mod+A repeat=false { ${toggle "launcher"} }
          Mod+V repeat=false { ${toggle "clipboard"} }
          Mod+Y repeat=false { ${toggle "wallpaper"} }
          Mod+Ctrl+N repeat=false { ${toggle "notifications"} }
          Mod+X repeat=false { ${toggle "power"} }
          Mod+Alt+L repeat=false allow-inhibiting=false { ${call ["lock" "lock"]} }
          Mod+Escape repeat=false { ${call ["panels" "close"]} }

          XF86AudioRaiseVolume allow-when-locked=true { ${call ["audio" "increment" "3"]} }
          XF86AudioLowerVolume allow-when-locked=true { ${call ["audio" "decrement" "3"]} }
          XF86AudioMute allow-when-locked=true repeat=false { ${call ["audio" "mute"]} }
          XF86AudioMicMute allow-when-locked=true repeat=false { ${call ["audio" "micmute"]} }
          XF86MonBrightnessUp allow-when-locked=true { ${call ["brightness" "increment" "5"]} }
          XF86MonBrightnessDown allow-when-locked=true { ${call ["brightness" "decrement" "5"]} }
          XF86AudioPause allow-when-locked=true { spawn "${pkgs.playerctl}/bin/playerctl" "play-pause"; }
          XF86AudioPlay allow-when-locked=true { spawn "${pkgs.playerctl}/bin/playerctl" "play-pause"; }
          XF86AudioPrev allow-when-locked=true { spawn "${pkgs.playerctl}/bin/playerctl" "previous"; }
          XF86AudioNext allow-when-locked=true { spawn "${pkgs.playerctl}/bin/playerctl" "next"; }

          // Écran "d'en face" : niri choisit le moniteur suivant, aucun nom d'écran en dur
          // (avec 2 écrans = l'autre ; avec 3+ = tour à tour). Le focus suit la fenêtre.
          Mod+Shift+O hotkey-overlay-title="Fenêtre vers l'autre écran" { move-window-to-monitor-next; }
          Mod+Ctrl+O  hotkey-overlay-title="Focus sur l'autre écran" { focus-monitor-next; }

          // Actions DMS déplacées (Mod+Escape / Mod+Shift+P sont pris ci-dessus)
          Mod+Ctrl+Escape allow-inhibiting=false hotkey-overlay-title="Suspendre les raccourcis (VM, jeux)" { toggle-keyboard-shortcuts-inhibit; }
          Mod+Ctrl+P hotkey-overlay-title="Éteindre les écrans" { power-off-monitors; }

          // Habitudes conservées de l'ancienne config
          Mod+E hotkey-overlay-title="Yazi" { spawn "kitty" "-e" "yazi"; }
          Print { screenshot; }
          Mod+P { screenshot; }
          Mod+Shift+P { screenshot-window; }
      }
    '';
  };

  xdg.configFile."niri/config.kdl".text = ''
    config-notification {
        disable-failed
    }

    input {
        keyboard {
            xkb {
                layout "us_qwerty-fr"
                variant "qwerty-fr"
            }
            repeat-delay 400
            repeat-rate 25
            numlock
        }
        // tap / dwt / natural-scroll / accel : Réglages DMS (dms/input.kdl)
        touchpad {
            drag true
            drag-lock
        }
        // 0 % : survoler une colonne à moitié visible ne fait pas défiler la vue
        focus-follows-mouse max-scroll-amount="0%"
        warp-mouse-to-focus
        // Mod+2 depuis le bureau 2 ramène au bureau précédent
        workspace-auto-back-and-forth
    }

    gestures {
        hot-corners {
            off
        }
    }

    // Apparence gérée par DMS, qui fait foi (inclus plus bas, donc prioritaire) :
    //   gaps, largeur du focus-ring, coins arrondis, clip-to-geometry,
    //   draw-border-with-background, couleurs (dms/layout.kdl, dms/colors.kdl).
    // Ne pas les redéfinir ici : ce serait sans effet.
    layout {
        center-focused-column "never"
        preset-column-widths {
            proportion 0.5
            proportion 0.66667
            proportion 1.0
        }
        default-column-width { proportion 0.66667; }
        border {
            off
        }
        // Couleur de l'ombre : dms/colors.kdl
        shadow {
            on
            softness 30
            spread 5
            offset x=0 y=5
        }
    }

    // Le fond d'écran DMS reste visible derrière l'overview (fond flouté)
    layer-rule {
        match namespace="^${
      if perso
      then "perso-wallpaper"
      else "quickshell"
    }$"
        place-within-backdrop true
    }

    overview {
        workspace-shadow {
            off
        }
    }

    // XDG_CURRENT_DESKTOP vient de niri-session ; Firefox/Zen et Electron
    // sont en Wayland par défaut.
    environment {
        QT_QPA_PLATFORMTHEME "qt6ct"
    }

    // Même curseur que home.pointerCursor (home/common.nix) : un seul endroit à modifier
    cursor {
        xcursor-theme "${config.home.pointerCursor.name}"
        xcursor-size ${toString config.home.pointerCursor.size}
        hide-when-typing
        hide-after-inactive-ms 3000
    }

    hotkey-overlay {
        skip-at-startup
    }

    prefer-no-csd
    screenshot-path "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png"

    // Bureau nommé pour le navigateur (premier bureau de l'écran principal)
    workspace "web"
    spawn-at-startup "zen"

    window-rule {
        // Toujours un espace autour des fenêtres : une appli qui s'ouvre
        // "maximisée" (Zen, Chrome, Electron...) devient une colonne pleine
        // largeur avec les gaps, au lieu d'occuper l'écran bord à bord.
        open-maximized-to-edges false
    }
    window-rule {
        match app-id=r#"^zen"# at-startup=true
        open-on-workspace "web"
    }
    window-rule {
        // Sur NixOS, les applis Python encapsulées ont l'app-id ".<nom>-wrapped"
        match app-id=r#"^\.blueman-manager-wrapped$"#
        match app-id=r#"^org\.pulseaudio\.pavucontrol$"#
        match app-id=r#"^xdg-desktop-portal-(gtk|gnome)$"#
        open-floating true
    }
    window-rule {
        match app-id=r#"firefox$"# title="^Picture-in-Picture$"
        match app-id=r#"^zen"# title="^Picture-in-Picture$"
        open-floating true
        default-floating-position x=32 y=32 relative-to="top-right"
        default-column-width { fixed 480; }
    }
    window-rule {
        match app-id=r#"^steam$"# title=r#"^notificationtoasts_\d+_desktop$"#
        default-floating-position x=10 y=10 relative-to="bottom-right"
        open-focused false
    }

    // Flou d'arrière-plan (natif niri) derrière les fenêtres transparentes
    blur {
        passes 3
        offset 5
        noise 0
        saturation 0.8
    }
    window-rule {
        match app-id="kitty"
        match app-id=r#"^zen"#
        background-effect {
            blur true
        }
    }
    window-rule {
        // MonoCode (Tauri) et Monocode Native (GPUI) façon "verre" macOS.
        // La transparence vient de l'appli elle-même (seul le fond est translucide,
        // le texte reste net) ; niri ajoute juste le flou derrière, que ni Tauri ni
        // GPUI ne savent faire sous niri.
        // À activer dans l'appli > Réglages > Apparence (thème sombre) :
        //   "Inset layout" OFF (sous Linux l'inset reste toujours opaque)
        //   "Main pane glass" / "Body glass" ON, puis "Sidebar opacity" (= teinte).
        // Pas d'`opacity` ici : elle s'appliquerait aussi au texte.
        match app-id="^monocode$"
        match app-id=r#"^dev\.usemono\.gpui$"#
        background-effect {
            blur true
        }
    }

    debug {
        honor-xdg-activation-with-invalid-serial
    }

    recent-windows {
        binds {
            Alt+Tab         { next-window scope="output"; }
            Alt+Shift+Tab   { previous-window scope="output"; }
            Alt+grave       { next-window filter="app-id"; }
            Alt+Shift+grave { previous-window filter="app-id"; }
        }
    }

    // Écrans : Nix d'abord (niri retient le PREMIER bloc qui correspond à un écran),
    // donc la config de l'hôte fait foi ; dms/outputs.kdl (Réglages DMS > Écrans)
    // ne sert que pour les écrans non déclarés (projecteur, écran de passage...).
    include "outputs.kdl"

    ${
      if perso
      then ''include "binds-perso.kdl"''
      else "include \"binds-dms.kdl\"\ninclude \"binds-island.kdl\""
    }
    include "binds-hyprshade.kdl"

    // Fichiers générés par DMS (Réglages > Compositeur / Thème)
    ${
      if perso
      then lib.concatMapStringsSep "\n" (name: ''include "niri-static/${name}.kdl"'') static
      else
        lib.concatMapStringsSep "\n" (name: ''include optional=true "${name}.kdl"'') [
          "dms/colors"
          "glass-colors"
          "dms/layout"
          "dms/alttab"
          "dms/animations"
          "dms/binds"
          "dms/outputs"
          "dms/cursor"
          "dms/input"
          "dms/wpblur"
          "dms/windowrules"
        ]
    }

    // Shader plein écran courant, écrit par hyprshade (home/hyprshade.nix).
    // En dernier : c'est lui qui fait foi pour screen-shader.
    include optional=true "hyprshade.kdl"
  '';
}
