# -*- coding: utf-8 -*-
"""tools/restore_assets.py 的标准库自测（仅使用临时目录，后台无声运行）。

运行方式：
    python -X utf8 tools/test_restore_assets.py
    python -m unittest discover -s tools -p "test_*.py"
"""

from __future__ import annotations

import hashlib
import os
import stat
import sys
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import restore_assets  # noqa: E402


def make_entry(rel: str, data: bytes, **overrides) -> dict:
    entry = {
        "path": rel,
        "sha256": hashlib.sha256(data).hexdigest(),
        "size": len(data),
    }
    entry.update(overrides)
    return entry


class RestoreAssetsTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="restore-assets-")
        self.base = Path(self._tmp.name)
        self.root = self.base / "repo"
        self.root.mkdir()
        self.pkg_dir = self.base / "pkg"
        self.pkg_dir.mkdir()
        self._seq = 0

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def make_archive(self, members) -> Path:
        self._seq += 1
        path = self.pkg_dir / f"archive-{self._seq}.zip"
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                for member in members:
                    if isinstance(member, tuple):
                        name, data = member[0], member[1]
                        attrs = member[2] if len(member) > 2 else {}
                    else:
                        name = member
                        data = b"unrelated"
                        attrs = {}
                    info = zipfile.ZipInfo(name)
                    info.compress_type = zipfile.ZIP_DEFLATED
                    info.create_system = attrs.pop("create_system", 3)
                    for key, value in attrs.items():
                        setattr(info, key, value)
                    zf.writestr(info, data)
        return path

    def all_paths(self, root: Path) -> list[str]:
        return sorted(p.relative_to(root).as_posix() for p in root.rglob("*"))

    def test_restores_allowed_missing_and_ignores_unrelated(self) -> None:
        allowed = {
            "music/主题.mp3": b"ID3 theme",
            "music/ambience.wav": b"RIFF ambience",
            "game/builds/screens/a.png": b"\x89PNG\r\n\x1a\na",
            "game/builds/b.jpg": b"\xff\xd8\xffb",
            "game/builds/nested/c.gif": b"GIF89ac",
            "参考资料/图.png": b"ref png",
            "参考资料/照片.jpg": b"ref jpg",
            "参考资料/动图.gif": b"ref gif",
            "参考资料/说明.txt": "参考说明".encode("utf-8"),
            "参考资料/资料.json": b'{"ref": true}',
            "参考资料/表格.csv": "列,值\n甲,1\n".encode("utf-8"),
            "参考资料/页面.html": b"<html></html>",
        }
        members = [(path, data) for path, data in allowed.items()]
        members.extend([
            ("unrelated/extra.bin", b"ignore me"),
            ("music/not_requested.mp3", b"ignore music"),
            ("../outside.png", b"must not escape"),
            ("参考资料/extra.html", b"ignore ref"),
        ])
        archive = self.make_archive(members)
        entries = [make_entry(path, data, category="忽略的附加字段")
                   for path, data in allowed.items()]

        restored = restore_assets.restore(self.root, archive, entries)

        self.assertEqual(restored, sorted(allowed))
        for rel, data in allowed.items():
            self.assertEqual((self.root / rel).read_bytes(), data, rel)
        self.assertFalse((self.base / "outside.png").exists())
        self.assertFalse((self.root / "outside.png").exists())
        self.assertNotIn("music/not_requested.mp3", self.all_paths(self.root))
        self.assertNotIn("unrelated/extra.bin", self.all_paths(self.root))

        mtimes = {rel: (self.root / rel).stat().st_mtime_ns for rel in allowed}
        self.assertEqual(restore_assets.restore(self.root, archive, entries), [])
        for rel in allowed:
            self.assertEqual((self.root / rel).stat().st_mtime_ns, mtimes[rel], rel)

    def test_verified_reference_package_extensions(self) -> None:
        rels = [
            "参考资料/参考包/01.jpg",
            "参考资料/参考包/02.png",
            "参考资料/参考包/03.gif",
            "参考资料/参考包/04.html",
            "参考资料/参考包/05.txt",
            "参考资料/参考包/06.json",
            "参考资料/参考包/07.csv",
        ]
        allowed = {rel: f"data-{i}".encode("utf-8") for i, rel in enumerate(rels)}
        archive = self.make_archive([(rel, data) for rel, data in allowed.items()])
        entries = [make_entry(rel, data) for rel, data in allowed.items()]
        self.assertEqual(restore_assets.restore(self.root, archive, entries), sorted(allowed))
        for rel, data in allowed.items():
            self.assertEqual((self.root / rel).read_bytes(), data)

    def test_rejects_disallowed_scope_extensions_and_payloads(self) -> None:
        archive = self.make_archive([("unrelated/dummy.txt", b"x")])
        disallowed = [
            "music/song.ogg",
            "music/song.flac",
            "music/song.exe",
            "music/song",
            "game/builds/x.webp",
            "game/builds/x.jpeg",
            "game/builds/x.bmp",
            "game/builds/x.png.exe",
            "game/art/x.png",
            "docs/x.md",
            "Music/a.mp3",
            "参考资料/tool.exe",
            "参考资料/script.ps1",
            "参考资料/run.bat",
            "参考资料/link.lnk",
            "参考资料/lib.dll",
            "参考资料/macro.docm",
            "参考资料/pic.svg",
            "参考资料/data.xml",
            "参考资料/archive.zip",
        ]
        for rel in disallowed:
            with self.subTest(rel=rel):
                with self.assertRaises(ValueError):
                    restore_assets.restore(self.root, archive, [make_entry(rel, b"x")])
                self.assertEqual(self.all_paths(self.root), [])

    def test_rejects_unsafe_paths(self) -> None:
        archive = self.make_archive([("unrelated/dummy.txt", b"x")])
        unsafe = [
            "",
            " ",
            "../music/a.mp3",
            "music/../../escape.mp3",
            "/music/a.mp3",
            "\\music\\a.mp3",
            "music\\a.mp3",
            "C:/music/a.mp3",
            "music/a.mp3:stream",
            "music/a.mp3::$DATA",
            "music//a.mp3",
            "music/./a.mp3",
            "music/../a.mp3",
            "music/a.mp3/",
            "music/",
            "music/a\x00.mp3",
            "music/a\n.mp3",
            "music/a.mp3.",
            "music/a.mp3 ",
            " /music/a.mp3",
            "music/CON.mp3",
            "music/nul",
            "参考资料/aux.txt",
            "music/a<b>.mp3",
            "music/" + "x" * 256 + ".mp3",
        ]
        for rel in unsafe:
            with self.subTest(rel=rel):
                with self.assertRaises(ValueError):
                    restore_assets.restore(self.root, archive, [make_entry(rel, b"x")])
                self.assertEqual(self.all_paths(self.root), [])
        self.assertEqual(sorted(p.name for p in self.base.iterdir()), ["pkg", "repo"])

    def test_rejects_duplicate_entries_and_zip_members(self) -> None:
        data = b"same"
        archive = self.make_archive([("music/a.mp3", data)])
        with self.assertRaises(ValueError):
            restore_assets.restore(
                self.root, archive, [make_entry("music/a.mp3", data), make_entry("music/a.mp3", data)]
            )
        self.assertEqual(self.all_paths(self.root), [])

        with self.assertRaises(ValueError):
            restore_assets.restore(
                self.root,
                archive,
                [make_entry("game/builds/A.png", b"x"), make_entry("game/builds/a.png", b"x")],
            )
        self.assertEqual(self.all_paths(self.root), [])

        nested_archive = self.make_archive([
            ("music/a.mp3", b"file"),
            ("music/a.mp3/b.mp3", b"nested"),
        ])
        with self.assertRaises(ValueError):
            restore_assets.restore(
                self.root,
                nested_archive,
                [make_entry("music/a.mp3", b"file"), make_entry("music/a.mp3/b.mp3", b"nested")],
            )
        self.assertEqual(self.all_paths(self.root), [])

        dup_archive = self.make_archive([("music/dup.mp3", b"one"), ("music/dup.mp3", b"two")])
        with self.assertRaises(ValueError):
            restore_assets.restore(self.root, dup_archive, [make_entry("music/dup.mp3", b"one")])
        self.assertEqual(self.all_paths(self.root), [])

    def test_hash_size_mismatch_and_bad_archives_leave_no_partial_writes(self) -> None:
        good_a = b"audio-a"
        good_b = b"audio-b"
        archive = self.make_archive([("music/a.mp3", good_a), ("music/b.mp3", good_b)])

        bad_sha = make_entry("music/b.mp3", good_b, sha256=hashlib.sha256(b"wrong").hexdigest())
        with self.assertRaises(ValueError):
            restore_assets.restore(self.root, archive, [make_entry("music/a.mp3", good_a), bad_sha])
        self.assertEqual(self.all_paths(self.root), [])

        bad_size = make_entry("music/a.mp3", good_a, size=len(good_a) + 1)
        with self.assertRaises(ValueError):
            restore_assets.restore(self.root, archive, [bad_size])
        self.assertEqual(self.all_paths(self.root), [])

        missing = self.make_archive([("music/a.mp3", good_a)])
        with self.assertRaises(ValueError):
            restore_assets.restore(self.root, missing, [make_entry("music/b.mp3", good_b)])
        self.assertEqual(self.all_paths(self.root), [])

        not_zip = self.pkg_dir / "not-a-zip.zip"
        not_zip.write_bytes(b"not a zip")
        with self.assertRaises(ValueError):
            restore_assets.restore(self.root, not_zip, [make_entry("music/a.mp3", good_a)])
        self.assertEqual(self.all_paths(self.root), [])

    def test_rejects_malformed_entries(self) -> None:
        archive = self.make_archive([("unrelated/dummy.txt", b"x")])
        for bad_entries in (None, "music/a.mp3", 42, {"path": "music/a.mp3"}):
            with self.subTest(entries=type(bad_entries).__name__):
                with self.assertRaises(ValueError):
                    restore_assets.restore(self.root, archive, bad_entries)
        valid = make_entry("music/a.mp3", b"x")
        malformed_items = [
            "not a dict",
            {},
            {"sha256": valid["sha256"], "size": valid["size"]},
            {"path": valid["path"], "size": valid["size"]},
            {"path": valid["path"], "sha256": valid["sha256"]},
            {**valid, "path": 123},
            {**valid, "sha256": "abc"},
            {**valid, "sha256": "g" * 64},
            {**valid, "sha256": "a" * 63},
            {**valid, "size": -1},
            {**valid, "size": True},
            {**valid, "size": 1.5},
            {**valid, "size": "3"},
        ]
        for item in malformed_items:
            with self.subTest(item=item):
                with self.assertRaises(ValueError):
                    restore_assets.restore(self.root, archive, [item])
        self.assertEqual(self.all_paths(self.root), [])

    def test_existing_identical_kept_and_conflicts_rejected(self) -> None:
        existing = self.root / "game" / "builds" / "a.png"
        existing.parent.mkdir(parents=True)
        old_same = b"same bytes"
        existing.write_bytes(old_same)
        new_data = b"new audio"
        archive = self.make_archive([
            ("game/builds/a.png", old_same),
            ("music/new.mp3", new_data),
        ])
        entries = [make_entry("game/builds/a.png", old_same), make_entry("music/new.mp3", new_data)]
        self.assertEqual(restore_assets.restore(self.root, archive, entries), ["music/new.mp3"])
        self.assertEqual(existing.read_bytes(), old_same)
        self.assertEqual((self.root / "music" / "new.mp3").read_bytes(), new_data)

        conflict_root = self.base / "conflict-repo"
        conflict_root.mkdir()
        old_diff = b"old!"
        (conflict_root / "game" / "builds").mkdir(parents=True)
        target = conflict_root / "game" / "builds" / "a.png"
        target.write_bytes(old_diff)
        new_same_size = b"new!"
        conflict_archive = self.make_archive([
            ("game/builds/a.png", new_same_size),
            ("music/new.mp3", new_data),
        ])
        with self.assertRaises(ValueError):
            restore_assets.restore(
                conflict_root,
                conflict_archive,
                [make_entry("game/builds/a.png", new_same_size), make_entry("music/new.mp3", new_data)],
            )
        self.assertEqual(target.read_bytes(), old_diff)
        self.assertFalse((conflict_root / "music" / "new.mp3").exists())

        dir_root = self.base / "dir-repo"
        (dir_root / "game" / "builds" / "a.png").mkdir(parents=True)
        with self.assertRaises(ValueError):
            restore_assets.restore(
                dir_root, conflict_archive, [make_entry("game/builds/a.png", new_same_size)]
            )
        self.assertTrue((dir_root / "game" / "builds" / "a.png").is_dir())

        blocked_root = self.base / "blocked-repo"
        blocked_root.mkdir()
        (blocked_root / "music").write_bytes(b"not a directory")
        with self.assertRaises(ValueError):
            restore_assets.restore(blocked_root, archive, [make_entry("music/new.mp3", new_data)])
        self.assertEqual((blocked_root / "music").read_bytes(), b"not a directory")

    def test_rejects_zip_links_special_files_and_encryption(self) -> None:
        link_data = b"target"
        link_archive = self.make_archive([
            ("music/link.mp3", link_data,
             {"external_attr": (stat.S_IFLNK | 0o777) << 16}),
        ])
        with self.assertRaises(ValueError):
            restore_assets.restore(
                self.root, link_archive, [make_entry("music/link.mp3", link_data)]
            )
        self.assertEqual(self.all_paths(self.root), [])

        dir_data = b"dir"
        dir_archive = self.make_archive([
            ("game/builds/dir.png", dir_data,
             {"external_attr": (stat.S_IFDIR | 0o755) << 16}),
        ])
        with self.assertRaises(ValueError):
            restore_assets.restore(
                self.root, dir_archive, [make_entry("game/builds/dir.png", dir_data)]
            )
        self.assertEqual(self.all_paths(self.root), [])

        reparse_data = b"reparse"
        reparse_archive = self.make_archive([
            ("game/builds/reparse.png", reparse_data, {"external_attr": 0x20 | 0x400}),
        ])
        with self.assertRaises(ValueError):
            restore_assets.restore(
                self.root, reparse_archive, [make_entry("game/builds/reparse.png", reparse_data)]
            )
        self.assertEqual(self.all_paths(self.root), [])

        enc_data = b"encrypted"
        enc_archive = self.make_archive([("music/enc.mp3", enc_data)])
        raw = bytearray(enc_archive.read_bytes())
        local = raw.find(b"PK\x03\x04")
        central = raw.find(b"PK\x01\x02")
        self.assertGreaterEqual(local, 0)
        self.assertGreaterEqual(central, 0)
        raw[local + 6:local + 8] = (1).to_bytes(2, "little")
        raw[central + 8:central + 10] = (1).to_bytes(2, "little")
        enc_archive.write_bytes(bytes(raw))
        with self.assertRaises(ValueError):
            restore_assets.restore(
                self.root, enc_archive, [make_entry("music/enc.mp3", enc_data)]
            )
        self.assertEqual(self.all_paths(self.root), [])

    def test_input_paths_validation(self) -> None:
        archive = self.make_archive([])
        with self.assertRaises(ValueError):
            restore_assets.restore(self.root, archive, [make_entry("music/a.mp3", b"x")])
        self.assertEqual(restore_assets.restore(self.root, archive, []), [])
        with self.assertRaises(OSError):
            restore_assets.restore(self.base / "missing-root", archive, [])
        root_file = self.base / "root-file"
        root_file.write_bytes(b"x")
        with self.assertRaises(ValueError):
            restore_assets.restore(root_file, archive, [])
        with self.assertRaises(ValueError):
            restore_assets.restore(self.root, self.pkg_dir, [])
        with self.assertRaises(OSError):
            restore_assets.restore(self.root, self.pkg_dir / "missing.zip", [])
        with self.assertRaises(ValueError):
            restore_assets.restore(None, archive, [])

    def test_filesystem_links_rejected_if_supported(self) -> None:
        outside_dir = self.base / "outside"
        outside_dir.mkdir()
        data = b"linked"
        archive = self.make_archive([("music/a.mp3", data)])
        try:
            os.symlink(outside_dir, self.root / "music", target_is_directory=True)
        except OSError:
            self.skipTest("当前环境不能创建符号链接")
        with self.assertRaises(ValueError):
            restore_assets.restore(self.root, archive, [make_entry("music/a.mp3", data)])
        self.assertEqual(list(outside_dir.iterdir()), [])
        self.assertTrue((self.root / "music").is_symlink())


if __name__ == "__main__":
    unittest.main(verbosity=2)
