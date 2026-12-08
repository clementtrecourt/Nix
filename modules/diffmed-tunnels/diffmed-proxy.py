#!/usr/bin/env python3
"""Tunnels SSH automatiques vers les sites clients Diffmed.

Toute connexion TCP sortante vers une IP LAN déclarée dans ~/.ssh/config
(commentaire "# IP: x.x.x.x" juste au-dessus d'un "host") est redirigée par
nftables vers ce proxy, qui l'ouvre à travers SSH sur la machine concernée
(ssh -W, connexion maître partagée). Rien à lancer : ouvrir
http://10.5.17.234:8080 suffit, websockets compris.

  map [filtre]  affiche la table IP -> host
  targets       table IP -> host en JSON (utilisé par apply-nft)
  apply-nft     (root) charge la table nftables "diffmed"
  serve         (utilisateur) proxy sur 127.0.0.1:PORT
  vnc <host|nom|IP> [port]  VNC d'une borne/player/DFA (5900 par défaut)

Variables : DIFFMED_SSH_CONFIG (défaut ~/.ssh/config), DIFFMED_PORT (47200),
DIFFMED_USER (apply-nft : calcule la table en tant que cet utilisateur),
DIFFMED_CGROUP (cgroup du service proxy, jamais redirigé), DIFFMED_CTRL_DIR.
"""
import glob, ipaddress, json, os, re, shutil, socket, struct, subprocess, sys, threading, time
from concurrent.futures import ThreadPoolExecutor

CONFIG = os.environ.get("DIFFMED_SSH_CONFIG") or os.path.expanduser("~/.ssh/config")
PORT = int(os.environ.get("DIFFMED_PORT", "47200"))
CTRL = os.environ.get("DIFFMED_CTRL_DIR") or os.path.join(
    os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "diffmed-proxy")
CGROUP = os.environ.get("DIFFMED_CGROUP", "system.slice/diffmed-proxy.service")
SO_ORIGINAL_DST = 80


def log(*a):
    print(*a, file=sys.stderr, flush=True)


def parse(path=CONFIG, seen=None):
    """Entrées "host" avec leur "# IP:" (suit les Include, comme ssh)."""
    seen = seen if seen is not None else set()
    path = os.path.realpath(path)
    if path in seen or not os.path.isfile(path):
        return []
    seen.add(path)
    entries, ip, cur = [], None, None
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"\s*#\s*IP:\s*(\S+)", line)
        if m:
            ip = m.group(1)
            continue
        m = re.match(r"\s*include\s+(.+)", line, re.I)
        if m:
            for pat in m.group(1).split():
                pat = os.path.expanduser(pat)
                if not os.path.isabs(pat):
                    pat = os.path.join(os.path.expanduser("~/.ssh"), pat)
                for f in sorted(glob.glob(pat)):
                    entries += parse(f, seen)
            continue
        m = re.match(r"\s*host\s+(.+)", line, re.I)
        if m:
            cur = {"names": m.group(1).split("#")[0].split(), "ip": ip}
            entries.append(cur)
            ip = None
    return entries


def local_nets():
    nets = [ipaddress.ip_network("100.64.0.0/10")]  # Tailscale / CGNAT
    try:
        out = subprocess.run(["ip", "-4", "route", "show", "table", "main"],
                             capture_output=True, text=True).stdout
        for line in out.splitlines():
            dst = line.split()[0]
            if dst != "default" and "/" in dst and " via " not in line:
                nets.append(ipaddress.ip_network(dst, strict=False))
    except FileNotFoundError:
        pass
    return nets


def effective(name):
    """Config ssh effective d'un host (ssh -G) : hostname et proxy éventuel."""
    try:
        out = subprocess.run(["ssh", "-F", CONFIG, "-G", name], capture_output=True,
                             text=True, timeout=10, stdin=subprocess.DEVNULL).stdout
    except (OSError, subprocess.TimeoutExpired):
        return None, True
    opts = dict(l.split(" ", 1) for l in out.splitlines() if " " in l)
    proxied = opts.get("proxyjump", "none") != "none" or opts.get("proxycommand", "none") != "none"
    return opts.get("hostname"), proxied


def resolve(name):
    try:
        return {ai[4][0] for ai in socket.getaddrinfo(name, None, socket.AF_INET)}
    except OSError:
        return set()


def answers_locally(ip):
    try:
        return subprocess.run(["ping", "-c1", "-W1", ip], capture_output=True, timeout=5).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def build_map(check_local=True):
    """IP LAN ("# IP:") -> host. Toutes les plages sont acceptées (certains sites
    ont des LAN en 192.1.x, 131.100.x...), sauf les adresses que le PC joint en
    direct (passerelles/proxies : HostName sans ProxyJump/ProxyCommand), pour ne
    jamais détourner la connexion SSH elle-même."""
    entries = [e for e in parse() if e["names"] and not any(c in e["names"][0] for c in "*?!")]
    with ThreadPoolExecutor(32) as ex:
        eff = list(ex.map(lambda e: effective(e["names"][0]), entries))
        direct_names = {h for h, proxied in eff if h and not proxied}
        direct = set(direct_names)
        for ips in ex.map(resolve, direct_names):
            direct |= ips
    by_ip, skipped = {}, {}
    for e in entries:
        if not e["ip"]:
            continue
        try:
            a = ipaddress.ip_address(e["ip"])
        except ValueError:
            continue
        if (a.version != 4 or a.is_loopback or a.is_multicast or a.is_link_local
                or a.is_unspecified or e["ip"] in direct):
            continue
        by_ip.setdefault(e["ip"], []).append(e["names"])
    if check_local:
        # IP qui tombent dans un réseau du PC (LAN du bureau, bridges docker) :
        # gardées sauf si une machine y répond réellement en local.
        nets = local_nets()
        overlap = [ip for ip in by_ip if any(ipaddress.ip_address(ip) in n for n in nets)]
        with ThreadPoolExecutor(32) as ex:
            for ip, alive in zip(overlap, ex.map(answers_locally, overlap)):
                if alive:
                    skipped[ip] = ["répond sur le réseau local"]
                    del by_ip[ip]
    result = {}
    stale = re.compile(r"old|deprec|secours|preprod|root|ipsec|autossh")
    for ip, cands in by_ip.items():
        if len(cands) > 1:
            # Même site (même premier mot) : la machine "courante". Sites différents :
            # la DFA si elle est seule, sinon impossible de choisir -> ignorée.
            if len({c[0].split("-")[0] for c in cands}) > 1:
                dfa = [c for c in cands if c[0].endswith("-dfa")]
                if len(dfa) != 1:
                    skipped[ip] = [c[0] for c in cands]
                    continue
                cands = dfa
            cands = sorted(cands, key=lambda c: (bool(stale.search(c[0])),
                                                 not c[0].endswith("-dfa"), len(c[0]), c[0]))
        result[ip] = cands[0][0]
    return result, skipped


def nft_rules(m):
    elems = ", ".join(sorted(m, key=lambda s: tuple(map(int, s.split("."))))) or "127.255.255.254"
    guard = ""
    if os.path.isdir(os.path.join("/sys/fs/cgroup", CGROUP)):
        level = len(CGROUP.strip("/").split("/"))
        guard = f'socket cgroupv2 level {level} "{CGROUP.strip("/")}" return\n    '
    return f"""table ip diffmed
delete table ip diffmed
table ip diffmed {{
  set targets {{ type ipv4_addr; elements = {{ {elems} }} }}
  chain output {{
    type nat hook output priority -100; policy accept;
    {guard}ip daddr @targets meta l4proto tcp redirect to :{PORT}
  }}
}}
"""


def apply_nft():
    user = os.environ.get("DIFFMED_USER")
    if user and os.geteuid() == 0:
        # Calcul en tant que l'utilisateur : ses Include (~), sa résolution ssh.
        out = subprocess.run(["runuser", "-u", user, "--", sys.executable, os.path.abspath(__file__),
                              "targets"], capture_output=True, text=True, check=True,
                             stdin=subprocess.DEVNULL).stdout
        d = json.loads(out)
        m, skipped = d["map"], d["ambigues"]
    else:
        m, skipped = build_map()
    subprocess.run(["nft", "-f", "-"], input=nft_rules(m), text=True, check=True)
    log(f"nftables: {len(m)} IP clientes redirigées vers :{PORT}, {len(skipped)} ignorées")
    for ip, names in skipped.items():
        log(f"  ignorée {ip}: {' '.join(names)}")


class MapCache:
    def __init__(self):
        self.key, self.map, self.lock = None, {}, threading.Lock()

    def get(self):
        with self.lock:
            files = [CONFIG] + sorted(glob.glob(os.path.expanduser("~/.ssh/config*")))
            key = tuple(os.stat(f).st_mtime for f in files if os.path.exists(f))
            if key != self.key:
                self.map, _ = build_map(check_local=False)
                self.key = key
                log(f"config relue: {len(self.map)} IP")
            return self.map


def site_dfa(ip, host, m):
    """DFA du même site (même /24, nom qui partage le début) pour joindre une IP
    du LAN quand la machine elle-même n'est pas joignable en SSH."""
    if host.endswith("-dfa"):
        return None
    net = ipaddress.ip_network(ip + "/24", strict=False)
    best, score = None, 0
    for dip, dh in m.items():
        if not dh.endswith("-dfa") or ipaddress.ip_address(dip) not in net:
            continue
        common = 0
        for a, b in zip(host.split("-"), dh.split("-")):
            if a != b:
                break
            common += 1
        if common > score:
            best, score = dh, common
    return best


def ssh_cmd(host, target, port):
    return ["ssh", "-F", CONFIG, "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=15",
            "-o", "ControlMaster=auto", "-o", f"ControlPath={CTRL}/%C", "-o", "ControlPersist=15m",
            "-o", "ServerAliveInterval=20", "-o", "ServerAliveCountMax=3",
            "-W", f"{target}:{port}", host]


def handle(cs, cache):
    try:
        raw = cs.getsockopt(socket.SOL_IP, SO_ORIGINAL_DST, 16)
        port, packed = struct.unpack("!2xH4s8x", raw)
        ip = socket.inet_ntoa(packed)
    except OSError as e:
        log("SO_ORIGINAL_DST:", e)
        cs.close()
        return
    host = cache.get().get(ip)
    if not host:
        log(f"{ip}:{port} inconnu dans {CONFIG}")
        cs.close()
        return

    # Données reçues du client, gardées pour rejouer si la 1re cible refuse.
    chunks, cond, state = [], threading.Condition(), {"eof": False}

    def reader():
        try:
            while True:
                d = cs.recv(65536)
                with cond:
                    if not d:
                        state["eof"] = True
                        cond.notify_all()
                        return
                    chunks.append(d)
                    cond.notify_all()
        except OSError:
            with cond:
                state["eof"] = True
                cond.notify_all()

    threading.Thread(target=reader, daemon=True).start()

    # 127.0.0.1 d'abord (comme "ssh -L p:localhost:p"), puis l'IP LAN de la machine,
    # puis via la DFA du site (borne/player sans accès SSH direct).
    attempts = [(host, "127.0.0.1"), (host, ip)]
    dfa = site_dfa(ip, host, cache.get())
    if dfa:
        attempts.append((dfa, ip))
    dead = set()
    for host, target in attempts:
        if host in dead:
            continue
        t0 = time.time()
        p = subprocess.Popen(ssh_cmd(host, target, port), stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        done = threading.Event()

        def writer(p=p, done=done):
            i = 0
            try:
                while True:
                    with cond:
                        while i >= len(chunks) and not state["eof"] and not done.is_set():
                            cond.wait(1)
                        if done.is_set():
                            return
                        batch, i = chunks[i:], len(chunks)
                        eof = state["eof"] and not batch
                    if eof:
                        # Client parti : beaucoup de serveurs (RealVNC...) ignorent le
                        # demi-fermé et gardent la session, qui bloque la suivante.
                        p.stdin.close()
                        try:
                            p.wait(3)
                        except subprocess.TimeoutExpired:
                            p.terminate()
                        return
                    for b in batch:
                        p.stdin.write(b)
                    p.stdin.flush()
            except (OSError, ValueError):
                pass

        threading.Thread(target=writer, daemon=True).start()
        got = 0
        try:
            while True:
                d = p.stdout.read1(65536)
                if not d:
                    break
                got += len(d)
                cs.sendall(d)
        except OSError:
            p.terminate()
        done.set()
        with cond:
            cond.notify_all()
        rc = p.wait()
        err = p.stderr.read().decode(errors="replace").strip()
        if got:
            break
        if rc == 0:
            break
        if "open failed" in err or "forwarding failed" in err.lower():
            log(f"{ip}:{port} via {host} -> {target} refusé, essai suivant")
        else:  # SSH lui-même a échoué (connexion, clé) : inutile de réessayer ce host
            dead.add(host)
            log(f"{ip}:{port} via {host} échec SSH ({rc}, {time.time()-t0:.1f}s): {err[-300:]}")
    try:
        cs.shutdown(socket.SHUT_RDWR)
    except OSError:
        pass
    cs.close()


def serve():
    os.makedirs(CTRL, mode=0o700, exist_ok=True)
    cache = MapCache()
    cache.get()
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", PORT))
    srv.listen(256)
    log(f"proxy Diffmed sur 127.0.0.1:{PORT}")
    while True:
        cs, _ = srv.accept()
        threading.Thread(target=handle, args=(cs, cache), daemon=True).start()


def find_host(q):
    names = [n for e in parse() for n in e["names"] if not any(c in n for c in "*?!")]
    if q in names:
        return q
    hits = sorted({n for n in names if q in n})
    if len(hits) == 1:
        return hits[0]
    if not hits:
        sys.exit(f"Aucun host ne correspond à « {q} » dans {CONFIG}")
    sys.exit(f"« {q} » est ambigu ({len(hits)}) :\n  " + "\n  ".join(hits[:40]))


def viewer_cmd(addr_host, port):
    custom = os.environ.get("DIFFMED_VNC_VIEWER")
    if custom:
        return custom.split() + [f"{addr_host}::{port}"]
    for exe, args in (("vncviewer", [f"{addr_host}::{port}"]),
                      ("remmina", ["-c", f"vnc://{addr_host}:{port}"])):
        if shutil.which(exe):
            return [exe] + args
    sys.exit("Aucun client VNC (vncviewer ou remmina) ; adresse : " + f"{addr_host}:{port}")


def vnc(args):
    """vnc <host|morceau de nom|IP> [port] : ouvre le VNC d'une borne/player/DFA."""
    if not args:
        sys.exit("usage : vnc <host|morceau de nom|IP> [port=5900]")
    port = int(args[1]) if len(args) > 1 else 5900
    # Mot de passe VNC commun aux équipements, hors dépôt (lu par vncviewer via VNC_PASSWORD).
    pwfile = os.environ.get("DIFFMED_VNC_PASSWORD_FILE") or os.path.expanduser("~/.config/diffmed/vnc-password")
    if "VNC_PASSWORD" not in os.environ and os.path.isfile(pwfile):
        os.environ["VNC_PASSWORD"] = open(pwfile).read().strip()
    q = args[0].split("@")[-1]
    m, _ = build_map()
    if re.fullmatch(r"\d+\.\d+\.\d+\.\d+", q):
        ip, host = q, m.get(q)
    else:
        host = find_host(q)
        ip = next((i for i, h in m.items() if h == host), None)
    if ip and ip in m:
        # IP redirigée par nftables : le proxy ouvre le tunnel (repli via la DFA compris).
        print(f"VNC {host} ({ip}:{port}) via les tunnels automatiques", file=sys.stderr)
        c = viewer_cmd(ip, port)
        os.execvp(c[0], c)
    if not host:
        sys.exit(f"{q} n'est pas une IP cliente connue")
    # Pas de "# IP:" pour ce host : tunnel dédié le temps de la session VNC.
    with socket.socket() as t:
        t.bind(("127.0.0.1", 0))
        lport = t.getsockname()[1]
    print(f"VNC {host} :{port} via tunnel ssh -L {lport}", file=sys.stderr)
    tun = subprocess.Popen(["ssh", "-F", CONFIG, "-N", "-o", "ExitOnForwardFailure=yes",
                            "-L", f"127.0.0.1:{lport}:localhost:{port}", host])
    try:
        deadline = time.time() + 20
        while True:
            if tun.poll() is not None:
                sys.exit(f"ssh vers {host} a échoué")
            try:
                socket.create_connection(("127.0.0.1", lport), timeout=0.2).close()
                break
            except OSError:
                if time.time() > deadline:
                    sys.exit(f"ssh vers {host} : pas de réponse en 20 s")
                time.sleep(0.1)
        subprocess.run(viewer_cmd("127.0.0.1", lport))
    finally:
        tun.terminate()


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "map"
    if cmd == "serve":
        serve()
    elif cmd == "apply-nft":
        apply_nft()
    elif cmd == "vnc":
        vnc(sys.argv[2:])
    elif cmd == "targets":
        m, skipped = build_map()
        print(json.dumps({"map": m, "ambigues": skipped}))
    elif cmd == "map":
        m, skipped = build_map()
        if len(sys.argv) > 2:
            q = sys.argv[2]
            print(json.dumps({k: v for k, v in m.items() if q in k or q in v}, indent=1))
        else:
            print(json.dumps({"map": m, "ignorees": skipped}, indent=1))
    else:
        print(__doc__)
        sys.exit(2)
