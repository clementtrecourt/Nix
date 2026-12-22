#!/usr/bin/env python3
"""What the frame keeps: files (by reference), texts and pictures.

add URL|TEXT...     print the entries made
targets             the owner's own devices that can take a file now
send DEVICE PATH..  over Tailscale
inbox               take what other devices send; print each file as it lands"""
import ctypes
import hashlib
import json
import os
import re
import subprocess as sp
import sys
import time
from pathlib import Path
from urllib.parse import unquote, urlparse

folder = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "verre/pocket"
pictures = (".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg")


def entry(path):
    path = Path(path)
    return {"id": "file:" + hashlib.sha1(str(path).encode()).hexdigest()[:12], "path": str(path), "name": path.name,
            "kind": "folder" if path.is_dir() else "picture" if path.suffix.lower() in pictures else "file"}


def add(values):
    out = []
    for value in values:
        url = urlparse(value)
        if url.scheme == "file":
            path = Path(unquote(url.path))
            if path.exists():
                out.append(entry(path))
        elif value.strip():
            folder.mkdir(parents=True, exist_ok=True)
            words = re.sub(r"\W+", "-", value.strip()[:32]).strip("-") or "text"
            path = folder / f"{words}-{int(time.time())}.txt"
            path.write_text(value)
            path.chmod(0o600)
            out.append(entry(path) | {"kind": "link" if url.scheme in ("http", "https") else "text", "name": value.strip()[:60]})
    return out


def targets():
    """Phones and desktops of the same owner. Servers would only swallow the file."""
    status = json.loads(sp.check_output(["tailscale", "status", "--json"], timeout=6))
    me = status["Self"]["UserID"]
    out = []
    for peer in (status.get("Peer") or {}).values():
        name = peer["DNSName"].split(".")[0]
        phone = peer.get("OS") in ("iOS", "android")
        if peer["UserID"] == me and (phone or (peer.get("Online") and name in ("home", "work"))):
            out.append({"name": name, "phone": phone})
    return sorted(out, key=lambda t: not t["phone"])


def inbox():
    where = Path.home() / "Downloads"
    where.mkdir(exist_ok=True)
    job = sp.Popen(["tailscale", "file", "get", "--loop", "--verbose", "--conflict=rename", str(where)], stdout=sp.PIPE, stderr=sp.STDOUT, text=True,
                   preexec_fn=lambda: ctypes.CDLL(None).prctl(1, 15))
    for line in job.stdout:
        found = re.search(r"wrote .* as (.+?)(?: \(\d+ bytes\))?$", line.strip())
        if found and Path(found[1].strip("\"'")).exists():
            print(json.dumps(entry(found[1].strip("\"'"))), flush=True)
    return job.wait()


if __name__ == "__main__":
    if sys.argv[1:2] in ([], ["watch"], ["inbox"], ["sleepwatch"]):
        # PDEATHSIG: a helper must not outlive the shell that started it.
        ctypes.CDLL(None).prctl(1, 15)
    try:
        what, *rest = sys.argv[1:]
        if what == "add":
            print(json.dumps(add(rest)))
        elif what == "targets":
            print(json.dumps(targets()))
        elif what == "send":
            sp.run(["tailscale", "file", "cp", *rest[1:], rest[0] + ":"], check=True, timeout=600)
        elif what == "inbox":
            sys.exit(inbox())
    except KeyboardInterrupt:
        sys.exit(0)
    except (OSError, ValueError, sp.SubprocessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
