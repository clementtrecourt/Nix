{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  checkout = "${config.home.homeDirectory}/Nix/home/caelestia";
  configDir = "${config.xdg.configHome}/caelestia";
  stateDir = "${config.xdg.stateHome}/caelestia";
  cli = inputs.cykler-caelestia.inputs.caelestia-cli.packages.${pkgs.stdenv.hostPlatform.system}.default;
  sync = pkgs.writeShellScriptBin "caelestia-config-sync" ''
    exec ${lib.getExe pkgs.python3} ${./sync.py} \
      ${lib.escapeShellArgs [checkout configDir stateDir]} --apply-with ${lib.getExe cli} "$@"
  '';
in {
  home.packages = [sync];
  xdg.dataFile."caelestia/wallpapers".source = ./wallpapers;
  home.activation.seedCaelestiaSettings = lib.hm.dag.entryAfter ["linkGeneration"] ''
    run ${lib.getExe pkgs.python3} ${./sync.py} \
      ${lib.escapeShellArgs [(toString ./.) configDir stateDir]} --from seed
  '';

  systemd.user.services.caelestia-config-sync = {
    Unit = {
      Description = "Synchronise les préférences Caelestia avec le dépôt Nix";
      ConditionPathIsDirectory = checkout;
      ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
    };
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe sync;
    };
  };
  systemd.user.timers.caelestia-config-sync = {
    Unit = {
      Description = "Synchronisation des réglages Caelestia";
      PartOf = ["graphical-session.target"];
    };
    Timer = {
      OnActiveSec = "5s";
      OnUnitInactiveSec = "20s";
      AccuracySec = "1s";
    };
    Install.WantedBy = ["graphical-session.target"];
  };
}
