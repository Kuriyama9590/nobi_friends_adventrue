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
import verify_snow_suite as suite
from verify_snow_suite import judge
import verify_save_reentry as reentry_runner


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

    def result(self, text, case="actions", code=0, **flags):
        (self.root / "out.log").write_text("Godot Engine v4.8.stable\n" + text + "\n", encoding="utf8")
        return judge(self.root, dict(key=case, log="out.log", code=code, **flags))["status"]

    def test_summary(self):
        ok = "checks=11 errors=0"
        self.assertEqual(self.result(ok), "PASS")
        for marker in ("UNTESTED example", "未测 项目", "[DIFF] example", "SKIP asset"):
            self.assertEqual(self.result(ok + "\n" + marker), "PARTIAL")
        for text in ("0 checks 0 failures", ok + "\n" + ok, ok + "\nSCRIPT ERROR: stopped"):
            self.assertEqual(self.result(text), "FAIL")
        self.assertEqual(self.result(ok, fixture_error="缺少夹具"), "FAIL")
        self.assertEqual(self.result("RESULT: PASS | failures=0 | frames=0", "camera"), "FAIL")

    def same_mode_body(self, *, summary="SAME_MODE 55 checks, 0 failures",
                       blocks=(("story", 27), ("daily", 27)), done=True):
        lines = []
        for mode, count in blocks:
            lines.append("MODE " + mode)
            lines.extend(f"PASS {mode} {index}" for index in range(count))
        if done:
            lines.append("PASS 两模式用例均执行完毕")
        if summary is not None:
            lines.append(summary)
        return "\n".join(lines)

    def test_save_same_mode_judge(self):
        ok = self.same_mode_body()
        self.assertEqual(self.result(ok, "save_same_mode"), "PASS")
        without_summary = ok.rsplit("\n", 1)[0]
        bad = {
            "错误总数": ok.replace("SAME_MODE 55", "SAME_MODE 54"),
            "缺少汇总": without_summary,
            "缺少过项": ok.replace("PASS daily 1\n", ""),
            "多余过项": ok.replace("SAME_MODE", "PASS extra\nSAME_MODE"),
            "缺少模式": ok.replace("MODE daily\n", ""),
            "模式倒序": ok.replace("MODE story", "TMP").replace("MODE daily", "MODE story").replace("TMP", "MODE daily"),
            "重复模式": ok.replace("MODE story", "MODE story\nMODE story"),
            "两模式项数漂移": self.same_mode_body(blocks=(("story", 26), ("daily", 28))),
            "缺少完成标志": ok.replace("PASS 两模式用例均执行完毕", "PASS extra"),
            "重复汇总": ok + "\nSAME_MODE 55 checks, 0 failures",
            "脚本异常": ok + "\nSCRIPT ERROR: stopped",
            "失败断言": ok.replace("PASS daily 1", "FAIL daily 1"),
        }
        for label, text in bad.items():
            with self.subTest(label=label):
                self.assertEqual(self.result(text, "save_same_mode"), "FAIL")
        self.assertEqual(self.result(ok, "save_same_mode", code=1), "FAIL")
        self.assertEqual(self.result("ERROR: 需要空白隔离用户目录与无头静音环境", "save_same_mode", code=2), "FAIL")

    def test_save_same_mode_registration_and_command(self):
        self.assertIn("save_same_mode", suite.CASES)
        self.assertIn("save_same_mode", suite.ISOLATED)
        self.assertNotIn("save_same_mode", suite.FREE)
        self.assertNotIn("save_same_mode", suite.SKIP)

        class FakeProcess:
            pid = 4242
            returncode = 0

            def __enter__(self):
                return self

            def __exit__(self, *_):
                return False

            def poll(self):
                return 0

            def wait(self, timeout=None):
                return 0

        run = self.root / "run"
        run.mkdir()
        project = run / "game"
        captured = {}

        def fake_popen(command, **options):
            captured.update(command=command, options=options)
            return FakeProcess()

        with patch.object(suite.subprocess, "Popen", fake_popen):
            record = suite.execute(Path("godot"), project, run, "save_same_mode", 30)
        self.assertEqual(record["code"], 0)
        command = captured["command"]
        self.assertEqual(command[:6], ["godot", "--headless", "--audio-driver", "Dummy", "--path", str(project)])
        self.assertEqual(command[command.index("--script") + 1], "res://tests/snow_save_same_mode.gd")
        self.assertEqual(command[-2:], ["--", "--isolated"])
        self.assertNotIn("--free-life", command)
        app = project / "builds/verify/snow_save_same_mode/appdata"
        for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
            self.assertEqual(Path(captured["options"]["env"][key]), app)
        self.assertTrue(app.resolve().is_relative_to(project.resolve() / "builds/verify"))

    def test_save_reentry_registration(self):
        self.assertIn("save_reentry", suite.SKIP)
        self.assertIn("verify_save_reentry.py", suite.SKIP["save_reentry"])
        self.assertIn("四进程", suite.SKIP["save_reentry"])
        self.assertNotIn("save_reentry", suite.CASES)
        self.assertNotIn("save_reentry", suite.ISOLATED)
        self.assertNotIn("save_reentry", suite.FREE)
        found = {path.stem[5:] for path in (suite.GAME / "tests").glob("snow_*.gd")}
        pending = sorted((set(suite.CASES) - found) | (found - set(suite.CASES) - set(suite.SKIP)))
        self.assertEqual(pending, [])

    def test_save_reentry_log_validator(self):
        header_version = "4.8.stable.official.6b1d9928d"
        version = "4.8-stable (official)"

        def body(phase="seed", *, pid=4242, checks=None, failures=0, cases=50,
                 env_phase=None, result_phase=None, error_line=None, passes=None,
                 block_order=("story", "daily")):
            frozen_checks = reentry_runner.EXPECTED_CHECKS[phase]
            checks = frozen_checks if checks is None else checks
            pass_count = frozen_checks if passes is None else passes
            env_phase = phase if env_phase is None else env_phase
            result_phase = phase if result_phase is None else result_phase
            half = pass_count // 2
            counts = {"story": half, "daily": pass_count - half}
            lines = [f"Godot Engine v{header_version} - https://godotengine.org",
                     f"ENV {version} headless Dummy phase={env_phase} pid={pid}"]
            for mode in block_order:
                lines.extend(f"PASS {mode}/case_{index % 25} 断言 {index}"
                             for index in range(counts[mode]))
            lines.append(f"REENTRY {result_phase} checks={checks} failures={failures} cases={cases}")
            if error_line:
                lines.append(error_line)
            return "\n".join(lines) + "\n"

        for index, phase in enumerate(reentry_runner.PHASES):
            parsed = reentry_runner.parse_stage_log(
                body(phase, pid=4300 + index), phase, expected_pid=4300 + index, expected_version=version,
            )
            self.assertEqual(parsed["phase"], phase)
            self.assertEqual(parsed["checks"], reentry_runner.EXPECTED_CHECKS[phase])
            self.assertEqual(parsed["cases"], 50)
            self.assertEqual(parsed["failures"], 0)
            self.assertEqual(parsed["passes"], reentry_runner.EXPECTED_CHECKS[phase])
            self.assertEqual(len(parsed["contexts"]["story"]), 25)
            self.assertEqual(parsed["contexts"]["story"], parsed["contexts"]["daily"])
        self.assertEqual(reentry_runner.EXPECTED_CHECKS,
                         {"seed": 350, "cold": 450, "again": 414, "verify": 418})
        self.assertEqual(reentry_runner.expected_info_version(header_version),
                         "4.8-stable (official)")
        self.assertTrue(reentry_runner.valid_receipt_stamp(1798642363249.0))
        self.assertFalse(reentry_runner.valid_receipt_stamp(0))
        self.assertFalse(reentry_runner.valid_receipt_stamp("1798642363249"))
        with self.assertRaises(reentry_runner.RunnerRefused):
            reentry_runner.expected_info_version("4.7.stable.official.6b1d9928d")
        ok = body("seed")
        bad = {
            "缺少日志头": ok.split("\n", 1)[1],
            "缺少 ENV": ok.replace(
                f"ENV {version} headless Dummy phase=seed pid=4242\n", ""),
            "重复 ENV": ok.replace("REENTRY", "ENV extra\nREENTRY"),
            "缺少 REENTRY": ok.rsplit("\n", 2)[0] + "\n",
            "重复 REENTRY": ok + f"REENTRY seed checks=350 failures=0 cases=50\n",
            "阶段不符": body("seed", result_phase="cold"),
            "检查数不符": body("seed", checks=349),
            "PASS 行不足": body("seed", passes=349),
            "失败数非零": body("seed", failures=1),
            "案例数不符": body("seed", cases=49),
            "进程号不符": body("seed", pid=4243),
            "案例上下文缺项": ok.replace("PASS story/case_24 ", "PASS story/case_0 "),
            "模式块乱序": body("seed", block_order=("daily", "story")),
            "汇总后追加 PASS": ok + "PASS daily/case_0 额外\n",
            "脚本错误": body("seed", error_line="SCRIPT ERROR: stopped"),
            "主动中止": body("seed", error_line="ABORT 需要独立工程"),
            "跳过标记": body("seed", error_line="SKIP 尾部案例"),
            "待处理标记": body("seed", error_line="PENDING 尾部案例"),
            "顺序倒置": "\n".join(body("seed").splitlines()[:1] +
                                    body("seed").splitlines()[2:] +
                                    body("seed").splitlines()[1:2]) + "\n",
        }
        for label, text in bad.items():
            with self.subTest(label=label), self.assertRaises(reentry_runner.StageLogError):
                reentry_runner.parse_stage_log(text, "seed", expected_pid=4242, expected_version=version)
        with self.assertRaises(reentry_runner.StageLogError):
            reentry_runner.parse_stage_log(ok, "seed", expected_pid=4242,
                                           expected_version="4.8.other")

    def test_save_reentry_sequence_validator(self):
        cases = [f"case_{index}" for index in range(25)]

        def records():
            return [
                dict(phase=phase, code=0, pid=5100 + index, process_pid=5100 + index,
                     checks=reentry_runner.EXPECTED_CHECKS[phase], failures=0, cases=50,
                     appdata=str(self.root / "isolated/appdata"), receipt_phase=phase,
                     receipt_stamp=1798642363249.0,
                     contexts={"story": list(cases), "daily": list(cases)}, reasons=[])
                for index, phase in enumerate(reentry_runner.PHASES)
            ]

        good = records()
        reentry_runner.validate_sequence(good)
        bad = {}
        bad["缺阶段"] = good[:3]
        swap = [dict(item) for item in good]
        swap[1], swap[2] = swap[2], swap[1]
        bad["乱序"] = swap
        same_pid = [dict(item) for item in good]
        same_pid[1]["pid"] = same_pid[1]["process_pid"] = same_pid[0]["pid"]
        bad["复用 PID"] = same_pid
        different_dir = [dict(item) for item in good]
        different_dir[2]["appdata"] = str(self.root / "other/appdata")
        bad["不同用户目录"] = different_dir
        for label, update in {
            "非零退出": dict(code=1),
            "已有失败": dict(reasons=["异常"]),
            "检查数漂移": dict(checks=413),
            "案例数漂移": dict(cases=48),
            "回执错阶段": dict(receipt_phase="seed"),
            "回执 stamp 漂移": dict(receipt_stamp=1798642363250.0),
            "回执 stamp 缺失": dict(receipt_stamp=None),
            "进程不一致": dict(pid=9999),
            "失败非零": dict(failures=1),
            "案例上下文缺失": dict(contexts={"story": list(cases[:-1]), "daily": list(cases)}),
        }.items():
            changed = [dict(item) for item in good]
            changed[2].update(update)
            bad[label] = changed
        drift = [dict(item) for item in good]
        drift_contexts = [f"case_{index}" for index in range(25)]
        drift_contexts[-1] = "case_other"
        drift[3]["contexts"] = {"story": drift_contexts, "daily": list(drift_contexts)}
        bad["阶段案例上下文漂移"] = drift
        for label, changed in bad.items():
            with self.subTest(label=label), self.assertRaises(reentry_runner.RunnerError):
                reentry_runner.validate_sequence(changed)

    def test_save_reentry_command_and_environment(self):
        engine = Path("godot")
        project = self.root / "sandbox/game"
        engine_log = self.root / "run/verify.engine.log"
        command = reentry_runner.build_stage_command(engine, project, engine_log, "verify")
        self.assertEqual(command, [
            "godot", "--headless", "--audio-driver", "Dummy", "--path", str(project),
            "--log-file", str(engine_log), "--script", "res://tests/snow_save_reentry.gd",
            "--", "--isolated", "--phase=verify",
        ])
        self.assertNotIn("--free-life", command)
        with self.assertRaises(reentry_runner.RunnerRefused):
            reentry_runner.build_stage_command(engine, project, engine_log, "warm")
        appdata = self.root / "sandbox/game/builds/verify/snow_save_reentry/appdata"
        env = reentry_runner.build_isolated_env(
            user_dir=appdata, temp_dir=self.root / "temp", home_dir=self.root / "home",
            config_dir=self.root / "config", cache_dir=self.root / "cache",
            runtime_dir=self.root / "runtime", base={"KEEP": "1"},
        )
        self.assertEqual(env["KEEP"], "1")
        for key in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"):
            self.assertEqual(Path(env[key]), appdata)
        for key in ("TEMP", "TMP"):
            self.assertEqual(Path(env[key]), self.root / "temp")
        work = self.root / "work"
        work.mkdir()
        prepared_user = work / "appdata"
        prepared_user.mkdir()
        prepared = reentry_runner.prepare_isolated_env(work, prepared_user, "seed")
        for key in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME"):
            self.assertEqual(Path(prepared[key]), prepared_user)
        self.assertTrue((work / "env/seed/temp").is_dir())
        self.assertEqual(Path(prepared["TEMP"]), work / "env/seed/temp")
        with self.assertRaises(reentry_runner.RunnerRefused):
            reentry_runner.ensure_output_directory(self.root, str(self.root.parent / "outside"))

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
