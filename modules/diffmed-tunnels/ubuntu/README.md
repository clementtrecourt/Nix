# Tunnels SSH automatiques vers les sites clients (Ubuntu)

Plus besoin de `sudo ifconfig lo:0 <IP>` + `ssh -NgL 52000:localhost:52000 -L 8080:... <host>`.
Une fois installé, on ouvre directement l'IP du site dans le navigateur :

    http://10.5.17.234:8080      (websocket 52000 compris)

Toutes les machines qui ont un commentaire `# IP: x.x.x.x` au-dessus de leur `host` dans
la config SSH partagée (dépôt sshconfig) sont joignables, sur tous les ports.

## Installation

    tar xzf diffmed-tunnels-ubuntu.tar.gz && cd diffmed-tunnels-ubuntu
    ./install.sh            # depuis ton compte, dans ta session ; demande sudo

Prérequis : Ubuntu 22.04 ou plus, la config partagée dans `~/.ssh/config` (ou incluse
par un `Include`), et un accès SSH sans mot de passe aux sites (clé ; une clé à
passphrase marche si elle est chargée dans l'agent de la session, `ssh-add`).
Config ailleurs : `DIFFMED_SSH_CONFIG=/chemin/config ./install.sh`.

Désinstaller : `./install.sh --uninstall`. Mettre à jour : relancer `./install.sh`.

## Utilisation

- `diffmed-map curial` : vers quel host part une IP (ou l'inverse).
- `diffmed-map` : table complète + IP ignorées.
- Logs du proxy : `journalctl --user -u diffmed-proxy -f`
- Logs de la redirection : `journalctl -u diffmed-nft`

Si tu avais encore un alias `lo:0` (ex. `10.5.17.234/8`), retire-le
(`sudo ip addr del 10.5.17.234/8 dev lo`) ou redémarre : en /8 il capture tout 10.0.0.0/8.

## Comment ça marche

1. `diffmed-nft` (root) lit la config SSH, en déduit la liste des IP LAN clientes et
   charge une table nftables `ip diffmed` : tout TCP sortant vers ces IP est redirigé
   vers `127.0.0.1:47200`. Rechargé quand la config change et toutes les 10 min.
2. `diffmed-proxy` (service systemd utilisateur) accepte la connexion, retrouve l'IP:port
   d'origine (`SO_ORIGINAL_DST`), trouve le host SSH correspondant et fait
   `ssh -W 127.0.0.1:<port> <host>` (puis `<IP>:<port>` si refusé). Une connexion SSH
   maître par site est gardée 15 min : la 1re requête prend ~0,6 s, les suivantes ~0,1 s.
   Les `ProxyJump` / `ProxyCommand` de la config sont respectés.

Règles de sélection des IP :
- toutes les plages (certains sites ont des LAN en 192.1.x, 131.100.x, 172.15.x) ;
- sauf les adresses jointes en direct pour SSH (proxies londres, athenes, stockholm...) ;
- une IP qui tombe dans un réseau local du PC (LAN du bureau, docker) est gardée tant
  qu'aucune machine n'y répond localement ;
- IP en double : même site -> la machine courante (pas `old`, `secours`...) ; sites
  différents -> la DFA si elle est seule, sinon ignorée (à corriger dans sshconfig).
