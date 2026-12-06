{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ../../modules/common.nix
    ../../modules/gaming.nix
    ../../modules/hyprland-work.nix
  ];
  networking.hostName = "home";

  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = ["clem"];
    };
  };
  networking.firewall.interfaces.enp34s0.allowedTCPPorts = [22];
  # MonoCode, app iPhone : la connexion arrive en QUIC (UDP 38416) sur ce
  # bureau, en local (Wi-Fi) ou via Tailscale hors de la maison.
  networking.firewall.interfaces.enp34s0.allowedUDPPorts = [38416];
  networking.firewall.interfaces.tailscale0.allowedUDPPorts = [38416];

  # Écrans : détection automatique par niri tant que rien n'est déclaré.
  # Sous niri, régler les écrans (Réglages DMS > Écrans) puis lancer
  # `display-snippet` et coller le résultat ici (cf. modules/display.nix).
  my.display.outputs = {
    # DP-3 : BenQ GL2460, à gauche
    "PNP(BNQ) BenQ GL2460 EAE06904SL0" = {
      mode = "1920x1080@60";
      scale = 1.0;
      position = {
        x = 0;
        y = 0;
      };
    };
    # DP-2 : Samsung C27JG5x, écran principal
    "Samsung Electric Company C27JG5x H4ZN703548" = {
      mode = "2560x1440@143.998";
      scale = 1.0;
      position = {
        x = 1920;
        y = 0;
      };
      focusAtStartup = true;
    };
  };
  system.stateVersion = "26.05";
}
