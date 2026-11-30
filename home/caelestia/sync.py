"""Synchronise versioned Caelestia preferences with the shell's writable files."""

import argparse
import fcntl
import hashlib
import json
import subprocess
from pathlib import Path
import tempfile

CONFIG_FILES = (
    "shell.json", "shell-tokens.json", "cli.json", "hypr-vars.lua",
    "hypr-user.lua", "lock-greeting.json", "assets/bottom-texts.txt",
)
STATE_FILES = ("scheme.json", "equalizer.json", "monitors.json", "wallpaper/path.txt")
PRIVATE_FIELDS = {"aiapikey", "apikey", "accesstoken", "refreshtoken", "clientsecret", "password"}


def atomic_write(path, contents):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
        temp_path = Path(temp.name)
        try:
            temp.write(contents)
            temp.flush()
            temp_path.replace(path)
        finally:
            temp_path.unlink(missing_ok=True)


def json_bytes(value):
    return (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode()


def private_key(key):
    return key.lower().replace("_", "").replace("-", "") in PRIVATE_FIELDS


def public(value):
    if isinstance(value, dict):
        return {key: public(item) for key, item in value.items() if not private_key(key)}
    if isinstance(value, list):
        return [public(item) for item in value]
    return value


def retain_private(incoming, current):
    if isinstance(incoming, dict) and isinstance(current, dict):
        result = {key: retain_private(item, current.get(key)) for key, item in incoming.items()}
        result.update({key: item for key, item in current.items() if private_key(key)})
        for key in current.keys() - incoming.keys():
            child = current[key]
            if key not in result and isinstance(child, dict) and child != public(child):
                result[key] = retain_private({}, child)
        return result
    if isinstance(incoming, list) and isinstance(current, list) and current != public(current):
        if incoming != public(current):
            raise ValueError("credentials in a modified list must be reconciled locally")
        return current
    return incoming


def read_preferences(path, relative):
    if not path.is_file():
        return None
    if path.suffix == ".json":
        return json_bytes(public(json.loads(path.read_bytes())))
    if relative == "state/wallpaper/path.txt":
        value = path.read_text().strip()
        if value.startswith(str(Path.home()) + "/"):
            value = "~/" + value.removeprefix(str(Path.home()) + "/")
        return (value + "\n").encode()
    return path.read_bytes()


def write_live(path, relative, contents):
    if path.suffix == ".json" and path.is_file():
        contents = json_bytes(retain_private(json.loads(contents), json.loads(path.read_bytes())))
    if relative == "state/wallpaper/path.txt":
        image = Path(contents.decode().strip()).expanduser()
        if not image.is_file():
            raise ValueError(f"wallpaper missing: {image}")
        contents = str(image).encode()
        atomic_write(path, contents)
        link = path.with_name("current")
        if link.is_symlink() or not link.exists():
            link.unlink(missing_ok=True)
            link.symlink_to(image)
        return
    atomic_write(path, contents)


def sync(repository, config, state, direction, cli):
    sync_dir = state.parent / "caelestia-config-sync"
    sync_dir.mkdir(parents=True, exist_ok=True)
    with (sync_dir / "lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        ledger = sync_dir / "baseline.json"
        baseline = json.loads(ledger.read_bytes()) if ledger.exists() else {}
        previous = baseline.copy()
        monitor_files = {
            path.relative_to(root).as_posix()
            for root in (config, repository / "config")
            for pattern in ("monitors/*/shell.json", "monitors/*/shell-tokens.json")
            for path in root.glob(pattern)
        }
        pairs = {
            **{f"config/{name}": config / name for name in (*CONFIG_FILES, *sorted(monitor_files))},
            **{f"state/{name}": state / name for name in STATE_FILES},
        }
        failed = False
        refresh_palette = False
        for relative, live_path in pairs.items():
            repo_path = repository / relative
            try:
                live = read_preferences(live_path, relative)
                saved = read_preferences(repo_path, relative)
                if direction == "seed":
                    if live is None and saved is not None:
                        if relative == "state/wallpaper/path.txt" and not Path(saved.decode().strip()).expanduser().is_file():
                            continue
                        write_live(live_path, relative, saved)
                        result = saved
                    elif live == saved:
                        result = live
                    else:
                        continue
                elif live == saved:
                    result = live
                elif direction == "live" or (direction == "auto" and saved is None):
                    if live is None:
                        continue
                    atomic_write(repo_path, live)
                    result = live
                elif direction == "repo" or (direction == "auto" and live is None):
                    if saved is None:
                        continue
                    write_live(live_path, relative, saved)
                    result = saved
                else:
                    live_hash = hashlib.sha256(live).hexdigest()
                    repo_hash = hashlib.sha256(saved).hexdigest()
                    if repo_hash == baseline.get(relative):
                        atomic_write(repo_path, live)
                        result = live
                    elif live_hash == baseline.get(relative):
                        write_live(live_path, relative, saved)
                        result = saved
                    else:
                        raise ValueError("both copies changed; use --from live or --from repo to resolve")
                if live != result and relative in ("state/scheme.json", "config/cli.json"):
                    refresh_palette = True
                if result is not None:
                    baseline[relative] = hashlib.sha256(result).hexdigest()
            except (OSError, ValueError) as error:
                print(f"{relative}: {error}", flush=True)
                failed = True
        if baseline != previous:
            atomic_write(ledger, json_bytes(baseline))
        generated = config.parent / "hypr/scheme/current.lua"
        if cli and direction != "seed" and (refresh_palette or not generated.is_file()) and (state / "scheme.json").is_file():
            mode = json.loads((state / "scheme.json").read_bytes())["mode"]
            subprocess.run([cli, "scheme", "set", "--mode", mode], check=True)
        return failed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repository", type=Path)
    parser.add_argument("config", type=Path)
    parser.add_argument("state", type=Path)
    parser.add_argument("--from", dest="direction", choices=("auto", "repo", "live", "seed"), default="auto")
    parser.add_argument("--apply-with")
    args = parser.parse_args()
    return sync(args.repository, args.config, args.state, args.direction, args.apply_with)


if __name__ == "__main__":
    raise SystemExit(main())
