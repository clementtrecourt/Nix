#!/usr/bin/env python3
"""Shell actions. Clipboard text and file names are data, never commands."""
import ctypes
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
from concurrent.futures import ThreadPoolExecutor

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
            # Written aside, then moved: another run, or the lock, may look for it meanwhile.
            part = out[p].with_name(f"{out[p].stem}.{os.getpid()}.jpg")
            sp.run(["vipsthumbnail", str(p), "--size", size, "--smartcrop", crop,
                    "-o", str(part) + f"[Q={quality},strip]"], capture_output=True)
            if part.exists():
                os.replace(part, out[p])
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


def libraries():
    """Steam library folders, flatpak included."""
    seen = []
    for base in (".local/share/Steam", ".steam/steam", ".var/app/com.valvesoftware.Steam/.local/share/Steam"):
        root = home / base
        found = [root]
        try:
            found += map(Path, re.findall(r'"path"\s+"([^"]+)"', (root / "steamapps/libraryfolders.vdf").read_text()))
        except OSError:
            pass
        for path in found:
            path = path.resolve()
            if (path / "steamapps").is_dir() and path not in seen:
                seen.append(path)
    return seen


def frame(video, target, size):
    """First frame of a video, cropped to size: the still under it is the same picture."""
    with tempfile.TemporaryDirectory(dir=target.parent) as folder:
        # No filter and no JPEG from mpv: both came out twice as dark as the film on screen.
        sp.run(["mpv", "--no-config", "--really-quiet", "--ao=null", "--frames=1", "--vo=image", "--vo-image-format=png",
                "--vo-image-png-compression=1", "--vo-image-outdir=" + folder, "--", str(video)],
               stdin=sp.DEVNULL, capture_output=True, timeout=20)
        shots = sorted(Path(folder).iterdir())
        if shots:
            out = Path(folder) / "still.jpg"
            sp.run(["vipsthumbnail", str(shots[0]), "--size", size, "--smartcrop", "centre", "-o", str(out) + "[Q=90,strip]"],
                   capture_output=True, check=True)
            os.replace(out, target)


def moving(size):
    """Moving wallpapers: videos in ~/Pictures/Wallpapers, then everything Wallpaper Engine has.

    Prints JSON: items carry the still that stands in for them, so picking one recolours the
    shell and opens on the same picture before the renderer takes over."""
    folder = cache / "moving"
    folder.mkdir(parents=True, exist_ok=True)
    items, engine = [], None

    def add(name, kind, path, preview=None, tag=""):
        try:
            stat = Path(path).stat()
        except OSError:
            return
        key = hashlib.sha1(f"{path}:{stat.st_mtime_ns if kind == 'video' else ''}".encode()).hexdigest()[:20]
        still, thumb = folder / f"{key}-{size}.jpg", folder / f"{key}.jpg"
        items.append({"name": name, "kind": kind, "live": str(path), "preview": str(preview or ""), "tag": tag,
                      "still": str(still), "thumb": str(thumb)})

    wall = home / "Pictures/Wallpapers"
    if wall.is_dir():
        for p in sorted(wall.iterdir(), key=lambda p: p.name.casefold()):
            if p.suffix.lower() in (".mp4", ".webm", ".mkv", ".mov"):
                # "motionbgs-twilight-at-mount-fuji-4k" reads as "Twilight at mount fuji".
                name = re.sub(r"^motionbgs[-_ ]|[-_ ](4k|8k|uhd|hd|\d{3,4}p|\d{3,4}x\d{3,4})$", "", p.stem, flags=re.I)
                name = re.sub(r"[-_]+", " ", name).strip() or p.stem
                add(name[0].upper() + name[1:], "video", p, tag="video")
    for steam in libraries():
        app = steam / "steamapps/common/wallpaper_engine"
        if app.is_dir():
            engine = str(app)
        spots = [steam / "steamapps/workshop/content/431960", app / "projects/myprojects", app / "projects/defaultprojects"]
        for project in (p for spot in spots if spot.is_dir() for p in sorted(spot.iterdir())):
            try:
                about = json.loads((project / "project.json").read_text(encoding="utf-8-sig", errors="replace"))
            except (OSError, ValueError):
                continue
            kind = str(about.get("type", "scene")).lower()
            if kind == "application":   # a Windows program
                continue
            preview = project / str(about.get("preview", "preview.jpg"))
            name = str(about.get("title") or project.name)
            preview = preview if preview.is_file() else None
            if kind == "video" and (project / str(about.get("file", ""))).is_file():
                add(name, "video", project / about["file"], preview, "video")
            else:
                add(name, "engine", project, preview, kind)

    def draw(item):
        still, thumb = Path(item["still"]), Path(item["thumb"])
        try:
            if item["kind"] == "video" and not still.exists():
                frame(item["live"], still, size)
            source = still if still.exists() else item["preview"]
            if source and not thumb.exists():
                sp.run(["vipsthumbnail", str(source), "--size", "400x225", "--smartcrop", "centre", "-o", str(thumb) + "[Q=84,strip]"],
                       capture_output=True)
        except (OSError, sp.SubprocessError):
            pass
        # Until the renderer has taken its own picture, a scene opens on its Workshop preview.
        item["ready"] = still.exists()
        item["still"] = str(still) if still.exists() else item["preview"]
        item["thumb"] = str(thumb) if thumb.exists() else item["preview"]
        item["shot"] = str(still)
        return item

    with ThreadPoolExecutor(3) as pool:
        items = [i for i in pool.map(draw, items) if i["thumb"]]
    print(json.dumps({"engine": engine, "steam": bool(libraries()), "items": items}))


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
                raise ValueError("No active window")
            (x, y), (w, h) = win["at"], win["size"]
            selector = ["-g", f"{x},{y} {w}x{h}"]
        else:
            selector = ["-o", output]
        # PNG level 1: the default level took 2.4 s for three screens, level 0 is 10x larger.
        data = sp.check_output(["grim", "-l", "1", *selector, "-"])
        save(path, data)
        sp.run(["wl-copy", "--type", "image/png"], input=data, check=True)
    if not path.stat().st_size:
        raise ValueError("Empty capture")
    print(path)


def copyfile(png, keep, kept=False):
    """Put a screenshot from the overlay on the clipboard; with keep, also file it."""
    png = Path(png)
    try:
        sp.run(["wl-copy", "--type", "image/png"], input=png.read_bytes(), check=True)
        if keep:
            folder = home / "Pictures" / "Verre"
            folder.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(png, folder / (time.strftime("%Y-%m-%d_%H-%M-%S") + ".png"))
    finally:
        # With kept, the frame still shows it and removes it later.
        if not kept:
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
    elif cmd == "greeter":
        place = Path(os.environ.get("VERRE_LOOK") or "/var/lib/verre-greeter")
        if not os.access(place, os.W_OK):
            return
        picture = Path(args[0])
        copy = resized([picture], cache / "greeter", "2560x1440", "centre", 88)[picture]
        look = json.loads(args[1])
        files = {"wall.jpg": (copy if copy.exists() else picture).read_bytes(), "look.json": json.dumps(look).encode()}
        # A font installed for the owner alone is out of the login user's reach.
        font, _, family = sp.run(["fc-match", "-f", "%{file}|%{family}", look["face"]], capture_output=True, text=True).stdout.partition("|")
        if look["face"] in family.split(",") and Path(font).stat().st_size < 30e6:
            files["face.font"] = Path(font).read_bytes()
        else:
            (place / "face.font").unlink(missing_ok=True)
        for name, data in files.items():
            if not (place / name).exists() or (place / name).read_bytes() != data:
                save(place / name, data)
                (place / name).chmod(0o644)     # the login user reads it
    elif cmd == "still":
        # Screen-sized copy of one picture: read whole in the lock's first frame.
        path, size = Path(args[0]), re.fullmatch(r"\d+x\d+", args[1])[0]
        copy = resized([path], cache / ("screen-" + size), size, "centre", 88)[path]
        print(copy if copy.exists() else path)
    elif cmd == "moving":
        moving(re.fullmatch(r"\d+x\d+", args[0])[0])
    elif cmd == "clips":
        print(json.dumps(clips()))
    elif cmd == "copy":
        data = sp.check_output(["cliphist", "decode"], input=entry(args[0]))
        if not data:
            raise ValueError("No longer in the history")
        sp.run(["wl-copy"], input=data, check=True)
    elif cmd == "forget":
        sp.run(["cliphist", "delete"], input=entry(args[0]), check=True)
    elif cmd == "sleepwatch":
        sleepwatch()
    elif cmd in ("copyfile", "keepfile"):
        copyfile(args[0], cmd == "keepfile", "kept" in args[1:])
    elif cmd in ("screen", "window", "record"):
        capture(cmd, args[0])
    elif cmd == "stop":
        sp.run([*user, "stop", unit], check=True)
    elif cmd in ("reboot", "poweroff", "suspend"):
        sp.run(["systemctl", cmd], check=True)
    else:
        raise ValueError(cmd)


if __name__ == "__main__":
    if sys.argv[1:2] in ([], ["watch"], ["inbox"], ["sleepwatch"]):
        # PDEATHSIG: a helper must not outlive the shell that started it.
        ctypes.CDLL(None).prctl(1, 15)
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError, IndexError, TypeError, sp.CalledProcessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
