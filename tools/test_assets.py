"""盘点报告和快照的回归测试，全程使用临时文件。"""
import hashlib
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import assets


class AssetTests(unittest.TestCase):
    def setUp(self):
        work = TemporaryDirectory()
        self.addCleanup(work.cleanup)
        root = Path(work.name).resolve()
        paths = patch.multiple(assets, ROOT=root, LOCAL=root / ".asset-local", TOOLS=root)
        paths.start()
        self.addCleanup(paths.stop)
        assets.local_dir()
        self.image = root / "样角.png"
        self.image.write_bytes(b"sample")
        self.row = dict(id="DEMO-01", path=self.image.name,
                        sha256=hashlib.sha256(b"sample").hexdigest())

    def test_catalog(self):
        for change in ({"path": "../xxx.png"}, {"path": "A:/xxx.png"},
                       {"sha256": "0"}, {"id": "bad"}, {"path": "key.pem"}):
            (assets.TOOLS / "asset_catalog.json").write_text(
                json.dumps([self.row | change]), encoding="utf-8")
            with self.assertRaises(ValueError):
                assets.catalog()
        (assets.TOOLS / "asset_catalog.json").write_text(
            json.dumps([self.row, self.row]), encoding="utf-8")
        with self.assertRaises(ValueError):
            assets.catalog()

    def test_report(self):
        files = [dict(path=path, size=6, sha256=self.row["sha256"])
                 for path in [self.image.name, "game/a.png", "game/b.png"]]
        report = assets.index(dict(files=files, warnings=[], missing=[],
                                   references={"game/b.png": ["game/a.gd"]}),
                              [self.row, dict(path="missing.png")])
        self.assertEqual(report["summary"]["duplicate_groups"], 1)
        self.assertEqual(report["summary"]["warnings"], 1)
        self.assertTrue(files[0]["pinned"])
        self.assertTrue(files[1]["unreferenced"])
        self.assertNotIn("unreferenced", files[2])

    def test_snapshot(self):
        rows = [self.row]
        self.image.write_bytes(b"unexpected")
        with self.assertRaises(ValueError):
            assets.snapshot(rows, False)
        self.assertFalse(list(assets.LOCAL.glob("*.zip")))
        self.image.write_bytes(b"sample")
        assets.snapshot(rows, False)
        self.image.unlink()
        assets.snapshot(rows, True)
        archive, = assets.LOCAL.glob("*.zip")
        with ZipFile(archive, "a") as out:
            out.writestr("unexpected", b"extra")
        with self.assertRaises(ValueError):
            assets.snapshot(rows, False)
        with ZipFile(archive) as out:
            self.assertIn("unexpected", out.namelist())


if __name__ == "__main__":
    unittest.main()
