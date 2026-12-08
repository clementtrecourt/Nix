#!/usr/bin/env bash
# Installe les tunnels SSH automatiques Diffmed sur Ubuntu (22.04+).
#   ./install.sh              installe / met à jour (demande sudo)
#   ./install.sh --uninstall  retire tout
# Options (variables) : DIFFMED_SSH_CONFIG (défaut ~/.ssh/config), DIFFMED_PORT (47200)
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  exec sudo DIFFMED_SSH_CONFIG="${DIFFMED_SSH_CONFIG:-}" DIFFMED_PORT="${DIFFMED_PORT:-}" bash "$0" "$@"
fi
U="${SUDO_USER:-}"
if [ -z "$U" ] || [ "$U" = root ]; then
  echo "Lance ./install.sh depuis ton compte (pas en root) : il demandera sudo." >&2
  exit 1
fi
UUID_="$(id -u "$U")"
HOME_="$(getent passwd "$U" | cut -d: -f6)"
LIB=/usr/local/lib/diffmed-tunnels
user_ctl() { systemctl --user -M "$U@" "$@"; }

if [ "${1:-}" = "--uninstall" ]; then
  user_ctl disable --now diffmed-proxy.service 2>/dev/null || true
  systemctl disable --now diffmed-nft.path diffmed-nft.timer 2>/dev/null || true
  nft delete table ip diffmed 2>/dev/null || true
  rm -f /etc/systemd/system/diffmed-nft.{service,path,timer} /etc/systemd/user/diffmed-proxy.service \
        /etc/default/diffmed-tunnels /usr/local/bin/diffmed-map
  rm -rf "$LIB"
  systemctl daemon-reload
  echo "Tunnels Diffmed désinstallés."
  exit 0
fi

CONF="${DIFFMED_SSH_CONFIG:-$HOME_/.ssh/config}"
PORT="${DIFFMED_PORT:-47200}"
[ -f "$CONF" ] || { echo "Config SSH introuvable : $CONF" >&2; exit 1; }

missing=()
command -v nft >/dev/null || missing+=(nftables)
command -v ping >/dev/null || missing+=(iputils-ping)
command -v python3 >/dev/null || missing+=(python3)
command -v ssh >/dev/null || missing+=(openssh-client)
if [ ${#missing[@]} -gt 0 ]; then apt-get update -qq && apt-get install -y "${missing[@]}"; fi

install -Dm755 "$(dirname "$(readlink -f "$0")")/diffmed-proxy.py" "$LIB/diffmed-proxy.py"

cat > /etc/default/diffmed-tunnels <<CONF
DIFFMED_SSH_CONFIG=$CONF
DIFFMED_PORT=$PORT
DIFFMED_USER=$U
DIFFMED_CGROUP=user.slice/user-$UUID_.slice/user@$UUID_.service/app.slice/diffmed-proxy.service
CONF

# Proxy : service systemd *utilisateur* (accès à l'agent SSH de la session, clés à passphrase OK)
cat > /etc/systemd/user/diffmed-proxy.service <<UNIT
[Unit]
Description=Proxy des tunnels SSH clients Diffmed

[Service]
EnvironmentFile=/etc/default/diffmed-tunnels
Environment=DIFFMED_CTRL_DIR=%t/diffmed-proxy
ExecStart=/usr/bin/python3 $LIB/diffmed-proxy.py serve
Restart=always
RestartSec=2

[Install]
WantedBy=default.target
UNIT

# Redirection nftables (root) : au boot, quand la config SSH change, toutes les 10 min
cat > /etc/systemd/system/diffmed-nft.service <<UNIT
[Unit]
Description=Redirection nftables vers le proxy Diffmed
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
EnvironmentFile=/etc/default/diffmed-tunnels
ExecStart=/usr/bin/python3 $LIB/diffmed-proxy.py apply-nft
UNIT
cat > /etc/systemd/system/diffmed-nft.path <<UNIT
[Path]
PathChanged=$CONF

[Install]
WantedBy=paths.target
UNIT
cat > /etc/systemd/system/diffmed-nft.timer <<UNIT
[Timer]
OnBootSec=1min
OnUnitActiveSec=10min

[Install]
WantedBy=timers.target
UNIT

cat > /usr/local/bin/diffmed-map <<'BIN'
#!/bin/sh
exec /usr/bin/python3 /usr/local/lib/diffmed-tunnels/diffmed-proxy.py map "$@"
BIN
chmod 755 /usr/local/bin/diffmed-map

systemctl daemon-reload
user_ctl daemon-reload
user_ctl enable diffmed-proxy.service
user_ctl restart diffmed-proxy.service
systemctl enable --now diffmed-nft.path diffmed-nft.timer
sleep 1
systemctl start diffmed-nft.service
journalctl -u diffmed-nft -n 1 --no-pager -o cat
echo "OK. Ouvre directement http://<IP du site>:<port> (ex. http://10.5.17.234:8080)."
echo "Table : diffmed-map [filtre]   Logs : journalctl --user -u diffmed-proxy -f"
