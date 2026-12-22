#!/usr/bin/env python3
"""Where every window was, through the day.

watch            note the desktop each time it settles into something new
day              today's notes, as JSON
back TIMESTAMP   put open windows back where they were; print the ones that are gone

Titles and places only, never a picture. Kept seven days, readable by the owner only."""
import ctypes
import json
import os
import re
import socket
import subprocess as sp
import sys
import time
from pathlib import Path

folder = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "verre/history"


def clients():
    return json.loads(sp.check_output(["hyprctl", "clients", "-j"], timeout=5) or b"[]")


def workdir(pid):
    """Folder of the shell inside a terminal."""
    try:
        child = Path(f"/proc/{pid}/task/{pid}/children").read_text().split()
        return os.readlink(f"/proc/{child[0]}/cwd") if child else ""
    except (OSError, IndexError):
        return ""


def note():
    out = []
    for c in clients():
        if c["mapped"] and c["class"]:
            w = {"a": c["address"], "c": c["class"], "t": c["title"][:120], "w": c["workspace"]["id"], "n": c["workspace"]["name"],
                 "p": c["at"], "s": c["size"], "f": c["floating"]}
            if c["class"] in ("kitty", "foot", "Alacritty", "org.wezfurlong.wezterm"):
                w["d"] = workdir(c["pid"])
            out.append(w)
    return sorted(out, key=lambda w: w["a"])


def shape(windows):
    """What counts as a change: a title that ticks does not."""
    return [(w["a"], w["n"], w["p"], w["s"]) for w in windows]


def watch():
    os.umask(0o077)
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob("*.jsonl"):
        if time.time() - old.stat().st_mtime > 7 * 86400:
            old.unlink()
    path = f"{os.environ['XDG_RUNTIME_DIR']}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.socket2.sock"
    events = socket.socket(socket.AF_UNIX)
    events.connect(path)
    last, due = None, time.monotonic()
    while True:
        events.settimeout(max(.05, due - time.monotonic()) if due else 60)
        try:
            data = events.recv(65536)
            if not data:
                return
            if re.search(rb"^(openwindow|closewindow|movewindow|changefloatingmode|fullscreen|workspace)", data, re.M):
                due = time.monotonic() + 4      # wait for the desktop to settle
        except socket.timeout:
            pass
        if due and time.monotonic() >= due:
            due = None
            try:
                now = note()
            except (sp.SubprocessError, ValueError):
                continue
            if now and shape(now) != last:
                last = shape(now)
                with open(folder / time.strftime("%Y-%m-%d.jsonl"), "a") as f:
                    f.write(json.dumps({"at": int(time.time()), "windows": now}, ensure_ascii=False) + "\n")


def day():
    try:
        lines = (folder / time.strftime("%Y-%m-%d.jsonl")).read_text().splitlines()
    except OSError:
        return []
    return [json.loads(l) for l in lines[-600:]]


def back(at):
    return restore(next(n for n in day() if n["at"] == at))


def restore(then):
    here = {c["address"]: c for c in clients()}
    gone, order = [], []
    for w in then["windows"]:
        c = here.get(w["a"])
        if not c or c["class"] != w["c"]:
            gone.append(w)
            continue
        window = f'window = "address:{w["a"]}"'
        if c["workspace"]["name"] != w["n"]:
            place = w["w"] if w["w"] > 0 else json.dumps(w["n"])
            order.append(f"hl.dispatch(hl.dsp.window.move({{ {window}, workspace = {place}, follow = false }}))")
        if c["floating"] != w["f"]:
            order.append(f'hl.dispatch(hl.dsp.window.float({{ {window}, action = "{"enable" if w["f"] else "disable"}" }}))')
        if w["f"]:
            order.append(f'hl.dispatch(hl.dsp.window.resize({{ {window}, x = {w["s"][0]}, y = {w["s"][1]} }}))')
            order.append(f'hl.dispatch(hl.dsp.window.move({{ {window}, x = {w["p"][0]}, y = {w["p"][1]} }}))')
    if order:
        sp.run(["hyprctl", "eval", "; ".join(order)], stdout=sp.DEVNULL, timeout=5)
    # One launch per app and workspace: a browser brings its own windows back.
    seen, launch = set(), []
    for w in gone:
        key = (w["c"], w["n"], w.get("d"))
        if key not in seen:
            seen.add(key)
            launch.append(w)
    return {"moved": len(then["windows"]) - len(gone), "launch": launch}


if __name__ == "__main__":
    if sys.argv[1:2] in ([], ["watch"], ["inbox"], ["sleepwatch"]):
        # PDEATHSIG: a helper must not outlive the shell that started it.
        ctypes.CDLL(None).prctl(1, 15)
    try:
        if sys.argv[1] == "watch":
            watch()
        elif sys.argv[1] == "day":
            print(json.dumps(day()))
        elif sys.argv[1] == "back":
            print(json.dumps(back(int(sys.argv[2]))))
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
