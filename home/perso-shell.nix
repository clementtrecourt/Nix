{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.my.shell;
  qs = "${pkgs.quickshell}/bin/qs";
  lockSession = pkgs.writeShellApplication {
    name = "perso-shell-lock";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      ${qs} -c perso ipc call lock lock
      for _attempt in {1..30}; do
        if [[ "$(${qs} -c perso ipc call lock isLocked)" == true ]]; then
          exit 0
        fi
        sleep 0.1
      done
      echo "perso-shell: le compositeur n’a pas confirmé le verrouillage" >&2
      exit 1
    '';
  };

  googleSansFlexSource = "https://raw.githubusercontent.com/caelestia-dots/shell/bb6cd2eebb41a609fade6b3c11ef6aa4d8aa486c/assets/google-sans-flex";
  googleSansFlexFont = pkgs.fetchurl {
    name = "GoogleSansFlex.ttf";
    url = "${googleSansFlexSource}/GoogleSansFlex-VariableFont_GRAD,ROND,opsz,slnt,wdth,wght.ttf";
    hash = "sha256-JRCot6JL6x/oFj6aSYE8z+lrVFNES5RD1CZlyk+jIMk=";
  };
  googleSansFlexLicense = pkgs.fetchurl {
    url = "${googleSansFlexSource}/LICENSE";
    hash = "sha256-+3VfoygNHSFaIN8uZP5qD3X4IIQ5sRZxl4IUquYNKZc=";
  };
  googleSansFlex = pkgs.runCommand "google-sans-flex" {} ''
    install -Dm644 ${googleSansFlexFont} "$out/share/fonts/truetype/GoogleSansFlex.ttf"
    install -Dm644 ${googleSansFlexLicense} "$out/share/licenses/google-sans-flex/OFL.txt"
  '';

  palette = pkgs.writeText "perso-shell-qt6ct.conf" ''
    [ColorScheme]
    active_colors=#e6e6e6, #141417, #303034, #242428, #0b0b0d, #1f1f23, #e6e6e6, #ffffff, #e6e6e6, #0b0b0d, #0b0b0d, #000000, #d0d0d8, #0b0b0d, #b0c8ff, #d1b8ef, #141417, #000000, #141417, #e6e6e6, #8a8a90, #d0d0d8
    inactive_colors=#e6e6e6, #141417, #303034, #242428, #0b0b0d, #1f1f23, #e6e6e6, #ffffff, #e6e6e6, #0b0b0d, #0b0b0d, #000000, #303034, #e6e6e6, #b0c8ff, #d1b8ef, #141417, #000000, #141417, #e6e6e6, #8a8a90, #d0d0d8
    disabled_colors=#8a8a90, #141417, #303034, #242428, #0b0b0d, #1f1f23, #8a8a90, #8a8a90, #8a8a90, #0b0b0d, #0b0b0d, #000000, #303034, #8a8a90, #8a8a90, #8a8a90, #141417, #000000, #141417, #8a8a90, #555559, #8a8a90
  '';
in {
  options.my.shell = {
    backend = lib.mkOption {
      type = lib.types.enum ["dms" "perso"];
      default = "dms";
      description = "Shell de bureau de cette machine.";
    };
    checkout = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/orca/projects/~";
      description = "Chemin du dépôt contenant la configuration Quickshell.";
    };
  };

  config = lib.mkIf (cfg.backend == "perso") {
    xdg.configFile."quickshell/perso".source =
      config.lib.file.mkOutOfStoreSymlink "${cfg.checkout}/shell";

    systemd.user.services.perso-shell = {
      Unit = {
        Description = "Shell personnel Quickshell";
        PartOf = ["graphical-session.target"];
      };
      Service = {
        ExecStart = "${qs} -c perso";
        Restart = "on-failure";
        Environment = [
          "PATH=/run/wrappers/bin:${lib.makeBinPath [pkgs.coreutils pkgs.niri pkgs.cliphist pkgs.wl-clipboard pkgs.brightnessctl pkgs.fd pkgs.systemd]}:${config.home.profileDirectory}/bin:/run/current-system/sw/bin"
          "QT_PLUGIN_PATH=${pkgs.qt6.qtimageformats}/lib/qt-6/plugins"
          "PERSO_SHELL_TEXT_FONT=${googleSansFlex}/share/fonts/truetype/GoogleSansFlex.ttf"
        ];
      };
      Install.WantedBy = ["graphical-session.target"];
    };

    home.packages = with pkgs; [quickshell cliphist wl-clipboard brightnessctl fd googleSansFlex rubik];
    fonts.fontconfig.enable = true;
    services.cliphist = {
      enable = true;
      allowImages = true;
    };
    services.swayidle = {
      enable = true;
      timeouts = [
        {
          timeout = 600;
          command = lib.getExe lockSession;
        }
      ];
      events.before-sleep = lib.getExe lockSession;
    };

    programs.kitty.extraConfig = lib.mkBefore ''
      background #0b0b0d
      foreground #e6e6e6
    '';
    # Gère aussi les feuilles CSS locales que les thèmes dynamiques ont pu écrire.
    gtk.gtk3.extraCss = "/* Adwaita sombre */";
    gtk.gtk4.extraCss = "/* Adwaita sombre */";
    gtk.theme = lib.mkForce {
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };
    dconf.settings."org/gnome/desktop/interface".gtk-theme = lib.mkForce "adw-gtk3-dark";

    qt.style.name = lib.mkForce "fusion";
    home.activation.qt6ctFonts = lib.mkForce (lib.hm.dag.entryAfter ["writeBoundary"] "");
    xdg.configFile."qt6ct/qt6ct.conf".text = ''
      [Appearance]
      style=Fusion
      color_scheme_path=${palette}
      custom_palette=true
      icon_theme=Colloid-Dark

      [Fonts]
      general="SF Pro Text,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
      fixed="SF Mono,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
    '';
  };
}
