#!/usr/bin/env python3
"""Print the T3 Code threads at work as one JSON line each time they change.

~/.config/verre/agents.json holds {"url", "token"} of the relay on the T3 server; without
it there is nothing to show and nothing to do."""
import ctypes
import json
import os
import sys
import time
import urllib.request
from pathlib import Path


def main():
    try:
        conf = json.loads((Path.home() / ".config/verre/agents.json").read_text())
    except OSError:
        return
    ask = urllib.request.Request(conf["url"], headers={"Authorization": "Bearer " + conf["token"]})
    before, missed = None, 0
    while True:
        try:
            with urllib.request.urlopen(ask, timeout=4) as answer:
                now, missed = json.dumps(json.load(answer)), 0
        except (OSError, ValueError):
            missed += 1
            # A few lost answers are the network; more, and the picture is no longer true.
            now = before if missed < 4 else "[]"
        if now is not None and now != before:
            before = now
            print(now, flush=True)
        time.sleep(3 if missed < 4 else 20)


if __name__ == "__main__":
    if sys.argv[1:2] in ([], ["watch"], ["inbox"], ["sleepwatch"]):
        # PDEATHSIG: a helper must not outlive the shell that started it.
        ctypes.CDLL(None).prctl(1, 15)
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
