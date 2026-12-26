"""Offline regression tests. No source builds or repository writes."""
import hashlib
import io
import os
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest.mock import patch

import update


class Updates(unittest.TestCase):
    def test_release_order(self):
        self.assertGreater(update.key("9.10"), update.key("9.9"))
        self.assertGreater(update.key("3.8a"), update.key("3.8"))
        self.assertGreater(update.key("4.99.8"), update.key("4.99.7.axon2"))
        for version in ("latest", "1.2-rc1", "1.2;id", "../2.3"):
            with self.assertRaises(ValueError):
                update.key(version)

    def test_tmux_does_not_change_libevent(self):
        text = update.recipe("tmux").read_text()
        version = update.field(text, "tmux_url").split("/")[-2]
        result = update.replace_version(text, dict(name="tmux", old=version, version="42.0"))
        self.assertIn("/42.0/tmux-42.0.tar.gz", result)
        self.assertEqual(update.field(result, "libevent_url"), update.field(text, "libevent_url"))

    def test_package_revision_is_local(self):
        text = 'version="4.99.7.axon2"\nsource_url="https://example.org/4.99.7.tar.gz"'
        result = update.replace_version(text, dict(name="lsof", old="4.99.7.axon2", version="4.99.8"))
        self.assertEqual(update.field(result, "version"), "4.99.8")
        self.assertEqual(update.field(result, "source_url"), "https://example.org/4.99.8.tar.gz")

    def test_sqlite_preserves_helper_pin(self):
        text = ('2026/sqlite-src-3530400.zip sqlite-3.53.4-x86_64.tar.gz '
                'version-3.53.4/ext/misc/dbdump.c')
        result = update.replace_version(text, dict(name="sqlite", old="3.53.4", version="3.55.0",
                                                   year="2027", code="3550000"))
        self.assertIn("2027/sqlite-src-3550000.zip", result)
        self.assertIn("sqlite-3.55.0-x86_64.tar.gz", result)
        self.assertIn("version-3.53.4/ext/misc/dbdump.c", result)

    def test_bash_patch_count(self):
        text = update.recipe("bash").read_text()
        level = int(update.field(text, "output").split("bash-5.3.")[1].split("-")[0])
        result = update.replace_version(text, dict(name="bash", old=f"5.3.{level}",
                                                   version=f"5.3.{level+1}", patches=["a"*64]))
        self.assertIn("a"*64, result)
        self.assertIn(f"seq 1 {level+1}", result)
        self.assertIn(f"PATCHLEVEL {level+1}$", result)

    @patch("update.download", return_value=b'<a href="lua-5.4.10.tar.gz"><a href="lua-5.5.0.tar.gz">')
    def test_lua_abi(self, _):
        self.assertEqual(update.latest("lua"), "5.4.10")

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)

    def archive(self, member):
        path = self.tmp / "incoming/fd-2.0-x86_64.tar.gz"
        path.parent.mkdir(parents=True)
        with tarfile.open(path, "w:gz") as tar:
            info = tarfile.TarInfo(member)
            info.size = 3
            tar.addfile(info, io.BytesIO(b"abc"))
        return path

    def test_unsafe_archive(self):
        with self.assertRaises(ValueError):
            update.validate(self.archive("usr/../.INSTALL"))

    @patch.dict(os.environ, BUILD_RESULT="success")
    def test_missing_successful_build(self):
        with self.assertRaises(FileNotFoundError):
            update.publish([dict(name="fd", old="1.0", version="2.0")])

    @patch.dict(os.environ, BUILD_RESULT="failure")
    def test_partial_publish(self):
        self.addCleanup(os.chdir, Path.cwd())
        os.chdir(self.tmp)
        Path("pkgs").mkdir()
        Path("pkgs/fd-1.0-x86_64.tar.gz").touch()
        other = "ascension-kernel|1|1|url|kernel||sha\n"
        update.INDEX.write_text("fd|1.0|3|https://host/fd-1.0-x86_64.tar.gz|Find|dep\n" + other)
        data = self.archive("usr/bin/fd").read_bytes()
        update.publish([dict(name=name, old="1.0", version="2.0", pinned=True)
                        for name in ("fd", "lua")])
        expected = f"fd|2.0|{len(data)}|https://host/fd-2.0-x86_64.tar.gz|Find|dep|"
        self.assertEqual(update.INDEX.read_text(), expected + hashlib.sha256(data).hexdigest() + "\n" + other)
        self.assertEqual(Path("pkgs/fd-2.0-x86_64.tar.gz").read_bytes(), data)
        self.assertFalse(Path("pkgs/fd-1.0-x86_64.tar.gz").exists())


if __name__ == "__main__":
    unittest.main()
