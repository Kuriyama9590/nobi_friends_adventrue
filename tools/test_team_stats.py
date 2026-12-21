# -*- coding: utf-8 -*-
"""tools/team_stats.py 的口径自测（纯合成事件，不读写文件、不联网、不占前台）。

运行方式：
    python -X utf8 tools/test_team_stats.py
    python -m unittest discover -s tools -p "test_*.py"
"""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import team_stats  # noqa: E402


def ev(task, ts, kind, **extra):
    """构造一个合成事件；ts 用互不相同的数值保证时序唯一。"""
    event = {"task": task, "ts": ts, "kind": kind}
    event.update(extra)
    return event


class TeamStatsTests(unittest.TestCase):
    def test_empty_and_broken_events_are_reported(self):
        report = team_stats.summarize([])
        self.assertEqual(report["totals"]["tasks"], 0)
        self.assertEqual(report["groups"], [])
        self.assertIsNone(report["overall"]["first_pass_rate"]["value"])
        json.dumps(report, allow_nan=False)

        events = [
            "not-a-dict",
            {"kind": "sent", "ts": 1.0},
            ev("T1", "bad", "sent"),
            ev("T1", 2.0, "fly"),
            ev("T1", 3.0, "sent", category="工具", attempt="abc"),
        ]
        report = team_stats.summarize(events)
        self.assertEqual(report["data_quality"]["events_total"], 5)
        self.assertEqual(report["data_quality"]["events_used"], 1)
        reasons = {item["reason"]: item["count"]
                   for item in report["data_quality"]["ignored"]}
        self.assertEqual(reasons, {"非字典事件": 1, "缺少task": 1,
                                   "缺少或非法ts": 1, "未知kind": 1})
        self.assertEqual(report["totals"]["tasks"], 1)
        self.assertEqual(report["totals"]["events_by_kind"]["sent"], 1)
        self.assertEqual(report["data_quality"]["invalid_attempts"],
                         {"count": 1, "tasks": ["T1"]})
        self.assertIn("attempt无效", report["tasks"][0]["unknown_flags"])
        json.dumps(report, allow_nan=False)

    def test_first_pass_rate_and_excluded_buckets(self):
        events = [
            ev("A", 1.0, "verified", status="PASS", evidence="docs/a.md"),
            ev("B", 1.0, "verified", status="FAIL"),
            ev("C", 1.0, "verified", status="BLOCKED"),
            ev("D", 1.0, "verified", status="UNTESTED"),
            ev("E", 1.0, "verified", status="STALE"),
            ev("F", 1.0, "verified", status="REVIEW"),
            ev("G", 1.0, "sent"),
            ev("H", 1.0, "verified", status="MAYBE"),
            ev("I", 2.0, "stopped"),
            ev("J", 1.0, "verified", status="FAIL"),
            ev("J", 2.0, "stopped"),
        ]
        report = team_stats.summarize(events)
        self.assertEqual(report["totals"]["tasks"], 10)
        rate = report["overall"]["first_pass_rate"]
        self.assertEqual(rate["numerator"], 1)
        self.assertEqual(rate["denominator"], 2)
        self.assertEqual(rate["value"], 0.5)
        self.assertEqual(rate["pass_tasks"], ["A"])
        self.assertEqual(rate["fail_tasks"], ["B"])
        self.assertEqual(rate["excluded"], {"stopped": 2, "blocked": 1, "stale": 1,
                                            "untested": 1, "review": 1,
                                            "no_valid_verdict": 2})
        self.assertEqual(rate["denominator"] + sum(rate["excluded"].values()),
                         report["totals"]["tasks"])
        self.assertEqual(report["data_quality"]["invalid_verified_status"],
                         {"count": 1, "tasks": ["H"]})
        # 取消优先于判定：J 有 FAIL 判定仍另列
        self.assertNotIn("J", rate["fail_tasks"])

    def test_status_normalization(self):
        events = [
            ev("A", 1.0, "verified", status="pass"),
            ev("B", 2.0, "manual", status="TAKEOVER"),
            ev("C", 3.0, "verified", status="Fail"),
        ]
        report = team_stats.summarize(events)
        self.assertEqual(report["overall"]["first_pass_rate"]["pass_tasks"], ["A"])
        self.assertEqual(report["overall"]["first_pass_rate"]["fail_tasks"], ["C"])
        self.assertEqual(report["overall"]["management_cost"]["manual"]["takeover"], 1)
        self.assertEqual(report["data_quality"]["invalid_verified_status"]["count"], 0)
        self.assertEqual(report["data_quality"]["invalid_manual_status"]["count"], 0)

    def test_independent_delivery_rate_and_takeover(self):
        events = [
            ev("D1", 0, "sent"), ev("D1", 1, "delivered"),
            ev("D1", 2, "verified", status="PASS"), ev("D1", 3, "accepted"),
            ev("D2", 0, "sent"), ev("D2", 1, "delivered"),
            ev("D2", 2, "verified", status="PASS"), ev("D2", 3, "accepted"),
            ev("D2", 4, "manual", status="takeover"),
            # 回派后由原负责人完成并验收：不算接管
            ev("D3", 0, "sent"), ev("D3", 1, "delivered"),
            ev("D3", 2, "verified", status="PASS"), ev("D3", 3, "accepted"),
            ev("D3", 3.5, "manual", status="reassign"), ev("D3", 4, "review"),
            # 主会话自做：未派单，不进分母
            ev("S1", 0, "created"), ev("S1", 5, "accepted"),
            # 委派但未验收
            ev("D4", 0, "sent"), ev("D4", 1, "delivered"),
            ev("D4", 2, "verified", status="PASS"),
        ]
        report = team_stats.summarize(events)
        rate = report["overall"]["independent_delivery_rate"]
        self.assertEqual(rate["numerator"], 2)
        self.assertEqual(rate["denominator"], 3)
        self.assertEqual(rate["value"], 0.6667)
        self.assertEqual(rate["takeover_tasks"], ["D2"])
        self.assertEqual(rate["tasks"], ["D1", "D3"])
        self.assertEqual(rate["excluded"], {"not_accepted": 1, "not_delegated": 1})
        self.assertEqual(report["totals"]["takeover_tasks"], 1)
        self.assertEqual(report["totals"]["not_delegated_tasks"], 1)

    def test_management_cost_and_unobserved(self):
        events = [
            ev("T1", 0, "sent"), ev("T1", 1, "manual", status="check"),
            ev("T1", 2, "manual", status="check"), ev("T1", 3, "manual", status="remind"),
            ev("T1", 4, "delivered"), ev("T1", 5, "verified", status="PASS"),
            ev("T1", 6, "accepted"),
            ev("T2", 0, "sent"), ev("T2", 1, "delivered"),
            ev("T2", 2, "verified", status="PASS"), ev("T2", 3, "accepted"),
            # 已验收但无判定、无介入记录：介入方式不可观测
            ev("T3", 0, "created"), ev("T3", 1, "accepted"),
            ev("T4", 0, "sent"), ev("T4", 1, "verified", status="FAIL"),
            ev("T4", 2, "repair"), ev("T4", 3, "repair"),
            ev("T4", 4, "verified", status="PASS"),
        ]
        cost = team_stats.summarize(events)["overall"]["management_cost"]
        self.assertEqual(cost["manual"], {"check": 2, "remind": 1, "run": 0,
                                          "reassign": 0, "takeover": 0,
                                          "invalid_status": 0})
        self.assertEqual(cost["manual_total"], 3)
        self.assertEqual(cost["per_delegated_task"], 1.0)
        self.assertEqual(cost["auto_repair_events"], 2)
        self.assertEqual(cost["unobserved_intervention_tasks"], 1)
        self.assertEqual(cost["unobserved_tasks"], ["T3"])

    def test_duration_medians_missing_and_negative(self):
        events = [
            ev("A", 0, "sent"), ev("A", 10, "delivered"),
            ev("B", 0, "sent"), ev("B", 20, "delivered"),
            ev("C", 0, "sent"), ev("C", 30, "delivered"), ev("C", 40, "accepted"),
            ev("D", 0, "sent"),
            ev("E", 5, "delivered"), ev("E", 15, "verified", status="PASS"),
            # 交付 100 才记录、判定却早于交付：负时长剔除
            ev("F", 0, "sent"), ev("F", 100, "delivered"),
            ev("F", 40, "verified", status="PASS"),
        ]
        report = team_stats.summarize(events)
        durations = report["overall"]["durations"]
        # 样本 [10, 20, 30, 100]，偶数取中间两值平均
        self.assertEqual(durations["send_to_delivery"]["median"], 25.0)
        self.assertEqual(durations["send_to_delivery"]["samples"], 4)
        self.assertEqual(durations["send_to_delivery"]["missing"], 1)
        self.assertEqual(durations["send_to_delivery"]["tasks"], ["A", "B", "C", "F"])
        self.assertEqual(durations["delivery_to_verdict"]["median"], 10.0)
        self.assertEqual(durations["delivery_to_verdict"]["samples"], 1)
        self.assertEqual(durations["delivery_to_acceptance"]["median"], 10.0)
        self.assertEqual(durations["delivery_to_acceptance"]["samples"], 1)
        self.assertEqual(durations["delivery_to_acceptance"]["missing"], 4)
        self.assertEqual(report["data_quality"]["negative_durations"],
                         [{"task": "F", "metrics": ["delivery_to_verdict"]}])
        self.assertIn("负时长:delivery_to_verdict", report["tasks"][5]["unknown_flags"])

    def test_repair_cycle_and_outage(self):
        events = [
            ev("R1", 10, "verified", status="FAIL"), ev("R1", 12, "repair"),
            ev("R1", 30, "verified", status="PASS"),
            ev("R2", 5, "repair"),
            ev("R3", 1, "verified", status="FAIL"), ev("R3", 2, "verified", status="FAIL"),
            ev("R3", 9, "verified", status="PASS"),
            ev("X", 0, "outage"), ev("X", 25, "restored"),
            ev("Y", 3, "outage"),
            ev("Z", 0, "restored"),
        ]
        report = team_stats.summarize(events)
        durations = report["overall"]["durations"]
        self.assertEqual(durations["repair_cycle"]["median"], 7.0)
        self.assertEqual(durations["repair_cycle"]["samples"], 3)
        self.assertEqual(durations["repair_cycle"]["repair_events"], 2)
        self.assertEqual(durations["outage"]["median"], 25.0)
        self.assertEqual(durations["outage"]["samples"], 1)
        self.assertEqual(durations["outage"]["unresolved"], 1)
        incomplete = report["data_quality"]["incomplete"]
        self.assertEqual(incomplete["repair_without_followup"], ["R2"])
        self.assertEqual(incomplete["unresolved_outages"], ["Y"])
        self.assertEqual(incomplete["restored_without_outage"], ["Z"])

    def test_grouping_and_missing_buckets(self):
        channel = {"provider": "智谱", "model": "GLM-5.3-Flash"}
        events = [
            ev("G1", 0, "sent", category="工具", difficulty="中", variant="high", **channel),
            ev("G2", 0, "sent", category="工具", difficulty="中", variant="max", **channel),
            ev("G3", 0, "sent"),
            ev("G4", 0, "sent", category="玩法", difficulty="低", variant="high", **channel),
        ]
        report = team_stats.summarize(events)
        self.assertEqual(len(report["groups"]), 4)
        self.assertIn({"category": "工具", "difficulty": "中", "provider": "智谱",
                       "model": "GLM-5.3-Flash", "variant": "high"},
                      [g["key"] for g in report["groups"]])
        self.assertIn({"category": "未标注", "difficulty": "未标注", "provider": "待核",
                       "model": "待核", "variant": "待核"},
                      [g["key"] for g in report["groups"]])
        self.assertEqual(sum(g["sample"]["tasks"] for g in report["groups"]), 4)
        by_category = {g["key"]["category"]: g["sample"]["tasks"]
                       for g in report["by_category"]}
        self.assertEqual(by_category, {"工具": 2, "玩法": 1, "未标注": 1})
        by_variant = {g["key"]["variant"]: g["sample"]["tasks"]
                      for g in report["by_variant"]}
        self.assertEqual(by_variant, {"high": 2, "max": 1, "待核": 1})
        by_channel = {(g["key"]["provider"], g["key"]["model"]): g["sample"]["tasks"]
                      for g in report["by_channel"]}
        self.assertEqual(by_channel, {("智谱", "GLM-5.3-Flash"): 3, ("待核", "待核"): 1})
        self.assertEqual(report["data_quality"]["unmarked_version_tasks"], ["G3"])
        self.assertEqual(report["data_quality"]["missing_fields"]["model"], 1)
        # 每个任务在任一单维汇总中恰好出现一次
        for rollup in ("by_category", "by_difficulty", "by_channel", "by_variant"):
            self.assertEqual(
                sum(g["sample"]["tasks"] for g in report[rollup]),
                report["totals"]["tasks"])

    def test_field_conflict_first_value_wins(self):
        events = [
            ev("K", 0, "sent", category="工具"),
            ev("K", 1, "delivered", category="玩法"),
            ev("K", 2, "verified", status="PASS", category="工具", difficulty="高"),
            ev("K", 3, "accepted", difficulty="低"),
        ]
        report = team_stats.summarize(events)
        summary = report["tasks"][0]
        self.assertEqual(summary["category"], "工具")
        self.assertEqual(summary["difficulty"], "高")
        self.assertEqual(summary["conflict_values"]["category"], ["工具", "玩法"])
        self.assertEqual(summary["conflict_values"]["difficulty"], ["高", "低"])
        conflicts = report["data_quality"]["field_conflicts"]
        self.assertEqual({(c["task"], c["field"]) for c in conflicts},
                         {("K", "category"), ("K", "difficulty")})

    def test_evidence_traceability(self):
        events = [
            ev("E1", 1, "verified", status="PASS", evidence="docs/a.md"),
            ev("E1", 2, "accepted", evidence="docs/b.md"),
            ev("E2", 1, "verified", status="FAIL"),
            ev("E2", 5, "verified", status="PASS", evidence="docs/c.md"),
        ]
        report = team_stats.summarize(events)
        evidence = report["overall"]["evidence"]
        self.assertEqual(evidence["verified_events"], 3)
        self.assertEqual(evidence["with_evidence"], 2)
        self.assertEqual(evidence["without_evidence"], 1)
        self.assertEqual(evidence["missing_evidence_tasks"], ["E2"])
        table = {t["task"]: t for t in report["tasks"]}
        self.assertEqual(table["E1"]["evidence_paths"], ["docs/a.md", "docs/b.md"])
        self.assertEqual(table["E2"]["first_verdict"], "FAIL")
        self.assertEqual(table["E2"]["repair_cycles"], [4.0])
        # 指标里的任务编号都能回查到 tasks 表
        ids = set(table)
        for block in [report["overall"]] + report["groups"]:
            for name in ("pass_tasks", "fail_tasks"):
                self.assertTrue(set(block["first_pass_rate"][name]) <= ids)
            self.assertTrue(set(block["evidence"]["missing_evidence_tasks"]) <= ids)

    def test_report_is_json_serializable_and_deterministic(self):
        channel = {"provider": "智谱", "model": "GLM-5.3-Flash"}
        events = [
            ev("A1", 0, "created", category="工具", difficulty="中",
               variant="high", **channel),
            ev("A1", 1, "sent", attempt=1),
            ev("A1", 2, "manual", status="check"),
            ev("A1", 5, "delivered"),
            ev("A1", 8, "verified", status="FAIL", evidence="reports/a1-1.md"),
            ev("A1", 9, "repair"),
            ev("A1", 14, "verified", status="PASS", evidence="reports/a1-2.md"),
            ev("A1", 15, "accepted"),
            ev("A2", 0, "created", category="工具", difficulty="中",
               variant="high", **channel),
            ev("A2", 1, "sent", attempt=1),
            ev("A2", 6, "delivered"),
            ev("A2", 9, "verified", status="PASS", evidence="reports/a2.md"),
            ev("A2", 10, "accepted"),
            ev("B1", 0, "created", category="玩法", difficulty="低",
               variant="max", **channel),
            ev("B1", 1, "sent"),
            ev("B1", 2, "manual", status="remind"),
            ev("B1", 7, "delivered"),
            ev("B1", 12, "verified", status="BLOCKED", evidence="reports/b1.md"),
            ev("B1", 13, "accepted"),
            ev("B2", 0, "outage"), ev("B2", 4, "restored"),
            ev("C1", 0, "created"), ev("C1", 3, "accepted"),
        ]
        first = json.dumps(team_stats.summarize(events),
                           ensure_ascii=False, allow_nan=False)
        second = json.dumps(team_stats.summarize(list(reversed(events))),
                            ensure_ascii=False, allow_nan=False)
        self.assertEqual(first, second)
        self.assertEqual(json.loads(first), team_stats.summarize(events))
        report = json.loads(first)
        self.assertEqual(report["totals"]["tasks"], 5)
        self.assertEqual(report["overall"]["sample"]["task_ids"],
                         ["A1", "A2", "B1", "B2", "C1"])
        rate = report["overall"]["first_pass_rate"]
        self.assertEqual((rate["numerator"], rate["denominator"]), (1, 2))
        delivery = report["overall"]["independent_delivery_rate"]
        self.assertEqual((delivery["numerator"], delivery["denominator"]), (3, 3))
        self.assertEqual(report["overall"]["durations"]["send_to_delivery"]["median"], 5.0)
        self.assertEqual(report["overall"]["durations"]["repair_cycle"]["median"], 6.0)
        self.assertEqual(report["overall"]["durations"]["outage"]["median"], 4.0)
        self.assertEqual(report["overall"]["evidence"]["without_evidence"], 0)
        self.assertEqual(len(report["groups"]), 3)
        self.assertEqual(report["data_quality"]["events_ignored"], 0)


if __name__ == "__main__":
    unittest.main()
