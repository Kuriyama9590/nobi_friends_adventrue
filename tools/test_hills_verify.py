"""验收器边界演练，使用临时工程和伪造的引擎输出，不访问正式关卡。"""

import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import hills_verify as tv


class SnapshotTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.src = self.root / "game/project.godot"
        self.src.parent.mkdir()
        self.src.write_text("project")
        self.exe = self.root / "fake.exe"
        self.exe.touch()
        self.calls = []
        self.flag = False
        self.changed = False
        for mock in (
            patch.object(tv, "validate_baseline"),
            patch.object(tv, "missing_sites", return_value=([], [])),
            patch.object(tv, "ROOT", self.root),
            patch.object(tv, "LOCAL", self.root / "output"),
            patch.object(tv.subprocess, "check_output", return_value=b"4.8.stable"),
            patch.object(tv, "godot_run", side_effect=self.fake_run),
            patch.dict(
                "sys.modules",
                {"hills_report": SimpleNamespace(evaluate=lambda *a: dict(status="PASS"))},
            ),
        ):
            mock.start()
            self.addCleanup(mock.stop)

    def fake_run(self, args, log, stopped, timeout):
        self.assertIn("--headless", args)
        self.assertEqual(args[args.index("--audio-driver") + 1], "Dummy")
        project = Path(args[args.index("--path") + 1])
        self.assertNotEqual(project, self.src.parent)
        self.assertEqual((project / "project.godot").read_text(), "project")
        self.calls.append(args[-1])
        log.write_text("sample")
        if self.changed:
            self.src.write_text("another")
        if "hills_field" in args[-1]:
            row = project / "builds/verify/hills_field/walk.jsonl"
            row.parent.mkdir(parents=True)
            row.write_text("{}\n")
        return 0

    def test_current(self):
        a = tv.run_hills(self.exe)
        b = tv.run_hills(self.exe)
        self.assertNotEqual(a["evidence"], b["evidence"])
        report = self.root / a["evidence"]
        self.assertTrue(tv.current_report(report, self.root))
        self.assertFalse((self.src.parent / "builds").exists())
        self.src.write_text("new")
        self.assertFalse(tv.current_report(report, self.root))
        self.src.write_text("project")
        (report.parent / "walk.jsonl").write_text("replaced")
        self.assertFalse(tv.current_report(report, self.root))

    def test_during_run(self):
        self.changed = True
        self.assertEqual(tv.run_hills(self.exe)["status"], "STALE")

    def test_stop(self):
        self.assertEqual(
            tv.run_hills(self.exe, stopped=lambda: bool(self.calls))["status"], "BLOCKED"
        )
        self.assertEqual(len(self.calls), 1)

    def test_missing_engine(self):
        self.exe.unlink()
        report = tv.run_hills(self.exe)
        self.assertEqual(report["status"], "BLOCKED")
        self.assertFalse(self.calls)

    def test_missing_report(self):
        with patch.object(tv, "godot_run", return_value=0):
            self.assertEqual(tv.run_hills(self.exe)["status"], "BLOCKED")


class IdentityTest(unittest.TestCase):
    def test_whole_house_substitution(self):
        names, _ = tv.missing_sites([])
        self.assertEqual(len(names), 755)
        rows = [
            {"id": name.split()[0].replace("H01", "H99"), "point": name.split()[1]} for name in names
        ]
        missing, extra = tv.missing_sites(rows)
        self.assertEqual(len(missing), 9)
        self.assertIn("H01 角3", missing)
        self.assertIn("H99 门", extra)


if __name__ == "__main__":
    unittest.main()
