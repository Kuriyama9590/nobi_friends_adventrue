"""任务账本和调度决策。会话正文、服务配置和测试原件不入库。"""

import json
import os
import re
import sqlite3
import time
from pathlib import Path

from team_verify import LOCAL, ROOT, digest, signature

MODELS = {
    "glm": ("zhipuai-coding-plan", "glm-5.3-flash", ("low", "high", "max")),
    "ds": ("workbuddy", "deepseek-v4.1-flash", ("max",)),
    "free": ("opencode", "deepseek-v4.1-flash-free", ("low", "high", "max")),
    "ginka": ("ginka", "deepseek-v4.1-flash-1214", ("high", "max")),
}
CODEBOOK = "docs/协作命令.md"
FINAL = {"accepted", "stopped"}
HEADER = (
    "只处理本单，遇阻回报主会话，不再派单。遵守 AGENTS.md，保密，排除凭据和无关私料。"
    "仅在后台静音操作，不开前台窗口，Godot 用 --headless --audio-driver Dummy，"
    "渲染仅限隔离环境。不得拉取、提交、推送、改会话或越界编辑。交付证据与未测项。\n"
)


def require(ok, note):
    if not ok:
        raise ValueError(note)


def route(key, variant):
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

    def save(self, t, kind=None, status="", evidence="", ts=None):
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
        self.db.execute("BEGIN IMMEDIATE")
        try:
            old = self.db.execute("SELECT body FROM task WHERE name=?", (key,)).fetchone()
            require(
                (not old and not t.get("rev")) or (old and json.loads(old[0])["rev"] == t.get("rev")),
                "任务已存在或发生并发修改，请重新查询",
            )
            if not old:
                for other in self.all():
                    require(not t.get("sid") or t["sid"] != other.get("sid"), "会话已归属其他任务")
                    if other["state"] not in FINAL:
                        require(
                            not {p.casefold() for p in t["files"]}.intersection(
                                p.casefold() for p in other["files"]
                            ),
                            "写入范围重叠，请串行处理",
                        )
            t["rev"] = t.get("rev", 0) + 1
            self.db.execute("INSERT OR REPLACE INTO task VALUES (?,?)", (key, json.dumps(t)))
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
            raise


def new_task(key, model, agent, files, category, difficulty, root=ROOT):
    require(
        agent in ("plan", "build") and (agent == "build") == bool(files),
        "build 须声明写入清单，plan 不得声明写入",
    )
    require(re.fullmatch(r"[\w.-]{1,40}", category), "类别必须是短名称")
    return dict(
        task=key,
        model=model,
        owner="GLM" if model["id"].startswith("glm") else "DeepSeek",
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


def transmit(db, client, t, text, repair=False, revise=False):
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
    body = HEADER + "允许写入：" + ("、".join(t["files"]) or "无，只读") + "\n" + text
    t.update(
        state="sending",
        previous_request=t.get("request"),
        request=signature(body),
        pending_since=time.time(),
    )
    if revise:
        db.save(t, "manual", "reassign")
    else:
        db.save(t, "repair" if repair else "dispatch")
    # 发送前落盘。超时后只按请求摘要对账，绝不盲重试。
    require(db.read(t["task"])["state"] == "sending", "已叫停")
    client.send(t["sid"], body, t["agent"], t["model"])
    t["state"] = "running"
    db.save(t, "sent")


def sync(db, client, t):
    if t["state"] not in ("running", "sending"):
        return
    session = confirm(client, t)
    endpoint = "session/" + t["sid"]
    messages = client.get(endpoint + "/message")["data"]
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
    if session.get("outcome") != "succeeded":
        t.update(state="review", reason="生成中断或服务异常")
        db.save(t, "outage")
        return
    t.update(state="delivered", reply=replies[0]["id"])
    db.save(t, "delivered", ts=replies[0]["time"]["completed"] / 1000)


def freeze(db, t):
    require(t["state"] != "accepted", "已终审")
    if t["state"] != "stopping":
        t.update(state="stopping", auto=False, watching=False)
        db.save(t, "cancel")


def stop(db, client, t):
    freeze(db, t)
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
