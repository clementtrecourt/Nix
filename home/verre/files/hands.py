#!/usr/bin/env python3
"""The file window's hands: one JSON request per line in, answers and events out.

Three rules, whatever is asked: nothing is ever written over, nothing leaves a disk except from the
trash and on an explicit "empty", and every change can be undone."""
import ctypes
import errno
import hashlib
import html
import json
import os
import re
import shutil
import stat
import subprocess as sp
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import quote, unquote, urlparse

home = Path.home()
cache = Path(os.environ.get("XDG_CACHE_HOME", home / ".cache")) / "verre/files"
state = Path(os.environ.get("XDG_STATE_HOME", home / ".local/state")) / "verre/files.json"
data = Path(os.environ.get("XDG_DATA_HOME", home / ".local/share"))

KINDS = {
    "picture": "png jpg jpeg webp gif bmp svg avif heic heif jxl tif tiff ico",
    "video": "mp4 mkv webm mov avi m4v mpg mpeg wmv", "audio": "mp3 flac ogg opus wav m4a aac wma",
    "pdf": "pdf", "archive": "zip tar gz tgz xz txz bz2 tbz2 zst 7z rar",
    "code": "py js ts jsx tsx qml nix lua rs go c h cpp hpp cs java kt swift rb php sh fish bash zsh sql html css scss json toml yaml yml xml frag vert glsl vue svelte zig ini conf",
    "text": "txt md org rst log csv tex", "sheet": "xls xlsx ods", "document": "doc docx odt rtf epub",
    "slides": "ppt pptx odp key", "font": "ttf otf woff woff2", "disk": "iso img qcow2 dmg", "app": "appimage exe msi deb rpm apk",
}
KIND = {ext: kind for kind, exts in KINDS.items() for ext in exts.split()}
CLEAR = {"png", "svg", "webp", "gif", "ico", "avif"}      # may have see-through parts

speaking = threading.Lock()


def say(**what):
    with speaking:
        sys.stdout.write(json.dumps(what) + "\n")
        sys.stdout.flush()


def load(path, default):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, ValueError):
        return default


def kind_of(name, mode):
    if stat.S_ISDIR(mode):
        return "folder"
    ext = name.rpartition(".")[2].lower() if "." in name[1:] else ""
    return KIND.get(ext) or ("app" if mode & 0o111 and not ext else "file")


def about(path, name=None):
    """What a tile needs to know; None when it is gone."""
    path = Path(path)
    try:
        own = path.lstat()
        try:
            there = path.stat()
        except OSError:
            there = own         # a link to nothing
    except OSError:
        return None
    return {"path": str(path), "name": name or path.name or "/", "dir": stat.S_ISDIR(there.st_mode), "kind": kind_of(path.name, there.st_mode),
            "size": there.st_size, "time": int(there.st_mtime), "link": stat.S_ISLNK(own.st_mode), "lost": stat.S_ISLNK(there.st_mode)}


# ---- looking
def listing(path, hidden=False):
    if path == "trash:":
        return {"path": path, "items": trashed(), "writable": False}
    path = os.path.abspath(os.path.expanduser(path))
    items = [a for name in os.listdir(path) if hidden or not name.startswith(".") if (a := about(os.path.join(path, name)))]
    disk = shutil.disk_usage(path)
    return {"path": path, "items": items, "writable": os.access(path, os.W_OK), "free": disk.free, "total": disk.total}


def changes(path):
    """What git says of the entries of a folder: name -> M, A or ?."""
    out = {}
    try:
        inside = sp.run(["git", "-C", path, "rev-parse", "--show-prefix"], capture_output=True, text=True, timeout=3)
        if inside.returncode:
            return out
        prefix = inside.stdout.strip()
        words = sp.run(["git", "--no-optional-locks", "-C", path, "status", "--porcelain=v1", "-z", "--no-renames", "."], capture_output=True, text=True, timeout=6).stdout
        for line in words.split("\0"):
            if len(line) > 3 and line[3:].startswith(prefix):
                name = line[3 + len(prefix):].split("/")[0]
                mark = "?" if line[:2] == "??" else "A" if "A" in line[:2] else "M"
                out[name] = mark if out.get(name, mark) == mark else "M"
    except (OSError, sp.SubprocessError, UnicodeDecodeError):
        pass
    return out


def picture(path, side=512):
    """A sized copy of what the file looks like, "" when it looks like nothing."""
    path = Path(path)
    try:
        s = path.stat()
    except OSError:
        return ""
    kind, ext = kind_of(path.name, s.st_mode), path.suffix[1:].lower()
    if kind not in ("picture", "video", "pdf") or not s.st_size:
        return ""
    out = cache / (hashlib.sha1(f"{path}|{s.st_mtime_ns}|{s.st_size}|{side}".encode(errors="surrogateescape")).hexdigest()[:24] + (".png" if ext in CLEAR else ".jpg"))
    none = out.with_suffix(".none")
    if out.exists():
        return str(out)
    if none.exists():
        return ""
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=cache) as room:
        source, part = str(path), Path(room) / ("part" + out.suffix)
        try:
            if kind == "video":
                sp.run(["mpv", "--no-config", "--ao=null", "--vo=image", "--vo-image-format=jpg", f"--vo-image-outdir={room}", "--frames=1", "--start=12%", "--hr-seek=no", "--", source], capture_output=True, timeout=15)
                source = next((str(p) for p in Path(room).glob("0*.jpg")), "")
            if source:
                sp.run(["vipsthumbnail", source, "--size", f"{side}x{side}>", "-o", str(part) + ("" if ext in CLEAR else "[Q=86,strip]")], capture_output=True, timeout=25)
            if part.exists():
                os.replace(part, out)
                return str(out)
        except (OSError, sp.SubprocessError):
            pass
    none.touch()
    return ""


def peek(path):
    """What a tile shows beyond its name: a picture, or a folder's first ones and how much it holds."""
    if not os.path.isdir(path):
        return {"thumb": picture(path)}
    names, count = [], 0
    try:
        with os.scandir(path) as inside:
            for e in inside:
                if e.name.startswith("."):
                    names.append(e.name) if e.name == ".git" else None
                    continue
                count += 1
                if len(names) < 400:
                    names.append(e.name)
    except OSError:
        return {"count": -1}
    shown = [n for n in sorted(names) if KIND.get(n.rpartition(".")[2].lower()) == "picture"][:3]
    return {"count": count, "inside": [t for n in shown if (t := picture(os.path.join(path, n)))], "git": ".git" in names}


try:
    # Asked by name: Qt has its own idea of what <pre> looks like.
    MONO = re.sub(r"[^\w .-]", "", sp.run(["fc-match", "-f", "%{family[0]}", "monospace"], capture_output=True, text=True, timeout=5).stdout) or "monospace"
except (OSError, sp.SubprocessError):
    MONO = "monospace"
ANSI = re.compile(r"\x1b\[([0-9;]*)m")


def coloured(text):
    """Terminal colours as HTML. Everything else is escaped: a file must not draw what it likes."""
    out, spot, open_ = [], 0, False
    for m in ANSI.finditer(text):
        out.append(html.escape(text[spot:m.start()]))
        spot = m.end()
        if open_:
            out.append("</span>")
            open_ = False
        rgb = re.search(r"38;2;(\d+);(\d+);(\d+)", m[1])
        if rgb:
            out.append('<span style="color:#%02x%02x%02x">' % tuple(min(255, int(v)) for v in rgb.groups()))
            open_ = True
    out.append(html.escape(text[spot:]))
    return f"<pre style=\"font-family:'{MONO}'\">" + "".join(out) + ("</span>" if open_ else "") + "</pre>"


def preview(path):
    a = about(path)
    if not a:
        return {"gone": True}
    s = os.stat(path) if not a["lost"] else os.lstat(path)
    a["mode"] = stat.filemode(s.st_mode)
    if a["dir"]:
        return a | peek(path)
    big = picture(path, 1400)
    if big:
        if a["kind"] == "picture":
            for key in ("width", "height"):
                got = sp.run(["vipsheader", "-f", key, path], capture_output=True, text=True, timeout=8).stdout.strip()
                a[key] = int(got) if got.isdigit() else 0
        return a | {"picture": big}
    if a["kind"] in ("archive", "disk", "font", "audio", "video"):
        if path.lower().endswith((".zip", ".tar", ".tgz", ".tar.gz", ".tar.xz", ".tar.bz2")):
            a["names"] = inside_archive(path)
        return a
    try:
        with open(path, "rb") as f:
            head = f.read(65536)
        if b"\0" in head:
            return a
        words = head.decode("utf-8", errors="strict" if len(head) < 65536 else "ignore")
    except (OSError, UnicodeDecodeError):
        return a
    lines = [line[:180] for line in words.split("\n")[:220]]
    try:
        shown = sp.run(["bat", "--color=always", "--style=plain", "--paging=never", "--theme=TwoDark", "--file-name", os.path.basename(path), "-"], input="\n".join(lines), capture_output=True, text=True, timeout=5, env=os.environ | {"COLORTERM": "truecolor"}).stdout
    except (OSError, sp.SubprocessError):
        shown = ""
    return a | {"html": coloured(shown or "\n".join(lines))}


def inside_archive(path):
    try:
        if path.lower().endswith(".zip"):
            import zipfile
            with zipfile.ZipFile(path) as z:
                return z.namelist()[:60]
        import tarfile
        with tarfile.open(path) as t:
            return [m.name for m, _ in zip(t, range(60))]
    except (OSError, ValueError, EOFError, shutil.Error, Exception):     # whatever a damaged archive throws
        return []


def places():
    dirs = dict(re.findall(r'^XDG_(\w+)_DIR="\$HOME/([^"]*)"', text, re.M)) if (text := _read(home / ".config/user-dirs.dirs")) else {}
    out = [{"name": "Home", "icon": "home", "path": str(home)}]
    for key, icon in (("DOWNLOAD", "download"), ("DOCUMENTS", "description"), ("PICTURES", "image"), ("VIDEOS", "movie"), ("MUSIC", "music_note"), ("PROJECTS", "code")):
        path = home / dirs.get(key, key.title())
        if path.is_dir() and path != home:
            out.append({"name": path.name, "icon": icon, "path": str(path)})
    for path in load(state, {}).get("pins", []):
        if os.path.isdir(path):
            out.append({"name": os.path.basename(path) or "/", "icon": "keep", "path": path, "pin": True})
    try:
        disks = json.loads(sp.run(["lsblk", "-J", "-b", "-o", "NAME,PATH,LABEL,SIZE,MOUNTPOINT,FSTYPE,RM,HOTPLUG,TYPE"], capture_output=True, text=True, timeout=4).stdout)["blockdevices"]
    except (OSError, ValueError, KeyError, sp.SubprocessError):
        disks = []
    out.append({"name": "This computer", "icon": "hard_drive", "path": "/", "disk": True})
    for d in (p for disk in disks for p in [disk, *disk.get("children", [])]):
        at = d.get("mountpoint") or ""
        if not d.get("fstype") or d["fstype"] in ("swap", "crypto_LUKS", "LVM2_member") or at in ("/", "/boot", "/nix/store", "[SWAP]") or at.startswith("/boot"):
            continue
        if at or d.get("rm") or d.get("hotplug"):
            out.append({"name": d.get("label") or d["name"], "icon": "usb" if d.get("rm") or d.get("hotplug") else "hard_drive", "path": at, "device": d["path"], "disk": True})
    out.append({"name": "Trash", "icon": "delete", "path": "trash:", "count": len(trashed())})
    return out


def _read(path):
    try:
        return Path(path).read_text()
    except OSError:
        return ""


def search(root, words, hidden, wanted):
    """Folders one goes to, then everything below here. `wanted()` turns false when it is outdated."""
    parts = [w for w in words.lower().split() if w]
    out, seen = [], set()

    def add(path, where):
        if path not in seen and (a := about(path)):
            seen.add(path)
            out.append(a | {"where": where})
    if re.match(r"[/~]", words):
        spot = Path(os.path.expanduser(words))
        folder, start = (spot, "") if words.endswith("/") else (spot.parent, spot.name.lower())
        try:
            for name in sorted(os.listdir(folder), key=str.casefold):
                if name.lower().startswith(start) and (start.startswith(".") or not name.startswith(".")):
                    add(str(folder / name), "path")
        except OSError:
            pass
        return out[:60]
    try:
        for path in sp.run(["zoxide", "query", "-l"], capture_output=True, text=True, timeout=2).stdout.splitlines():
            if path != root and parts and parts[-1] in os.path.basename(path).lower() and all(p in path.lower() for p in parts):
                add(path, "known")
            if len(out) >= 6:
                break
    except (OSError, sp.SubprocessError):
        pass
    if not wanted() or root == "trash:":
        return out
    found = []
    try:
        # One word narrows it down in fd itself, which is far quicker than here.
        ask = ["fd", "--color=never", "--absolute-path", "--ignore-case", "--max-results=4000", *(["--hidden"] if hidden else []), "--full-path" if "/" in words else "--fixed-strings", parts[-1], root]
        for path in sp.run(ask, capture_output=True, text=True, timeout=8, errors="surrogateescape").stdout.splitlines():
            path = path.rstrip("/")
            below = path[len(root):].lower()
            if all(p in below for p in parts):
                name = os.path.basename(path).lower()
                found.append((not name.startswith(parts[-1]), below.count("/"), len(name), path))
    except (OSError, IndexError, sp.SubprocessError):
        pass
    for *_, path in sorted(found)[:80]:
        add(path, "below")
    return out


# ---- changing
libc = ctypes.CDLL(None, use_errno=True)


def shift(a, b):
    """Rename that fails rather than replace what is already there."""
    if libc.renameat2(-100, os.fsencode(a), -100, os.fsencode(b), 1) == 0:
        return
    code = ctypes.get_errno()
    if code in (errno.EINVAL, errno.ENOSYS):        # a file system without it
        if os.path.lexists(b):
            raise FileExistsError(errno.EEXIST, "already there", str(b))
        os.rename(a, b)
        return
    raise OSError(code, os.strerror(code), str(a), None, str(b))


def free_name(path):
    """The path itself, or the first "name 2.ext" that is not taken."""
    path = Path(path)
    if not os.path.lexists(path):
        return path
    m = re.match(r"^(.+?)((?:\.tar)?\.[^./ ]{1,8})?$", path.name, re.S) if not path.is_dir() else None
    stem, ext = (m[1], m[2] or "") if m else (path.name, "")
    stem = re.sub(r" \d+$", "", stem) or stem
    n = 2
    while os.path.lexists(path.with_name(f"{stem} {n}{ext}")):
        n += 1
    return path.with_name(f"{stem} {n}{ext}")


class Stopped(Exception):
    pass


class Job:
    """Something that takes time: tells how far it is, and can be stopped."""
    all = {}

    def __init__(self, name, label):
        self.name, self.label, self.done, self.total, self.stop, self.told = name, label, 0, 0, False, 0
        Job.all[name] = self

    def step(self, n):
        self.done += n
        if self.stop:
            raise Stopped
        if time.monotonic() - self.told > .08:
            self.told = time.monotonic()
            say(event="job", job=self.name, label=self.label, done=self.done, total=self.total)

    def over(self, **what):
        Job.all.pop(self.name, None)
        say(event="job", job=self.name, label=self.label, over=True, **what)


def weigh(path):
    if os.path.islink(path) or not os.path.isdir(path):
        return os.lstat(path).st_size
    return sum(os.lstat(os.path.join(d, f)).st_size for d, _, files in os.walk(path) for f in files)


def duplicate(a, b, job):
    """Copy one file, link or folder to a path that does not exist yet."""
    s = os.lstat(a)
    if stat.S_ISLNK(s.st_mode):
        os.symlink(os.readlink(a), b)
    elif stat.S_ISDIR(s.st_mode):
        os.mkdir(b)
        for name in os.listdir(a):
            duplicate(os.path.join(a, name), os.path.join(b, name), job)
        shutil.copystat(a, b)
    elif stat.S_ISREG(s.st_mode):
        with open(a, "rb") as source, open(b, "xb") as out:
            while piece := source.read(4 << 20):
                out.write(piece)
                job.step(len(piece))
        shutil.copystat(a, b)
    else:           # a socket, a pipe: skipped in silence, a move would then lose it
        raise OSError(errno.ENOTSUP, "Not something that can be copied", str(a))


def discard(path):
    """Remove what we made ourselves a moment ago: an unfinished copy, or a source once copied."""
    if os.path.isdir(path) and not os.path.islink(path):
        shutil.rmtree(path)
    elif os.path.lexists(path):
        os.unlink(path)


def copy_whole(a, b, job):
    """All of it or nothing."""
    try:
        duplicate(a, b, job)
    except FileExistsError:         # someone made one at this very moment: theirs, not ours to remove
        raise
    except BaseException:
        discard(b)
        raise


def carry(a, b, job):
    """Move, across disks too; the source goes only once its copy is whole."""
    try:
        shift(a, b)
    except OSError as error:
        if error.errno != errno.EXDEV:
            raise
        copy_whole(a, b, job)
        os.sync()
        discard(a)


past = []            # what undo goes back on, latest last: (label, [(verb, ...)])
past_lock = threading.Lock()


def note(label, steps):
    if steps:
        with past_lock:
            past.append((label, steps))
            del past[:-50]


def transfer(job, verb, paths, into):
    into = os.path.abspath(into)
    if not os.path.isdir(into):
        raise NotADirectoryError(errno.ENOTDIR, "Not a folder", into)
    steps, made, problems = [], [], []
    try:
        job.total = sum(weigh(p) for p in paths if os.path.lexists(p)) or 1
        for a in paths:
            a = os.path.abspath(a)
            if os.path.isdir(a) and not os.path.islink(a) and (os.path.realpath(into) + "/").startswith(os.path.realpath(a) + "/"):
                problems.append(os.path.basename(a) + " cannot go into itself")
                continue
            if verb == "move" and os.path.dirname(a) == into:
                continue
            b = str(free_name(os.path.join(into, os.path.basename(a))))
            try:
                if verb == "move":
                    carry(a, b, job)
                    steps.append(("move", b, a))
                else:
                    copy_whole(a, b, job)
                    steps.append(("trash", b))
                made.append(b)
            except OSError as error:
                problems.append(f"{os.path.basename(a)}: {error.strerror}")
    except Stopped:
        problems.append("Stopped")
    finally:
        note(("Moved " if verb == "move" else "Copied ") + several(made), steps)
    return {"made": made, "problem": problems[0] if problems else ""}


def several(paths):
    return os.path.basename(paths[0]) if len(paths) == 1 else f"{len(paths)} items"


def bin_for(path):
    """The trash on the same disk as the file, as freedesktop.org describes it."""
    ours = data / "Trash"
    ours.mkdir(mode=0o700, parents=True, exist_ok=True)
    device = os.lstat(path).st_dev
    if os.lstat(ours).st_dev == device:
        return ours, None
    top = os.path.dirname(os.path.abspath(path))
    while os.path.dirname(top) != top and os.lstat(os.path.dirname(top)).st_dev == device:
        top = os.path.dirname(top)
    there = Path(top) / f".Trash-{os.getuid()}"
    there.mkdir(mode=0o700, exist_ok=True)
    return there, top


def trash(path):
    """Into the trash; gives where it went and the note that says where it was."""
    path = os.path.abspath(path)
    place, top = bin_for(path)
    for sub in ("files", "info"):
        (place / sub).mkdir(mode=0o700, exist_ok=True)
    was = os.path.relpath(path, top) if top else path
    words = f"[Trash Info]\nPath={quote(os.fsencode(was))}\nDeletionDate={time.strftime('%Y-%m-%dT%H:%M:%S')}\n"
    stem, n = os.path.basename(path), 1
    while True:
        name = stem if n == 1 else f"{stem}.{n}"
        info = place / "info" / (name + ".trashinfo")
        try:
            with open(info, "x") as f:
                f.write(words)
        except FileExistsError:
            n += 1
            continue
        try:
            shift(path, place / "files" / name)
            return str(place / "files" / name), str(info)
        except FileExistsError:
            info.unlink()
            n += 1
        except BaseException:
            info.unlink()
            raise


def bins():
    yield data / "Trash", None
    for line in _read("/proc/self/mounts").splitlines():
        top = line.split()[1].replace("\\040", " ")
        if os.path.isdir(there := os.path.join(top, f".Trash-{os.getuid()}")):
            yield Path(there), top


def trashed():
    out = []
    for place, top in bins():
        for info in place.glob("info/*.trashinfo"):
            text = _read(info)
            m, when = re.search(r"^Path=(.*)$", text, re.M), re.search(r"^DeletionDate=(.*)$", text, re.M)
            a = about(place / "files" / info.name[:-len(".trashinfo")])
            if not m or not a:
                continue
            was = os.path.join(top or "/", unquote(m[1]))
            try:
                a["time"] = int(time.mktime(time.strptime(when[1], "%Y-%m-%dT%H:%M:%S")))
            except (TypeError, ValueError):
                pass
            out.append(a | {"name": os.path.basename(was), "was": was, "info": str(info)})
    return out


def restore(kept, info, was):
    os.makedirs(os.path.dirname(was), exist_ok=True)
    back = str(free_name(was))
    shift(kept, back)
    Path(info).unlink(missing_ok=True)
    return back


def act(what, r, job):
    """Every change, by name. Answers with what the window should select."""
    if what in ("copy", "move"):
        return transfer(job, what, r["paths"], r["into"])
    if what == "trash":
        steps, problem = [], ""
        try:
            for p in r["paths"]:
                kept, info = trash(p)
                steps.append(("restore", kept, info, os.path.abspath(p)))
        except OSError as error:
            problem = f"{os.path.basename(p)}: {error.strerror}"
        note("Trashed " + several([s[3] for s in steps] or r["paths"]), steps)
        return {"made": [], "problem": problem}
    if what == "restore":
        items = {t["path"]: t for t in trashed()}
        made = [restore(p, items[p]["info"], items[p]["was"]) for p in r["paths"] if p in items]
        note("Restored " + several(made or ["nothing"]), [("trash", p) for p in made])
        return {"made": made}
    if what == "empty":
        for t in trashed():
            discard(t["path"])
            Path(t["info"]).unlink(missing_ok=True)
        with past_lock:         # nothing to bring back any more
            past[:] = [(label, steps) for label, steps in past if steps[0][0] != "restore"]
        return {"made": []}
    if what == "rename":
        a, name = os.path.abspath(r["path"]), r["name"].strip()
        if not name or "/" in name or name in (".", ".."):
            raise ValueError("That cannot be a name")
        b = os.path.join(os.path.dirname(a), name)
        if a != b:
            shift(a, b)
            note("Renamed " + os.path.basename(a), [("move", b, a)])
        return {"made": [b]}
    if what in ("folder", "file"):
        name = r["name"].strip()
        if not name or "/" in name or name in (".", ".."):
            raise ValueError("That cannot be a name")
        b = str(free_name(os.path.join(r["into"], name)))
        os.mkdir(b) if what == "folder" else open(b, "x").close()
        note("Made " + os.path.basename(b), [("trash", b)])
        return {"made": [b]}
    if what == "pack":
        return pack(job, r["paths"])
    if what == "unpack":
        return unpack(job, r["path"])
    if what == "paste":
        return paste(job, r["into"])
    if what == "undo":
        with past_lock:
            if not past:
                return {"made": [], "say": "Nothing to undo"}
            label, steps = past.pop()
        made = []
        for step in reversed(steps):
            if step[0] == "move":
                back = step[2] if not os.path.lexists(step[2]) else str(free_name(step[2]))
                carry(step[1], back, job)
                made.append(back)
            elif step[0] == "trash":
                if os.path.lexists(step[1]):
                    trash(step[1])
            else:
                made.append(restore(*step[1:]))
        return {"made": made, "say": "Undone: " + label[0].lower() + label[1:]}
    raise ValueError("unknown: " + what)


def pack(job, paths):
    import zipfile
    first = Path(paths[0])
    out = free_name(first.parent / ((first.stem if len(paths) == 1 else first.parent.name or "archive") + ".zip"))
    job.total = sum(weigh(p) for p in paths) or 1
    try:
        with zipfile.ZipFile(out, "x", zipfile.ZIP_DEFLATED, strict_timestamps=False) as z:
            for p in map(Path, paths):
                for f in ([p, *(Path(d) / n for d, ds, fs in os.walk(p) for n in ds + fs)] if p.is_dir() and not p.is_symlink() else [p]):
                    if f.is_file() or f.is_dir():
                        z.write(f, f.relative_to(p.parent))
                        job.step(f.lstat().st_size if f.is_file() else 0)
    except FileExistsError:
        raise
    except BaseException:
        discard(out)
        raise
    note("Packed " + several(paths), [("trash", str(out))])
    return {"made": [str(out)]}


def unpack(job, path):
    path = Path(path)
    stem = re.sub(r"(\.tar)?\.[^.]+$", "", path.name) or path.name
    room = Path(tempfile.mkdtemp(prefix=".unpacking-", dir=path.parent))
    try:
        if path.suffix.lower() == ".zip":
            shutil.unpack_archive(path, room, "zip")
        else:
            import tarfile
            with tarfile.open(path) as t:
                t.extractall(room, filter="data")       # refuses to write outside
        inside = os.listdir(room)
        # One folder in it is the folder; anything else gets one.
        whole = room / inside[0] if len(inside) == 1 and (room / inside[0]).is_dir() else room
        out = free_name(path.parent / (inside[0] if whole != room else stem))
        shift(whole, out)
        os.chmod(out, 0o755)
    finally:
        shutil.rmtree(room, ignore_errors=True)
    note("Unpacked " + path.name, [("trash", str(out))])
    return {"made": [str(out)]}


# ---- clipboard
cutting = set()


def clip(paths, cut):
    cutting.clear()
    if cut:
        cutting.update(paths)
    uris = "".join("file://" + quote(os.fsencode(p)) + "\r\n" for p in paths)
    sp.run(["wl-copy", "--type", "text/uri-list"], input=uris.encode(), timeout=4, stdout=sp.DEVNULL, stderr=sp.DEVNULL)


def paste(job, into):
    kinds = sp.run(["wl-paste", "--list-types"], capture_output=True, text=True, timeout=4).stdout.split()

    def get(kind):
        return sp.run(["wl-paste", "--no-newline", "--type", kind], capture_output=True, timeout=20).stdout
    if "text/uri-list" in kinds or "x-special/gnome-copied-files" in kinds:
        own = "x-special/gnome-copied-files" if "x-special/gnome-copied-files" in kinds else "text/uri-list"
        lines = get(own).decode(errors="replace").split()
        paths = [unquote(urlparse(u).path, errors="surrogateescape") for u in lines if u.startswith("file://")]
        paths = [p for p in paths if os.path.lexists(p)]
        cut = bool(paths) and (lines[0] == "cut" or set(paths) == cutting)
        if not paths:
            return {"made": [], "say": "What was copied is gone"}
        cutting.clear()
        return transfer(job, "move" if cut else "copy", paths, into)
    when = time.strftime("%Y-%m-%d %H.%M.%S")
    for kind, name in (("image/png", f"Pasted {when}.png"), ("image/jpeg", f"Pasted {when}.jpg"), ("text/plain;charset=utf-8", f"Pasted {when}.txt"), ("text/plain", f"Pasted {when}.txt")):
        if kind in kinds and (body := get(kind)):
            out = free_name(os.path.join(into, name))
            with open(out, "xb") as f:
                f.write(body)
            note("Pasted " + out.name, [("trash", str(out))])
            return {"made": [str(out)]}
    return {"made": [], "say": "Nothing to paste"}


# ---- one request at a time in, many at work
quick, painters, latest = ThreadPoolExecutor(6), ThreadPoolExecutor(4), {}
watched = {}


def watch():
    """A folder's own date changes with what it holds; asking for it costs nothing."""
    while True:
        time.sleep(.6)
        for path, was in list(watched.items()):
            try:
                now = os.stat(path if path != "trash:" else data / "Trash/info").st_mtime_ns
            except OSError:
                now = -1
            if now != was and path in watched:
                watched[path] = now
                say(event="changed", path=path, gone=now == -1)


def weights(window, path):
    """How much each entry holds, one by one as du finds out."""
    latest["weights" + window] = mine = object()
    du = sp.Popen(["du", "-xa", "-B1", "-d1", "--", path], stdout=sp.PIPE, stderr=sp.DEVNULL, text=True, errors="surrogateescape")
    for line in du.stdout:
        if latest["weights" + window] is not mine:
            du.kill()
            break
        size, _, name = line.rstrip("\n").partition("\t")
        if size.isdigit():
            say(event="weight", window=window, path=path, entry=name, size=int(size), whole=name == path)
    du.wait()


def answer(r):
    do, window = r["do"], str(r.get("window", ""))
    if do == "list":
        got = listing(r["path"], r.get("hidden", False))
        watched[got["path"]] = os.stat(got["path"]).st_mtime_ns if got["path"] != "trash:" else 0
        views = load(state, {}).get("views", {})
        return got | {"view": views.get(got["path"], "")}
    if do == "git":
        return {"marks": changes(r["path"])}
    if do == "preview":
        return preview(r["path"])
    if do == "places":
        return {"places": places()}
    if do == "search":
        latest["search" + window] = mine = object()
        found = search(r["root"], r["words"], r.get("hidden", False), lambda: latest["search" + window] is mine)
        return {"items": found, "old": latest["search" + window] is not mine}
    if do == "clip":
        clip(r["paths"], r.get("cut", False))
        return {}
    if do == "mount":
        said = sp.run(["udisksctl", "mount", "--no-user-interaction", "-b", r["device"]], capture_output=True, text=True, timeout=20)
        at = re.search(r" at (/.*?)\.?$", said.stdout.strip())
        return {"path": at[1]} if at else {"problem": (said.stderr.strip().splitlines() or ["Could not open it"])[-1]}
    if do == "unmount":
        said = sp.run(["udisksctl", "unmount", "--no-user-interaction", "-b", r["device"]], capture_output=True, text=True, timeout=60)
        return {"say": "Safe to unplug"} if said.returncode == 0 else {"problem": "Still in use"}
    # A program's question (portal.py): a folder with ask.json in, "shown" and answer.json out.
    if do == "question":
        ask, last = load(Path(r["note"]) / "ask.json", {}), load(state, {}).get("last", {})
        for folder in (ask.get("folder"), last.get(ask.get("kind")), home / "Downloads", home):
            if folder and os.path.isdir(folder):
                return {"ask": ask, "folder": str(folder)}
    if do == "shown":
        (Path(r["note"]) / "shown").write_text(str(os.getppid()))
        return {}
    if do == "answer":
        paths = [str(free_name(p)) for p in r["paths"]] if r.get("free") else r["paths"]
        if paths:
            remember("last", r["kind"], r["folder"])
        part = Path(r["note"]) / "part"
        part.write_text(json.dumps({"paths": paths, "filter": r.get("filter", 0)} if paths else []))
        os.replace(part, Path(r["note"]) / "answer.json")
        return {}
    if do == "keep":
        if "view" in r:
            remember("views", r["path"], r["view"])
        if "pin" in r:
            remember("pins", None, r["pin"])
        return {}
    raise ValueError("unknown: " + do)


keeping = threading.Lock()


def remember(what, key, value):
    with keeping:
        kept = load(state, {})
        if key is None:         # a list: in it, or out of it again
            some = kept.setdefault(what, [])
            some.remove(value) if value in some else some.append(value)
        else:
            kept.setdefault(what, {})[key] = value
        state.parent.mkdir(parents=True, exist_ok=True)
        part = state.with_suffix(".part")
        part.write_text(json.dumps(kept))
        os.replace(part, state)


def explain(error):
    if isinstance(error, FileExistsError):
        return "There is already one by that name"
    if isinstance(error, PermissionError):
        return "Not allowed"
    return (error.strerror if isinstance(error, OSError) and error.strerror else str(error)) or type(error).__name__


def serve(r):
    try:
        say(id=r["id"], **answer(r))
    except Exception as error:                      # one bad request must not end the others
        say(id=r["id"], problem=explain(error))


def work(r):
    job = Job(str(r["id"]), r.get("label", ""))
    try:
        got = act(r["act"], r, job)
        job.over(window=r.get("window", ""), act=r["act"], **got)
    except Stopped:
        job.over(window=r.get("window", ""), act=r["act"], made=[], problem="Stopped")
    except Exception as error:
        job.over(window=r.get("window", ""), act=r["act"], made=[], problem=explain(error))


def show(path):
    try:
        say(event="peek", path=path, **peek(path))
    except Exception as error:
        say(event="peek", path=path, problem=explain(error))


def main():
    ctypes.CDLL(None).prctl(1, 15)
    threading.Thread(target=watch, daemon=True).start()
    for line in sys.stdin:
        try:
            r = json.loads(line)
        except ValueError:
            continue
        do = r.get("do")
        if do == "act":
            threading.Thread(target=work, args=(r,), daemon=True).start()
        elif do == "stop":
            if job := Job.all.get(str(r.get("job"))):
                job.stop = True
        elif do == "peek":
            for path in r["paths"]:
                painters.submit(show, path)
        elif do == "weights":
            threading.Thread(target=weights, args=(str(r.get("window", "")), r["path"]), daemon=True).start()
        elif do == "leave":
            watched.pop(r["path"], None)
        elif do == "visit":
            sp.Popen(["zoxide", "add", "--", r["path"]], stdout=sp.DEVNULL, stderr=sp.DEVNULL)
        else:
            quick.submit(serve, r)


if __name__ == "__main__":
    main()
