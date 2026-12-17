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
    ../../modules/work.nix
    ../../modules/hyprland-work.nix
    ../../modules/diffmed-tunnels
  ];

  boot = {
    consoleLogLevel = 3;

    kernelParams = [
      "quiet"
      "rd.udev.log_level=3"
      "rd.systemd.show_status=auto"
    ];

    loader.timeout = 0;
  };

  networking.hostName = "work";

  # SSH entrant : clés uniquement (~/.ssh/authorized_keys), LAN + Tailscale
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
  networking.firewall.interfaces.enp3s0.allowedTCPPorts = [22];
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [22];

  # Le LAN de Paris (joint par le routeur du bureau) utilise 192.168.1.0/24,
  # la même plage que le LAN maison annoncé par Tailscale (table 52). Sans
  # cette règle, les réponses aux connexions venant de Paris partent dans
  # Tailscale. Les connexions sortantes (source pas encore choisie) ne la
  # matchent pas et gardent Tailscale vers la maison.
  systemd.services.paris-reply-route = {
    description = "Reponses vers 192.168.1.0/24 par le LAN du bureau";
    wantedBy = ["multi-user.target"];
    after = ["network.target"];
    path = [pkgs.iproute2];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      ip rule del priority 5260 2>/dev/null || true
      ip rule add from 192.168.2.0/24 to 192.168.1.0/24 lookup main priority 5260
    '';
    preStop = "ip rule del priority 5260 || true";
  };

  # Écrans du bureau : deux 24" 1080p côte à côte (cf. modules/display.nix)
  my.display.outputs = {
    # Samsung S24F350 (série H4ZK910475), à gauche
    "DP-3" = {
      mode = "1920x1080@60";
      position = {
        x = 0;
        y = 0;
      };
      focusAtStartup = true;
    };
    # Philips 247ELH (série AU51202005588), à droite
    "HDMI-A-3" = {
      mode = "1920x1080@60";
      position = {
        x = 1920;
        y = 0;
      };
    };
  };

  system.stateVersion = "26.05";
}
