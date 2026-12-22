#!/usr/bin/env python3
"""Installed games of this machine, whatever store they came from.

list             JSON, most recent first; art is prepared in the background when missing
art              fetch and size what is missing, print each id as it becomes ready
played ID SECS   add a session
started ID MS    how long it took to appear
mark ID KEY      pin or hide it, or undo that

Reads the stores' own files. The network is asked for missing pictures only: at the address the
store gives, on nlib.cc under its number for a Switch game, or, for a game that has none, on Steam
under its exact title."""
import ctypes
import hashlib
import json
import os
import re
import sqlite3
import statistics
import struct
import subprocess as sp
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

home = Path.home()
cache = Path(os.environ.get("XDG_CACHE_HOME", home / ".cache")) / "verre/games"
state = Path(os.environ.get("XDG_STATE_HOME", home / ".local/state")) / "verre/games.json"
CDN = "https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/"
# Installed through Steam, not games.
TOOLS = re.compile(r"^(Proton\b|Steam Linux Runtime|Steamworks Common|SteamVR$)", re.I)


def load(path, default=None):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8", errors="replace"))
    except (OSError, ValueError):
        return default


def vdf(path):
    """Valve's nested "key" "value" text, keys lowercased."""
    try:
        text = Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return {}
    root = {}
    stack, key = [root], None
    for m in re.finditer(r'"((?:[^"\\]|\\.)*)"|([{}])', text):
        word, brace = m.groups()
        if brace == "{":
            child = {}
            stack[-1][key or ""] = child
            stack.append(child)
            key = None
        elif brace == "}":
            if len(stack) > 1:
                stack.pop()
            key = None
        elif key is None:
            key = word.lower()
        else:
            stack[-1][key] = word.replace('\\"', '"').replace("\\\\", "\\")
            key = None
    return root


def dig(d, *keys):
    for k in keys:
        d = d.get(k, {}) if isinstance(d, dict) else {}
    return d


def steam():
    seen = set()
    for base in (".local/share/Steam", ".steam/steam", ".var/app/com.valvesoftware.Steam/.local/share/Steam"):
        root = (home / base).resolve()
        if not (root / "steamapps").is_dir() or root in seen:
            continue
        seen.add(root)
        played = {}
        for account in root.glob("userdata/*/config/localconfig.vdf"):
            for app, about in dig(vdf(account), "userlocalconfigstore", "software", "valve", "steam", "apps").items():
                if isinstance(about, dict):
                    was = played.get(app, (0, 0))
                    played[app] = (was[0] + int(about.get("playtime", 0) or 0), max(was[1], int(about.get("lastplayed", 0) or 0)))
        libraries = {root} | {Path(v["path"]) for v in dig(vdf(root / "steamapps/libraryfolders.vdf"), "libraryfolders").values() if isinstance(v, dict) and v.get("path")}
        for library in libraries:
            for manifest in (library / "steamapps").glob("appmanifest_*.acf"):
                about = dig(vdf(manifest), "appstate")
                app, name = about.get("appid"), about.get("name", "")
                # Bit 4: fully installed.
                if not app or TOOLS.match(name) or not int(about.get("stateflags", 4) or 0) & 4:
                    continue
                minutes, last = played.get(app, (0, 0))
                yield {"id": "steam:" + app, "source": "Steam", "name": name, "minutes": minutes, "last": last or int(about.get("lastplayed", 0) or 0),
                       "run": ["steam", "-silent", f"steam://rungameid/{app}"], "class": f"steam_app_{app}", "art": steam_art(root, app)}


def steam_art(root, app):
    """Pictures the owner chose, then Steam's cache in its three layouts, then its CDN."""
    folder = root / "appcache/librarycache"
    out = {}
    for kind, own, names in (("cover", "p", ("library_600x900", "library_capsule")), ("hero", "_hero", ("library_hero",)), ("logo", "_logo", ("logo",))):
        found = [p for ext in ("png", "jpg", "webp") for p in root.glob(f"userdata/*/config/grid/{app}{own}.{ext}")]
        for name in names:
            for ext in ("jpg", "png"):
                found += [folder / app / f"{name}.{ext}", *(folder / app).glob(f"*/{name}.{ext}"), folder / f"{app}_{name}.{ext}"]
        local = next((p for p in found if p.is_file()), None)
        out[kind] = str(local) if local else CDN + app + {"cover": "/library_600x900_2x.jpg", "hero": "/library_hero.jpg", "logo": "/logo.png"}[kind]
    return out


def heroic():
    for base in (".config/heroic", ".var/app/com.heroicgameslauncher.hgl/config/heroic"):
        root = home / base
        if not root.is_dir():
            continue
        times = load(root / "store/timestamp.json", {})
        gog = {g.get("appName") for g in (load(root / "gog_store/installed.json", {}) or {}).get("installed", [])}
        epic = set(load(root / "legendaryConfig/legendary/installed.json", {}) or {})
        amazon = {g.get("id") for g in load(root / "nile_config/nile/installed.json", []) or []}
        shelves = (("legendary", "Epic", root / "store_cache/legendary_library.json", "library", epic),
                   ("gog", "GOG", root / "store_cache/gog_library.json", "games", gog),
                   ("nile", "Amazon", root / "store_cache/nile_library.json", "library", amazon),
                   ("sideload", "Heroic", root / "sideload_apps/library.json", "games", None))
        for runner, source, path, key, installed in shelves:
            for g in (load(path, {}) or {}).get(key, []):
                app = g.get("app_name")
                if not app or (g.get("install") or {}).get("is_dlc"):
                    continue
                if not (g.get("is_installed") or (installed and app in installed)):
                    continue
                t = times.get(app, {})
                last = 0
                try:
                    last = int(time.mktime(time.strptime(t["lastPlayed"][:19], "%Y-%m-%dT%H:%M:%S")))
                except (KeyError, ValueError, TypeError):
                    pass

                def art(url):
                    if not url:
                        return ""
                    if not url.startswith("http"):
                        return url.replace("file://", "")
                    kept = root / "images-cache" / hashlib.sha256(url.encode()).hexdigest()
                    return str(kept) if kept.is_file() else url
                yield {"id": f"{runner}:{app}", "source": source, "name": g.get("title", app), "minutes": int(t.get("totalPlayed", 0) or 0), "last": last,
                       "run": ["heroic", "--no-gui", f"heroic://launch?appName={app}&runner={runner}"], "class": "",
                       "art": {"cover": art(g.get("art_square")), "hero": art(g.get("art_background") or (g.get("art_cover") if g.get("art_cover") != g.get("art_square") else "")), "logo": art(g.get("art_logo"))}}


def lutris():
    root = home / ".local/share/lutris"
    if not (root / "pga.db").is_file():
        return
    db = sqlite3.connect(f"file:{root / 'pga.db'}?mode=ro", uri=True, timeout=2)
    try:
        for n, slug, name, last, hours in db.execute("select id, slug, name, lastplayed, playtime from games where installed = 1 and coalesce(hidden, 0) = 0"):
            yield {"id": "lutris:" + slug, "source": "Lutris", "name": name, "minutes": int(float(hours or 0) * 60), "last": int(last or 0),
                   "run": ["lutris", f"lutris:rungameid/{n}"], "class": "",
                   "art": {"cover": next((str(p) for p in (root / f"coverart/{slug}.jpg", home / f".cache/lutris/coverart/{slug}.jpg") if p.is_file()), ""),
                           "hero": next((str(p) for p in (root / f"banners/{slug}.jpg", home / f".cache/lutris/banners/{slug}.jpg") if p.is_file()), ""), "logo": ""}}
    finally:
        db.close()


CONSOLES = {".gba": ("GBA", "mgba-qt"), ".gbc": ("Game Boy", "mgba-qt"), ".gb": ("Game Boy", "mgba-qt"), ".nsp": ("Switch", "eden"), ".xci": ("Switch", "eden")}


NX = "https://api.nlib.cc/nx/"
SWITCH = cache / "switch.json"


def switch_number(rom):
    """The sixteen digits of a Switch file: in its name, else in the list of what it holds."""
    if named := re.search(r"\[([0-9a-f]{16})\]", rom.name, re.I):
        return named[1].upper()
    try:
        with rom.open("rb") as f:
            magic, count, length, _ = struct.unpack("<4sIII", f.read(16))
            if magic != b"PFS0" or count > 4096 or length > 1 << 20:
                return ""
            f.seek(24 * count, 1)
            ticket = re.search(rb"(?:^|\0)([0-9a-f]{16})[0-9a-f]{16}\.tik\0", f.read(length))
            return ticket[1].decode().upper() if ticket else ""
    except (OSError, struct.error):
        return ""


def eden():
    """What the emulator remembers of each game: seconds played, last start."""
    known = {}
    try:
        raw = (home / ".local/share/eden/play_time/playtime.bin").read_bytes()
        for number, seconds in struct.iter_unpack("<QQ", raw[:len(raw) // 16 * 16]):
            known[f"{number:016X}"] = (seconds, 0)
    except OSError:
        pass
    for number, about in (load(home / ".cache/eden/launched.json", {}) or {}).items():
        known[number.upper()] = (known.get(number.upper(), (0, 0))[0], int(about.get("timestamp", 0) or 0))
    return known


def cartridges():
    """Rom files in ~/Games and ~/ROMs; a picture of the same name beside one is its cover."""
    played, cards = eden(), load(SWITCH, {}) or {}
    path = os.environ.get("PATH", "").split(":")
    for top in (home / "Games", home / "ROMs"):
        if not top.is_dir():
            continue
        for folder, inside, files in os.walk(top):
            if len(Path(folder).relative_to(top).parts) >= 3:
                inside.clear()
            for f in files:
                rom = Path(folder) / f
                console, player = CONSOLES.get(rom.suffix.lower(), (None, None))
                if not console or not any(os.access(os.path.join(d, player), os.X_OK) for d in path):
                    continue
                name = re.sub(r"\s*[\[(][^\])]*[\])]", "", rom.stem).replace("_", " ")
                name = re.sub(r"\s+v\d[\d.]*$", "", name.strip()) or rom.stem
                cover = next((str(p) for ext in ("png", "jpg", "webp") if (p := rom.with_suffix("." + ext)).is_file()), "")
                number = switch_number(rom) if console == "Switch" else ""
                if number and int(number, 16) & 0xfff:
                    continue        # an update or an extra: the emulator adds it to its game
                card, (seconds, last) = cards.get(number, {}), played.get(number, (0, 0))
                if number:
                    cover = cover or NX + number + "/icon"
                yield {"id": "rom:" + (number or hashlib.sha1(str(rom).encode()).hexdigest()[:12]), "source": console, "name": card.get("name") or name, "minutes": seconds // 60, "last": last,
                       "run": [player, "-f", str(rom)] if player == "mgba-qt" else [player, "-f", "-g", str(rom)], "class": "", "number": number, "art": {"cover": cover, "hero": f"{NX}{number}/screen/{card['scene']}" if card.get("scene") else "", "logo": ""}}


def desktop():
    """Native games that only have a menu entry. Launchers and emulators are not games."""
    seen = set()
    for d in [home / ".local/share"] + [Path(p) for p in os.environ.get("XDG_DATA_DIRS", "/run/current-system/sw/share").split(":") if p]:
        for f in (d / "applications").glob("*.desktop"):
            if f.name in seen:
                continue
            seen.add(f.name)
            try:
                text = f.read_text(errors="replace").split("\n[Desktop Action")[0]
            except OSError:
                continue
            field = dict(re.findall(r"^([A-Za-z]+)=(.*)$", text, re.M))
            kinds = set(field.get("Categories", "").split(";"))
            if "Game" not in kinds or kinds & {"PackageManager", "Emulator", "Utility", "Settings", "Network"} or field.get("NoDisplay") == "true":
                continue
            line = field.get("Exec", "")
            if re.search(r"steam://|heroic://|lutris:|(?:^|/)(steam|heroic|lutris|protontricks|bottles)\b", line) or "heroic" in f.name:
                continue
            yield {"id": "app:" + f.stem, "source": "Native", "name": field.get("Name", f.stem), "minutes": 0, "last": 0, "icon": field.get("Icon", ""),
                   "run": ["gtk-launch", f.stem], "class": "", "art": {"cover": "", "hero": "", "logo": ""}}


NAMES = cache / "names.json"


def plain(name):
    return re.sub(r"[^a-z0-9]+", "", name.casefold())


def lookup(name):
    """Steam's number for a game of exactly this title, "" when it has none."""
    ask = "https://store.steampowered.com/api/storesearch/?cc=us&l=english&term=" + urllib.parse.quote(name)
    with urllib.request.urlopen(ask, timeout=8) as answer:
        for item in json.load(answer).get("items", []):
            if item.get("type") == "app" and plain(item["name"]) == plain(name):
                return str(item["id"])
    return ""


def borrow(games):
    """Fill the gaps of games Steam also knows."""
    names = load(NAMES, {}) or {}
    for g in games:
        app = names.get(plain(g["name"]))
        if app and not g["id"].startswith("steam:"):
            for kind, theirs in steam_art(cache, app).items():
                g["art"][kind] = g["art"].get(kind) or theirs
                g.setdefault("spare", {})[kind] = theirs
    return games


def fetch(address, most=24 << 20):
    # Some picture hosts turn Python's own name away.
    with urllib.request.urlopen(urllib.request.Request(address, headers={"User-Agent": "Mozilla/5.0"}), timeout=12) as answer:
        return answer.read(most)


def meet(g):
    """The proper name of a Switch game, and which of its official screenshots makes a scene:
    the calmest, as writing, counters and collages are all hard edges."""
    number = g["number"]
    about = json.loads(fetch(NX + number, 1 << 20))
    shots = []
    for n in range(1, min(8, int((about.get("screens") or {}).get("count", 0))) + 1):
        shot = cache / f"{number}-{n}.raw"
        try:
            shot.write_bytes(fetch(f"{NX}{number}/screen/{n}"))
            w, h, light = grey(shot, 192, 108)
            shots.append((sum(abs(light[i] - light[i + 1]) + abs(light[i] - light[i + w]) > .35 for i in range(w * (h - 1) - 1)), n))
        except (OSError, TypeError, sp.SubprocessError):
            continue
        finally:
            shot.unlink(missing_ok=True)
    return number, {"name": re.sub(r"\s*[™®©]", "", about.get("name") or "").strip(), "scene": min(shots)[1] if shots else 0}


def introduce(games):
    cards = load(SWITCH, {}) or {}

    def one(g):
        try:
            return meet(g)
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            return None     # no network, or not a game it knows: asked again next time
    with ThreadPoolExecutor(3) as pool:
        new = dict(filter(None, pool.map(one, [g for g in games if g.get("number") and g["number"] not in cards])))
    if new:
        SWITCH.write_text(json.dumps(cards | new))


def learn(games):
    names = load(NAMES, {}) or {}
    for g in games:
        key = plain(g["name"])
        if g.get("number") or g["id"].startswith("steam:") or not key or key in names or (g["art"].get("hero") and g["art"].get("logo")):
            continue
        try:
            names[key] = lookup(g["name"])
        except (OSError, ValueError, KeyError, TypeError):
            continue        # no network: asked again next time
        NAMES.write_text(json.dumps(names))


def vips(*words):
    return sp.run(["vips", *map(str, words)], capture_output=True, timeout=30, check=True)


def square(picture):
    w, h = (int(sp.run(["vipsheader", "-f", side, picture], capture_output=True, timeout=10).stdout or 0) for side in ("width", "height"))
    return w and abs(w - h) < .06 * w


def grow(picture, out):
    """A square cover made tall without cutting its title: its own reflection above and below,
    going out of focus."""
    at = lambda name: out.with_name(f"{out.stem}-{name}.v")
    steps = [at("whole"), at("tall"), at("soft"), at("mask")]
    whole, tall, soft, mask = steps
    veil = out.with_name(f"{out.stem}-veil.pgm")
    try:
        vips("thumbnail", picture, whole, 480, "--height", 480, "--size", "force")
        vips("embed", whole, tall, 0, 120, 480, 720, "--extend", "mirror")
        vips("gaussblur", tall, soft, 22)
        # Sharp inside, soft outside, over 28 rows.
        row = lambda y: round(255 * max(0, min(1, (min(y - 118, 602 - y)) / 28)))
        veil.write_bytes(b"P5 480 720 255\n" + b"".join(bytes([row(y)]) * 480 for y in range(720)))
        vips("copy", veil, mask)
        vips("ifthenelse", mask, tall, soft, out, "--blend")
    finally:
        for f in (*steps, veil):
            f.unlink(missing_ok=True)


SIZES = {"cover": "480x720", "hero": "1920x1080", "logo": "900x360>"}


def prepared(g, kind):
    """Where the sized copy of a picture lives: PNG for logos, which are cut out."""
    source = g["art"].get(kind)
    return cache / (hashlib.sha1(f"{source}:{kind}".encode()).hexdigest()[:20] + (".png" if kind == "logo" else ".jpg")) if source else None


def size(source, out, kind):
    """One sized picture from a file or an address; True when it is there."""
    raw, part = out.with_suffix(".raw"), out.with_name("part-" + out.name)
    try:
        if source.startswith("http"):
            raw.write_bytes(fetch(source))
            source = str(raw)
        if kind == "cover" and square(source):
            grow(source, part)
            source = str(part)
        crop = [] if kind == "logo" else ["--smartcrop", "attention" if kind == "hero" else "centre"]
        sp.run(["vipsthumbnail", source, "--size", SIZES[kind], *crop, "-o", str(part) + ("" if kind == "logo" else "[Q=88,strip]")], capture_output=True, timeout=30)
        if part.exists():
            os.replace(part, out)
        return out.exists()
    except (OSError, ValueError, sp.SubprocessError):
        return False
    finally:
        raw.unlink(missing_ok=True)


QUIET = cache / "quiet.json"


def grey(picture, w, h):
    """A picture as w x h values between 0 and 1. TypeError when it is not one."""
    small = picture.with_suffix(".ppm")
    try:
        sp.run(["vipsthumbnail", picture, "--size", f"{w}x{h}!", "-o", str(small)], capture_output=True, timeout=20)
        head = re.match(rb"P6\s+(?:#.*\s+)*(\d+)\s+(\d+)\s+255\s", raw := small.read_bytes())
        w, h, body = int(head[1]), int(head[2]), raw[head.end():]
    finally:
        small.unlink(missing_ok=True)
    return w, h, [(body[i] * 3 + body[i + 1] * 6 + body[i + 2]) / 2550 for i in range(0, w * h * 3, 3)]


def quiet(picture):
    """Where a title disturbs a scene least: -1 left, 0 middle, 1 right."""
    try:
        w, h, light = grey(picture, 96, 54)
    except (OSError, TypeError, sp.SubprocessError):
        return 0

    def trouble(middle):
        # Detail makes letters hard to read, and so does brightness; a face has both.
        spots = [y * w + x for y in range(int(h * .20), int(h * .54)) for x in range(int(w * (middle - .15)), int(w * (middle + .15)))]
        return statistics.fmean(2.2 * (abs(light[i] - light[i + 1]) + abs(light[i] - light[i + w])) + .55 * light[i] for i in spots)
    left, middle, right = trouble(.245), trouble(.5), trouble(.755)
    # The middle is where it belongs: left for a clear gain only.
    best = min(left, right)
    return 0 if middle < .06 or best > .66 * middle else -1 if best == left else 1


def compose(games):
    known = load(QUIET, {}) or {}
    for g in games:
        hero = prepared(g, "hero")
        if hero and hero.exists() and hero.name not in known:
            known[hero.name] = quiet(hero)
    QUIET.write_text(json.dumps(known))


def prepare(g):
    for kind in SIZES:
        out = prepared(g, kind)
        none = out and out.with_suffix(".none")
        if not out or out.exists() or (none.exists() and time.time() - none.stat().st_mtime < 7 * 86400):
            continue
        # The store's own, else Steam's.
        if not any(size(s, out, kind) for s in (g["art"][kind], g.get("spare", {}).get(kind)) if s):
            none.touch()
    return g["id"]


def library():
    ours, games = load(state, {}) or {}, {}
    for shelf in (steam, heroic, lutris, cartridges, desktop):
        try:
            for g in shelf():
                games.setdefault(g["id"], g)
        except (OSError, ValueError, KeyError, TypeError, AttributeError, sqlite3.Error) as error:
            # One store with a file it should not have must not empty the others.
            print(f"{shelf.__name__}: {error}", file=sys.stderr)
    for g in games.values():
        mine = ours.get(g["id"], {})
        # The store keeps count too, when it does; the larger is the more complete.
        g["minutes"] = max(g["minutes"], mine.get("seconds", 0) // 60)
        g["last"] = max(g["last"], mine.get("last", 0))
        g["pin"], g["hide"] = bool(mine.get("pin")), bool(mine.get("hide"))
        g["start"] = int(statistics.median(mine["starts"])) if mine.get("starts") else 0
        g["week"] = [mine.get("days", {}).get(day, 0) // 60 for day in last_days(7)]
    return sorted(borrow(list(games.values())), key=lambda g: (not g["pin"], -g["last"], g["name"].casefold()))


def last_days(n):
    """Dates, oldest first."""
    noon = time.mktime(time.localtime()[:3] + (12, 0, 0, 0, 0, -1))
    return [time.strftime("%Y-%m-%d", time.localtime(noon - 86400 * back)) for back in range(n - 1, -1, -1)]


def remember(game, change):
    """Edit what is kept about one game."""
    ours = load(state, {}) or {}
    change(ours.setdefault(game, {}))
    state.parent.mkdir(parents=True, exist_ok=True)
    part = state.with_suffix(".part")
    part.write_text(json.dumps(ours))
    os.replace(part, state)


def shown(games):
    out, places = [], load(QUIET, {}) or {}
    for g in games:
        ready = {k: str(p) if (p := prepared(g, k)) and p.exists() else "" for k in SIZES}
        out.append({k: v for k, v in g.items() if k not in ("art", "spare", "number")} | ready | {"aim": places.get(Path(ready["hero"]).name, 0)})
    return out


def main(what="list", *rest):
    cache.mkdir(parents=True, exist_ok=True)
    if what == "list":
        print(json.dumps(shown(library())))
    elif what == "art":
        introduce(library())
        learn(library())
        with ThreadPoolExecutor(4) as pool:
            for done in pool.map(prepare, library()):
                print(done, flush=True)
        compose(library())
    elif what == "played":
        def add(mine, seconds=max(0, int(rest[1]))):
            mine["seconds"] = mine.get("seconds", 0) + seconds
            mine["last"] = int(time.time())
            today, kept = last_days(1)[0], last_days(60)[0]
            days = {d: s for d, s in mine.get("days", {}).items() if d >= kept}
            mine["days"] = days | {today: days.get(today, 0) + seconds}
        remember(rest[0], add)
    elif what == "started":
        remember(rest[0], lambda mine: mine.update(starts=(mine.get("starts", []) + [int(rest[1])])[-5:]))
    elif what == "mark" and rest[1] in ("pin", "hide"):
        remember(rest[0], lambda mine: mine.update({rest[1]: not mine.get(rest[1])}))


if __name__ == "__main__":
    if sys.argv[1:2] == ["art"]:
        ctypes.CDLL(None).prctl(1, 15)
    main(*sys.argv[1:])
