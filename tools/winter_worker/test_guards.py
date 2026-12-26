"""用微型临时样本回归导出前检查和无头报告，不启动游戏、不访问签名材料。"""
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from build import archive_names, safe_name
from input_guard import check_closure, check_tests
from payload_guard import compare, compare_aligned, local_check, validate_game

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "game/tests"))
from verify_snow_suite import judge


def archive(name, files):
    with zipfile.ZipFile(name, "w") as z:
        for key, data in files.items():
            z.writestr(key, data)
    return name


class Guards(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_input(self):
        with self.assertRaises(ValueError):
            check_closure(["project/snow_street/life.gd"])
        approved = json.loads(Path(__file__).with_name("approved_tests.json").read_text(encoding="utf8"))
        with self.assertRaisesRegex(ValueError, "须先审核"):
            check_tests(approved, lambda _: b"changed")

    def test_archive(self):
        # Windows 写 ZIP 时自动把反斜线改成斜线，单测原始名称须在写入前执行。
        with self.assertRaises(ValueError):
            safe_name("dir\\test")
        for names in (["../save.cfg"], ["C:/file"], ["a", "A"], ["/root"]):
            with self.subTest(names=names), zipfile.ZipFile(archive(io.BytesIO(), dict.fromkeys(names, b""))) as z:
                with self.assertRaises(ValueError):
                    archive_names(z)

    def test_missing_in_both_exports(self):
        # APK 与第二次导出完全相同，但两份都缺少存档脚本。真实布局另由整包回归覆盖。
        empty = archive(self.root / "empty.zip", {})
        with patch("payload_guard.validate_android_layout", return_value=({}, None)):
            with self.assertRaisesRegex(ValueError, "导出映射缺失 snow_street/save_store.gd"):
                local_check(empty, empty, empty, {"project/snow_street/save_store.gd": "a"}, "0" * 64)

    def test_bad_script_or_map(self):
        for dest, content in (("a.gdc", b"bad"), ("b.gdc", b"GDSC"), ("a.gdc", None)):
            with self.subTest(dest=dest, content=content):
                files = {"a.gd.remap": f'path="res://{dest}"'.encode()}
                if content is not None:
                    files[dest] = content
                with self.assertRaisesRegex(ValueError, "导出目标缺失|脚本不是预期编译产物"):
                    validate_game(files, files.__getitem__, {"project/a.gd": "sha"}, {"payload": files}, True)
        with self.assertRaises(ValueError):
            compare({"a.gdc": "p"}, {"a.gdc": "q"}, "对照")

    def test_payload_after_alignment(self):
        original = archive(self.root / "in.apk", {"a": b"x"})
        compare_aligned(original, original)
        for files in ({"a": b"y"}, {}, {"a": b"x", "assets/test.gdc": b"extra"}):
            with self.subTest(files=files), self.assertRaises(ValueError):
                compare_aligned(original, archive(self.root / "after.apk", files), signed=True)

    def result(self, text, case="actions", **flags):
        (self.root / "out.log").write_text("Godot Engine v4.8.stable\n" + text + "\n", encoding="utf8")
        return judge(self.root, dict(key=case, log="out.log", code=0, **flags))["status"]

    def test_summary(self):
        ok = "checks=11 errors=0"
        self.assertEqual(self.result(ok), "PASS")
        for marker in ("UNTESTED example", "未测 项目", "[DIFF] example", "SKIP asset"):
            self.assertEqual(self.result(ok + "\n" + marker), "PARTIAL")
        for text in ("0 checks 0 failures", ok + "\n" + ok, ok + "\nSCRIPT ERROR: stopped"):
            self.assertEqual(self.result(text), "FAIL")
        self.assertEqual(self.result(ok, fixture_error="缺少夹具"), "FAIL")
        self.assertEqual(self.result("RESULT: PASS | failures=0 | frames=0", "camera"), "FAIL")

    def test_detail(self):
        report = self.root / "game/builds/verify/snow_chestnut/report.json"
        report.parent.mkdir(parents=True)
        success = dict(errors=0, checks=4)
        for status, data in (("PASS", dict(summary=success)), ("FAIL", dict(summary=success, failed=1)),
                             ("FAIL", dict(summary=dict(success, failures=1))), ("FAIL", dict(errors=0, checks=3)),
                             ("PARTIAL", dict(summary=success, untested=["镜头"]))):
            with self.subTest(data=data):
                report.write_text(json.dumps(data), encoding="utf8")
                self.assertEqual(self.result("checks=4 errors=0\nRESULT: PASS", "chestnut"), status)


if __name__ == "__main__":
    unittest.main()
