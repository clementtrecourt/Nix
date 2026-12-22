#!/usr/bin/env python3
"""One sentence carried out on the windows, understood by the relay of ~/.config/verre/agents.json.

wish    {"text", "apps": {name: command}} on stdin
undo    AT                                the windows back as before that wish

A wish can only do what `act` knows. It never closes anything, and window titles stay here."""
import json
import shlex
import subprocess as sp
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import history


def relay(path, value):
    conf = json.loads((Path.home() / ".config/verre/agents.json").read_text())
    ask = urllib.request.Request(conf["url"].rsplit("/", 1)[0] + path, json.dumps(value).encode(),
                                 {"Authorization": "Bearer " + conf["token"], "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(ask, timeout=25) as answer:
            return json.load(answer)
    except urllib.error.HTTPError as error:
        raise OSError(json.loads(error.read() or b"{}").get("error", "No answer")) from error


def hypr(lua):
    sp.run(["hyprctl", "eval", lua], stdout=sp.DEVNULL, timeout=5)


def lua(text):
    return json.dumps(str(text), ensure_ascii=False)


def shown():
    return json.loads(sp.check_output(["hyprctl", "activeworkspace", "-j"], timeout=5))["id"]


def wish(ask):
    clients = [c for c in history.clients() if c["mapped"] and c["class"]]
    ids = {f"w{i + 1}": c["address"] for i, c in enumerate(clients)}
    # Only those of the hidden workspace have no number: they are in the frame.
    windows = [{"id": k, "app": c["class"], "workspace": c["workspace"]["id"] if c["workspace"]["id"] > 0 else "in the frame", "active": c["focusHistoryID"] == 0}
               for k, c in zip(ids, clients)]
    apps = {name.casefold(): command for name, command in ask.get("apps", {}).items()}
    plan = relay("/wish", {"text": ask["text"], "windows": windows, "workspace": shown(), "apps": list(ask.get("apps", {}))})
    before = {"at": int(time.time()), "windows": history.note()}
    shell, done = [], 0

    def window(name):
        return ids.get(str(name)) or ids.get(str(name).casefold())

    for a in plan["do"]:
        w = window(a.get("move") or a.get("side") or a.get("focus") or a.get("float") or a.get("full") or a.get("sink") or "")
        n = a.get("workspace", a.get("go"))
        n = n if isinstance(n, int) and 0 < n < 100 else None
        at = f'window = "address:{w}"'
        if "open" in a:
            command = apps.get(str(a["open"]).casefold())
            if not command:
                continue
            here = {c["address"] for c in history.clients()}
            hypr(f'hl.dispatch(hl.dsp.exec_cmd({lua(shlex.join(command))}, {{ workspace = "{n or shown()} silent" }}))')
            # Later steps may place it: wait for its window.
            until = time.monotonic() + 9
            while time.monotonic() < until:
                new = [c for c in history.clients() if c["address"] not in here and c["mapped"]]
                if new:
                    ids["new:" + str(a["open"]).casefold()] = new[0]["address"]
                    time.sleep(.25)
                    break
                time.sleep(.12)
        elif "move" in a and w and n:
            hypr(f"hl.dispatch(hl.dsp.window.move({{ {at}, workspace = {n}, follow = false }}))")
        elif "side" in a and w and a.get("to") in ("left", "right", "up", "down"):
            hypr(f'hl.dispatch(hl.dsp.window.move({{ {at}, direction = "{a["to"]}" }}))')
        elif "focus" in a and w:
            hypr(f"hl.dispatch(hl.dsp.focus({{ {at} }}))")
        elif "float" in a and w:
            hypr(f'hl.dispatch(hl.dsp.window.float({{ {at}, action = "{"disable" if a.get("on") is False else "enable"}" }}))')
        elif "full" in a and w:
            hypr(f'hl.dispatch(hl.dsp.focus({{ {at} }})); hl.dispatch(hl.dsp.window.fullscreen({{ mode = "maximized" }}))')
        elif "sink" in a and w:
            hypr(f'hl.dispatch(hl.dsp.window.move({{ {at}, workspace = "special:verre", follow = false }}))')
        elif "go" in a and n:
            hypr(f"hl.dispatch(hl.dsp.focus({{ workspace = {n} }}))")
        elif "back" in a:
            notes = [x for x in history.day() if time.strftime("%H:%M", time.localtime(x["at"])) <= str(a["back"])]
            if not notes:
                continue
            history.back(notes[-1]["at"])
        elif a.get("mode") in ("home", "work", "focus", "night"):
            shell.append(["mode", a["mode"]])
        elif isinstance(a.get("timer"), int) and 0 < a["timer"] < 600:
            shell.append(["timer", a["timer"]])
        else:
            continue
        done += 1
    undo = 0
    if done > len(shell):
        undo = before["at"]
        history.folder.mkdir(parents=True, exist_ok=True)
        (history.folder / "undo.json").write_text(json.dumps(before))
        (history.folder / "undo.json").chmod(0o600)
    return {"say": plan["say"] or "Done", "done": done, "undo": undo, "shell": shell}


def undo(at):
    before = json.loads((history.folder / "undo.json").read_text())
    if before["at"] == at:
        history.restore(before)


if __name__ == "__main__":
    try:
        what = sys.argv[1]
        if what == "undo":
            undo(int(sys.argv[2]))
        else:
            print(json.dumps(wish(json.load(sys.stdin))))
    except (OSError, ValueError, KeyError, sp.SubprocessError) as error:
        print(json.dumps({"error": str(error)[:120] or "No answer"}))
