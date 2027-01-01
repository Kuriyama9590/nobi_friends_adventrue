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

    def test_generated_test_inputs_keep_other_missing_references(self):
        root = assets.ROOT
        (root / "game/tests").mkdir(parents=True)
        (root / "game/project.godot").write_text("", encoding="utf-8")
        scene = "res://builds/verify/street-bake/scene.json"
        index = "res://builds/art-work/menu_items/index.json"
        for source, target in [
            ("tests/snow_open_walk.gd", scene),
            ("tests/snow_lane_river_audit.gd", scene),
            ("tests/snow_goods_registry.gd", index),
            ("tests/snow_open_walk.gd", index),
            ("tests/other.gd", scene),
            ("main.gd", scene),
            ("main.gd", "res://builds/verify/overnight_step.cfg"),
        ]:
            with (root / "game" / source).open("a", encoding="utf-8") as f:
                f.write(f'var data = FileAccess.get_file_as_string("{target}")\n')
        (root / "game/tests/snow_overnight.gd").write_text(
            'const BASE:="res://builds/verify/overnight_base.cfg"\n'
            'const SAVE:="res://builds/verify/overnight_step.cfg"\n'
            'const OTHER:="res://builds/verify/overnight_other.cfg"\n', encoding="utf-8")
        report = assets.index(assets.scan(root), [])
        self.assertEqual(len(report["test_inputs_missing"]), 3)
        self.assertEqual(report["summary"]["missing"], 5)
        self.assertEqual({item["source"] for item in report["missing"]}, {
            "game/main.gd", "game/tests/other.gd", "game/tests/snow_open_walk.gd",
            "game/tests/snow_overnight.gd",
        })
        self.assertTrue(all(item["generate"] for item in report["test_inputs_missing"]))

    def test_builds_summary_reuses_index_files(self):
        gb = 10 ** 9
        files = [
            dict(path="game/main.gd", size=2 * gb, sha256="1" * 64),
            dict(path="game/builds/old.bin", size=2 * gb, sha256="2" * 64),
            dict(path="game/builds/verify/a.log", size=gb, sha256="3" * 64),
            dict(path="game/builds/verify/run/b.png", size=gb // 2, sha256="4" * 64),
            dict(path="game/builds-other/not-build.bin", size=4 * gb, sha256="5" * 64),
        ]
        report = assets.index(dict(files=files, warnings=[], missing=[], references={}), [])
        self.assertFalse((assets.ROOT / "game/builds").exists())
        self.assertEqual(report["builds"], {
            "files": 3,
            "bytes": 7 * gb // 2,
            "verify_files": 2,
            "verify_bytes": 3 * gb // 2,
        })
        self.assertEqual(report["summary"], {
            "files": 5,
            "bytes": 19 * gb // 2,
            "duplicate_groups": 0,
            "missing": 0,
            "warnings": 0,
        })
        self.assertEqual(assets.builds_note(report),
                         "本次扫描中，game/builds 共 3 个文件、3.50 GB，"
                         "其中 verify 占 2 个文件、1.50 GB。")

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

    def test_winter_private_links_never_hide_typos_or_runtime_inputs(self):
        source = "artwork/winter/library/README.md"
        name = "artwork/winter/library/wardrobe.blend"
        missing = [dict(source=source, target=name), dict(source=source, target=name.upper()),
                   dict(source="game/misc.gd", target=name), dict(source=source, target=name+"1")]
        report = assets.index(dict(files=[], warnings=[], missing=missing, references={}), [])
        self.assertEqual(report["private_missing"], missing[:1])
        self.assertEqual(report["missing"], missing[1:])
        self.assertEqual(report["summary"]["missing"], 3)

    def test_handoff_labels(self):
        raw = json.dumps([self.row]).encode()
        spec = dict(id=42, manifest=hashlib.sha256(raw).hexdigest())
        (assets.TOOLS / "asset_packs.json").write_text(json.dumps(spec), encoding="utf-8")
        self.assertEqual(assets.handoff_manifest(), {})
        archive = assets.LOCAL / "pack-42.zip"
        with ZipFile(archive, "w") as z:
            z.writestr("manifest.json", raw)
        for digest, expected in [(self.row["sha256"], "交接包一致"), ("a" * 64, "与交接包不同")]:
            files = [dict(path=path, size=6, sha256=digest)
                     for path in [self.image.name, "duplicate.png"]]
            assets.index(dict(files=files, warnings=[], missing=[], references={}),
                         [], assets.handoff_manifest())
            self.assertEqual(files[0]["handoff"], expected)
            self.assertNotIn("handoff", files[1])
        with ZipFile(archive, "w") as z:
            z.writestr("manifest.json", "[]")
        with self.assertRaises(ValueError):
            assets.handoff_manifest()


if __name__ == "__main__":
    unittest.main()
