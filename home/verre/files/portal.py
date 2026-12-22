#!/usr/bin/env python3
"""Every program's "Open a file" and "Save as", in the file window (org.freedesktop.impl.portal.FileChooser).

The window is asked through its ipc and answers with a small file. Should it not show within a few
seconds, or die, the GTK dialog is asked the same question: a program must always get its file."""
import asyncio
import json
import mimetypes
import os
import sys
import tempfile
from pathlib import Path
from urllib.parse import quote

from dbus_fast import BusType, Message, MessageType, Variant
from dbus_fast.aio import MessageBus
from dbus_fast.service import ServiceInterface, method

NAME = "org.freedesktop.impl.portal.desktop.verre"
GTK = "org.freedesktop.impl.portal.desktop.gtk"
PATH = "/org/freedesktop/portal/desktop"
CHOOSER = "org.freedesktop.impl.portal.FileChooser"
here = Path(__file__).parent
room = Path(os.environ["XDG_RUNTIME_DIR"]) / "verre-choose"
PATIENCE = float(os.environ.get("VERRE_PATIENCE", 4))


def text(raw):
    """Paths come as bytes that end in a zero."""
    return bytes(raw).rstrip(b"\0").decode(errors="surrogateescape")


def globs(rules):
    """Patterns for a filter given as patterns and media types."""
    out = []
    for kind, what in rules:
        if kind == 0:
            out.append(what)
        elif what in ("*/*", "application/octet-stream"):
            out.append("*")
        elif what.endswith("/*"):
            out += sorted("*" + ext for ext, mime in mimetypes.types_map.items() if mime.startswith(what[:-1]))
        else:
            out += ["*" + ext for ext in mimetypes.guess_all_extensions(what)] or ["*"]
    return out


def question(kind, title, options):
    o = {k: v.value for k, v in options.items()}
    filters = [{"name": name, "globs": globs(rules)} for name, rules in o.get("filters", [])]
    now = o.get("current_filter")
    at = next((i for i, (name, _) in enumerate(o.get("filters", [])) if now and name == now[0]), 0)
    if now and not filters:
        filters = [{"name": now[0], "globs": globs(now[1])}]
    ask = {"kind": kind, "title": title, "accept": o.get("accept_label", "").replace("_", ""), "multiple": bool(o.get("multiple")), "directory": bool(o.get("directory")),
           "filters": filters, "filter": at, "folder": text(o["current_folder"]) if "current_folder" in o else "", "name": o.get("current_name", "")}
    if "current_file" in o:
        was = Path(text(o["current_file"]))
        ask |= {"folder": str(was.parent), "name": was.name}
    if kind == "files":
        ask["names"] = [text(f) for f in o.get("files", [])]
    return ask


class Closed(ServiceInterface):
    """The program gave up: its window goes."""

    def __init__(self, gone):
        super().__init__("org.freedesktop.impl.portal.Request")
        self.gone = gone

    @method()
    def Close(self):
        self.gone.set()


async def run(*command):
    p = await asyncio.create_subprocess_exec(*command, stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
    try:
        out, _ = await asyncio.wait_for(p.communicate(), 3)
        return p.returncode, out.decode(errors="replace")
    except asyncio.TimeoutError:
        p.kill()
        return 1, ""


async def window(ask, gone):
    """What was chosen, [] when nothing, None when there is no window to choose in."""
    room.mkdir(mode=0o700, exist_ok=True)
    note = Path(tempfile.mkdtemp(dir=room))
    try:
        (note / "ask.json").write_text(json.dumps(ask))
        await run("sh", str(here / "open.sh"), "--choose", str(note))
        for _ in range(int(PATIENCE / .05)):
            if (note / "shown").exists() or gone.is_set():
                break
            await asyncio.sleep(.05)
        else:
            return None
        checked = 0
        while not (note / "answer.json").exists():
            if gone.is_set():
                await run("sh", str(here / "open.sh"), "--drop", str(note))
                return []
            await asyncio.sleep(.05)
            checked += 1
            if checked % 40 == 0 and not os.path.exists("/proc/" + (note / "shown").read_text().strip()):
                return None             # it died with the question open
        return json.loads((note / "answer.json").read_text())
    finally:
        for f in note.iterdir():
            f.unlink()
        note.rmdir()


class Chooser(ServiceInterface):
    def __init__(self, bus):
        super().__init__(CHOOSER)
        self.bus = bus

    async def ask(self, member, kind, handle, app, parent, title, options):
        gone, request = asyncio.Event(), None
        try:
            request = Closed(gone)
            self.bus.export(handle, request)
        except ValueError:
            request = None
        try:
            try:
                ask = question(kind, title, options)
                got = await window(ask, gone)
            except Exception as error:
                print("verre:", repr(error), file=sys.stderr, flush=True)
                got = None
            if got is None:
                print("verre: no window, asking the GTK dialog", file=sys.stderr, flush=True)
                if request:
                    self.bus.unexport(handle, request)
                    request = None
                reply = await self.bus.call(Message(destination=GTK, path=PATH, interface=CHOOSER, member=member, signature="osssa{sv}", body=[handle, app, parent, title, options]))
                return reply.body if reply.message_type == MessageType.METHOD_RETURN else [2, {}]
            if not got:
                return [1, {}]
            out = {"uris": Variant("as", ["file://" + quote(os.fsencode(p)) for p in got["paths"]])}
            if kind == "open":
                out["writable"] = Variant("b", True)
            if "filters" in options and options["filters"].value:
                out["current_filter"] = Variant("(sa(us))", options["filters"].value[got.get("filter", 0)])
            if "choices" in options:            # what the program would have ticked by default
                out["choices"] = Variant("a(ss)", [[c[0], c[3] or (c[2][0][0] if c[2] else "false")] for c in options["choices"].value])
            return [0, out]
        finally:
            if request:
                self.bus.unexport(handle, request)

    @method()
    async def OpenFile(self, handle: "o", app_id: "s", parent_window: "s", title: "s", options: "a{sv}") -> "ua{sv}":  # noqa: F722
        return await self.ask("OpenFile", "open", handle, app_id, parent_window, title, options)

    @method()
    async def SaveFile(self, handle: "o", app_id: "s", parent_window: "s", title: "s", options: "a{sv}") -> "ua{sv}":  # noqa: F722
        return await self.ask("SaveFile", "save", handle, app_id, parent_window, title, options)

    @method()
    async def SaveFiles(self, handle: "o", app_id: "s", parent_window: "s", title: "s", options: "a{sv}") -> "ua{sv}":  # noqa: F722
        return await self.ask("SaveFiles", "files", handle, app_id, parent_window, title, options)


async def main():
    mimetypes.init()
    bus = await MessageBus(bus_type=BusType.SESSION).connect()
    bus.export(PATH, Chooser(bus))
    await bus.request_name(NAME)
    await bus.wait_for_disconnect()


if __name__ == "__main__":
    asyncio.run(main())
