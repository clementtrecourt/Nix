#!/usr/bin/env python3
"""One JSON line per second about the machine, for as long as the drawer is open."""
import glob
import json
import os
import re
import shutil
import sys
import time


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ""


def cpu():
    v = [int(x) for x in read("/proc/stat").split("\n", 1)[0].split()[1:9]]
    return sum(v), v[3] + v[4]


def net():
    """Bytes in and out of the physical interfaces: tunnels and bridges would count twice."""
    down = up = 0
    for line in read("/proc/net/dev").splitlines()[2:]:
        name, _, rest = line.partition(":")
        if os.path.exists(f"/sys/class/net/{name.strip()}/device"):
            v = rest.split()
            down, up = down + int(v[0]), up + int(v[8])
    return down, up


def sensor(*names):
    for name in names:
        for folder in glob.glob("/sys/class/hwmon/hwmon*"):
            if read(folder + "/name").strip() == name and (t := read(folder + "/temp1_input")):
                return int(t) / 1000
    return None


def work():
    """CPU ticks by program name."""
    out = {}
    for pid in filter(str.isdigit, os.listdir("/proc")):
        name, _, rest = read(f"/proc/{pid}/stat").partition("(")[2].rpartition(")")
        if rest:
            f = rest.split()
            # NixOS wraps programs: ".kitty-wrapped" is kitty.
            # The kernel keeps 15 letters, so the ending may be cut short.
            name = re.sub(r"^\.(.+?)-w(r(a(p(p(ed?)?)?)?)?)?$", r"\1", name)
            out[name] = out.get(name, 0) + int(f[11]) + int(f[12])
    return out


def main():
    # The busiest card: a desktop often has an idle integrated one too.
    cards = glob.glob("/sys/class/drm/card*/device/gpu_busy_percent")
    before, moved, at, was = cpu(), net(), time.monotonic(), work()
    cores = os.cpu_count() or 1
    while True:
        time.sleep(.4)
        now, traffic, t = cpu(), net(), time.monotonic()
        total = max(1, now[0] - before[0])
        mem = {k: int(v.split()[0]) for k, v in (l.split(":") for l in read("/proc/meminfo").splitlines())}
        disk = shutil.disk_usage("/")
        busy = [int(b) for c in cards if (b := read(c).strip()).isdigit()]
        did = work()
        busy_ = sorted(((n - was.get(k, n), k) for k, n in did.items()), reverse=True)[:3]
        print(json.dumps({
            "top": [{"name": k, "share": n / total * cores} for n, k in busy_ if n / total * cores > .01],
            "cpu": 1 - (now[1] - before[1]) / total,
            "mem": 1 - mem["MemAvailable"] / mem["MemTotal"],
            "memUsed": (mem["MemTotal"] - mem["MemAvailable"]) / 2 ** 20,
            "disk": disk.used / (disk.used + disk.free), "diskFree": disk.free / 2 ** 30,
            "gpu": max(busy) / 100 if busy else None,
            "temp": sensor("k10temp", "coretemp", "zenpower"), "gpuTemp": sensor("amdgpu", "nvidia"),
            "down": (traffic[0] - moved[0]) / (t - at), "up": (traffic[1] - moved[1]) / (t - at),
            "uptime": float(read("/proc/uptime").split()[0]),
        }), flush=True)
        before, moved, at, was = now, traffic, t, did
        time.sleep(.6)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
