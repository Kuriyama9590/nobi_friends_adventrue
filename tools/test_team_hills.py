# -*- coding: utf-8 -*-
"""team_hills 判定器的反例回归（docs/多Agent协作改造计划.md「先让验收工具证明自己」）。

全部用临时目录与模拟报告：不运行 Godot、不读本机 walk.jsonl、不联网、不开窗口。
运行：python -X utf8 tools/test_team_hills.py -v
"""
import json
import os
import random
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import team_hills as th

class OriginPrecisionTest(unittest.TestCase):
    def test_dye_wall_half_centimeter(self):
        expected = (41.05, 71.325)
        self.assertEqual(th.parse_point("(41.050,71.325)"), expected)
        self.assertEqual(th.parse_point("41.05, 71.325"), expected)
        self.assertIsNone(th.parse_point("(41.05,71.325"))


BASE = {it["tag"]: it for it in th.baseline_document()["items"]}
BASE_TAGS = set(BASE)
# 模拟 81 栋：边数取值保证 81 门 + 337 墙 + 337 角 = 755 条，且覆盖基线用到的最大编号。
IDS = ["01", "04", "L01", "L02", "N02", "N03", "N06", "N11", "N35"] + [f"X{i:02d}" for i in range(1, 73)]
SIDES = dict.fromkeys(IDS, 4)
SIDES.update({"L01": 7, "N02": 8, "L02": 5, "N03": 5, "N35": 5, "X01": 5, "X02": 5, "X03": 5})


def vec(x, y):
    return f"({x:g}, {y:g})"


def build_rows(*, restricted=None, extra_restricted=None, override_points=None, images=False,
               issues=None, drop=None, dup=None, seed=7):
    """生成模拟 walk.jsonl 行（755 条：81 门 + 337 墙 + 337 角，随机顺序）。"""
    restricted = BASE_TAGS if restricted is None else set(restricted)
    extra_restricted = extra_restricted or {}
    rows = []
    for hid in IDS:
        n = SIDES[hid]
        rows.append({"id": hid, "point": "门", "legacy": False,
                     "p": vec(10 + len(rows), 20.5), "issues": [], "name": hid})
        for i in range(n):
            rows.append({"id": hid, "point": f"墙{i}", "legacy": False,
                         "p": vec(100 + i, 30 + len(rows) % 300), "issues": []})
        for i in range(n):
            rows.append({"id": hid, "point": f"角{i}", "legacy": False,
                         "p": vec(200 + i, 40 + len(rows) % 300), "issues": []})
    assert len(rows) == 755, len(rows)
    for row in rows:
        tag = f"{row['id']} {row['point']}"
        if tag in restricted or tag in extra_restricted:
            if tag in BASE:
                origin, blocker = BASE[tag]["origin"], BASE[tag]["blocker"]
            else:
                origin, blocker = extra_restricted[tag]
            row["legacy"] = True
            row["p"] = vec(*origin)
            row["reason"] = [blocker]
        if override_points and tag in override_points:
            row["p"] = vec(*override_points[tag])
        if images and row["point"] == "门":
            row["image"] = f"{row['id']}-门-image.jpg"
            row["obstruction"] = f"{row['id']}-门-obstruction.jpg"
    for tag, msgs in (issues or {}).items():
        for row in rows:
            if f"{row['id']} {row['point']}" == tag:
                row["issues"] = list(msgs)
                break
    if drop:
        rows = [r for r in rows if f"{r['id']} {r['point']}" != drop]
    if dup:
        rows.extend([dict(r) for r in rows if f"{r['id']} {r['point']}" == dup])
    random.Random(seed).shuffle(rows)
    return [json.dumps(r, ensure_ascii=False) for r in rows]


def build_field_log(*, count=755, old=19, errors=0, printed=(), end=True, banner=True,
                    progress=2, script_error=False):
    """模拟 hills_field.gd 控制台输出（含 Godot 横幅、进度、FAIL 明细与 FIELD END）。"""
    lines = []
    if banner:
        lines.append("Godot Engine v4.8.stable official (cccccccc)")
    for i in range(progress):
        lines.append(f"FIELD left={80 - i} 0{i + 1:02d} rows={(i + 1) * 9} errors=0 meters={100 * (i + 1)}")
    for tag in printed:
        hid, point = tag.split(" ")
        lines.append(f"FAIL {hid} {point} (12.5, 3.25) 领队越界")
    if script_error:
        lines.append("SCRIPT ERROR: Parse Error: Unexpected end of script")
        lines.append("   at: _run (res://tests/hills_field.gd:60)")
    if end:
        lines.append(f"FIELD END count={count} old={old} errors={errors} frames=12345 meters=9943.8")
    return "\n".join(lines) + "\n"


def default_edge_items(**overrides):
    """19 条基线受限点，默认全部「原方向可验证」。"""
    items = []
    for tag in sorted(BASE):
        it = {"tag": tag, "origin": list(BASE[tag]["origin"]), "blocker": BASE[tag]["blocker"],
              "why": "起点不可站", "conclusion": th.ORI}
        it.update(overrides.get(tag, {}))
        items.append(it)
    return items


def build_edge_log(items=None, *, fails=(), untested=(), summary=None, result=None,
                   header=True, banner=True, script_error=False):
    """模拟 hills_edges.gd 控制台输出（表头、逐项、SUMMARY、明细与 RESULT）。"""
    if items is None:
        items = default_edge_items()
    lines = []
    if banner:
        lines.append("Godot Engine v4.8.stable official (cccccccc)")
    if header:
        lines.append(f"=== hills_edges | 复刻旧测试 untested={len(items)} | 构成 {{ \"起点不可站\": {len(items)} }} ===")
    for no, it in enumerate(items, 1):
        lines.append(f"#{no:02d} {it['tag']} | {it['why']} | 原点({it['origin'][0]:.2f},{it['origin'][1]:.2f})"
                     f" 实际侧={it.get('side', '外')} | 阻挡: {it['blocker']}")
        lines.append(f"     {it['conclusion']}: 从(1.00,2.00)实走3次站到原点；逐步未穿墙未越障")
    kinds = {k: 0 for k in th.EDGE_KINDS}
    for it in items:
        kinds[it["conclusion"]] += 1
    if summary is None:
        summary = (f"SUMMARY | {th.ORI} {kinds[th.ORI]} | {th.EDGE_REACHED} {kinds[th.EDGE_REACHED]}"
                   f" | {th.NEVER} {kinds[th.NEVER]} | 合计 {len(items)}")
    lines.append(summary)
    if fails:
        lines.append(f"FAIL | 实走穿墙/越障或接口: {len(fails)}")
        lines.extend(f"  - {t}" for t in fails)
    else:
        lines.append("OK   | 实走穿墙/越障或接口: 0")
    if untested:
        lines.append(f"UNTESTED | {th.NEVER}: {len(untested)}")
        lines.extend(f"  - {t}" for t in untested)
    else:
        lines.append(f"OK   | {th.NEVER}: 0")
    if script_error:
        lines.append("SCRIPT ERROR: Invalid call to function 'walkable' in base 'Node3D'")
    if result is None:
        status = "FAIL" if fails else "PASS"
        result = (f"RESULT: {status} (fails={len(fails)}, 原方向已验证 {kinds[th.ORI]}/{len(items)}；"
                  "PASS 仅指实走未发现穿墙越障)")
    lines.append(result)
    return "\n".join(lines) + "\n"


class JudgeTestCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)

    def write_baseline(self):
        path = self.tmp / "hills_baseline.json"
        path.write_text(json.dumps(th.baseline_document(), ensure_ascii=False), encoding="utf-8")
        return path

    def write_rows(self, lines, name="walk.jsonl"):
        path = self.tmp / name
        path.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")
        return path

    def judge(self, rows_lines, field_log, field_code, edge_log, edge_code, *, rows_name="walk.jsonl",
              baseline_text=None):
        baseline = self.write_baseline() if baseline_text is None else \
            self.write_baseline_with(baseline_text)
        rows_path = self.write_rows(rows_lines, rows_name)
        with patch.object(th, "BASELINE_PATH", baseline), patch.object(th, "STALENESS_REFS", []):
            return th.evaluate(rows_path, field_log, field_code, edge_log, edge_code)

    def write_baseline_with(self, text):
        path = self.tmp / "hills_baseline.json"
        path.write_text(text, encoding="utf-8")
        return path

    # ── 干净报告 ──────────────────────────────────────────────────
    def test_clean_report_passes(self):
        res = self.judge(build_rows(), build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "PASS")
        counts = res["counts"]
        self.assertEqual(counts["records"], 755)
        self.assertEqual(counts["records_unique"], 755)
        self.assertEqual((counts["duplicates"], counts["missing"]), (0, 0))
        self.assertEqual((counts["houses"], counts["doors"], counts["walls"], counts["corners"]),
                         (81, 81, 337, 337))
        self.assertEqual((counts["field_old"], counts["restricted_field"], counts["restricted_edge"]),
                         (19, 19, 19))
        self.assertEqual(counts["edge_ori_verified"], 19)
        self.assertEqual((counts["new_blocks"], counts["recovered"], counts["coordinate_mismatches"]),
                         (0, 0, 0))
        self.assertEqual((counts["field_errors_recorded"], counts["field_errors_from_rows"]), (0, 0))
        for kind in ("blocked", "fail", "review"):
            self.assertEqual(res["details"]["reasons"][kind], [])
        self.assertTrue(res["details"]["graphics"]["untested"])
        self.assertIn("图形项未测", res["verdict"])

    def test_order_shuffle_does_not_matter(self):
        res = self.judge(build_rows(seed=99), build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "PASS")
        self.assertEqual(res["counts"]["records_unique"], 755)

    # ── 反例：总数 755，但一条重复、一条缺失 ─────────────────────────
    def test_duplicate_plus_missing_named_fail(self):
        rows = build_rows(drop="X10 墙2", dup="X10 门")
        res = self.judge(rows, build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "FAIL")
        self.assertEqual(res["counts"]["records_unique"], 754)
        self.assertEqual(res["counts"]["duplicates"], 1)
        texts = " | ".join(r["detail"] for r in res["details"]["reasons"]["fail"])
        self.assertIn("X10 门 出现 2 次", texts)
        self.assertIn("X10 墙2", texts)

    def test_missing_last_wall_needs_review(self):
        # 末尾记录缺失没有编号中断，只能按墙/角数量差转人工复核。
        res = self.judge(build_rows(drop="X10 墙3"), build_field_log(count=754), 1,
                         build_edge_log(), 0)
        self.assertEqual(res["status"], "REVIEW")
        structural = res["details"]["field"]["identity"]["structural"]
        self.assertTrue(any(s["id"] == "X10" for s in structural))

    # ── 反例：20 个错误，控制台只打印前 14 条 ────────────────────────
    def test_twenty_errors_kept_even_if_console_prints_14(self):
        issues = {f"X{i:02d} 门": ["领队越界"] for i in range(1, 21)}
        printed = [f"X{i:02d} 门" for i in range(1, 15)]
        res = self.judge(build_rows(issues=issues), build_field_log(errors=20, printed=printed), 1,
                         build_edge_log(), 0)
        self.assertEqual(res["status"], "FAIL")
        self.assertEqual(res["counts"]["field_errors_recorded"], 20)
        self.assertEqual(res["counts"]["field_errors_from_rows"], 20)
        self.assertEqual(res["counts"]["field_errors_printed"], 14)
        self.assertEqual(len(res["details"]["field"]["issues"]), 20)

    def test_exit_zero_with_errors_is_review(self):
        issues = {f"X{i:02d} 门": ["领队越界"] for i in range(1, 21)}
        printed = [f"X{i:02d} 门" for i in range(1, 15)]
        res = self.judge(build_rows(issues=issues), build_field_log(errors=20, printed=printed), 0,
                         build_edge_log(), 0)
        self.assertEqual(res["status"], "REVIEW")
        kinds = [r["kind"] for r in res["details"]["reasons"]["review"]]
        self.assertIn("退出码矛盾", kinds)

    def test_end_summary_contradicts_records_is_review(self):
        res = self.judge(build_rows(), build_field_log(count=754), 1, build_edge_log(), 0)
        self.assertEqual(res["status"], "REVIEW")
        kinds = [r["kind"] for r in res["details"]["reasons"]["review"]]
        self.assertIn("结束汇总与记录矛盾", kinds)

    # ── 反例：退出码为零但报告为空、截断、脚本报错或缺结束标记 ──────────
    def test_missing_field_end_is_blocked(self):
        res = self.judge(build_rows(), build_field_log(end=False), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "BLOCKED")

    def test_empty_field_log_is_blocked(self):
        res = self.judge(build_rows(), "", 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "BLOCKED")

    def test_field_script_error_is_blocked(self):
        res = self.judge(build_rows(), build_field_log(script_error=True), 1, build_edge_log(), 0)
        self.assertEqual(res["status"], "BLOCKED")

    def test_truncated_jsonl_is_blocked(self):
        lines = build_rows()
        text = "\n".join(lines[:-1]) + "\n" + lines[-1][:14]
        path = self.tmp / "walk.jsonl"
        path.write_text(text, encoding="utf-8")
        baseline = self.write_baseline()
        with patch.object(th, "BASELINE_PATH", baseline), patch.object(th, "STALENESS_REFS", []):
            res = th.evaluate(path, build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "BLOCKED")
        self.assertTrue(any(p["kind"] == "截断" for p in res["details"]["field"]["problems"]))

    def test_missing_rows_file_is_blocked(self):
        baseline = self.write_baseline()
        with patch.object(th, "BASELINE_PATH", baseline), patch.object(th, "STALENESS_REFS", []):
            res = th.evaluate(self.tmp / "nope.jsonl", build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "BLOCKED")

    # ── 反例：邻近接近不得计入原点通过数 ─────────────────────────────
    def test_edge_reached_only_stays_untested_and_passes(self):
        items = default_edge_items(**{"01 角0": {"conclusion": th.EDGE_REACHED}})
        res = self.judge(build_rows(), build_field_log(), 0, build_edge_log(items=items), 0)
        self.assertEqual(res["status"], "PASS")
        self.assertEqual(res["counts"]["edge_ori_verified"], 18)
        self.assertEqual(res["counts"]["edge_ori_reached_not_verified"], 1)
        self.assertEqual(res["details"]["restricted"]["untested_origins"], ["01 角0"])
        self.assertEqual(res["details"]["restricted"]["edge_kinds"][th.ORI], 18)
        self.assertIn("原方向未测", res["verdict"])

    def test_edge_pierce_fails(self):
        fails = ["L01 角6 实走穿墙/越障 (1.00,2.00)→(3.00,4.00) 目标原点(118.46,95.42)"]
        res = self.judge(build_rows(), build_field_log(), 0, build_edge_log(fails=fails), 1)
        self.assertEqual(res["status"], "FAIL")
        kinds = [r["kind"] for r in res["details"]["reasons"]["fail"]]
        self.assertIn("边界专项失败", kinds)

    def test_edge_never_verified_fails(self):
        items = default_edge_items(**{"01 角0": {"conclusion": th.NEVER}})
        res = self.judge(build_rows(), build_field_log(), 0,
                         build_edge_log(items=items, fails=["仍有未到达的边界"], untested=["01 角0"]), 1)
        self.assertEqual(res["status"], "FAIL")
        self.assertEqual(res["counts"]["edge_ori_unverified"], 1)

    def test_edge_interface_failure_is_blocked(self):
        res = self.judge(build_rows(), build_field_log(), 0,
                         build_edge_log(fails=["town 缺少 walkable()"]), 1)
        self.assertEqual(res["status"], "BLOCKED")

    # ── 反例：L01 角6 恢复、另一点新增阻塞，总数仍为 19 ────────────────
    def test_new_block_fails_even_with_recovery(self):
        rows = build_rows(restricted=BASE_TAGS - {"L01 角6"} | {"X10 墙1"},
                          extra_restricted={"X10 墙1": ([99.0, 99.0], "新阻挡")})
        items = [it for it in default_edge_items() if it["tag"] != "L01 角6"]
        items.append({"tag": "X10 墙1", "origin": [99.0, 99.0], "blocker": "新阻挡",
                      "why": "起点不可站", "conclusion": th.ORI})
        items.sort(key=lambda it: it["tag"])
        baseline = self.write_baseline()
        rows_path = self.write_rows(rows)
        before = baseline.read_bytes()
        with patch.object(th, "BASELINE_PATH", baseline), patch.object(th, "STALENESS_REFS", []):
            res = th.evaluate(rows_path, build_field_log(), 0, build_edge_log(items=items), 0)
        self.assertEqual(before, baseline.read_bytes())  # 基线不被自动改写
        self.assertEqual(res["status"], "FAIL")
        self.assertEqual(res["details"]["restricted"]["new_blocks"], ["X10 墙1"])
        self.assertEqual(res["details"]["restricted"]["recovered"], ["L01 角6"])

    def test_recovered_only_needs_checklist_review(self):
        items = [it for it in default_edge_items() if it["tag"] != "L01 角6"]
        res = self.judge(build_rows(), build_field_log(), 0,
                         build_edge_log(items=items, fails=["旧起点基线应为 19，实际 18，需检查清单变化"]), 1)
        self.assertEqual(res["status"], "REVIEW")
        self.assertEqual(res["details"]["restricted"]["recovered"], ["L01 角6"])

    # ── 坐标与两专项一致性 ─────────────────────────────────────────
    def test_coordinate_mismatch_fails(self):
        rows = build_rows(override_points={"01 角0": (58.5, 48.5)})
        res = self.judge(rows, build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "FAIL")
        mismatches = res["details"]["restricted"]["coordinate_mismatches"]
        self.assertEqual(len(mismatches), 1)
        self.assertEqual(mismatches[0]["source"], "连续实走")
        items = default_edge_items(**{"01 角0": {"origin": [58.5, 48.5]}})
        res2 = self.judge(build_rows(), build_field_log(), 0, build_edge_log(items=items), 0)
        self.assertEqual(res2["status"], "FAIL")
        self.assertEqual(res2["details"]["restricted"]["coordinate_mismatches"][0]["source"], "边界专项")

    def test_field_edge_disagreement_is_review(self):
        items = [it for it in default_edge_items() if it["tag"] != "01 角0"]
        items.append({"tag": "X10 墙1", "origin": [99.0, 99.0], "blocker": "新阻挡",
                      "why": "起点不可站", "conclusion": th.ORI})
        items.sort(key=lambda it: it["tag"])
        res = self.judge(build_rows(), build_field_log(), 0, build_edge_log(items=items), 0)
        self.assertEqual(res["status"], "REVIEW")
        kinds = [r["kind"] for r in res["details"]["reasons"]["review"]]
        self.assertIn("两专项受限清单不一致", kinds)

    # ── 边界专项内部一致性 ─────────────────────────────────────────
    def test_edge_summary_contradicts_items(self):
        items = default_edge_items(**{"01 角0": {"conclusion": th.EDGE_REACHED}})
        summary = f"SUMMARY | {th.ORI} 19 | {th.EDGE_REACHED} 0 | {th.NEVER} 0 | 合计 19"
        res = self.judge(build_rows(), build_field_log(), 0,
                         build_edge_log(items=items, summary=summary), 0)
        self.assertEqual(res["status"], "REVIEW")
        kinds = [r["kind"] for r in res["details"]["reasons"]["review"]]
        self.assertIn("边界汇总矛盾", kinds)

    def test_edge_result_contradicts_fails(self):
        fails = ["L01 角6 实走穿墙/越障 (1.00,2.00)→(3.00,4.00) 目标原点(118.46,95.42)"]
        result = "RESULT: PASS (fails=0, 原方向已验证 19/19；PASS 仅指实走未发现穿墙越障)"
        res = self.judge(build_rows(), build_field_log(), 0,
                         build_edge_log(fails=fails, result=result), 0)
        self.assertEqual(res["status"], "REVIEW")
        kinds = [r["kind"] for r in res["details"]["reasons"]["review"]]
        self.assertIn("边界明细矛盾", kinds)
        self.assertTrue(res["details"]["reasons"]["fail"])

    def test_edge_exit_code_contradiction(self):
        res = self.judge(build_rows(), build_field_log(), 0, build_edge_log(), 1)
        self.assertEqual(res["status"], "REVIEW")
        fails = ["L01 角6 实走穿墙/越障 (1.00,2.00)→(3.00,4.00) 目标原点(118.46,95.42)"]
        res2 = self.judge(build_rows(), build_field_log(), 0, build_edge_log(fails=fails), 0)
        self.assertEqual(res2["status"], "REVIEW")

    def test_missing_edge_result_is_blocked(self):
        lines = build_edge_log().splitlines()
        text = "\n".join(l for l in lines if not l.startswith("RESULT:")) + "\n"
        res = self.judge(build_rows(), build_field_log(), 0, text, 0)
        self.assertEqual(res["status"], "BLOCKED")

    # ── 图形项 ────────────────────────────────────────────────────
    def test_graphics_captured_when_present(self):
        res = self.judge(build_rows(images=True), build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "PASS")
        self.assertFalse(res["details"]["graphics"]["untested"])
        self.assertEqual(res["counts"]["graphics_captured"], 81)

    def test_screenshot_failure_fails(self):
        rows = build_rows(issues={"L01 门": ["截图失败"]})
        res = self.judge(rows, build_field_log(errors=1, printed=["L01 门"]), 1,
                         build_edge_log(), 0)
        self.assertEqual(res["status"], "FAIL")
        kinds = [r["kind"] for r in res["details"]["reasons"]["fail"]]
        self.assertIn("截图失败", kinds)

    # ── 反例：换用上次输出 → 标过期 ────────────────────────────────
    def test_stale_rows_flagged_for_review(self):
        baseline = self.write_baseline()
        ref = self.tmp / "hills_field.gd"
        ref.write_text("# 假装是测试脚本", encoding="utf-8")
        rows = self.write_rows(build_rows())
        old = ref.stat().st_mtime - 10000
        os.utime(rows, (old, old))
        with patch.object(th, "BASELINE_PATH", baseline), patch.object(th, "STALENESS_REFS", [ref]):
            res = th.evaluate(rows, build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res["status"], "REVIEW")
        self.assertEqual(res["counts"]["stale_inputs"], 1)
        future = ref.stat().st_mtime + 10000
        os.utime(rows, (future, future))
        with patch.object(th, "BASELINE_PATH", baseline), patch.object(th, "STALENESS_REFS", [ref]):
            res2 = th.evaluate(rows, build_field_log(), 0, build_edge_log(), 0)
        self.assertEqual(res2["status"], "PASS")

    # ── 基线来源与回退 ─────────────────────────────────────────────
    def test_baseline_document_sanity(self):
        doc = th.baseline_document()
        self.assertEqual(len(doc["items"]), 19)
        self.assertEqual(len({it["tag"] for it in doc["items"]}), 19)
        self.assertEqual(doc["restricted_walls"], 10)
        self.assertEqual(doc["restricted_corners"], 9)
        self.assertEqual(doc["totals"], {"houses": 81, "doors": 81, "walls": 337,
                                         "corners": 337, "records": 755, "restricted": 19})

    def test_baseline_file_matches_doc_table(self):
        path = th.HERE / "hills_baseline.json"
        if not path.is_file():
            self.skipTest("tools/hills_baseline.json 未随本单交付")
        data = json.loads(path.read_text(encoding="utf-8"))
        doc = th.baseline_document()
        self.assertEqual(data["items"], doc["items"])
        self.assertEqual(data["totals"], doc["totals"])
        self.assertEqual(data["restricted_walls"], 10)
        self.assertEqual(data["restricted_corners"], 9)

    def test_baseline_fallback_when_missing_or_corrupt(self):
        rows = build_rows()
        for text in (None, "not json"):
            baseline = self.tmp / "hills_baseline.json"
            if text is None:
                if baseline.exists():
                    baseline.unlink()
            else:
                baseline.write_text(text, encoding="utf-8")
            with patch.object(th, "BASELINE_PATH", baseline), patch.object(th, "STALENESS_REFS", []):
                res = th.evaluate(self.write_rows(rows), build_field_log(), 0, build_edge_log(), 0)
            self.assertEqual(res["status"], "PASS")
            self.assertTrue(res["details"]["restricted"]["baseline_warning"])

    # ── 返回结构与输入形式 ─────────────────────────────────────────
    def test_result_shape_and_path_input(self):
        field_path = self.tmp / "field_console.log"
        edge_path = self.tmp / "edge_console.log"
        field_path.write_text(build_field_log(), encoding="utf-8")
        edge_path.write_text(build_edge_log(), encoding="utf-8")
        baseline = self.write_baseline()
        rows = self.write_rows(build_rows())
        with patch.object(th, "BASELINE_PATH", baseline), patch.object(th, "STALENESS_REFS", []):
            res = th.evaluate(rows, str(field_path), 0, str(edge_path), 0)
        self.assertEqual(res["status"], "PASS")
        self.assertEqual(set(res), {"status", "verdict", "counts", "details"})
        for key in ("records", "records_unique", "duplicates", "missing", "houses", "doors",
                    "walls", "corners", "field_exit", "field_end_present", "field_count",
                    "field_old", "field_errors_recorded", "field_errors_from_rows",
                    "field_errors_printed", "restricted_baseline", "restricted_field",
                    "restricted_edge", "edge_exit", "edge_result", "edge_ori_verified",
                    "edge_ori_reached_not_verified", "edge_ori_unverified", "edge_fails",
                    "new_blocks", "recovered", "coordinate_mismatches", "graphics_captured",
                    "graphics_untested", "stale_inputs"):
            self.assertIn(key, res["counts"])
        self.assertTrue(res["verdict"])


if __name__ == "__main__":
    unittest.main()
