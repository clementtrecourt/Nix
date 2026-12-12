#!/usr/bin/env python3
"""Shell actions. Clipboard text and file names are data, never commands."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess as sp
import sys
import tempfile
import time

home = Path.home()
cache = Path(os.environ.get("XDG_CACHE_HOME", home / ".cache")) / "verre"
os.umask(0o077)
# One unit per Wayland display: a second session must not stop this one's recording.
unit = "verre-record-" + re.sub(r"[^a-zA-Z0-9_-]", "-", os.environ.get("WAYLAND_DISPLAY", "x"))
user = ["systemctl", "--user"]
pictures = (".jpg", ".jpeg", ".png", ".webp")


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(data)
    os.replace(f.name, path)


def resized(paths, folder, size, crop, quality, make=True):
    """Decode each picture once and keep a JPEG of the given size (cache key: path, mtime, size)."""
    folder.mkdir(parents=True, exist_ok=True)
    out = {}
    for p in paths:
        st = p.stat()
        key = hashlib.sha1(f"{p}:{st.st_mtime_ns}:{st.st_size}".encode()).hexdigest()[:20]
        out[p] = folder / (key + ".jpg")
        if make and not out[p].exists():
            sp.run(["vipsthumbnail", str(p), "--size", size, "--smartcrop", crop,
                    "-o", str(out[p]) + f"[Q={quality},strip]"], capture_output=True)
    return out


def wallpapers():
    folder = home / "Pictures/Wallpapers"
    return sorted((p for p in folder.iterdir() if p.is_file() and p.suffix.lower() in pictures),
                  key=lambda p: p.name.casefold())


def walls(size):
    files = wallpapers()
    small = resized(files, cache / "walls", "400x225", "attention", 82)
    # Screen-sized copies make the live preview decode in a few ms instead of up to 0.4 s for
    # a 19 MB PNG. Missing ones are made in the background so the picker opens at once.
    screen = resized(files, cache / ("screen-" + size), size, "centre", 88, make=False)
    if any(not screen[p].exists() for p in files):
        sp.Popen([sys.executable, __file__, "screens", size], start_new_session=True,
                 stdin=sp.DEVNULL, stdout=sp.DEVNULL, stderr=sp.DEVNULL)
    return [{"name": p.stem, "path": str(p),
             "thumb": str(small[p]) if small[p].exists() else str(p),
             "screen": str(screen[p]) if screen[p].exists() else str(p)} for p in files]


def screens(size):
    with open(cache / "screens.lock", "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        resized(wallpapers(), cache / ("screen-" + size), size, "centre", 88)


def clips():
    items = []
    for line in sp.check_output(["cliphist", "list"]).splitlines()[:200]:
        key, sep, text = line.partition(b"\t")
        if not (sep and key.isdigit()):
            continue
        text = text.decode(errors="replace")
        item = {"id": key.decode(), "text": text, "image": ""}
        if text.startswith("[[ binary data") and re.search(r"\b(png|jpe?g|webp|bmp)\b", text):
            image = cache / "clips" / (item["id"] + ".png")
            if not image.exists():
                data = sp.run(["cliphist", "decode"], input=line + b"\n", capture_output=True).stdout
                if data:
                    save(image, data)
            item["image"] = str(image) if image.exists() else ""
        items.append(item)
    return items


def entry(key):
    return (str(int(key)) + "\t\n").encode()


def capture(kind, output):
    video = kind == "record"
    folder = home / ("Videos" if video else "Pictures") / "Verre"
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / (time.strftime("%Y-%m-%d_%H-%M-%S") + (".mp4" if video else ".png"))
    # Let the drawer finish closing so it is not in the picture.
    time.sleep(.32)
    if video:
        sp.run(["systemd-run", "--user", "--collect", "--quiet", "--wait", "--unit=" + unit,
                "--property=KillSignal=SIGINT", "--property=UMask=0077",
                "--setenv=WAYLAND_DISPLAY=" + os.environ["WAYLAND_DISPLAY"],
                "--setenv=XDG_RUNTIME_DIR=" + os.environ["XDG_RUNTIME_DIR"],
                # -D: a still desktop sends no new frame, so without it the stop would hang.
                shutil.which("wf-recorder"), "--no-dmabuf", "-D", "-r", "30", "-o", output,
                "-c", "libx264", "-p", "preset=veryfast", "-f", str(path)], check=True)
    else:
        if kind == "window":
            win = json.loads(sp.check_output(["hyprctl", "activewindow", "-j"]) or b"{}")
            if not win.get("size"):
                raise ValueError("Aucune fenêtre active")
            (x, y), (w, h) = win["at"], win["size"]
            selector = ["-g", f"{x},{y} {w}x{h}"]
        else:
            selector = ["-o", output]
        # PNG level 1: the default level took 2.4 s for three screens, level 0 is 10x larger.
        data = sp.check_output(["grim", "-l", "1", *selector, "-"])
        save(path, data)
        sp.run(["wl-copy", "--type", "image/png"], input=data, check=True)
    if not path.stat().st_size:
        raise ValueError("Capture vide")
    print(path)


def copyfile(png, keep):
    """Put a screenshot from the overlay on the clipboard; with keep, also file it."""
    png = Path(png)
    try:
        sp.run(["wl-copy", "--type", "image/png"], input=png.read_bytes(), check=True)
        if keep:
            folder = home / "Pictures" / "Verre"
            folder.mkdir(parents=True, exist_ok=True)
            os.replace(png, folder / (time.strftime("%Y-%m-%d_%H-%M-%S") + ".png"))
    finally:
        png.unlink(missing_ok=True)


def sleepwatch():
    """Print "sleep" each time logind announces a suspend, so the shell locks first."""
    while True:
        out = sp.run(["busctl", "--system", "wait", "/org/freedesktop/login1",
                      "org.freedesktop.login1.Manager", "PrepareForSleep"], capture_output=True, text=True)
        if out.returncode:
            time.sleep(5)
        elif "true" in out.stdout:
            print("sleep", flush=True)


def main(cmd, *args):
    if cmd == "walls":
        print(json.dumps(walls(re.fullmatch(r"\d+x\d+", args[0])[0])))
    elif cmd == "screens":
        screens(re.fullmatch(r"\d+x\d+", args[0])[0])
    elif cmd == "clips":
        print(json.dumps(clips()))
    elif cmd == "copy":
        data = sp.check_output(["cliphist", "decode"], input=entry(args[0]))
        if not data:
            raise ValueError("Copie expirée")
        sp.run(["wl-copy"], input=data, check=True)
    elif cmd == "forget":
        sp.run(["cliphist", "delete"], input=entry(args[0]), check=True)
    elif cmd == "sleepwatch":
        sleepwatch()
    elif cmd in ("copyfile", "keepfile"):
        copyfile(args[0], cmd == "keepfile")
    elif cmd in ("screen", "window", "record"):
        capture(cmd, args[0])
    elif cmd == "stop":
        sp.run([*user, "stop", unit], check=True)
    elif cmd in ("reboot", "poweroff", "suspend"):
        sp.run(["systemctl", cmd], check=True)
    else:
        raise ValueError(cmd)


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError, IndexError, TypeError, sp.CalledProcessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
