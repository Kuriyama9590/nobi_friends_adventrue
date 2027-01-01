"""仅使用合成文件。python -B -X utf8 -m unittest discover -s game/tests -p test_verify_snow_suite.py"""
import hashlib
import io
import json
import sys
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

if __package__:
    from . import verify_snow_suite as suite
else:
    import verify_snow_suite as suite


class SnapshotTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.project = self.root / "game"
        self.asset = self.project / "art/large.glb"
        self.asset.parent.mkdir(parents=True)
        self.asset.write_bytes(b"A" * 131072)
        self.keys = ["daily_access.touch", "yard_props.missing", "mode_boundary.switch"]

    def test_registered_matrix(self):
        found = {p.stem[5:] for p in suite.GAME.joinpath("tests").glob("snow_*.gd")}
        self.assertEqual(len(suite.CASES), len(set(suite.CASES)))
        self.assertFalse(set(suite.CASES) & set(suite.SKIP))
        self.assertEqual(found - set(suite.SKIP), set(suite.CASES))
        normal, variants = suite.plan(set(suite.CASES), found)
        keys = normal + variants
        additions16 = {"autonomous_daily_05", "autonomous_daily_outdoors", "breakfast_stall",
                       "fridge_last_three", "garden_window_visitors", "river_exchange", "stair_walk_substeps"}
        self.assertTrue(additions16 <= set(normal))
        prior, prior_variants = suite.plan(set(suite.CASES) - additions16, found)
        self.assertEqual((len(prior), len(prior_variants)), (282, 67))
        self.assertEqual(([key for key in normal if key not in additions16], variants), (prior, prior_variants))
        self.assertEqual((len(normal), len(variants)), (289, 67))
        additions = {"save_same_mode", "jan_garden_pass", "autonomous_daily", "window_photo_ui"}
        self.assertTrue(additions <= set(normal))
        previous = suite.plan(set(suite.CASES) - additions, found)
        self.assertEqual(([key for key in normal if key not in additions], variants), previous)
        self.assertEqual(suite.user_args(self.root, "save_same_mode"), ["--isolated"])
        self.assertEqual(suite.user_args(self.root, "autonomous_daily"), ["--isolated"])
        self.assertEqual(suite.user_args(self.root, "window_photo_ui"),
                         ["--free-life", "--isolated", "--touch-preview"])
        self.assertEqual(suite.FOLDERS["jan_garden_pass"], "jan-garden-pass")
        self.assertEqual(keys[-3:], ["nye_supper.place-interrupts", "nye_idle.nc031", "nye_snap"])
        old_normal, old_variants = suite.plan(set(suite.CASES) - {"nye_snap"}, found)
        self.assertEqual(keys[:-1], old_normal + old_variants)
        self.assertEqual(suite.plan({"nye_snap"}, found), ([], ["nye_snap"]))
        self.assertEqual(len(keys), len(set(keys)))
        self.assertEqual({key for key in keys if key.startswith("nye_")}, {
            "nye_opening", "nye_opening_camera", "nye_opening_supper", "nye_integrity",
            "nye_integrity_slots", "nye_lost_direct", "nye_concert_stage", "nye_film_pillow",
            "nye_wall", "nye_idle", "nye_idle.touch", "nye_idle.narrow", "nye_idle.nc031", "nye_snap",
            "nye_tracks_turn", "nye_tracks_turn.clip", "nye_tracks_turn.compact-clip",
            "nye_supper", "nye_supper.place-interrupts", "nye_meal",
            *("nye_meal." + mode for mode in (
                "low busy interrupt scope other recipe cook cook-cancel errand cancel gift short closed full wait"
            ).split()),
        })
        self.assertTrue({"nye_wall_angle", "nye_wall_views", "nye_integrity_shutter"} <= set(suite.SKIP))
        self.assertIn("-formats", suite.SKIP["nye_wall_views"])
        self.assertIn("-roll", suite.SKIP["nye_wall_views"])
        for key in keys:
            args = suite.user_args(self.root, key)
            self.assertEqual(len(args), len(set(args)), key)

    def test_guarded_projects(self):
        self.assertEqual(suite.GUARDED_PROJECTS, {
            "river_exchange": "12-exchange/repair/_run",
            "garden_window_visitors": ".asset-local/tonight-0101/08-garden-window-visitors",
        })
        suite.prepare_guarded(self.root, suite.GUARDED_PROJECTS)
        for name, folder in suite.GUARDED_PROJECTS.items():
            project = suite.project_for(self.root, name)
            self.assertEqual(project, self.root / folder / "game")
            self.assertFalse((project / "art/large.glb").samefile(self.asset))
        with self.assertRaises(FileExistsError):
            suite.prepare_guarded(self.root, suite.GUARDED_PROJECTS)
        self.assertEqual(suite.user_args(self.root, "river_exchange"), ["--touch-preview"])
        self.assertEqual(suite.FOLDERS["breakfast_stall"], "13-breakfast/_run")

    def test_integration_proof(self):
        def verdict(name, summary, app=None, tail=""):
            project = suite.project_for(self.root, name)
            folder = suite.FOLDERS.get(name, "snow_" + name)
            user = project / "builds/verify" / folder / "appdata"
            log = self.root / (name + ".log")
            log.write_text("Godot Engine v4.8.stable\n" + summary + "\n" + tail, "utf8")
            return suite.judge(self.root, dict(key=name, log=log.name, code=0, appdata=str(app or user)))["status"]

        river = "RIVER_EXCHANGE 627 checks 0 failures"
        self.assertEqual(verdict("river_exchange", river), "PASS")
        self.assertEqual(verdict("river_exchange", river, self.root), "FAIL")
        self.assertEqual(verdict("river_exchange", river.replace("627", "626")), "FAIL")
        self.assertEqual(verdict("river_exchange", river, tail="ERROR: Timer\n"), "FAIL")
        self.assertEqual(verdict("river_exchange", river, tail=river), "FAIL")
        for name, line in [
            ("garden_window_visitors", 'VISITOR_TEST_RESULT checks=152 failures=0 metrics={"frames":1}'),
            ("autonomous_daily_05", "HY_AUTONOMOUS_DAILY_05 checks=208 failures=0 samples=7"),
            ("autonomous_daily_outdoors", "HY_AUTONOMOUS_DAILY_OUTDOORS checks=219 failures=0 samples=13"),
            ("fridge_last_three", "snow_fridge_last_three checks=223 failures=0 rendered=false layout= shots=0 taps=0"),
            ("stair_walk_substeps", "SUMMARY mode=normal checks=1457 errors=0 rendered_frames=1367 subticks=1377"),
            ("breakfast_stall", "snow_breakfast_stall 357 checks, 0 failures"),
        ]:
            self.assertEqual(verdict(name, line), "FAIL", name)

    def test_launch_equivalence(self):
        selected = {"daily_access", "yard_props", "mode_boundary", "nye_meal",
                    "nye_concert_stage", "nye_tracks_turn", "nye_idle", "nye_wall", "family_tracks", "nye_supper",
                    "nye_snap"}
        normal, variants = suite.plan(selected, selected)
        keys = normal + variants
        self.assertEqual(len(keys), len(set(keys)))
        self.assertEqual(keys.count("nye_meal.cook"), 1)
        self.assertEqual(keys.count("nye_meal.cook-cancel"), 1)

        def commands(compact):
            run = self.root / str(compact)
            asset = run / "game/art/large.glb"
            asset.parent.mkdir(parents=True)
            asset.write_bytes(self.asset.read_bytes())
            suite.copy_variants(run, variants, compact)
            records = {}
            with patch.object(suite.subprocess, "Popen") as popen:
                process = popen.return_value.__enter__.return_value
                process.poll.return_value = process.returncode = 0
                for key in keys:
                    project = suite.project_for(run, key)
                    row = suite.execute("godot", project, run, key, 1)
                    self.assertEqual(row["code"], 0)
                    records[key] = [arg.replace(str(run), "RUN") for arg in row["command"]]
                    self.assertEqual(row["appdata"], popen.call_args.kwargs["env"]["APPDATA"])
                    self.assertEqual(popen.call_args.kwargs["cwd"], project)
                self.assertEqual(popen.call_count, len(keys))
            return records

        default = commands(False)
        self.assertEqual(default, commands(True))
        self.assertEqual(len({tuple(cmd) for cmd in default.values()}), len(keys))
        self.assertEqual(default["nye_meal.cook"][-2:], ["--errand", "--cook"])
        self.assertEqual(default["nye_meal.cook-cancel"][-3:], ["--errand", "--cook", "--cancel"])
        self.assertEqual(default["nye_meal.cancel"][-2:], ["--errand", "--cancel"])
        self.assertIn("--expect-missing", default["yard_props.missing"])
        self.assertIn("--mode=misfile", default["mode_boundary.misfile"])
        self.assertIn("--touch-preview", default["daily_access.touch"])
        self.assertEqual(default["nye_concert_stage"][-5:],
                         ["--free-life", "--isolated", "--touch-preview", "--mobile-budget", "--concert-clip"])
        self.assertEqual(default["nye_tracks_turn"][-4:],
                         ["--free-life", "--isolated", "--touch-preview", "--mobile-budget"])
        for mode, flags in suite.TRACK_VARIANTS.items():
            command = default["nye_tracks_turn." + mode]
            self.assertEqual(command[-(4 + len(flags)):], default["nye_tracks_turn"][-4:] + flags)
        self.assertIn("--touch-preview", default["nye_idle.touch"])
        self.assertNotIn("--touch-preview", default["nye_idle"])
        self.assertEqual(default["nye_idle.narrow"][-2:], ["--touch-preview", "--idle-narrow"])
        self.assertEqual(default["nye_idle.nc031"][-3:], ["--", "--touch-preview", "--idle-nc031"])
        self.assertEqual(suite.project_for(self.root, "nye_idle.nc031"), self.root / "game")
        self.assertEqual(default["nye_snap"][-3:], ["--", "--free-life", "--isolated"])
        self.assertEqual(suite.project_for(self.root, "nye_snap"), self.root / "game")
        self.assertEqual(default["nye_wall"][-2:], ["--free-life", "--isolated"])
        self.assertEqual(default["nye_supper"][-3:], ["--free-life", "--isolated", "--touch-preview"])
        self.assertEqual(default["nye_supper.place-interrupts"][-4:],
                         ["--free-life", "--isolated", "--touch-preview", "--place-interrupts"])
        self.assertNotIn("nye_wall_views", default)

    def test_copy_boundaries(self):
        files = ["art/props/yard/shovel.tscn", "art/small.png", ".godot/imported/a.ctex",
                 ".godot/imported/a.md5", ".godot/editor/a.ctex", "builds/verify/result.png",
                 "tests/case.gd", "project.godot"]
        for rel in files:
            file = self.project / rel
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_bytes(b"B" * (1 if rel == "art/small.png" else 131072))
        digest = suite.fingerprint(self.asset)
        result = suite.copy_variants(self.root, self.keys, compact=True)
        shared = {"art/large.glb", ".godot/imported/a.ctex"}
        self.assertLessEqual(set(result["links"]), shared)
        self.assertEqual(result["saved_bytes"], sum(result["links"].values()) * 131072)
        for rel, count in result["links"].items():
            self.assertEqual(count, len(self.keys))
            self.assertEqual((self.project / rel).stat().st_nlink, count + 1)
        for key in self.keys:
            target = suite.project_for(self.root, key)
            for rel in files + ["art/large.glb"]:
                src, dst = self.project / rel, target / rel
                if key.endswith(".missing") and rel.endswith("shovel.tscn"):
                    self.assertFalse(dst.exists())
                    continue
                self.assertEqual(src.samefile(dst), rel in result["links"])
                self.assertEqual(suite.fingerprint(src), suite.fingerprint(dst))
                if rel in result["links"]:
                    with self.assertRaises(PermissionError):
                        with dst.open("r+b"):
                            pass
            (target / "builds/verify/result.png").write_bytes(b"output")
            self.assertEqual((self.project / "builds/verify/result.png").stat().st_size, 131072)
        self.assertEqual(suite.fingerprint(self.asset), digest)
        self.assertTrue((self.project / files[0]).exists())
        if not result["links"]:
            self.skipTest("当前权限或文件系统只支持复制，已核对独立副本")

    def test_default_and_failed_link_copy(self):
        suite.copy_variants(self.root, self.keys[:1])
        self.assertFalse(self.asset.samefile(self.root / "touch/game/art/large.glb"))
        self.assertTrue(self.asset.stat().st_mode & 0o222)
        with patch.object(os, "link", side_effect=OSError("unsupported")):
            result = suite.copy_variants(self.root, self.keys[1:2], compact=True)
        copy = self.root / "missing/game/art/large.glb"
        self.assertFalse(self.asset.samefile(copy))
        self.assertEqual(copy.read_bytes(), self.asset.read_bytes())
        self.assertEqual(result["saved_bytes"], 0)

    def test_foreign_link_rejected_before_chmod(self):
        outside = self.root / "foreign.glb"
        try:
            os.link(self.asset, outside)
        except OSError as exc:
            self.skipTest(str(exc))
        with self.assertRaises(ValueError):
            suite.copy_variants(self.root, self.keys, compact=True)
        self.assertTrue(outside.stat().st_mode & 0o222)
        self.assertEqual(outside.stat().st_nlink, 2)
        self.assertEqual(outside.read_bytes(), b"A" * 131072)


class EvidenceTests(unittest.TestCase):
    def test_wall_arrivals(self):
        rows = [
            f'ARRIVE {i} p=(3.65, {y}) name=客厅照片墙 '
            '{ "visible": false, "busy": false, "zone": 1, "spots": [(3.65, 3.45), (3.65, 5.65)], '
            f'"occupants": {who}, "fixed_occupants": {who}, "photos": [] }}'
            for i, (y, who) in enumerate([("3.45", "[[0], []]"), ("5.65", "[[0], [1]]")])
        ]
        reasons = []
        suite.check_wall_arrivals(rows, reasons)
        self.assertEqual(reasons, [])
        for bad in (rows[::-1], rows[:1], rows + rows[:1],
                    [rows[0], rows[1].replace("5.65", "5.64", 1)],
                    [rows[0], rows[1].replace("[1]", "[2]", 1)],
                    [rows[0], rows[1].replace('"fixed_occupants": [[0], [1]], ', '')],
                    [rows[0], rows[1].replace('fixed_occupants": [[0]', 'fixed_occupants": [[3]')]):
            reasons = []
            suite.check_wall_arrivals(bad, reasons)
            self.assertTrue(reasons, bad)

    def test_release_order_and_photo(self):
        releases = [
            "TRACKS_RELEASE case=auto natural_steps=39 diary=1 photos=0",
            "TRACKS_RELEASE case=stick natural_steps=0 diary=1 photos=0",
            "TRACKS_RELEASE case=hold natural_steps=0 diary=1 photos=0",
            "TRACKS_RELEASE case=replace natural_steps=0 diary=1 photos=0",
            "TRACKS_RELEASE case=task natural_steps=0 diary=1 photos=0",
        ]
        photo = "TRACKS_RELEASE case=photo natural_steps=0 diary=1 photos=1"
        clip = "TRACKS_CLIP fps=20 samples=40 steps=40 frames=0"
        summary = "TRACKS_WALK 1377 checks, 0 failures, 19 walks, 194 taps, 0 swipes, 3 finishes, 4 marks, 0 PNG"

        def validate(rows, rendered=False):
            reasons = []
            suite.check_tracks_release(rows, reasons, rendered=rendered)
            return reasons

        self.assertFalse(validate([clip, *releases, summary]))
        self.assertFalse(validate([*releases, photo, summary], rendered=True))
        self.assertTrue(validate([*releases, photo, summary]))
        self.assertTrue(validate([*releases, summary], rendered=True))
        self.assertTrue(validate([*releases, clip, summary]))
        self.assertTrue(validate([*releases, summary, photo]))
        for i, row in enumerate(releases):
            self.assertTrue(validate(releases[:i] + releases[i+1:] + [summary]), row)
            self.assertTrue(validate(releases + [row, summary]), row)
            for changed in (row.replace("diary=1", "diary=2"), row.replace("photos=0", "photos=1"),
                            row.replace("natural_steps=39", "natural_steps=0").replace("natural_steps=0", "natural_steps=1")):
                self.assertTrue(validate(releases[:i] + [changed] + releases[i+1:] + [summary]), changed)
        self.assertTrue(validate([*reversed(releases), summary]))

    def test_missing_unknown_or_wrong_launch(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp)
            key = "nye_opening_camera"
            project = suite.project_for(run, key)
            with patch.object(suite.subprocess, "Popen") as popen:
                process = popen.return_value.__enter__.return_value
                process.poll.return_value = process.returncode = 0
                record = suite.execute("godot", project, run, key, 1)
            log = run / record["log"]
            self.assertEqual(suite.judge(run, record)["status"], "FAIL")
            sample = "Godot Engine v4.8.stable\nNYE_CAMERA checks=10 failures=0\n"
            log.write_text(sample, encoding="utf8")
            self.assertEqual(suite.judge(run, record)["status"], "PASS")
            for wrong in (dict(key="unregistered"), dict(key=key + ".unknown"), dict(code=1),
                          dict(error="报错"), dict(log="absent.log"), dict(command=record["command"][:-1]),
                          dict(command=[str(run / "other") if arg == str(project) else arg
                                        for arg in record["command"]])):
                self.assertEqual(suite.judge(run, dict(record, **wrong))["status"], "FAIL", wrong)
            for line in ("ERROR: invalid", "SCRIPT ERROR: invalid", "FAIL test", "Parse Error: invalid"):
                log.write_text(sample + line, encoding="utf8")
                self.assertEqual(suite.judge(run, record)["status"], "FAIL", line)

    def test_snap_evidence_and_stale_dependencies(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp)
            key = "nye_snap"
            project = suite.project_for(run, key)
            for rel in suite.SNAP_SOURCES:
                path = project / rel
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes((suite.GAME / rel).read_bytes())
            with patch.object(suite.subprocess, "Popen") as popen:
                process = popen.return_value.__enter__.return_value
                process.poll.return_value = process.returncode = 0
                record = suite.execute("godot", project, run, key, 1)
            log = run / record["log"]
            rows = [f"PASS 六槽独有缺图号 {i}" for i in range(6)]
            rows += [f"PASS fixture {i}" for i in range(23)]
            stages = ["SLOTS count=6 photos_each=41 bytes=123"]
            stages += [f"TIMING {stage} us first=4 p50=1 p95=2 max=3"
                       for stage in ("read_hash", "pick", "save_diary")]
            summary = "SNOW_NYE_SNAP checks=30 failures=0 complete=true"
            collision = "PASS 旧主线单照与日常无摘要照同号，拒读且原片和六槽不变"
            valid = rows + stages + [collision, summary]

            def status(lines, **changes):
                log.write_text("\n".join(["Godot Engine v4.8.stable", *lines]), encoding="utf8")
                return suite.judge(run, dict(record, **changes))["status"]

            self.assertEqual(status(valid), "PASS")
            for wrong in (valid[1:], valid + [summary], [summary] + valid[:-1],
                          [rows[1], rows[0], *valid[2:]], rows + stages[:-1] + [collision, summary],
                          rows + stages + [summary],
                          rows + stages + ["PASS fixture 23", summary],
                          rows[:-1] + stages + [collision, collision, summary],
                          rows + stages + [collision, summary.replace("30", "29")],
                          rows + stages + [collision, summary.replace("30", "28")],
                          rows + stages + [collision, summary.replace("complete=true", "complete=false")],
                          valid + ["SNOW_NYE_SNAP_BAD checks=4 failures=0 complete=true"],
                          valid + ["ERROR: ConfigFile parse error at <string>:1: Expected value, got 'EOF'."]):
                self.assertEqual(status(wrong), "FAIL", wrong)
            for changes in (dict(code=None), dict(code=1), dict(summary_exit=True), dict(error="运行超时"),
                            dict(command=record["command"] + ["--bad-slot"]),
                            dict(command=[str(run / "other") if arg == str(project) else arg
                                          for arg in record["command"]])):
                self.assertEqual(status(valid, **changes), "FAIL", changes)
            for rel in suite.SNAP_SOURCES:
                path = project / rel
                old = path.read_bytes()
                path.write_bytes(b"stale")
                self.assertEqual(status(valid), "FAIL", rel)
                path.write_bytes(old)

    def test_companions_close_and_snapshot(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp)
            key = "companions"
            project = suite.project_for(run, key)
            path = project / "tests/snow_companions.gd"
            path.parent.mkdir(parents=True)
            script = suite.GAME / "tests/snow_companions.gd"
            text = script.read_text("utf8")
            path.write_bytes(text.replace("\n", "\r\n").encode("utf8"))
            with patch.object(suite.subprocess, "Popen") as popen:
                process = popen.return_value.__enter__.return_value
                process.poll.return_value = process.returncode = 0
                record = suite.execute("godot", project, run, key, 1)
            log = run / record["log"]
            close = "PANEL_CLOSE frames=2 elapsed=0.5 blocked=true closed=true clean_release=true"
            summary = "Snow companions: 1612 checks, 0 failures, 1 skipped"

            def status(lines, **changes):
                log.write_text("\n".join(["Godot Engine v4.8.stable", *lines]), encoding="utf8")
                return suite.judge(run, dict(record, **changes))["status"]

            self.assertEqual(status([close, summary]), "PARTIAL")
            self.assertEqual(status([close, "Snow companions: 1616 checks, 0 failures, 0 skipped"]), "PASS")
            self.assertEqual(status([close, summary.replace("1 skipped", "0 skipped")]), "FAIL")
            for wrong in ([summary], [summary, close], [close, close, summary],
                          [close.replace("frames=2", "frames=121"), summary],
                          [close.replace("elapsed=0.5", "elapsed=1.01"), summary],
                          [close, summary.replace("1612", "1611")],
                          [close, summary.replace("0 failures", "1 failures")]):
                self.assertEqual(status(wrong), "FAIL", wrong)
            for flag in ("blocked", "closed", "clean_release"):
                self.assertEqual(status([close.replace(flag + "=true", flag + "=false"), summary]), "FAIL")
            for changes in (dict(code=None), dict(code=1), dict(summary_exit=True), dict(error="运行超时"),
                            dict(command=[str(run / "other") if arg == str(project) else arg
                                          for arg in record["command"]])):
                self.assertEqual(status([close, summary], **changes), "FAIL", changes)
            path.write_bytes(b"stale")
            self.assertEqual(status([close, summary]), "FAIL")
            path.unlink()
            self.assertEqual(status([close, summary]), "FAIL")

    def test_place_interrupts(self):
        kitchen = " page=家庭厨房"
        meal = ["TAP " + name + kitchen for name in (
            "便当与留饭", "换一位伙伴", "Banban", "换饭盒或留饭", "留饭", "再装一道", "胡萝卜浓汤",
            "给晚归的你", "放在餐桌", "慢慢吃，等你讲今天的事。", "把饭留在餐桌")]
        lines = ["Godot Engine v4.8.stable",
                 "TRAVEL 前院雪人 by Banban steps=93 final=(6.82, 17.61) zone=0 near=前院雪人", *meal]
        for action in ("收起", "换人", "切页", "无动画", "取回", "读档", "换户"):
            lines.extend(meal)
            if action == "切页":
                lines.append("TAP 手记" + kitchen)
            if action == "取回":
                lines.append("TAP 取回这份饭" + kitchen)
            lines.append("PLACE_INTERRUPT " + action)
        lines.append("NYE_SUPPER 490 checks, 0 failures, 1 walks, 9 reloads, 0 views")
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp)
            path = run / "supper.log"
            record = dict(key="nye_supper.place-interrupts", code=0, log=path.name)
            path.write_text("\n".join(lines), encoding="utf8")
            self.assertEqual(suite.judge(run, record)["status"], "PASS")
            self.assertEqual(suite.judge(run, dict(record, key="nye_supper"))["status"], "FAIL")
            for i in range(1, len(lines)):
                path.write_text("\n".join(lines[:i] + lines[i+1:]), encoding="utf8")
                self.assertEqual(suite.judge(run, record)["status"], "FAIL", lines[i])
            for old, new in (("9 reloads", "8 reloads"), ("1 walks", "3 walks"), ("0 failures", "1 failures"),
                             ("PLACE_INTERRUPT 换户", "PLACE_INTERRUPT 读档"), ("490 checks", "343 checks")):
                path.write_text("\n".join(lines).replace(old, new), encoding="utf8")
                self.assertEqual(suite.judge(run, record)["status"], "FAIL", new)

    def test_concert_exit_and_replay(self):
        def taps(*names):
            return [f"TAP {name} page=小家音乐会" for name in names]

        lines = [
            "Godot Engine v4.8.stable",
            *taps("Bobo", "Bibi", "离开", "Bobo", "Bibi"),
            "ECHO 双指从回音滑入拍区，晚 221 ms 再按 clock=6.221 hits=[1, 0, 0] missed=1 applause=4.8",
            *taps("继续", "暂停", "重来", "离开", "Bibi", "Bobo", "先排练"),
            "INTRO seconds=3 pulses=8", "AUDIENCE lead1=-12.0 lead2=-5.0 pot1=(1, 2) pot2=(3, 4)",
            *taps("暂停", "离开"),
            "CONCERT_EXIT blocked=true released=true drawer=false",
            "CONCERT_REOPEN first=true page=生活",
            *taps("Bobo", "Bibi", "先排练"),
            "KEY 1 clock=4.72 meter=0.93 hits=[0, 0, 0] area=a grip=b head=c pot=d",
            "KEY 2 clock=5.39 meter=0.49 hits=[1, 0, 0] area=a grip=b head=c pot=d",
            "CONCERT_SEGMENT 1 range=000-047 first=4.2 last=6.55 area=a pixels=p",
            "KEY 3 clock=14.32 meter=0.93 hits=[7, 0, 0] area=a grip=b head=c pot=d",
            "KEY 4 clock=14.4 meter=0.0 hits=[7, 1, 0] area=a grip=b head=c pot=d",
            "CONCERT_SEGMENT 2 range=048-095 first=13.0 last=15.35 area=a pixels=p",
            'PROGRAM { "shows": 1, "player": 0, "leads": [1, 2], "hits": [7, 8, 12] } arcade={ "tickets": 17, "delay": 0 }',
            "TAP 回到屋里拍合照 page=",
            *taps("Bobo", "Bibi"),
            'REPLAY clock=40.0 active=false missed=27 program={ "hits": [7, 8, 12], "leads": [1, 2], "player": 0, "shows": 1 }',
            *taps("离开"),
            "CONCERT_CLIP fps=20 samples=96 steps=94 frames=0",
            "CONCERT_WALK 4635 checks, 0 failures, 0 frames, 0 photos, 101 taps",
        ]
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp)
            log = run / "stage.log"
            record = dict(key="nye_concert_stage", code=0, log=log.name)
            log.write_text("\n".join(lines), encoding="utf8")
            self.assertEqual(suite.judge(run, record)["status"], "PASS")
            for i in range(1, len(lines)):
                log.write_text("\n".join(lines[:i] + lines[i+1:]), encoding="utf8")
                self.assertEqual(suite.judge(run, record)["status"], "FAIL", lines[i])
            exit_at = lines.index("CONCERT_EXIT blocked=true released=true drawer=false")
            swapped = lines.copy()
            swapped[exit_at:exit_at+2] = reversed(swapped[exit_at:exit_at+2])
            for wrong in (swapped, lines + [lines[exit_at]],
                          lines + ["FAIL 旧触点穿透"], lines + ["ERROR: Shader compilation failed."]):
                log.write_text("\n".join(wrong), encoding="utf8")
                self.assertEqual(suite.judge(run, record)["status"], "FAIL")

    def test_merged_tracks_sources_and_partial_evidence(self):
        reasons = []
        suite.check_sources(suite.GAME, {**suite.TRACK_SOURCES,
                            "tests/snow_nye_tracks_turn.gd": suite.TURN_SCRIPT_SHA256,
                            "tests/snow_family_tracks.gd": suite.FAMILY_TRACKS_SHA256}, reasons)
        self.assertEqual(reasons, [])
        for key, summary in [
            ("family_tracks", "SNOW_FAMILY_TRACKS checks=181 failures=0"),
            ("window_photo_ui", "WINDOW_PHOTO_UI 63 checks, 0 failures, 2 shutters, 0 PNG, 6 taps"),
            ("jan_garden_pass", "SUMMARY baseline=false checks=97 failures=0"),
        ]:
            with self.subTest(key=key), tempfile.TemporaryDirectory() as tmp:
                run = Path(tmp)
                (run / "case.log").write_text("Godot Engine v4.8.stable\n" + summary, encoding="utf8")
                record = dict(key=key, log="case.log", code=0)
                self.assertEqual(suite.judge(run, record, project=suite.GAME)["status"], "FAIL")

    def test_wall_and_tracks_coverage(self):
        for key, summary in (
                ("nye_wall", "SNOW_NYE_WALL checks=118 failures=0 complete=true"),
                ("family_tracks", "SNOW_FAMILY_TRACKS checks=172 failures=0"),
                ("nye_tracks_turn.clip", "TRACKS_WALK 1250 checks, 0 failures, 19 walks, 194 taps, 0 swipes, 3 finishes, 4 marks, 0 PNG")):
            with tempfile.TemporaryDirectory() as tmp:
                run = Path(tmp)
                log = run / "case.log"
                log.write_text("Godot Engine v4.8.stable\n" + summary, encoding="utf8")
                result = suite.judge(run, dict(key=key, log=log.name, code=0))
                self.assertEqual(result["status"], "FAIL")
                self.assertEqual(result["summary"], summary)
                self.assertTrue(result["reasons"])


class IdleTests(unittest.TestCase):
    # 合成样本与在途开发脚本分离，另测脚本换版拦截。
    def setUp(self):
        primary = {
            "tests/snow_nye_idle.gd": ("IDLE_SCRIPT_SHA256", b"synthetic idle fixture"),
            "snow_street/friend_habits_idle.gd": ("IDLE_LOGIC_SHA256", b"synthetic logic"),
            "snow_street/photo_wall_view.gd": ("WALL_VIEW_SHA256", b"synthetic frame"),
        }
        self.sources = {rel: data for rel, (_, data) in primary.items()}
        for name, data in primary.values():
            mock = patch.object(suite, name, hashlib.sha256(data).hexdigest())
            mock.start()
            self.addCleanup(mock.stop)
        dependencies = {rel: rel.encode() for rel in suite.IDLE_DEPENDENCIES}
        self.sources.update(dependencies)
        mock = patch.object(suite, "IDLE_DEPENDENCIES",
                            {rel: hashlib.sha256(data).hexdigest() for rel, data in dependencies.items()})
        mock.start()
        self.addCleanup(mock.stop)

    def write_sources(self, project):
        for rel, data in self.sources.items():
            path = project / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)

    def test_pair_and_route_coverage(self):
        order = [(0, 1), (3, 0), (4, 3), (0, 2), (4, 0), (3, 1), (1, 4), (2, 3), (1, 2), (2, 4)]
        pose = "[X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0), O: (0.0, 25.6, 31.2)]"
        pairs = [f"PAIR [{a}, {b}] first {pose} reply 7.0" for a, b in order]
        routes = [f"ROUTE 客厅 {i} first false answer false" for i in range(5)]
        routes.append("ROUTES 客厅 0/5")
        routes.extend(f"ROUTE 沙发 {i} first true answer true" for i in range(5))
        routes.append("ROUTES 沙发 5/5")
        square = ("SQUARE [P: (0.0, 0.0), S: (1280.0, 1280.0)] "
                  "default [P: (-184.8, 185.7), S: (102.4, 139.8)] after [P: (222.4, 189.2), S: (103.7, 94.1)]")
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp)
            log = run / "idle.log"
            for key, size, canvas, touch, count in (
                    ("nye_idle", "1280, 800", 800, "false", 388),
                    ("nye_idle.touch", "1280, 800", 800, "true", 424),
                    ("nye_idle.narrow", "960, 720", 960, "true", 424)):
                record = dict(key=key, code=0, log=log.name)
                view = f"VIEW ({size}) [P: (0.0, 0.0), S: (1280.0, {canvas}.0)] touch {touch}"
                lines = ["Godot Engine v4.8.stable", view, *pairs, *routes[:6]]
                for i in range(5):
                    if touch == "true":
                        paper_width = 77 if key.endswith(".narrow") else 64
                        lines.append(f"TOUCH {i} default [P: (124.5, 116.1), S: ({paper_width}.0, 87.4)] "
                                     f"after [P: (377.9, 117.2), S: ({paper_width}.1, 59.0)]")
                    lines.append(routes[6+i])
                lines.append(routes[-1])
                if touch == "true":
                    lines.append(square)
                lines.append(f"SNOW_NYE_IDLE checks={count} failures=0")
                project = suite.project_for(run, key)
                self.write_sources(project)
                log.write_text("\n".join(lines), encoding="utf8")
                self.assertEqual(suite.judge(run, record)["status"], "PASS", key)
                for missing in lines[1:]:
                    log.write_text("\n".join(line for line in lines if line != missing), encoding="utf8")
                    self.assertEqual(suite.judge(run, record)["status"], "FAIL", missing)
                for old, new in [(pairs[0], pairs[1]), (routes[0], routes[1]), ("沙发 5/5", "沙发 4/5"),
                                 ("reply 7.0", "reply 0.0"), ("first true answer true", "first true answer false"),
                                 (f"checks={count}", "checks=487"), (f"checks={count}", "checks=409"),
                                 (f"checks={count}", "checks=388" if touch == "true" else "checks=424"),
                                 (f"checks={count}", "checks=1"), ("failures=0", "failures=1")]:
                    log.write_text("\n".join(lines).replace(old, new), encoding="utf8")
                    self.assertEqual(suite.judge(run, record)["status"], "FAIL", new)
                if touch == "true":
                    for old, new in (("-184.8", "-10.5"), ("TOUCH 1", "TOUCH 0"),
                                     ("377.9", "124.5"), ("87.4", "0.0"), ("102.4", "112.0"),
                                     ("117.2", "1280.0")):
                        log.write_text("\n".join(lines).replace(old, new), encoding="utf8")
                        self.assertEqual(suite.judge(run, record)["status"], "FAIL", new)
                    for case in (lines + [square], lines + ["FAIL 轻转后每帧头顶和避让"],
                                 lines + ["FAIL 轻转后自然同看"], lines + ["TOUCH 4 default"]):
                        log.write_text("\n".join(case), encoding="utf8")
                        self.assertEqual(suite.judge(run, record)["status"], "FAIL")
                for stale in ("NC031_SCHEDULE checks=141 failures=0", "SNOW_NYE_IDLE checks=203 failures=0"):
                    log.write_text("\n".join(lines + [stale]), encoding="utf8")
                    self.assertEqual(suite.judge(run, record)["status"], "FAIL", stale)
                log.write_text("\n".join(lines), encoding="utf8")
                for rel in self.sources:
                    source = project / rel
                    old = source.read_bytes()
                    source.write_text("不同版本", encoding="utf8")
                    self.assertEqual(suite.judge(run, record)["status"], "FAIL", source)
                    source.write_bytes(old)

    def test_nc031_stage_order_and_counts(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp)
            key = "nye_idle.nc031"
            project = suite.project_for(run, key)
            self.write_sources(project)
            log = run / (key + ".log")
            record = dict(key=key, code=0, log=log.name)
            stages = [
                "NC031_SCHEDULE checks=141 failures=0",
                "NC031_MOMENTS checks=43 failures=0",
                "NC031_OFFER checks=19 failures=0",
                "SNOW_NYE_IDLE checks=203 failures=0",
            ]

            def status(lines):
                log.write_text("\n".join(["Godot Engine v4.8.stable", *lines]), encoding="utf8")
                return suite.judge(run, record)["status"]

            self.assertEqual(status([stages[0], "NC031_DRAW solo look [4]", stages[1],
                                     "NC031_UNCOVER slot=3 at=19.888", *stages[2:]]), "PASS")
            for index, line in enumerate(stages):
                for wrong in ([], [line, line], [line.replace("failures=0", "failures=1")],
                              [line.replace("checks=", "checks=0")]):
                    self.assertEqual(status(stages[:index] + wrong + stages[index + 1:]), "FAIL", wrong)
            for wrong in ([stages[1], stages[0], *stages[2:]], [*stages[:2], stages[3], stages[2]],
                          [stages[0].replace("141", "140"), stages[1].replace("43", "44"), *stages[2:]],
                          [*stages, "SNOW_NYE_IDLE checks=424 failures=0"], [*stages, "ROUTES 沙发 5/5"]):
                self.assertEqual(status(wrong), "FAIL", wrong)
            self.assertEqual(status(stages), "PASS")
            for rel in self.sources:
                path = project / rel
                old = path.read_bytes()
                path.write_bytes(b"stale")
                self.assertEqual(suite.judge(run, record)["status"], "FAIL", rel)
                path.write_bytes(old)


class MealTests(unittest.TestCase):
    def test_nc022_evidence(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp)
            log = run / "meal.log"
            summary = "NYE_MEAL 90 checks, 0 failures, 0 returns, 12 taps, 0 swipes, 0 frames"
            bills = {"cook": "NC022 cancel=false price=8 stock=[0, 1, 0] runner=1",
                     "cook-cancel": "NC022 cancel=true price=4 stock=[0, 0, 0] runner=0"}
            for variant, bill in bills.items():
                record = dict(key="nye_meal." + variant, log=log.name, code=0)
                for line in [bill, "", bill + "\n" + bill, bill.replace("runner=", "runner=2"),
                             bill.replace("stock=[0,", "stock=[1,"), bill.replace("price=", "price=9"),
                             bill.replace("cancel=", "cancel=unknown")]:
                    log.write_text(f"Godot Engine v4.8.stable\n{line}\n{summary}\n", encoding="utf8")
                    self.assertEqual(suite.judge(run, record)["status"], "PASS" if line == bill else "FAIL")
                for wrong in [summary.replace("90 checks", "0 checks"), summary.replace("0 returns", "1 returns"),
                              summary.replace("0 failures", "1 failures"), summary + "\n" + summary]:
                    log.write_text(f"Godot Engine v4.8.stable\n{bill}\n{wrong}\n", encoding="utf8")
                    self.assertEqual(suite.judge(run, record)["status"], "FAIL")


class BatchTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.run_dir = Path(temp.name).resolve()
        self.manifest = dict(keys=["family_decor", "nye_opening_camera", "nye_wall"],
                             jobs=1, timeout=5, media={}, pending=[], skipped={}, version="4.8")

    def run_batch(self):
        with patch("sys.stdout", new_callable=io.StringIO):
            results = suite.run_batch("godot", self.run_dir, self.manifest)
            self.assertEqual(suite.report(self.run_dir, self.manifest, results), 1)
        raw = (self.run_dir / "raw.jsonl").read_text("utf8").splitlines()
        report = json.loads((self.run_dir / "report.json").read_text("utf8"))
        return [json.loads(line) for line in raw], report

    def execute(self, engine, project, run, key, timeout, stop):
        log = run / (key + ".log")
        log.write_text("Godot Engine v4.8.stable\nSNOW_FAMILY_DECOR 7 checks 0 failures\n", "utf8")
        return dict(key=key, log=log.name, code=0, seconds=0)

    def test_judge_failure_drains_only_submitted_work(self):
        self.manifest["jobs"] = 2
        with patch.object(suite, "execute", side_effect=self.execute) as launch, \
                patch.object(suite, "judge", side_effect=ValueError("bad evidence")):
            raw, report = self.run_batch()
        self.assertEqual(launch.call_count, 2)
        self.assertEqual({row["key"] for row in raw}, set(self.manifest["keys"][:2]))
        self.assertTrue(all(row["code"] == 0 and "judge_error" not in row for row in raw))
        self.assertEqual(report["counts"], {"FAIL": 2})
        self.assertEqual(report["missing"], ["nye_wall"])
        self.assertEqual(report["manifest"]["not_started"], ["nye_wall"])
        self.assertTrue(all("judge_error" in row for row in report["results"]))

    def test_launch_failure_has_no_invented_exit_code(self):
        with patch.object(suite, "execute", side_effect=OSError("cannot start")) as launch:
            raw, report = self.run_batch()
        self.assertEqual(launch.call_count, 1)
        self.assertIsNone(raw[0]["code"])
        self.assertIn("cannot start", raw[0]["error"])
        self.assertEqual(report["counts"], {"FAIL": 1})
        self.assertEqual(report["manifest"]["not_started"], self.manifest["keys"][1:])

    def test_raw_record_is_flushed_before_judgement(self):
        self.manifest["keys"] = ["family_decor"]
        seen = []
        judge = suite.judge

        def inspect_raw(run, record):
            seen.append(json.loads((run / "raw.jsonl").read_text("utf8")))
            raise RuntimeError("judge failed after reading raw result")

        with patch.object(suite, "execute", side_effect=self.execute), \
                patch.object(suite, "judge", side_effect=inspect_raw):
            raw, report = self.run_batch()
        self.assertEqual(seen, raw)
        self.assertEqual(report["counts"], {"FAIL": 1})
        self.assertEqual(judge(self.run_dir, raw[0])["status"], "PASS")

    def test_interrupt_keeps_exit_code(self):
        def interrupt_after_exit(tasks, **kwargs):
            original_wait(tasks, **kwargs)
            waiter.side_effect = original_wait
            raise KeyboardInterrupt

        original_wait = suite.wait
        with patch.object(suite, "execute", side_effect=self.execute) as launch, \
                patch.object(suite, "wait", side_effect=interrupt_after_exit) as waiter:
            raw, report = self.run_batch()
        self.assertEqual(launch.call_count, 1)
        self.assertEqual(raw[0]["code"], 0)
        self.assertEqual(report["manifest"]["stopped"], "用户中断")
        self.assertEqual(report["manifest"]["not_started"], self.manifest["keys"][1:])

    def test_interrupt_during_judgement_stops_refill(self):
        stop = suite.Event()
        judge = suite.judge

        def interrupt(run, record):
            stop.set()
            return judge(run, record)

        with patch.object(suite, "execute", side_effect=self.execute) as launch, \
                patch.object(suite, "judge", side_effect=interrupt), \
                patch("sys.stdout", new_callable=io.StringIO):
            results = suite.run_batch("godot", self.run_dir, self.manifest, stop)
            self.assertEqual(suite.report(self.run_dir, self.manifest, results), 1)
        self.assertEqual(launch.call_count, 1)
        self.assertEqual(self.manifest["stopped"], "用户中断")
        self.assertEqual(self.manifest["not_started"], self.manifest["keys"][1:])
        self.assertEqual(results[0]["code"], 0)

    def test_nonzero_exit_does_not_hide_later_results(self):
        def exit_codes(*args):
            result = self.execute(*args)
            if result["key"] == "family_decor":
                result["code"] = 9
            return result

        with patch.object(suite, "execute", side_effect=exit_codes):
            raw, report = self.run_batch()
        self.assertEqual([row["key"] for row in raw], self.manifest["keys"])
        self.assertEqual([row["code"] for row in raw], [9, 0, 0])
        self.assertEqual(report["missing"], [])
        self.assertEqual(report["results"][0]["status"], "FAIL")
        self.assertIn("退出码 9", report["results"][0]["reasons"])

    def test_failure_in_final_review_never_replaces_raw_record(self):
        self.manifest["keys"] = ["family_decor"]
        with patch.object(suite, "execute", side_effect=self.execute), \
                patch.object(suite, "judge", side_effect=[dict(status="PASS", reasons=[]),
                                                        ValueError("detail unavailable")]):
            raw, report = self.run_batch()
        self.assertEqual(raw[0]["code"], 0)
        self.assertNotIn("judge_error", raw[0])
        self.assertEqual(report["counts"], {"FAIL": 1})
        self.assertIn("detail unavailable", report["results"][0]["judge_error"])

    def test_process_exit_and_timeout_keep_actual_code(self):
        # 用真实 Python 子进程替代引擎。先输出同一条成功汇总，再分别退出或卡住。
        launch = suite.subprocess.Popen
        for index, (action, code) in enumerate((("sys.exit(0)", 0), ("sys.exit(7)", 7),
                                                ("time.sleep(30)", None))):
            run = self.run_dir / str(index)
            project = run / "game"
            script = ("import sys, time\n"
                      "print('Godot Engine v4.8.stable', flush=True)\n"
                      "print('SNOW_FAMILY_DECOR 7 checks 0 failures', flush=True)\n" + action)

            processes = []

            def launch_python(command, **options):
                process = launch([sys.executable, "-B", "-c", script], **options)
                processes.append(process)
                return process

            with patch.object(suite.subprocess, "Popen", side_effect=launch_python):
                record = suite.execute("godot", project, run, "family_decor", 1 if code is None else 5)
            self.assertEqual(len(processes), 1)
            self.assertEqual(record["code"], processes[0].returncode)
            self.assertNotIn("summary_exit", record)
            self.assertEqual(suite.judge(run, record)["status"], "PASS" if code == 0 else "FAIL")
            if code is None:
                self.assertEqual(record["error"], "运行超时")
                self.assertNotIn(record["code"], (None, 0))
            else:
                self.assertEqual(record["code"], code)
                self.assertNotIn("error", record)

    def test_missing_summary_and_legacy_exit_flag_fail(self):
        record = self.execute(None, None, self.run_dir, "family_decor", 5, None)
        self.assertEqual(suite.judge(self.run_dir, record)["status"], "PASS")
        for change in ({"summary_exit": True}, {"code": None}, {"error": "运行超时"}):
            self.assertEqual(suite.judge(self.run_dir, dict(record, **change))["status"], "FAIL")
        log = self.run_dir / record["log"]
        log.write_text("Godot Engine v4.8.stable\n", "utf8")
        self.assertEqual(suite.judge(self.run_dir, record)["status"], "FAIL")
