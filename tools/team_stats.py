# -*- coding: utf-8 -*-
"""任务协作事件统计（纯函数、只读、无 I/O、不打印、不联网）。

`summarize(events)` 读入任务事件列表（每个事件一个扁平 dict，按时序给出），
返回一个可 JSON 序列化的统计报表 dict。落盘、SQLite 存储与 CLI 由调用方
负责，本模块不做任何输入输出，也不读取凭据或私人路径。

输入事件字段（口径见 docs/多Agent协作改造计划.md「统计怎样用于下一轮」）：

- 必备：task(任务编号)、ts(秒，float)、kind
- 分组维度（字符串，可缺省）：category(任务类别)、difficulty(派单前难度)、
  owner(负责人)、provider(通道)、model(实际模型)、variant(档位)
- 可选：attempt(尝试编号 int)、evidence(相对路径)、status

kind 枚举：created / sent / delivered / verified / repair / review /
accepted / stopped / manual / defect / outage / restored。
verified.status：PASS / FAIL / BLOCKED / STALE / UNTESTED / REVIEW
（大小写不敏感，归一为大写）。manual.status：check(查状态) / remind(催单) /
run(代跑) / reassign(回派) / takeover(接管)（大小写不敏感，归一为小写）。

关键口径：

- 首轮 = 第一次有效 verified 结果；status 不在枚举内的 verified 不算有效。
- 接管只认 manual takeover；review、accepted 等正常终审与 manual reassign
  （回派）都不算接管。
- 首次验收通过率 = 首轮判定 PASS 的任务 ÷ 首轮判定 PASS 或 FAIL 的任务；
  取消(stopped)、BLOCKED、STALE、UNTESTED、REVIEW 与无有效判定一律另列。
- 独立交付率 = 已验收、曾派单且未被接管的任务 ÷ 已验收且曾派单的任务；
  未派单（主会话自做）不计入分母，单独计数。
- 管理成本 = manual 事件按五个状态分项计数；repair（自动返修）单列；
  已验收但既无有效 verified 又无 manual 记录的任务标为介入不可观测。
- 耗时取中位数（秒）：派单到交付、交付到首个有效判定（验收等待）、
  交付到验收、FAIL 判定到下一次有效判定（返修周期）、outage 到 restored
  （服务故障）。负时长视为记录错误，剔除并计入 data_quality。
- 缺陷按任务编号关联，区分交付后确认、交付前发现与无交付记录，只计数
  不归因，避免把漏检当作效率提升。
- model/provider/variant 未标明记为「待核」，category/difficulty/owner
  未标明记为「未标注」；同一任务字段冲突取最早非空值并记录冲突。
- 证据可追溯：每个指标附 contributing 任务编号；缺 evidence 的 verified
  单独列出；顶层 `tasks` 表逐任务给出判定、介入、耗时与证据路径，可回查
  原始事件。

输出顶层键：schema / definitions / totals / overall / groups /
by_category / by_difficulty / by_channel / by_variant / tasks /
data_quality。groups 按 类别×难度×通道×模型×档位 唯一分组（每个任务恰属
一组），四个单维汇总各自也是不重不漏的划分；overall 与每个分组携带同一套
指标块：sample、first_pass_rate、independent_delivery_rate、
management_cost、durations、defects、evidence。

相同输入（无论顺序）产生完全相同的输出；测试见 tools/test_team_stats.py。
"""

from __future__ import annotations

import math
import statistics
from collections import Counter

__all__ = ["summarize", "KINDS", "VERIFIED_STATUSES", "MANUAL_STATUSES",
           "RATE_VERDICTS", "MISSING_VERSION", "MISSING_LABEL", "SCHEMA"]

SCHEMA = 1

KINDS = ("created", "sent", "delivered", "verified", "repair", "review",
         "accepted", "stopped", "manual", "defect", "outage", "restored")
VERIFIED_STATUSES = ("PASS", "FAIL", "BLOCKED", "STALE", "UNTESTED", "REVIEW")
MANUAL_STATUSES = ("check", "remind", "run", "reassign", "takeover")
RATE_VERDICTS = ("PASS", "FAIL")
MISSING_VERSION = "待核"    # model/provider/variant 未标明
MISSING_LABEL = "未标注"    # category/difficulty/owner 未标明

GROUP_FIELDS = ("category", "difficulty", "provider", "model", "variant")
FIELD_LABELS = {"category": "类别", "difficulty": "难度", "provider": "通道",
                "model": "模型", "variant": "档位", "owner": "负责人"}
DURATION_KEYS = ("send_to_delivery", "delivery_to_verdict", "delivery_to_acceptance")

DEFINITIONS = {
    "sample": "样本量：tasks 为任务数，events 为本组事件数，task_ids 可回查顶层 tasks 表。",
    "first_pass_rate": "首次验收通过率 = 首轮判定 PASS 的任务 ÷ 首轮判定 PASS 或 FAIL 的任务；"
                       "首轮指第一次有效 verified 结果。取消(stopped)、BLOCKED、STALE、UNTESTED、"
                       "REVIEW 与无有效判定一律另列，不计入分子分母；excluded 与分母之和等于任务数。",
    "independent_delivery_rate": "独立交付率 = 已验收、曾派单且未被接管的任务 ÷ 已验收且曾派单的任务。"
                                 "接管只认 manual takeover；review、accepted 等正常终审与 manual "
                                 "reassign（回派）不算接管；未派单（主会话自做）不计入分母。",
    "management_cost.manual": "人工介入可观测次数按 manual 状态分项：check查状态 / remind催单 / "
                              "run代跑 / reassign回派 / takeover接管；invalid_status 为无法识别"
                              "状态的 manual 事件，不进分项也不算未知。",
    "management_cost.per_delegated_task": "每单人工介入次数 = manual 事件总数 ÷ 曾派单任务数。",
    "management_cost.auto_repair_events": "自动动作单列：repair（返修回派）事件次数，不计入人工介入。",
    "management_cost.unobserved_tasks": "已验收但既无有效 verified 又无 manual 记录的任务，"
                                        "介入方式不可观测，标为未知。",
    "durations.send_to_delivery": "派单到交付：第一次 sent 到第一次 delivered 的中位耗时（秒）；"
                                  "有 sent 无 delivered 计入 missing。",
    "durations.delivery_to_verdict": "验收等待：第一次 delivered 到首个有效 verified 的中位耗时（秒）。",
    "durations.delivery_to_acceptance": "交付到验收：第一次 delivered 到第一次 accepted 的中位耗时（秒）。",
    "durations.repair_cycle": "返修周期：FAIL 判定到同任务下一次有效 verified 的中位耗时（秒）；"
                              "repair 事件数单独列出，未形成闭环的见 data_quality。",
    "durations.outage": "服务故障：同一任务编号内 outage 到 restored 的中位耗时（秒）；"
                        "unresolved 为未恢复的 outage 数。",
    "defects": "缺陷按任务编号关联：after_delivery 为交付后确认、before_delivery 为交付前发现、"
               "no_delivery_record 为无交付记录；只计数不归因，避免把漏检当作效率提升。",
    "evidence": "证据可追溯：统计有效 verified 事件带 evidence 相对路径的情况；缺证据的任务单独"
                "列出，配合顶层 tasks 表的 evidence_paths 回查。",
    "分组": "任务按 类别×难度×通道(provider)×模型(model)×档位(variant) 唯一归组；"
            "model/provider/variant 缺失记为待核，category/difficulty 缺失记为未标注。",
    "耗时中位数": "中位数：偶数样本取中间两值平均，保留 3 位小数；负时长视为记录错误，剔除并"
                  "计入 data_quality.negative_durations。",
    "by_*": "by_category / by_difficulty / by_channel(provider+model) / by_variant 为单维汇总，"
            "每个任务在每种汇总中只出现一次，各汇总任务数之和等于 tasks 总数。",
    "tasks": "逐任务汇总表：判定、介入、缺陷、耗时与证据路径，供回查原始事件与证据。",
    "data_quality": "缺失与未知：被忽略事件、无效状态、缺失字段、字段冲突、负时长与未闭环流程。",
}


def _text(value):
    """转成去掉首尾空白的字符串；None 记为空。"""
    if value is None:
        return ""
    if isinstance(value, str):
        return value.strip()
    return str(value).strip()


def _number(value):
    """解析秒数（int/float/数字字符串），非法或非有限数返回 None。"""
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        result = float(value)
    elif isinstance(value, str):
        try:
            result = float(value.strip())
        except ValueError:
            return None
    else:
        return None
    return result if math.isfinite(result) else None


def _attempt(value):
    """解析尝试编号，返回 (编号或 None, 是否非法)。缺省不算非法。"""
    if value is None or value == "":
        return None, False
    if isinstance(value, bool):
        return None, True
    if isinstance(value, int):
        return value, False
    if isinstance(value, float) and math.isfinite(value) and value.is_integer():
        return int(value), False
    if isinstance(value, str):
        try:
            return int(value.strip()), False
        except ValueError:
            return None, True
    return None, True


def _parse_event(raw, index):
    """规范化单个事件；返回 (事件, None) 或 (None, 忽略记录)。"""
    if not isinstance(raw, dict):
        return None, {"reason": "非字典事件", "task": "", "detail": "", "index": index}
    task = _text(raw.get("task"))
    if not task:
        return None, {"reason": "缺少task", "task": "", "detail": "", "index": index}
    ts = _number(raw.get("ts"))
    if ts is None:
        return None, {"reason": "缺少或非法ts", "task": task, "detail": "", "index": index}
    kind = _text(raw.get("kind")).lower()
    if kind not in KINDS:
        return None, {"reason": "未知kind", "task": task,
                      "detail": kind or "空", "index": index}
    status = _text(raw.get("status"))
    status_valid = True
    if kind == "verified":
        status = status.upper()
        status_valid = status in VERIFIED_STATUSES
    elif kind == "manual":
        status = status.lower()
        status_valid = status in MANUAL_STATUSES
    attempt, attempt_invalid = _attempt(raw.get("attempt"))
    event = {
        "task": task, "ts": ts, "kind": kind, "index": index,
        "category": _text(raw.get("category")),
        "difficulty": _text(raw.get("difficulty")),
        "owner": _text(raw.get("owner")),
        "model": _text(raw.get("model")),
        "provider": _text(raw.get("provider")),
        "variant": _text(raw.get("variant")),
        "attempt": attempt, "attempt_invalid": attempt_invalid,
        "evidence": _text(raw.get("evidence")),
        "status": status, "status_valid": status_valid,
    }
    return event, None


def _unique(values):
    """按出现顺序去重，跳过空值。"""
    seen, result = set(), []
    for value in values:
        if value and value not in seen:
            seen.add(value)
            result.append(value)
    return result


def _median(values):
    if not values:
        return None
    return round(statistics.median(values), 3)


def _rate(numerator, denominator):
    if not denominator:
        return None
    return round(numerator / denominator, 4)


def _build_task(task, events):
    """把同一任务编号的已规范化事件汇总成任务级记录（按 (ts, 顺序) 排序）。"""
    ordered = sorted(events, key=lambda e: (e["ts"], e["index"]))
    by_kind = {}
    for event in ordered:
        by_kind.setdefault(event["kind"], []).append(event)

    def first_ts(kind):
        found = by_kind.get(kind)
        return found[0]["ts"] if found else None

    sent_events = by_kind.get("sent", [])
    verified = by_kind.get("verified", [])
    valid_verdicts = [e for e in verified if e["status_valid"]]
    manual_all = by_kind.get("manual", [])
    manual_valid = [e for e in manual_all if e["status_valid"]]
    manual_counts = Counter(e["status"] for e in manual_valid)
    defects = by_kind.get("defect", [])
    stopped_events = by_kind.get("stopped", [])

    first_verdict = first_verdict_ts = None
    if valid_verdicts:
        first_verdict = valid_verdicts[0]["status"]
        first_verdict_ts = valid_verdicts[0]["ts"]

    delivered_ts = first_ts("delivered")
    accepted_ts = first_ts("accepted")
    accepted = accepted_ts is not None
    takeover = manual_counts.get("takeover", 0) > 0

    # 缺陷按交付前后归属；无交付记录单独列出
    defects_after = defects_before = defects_no_delivery = 0
    for event in defects:
        if delivered_ts is None:
            defects_no_delivery += 1
        elif event["ts"] >= delivered_ts:
            defects_after += 1
        else:
            defects_before += 1

    # 服务故障在同一任务编号内配对：outage -> 最近的 restored（先到先配）
    paired_outages = restored_unpaired = 0
    outage_durations, pending_outages = [], []
    for event in ordered:
        if event["kind"] == "outage":
            pending_outages.append(event["ts"])
        elif event["kind"] == "restored":
            if pending_outages:
                paired_outages += 1
                outage_durations.append(event["ts"] - pending_outages.pop(0))
            else:
                restored_unpaired += 1
    outages_unresolved = len(pending_outages)

    # 返修周期：每个 FAIL 判定到同任务下一次有效 verified
    repair_cycles = []
    for position, event in enumerate(valid_verdicts):
        if event["status"] == "FAIL" and position + 1 < len(valid_verdicts):
            repair_cycles.append(valid_verdicts[position + 1]["ts"] - event["ts"])

    # 跨事件类型的耗时（每任务至多一个样本），负时长剔除并记录
    negative, durations = [], {}
    for name, start, end in (
        ("send_to_delivery", first_ts("sent"), delivered_ts),
        ("delivery_to_verdict", delivered_ts, first_verdict_ts),
        ("delivery_to_acceptance", delivered_ts, accepted_ts),
    ):
        if start is None or end is None:
            durations[name] = []
        elif end - start < 0:
            durations[name] = []
            negative.append(name)
        else:
            durations[name] = [end - start]

    invalid_attempts = sum(1 for e in ordered if e["attempt_invalid"])
    attempts = [e["attempt"] for e in ordered if e["attempt"] is not None]

    # 维度取最早非空值；出现多个不同非空值记为冲突
    fields, conflict_values = {}, {}
    for field in GROUP_FIELDS + ("owner",):
        values = _unique([e[field] for e in ordered])
        fields[field] = values[0] if values else ""
        if len(values) > 1:
            conflict_values[field] = values

    evidence_with = sum(1 for e in valid_verdicts if e["evidence"])
    channels = _unique("{0}/{1}#{2}".format(
        e["provider"] or MISSING_VERSION, e["model"] or MISSING_VERSION,
        e["variant"] or MISSING_VERSION) for e in ordered)

    flags = []
    if len(verified) - len(valid_verdicts):
        flags.append("verified状态无效")
    if len(manual_all) - len(manual_valid):
        flags.append("manual状态无效")
    if invalid_attempts:
        flags.append("attempt无效")
    flags.extend("字段冲突:" + field for field in sorted(conflict_values))
    if negative:
        flags.append("负时长:" + "+".join(negative))
    if accepted and stopped_events:
        flags.append("已验收但仍记录stopped")
    if outages_unresolved:
        flags.append("outage未恢复")
    if restored_unpaired:
        flags.append("restored无配对outage")

    return {
        "task": task,
        "category": fields["category"],
        "difficulty": fields["difficulty"],
        "owner": fields["owner"],
        "provider": fields["provider"],
        "model": fields["model"],
        "variant": fields["variant"],
        "events": len(ordered),
        "first_ts": ordered[0]["ts"],
        "last_ts": ordered[-1]["ts"],
        "created_ts": first_ts("created"),
        "first_sent_ts": first_ts("sent"),
        "sent_events": len(sent_events),
        "max_attempt": max(attempts) if attempts else None,
        "delivered_ts": delivered_ts,
        "delivered_events": len(by_kind.get("delivered", [])),
        "first_verdict": first_verdict,
        "first_verdict_ts": first_verdict_ts,
        "verdict_events": len(valid_verdicts),
        "invalid_verdict_status": len(verified) - len(valid_verdicts),
        "accepted": accepted,
        "accepted_ts": accepted_ts,
        "stopped": bool(stopped_events),
        "stopped_ts": first_ts("stopped"),
        "takeover": takeover,
        "manual": {status: manual_counts.get(status, 0) for status in MANUAL_STATUSES},
        "manual_events": len(manual_valid),
        "invalid_manual_status": len(manual_all) - len(manual_valid),
        "repair_events": len(by_kind.get("repair", [])),
        "review_events": len(by_kind.get("review", [])),
        "defects_after": defects_after,
        "defects_before": defects_before,
        "defects_no_delivery": defects_no_delivery,
        "outages": paired_outages + outages_unresolved,
        "outages_unresolved": outages_unresolved,
        "restored_unpaired": restored_unpaired,
        "outage_durations": outage_durations,
        "repair_cycles": repair_cycles,
        "durations": durations,
        "evidence_verified_with": evidence_with,
        "evidence_verified_without": len(valid_verdicts) - evidence_with,
        "evidence_paths": _unique([e["evidence"] for e in ordered]),
        "channels": channels,
        "conflict_values": conflict_values,
        "invalid_attempts": invalid_attempts,
        "negative_durations": negative,
        "unknown_flags": flags,
    }


def _sample_block(summaries, event_count):
    return {"tasks": len(summaries), "events": event_count,
            "task_ids": sorted(s["task"] for s in summaries)}


def _first_pass_block(summaries):
    """首次验收通过率；每个非分母任务恰归入一个 excluded 桶（stopped 优先）。"""
    excluded = {"stopped": 0, "blocked": 0, "stale": 0, "untested": 0,
                "review": 0, "no_valid_verdict": 0}
    pass_ids, fail_ids = [], []
    for s in summaries:
        if s["stopped"]:
            excluded["stopped"] += 1
        elif s["first_verdict"] in RATE_VERDICTS:
            (pass_ids if s["first_verdict"] == "PASS" else fail_ids).append(s["task"])
        elif s["first_verdict"] in VERIFIED_STATUSES:
            excluded[s["first_verdict"].lower()] += 1
        else:
            excluded["no_valid_verdict"] += 1
    denominator = len(pass_ids) + len(fail_ids)
    return {"numerator": len(pass_ids), "denominator": denominator,
            "value": _rate(len(pass_ids), denominator),
            "excluded": excluded,
            "pass_tasks": sorted(pass_ids), "fail_tasks": sorted(fail_ids)}


def _independence_block(summaries):
    """独立交付率；接管只认 manual takeover，回派与正常终审不算接管。"""
    independent, taken_over, not_accepted, not_delegated = [], [], 0, 0
    for s in summaries:
        if not s["accepted"]:
            not_accepted += 1
        elif not s["sent_events"]:
            not_delegated += 1
        elif s["takeover"]:
            taken_over.append(s["task"])
        else:
            independent.append(s["task"])
    denominator = len(independent) + len(taken_over)
    return {"numerator": len(independent), "denominator": denominator,
            "value": _rate(len(independent), denominator),
            "excluded": {"not_accepted": not_accepted, "not_delegated": not_delegated},
            "takeover_tasks": sorted(taken_over), "tasks": sorted(independent)}


def _management_block(summaries):
    manual = {status: 0 for status in MANUAL_STATUSES}
    manual["invalid_status"] = 0
    for s in summaries:
        for status in MANUAL_STATUSES:
            manual[status] += s["manual"][status]
        manual["invalid_status"] += s["invalid_manual_status"]
    manual_total = sum(s["manual_events"] for s in summaries)
    delegated = sum(1 for s in summaries if s["sent_events"])
    unobserved = sorted(s["task"] for s in summaries
                        if s["accepted"] and not s["verdict_events"]
                        and not s["manual_events"])
    return {"manual": manual, "manual_total": manual_total,
            "per_delegated_task": _rate(manual_total, delegated),
            "auto_repair_events": sum(s["repair_events"] for s in summaries),
            "unobserved_intervention_tasks": len(unobserved),
            "unobserved_tasks": unobserved}


def _durations_block(summaries):
    block = {}
    for name in DURATION_KEYS:
        values, contributors, missing = [], [], []
        for s in summaries:
            found = s["durations"][name]
            if found:
                values.extend(found)
                contributors.append(s["task"])
            elif name == "send_to_delivery" and s["first_sent_ts"] is not None:
                missing.append(s["task"])
            elif (name == "delivery_to_verdict" and s["delivered_ts"] is not None
                  and not s["verdict_events"]):
                missing.append(s["task"])
            elif (name == "delivery_to_acceptance" and s["delivered_ts"] is not None
                  and not s["accepted"]):
                missing.append(s["task"])
        block[name] = {"median": _median(values), "samples": len(values),
                       "missing": len(missing), "tasks": sorted(contributors)}
    cycle_values, cycle_tasks = [], []
    for s in summaries:
        if s["repair_cycles"]:
            cycle_values.extend(s["repair_cycles"])
            cycle_tasks.append(s["task"])
    block["repair_cycle"] = {"median": _median(cycle_values),
                             "samples": len(cycle_values),
                             "repair_events": sum(s["repair_events"] for s in summaries),
                             "tasks": sorted(cycle_tasks)}
    outage_values, outage_tasks, unresolved = [], [], 0
    for s in summaries:
        outage_values.extend(s["outage_durations"])
        if s["outage_durations"]:
            outage_tasks.append(s["task"])
        unresolved += s["outages_unresolved"]
    block["outage"] = {"median": _median(outage_values),
                       "samples": len(outage_values),
                       "unresolved": unresolved, "tasks": sorted(outage_tasks)}
    return block


def _defects_block(summaries):
    after = before = no_delivery = 0
    tasks_with = []
    for s in summaries:
        if s["defects_after"] + s["defects_before"] + s["defects_no_delivery"]:
            tasks_with.append(s["task"])
        after += s["defects_after"]
        before += s["defects_before"]
        no_delivery += s["defects_no_delivery"]
    return {"total": after + before + no_delivery, "after_delivery": after,
            "before_delivery": before, "no_delivery_record": no_delivery,
            "tasks_with_defects": len(tasks_with), "tasks": sorted(tasks_with)}


def _evidence_block(summaries):
    with_evidence = without_evidence = 0
    missing = []
    for s in summaries:
        with_evidence += s["evidence_verified_with"]
        without_evidence += s["evidence_verified_without"]
        if s["evidence_verified_without"]:
            missing.append(s["task"])
    return {"verified_events": with_evidence + without_evidence,
            "with_evidence": with_evidence, "without_evidence": without_evidence,
            "missing_evidence_tasks": sorted(missing)}


def _block(summaries, event_count):
    return {
        "sample": _sample_block(summaries, event_count),
        "first_pass_rate": _first_pass_block(summaries),
        "independent_delivery_rate": _independence_block(summaries),
        "management_cost": _management_block(summaries),
        "durations": _durations_block(summaries),
        "defects": _defects_block(summaries),
        "evidence": _evidence_block(summaries),
    }


def _missing_fallback(field):
    return MISSING_VERSION if field in ("provider", "model", "variant") else MISSING_LABEL


def _combined_groups(summaries):
    """按 类别×难度×通道×模型×档位 唯一分组；键排序保证输出稳定。"""
    buckets = {}
    for summary in summaries:
        key = tuple(summary[field] or _missing_fallback(field)
                    for field in GROUP_FIELDS)
        buckets.setdefault(key, []).append(summary)
    groups = []
    for key in sorted(buckets):
        members = buckets[key]
        entry = {"key": dict(zip(GROUP_FIELDS, key)),
                 "label": "类别={0} 难度={1} 通道={2}/{3} 档位={4}".format(*key)}
        entry.update(_block(members, sum(s["events"] for s in members)))
        groups.append(entry)
    return groups


def _rollup(summaries, fields):
    """单维汇总：每个任务只落入一个桶。"""
    buckets = {}
    for summary in summaries:
        key = tuple(summary[field] or _missing_fallback(field) for field in fields)
        buckets.setdefault(key, []).append(summary)
    result = []
    for key in sorted(buckets):
        members = buckets[key]
        key_dict = dict(zip(fields, key))
        entry = {"key": key_dict,
                 "label": " ".join("{0}={1}".format(FIELD_LABELS[f], v)
                                   for f, v in key_dict.items())}
        entry.update(_block(members, sum(s["events"] for s in members)))
        result.append(entry)
    return result


def _data_quality(raw_count, used, ignored, summaries):
    buckets = {}
    for record in ignored:
        bucket = buckets.setdefault(record["reason"],
                                    {"count": 0, "details": Counter(), "examples": []})
        bucket["count"] += 1
        if record["detail"]:
            bucket["details"][record["detail"]] += 1
        if len(bucket["examples"]) < 10:
            bucket["examples"].append(record["task"] or "#" + str(record["index"]))
    ignored_list = []
    for reason in sorted(buckets):
        bucket = buckets[reason]
        entry = {"reason": reason, "count": bucket["count"],
                 "examples": bucket["examples"]}
        if bucket["details"]:
            entry["details"] = dict(sorted(bucket["details"].items()))
        ignored_list.append(entry)

    def flagged(attribute):
        return sorted(s["task"] for s in summaries if s[attribute])

    conflicts = []
    for s in summaries:
        for field in sorted(s["conflict_values"]):
            conflicts.append({"task": s["task"], "field": field,
                              "values": s["conflict_values"][field]})
    negatives = [{"task": s["task"], "metrics": list(s["negative_durations"])}
                 for s in summaries if s["negative_durations"]]
    return {
        "events_total": raw_count,
        "events_used": len(used),
        "events_ignored": len(ignored),
        "ignored": ignored_list,
        "invalid_verified_status": {"count": sum(s["invalid_verdict_status"]
                                                 for s in summaries),
                                    "tasks": flagged("invalid_verdict_status")},
        "invalid_manual_status": {"count": sum(s["invalid_manual_status"]
                                               for s in summaries),
                                  "tasks": flagged("invalid_manual_status")},
        "invalid_attempts": {"count": sum(s["invalid_attempts"] for s in summaries),
                             "tasks": flagged("invalid_attempts")},
        "missing_fields": {field: sum(1 for e in used if not e[field])
                           for field in GROUP_FIELDS + ("owner",)},
        "unmarked_version_tasks": sorted(s["task"] for s in summaries
                                         if not (s["provider"] and s["model"]
                                                 and s["variant"])),
        "unlabeled_tasks": sorted(s["task"] for s in summaries
                                  if not s["category"] or not s["difficulty"]),
        "field_conflicts": conflicts,
        "negative_durations": negatives,
        "incomplete": {
            "sent_never_delivered": sorted(
                s["task"] for s in summaries
                if s["first_sent_ts"] is not None and s["delivered_ts"] is None),
            "delivered_never_verified": sorted(
                s["task"] for s in summaries
                if s["delivered_ts"] is not None and not s["verdict_events"]),
            "repair_without_followup": sorted(
                s["task"] for s in summaries
                if s["repair_events"] and not s["repair_cycles"]),
            "unresolved_outages": sorted(
                s["task"] for s in summaries if s["outages_unresolved"]),
            "restored_without_outage": sorted(
                s["task"] for s in summaries if s["restored_unpaired"]),
            "accepted_and_stopped": sorted(
                s["task"] for s in summaries if s["accepted"] and s["stopped"]),
        },
    }


def summarize(events: list) -> dict:
    """汇总任务事件，返回可 JSON 序列化的报表 dict；不做任何 I/O。

    `events` 为扁平事件字典列表（字段与枚举见模块 docstring）；顺序不影响
    结果。报表结构见模块 docstring「输出顶层键」。
    """
    raw = list(events)
    used, ignored = [], []
    for index, item in enumerate(raw):
        event, problem = _parse_event(item, index)
        if event is None:
            ignored.append(problem)
        else:
            used.append(event)

    by_task = {}
    for event in used:
        by_task.setdefault(event["task"], []).append(event)
    summaries = [_build_task(task, by_task[task]) for task in sorted(by_task)]

    kind_counts = Counter(event["kind"] for event in used)
    totals = {
        "events_total": len(raw),
        "events_used": len(used),
        "events_ignored": len(ignored),
        "events_by_kind": {kind: kind_counts.get(kind, 0) for kind in KINDS},
        "tasks": len(summaries),
        "delegated_tasks": sum(1 for s in summaries if s["sent_events"]),
        "not_delegated_tasks": sum(1 for s in summaries if not s["sent_events"]),
        "accepted_tasks": sum(1 for s in summaries if s["accepted"]),
        "stopped_tasks": sum(1 for s in summaries if s["stopped"]),
        "takeover_tasks": sum(1 for s in summaries if s["takeover"]),
        "manual_events": sum(s["manual_events"] for s in summaries),
        "repair_events": sum(s["repair_events"] for s in summaries),
        "review_events": sum(s["review_events"] for s in summaries),
        "defect_events": sum(s["defects_after"] + s["defects_before"]
                             + s["defects_no_delivery"] for s in summaries),
    }
    return {
        "schema": SCHEMA,
        "definitions": DEFINITIONS,
        "totals": totals,
        "overall": _block(summaries, len(used)),
        "groups": _combined_groups(summaries),
        "by_category": _rollup(summaries, ("category",)),
        "by_difficulty": _rollup(summaries, ("difficulty",)),
        "by_channel": _rollup(summaries, ("provider", "model")),
        "by_variant": _rollup(summaries, ("variant",)),
        "tasks": summaries,
        "data_quality": _data_quality(len(raw), used, ignored, summaries),
    }
