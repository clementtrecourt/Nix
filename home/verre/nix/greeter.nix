# Verre as the login screen, in front of greetd.
#
# A login screen that fails locks its owner out, so this one never stands alone: when it crashes,
# draws nothing within 20 seconds, or F10 is pressed, tuigreet takes its place on the same screen.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.programs.verre-greeter;
  xkb = config.services.xserver.xkb;

  # The lock's own face, with stand-ins for the parts of the shell it asks about.
  face = pkgs.runCommand "verre-greeter-face" {} ''
    mkdir -p $out/shaders
    cp ${../LockFace.qml} $out/LockFace.qml
    cp ${../Pill.qml} $out/Pill.qml
    cp ${../shaders/lock.frag.qsb} $out/shaders/lock.frag.qsb
    cp ${../greeter}/*.qml $out/
  '';

  hypr = pkgs.writeText "verre-greeter.lua" ''
    ${cfg.monitors}
    hl.config({
      input = { kb_layout = "${xkb.layout}", kb_variant = "${xkb.variant}" },
      animations = { enabled = false },
      misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true, force_default_wallpaper = 0, background_color = "rgb(000000)", key_press_enables_dpms = true, mouse_move_enables_dpms = true },
      ecosystem = { no_update_news = true, no_donation_nag = true },
      cursor = { inactive_timeout = 1 },
    })
    hl.on("hyprland.start", function()
      hl.exec_cmd("${lib.getExe cfg.quickshell} -p ${face} > $VERRE_NOTES/log 2>&1; hyprctl dispatch 'hl.dsp.exit()'")
    end)
  '';

  start = pkgs.writeShellScript "verre-greeter" ''
    export VERRE_NOTES=$(${pkgs.coreutils}/bin/mktemp -d)
    export HOME=$VERRE_NOTES/home XDG_CACHE_HOME=$VERRE_NOTES/home/.cache XDG_CONFIG_HOME=$VERRE_NOTES/home/.config XDG_DATA_HOME=$VERRE_NOTES/home/.local/share
    ${pkgs.coreutils}/bin/mkdir -p "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME/fonts"
    ${lib.concatMapStringsSep "\n    " (f: ''${pkgs.coreutils}/bin/ln -s ${f}/share/fonts "$XDG_DATA_HOME/fonts/"$(${pkgs.coreutils}/bin/basename ${f})'') cfg.fonts}
    export PATH=${lib.makeBinPath [config.programs.hyprland.package config.systemd.package pkgs.coreutils pkgs.bash]}:$PATH
    export XKB_CONFIG_ROOT=${xkb.dir}
    export VERRE_USER=${lib.escapeShellArg cfg.user} VERRE_SESSION=${lib.escapeShellArg cfg.session}
    export VERRE_NAME=${lib.escapeShellArg cfg.name} VERRE_KEYS=${lib.escapeShellArg cfg.keyboard} VERRE_DARK=${toString cfg.screensOff}

    Hyprland -c ${hypr} > "$VERRE_NOTES/hyprland.log" 2>&1 &
    screen=$!
    for _ in $(seq 40); do
      sleep .5
      kill -0 $screen 2>/dev/null || break
      [ -e "$VERRE_NOTES/alive" ] && break
    done
    # Nothing drawn: hung or no graphics.
    [ -e "$VERRE_NOTES/alive" ] || kill -9 $screen 2>/dev/null
    wait $screen
    [ -e "$VERRE_NOTES/done" ] && exit 0
    echo "verre-greeter: no login, starting the text one" >&2
    exec ${lib.getExe pkgs.tuigreet} --time --remember --cmd ${lib.escapeShellArg cfg.session}
  '';
in {
  options.programs.verre-greeter = {
    enable = lib.mkEnableOption "the Verre login screen";
    user = lib.mkOption {
      type = lib.types.str;
      description = "Who logs in; the screen only asks for the password.";
    };
    name = lib.mkOption {
      type = lib.types.str;
      default = lib.toSentenceCase cfg.user;
      defaultText = "the user, capitalised";
      description = "What the screen calls them.";
    };
    keyboard = lib.mkOption {
      type = lib.types.str;
      default = xkb.layout + lib.optionalString (xkb.variant != "") " (${xkb.variant})";
      defaultText = "layout of services.xserver.xkb";
      description = "Name of the keyboard layout, shown in a corner.";
    };
    screensOff = lib.mkOption {
      type = lib.types.ints.positive;
      default = 300;
      description = "Seconds without anyone before the screens go off.";
    };
    session = lib.mkOption {
      type = lib.types.str;
      default = "${lib.getExe pkgs.uwsm} start -e -D Hyprland hyprland.desktop";
      description = "Command of the session.";
    };
    monitors = lib.mkOption {
      type = lib.types.lines;
      default = ''hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })'';
      description = "Hyprland Lua describing the monitors.";
    };
    quickshell = lib.mkOption {
      type = lib.types.package;
      default = pkgs.quickshell;
      description = "Quickshell used for the screen.";
    };
    fonts = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [pkgs.rubik pkgs.material-symbols];
      description = "Fonts of the screen until the session has left its own there.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.greetd = {
      enable = true;
      settings.default_session.command = "${start}";
    };
    # Written by the session itself (Theme.qml): a colour, a font and a picture.
    systemd.tmpfiles.rules = ["d /var/lib/verre-greeter 0755 ${cfg.user} users -"];
  };
}
