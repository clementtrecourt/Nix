#!/usr/bin/env python3
"""Drive the shell from a terminal or a script.

verre progress 40 "Build"    line of light along the frame (100 = done, fail = failed)
verre run make -j8           same while a command runs, then its result
verre timer 25 | verre timer 0
verre mode focus             home, work, focus or night
verre open overview          any drawer
"""
import os
import subprocess as sp
import sys


def ipc(*args):
    return sp.run(["qs", "-c", "verre", "ipc", "call", "verre", *map(str, args)],
                  stdout=sp.DEVNULL, stderr=sp.DEVNULL).returncode


def main(args):
    match args:
        case ["progress", value, *label]:
            name = " ".join(label) or "Task"
            return ipc("progress", name, value, name)
        case ["run", command, *rest]:
            name, key = os.path.basename(command), f"run-{os.getpid()}"
            try:
                job = sp.Popen([command, *rest])
            except OSError as error:
                print(error, file=sys.stderr)
                return 127
            code = None
            while code is None:
                # Repeated: the shell drops a job that stops reporting.
                ipc("progress", key, "run", name)
                try:
                    code = job.wait(60)
                except sp.TimeoutExpired:
                    pass
                except KeyboardInterrupt:
                    code = job.wait()
            ipc("progress", key, "fail" if code else 100, name)
            return code
        case ["timer", minutes] if minutes.isdigit():
            return ipc("timer", minutes)
        case ["mode", name]:
            return ipc("mode", name)
        case ["open", name]:
            return ipc("open", name)
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
