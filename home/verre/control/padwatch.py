#!/usr/bin/env python3
"""Print "pad" when a game controller is used (at most every 5 s).

Compositors reset their idle timers on keyboard and pointer events only: someone playing
with a controller looks idle. Buttons count, and sticks or triggers once they move by a
sixth of their range, so a drifting stick on a forgotten controller does not count.

Also prints "guide" for the PS or Xbox button. After "listen" on its input, and until "ignore",
it holds the controllers for itself and prints what is pressed: south east north west, l1 r1,
start select, up down left right (repeated while held).
"""
import ctypes
import fcntl
import glob
import os
import select
import struct
import sys
import time

EVENT = struct.Struct("llHHi")
KEY, ABS = 1, 3
GUIDE = 0x13c
NAMES = {0x130: "south", 0x131: "east", 0x133: "north", 0x134: "west", 0x136: "l1", 0x137: "r1", 0x13a: "select", 0x13b: "start"}
GRAB = 0x40044590


def bits(words):
    value = 0
    for word in words.split():
        value = value << 64 | int(word, 16)
    return value


def is_pad(words):
    """BTN_JOYSTICK..BTN_THUMBR: joysticks and gamepads, not their touchpad or motion nodes."""
    return bool(bits(words) >> 0x120 & 0x1ffff)


def span(fd, axis):
    """Range of an axis (EVIOCGABS)."""
    try:
        info = fcntl.ioctl(fd, 0x80184540 + axis, bytes(24))
        low, high = struct.unpack("6i", info)[1:3]
        return max(1, high - low)
    except OSError:
        return 1


def middle(fd, axis):
    try:
        low, high = struct.unpack("6i", fcntl.ioctl(fd, 0x80184540 + axis, bytes(24)))[1:3]
        return (low + high) / 2
    except OSError:
        return 0


class Pad:
    def __init__(self, spans, middles=lambda axis: 0):
        self.spans, self.last, self.middles = spans, {}, middles
        self.held = {}      # axis pair -> direction

    def pressed(self, data):
        """Names of what was pressed or pushed, oldest first."""
        out = []
        for _, _, kind, code, value in EVENT.iter_unpack(data[:len(data) // EVENT.size * EVENT.size]):
            if kind == KEY and value == 1:
                if code == GUIDE:
                    out.append("guide")
                elif code in NAMES:
                    out.append(NAMES[code])
            elif kind == ABS and code in (0, 1, 0x10, 0x11):
                # Hat: -1 0 1. Stick: past half way, and back under a third to let go.
                push = value if code >= 0x10 else (value - self.middles(code)) / max(1, self.spans(code) / 2)
                was = self.held.get(code)
                now = was if was and abs(push) > .33 and (push > 0) == (was in ("right", "down")) else None
                if abs(push) > .55:
                    now = ("left", "right")[push > 0] if code in (0, 0x10) else ("up", "down")[push > 0]
                self.held[code] = now
                if now and now != was:
                    out.append(now)
        return out

    def used(self, data):
        hit = False
        for _, _, kind, code, value in EVENT.iter_unpack(data[:len(data) // EVENT.size * EVENT.size]):
            if kind == KEY:
                hit = True
            elif kind == ABS:
                before = self.last.setdefault(code, value)
                if abs(value - before) * 6 >= self.spans(code):
                    self.last[code] = value
                    hit = True
        return hit


def hold(fd, on):
    """Keep the presses meant for the shell from the game behind it."""
    try:
        fcntl.ioctl(fd, GRAB, on)
    except OSError:
        pass


def main():
    pads, told, scan, listening, again = {}, 0, 0, False, 0
    talk = sys.stdin.fileno()
    os.set_blocking(talk, False)
    ears = [talk]
    while True:
        now = time.monotonic()
        if now >= scan:
            scan = now + 5
            known = {p[0] for p in pads.values()}
            for node in glob.glob("/sys/class/input/event*"):
                path = "/dev/input/" + os.path.basename(node)
                if path in known:
                    continue
                try:
                    with open(node + "/device/capabilities/key") as f:
                        if not is_pad(f.read()):
                            continue
                    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
                except OSError:
                    continue
                pads[fd] = (path, Pad(lambda axis, fd=fd: span(fd, axis), lambda axis, fd=fd: middle(fd, axis)))
                if listening:
                    hold(fd, 1)
        pushed = [d for _, pad in pads.values() for d in pad.held.values() if d] if listening else []
        due = min(scan, again) if pushed else scan
        ready = select.select([*pads, *ears], [], [], max(0, due - now))[0]
        if pushed and time.monotonic() >= again:
            print(pushed[0], flush=True)
            again = time.monotonic() + .13
        for fd in ready:
            if fd == talk:
                try:
                    said = os.read(talk, 4096)
                except BlockingIOError:
                    continue
                if not said:
                    ears.clear()
                for word in said.decode(errors="ignore").split():
                    listening = word == "listen"
                    for pad in pads:
                        hold(pad, int(listening))
                continue
            try:
                data = os.read(fd, EVENT.size * 64)
            except BlockingIOError:
                continue
            except OSError:
                data = b""
            if not data:
                os.close(fd)
                del pads[fd]
                continue
            for name in pads[fd][1].pressed(data):
                if listening or name == "guide":
                    print(name, flush=True)
                    again = time.monotonic() + .38
            if pads[fd][1].used(data) and time.monotonic() - told > 5:
                told = time.monotonic()
                print("pad", flush=True)


if __name__ == "__main__":
    if sys.argv[1:2] in ([], ["watch"], ["inbox"], ["sleepwatch"]):
        # PDEATHSIG: a helper must not outlive the shell that started it.
        ctypes.CDLL(None).prctl(1, 15)
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
