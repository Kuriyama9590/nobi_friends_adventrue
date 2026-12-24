"""任务账本和调度决策。会话正文、服务配置和测试原件不入库。"""

import json
import os
import re
import sqlite3
import tempfile
import time
from pathlib import Path
from urllib.parse import quote

from team_queue import FINAL, lane_tasks, last_dispatched, overlaps, queue_decision, reusable_lane
from team_verify import LOCAL, ROOT, digest, signature

MODELS = {
    "kimi": ("kimi-coding", "k3.2-flash", ("high", "max")),
    "kimi-wb": ("workbuddy", "kimi-k3.2-flash", ("high", "max")),
    "glm": ("zhipuai-coding-plan", "glm-5.3-flash", ("high", "max")),
    "qwen": ("qwen-local", "qwen4-35b-a3b-ultra", ("max",)),
    "ds": ("workbuddy", "deepseek-v4.1-flash", ("max",)),
    "hy": ("workbuddy", "hy4.1-flash", ("high",)),
    "free": ("opencode", "deepseek-v4.1-flash-free", ("low", "high", "max")),
    "ginka": ("ginka", "deepseek-v4.1-flash-1214", ("high", "max")),
}
OWNERS = {"kimi": "Kimi", "kimi-wb": "Kimi", "glm": "GLM", "ds": "DeepSeek", "hy": "HY4", "free": "DeepSeek", "ginka": "DeepSeek",
          "qwen": "Qwen4"}
CODEBOOK = "docs/协作命令.md"
RUNNING_STATES = {"sending", "running", "stopping"}
CONCURRENCY_LIMITS = {"Kimi": 3, "DeepSeek": 3, "Qwen4": 3, "HY4": 4}
QWEN_CATEGORIES = {"simple", "batch", "data", "vision", "research", "long-context", "draft", "test-draft", "tools"}
KIMI_CATEGORIES = {"frontend", "ui", "model", "art", "animation", "shader", "vfx", "tech-art"}


def is_review(brief):
    return bool(re.search(r"独立(?:复核|审查|验收|复查)|independent review", brief, re.I))


def check_role(owner, category, *, independent=False, pilot=False, files=()):
    # 创建、已排队的旧任务、续派和返修都要经此检查。常规 UI 及着色器美术不在此列。
    kind = category.casefold().replace("_", "-").replace(".", "-")
    # 测试人员可以复现、采样、做回归。不要用测试类别掩盖优化或引擎实现。
    performance = {"perf", "performance"}.intersection(kind.split("-")) or "性能" in kind
    testing = {"test", "tests", "testing", "bench", "benchmark", "benchmarks", "profile",
               "profiling", "regression", "capture", "measurement"}.intersection(kind.split("-"))
    testing = testing or any(tag in kind for tag in ("测试", "回归", "基准", "采样", "测量"))
    implementation = any(tag in kind for tag in ("optim", "engine", "tuning", "优化", "引擎", "调优"))
    engine = "光照引擎" in kind or "lighting-engine" in kind or "light-engine" in kind
    require(not ((performance and (implementation or not testing)) or (engine and not testing)),
            "性能优化和涉及性能的引擎构建由 Codex 主会话亲自负责，可单独派发基准测试和回归")
    if owner == "Qwen4":
        require(category in QWEN_CATEGORIES, "Qwen4 仅接基础工作，可用类别 " + "、".join(sorted(QWEN_CATEGORIES)))
        require(not independent, "Qwen4 不承担独立验收，请交 HY4.1 等未参与实现的成员")
        require(not pilot and not any(p.casefold() == CODEBOOK.casefold() for p in files),
                "Qwen4 不承担命令表试点或正式维护")
    if owner == "Kimi":
        require(category in KIMI_CATEGORIES,
                "Kimi 仅负责前端、建模与技术美术。可用类别 " + "、".join(sorted(KIMI_CATEGORIES)))
        require(not independent, "Kimi 不承担独立复核。仅需隔离美术上下文时请用 --fresh")
        require(not pilot and not any(p.casefold() == CODEBOOK.casefold() for p in files),
                "Kimi 不承担命令表文档试点或维护")


def slot_key(task):
    """同一会话排队只占一个运行名额；无会话的派单按任务临时计一次。"""
    return ("sid", task["sid"]) if task.get("sid") else ("task", task["task"])


def capacity_block(tasks, task):
    """按项目账本、跨父任务统计在途子任务；停止与已交回状态不占名额。"""
    owner = task.get("owner")
    limit = CONCURRENCY_LIMITS.get(owner)
    if limit is None:
        return ""
    active = [
        other
        for other in tasks
        if other.get("task") != task.get("task")
        and other.get("owner") == owner
        and other.get("state") in RUNNING_STATES
    ]
    if owner == "Qwen4" and task.get("category") == "long-context" and any(
        other.get("category") == "long-context" and slot_key(other) != slot_key(task) for other in active
    ):
        return "Qwen4 超长上下文上限 1 已满，请等待空位"
    occupied = {slot_key(other) for other in active}
    occupied.add(slot_key(task))
    if len(occupied) > limit:
        return f"{owner} 同时运行上限 {limit} 已满，请等待空位"
    if owner == "Kimi":
        provider = task.get("model", {}).get("providerID")
        channel_limit = {"kimi-coding": 2, "workbuddy": 1}.get(provider)
        if channel_limit is not None:
            channel_slots = {slot_key(other) for other in active
                             if other.get("model", {}).get("providerID") == provider}
            channel_slots.add(slot_key(task))
            if len(channel_slots) > channel_limit:
                return f"Kimi {provider} 通道上限 {channel_limit} 已满，请等待空位"
    return ""


def has_capacity(tasks, task):
    return not capacity_block(tasks, task)


def require_capacity(tasks, task):
    reason = capacity_block(tasks, task)
    require(not reason, reason)


HEADER = (
    "只处理本单，遇阻回报主会话，不再派单。遵守 AGENTS.md，保密，排除凭据和无关私料。"
    "仅在后台静音操作，不开前台窗口，Godot 用 --headless --audio-driver Dummy，"
    "渲染仅限隔离环境。不得拉取、提交、推送、改会话或越界编辑。交付证据与未测项。\n"
)


def require(ok, note):
    if not ok:
        raise ValueError(note)


class LedgerChanged(ValueError):
    """另一个监听器已抢先更新任务，重新读账本，不能重发。"""


def route(key, variant):
    require(key in MODELS, "未登记或已停派的通道")
    provider, model, variants = MODELS[key]
    require(variant in variants, "停用或不支持的档位")
    return dict(providerID=provider, id=model, variant=variant)


def check_model(reply, t):
    require(
        reply.get("agent") == t["agent"]
        and all((reply.get("model") or {}).get(k) == v for k, v in t["model"].items()),
        "模型、模式或档位不符",
    )


def safe_paths(root, paths):
    names = []
    for name in paths:
        path = root / name
        require(
            not Path(name).is_absolute()
            and path.resolve().is_relative_to(root.resolve())
            and not any(p.startswith(".") or ":" in p for p in Path(name).parts)
            and (not path.exists() or path.is_file())
            and path.resolve() == path.absolute(),
            "只允许仓库内明确的普通文件",
        )
        names.append(Path(name).as_posix())
    return sorted(set(names))


def hashes(root, paths):
    return {p: digest(root / p) if (root / p).is_file() else None for p in safe_paths(root, paths)}


def scope(root):
    """全仓可交付文件内容摘要。排除私有目录、素材包、导出和缓存。"""
    records = {}
    for folder, dirs, files in os.walk(root):
        rel = Path(folder).relative_to(root)
        dirs[:] = [
            d
            for d in dirs
            if not d.startswith(".")
            and d
            not in {"__pycache__", "node_modules", "参考资料", "旧船的灯-河岸试玩", "训练场演示"}
            and (rel / d).as_posix() != "game/builds"
            and not (Path(folder) / d).is_symlink()
        ]
        for name in files:
            p = Path(folder) / name
            if name.startswith(".") and name not in (".gitattributes", ".gitignore"):
                continue
            if p.suffix.lower() in (".zip", ".nobivault", ".pyc") or p.is_symlink():
                continue
            records[(rel / name).as_posix()] = digest(p)
    return records


class Ledger:
    def __init__(self, folder=LOCAL):
        folder.mkdir(parents=True, exist_ok=True)
        self.pending = folder / "pending"
        self.db = sqlite3.connect(folder / "tasks.sqlite3", timeout=10, isolation_level=None)
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS task (name TEXT PRIMARY KEY, body TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS event (seq INTEGER PRIMARY KEY, body TEXT NOT NULL);
        """)

    def read(self, key):
        row = self.db.execute("SELECT body FROM task WHERE name=?", (key,)).fetchone()
        require(row, "未知任务")
        return json.loads(row[0])

    def all(self):
        return [json.loads(r[0]) for r in self.db.execute("SELECT body FROM task ORDER BY rowid")]

    def events(self):
        return [json.loads(r[0]) for r in self.db.execute("SELECT body FROM event ORDER BY seq")]

    def pending_file(self, t):
        name = t["pending_file"]
        require(re.fullmatch(r"brief-[\w-]+", name), "排队文件名异常")
        return self.pending / name

    def save(self, t, kind=None, status="", evidence="", ts=None, *, brief=None):
        key = t["task"]
        require(re.fullmatch(r"[\w.-]{1,64}", key), "请用短任务编号")
        require(
            not evidence
            or (
                not Path(evidence).is_absolute()
                and ".." not in Path(evidence).parts
                and "://" not in evidence
            ),
            "证据只记相对位置",
        )
        pending = None
        self.db.execute("BEGIN IMMEDIATE")
        try:
            row = self.db.execute("SELECT body FROM task WHERE name=?", (key,)).fetchone()
            old = json.loads(row[0]) if row else None
            if old and not t.get("rev"):
                raise ValueError("任务已存在")
            if (old or {}).get("rev", 0) != t.get("rev", 0):
                raise LedgerChanged("任务发生并发修改，请重新查询")
            tasks = self.all()
            if brief is not None:
                require(not old, "任务已存在")
                # 在同一写事务内选会话和登记任务，避免并发 start 各自新建。
                lane = reusable_lane(tasks, t)
                t["lane"] = lane or key
                if lane:
                    t.update(state="queued", brief_hash=signature(brief))
                else:
                    require_capacity(tasks, t)
            if t.get("state") in ("sending", "running"):
                require_capacity(tasks, t)
                if old and old["state"] == "queued":
                    head, _ = queue_decision(lane_tasks(tasks, t))
                    if not (head and head[1]["task"] == key and head[0]["sid"] == t["sid"]
                            and head[0]["request"] == t["previous_request"]):
                        raise LedgerChanged("队首或前单状态已变化")
                elif old and "lane" in t:
                    require(last_dispatched(lane_tasks(tasks, t))["task"] == key,
                            "原会话已续派，不能从历史任务重新发送")
            if old and t["state"] == "stopping" and "lane" in t and t.get("sid"):
                if last_dispatched(lane_tasks(tasks, t))["task"] != key:
                    # 旧交付物可能仍在验收。后续工作已经接管会话，不能发 interrupt。
                    t.update(state="stopped")
                    kind = "stopped"
            if not old:
                for other in tasks:
                    require(not t.get("sid") or t["sid"] != other.get("sid"), "会话已归属其他任务")
                    if other["state"] not in FINAL and overlaps(t, other):
                        require(t["state"] == "queued" and t["lane"] == other.get("lane"),
                                "写入范围重叠，请串行处理")
                if t["state"] == "queued":
                    self.pending.mkdir(exist_ok=True)
                    with tempfile.NamedTemporaryFile(dir=self.pending, prefix="brief-", delete=False) as f:
                        pending = Path(f.name)
                        f.write(brief.encode("utf-8"))
                    t["pending_file"] = pending.name
            t["rev"] = t.get("rev", 0) + 1
            self.db.execute("INSERT INTO task VALUES (?,?) ON CONFLICT(name) DO UPDATE SET body=excluded.body",
                            (key, json.dumps(t)))
            if kind:
                event = {k: t[k] for k in ("task", "category", "difficulty", "owner", "attempt")}
                m = t["model"]
                event.update(
                    ts=time.time() if ts is None else ts,
                    kind=kind,
                    status=status,
                    evidence=evidence,
                    provider=m["providerID"],
                    model=m["id"],
                    variant=m["variant"],
                )
                self.db.execute("INSERT INTO event(body) VALUES (?)", (json.dumps(event),))
            self.db.commit()
        except BaseException:
            self.db.rollback()
            if pending:
                pending.unlink(missing_ok=True)
            raise
        if old and t["state"] != "queued" and old.get("pending_file"):
            self.pending_file(old).unlink(missing_ok=True)


def check_capacity(db, t):
    """派单前预查，实际发送名额仍由 save 在写事务内复核，防并发超发。"""
    require_capacity(db.all(), t)


def new_task(key, model, agent, files, category, difficulty, root=ROOT):
    owner = next((OWNERS[k] for k, (provider, name, _) in MODELS.items()
                  if (provider, name) == (model["providerID"], model["id"])), None)
    require(owner is not None, "未登记的模型通道")
    check_role(owner, category, files=files)
    require(
        agent in ("plan", "build") and (agent == "build") == bool(files),
        "build 须声明写入清单，plan 不得声明写入",
    )
    require(re.fullmatch(r"[\w.-]{1,40}", category), "类别必须是短名称")
    return dict(
        task=key,
        model=model,
        owner=owner,
        agent=agent,
        files=safe_paths(root, files),
        category=category,
        difficulty=difficulty,
        attempt=1,
        state="creating",
        repairs=[],
        auto=False,
        watching=True,
    )


def confirm(client, t):
    session = client.get_session(t["sid"])
    require(session["id"] == t["sid"] and session.get("parentID") == t["parent"], "会话或父任务错误")
    check_model(session, t)
    parent = client.get_session(t["parent"])
    if hasattr(client, "root"):
        require(Path(parent["location"]["directory"]).resolve() == client.root, "不是本项目")
    require(
        parent["id"] == t["parent"]
        and parent.get("metadata", {}).get("openchamber", {}).get("work", {}).get("state") == "open"
        and session["location"]["directory"] == parent["location"]["directory"]
        and session.get("projectID") == parent.get("projectID"),
        "未确认看板、项目或目录",
    )
    return session


def advance(db, client, t):
    """每次最多推进一单。发送前核对原指令、交付、收件箱，发送时再按版本抢占。"""
    rows = lane_tasks(db.all(), t)
    prior = last_dispatched(rows)
    if t["state"] == "queued" and prior and prior["watching"] and prior["state"] in {"running", "sending"}:
        sync(db, client, prior)
        rows = lane_tasks(db.all(), t)
    head, _ = queue_decision(rows)
    if not head:
        return
    prior, waiting = head
    session = confirm(client, prior)
    require(not session.get("time", {}).get("archived"), "会话已归档")
    sid = prior["sid"]
    messages = latest_turn(client, sid)
    if not messages or messages[0]["type"] != "idle" or client.get("session/" + sid + "/inbox")["data"]:
        return
    replies = [m for m in messages if m["type"] == "assistant"]
    require(session.get("outcome") == "succeeded" and replies and replies[0]["id"] == prior["reply"]
            and messages[-1]["type"] == "user" and signature(messages[-1]["text"]) == prior["request"],
            "原会话的交付或指令已变化，暂停续派")
    for reply in replies:
        check_model(reply, prior)
    if not has_capacity(db.all(), waiting):
        return
    path = db.pending_file(waiting)
    require(not path.is_symlink(), "排队指令文件异常")
    try:
        brief = path.read_bytes().decode("utf-8")
    except FileNotFoundError:
        if db.read(waiting["task"])["state"] != "queued":
            return
        raise ValueError("排队指令缺失") from None
    require(signature(brief) == waiting["brief_hash"], "排队指令已变化")
    safe_paths(ROOT, waiting["files"])
    waiting.update(sid=sid, state="ready", request=prior["request"])
    waiting.pop("pending_file")
    waiting.pop("brief_hash")
    transmit(db, client, waiting, f'续单 {waiting["task"]}，仅本次清单有效，沿用已有上下文。\n' + brief)


def transmit(db, client, t, text, repair=False, revise=False):
    # 旧队列和原单返修不会再次调用 new_task，实际发送前也要检查。
    require(any(OWNERS[k] == t["owner"] and t["model"] == route(k, v)
                for k, (_, _, variants) in MODELS.items() for v in variants),
            "原通道已停派或模型不匹配，保留记录并重新分配")
    check_role(t["owner"], t["category"], independent=t.get("independent") or is_review(text),
               pilot=t.get("auto"), files=t["files"])
    if revise:
        require(
            t["state"] in {"delivered", "passed", "review", "reviewed"}
            and t.get("reply")
            and not t["auto"]
            and text.strip(),
            "只允许对已交付、未终审的成果提出明确返修",
        )
    else:
        require(t["state"] == ("failed" if repair else "ready"), "当前状态禁止派单")
    session = confirm(client, t)
    if repair or revise:
        msgs = client.get("session/" + t["sid"] + "/message")["data"]
        require(
            session.get("outcome") == "succeeded"
            and msgs
            and msgs[0]["type"] == "idle"
            and next((m["id"] for m in msgs if m["type"] == "assistant"), None) == t.get("reply"),
            "会话已变化，停止自动返修",
        )
    require(not client.get("session/" + t["sid"] + "/inbox")["data"], "收件箱有在途指令")
    if revise:
        t.update(attempt=t["attempt"] + 1, watching=True, reason="")
        for field in ("evidence_hash", "checked", "hill_run", "suite", "inputs", "reviewer", "reply"):
            t.pop(field, None)
    if t["owner"] == "Qwen4":
        text = (f"本单类别 {t['category']}。只做明确的简单实现、批处理或初筛，复杂玩法、交易、存档、"
                "核心状态机、剧情定案和最终验收交回主会话。区分已验证与推测，附依据。\n" + text)
    if t["owner"] == "Kimi":
        text = f"仅负责前端、建模与技术美术，本单类别 {t['category']}，可做局部自检。独立复核、专项测试与文档交回主会话。\n" + text
    body = HEADER + "允许写入：" + ("、".join(t["files"]) or "无，只读") + "\n" + text
    check_capacity(db, t)
    previous = {k: t.get(k) for k in ("state", "previous_request", "request", "pending_since")}
    t.update(
        state="sending",
        previous_request=t.get("request"),
        request=signature(body),
        pending_since=time.time(),
    )
    try:
        if revise:
            db.save(t, "manual", "reassign")
        else:
            db.save(t, "repair" if repair else "dispatch")
    except BaseException:
        for k, v in previous.items():
            if v is None:
                t.pop(k, None)
            else:
                t[k] = v
        raise
    # 发送前落盘。超时后只按请求摘要对账，绝不盲重试。
    require(db.read(t["task"])["state"] == "sending", "已叫停")
    client.send(t["sid"], body, t["agent"], t["model"])
    t["state"] = "running"
    db.save(t, "sent")


def latest_turn(client, sid):
    """按新到旧查到最近一条用户指令，保留跨分页的模型核对记录。"""
    endpoint = "session/" + sid + "/message"
    page = client.get(endpoint)
    messages = []
    seen = set()
    while page["data"]:
        for item in page["data"]:
            messages.append(item)
            if item["type"] == "user":
                return messages
        cursor = (page.get("cursor") or {}).get("next")
        if not cursor:
            break
        require(cursor not in seen, "会话分页游标重复，暂停核对")
        seen.add(cursor)
        page = client.get(endpoint + "?cursor=" + quote(cursor, safe=""))
    return messages


def sync(db, client, t):
    if t["state"] not in ("running", "sending"):
        return
    session = confirm(client, t)
    endpoint = "session/" + t["sid"]
    messages = latest_turn(client, t["sid"])
    user = next((i for i, msg in enumerate(messages) if msg["type"] == "user"), None)
    actual = signature(messages[user]["text"]) if user is not None else None
    if (
        t["state"] == "sending"
        and (actual is None or actual == t.get("previous_request"))
        and actual != t["request"]
    ):
        # 返修超时后，上一轮的用户消息可能仍是最新一条。不可误判为新的外部指令。
        if time.time() - t["pending_since"] > 60:
            t.update(state="review", auto=False, reason="发送未确认，请先对账，不自动重发")
            db.save(t, "outage")
        return
    if user is None:
        return
    if t.get("request") and actual != t["request"]:
        t.update(state="stopping", auto=False, watching=False, reason="最新指令已变化，停止旧任务")
        db.save(t, "conflict")
        stop(db, client, t)
        return
    if t["state"] == "sending":
        t["state"] = "running"
        db.save(t, "sent", ts=messages[user]["time"]["created"] / 1000)
    turn = messages[:user]
    replies = [m for m in turn if m["type"] == "assistant"]
    if not replies:
        return
    try:
        for r in replies:
            check_model(r, t)
    except ValueError:
        t.update(state="stopping", auto=False, watching=False, reason="实际模型或模式不一致")
        db.save(t, "conflict")
        stop(db, client, t)
        raise
    if not turn or turn[0]["type"] != "idle":
        return
    if client.get(endpoint + "/inbox")["data"]:
        return
    # 部分转发通道会在末条回复带有 HTTP 错误时仍将父会话标为 succeeded。
    # 先核对本单的最后一条回复，避免故障空交付被记为完成并触发下一项。
    if session.get("outcome") != "succeeded" or replies[0].get("error") or replies[0].get("finish") == "error":
        t.update(state="review", auto=False, reason="生成中断或服务异常")
        db.save(t, "outage")
        return
    t.update(state="delivered", reply=replies[0]["id"])
    db.save(t, "delivered", ts=replies[0]["time"]["completed"] / 1000)


def freeze(db, t):
    require(t["state"] != "accepted", "已终审")
    if t["state"] == "queued":
        t.update(state="stopped", watching=False)
        t.pop("pending_file")
        t.pop("brief_hash")
        db.save(t, "stopped")
        return
    if t["state"] == "stopped":
        return
    if t["state"] != "stopping":
        t.update(state="stopping", auto=False, watching=False)
        db.save(t, "cancel")


def stop(db, client, t):
    freeze(db, t)
    if t["state"] == "stopped":
        return
    if t.get("sid"):
        sid = t["sid"]
        session = client.get_session(sid)
        require(session["id"] == sid and session.get("parentID") == t["parent"], "拒绝中断其他会话")
        if hasattr(client, "root"):
            require(Path(session["location"]["directory"]).resolve() == client.root, "拒绝跨项目中断")
        before = client.get("session/" + sid + "/message")["data"]
        if not before or before[0]["type"] != "idle":
            client.interrupt(sid)
        msgs = client.get("session/" + sid + "/message")["data"]
        pending = client.get("session/" + sid + "/inbox")["data"]
        require(
            (not msgs or msgs[0]["type"] == "idle") and not pending,
            "已停用自动操作，仍有在途活动，请复查后重试 stop",
        )
    t["state"] = "stopped"
    db.save(t, "stopped")
