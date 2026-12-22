"""python3 -m unittest test_hands: what would cost someone their files."""
import os
import tempfile
import unittest
from pathlib import Path

room = tempfile.TemporaryDirectory()
os.environ.update(HOME=room.name, XDG_DATA_HOME=room.name + "/share", XDG_STATE_HOME=room.name + "/state", XDG_CACHE_HOME=room.name + "/cache")
import hands  # noqa: E402  (after HOME)


class Case(unittest.TestCase):
    def setUp(self):
        self.d = Path(tempfile.mkdtemp(dir=room.name))
        self.a, self.b = self.d / "a", self.d / "b"
        self.a.mkdir()
        self.b.mkdir()
        hands.past.clear()
        self.job = hands.Job("t", "")
        hands.say = lambda **k: None

    def do(self, what, **r):
        return hands.act(what, r, self.job)

    def tree(self, top):
        return {str(p.relative_to(top)): p.read_bytes() if p.is_file() else None for p in Path(top).rglob("*")}

    def test_copy_and_move_never_replace(self):
        for verb in ("copy", "move"):
            (self.a / "x.txt").write_text("new")
            (self.b / "x.txt").write_text("old")
            got = self.do(verb, paths=[str(self.a / "x.txt")], into=str(self.b))
            self.assertEqual((self.b / "x.txt").read_text(), "old")
            self.assertEqual(Path(got["made"][0]).read_text(), "new")

    def test_rename_never_replaces(self):
        (self.a / "x").write_text("x")
        (self.a / "y").write_text("y")
        with self.assertRaises(FileExistsError):
            self.do("rename", path=str(self.a / "x"), name="y")
        self.assertEqual((self.a / "y").read_text(), "y")
        for bad in ("", "..", "../out", "a/b"):
            with self.assertRaises(ValueError):
                self.do("rename", path=str(self.a / "x"), name=bad)

    def test_every_change_undone(self):
        (self.a / "sub").mkdir()
        (self.a / "sub/deep.txt").write_text("deep")
        (self.a / "odd %41 #é\n.txt").write_text("odd")
        (self.a / "lnk").symlink_to("nowhere")
        before = self.tree(self.d)
        every = [str(p) for p in self.a.iterdir()]
        for what, r in (("copy", {"paths": every, "into": str(self.b)}), ("move", {"paths": every, "into": str(self.b)}), ("trash", {"paths": every}),
                        ("rename", {"path": every[0], "name": "other"}), ("folder", {"into": str(self.b), "name": "n"}), ("file", {"into": str(self.b), "name": "f"}), ("pack", {"paths": [str(self.a / "sub")]})):
            got = self.do(what, **r)
            self.assertFalse(got.get("problem"), (what, got))
            self.assertNotEqual(self.tree(self.d), before, what)
            self.do("undo")
            self.assertEqual(self.tree(self.d), before, what)
            self.assertTrue((self.a / "lnk").is_symlink())

    def test_undo_does_not_replace_either(self):
        (self.a / "x").write_text("mine")
        self.do("trash", paths=[str(self.a / "x")])
        (self.a / "x").write_text("newer")
        self.do("undo")
        self.assertEqual((self.a / "x").read_text(), "newer")
        self.assertEqual((self.a / "x 2").read_text(), "mine")

    def test_folder_not_into_itself(self):
        (self.a / "in").mkdir()
        (self.a / "f").write_text("f")
        before = self.tree(self.d)
        for verb in ("copy", "move"):
            self.assertIn("itself", self.do(verb, paths=[str(self.a)], into=str(self.a / "in"))["problem"])
        self.assertEqual(self.tree(self.d), before)

    @unittest.skipIf(os.stat("/dev/shm").st_dev == os.stat(room.name).st_dev, "needs a second disk")
    def test_across_disks(self):
        with tempfile.TemporaryDirectory(dir="/dev/shm") as other:
            (self.a / "big").mkdir()
            (self.a / "big/f").write_bytes(os.urandom(9 << 20))
            want = self.tree(self.a)
            self.do("move", paths=[str(self.a / "big")], into=other)
            self.assertEqual((self.tree(other), self.tree(self.a)), (want, {}))
            self.do("undo")
            self.assertEqual((self.tree(other), self.tree(self.a)), ({}, want))
            # Stopped half way: the source is whole and nothing is left behind.
            self.job.stop = True
            got = self.do("move", paths=[str(self.a / "big")], into=other)
            self.assertEqual((got["problem"], self.tree(other), self.tree(self.a)), ("Stopped", {}, want))

    def test_a_copy_that_fails_leaves_nothing(self):
        (self.a / "d").mkdir()
        (self.a / "d/ok").write_text("ok")
        (self.a / "d/shut").write_text("no")
        (self.a / "d/shut").chmod(0)
        if os.access(self.a / "d/shut", os.R_OK):
            self.skipTest("root reads everything")
        self.assertTrue(self.do("copy", paths=[str(self.a / "d")], into=str(self.b))["problem"])
        self.assertEqual(self.tree(self.b), {})
        self.assertEqual((self.a / "d/ok").read_text(), "ok")

    def test_someone_elses_folder_survives_a_collision(self):
        (self.a / "d").mkdir()
        (self.b / "d").mkdir()
        (self.b / "d/theirs").write_text("t")
        with self.assertRaises(FileExistsError):
            hands.copy_whole(str(self.a / "d"), str(self.b / "d"), self.job)
        self.assertEqual((self.b / "d/theirs").read_text(), "t")

    def test_what_cannot_be_copied_is_not_lost(self):
        with tempfile.TemporaryDirectory(dir="/dev/shm") as other:
            (self.a / "d").mkdir()
            os.mkfifo(self.a / "d/pipe")
            self.assertTrue(self.do("move", paths=[str(self.a / "d")], into=other)["problem"] or os.stat(other).st_dev == os.stat(self.a).st_dev)
            self.assertTrue((self.a / "d/pipe").exists() or (Path(other) / "d/pipe").exists())

    def test_trash_twice_and_empty(self):
        for n in "12":
            (self.a / "x").write_text(n)
            self.do("trash", paths=[str(self.a / "x")])
        mine = [t for t in hands.trashed() if t["was"] == str(self.a / "x")]
        self.assertEqual(sorted(Path(t["path"]).read_text() for t in mine), ["1", "2"])
        (self.a / "stays").write_text("s")
        self.do("empty")
        self.assertEqual(hands.trashed(), [])
        self.assertEqual((self.a / "stays").read_text(), "s")

    def test_empty_does_not_follow_links(self):
        (self.b / "precious").write_text("p")
        (self.a / "l").symlink_to(self.b)
        self.do("trash", paths=[str(self.a / "l")])
        self.do("empty")
        self.assertEqual((self.b / "precious").read_text(), "p")

    def test_archives_stay_inside(self):
        import io
        import tarfile
        with tarfile.open(self.a / "evil.tar", "w") as t:
            i = tarfile.TarInfo("../../escaped")
            i.size = 1
            t.addfile(i, io.BytesIO(b"x"))
        with self.assertRaises(Exception):
            self.do("unpack", path=str(self.a / "evil.tar"))
        self.assertEqual(sorted(p.name for p in self.d.rglob("*")), ["a", "b", "evil.tar"])
        (self.a / "s").mkdir()
        (self.a / "s/f").write_text("f")
        out = self.do("pack", paths=[str(self.a / "s")])["made"][0]
        self.assertEqual((Path(self.do("unpack", path=out)["made"][0]) / "f").read_text(), "f")
        self.assertEqual((self.a / "s/f").read_text(), "f")

    def test_a_file_cannot_draw_in_its_preview(self):
        self.assertNotIn("<img", hands.coloured("\x1b[38;2;1;2;3m<img src=/x>\x1b[0m"))

    def test_free_name(self):
        for n in ("x.tar.gz", "x 2.tar.gz", ".hid"):
            (self.a / n).touch()
        self.assertEqual([hands.free_name(self.a / n).name for n in ("x.tar.gz", ".hid", "new")], ["x 3.tar.gz", ".hid 2", "new"])


if __name__ == "__main__":
    unittest.main()
