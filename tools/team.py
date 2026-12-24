"""本地协作。默认只查询状态，显式启用的命令文档试点才允许有限自动返修。"""

import argparse
import json
import re
import sys
import time
from pathlib import Path

from team_flow import (
    CODEBOOK,
    CONCURRENCY_LIMITS,
    MODELS,
    OWNERS,
    ROOT,
    Ledger,
    LedgerChanged,
    advance,
    capacity_block,
    check_capacity,
    latest_turn,
    check_model,
    check_role,
    is_review,
    confirm,
    freeze,
    hashes,
    new_task,
    require,
    route,
    scope,
    signature,
    stop,
    sync,
    transmit,
)
from team_queue import lane_tasks, last_dispatched, queue_decision
from team_verify import SUITES, current_report, digest, run_suite, suite_files

COMMANDS = "doctor parent start attach status watch stop disable verify check review revise accept close stats mark".split()
REVIEWERS = ["Codex", *dict.fromkeys(o for o in OWNERS.values() if o not in {"Kimi", "Qwen4"})]


def connect():
    from team_api import Client

    c = Client(ROOT)
    require(c.health().get("isOpenCodeReady"), "OpenCode 未就绪")
    c.get("info")
    return c


def directory(client, sid):
    s = client.get_session(sid)
    require(Path(s["location"]["directory"]).resolve() == ROOT and s["id"] == sid, "项目目录不符")
    return s


def board(client, sid, state):
    directory(client, sid)
    client.set_state(sid, state)
    s = directory(client, sid)
    require(
        s["metadata"]["openchamber"]["work"]["state"] == state and not s["time"].get("archived"),
        "看板状态未生效",
    )


def launch(db, client, a):
    mode = "build" if a.file else "plan"
    require(a.variant, "派单须明确 --variant")
    m = route(a.member, a.variant)
    require(
        any(
            row["providerID"] == m["providerID"]
            and row["id"] == m["id"]
            and row.get("enabled")
            and m["variant"] in [v["id"] for v in row["variants"]]
            for row in client.get("model")["data"]
        )
        and any(r["id"] == mode for r in client.get("agent")["data"]),
        "本机未启用此组合",
    )
    require(
        directory(client, a.parent)["metadata"]["openchamber"]["work"]["state"] == "open",
        "父任务未在进行中",
    )
    t = new_task(a.task, m, mode, a.file, a.category, a.difficulty)
    t["parent"] = a.parent
    if a.cmd == "attach":
        require(not a.pilot, "已启动的工作不得追授自动返修")
        t["sid"] = a.sid
        t.update(state="running")
        sess = confirm(client, t)
        check_capacity(db, t)
        require(not client.get("session/" + a.sid + "/inbox")["data"], "仍有待处理消息")
        messages = latest_turn(client, a.sid)
        require({"user", "assistant"} <= {m["type"] for m in messages}, "等待实际答复后再接管")
        user = next(x for x in messages if x["type"] == "user")
        check_role(t["owner"], t["category"], independent=is_review(user["text"]))
        check_model(next(x for x in messages if x["type"] == "assistant"), t)
        t.update(state="running", request=signature(user["text"]))
        db.save(t, "created", ts=sess["time"]["created"] / 1000)
        db.save(t, "sent", ts=user["time"]["created"] / 1000)
        sync(db, client, t)
        return
    require(a.brief.strip(), "任务目标不能为空")
    independent = a.independent or is_review(a.brief)
    check_role(t["owner"], t["category"], independent=independent, pilot=a.pilot)
    if a.pilot:
        require(
            t["files"] == [CODEBOOK] and (not (ROOT / CODEBOOK).exists() or not audit(ROOT)),
            "试点只授权新增或从合格版本维护命令表",
        )
        before = scope(ROOT)
        t.update(auto=True, original=before.pop(CODEBOOK, None), baseline=signature(before))
    require(a.topic is None or re.fullmatch(r"[\w.-]{1,64}", a.topic), "主题须为短名称")
    t.update(topic=a.topic, independent=independent, fresh=a.fresh or a.pilot)
    brief = t["owner"] + "，" + a.brief
    db.save(t, "created", brief=brief)
    if t["state"] == "queued":
        advance(db, client, t)
        return
    t.update(sid=client.create(a.task, mode, m, a.parent), state="ready")
    db.save(t)
    directory(client, t["sid"])
    transmit(db, client, t, brief)


def audit(root):
    path = root / CODEBOOK
    if not path.is_file() or path.is_symlink():
        return ["缺少普通文件 " + CODEBOOK]
    doc = path.read_text(encoding="utf-8")
    rows = re.findall(r"^\|\s*([a-z]+)\s*\|\s*[^|\s].*\|\s*$", doc, re.M)
    return [
        f"{name} 命令条目应有一行，实际 {rows.count(name)}"
        for name in COMMANDS
        if rows.count(name) != 1
    ]


def auto_check(db, client, t, root=ROOT):
    require(t["state"] == "delivered" and t["auto"] and t["files"] == [CODEBOOK], "未启用")
    now = scope(root)
    current = now.pop(CODEBOOK, None)
    errors = audit(root)
    if (
        signature(now) != t["baseline"]
        or (root / CODEBOOK).is_symlink()
        or current == t.get("original")
    ):
        t.update(auto=False, state="review", reason="范围外文件或判据变化")
        db.save(t, "verified", "REVIEW")
        return
    if errors != audit(root) or current != hashes(root, [CODEBOOK])[CODEBOOK]:
        t.update(auto=False, state="review", reason="检查期间文件变化")
        db.save(t, "verified", "STALE")
        return
    if not errors:
        t.update(state="passed", checked={CODEBOOK: current}, auto=False, reason="")
        db.save(t, "verified", "PASS", CODEBOOK)
        return
    t.update(state="failed", reason=errors)
    db.save(t, "verified", "FAIL", CODEBOOK)
    failures = [error.split()[0] for error in errors]
    if len(t["repairs"]) >= 2 or set(failures).intersection(t.get("previous", [])):
        t.update(auto=False, state="review")
        db.save(t, "escalated")
        return
    t["repairs"].append(signature(errors))
    t["previous"] = failures
    t["attempt"] += 1
    transmit(
        db,
        client,
        t,
        "只修复命令表。复现：逐项核对 tools/team.py 的 COMMANDS 和 "
        + CODEBOOK
        + " 中的 | 命令 | 行。\n"
        + "\n".join(errors),
        repair=True,
    )


def describe(db, t):
    hidden = {"baseline", "request", "previous_request", "checked", "repairs", "pending_file", "brief_hash"}
    result = {k: v for k, v in t.items() if k not in hidden}
    if "lane" in t:
        tasks = db.all()
        rows = lane_tasks(tasks, t)
        result["queue"] = [r["task"] for r in rows if r["state"] == "queued"]
        result["session"] = (last_dispatched(rows) or {}).get("sid")
        if result["queue"]:
            head, why = queue_decision(rows)
            if head:
                why = capacity_block(tasks, head[1]) or why
            result["queue_wait"] = why or "等待 watch 核对会话空闲及收件箱"
    return result


def watch(db, client, key, seconds):
    until = time.monotonic() + seconds
    down = False
    while True:
        t = db.read(key)
        if not t["watching"] or t["state"] in {"stopping", "stopped", "accepted"}:
            return t["state"]
        try:
            if t["state"] != "queued":
                sync(db, client, t)
                if t["state"] == "delivered" and t["auto"]:
                    auto_check(db, client, t)
            if "lane" in t:
                advance(db, client, t)
                t = db.read(key)
            if down:
                db.save(t, "restored")
                down = False
            left = until - time.monotonic()
            if t["state"] not in {"sending", "running", "queued"} or left <= 0:
                return describe(db, t)
            if t["state"] == "queued":
                time.sleep(min(2, left))
                continue
            # 事件只用作唤醒信号。恢复后由消息和收件箱对账。
            start = time.monotonic()
            for event in client.events(min(10, max(1, int(left)))):
                if t["sid"] in str(event):
                    break
            time.sleep(max(0, min(1, left) - (time.monotonic() - start)))
        except (ConnectionError, TimeoutError, OSError):
            if not down:
                db.save(db.read(key), "outage")
                down = True
            if time.monotonic() >= until:
                raise
            time.sleep(2)
        except LedgerChanged:
            if time.monotonic() >= until:
                return describe(db, db.read(key))
            continue
        except ValueError:
            current = db.read(key)
            if not current["watching"]:
                return current["state"]
            raise


def match_suite(t, suite):
    """禁止用无关套件、缺少的产物或对话回复替代任务验收。"""
    files = set(t["files"])
    if suite == "hills":
        return bool(
            files.intersection(
                {"tools/team_hills.py", "game/tests/hills_field.gd", "game/tests/hills_edges.gd"}
            )
        ) and all(
            name
            in {
                "tools/team_hills.py",
                "tools/test_team_hills.py",
                "tools/hills_baseline.json",
                "game/tests/hills_field.gd",
                "game/tests/hills_edges.gd",
            }
            for name in files
        )
    return bool(files) and files.issubset({"tools/" + name for name in suite_files(suite)})


def record(db, t, cmd, a, root=ROOT):
    if cmd == "disable":
        t.update(auto=False, watching=False)
        db.save(t, "disabled")
        return
    if cmd == "mark":
        db.save(
            t,
            a.action if a.action in ("defect", "outage", "restored") else "manual",
            a.action,
            a.evidence,
        )
        return
    require(t["state"] not in {"stopped", "stopping", "accepted"}, "任务已终止")
    evidence = getattr(a, "evidence", "")
    if cmd in ("check", "review"):
        require(
            evidence
            and not Path(evidence).is_absolute()
            and (root / evidence).resolve().is_relative_to(root.resolve())
            and (root / evidence).is_file()
            and (root / evidence).suffix.lower() not in (".nobivault", ".env"),
            "需要可核对的本地证据",
        )
    current = hashes(root, t["files"])
    if cmd == "check":
        require(t["state"] in {"delivered", "failed", "review", "passed", "reviewed"}, "未交付")
        require(not t["auto"], "试点先通过 watch 验收")
        if a.result == "PASS":
            require(all(current.values()), "缺少交付文件")
        t.update(
            state="passed" if a.result == "PASS" else "review",
            checked=current,
            evidence_hash={evidence: digest(root / evidence)},
        )
        db.save(t, "verified", a.result, evidence)
        return
    require(t["state"] == ("passed" if cmd == "review" else "reviewed"), "需要先验收，再独立复核")
    proof = t.get("evidence_hash", {})
    if (
        current != t["checked"]
        or any(not (root / p).is_file() or digest(root / p) != v for p, v in proof.items())
        or (t.get("hill_run") and not current_report(root / t["hill_run"], root))
        or (t.get("suite") and suite_files(t["suite"]) != t["inputs"])
    ):
        t.update(state="review")
        db.save(t, "verified", "STALE")
        raise ValueError("交付文件已变化，需要重新验证")
    if cmd == "review":
        require(a.reviewer in REVIEWERS, "该成员不承担独立复核")
        require(t["owner"] != a.reviewer, "不得自行复核")
        t.update(
            state="reviewed",
            reviewer=a.reviewer,
            evidence_hash={**proof, evidence: digest(root / evidence)},
        )
        db.save(t, "review", "PASS", evidence)
    else:
        t.update(state="accepted")
        db.save(t, "accepted")


class TeamParser(argparse.ArgumentParser):
    """只有 Kimi 新派单有默认档位，接管旧会话时仍按实核对。"""

    def parse_args(self, args=None, namespace=None):
        parsed = super().parse_args(args, namespace)
        if parsed.cmd in {"start", "attach"} and parsed.variant is None:
            if parsed.cmd == "start" and parsed.member in {"kimi", "kimi-wb"}:
                parsed.variant = "high"
            else:
                self.error("请指定 --variant")
        return parsed


def parser():
    p = TeamParser(description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)
    for name in COMMANDS:
        q = sub.add_parser(name)
        if name == "parent":
            q.add_argument("title")
        if name == "stats":
            q.add_argument("--full", action="store_true")
        if name in {"close", "start", "attach"}:
            q.add_argument("parent")
        if name not in {"doctor", "parent", "stats", "close", "verify"}:
            q.add_argument("task", **({"nargs": "?"} if name == "status" else {}))
        if name in {"start", "attach"}:
            q.add_argument("brief" if name == "start" else "sid")
            q.add_argument("--member", choices=MODELS, required=True)
            q.add_argument("--variant", choices=["low", "high", "max"],
                           help="仅 Kimi 新单默认为 high，特别必要时才指定 max")
            q.add_argument("--file", action="append", default=[])
            q.add_argument("--category", default="tools")
            q.add_argument("--difficulty", choices=["low", "normal", "high"], default="normal")
            q.add_argument("--pilot", action="store_true")
        if name == "start":
            q.add_argument("--topic", help="同岗位的相近工作使用相同短主题")
            q.add_argument("--independent", action="store_true", help="独立复核，禁止派给 Kimi、Qwen4")
            q.add_argument("--fresh", action="store_true", help="仅隔离上下文，不改变任务职责")
        if name == "watch":
            q.add_argument("--seconds", type=int, default=600)
        if name == "revise":
            q.add_argument("feedback")
        if name == "verify":
            q.add_argument("suite", choices=["hills", *SUITES])
            q.add_argument("--godot")
            q.add_argument("--task")
        if name == "review":
            q.add_argument("reviewer", choices=REVIEWERS)
        if name == "check":
            q.add_argument(
                "result", choices=["PASS", "FAIL", "REVIEW", "STALE", "BLOCKED", "UNTESTED"]
            )
        if name in ("check", "review"):
            q.add_argument("evidence")
        if name == "mark":
            q.add_argument(
                "action", choices="check remind run reassign takeover defect outage restored".split()
            )
            q.add_argument("--evidence", default="")
    return p


def enabled_members(client):
    enabled = {(r["providerID"], r["id"]): {v["id"] for v in r.get("variants", [])}
               for r in client.get("model")["data"] if r.get("enabled")}
    return {key: sorted(enabled.get((p, name), set()).intersection(variants))
            for key, (p, name, variants) in MODELS.items()}


def run(a):
    db = Ledger()
    cmd = a.cmd
    if cmd == "stats":
        from team_stats import summarize

        report = summarize(
            [
                e
                for e in db.events()
                if e["kind"]
                not in {"dispatch", "testing", "disabled", "cancel", "conflict", "escalated"}
            ]
        )
        if a.full:
            return report

        def fraction(r):
            return f"{r['numerator']}/{r['denominator']}" if r["denominator"] else "无有效样本"

        # 脚本首判可能通过，随后独立复核仍可能退回。分别计量，避免掩盖内容问题。
        def first_delivery(group):
            tasks = [
                row
                for row in report["tasks"]
                if row["task"] in group["sample"]["task_ids"]
                and row["accepted"]
                and row["sent_events"]
                and not row["stopped"]
            ]
            good = sum(
                row["first_verdict"] == "PASS"
                and row["sent_events"] == 1
                and not row["repair_events"]
                and not row["manual"]["reassign"]
                and not row["takeover"]
                for row in tasks
            )
            return f"{good}/{len(tasks)}" if tasks else "无已验收样本"

        return [
            {
                **g["key"],
                "任务": g["sample"]["task_ids"],
                "首次判定通过": fraction(g["first_pass_rate"]),
                "一次交付免返修": first_delivery(g),
                "独立交付": fraction(g["independent_delivery_rate"]),
                "已记录人工介入": g["management_cost"]["manual_total"],
                "自动返修": g["management_cost"]["auto_repair_events"],
                "交付后缺陷": g["defects"]["after_delivery"],
                "派单到交付中位秒": g["durations"]["send_to_delivery"]["median"],
                "交付到首判中位秒": g["durations"]["delivery_to_verdict"]["median"],
            }
            for g in report["groups"]
        ]
    if cmd == "verify":
        from team_verify import run_hills

        def execute(cancel):
            if a.suite == "hills":
                return run_hills(a.godot, stopped=cancel)
            return run_suite(a.suite, stopped=cancel)

        if not a.task:
            return execute(lambda: False)
        t = db.read(a.task)
        require(t["state"] in {"delivered", "review"} and not t["auto"], "未交付或已有专用验收")
        require(match_suite(t, a.suite), "交付物超出该套件范围，请补充专项证据")
        before = hashes(ROOT, t["files"])
        require(all(before.values()), "缺少声明的交付文件")
        t.update(state="testing")
        db.save(t, "testing")
        data = execute(lambda: db.read(a.task)["state"] != "testing")
        if db.read(a.task)["state"] == "testing":
            if hashes(ROOT, t["files"]) != before:
                data.update(status="STALE", reason="交付物在验收期间变化")
                (ROOT / data["evidence"]).write_text(
                    json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8"
                )
            t.update(
                state="passed" if data["status"] == "PASS" else "review",
                checked=before,
                hill_run=data["evidence"] if a.suite == "hills" else None,
                suite=data.get("suite"),
                inputs=data.get("inputs"),
                evidence_hash={data["evidence"]: digest(ROOT / data["evidence"])},
            )
            db.save(t, "verified", data["status"], data["evidence"])
        else:
            data.update(status="BLOCKED", reason="该任务已停止或改动，结果不作验收依据")
        return data
    if cmd in ("check", "review", "accept", "disable", "mark"):
        record(db, db.read(a.task), cmd, a)
        t = db.read(a.task)
        if cmd == "accept" and any(r["state"] == "queued" for r in lane_tasks(db.all(), t)):
            advance(db, connect(), t)
        return t["state"]
    if cmd == "status" and not a.task:
        return {t["task"]: t["state"] for t in db.all()}
    if cmd == "stop":
        t = db.read(a.task)
        if t["state"] == "stopped":
            return t["state"]
        freeze(db, t)
        if t["state"] == "stopped":
            return t["state"]
        stop(db, connect(), t)
        return t["state"]
    c = connect()
    if cmd == "doctor":
        members = enabled_members(c)
        return {
            "directory": c.get("location")["directory"],
            "ready": True,
            "members": members,
            "docs_tests_batch": {"primary": route("hy", "high"), "backup": route("glm", "high"),
                                 "hy_session_limit": CONCURRENCY_LIMITS[OWNERS["hy"]]},
            "agents": [r["id"] for r in c.get("agent")["data"]],
        }
    if cmd == "parent":
        # 父看板不发送模型请求。子任务始终按显式指定的成员派发。
        members = enabled_members(c)
        member = next((key for key in ("hy", "glm") if "high" in members[key]), None)
        require(member, "父看板缺少 HY4.1 免费入口或 GLM 备用入口的 high 档")
        sid = c.create(a.title, "plan", route(member, "high"))
        board(c, sid, "open")
        return sid
    if cmd == "close":
        group = [t for t in db.all() if t["parent"] == a.parent]
        require(group and all(t["state"] in {"stopped", "accepted"} for t in group), "仍有未办结任务")
        for sid in dict.fromkeys(t["sid"] for t in group if t.get("sid")):
            child = directory(c, sid)
            require(child.get("parentID") == a.parent, "子任务归属已变化")
            require(not c.get("session/" + sid + "/inbox")["data"], "子任务仍有排队指令")
            messages = c.get("session/" + sid + "/message")["data"]
            require(not messages or messages[0]["type"] == "idle", "子任务仍在执行")
            board(c, sid, "done")
        board(c, a.parent, "done")
        return "done"
    if cmd in ("start", "attach"):
        launch(db, c, a)
        t = db.read(a.task)
        return t["sid"] if t.get("sid") else describe(db, t)
    if cmd == "watch":
        return watch(db, c, a.task, a.seconds)
    t = db.read(a.task)
    if cmd == "revise":
        transmit(db, c, t, a.feedback, revise=True)
        return t["state"]
    sync(db, c, t)
    return describe(db, t)


if __name__ == "__main__":
    try:
        args = parser().parse_args()
        data = run(args)
        print(json.dumps(data, ensure_ascii=False, indent=2))
        if args.cmd == "verify" and data["status"] != "PASS":
            sys.exit(1)
    except Exception as exc:
        print(
            type(exc).__name__,
            str(exc) if isinstance(exc, ValueError) else "操作未完成，请核对本机服务或任务状态",
            file=sys.stderr,
        )
        sys.exit(2)
