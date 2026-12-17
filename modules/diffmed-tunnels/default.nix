# Tunnels SSH automatiques vers les sites clients Diffmed (PC work uniquement).
# Remplace "sudo ifconfig lo:0 <IP> + ssh -NgL ..." : toute connexion TCP vers une
# IP LAN déclarée par "# IP:" dans ~/.ssh/config est redirigée (nftables, table
# "diffmed") vers diffmed-proxy, qui la fait passer par "ssh -W" sur la bonne
# machine (connexion maître partagée 15 min). Ex. : ouvrir http://10.5.17.234:3000.
# Table IP -> host : diffmed-map [filtre]. VNC : vnc <borne|player|IP> [port].
# Logs : journalctl -u diffmed-proxy -f
# Même script pour les collègues sous Ubuntu : ubuntu/install.sh (+ README.md).
{pkgs, ...}: let
  port = "47200";
  script = pkgs.writeScript "diffmed-proxy" ''
    #!${pkgs.python3}/bin/python3
    ${builtins.readFile ./diffmed-proxy.py}
  '';
  # Viewer TigerVNC dédié à "vnc" : sans la question "empreinte de la clé serveur"
  # (VNC_TRUST_SERVER_KEY) ; le vncviewer habituel reste inchangé.
  vncviewer = pkgs.tigervnc.overrideAttrs (o: {
    patches = (o.patches or []) ++ [./tigervnc-trust-server-key.patch];
  });
  env = {
    DIFFMED_SSH_CONFIG = "/home/clem/.ssh/config";
    DIFFMED_PORT = port;
  };
in {
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "diffmed-map" ''
      export PATH=${pkgs.iproute2}/bin:${pkgs.iputils}/bin:$PATH
      exec ${script} map "$@"
    '')
    # vnc <borne|player|dfa|IP> [port] : VNC sans tunnel manuel (complétion fish sur les hosts)
    (pkgs.runCommand "diffmed-vnc" {} ''
      mkdir -p $out/bin $out/share/fish/vendor_completions.d
      cat > $out/bin/vnc <<EOF
      #!${pkgs.bash}/bin/bash
      export PATH=${vncviewer}/bin:${pkgs.libnotify}/bin:${pkgs.iproute2}/bin:${pkgs.iputils}/bin:\$PATH
      export VNC_TRUST_SERVER_KEY=1
      export DIFFMED_VNC_SELF=$out/bin/vnc
      export DIFFMED_VNC_WORKSPACE=4
      export DIFFMED_VNC_MONITOR=HDMI-A-3
      exec ${script} vnc "\$@"
      EOF
      chmod +x $out/bin/vnc
      echo 'complete -c vnc -f -n "__fish_is_first_arg" -a "(__fish_print_hostnames)"' \
        > $out/share/fish/vendor_completions.d/vnc.fish
    '')
  ];

  # Proxy (utilisateur clem : clés et known_hosts de ~/.ssh)
  systemd.services.diffmed-proxy = {
    description = "Proxy des tunnels SSH clients Diffmed";
    wantedBy = ["multi-user.target"];
    after = ["network-online.target"];
    wants = ["network-online.target"];
    path = [pkgs.openssh pkgs.iproute2];
    environment = env // {HOME = "/home/clem";};
    serviceConfig = {
      User = "clem";
      ExecStart = "${script} serve";
      RuntimeDirectory = "diffmed-proxy";
      Environment = "DIFFMED_CTRL_DIR=/run/diffmed-proxy";
      Restart = "always";
      RestartSec = 2;
    };
  };

  # Redirection nftables, rechargée au boot, quand ~/.ssh/config change, et toutes les 10 min
  # (les sous-réseaux locaux, exclus, peuvent changer).
  systemd.services.diffmed-nft = {
    description = "Redirection nftables vers le proxy Diffmed";
    wantedBy = ["multi-user.target"];
    after = ["network-online.target"];
    wants = ["network-online.target"];
    path = [pkgs.nftables pkgs.iproute2 pkgs.openssh pkgs.iputils pkgs.util-linux];
    environment = env // {DIFFMED_USER = "clem";};
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${script} apply-nft";
    };
  };
  systemd.paths.diffmed-nft = {
    wantedBy = ["paths.target"];
    pathConfig.PathChanged = "/home/clem/.ssh/config";
  };
  systemd.timers.diffmed-nft = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "10min";
    };
  };
}
