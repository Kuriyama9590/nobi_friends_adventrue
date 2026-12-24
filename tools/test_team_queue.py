"""自动排队离线集成测试：临时账本 + 可追踪多个 sid 的模拟客户端，走真实 team.run。

只 patch team.connect 与 team.Ledger，不访问真实服务、真实账本与网络；全部写入仅落在临时目录。
"""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from team import REVIEWERS, parser, run
from team_flow import MODELS, ROOT, Ledger

NEW = ["tools/queue_%s.py" % n for n in "abcdef"]  # 仓库中不存在，仅作授权清单名
HELD = ["AGENTS.md", "README.md"]  # 仓库现有文件，只读，供验收与重叠排队


class FakeClient:
    """记录 create/send/interrupt 的最小客户端，可追踪多个 sid。"""

    def __init__(self):
        self.root = ROOT
        self.sessions = {}
        self.turns = {}
        self.inbox = {}
        self.sent = []
        self.created = []
        self.interrupted = set()

    def create(self, title, agent, model, parent=None):
        sid = "s%d" % (len(self.created) + 1)
        self.created.append(sid)
        self.sessions[sid] = dict(
            id=sid, parentID=parent, projectID="proj", agent=agent, model=model,
            outcome="", time={}, location={"directory": str(ROOT)},
            metadata={"openchamber": {"work": {"state": "open"}}},
        )
        self.turns[sid] = []
        self.inbox[sid] = []
        return sid

    def get_session(self, sid):
        return self.sessions[sid]

    def set_state(self, sid, state):
        self.sessions[sid]["metadata"]["openchamber"]["work"]["state"] = state

    def get(self, path):
        if path == "model":
            return dict(data=[
                dict(providerID=p, id=m, enabled=True, variants=[dict(id=v) for v in vs])
                for p, m, vs in MODELS.values()
            ])
        if path == "agent":
            return dict(data=[dict(id="plan"), dict(id="build")])
        parts = path.split("/")
        store = self.inbox if parts[-1] == "inbox" else self.turns
        return dict(data=store[parts[1]])

    def send(self, sid, body, agent, model):
        self.sent.append((sid, body))
        self.turns[sid] = [dict(type="user", text=body, time=dict(created=5000))]

    def complete(self, sid):
        s = self.sessions[sid]
        self.turns[sid][:0] = [
            dict(type="idle"),
            dict(type="assistant", agent=s["agent"], id="r%d" % len(self.sent),
                 model=dict(s["model"]), time=dict(completed=10000)),
        ]
        s["outcome"] = "succeeded"

    def interrupt(self, sid):
        self.interrupted.add(sid)
        self.turns[sid].insert(0, dict(type="idle"))

    def events(self, limit):
        return []


class QueueFlow(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.db = Ledger(self.root / ".local")
        self.addCleanup(self.db.db.close)
        self.c = FakeClient()

    def cli(self, *words, db=None):
        with patch("team.connect", return_value=self.c), \
                patch("team.Ledger", return_value=db or self.db):
            run(parser().parse_args(list(words)))

    def parent(self, title="板"):
        self.cli("parent", title)
        return self.c.created[-1]  # 不依赖返回值格式

    def start(self, key, parent, files, member="glm", variant="high", category="test", extra=()):
        words = ["start", parent, key, key + " 目标", "--member", member,
                 "--variant", variant, "--category", category] + list(extra)
        for f in files:
            words += ["--file", f]
        self.cli(*words)
        return self.db.read(key)

    def allow(self, body):
        return body.split("允许写入：")[1].split("\n")[0]

    def dispatches(self):
        return [e["task"] for e in self.db.events() if e["kind"] == "dispatch"]

    def test_hy_free_slots_across_parents(self):
        a, b = self.parent(), self.parent("另一板")
        first = self.start("hy0", a, [], "hy", extra=("--topic", "回归"))
        self.assertEqual(first["model"], dict(providerID="workbuddy", id="hy4.1-flash", variant="high"))
        self.assertEqual(self.c.sessions[a]["model"], first["model"])
        for i in range(1, 4):
            self.start("hy" + str(i), b, [], "hy", extra=("--fresh",))
        queued = self.start("hyq", a, [], "hy", extra=("--topic", "回归"))
        self.assertEqual(queued["state"], "queued")
        with self.assertRaisesRegex(ValueError, "HY4 同时运行上限 4"):
            self.start("hy5", b, [], "hy", extra=("--independent",))
        self.assertEqual(len(self.c.sent), 4)
        self.assertEqual(self.start("dev", b, [], "ds", "max")["state"], "running")
        self.assertEqual(self.start("backup", b, [], "glm")["state"], "running")
        self.c.complete(first["sid"])
        self.cli("watch", "hyq", "--seconds", "1")
        self.assertEqual(self.db.read("hyq")["sid"], first["sid"])
        self.assertEqual(self.db.read("hyq")["state"], "running")
        self.cli("stop", "hy1")
        self.assertEqual(self.start("hy5", b, [], "hy", extra=("--independent",))["state"], "running")

    def test_hy_unavailable_does_not_redirect_explicit_task(self):
        models = self.c.get("model")
        hy = next(row for row in models["data"] if row["id"] == "hy4.1-flash")
        hy["id"] = "hy4.1-flash-paid"
        models["data"].append(dict(hy, id="hy4flash-free"))
        original = self.c.get
        with patch.object(self.c, "get", side_effect=lambda path: models if path=="model" else original(path)):
            parent = self.parent()
            self.assertEqual(self.c.sessions[parent]["model"]["id"], "glm-5.3-flash")
            with self.assertRaisesRegex(ValueError, "本机未启用"):
                self.start("nohy", parent, [], "hy")
            self.assertEqual(self.c.sent, [])
            self.assertEqual(self.start("backup", parent, [], "glm")["state"], "running")

    def test_qwen_project_slots_and_queue(self):
        a, b = self.parent(), self.parent("第二板")
        def submit(key, parent, category):
            return self.start(key, parent, [], "qwen", "max", category)

        first = submit("extract", a, "long-context")
        self.assertEqual(first["model"], {"providerID": "qwen-local", "id": "qwen4-35b-a3b-ultra", "variant": "max"})
        with self.assertRaisesRegex(ValueError, "超长上下文上限 1"):
            submit("other", b, "long-context")
        self.assertEqual(submit("images", b, "vision")["state"], "running")
        self.assertEqual(submit("numbers", a, "data")["state"], "running")
        self.assertEqual(submit("next", a, "long-context")["state"], "queued")
        with self.assertRaisesRegex(ValueError, "上限 3"):
            submit("draft", b, "draft")
        self.assertEqual(len(self.c.created), 5)

    def test_qwen_max_only_and_no_final_review(self):
        p = self.parent()
        for variant in ("high", "low"):
            with self.assertRaisesRegex(ValueError, "档位"):
                self.start("wrong", p, [], "qwen", variant, "data")
        for category in ("transaction", "save", "review", "model"):
            with self.assertRaisesRegex(ValueError, "Qwen4"):
                self.start("wrong", p, [], "qwen", "max", category)
        for flag in ("--independent", "--pilot"):
            with self.assertRaisesRegex(ValueError, "Qwen4"):
                self.start("wrong", p, [], "qwen", "max", "data", (flag,))
        with self.assertRaisesRegex(ValueError, "Qwen4"):
            self.cli("start", p, "wrong", "独立验收", "--member", "qwen", "--variant", "max")
        self.assertNotIn("Qwen4", REVIEWERS)
        self.assertEqual(self.c.created, [p])

    def test_kimi_art_can_isolate_context_but_never_take_reviews(self):
        p = self.parent()
        for flag in ("--independent", "--pilot"):
            with self.assertRaisesRegex(ValueError, "Kimi 不承担"):
                self.start("review", p, [], "kimi", "max", "art", (flag,))
        with self.assertRaisesRegex(ValueError, "Kimi 不承担"):
            self.cli("start", p, "review", "独立复核灯光", "--member", "kimi", "--variant", "max",
                     "--category", "art", "--fresh")
        self.assertEqual(self.c.created, [p])
        self.assertEqual(self.c.sent, [])
        base = self.start("model", p, [], "kimi", "max", "model")
        fresh = self.start("other", p, [], "kimi", "max", "model", ("--fresh",))
        follow = self.start("next", p, [], "kimi", "max", "model")
        self.assertNotEqual(base["sid"], fresh["sid"])
        self.assertEqual(follow["lane"], base["lane"])
        self.assertIn("仅负责前端", self.c.sent[0][1])

    def test_same_profile_queues_and_creates_once(self):
        p = self.parent()
        self.start("t1", p, NEW[:1])
        s1 = self.db.read("t1")["sid"]
        self.assertEqual(self.db.read("t1")["state"], "running")
        t2 = self.start("t2", p, NEW[1:2])
        self.assertEqual(t2["state"], "queued")
        self.assertEqual(self.c.created, [p, s1])
        self.assertEqual([sid for sid, _ in self.c.sent], [s1])
        self.assertEqual(self.dispatches(), ["t1"])

    def test_watch_delivers_then_dispatches_fifo(self):
        p = self.parent()
        for i, key in enumerate(("t1", "t2", "t3")):
            self.start(key, p, NEW[i:i + 1])
        s1 = self.db.read("t1")["sid"]
        self.c.complete(s1)
        self.cli("watch", "t1", "--seconds", "0")
        self.assertEqual(self.db.read("t1")["state"], "delivered")
        self.assertEqual(self.db.read("t2")["state"], "running")
        self.assertEqual(self.db.read("t2")["sid"], s1)
        self.assertEqual(self.db.read("t3")["state"], "queued")
        body = self.c.sent[1][1]
        self.assertEqual(self.allow(body), NEW[1])  # 只授权本单
        self.assertTrue(NEW[0] not in body and NEW[2] not in body)
        self.c.complete(s1)
        self.cli("watch", "t2", "--seconds", "0")
        self.assertEqual(self.db.read("t3")["state"], "running")
        self.assertEqual(self.allow(self.c.sent[2][1]), NEW[2])
        self.assertEqual(len(self.c.created), 2)
        total = len(self.c.sent)
        self.cli("watch", "t1", "--seconds", "0")
        self.cli("watch", "t2", "--seconds", "0")
        self.assertEqual(len(self.c.sent), total)  # 重复 watch 不重发
        self.assertEqual(self.dispatches(), ["t1", "t2", "t3"])  # 单独编号且 FIFO

    def test_manual_accept_without_reply_does_not_trap_new_work(self):
        p = self.parent()
        prior = self.start("interrupted", p, HELD)
        sid = prior["sid"]
        self.c.complete(sid)
        self.c.sessions[sid]["outcome"] = "failed"
        self.cli("watch", "interrupted", "--seconds", "0")
        self.assertEqual(self.db.read("interrupted")["state"], "review")
        self.cli("check", "interrupted", "PASS", HELD[1])
        self.cli("review", "interrupted", "Codex", HELD[1])
        self.cli("accept", "interrupted")
        self.assertFalse(self.db.read("interrupted").get("reply"))
        # 旧会话即使后来显示成功，也不能用未登记的回复分发续单。
        self.c.sessions[sid]["outcome"] = "succeeded"
        nxt = self.start("retry", p, HELD)
        self.assertEqual(nxt["state"], "running")
        self.assertNotEqual(nxt["sid"], sid)
        self.assertEqual(self.dispatches(), ["interrupted", "retry"])
        follow = self.start("follow", p, NEW[:1])
        self.assertEqual(follow["lane"], nxt["lane"])
        self.assertEqual(follow["state"], "queued")

    def test_overlap_waits_until_previous_accepted(self):
        p = self.parent()
        self.start("t1", p, HELD)
        t4 = self.start("t4", p, HELD[1:])  # 与在途单同写 README.md，允许排队
        self.assertEqual(t4["state"], "queued")
        s1 = self.db.read("t1")["sid"]
        self.c.complete(s1)
        self.cli("watch", "t1", "--seconds", "0")
        self.cli("watch", "t4", "--seconds", "0")
        self.assertEqual(self.db.read("t4")["state"], "queued")
        self.assertEqual(len(self.c.sent), 1)
        self.cli("check", "t1", "PASS", HELD[1])
        self.cli("review", "t1", "Codex", HELD[1])
        self.cli("accept", "t1")
        self.assertEqual(self.db.read("t1")["state"], "accepted")
        self.assertEqual(self.db.read("t4")["state"], "running")
        self.assertEqual(self.db.read("t4")["sid"], s1)
        self.assertEqual(self.allow(self.c.sent[1][1]), HELD[1])  # 只授权本单，非并集
        self.assertEqual(self.dispatches(), ["t1", "t4"])

    def test_stop_queued_spares_running_session(self):
        p = self.parent()
        self.start("t1", p, NEW[:1])
        self.start("t2", p, NEW[1:2])
        s1 = self.db.read("t1")["sid"]
        self.cli("stop", "t2")
        self.assertEqual(self.db.read("t2")["state"], "stopped")
        self.assertFalse(self.c.interrupted)
        self.assertEqual(self.db.read("t1")["state"], "running")
        self.c.complete(s1)
        self.cli("watch", "t1", "--seconds", "0")
        self.assertEqual(self.db.read("t1")["state"], "delivered")
        self.assertEqual(len(self.c.sent), 1)
        self.assertTrue(all(NEW[1] not in body for _, body in self.c.sent))

    def test_independent_and_mismatch_start_fresh(self):
        p = self.parent()
        self.start("t1", p, NEW[:1])
        seen = {self.db.read("t1")["sid"]}
        row = self.start("ti", p, NEW[1:2], extra=("--independent",))
        self.assertEqual(row["state"], "running")
        p2 = self.parent("板二")
        cases = [("tp", dict(parent=p2, files=NEW[2:3])),
                 ("tm", dict(member="ds", variant="max", files=NEW[3:4])),
                 ("tw", dict(files=[])),
                 ("tv", dict(variant="max", files=NEW[4:5])),
                 ("tc", dict(category="tools", files=NEW[5:6]))]
        for key, kw in cases:
            row = self.start(key, kw.get("parent", p), kw.get("files", []),
                             member=kw.get("member", "glm"),
                             variant=kw.get("variant", "high"),
                             category=kw.get("category", "test"))
            self.assertEqual(row["state"], "running", key)
            self.assertNotIn(row["sid"], seen, key)
            seen.add(row["sid"])
        self.assertEqual(len(self.c.created), 9)

    def test_inbox_blocks_then_restart_without_resend(self):
        p = self.parent()
        for i, key in enumerate(("t1", "t2", "t3")):
            self.start(key, p, NEW[i:i + 1])
        s1 = self.db.read("t1")["sid"]
        self.c.complete(s1)
        self.c.inbox[s1].append(dict(type="user"))
        self.cli("watch", "t1", "--seconds", "0")
        self.assertEqual(self.db.read("t1")["state"], "running")
        self.assertEqual(self.db.read("t2")["state"], "queued")
        self.assertEqual(len(self.c.sent), 1)
        self.c.inbox[s1].clear()
        again = Ledger(self.root / ".local")
        self.addCleanup(again.db.close)
        self.cli("watch", "t1", "--seconds", "0", db=again)  # 重启账本后凭盘上排队指令续派
        self.assertEqual(again.read("t1")["state"], "delivered")
        self.assertEqual(again.read("t2")["state"], "running")
        self.assertEqual(again.read("t3")["state"], "queued")
        self.assertEqual(len(self.c.sent), 2)
        self.cli("watch", "t1", "--seconds", "0", db=again)
        self.cli("watch", "t2", "--seconds", "0", db=again)
        self.assertEqual(len(self.c.sent), 2)  # 重启后重复 watch 不重发


if __name__ == "__main__":
    unittest.main()
