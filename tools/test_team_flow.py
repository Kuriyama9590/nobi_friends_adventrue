import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from team import COMMANDS, auto_check, describe, launch, match_suite, parser, record, run, watch
from team_flow import (
    CODEBOOK,
    Ledger,
    advance,
    capacity_block,
    new_task,
    route,
    scope,
    signature,
    stop,
    sync,
    transmit,
)


class MockClient:
    def __init__(self, t, root):
        self.info = dict(
            id="s",
            parentID="p",
            projectID="proj",
            model=t["model"],
            agent=t["agent"],
            location=dict(directory=str(root)),
        )
        self.parent = dict(
            id="p",
            projectID="proj",
            location=self.info["location"],
            metadata={"openchamber": {"work": {"state": "open"}}},
        )
        self.messages = []
        self.inbox = []
        self.sent = 0
        self.interrupted = False
        self.lost = False

    def get_session(self, sid):
        return self.info if sid == "s" else self.parent

    def get(self, path):
        return dict(data=self.inbox if path.endswith("inbox") else self.messages)

    def send(self, sid, body, agent, model):
        self.sent += 1
        self.messages = [dict(type="user", text=body, time=dict(created=5000))]
        if self.lost:
            raise TimeoutError()

    def complete(self):
        self.messages[:0] = [
            dict(type="idle"),
            dict(
                type="assistant",
                agent="build",
                id="reply",
                model=self.info["model"],
                time=dict(completed=10000),
            ),
        ]
        self.info["outcome"] = "succeeded"

    def interrupt(self, sid):
        self.interrupted = True
        self.messages.insert(0, dict(type="idle"))


class Exercise(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.path = self.root / CODEBOOK
        self.path.parent.mkdir()
        self.db = Ledger(self.root / ".local")
        self.addCleanup(self.db.db.close)
        self.t = new_task(
            "test", route("glm", "high"), "build", [CODEBOOK], "docs", "normal", self.root
        )
        self.c = MockClient(self.t, self.root)
        self.t.update(
            parent="p", sid="s", state="ready", baseline=signature(scope(self.root)), auto=True
        )
        self.db.save(self.t, "created")

    def write(self, commands):
        self.path.write_text("\n".join("| " + n + " | 说明 |" for n in commands), encoding="utf-8")

    def send(self):
        transmit(self.db, self.c, self.t, "独立样例")

    def finish(self):
        self.c.complete()
        sync(self.db, self.c, self.t)
        auto_check(self.db, self.c, self.t, self.root)

    def test_per_owner_limit_across_parents(self):
        for member in ["kimi", "ds", "glm"]:
            category = "model" if member == "kimi" else "docs"
            rows = []
            for i in range(4):
                key = member + str(i)
                row = new_task(key, route(member, "max"), "plan", [], category, "normal", self.root)
                row.update(parent="board" + str(i), sid=key, state="sending" if i == 0 else "running")
                limit = {"kimi": 2, "ds": 3}.get(member)
                if i == limit:
                    with self.assertRaisesRegex(ValueError, f"上限 {limit}"):
                        self.db.save(row)
                    rows[0].update(state="delivered")
                    self.db.save(rows[0])
                    rows[1].update(state="stopped")
                    self.db.save(rows[1])
                self.db.save(row)
                rows.append(row)

    def queued_pair(self):
        self.t.update(lane="test", auto=False)
        self.send()
        second = new_task("second", self.t["model"], "build", ["docs/b.md"], "docs", "normal")
        second.update(parent="p")
        self.db.save(second, "created", brief="只改第二项")
        self.c.complete()
        sync(self.db, self.c, self.t)
        return second

    def test_queue_restart_lost_ack_and_history_stop(self):
        second = self.queued_pair()
        self.assertTrue(self.db.pending_file(second).exists())
        self.assertNotIn("只改第二项", str(self.db.all()))
        reopened = Ledger(self.root / ".local")
        self.addCleanup(reopened.db.close)
        self.c.lost = True
        with self.assertRaises(TimeoutError):
            advance(reopened, self.c, second)
        self.assertFalse(self.db.pending_file(second).exists())
        self.assertEqual(reopened.read("second")["state"], "sending")
        advance(self.db, self.c, self.t)
        sync(reopened, self.c, reopened.read("second"))
        self.assertEqual(self.db.read("second")["state"], "running")
        stop(self.db, self.c, self.t)
        self.assertFalse(self.c.interrupted)
        self.assertEqual(self.c.sent, 2)

    def test_queue_changed_message_or_brief_fails_closed(self):
        second = self.queued_pair()
        original = self.c.messages[-1]["text"]
        self.c.messages[-1]["text"] = "另一条指令"
        with self.assertRaisesRegex(ValueError, "指令已变化"):
            advance(self.db, self.c, second)
        self.c.messages[-1]["text"] = original
        self.db.pending_file(second).write_text("被改动", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "排队指令已变化"):
            advance(self.db, self.c, second)
        self.assertEqual(self.c.sent, 1)

    def test_queue_concurrent_starts_share_one_reservation(self):
        from concurrent.futures import ThreadPoolExecutor
        from threading import Barrier

        barrier = Barrier(2)

        def start_one(key):
            db = Ledger(self.root / ".local")
            try:
                task = new_task(key, route("kimi", "max"), "plan", [], "model", "normal")
                task.update(parent="p")
                barrier.wait(timeout=5)
                db.save(task, "created", brief=key)
                return task
            finally:
                db.db.close()

        with ThreadPoolExecutor(2) as pool:
            rows = list(pool.map(start_one, ["first", "next"]))
        self.assertEqual(len({r["lane"] for r in rows}), 1)
        self.assertCountEqual([r["state"] for r in rows], ["creating", "queued"])
        queued = next(r for r in rows if r["state"] == "queued")
        record(self.db, queued, "disable", SimpleNamespace(), self.root)
        stop(self.db, self.c, queued)
        self.assertEqual(self.db.read(queued["task"])["state"], "stopped")
        self.assertFalse(self.c.interrupted)

    def test_queue_disabled_previous_never_sends(self):
        second = self.queued_pair()
        record(self.db, self.t, "disable", SimpleNamespace(), self.root)
        report = watch(self.db, self.c, second["task"], 0)
        self.assertIn("停用", report["queue_wait"])
        self.assertEqual(self.c.sent, 1)
        self.assertNotIn("pending_file", report)

    def test_topic_prefers_same_session_even_at_capacity(self):
        def submit(key, topic, category):
            task = new_task(key, route("kimi", "max"), "plan", [], category, "normal")
            task.update(parent="p", topic=topic)
            self.db.save(task, "created", brief=key)
            if task["state"] == "creating":
                task.update(state="ready", sid=key)
                self.db.save(task)
                task.update(state="running")
                self.db.save(task)
            return task

        first = submit("store", "门店", "model")
        second = submit("food", "门店", "art")
        self.assertEqual(second["state"], "queued")
        self.assertEqual(second["lane"], first["lane"])
        self.assertEqual(submit("river", "河岸", "model")["state"], "running")
        self.assertEqual(submit("clerk", "门店", "art")["lane"], first["lane"])
        with self.assertRaisesRegex(ValueError, "上限 2"):
            submit("bridge", "桥梁", "model")

    def test_queue_competing_watchers_claim_once(self):
        second = self.queued_pair()
        other = Ledger(self.root / ".local")
        self.addCleanup(other.db.close)
        original_save = self.db.save

        def race(task, *args, **kw):
            if task["state"] == "sending":
                advance(other, self.c, second)
            return original_save(task, *args, **kw)

        with patch.object(self.db, "save", side_effect=race):
            report = watch(self.db, self.c, "second", 0)
        self.assertEqual(report["state"], "running")
        self.assertEqual(self.c.sent, 2)
        self.assertEqual(describe(self.db, self.t)["queue"], [])

    def test_no_implicit_member_or_unrelated_variant(self):
        for flags in [[], ["--member", "ds"], ["--member", "glm"], ["--variant", "max"]]:
            with patch("sys.stderr"), self.assertRaises(SystemExit):
                parser().parse_args(["start", "p", "links", "只读核对链接", *flags])

    def test_kimi_start_defaults_to_high_never_falls_back(self):
        base = ["p", "cape", "圣诞斗篷建模", "--member", "kimi", "--category", "model"]
        args = parser().parse_args(["start", *base])
        self.assertEqual(args.variant, "high")
        self.assertEqual(route("kimi", args.variant), dict(providerID="kimi-coding", id="k3.2-flash", variant="high"))
        with patch("sys.stderr"), self.assertRaises(SystemExit):
            parser().parse_args(["attach", *base])
        model = route("kimi", "max")
        self.c.get = lambda path: {"data": [{**model, "enabled": True, "variants": [{"id": "max"}]}]}
        with self.assertRaisesRegex(ValueError, "未启用此组合"):
            launch(self.db, self.c, args)
        self.assertEqual(self.c.sent, 0)
        self.assertEqual(parser().parse_args(["start", *base, "--variant", "max"]).variant, "max")
        self.assertEqual(parser().parse_args(["start", *base]).variant, "high")

    def test_kimi_role_for_new_and_resumed_work(self):
        model = route("kimi", "max")
        for category in ["frontend", "ui", "art", "model", "animation", "shader", "vfx", "tech-art"]:
            self.assertEqual(new_task("shop", model, "plan", [], category, "normal")["owner"], "Kimi")
        forbidden = ["logic", "gameplay", "backend", "walk", "input",
                     "save", "collision", "navigation", "debug", "tools", "docs", "test"]
        for category in forbidden:
            with self.assertRaisesRegex(ValueError, "Kimi 仅负责"):
                new_task("links", model, "plan", [], category, "normal")
            old = dict(self.t, owner="Kimi", model=model, category=category)
            for flags in [{}, {"repair": True}, {"revise": True}]:
                with self.assertRaisesRegex(ValueError, "Kimi 仅负责"):
                    transmit(self.db, self.c, old, "再查一次", **flags)
        self.assertEqual(self.c.sent, 0)

    def test_performance_implementation_stays_with_codex(self):
        for name, variant in [("kimi", "high"), ("ds", "max"), ("hy", "high"),
                              ("glm", "high"), ("free", "high"), ("ginka", "high")]:
            model = route(name, variant)
            source = new_task("prior", model, "plan", [], "ui" if name == "kimi" else "logic", "normal")
            for category in ("performance", "GPU_perf", "perf-tuning", "performance_engine",
                             "性能优化", "lighting-engine", "性能引擎构建", "performance-optimization-test"):
                with self.assertRaisesRegex(ValueError, "Codex 主会话"):
                    new_task("blocked", model, "plan", [], category, "normal")
                old = dict(self.t, owner=source["owner"], model=model, category=category)
                for flags in ({}, {"repair": True}, {"revise": True}):
                    with self.assertRaisesRegex(ValueError, "Codex 主会话"):
                        transmit(self.db, self.c, old, "续单", **flags)
        self.assertEqual(self.c.sent, 0)

    def test_performance_tests_can_be_delegated(self):
        for category in ("benchmark", "performance-test", "gpu_profiling", "性能测试", "性能回归", "基准测试"):
            for name in ("hy", "glm"):
                new_task("measure", route(name, "high"), "plan", [], category, "normal")
            with self.assertRaisesRegex(ValueError, "Kimi"):
                new_task("measure", route("kimi", "high"), "plan", [], category, "normal")

    def test_failed_reply_overrides_successful_session(self):
        self.send()
        self.c.complete()
        self.c.messages[1]["error"] = {"type": "provider.internal", "status": 502}
        sync(self.db, self.c, self.t)
        self.assertEqual(self.t["state"], "review")
        self.assertFalse(self.t["auto"])
        self.assertNotIn("reply", self.t)

    def test_kimi_cannot_review_or_maintain_command_table(self):
        with patch("sys.stderr"), self.assertRaises(SystemExit):
            parser().parse_args(["review", "test", "Kimi", CODEBOOK])
        self.send()
        self.write(COMMANDS)
        self.finish()
        with self.assertRaisesRegex(ValueError, "不承担独立复核"):
            record(self.db, self.t, "review", SimpleNamespace(reviewer="Kimi", evidence=CODEBOOK), self.root)
        model = route("kimi", "max")
        with self.assertRaisesRegex(ValueError, "命令表"):
            new_task("doc", model, "build", [CODEBOOK], "ui", "normal", self.root)
        old = dict(self.t, owner="Kimi", model=model, category="ui", auto=False, files=[])
        for changes, text in [({"independent": True}, "核对"), ({"auto": True}, "维护"),
                              ({}, "独立验收美术"), ({}, "Independent review")]:
            for flags in [{}, {"repair": True}, {"revise": True}]:
                with self.assertRaisesRegex(ValueError, "Kimi 不承担"):
                    transmit(self.db, self.c, {**old, **changes}, text, **flags)
        self.assertEqual(self.c.sent, 1)

    def test_explicit_subscription_and_no_credit_fallback(self):
        args = parser().parse_args(["start", "p", "lamp", "制作灯具造型", "--member", "kimi",
                                    "--variant", "max", "--category", "model"])
        model = route("kimi", "max")
        self.assertEqual(model, dict(providerID="kimi-coding", id="k3.2-flash", variant="max"))
        rows = [{**route("ds", "max"), "enabled": True, "variants": [{"id": "max"}]}]
        self.c.get = lambda path: {"data": rows if path == "model" else [{"id": "plan"}]}
        with self.assertRaisesRegex(ValueError, "未启用此组合"):
            launch(self.db, self.c, args)
        self.assertEqual(self.c.sent, 0)
        rows.append({**model, "enabled": True, "variants": [{"id": "max"}]})
        with patch("team.directory", return_value=self.c.parent), \
                patch.object(self.c, "create", create=True, return_value="s") as create, \
                patch("team.transmit") as send:
            launch(self.db, self.c, args)
            create.assert_called_once_with("lamp", "plan", model, "p")
            self.assertEqual(send.call_args.args[2]["owner"], "Kimi")
        args.member = "ds"
        args.variant = None
        with self.assertRaisesRegex(ValueError, "--variant"):
            launch(self.db, self.c, args)

    def test_kimi_approved_backup_shares_role_and_slots(self):
        args = parser().parse_args(["start", "p", "cloth", "节日礼服", "--member", "kimi-wb", "--category", "model"])
        self.assertEqual(args.variant, "high")
        self.assertEqual(route(args.member, args.variant),
                         dict(providerID="workbuddy", id="kimi-k3.2-flash", variant="high"))
        with self.assertRaisesRegex(ValueError, "Kimi 仅负责"):
            new_task("server", route("kimi-wb", "high"), "plan", [], "backend", "normal")
        for i, member in enumerate(["kimi", "kimi", "kimi-wb", "kimi-wb", "kimi"]):
            task = new_task("cloth" + str(i), route(member, "high"), "plan", [], "model", "normal")
            task.update(parent="p" + str(i), sid="c" + str(i), state="running")
            self.assertEqual(task["owner"], "Kimi")
            if i < 3:
                self.db.save(task)
            else:
                with self.assertRaisesRegex(ValueError, "上限 3"):
                    self.db.save(task)
        rows = self.db.all()
        first = next(row for row in rows if row["task"] == "cloth0")
        first["state"] = "delivered"
        self.db.save(first)
        extra = new_task("extra-wb", route("kimi-wb", "high"), "plan", [], "model", "normal")
        extra.update(parent="extra", sid="extra", state="running")
        with self.assertRaisesRegex(ValueError, "workbuddy 通道上限 1"):
            self.db.save(extra)
        self.assertEqual(route("kimi", "high")["providerID"], "kimi-coding")

    def test_kimi_channel_limits_and_session_deduplication(self):
        def row(key, member, sid):
            task = new_task(key, route(member, "high"), "plan", [], "model", "normal")
            task.update(parent=key, sid=sid, state="running")
            return task

        first = row("first", "kimi", "s1")
        second = row("second", "kimi", "s2")
        self.assertIn("kimi-coding 通道上限 2", capacity_block([first, second], row("third", "kimi", "s3")))
        credit = row("credit", "kimi-wb", "w1")
        self.assertEqual("", capacity_block([first, second], credit))
        self.assertEqual("", capacity_block([first, second, credit], row("same-session", "kimi-wb", "w1")))

    def test_channels_owners_and_retired_credit_kimi(self):
        self.assertEqual(route("ds", "max"), dict(providerID="workbuddy", id="deepseek-v4.1-flash", variant="max"))
        self.assertEqual(route("hy", "high"), dict(providerID="workbuddy", id="hy4.1-flash", variant="high"))
        self.assertEqual(route("free", "high"), dict(providerID="opencode", id="deepseek-v4.1-flash-free", variant="high"))
        self.assertEqual(route("ginka", "max"), dict(providerID="ginka", id="deepseek-v4.1-flash-1214", variant="max"))
        with self.assertRaises(ValueError):
            route("wb", "max")  # 旧通道标识仍停用
        with self.assertRaises(ValueError):
            route("ds", "high")  # 错档不可发
        with self.assertRaises(ValueError):
            route("hy", "max")  # 该通道无 max 档
        retired = dict(self.t, owner="Kimi",
                       model=dict(providerID="workbuddy-vps", id="kimi-k3.2-flash", variant="max"))
        for flag in [{}, {"repair": True}, {"revise": True}]:
            with self.assertRaisesRegex(ValueError, "停派"):
                transmit(self.db, self.c, retired, "续派", **flag)
        # 用户明确授权的非美术工作按显式成员与档位派给 DeepSeek 和 HY4，不自动转通道。
        variants = {"ds": "max", "hy": "high", "free": "high", "ginka": "high"}
        for member, category in [("ds", "logic"), ("hy", "debug"), ("free", "backend"), ("ginka", "collision")]:
            row = new_task("try-" + member, route(member, variants[member]), "plan", [], category, "normal")
            self.assertIn(row["owner"], ("DeepSeek", "HY4"))
        # DeepSeek 的三个入口跨父任务计数，不能借其他入口开第四个会话。
        for i, member in enumerate(["ds", "free", "ginka", "ds"]):
            row = new_task("dev" + str(i), route(member, "max"), "plan", [], "logic", "normal")
            row.update(parent=str(i), sid=str(i), state="running")
            if i == 3:
                with self.assertRaisesRegex(ValueError, "DeepSeek 同时运行上限 3"):
                    self.db.save(row)
            else:
                self.db.save(row)

    def test_complete_loop(self):
        self.send()
        self.write(COMMANDS[:-1])
        self.finish()
        self.assertEqual(self.c.sent, 2)
        self.write(COMMANDS)
        self.finish()
        self.assertEqual(self.t["state"], "passed")
        args = SimpleNamespace(reviewer="GLM", evidence=CODEBOOK)
        with self.assertRaises(ValueError):
            record(self.db, self.t, "review", args, self.root)
        args.reviewer = "Codex"
        record(self.db, self.t, "review", args, self.root)
        record(self.db, self.t, "accept", args, self.root)
        self.assertEqual(self.db.events()[-1]["kind"], "accepted")
        self.assertNotIn("独立样例", str(self.db.events()))

    def test_no_stale_accept(self):
        self.send()
        self.write(COMMANDS)
        self.finish()
        self.write([])
        with self.assertRaises(ValueError):
            record(
                self.db,
                self.t,
                "review",
                SimpleNamespace(evidence=CODEBOOK, reviewer="Codex"),
                self.root,
            )
        self.assertEqual(self.db.events()[-1]["status"], "STALE")

    def test_same_fail_only_once(self):
        self.send()
        self.write([])
        self.finish()
        self.finish()
        self.assertEqual(self.c.sent, 2)
        self.assertEqual(self.t["state"], "review")

    def test_two_repairs_maximum(self):
        self.send()
        for i in range(3):
            self.write(COMMANDS[:i] + COMMANDS[i + 1 :])
            self.finish()
        self.assertEqual(self.c.sent, 3)
        self.assertEqual(self.t["state"], "review")

    def test_outside_changes(self):
        self.send()
        (self.root / "other.md").write_text("unexpected")
        self.finish()
        self.assertEqual(self.c.sent, 1)
        self.assertEqual(self.t["state"], "review")

    def test_lost_ack_and_duplicate(self):
        self.c.lost = True
        with self.assertRaises(TimeoutError):
            self.send()
        with self.assertRaises(ValueError):
            self.send()
        self.write(COMMANDS)
        self.finish()
        self.assertEqual(self.c.sent, 1)
        self.assertEqual(self.t["state"], "passed")

    def test_stop_wins(self):
        self.send()
        old = self.db.read("test")
        stop(self.db, self.c, self.t)
        self.assertTrue(self.c.interrupted)
        self.c.complete()
        with self.assertRaises(ValueError):
            sync(self.db, self.c, old)
        self.assertEqual(self.db.read("test")["state"], "stopped")
        self.assertEqual(self.c.sent, 1)

    def test_other_parent_wrong_directory_and_inbox(self):
        self.c.info["parentID"] = "other"
        with self.assertRaises(ValueError):
            self.send()
        self.c.info.update(parentID="p", location={"directory": "elsewhere"})
        with self.assertRaises(ValueError):
            self.send()
        self.c.info["location"] = self.c.parent["location"]
        self.c.inbox.append({"type": "user"})
        with self.assertRaises(ValueError):
            self.send()
        self.assertEqual(self.c.sent, 0)

    def test_no_duplicate_or_overlap(self):
        other = dict(self.t, task="other", sid="s2", rev=0)
        with self.assertRaises(ValueError):
            self.db.save(other, "created")
        with self.assertRaises(ValueError):
            self.db.save(dict(other, files=[], task="test"), "created")

    def test_delivery_after_compaction(self):
        self.send()
        self.c.complete()
        original = self.c.get
        def paged(path):
            if path.endswith("/message"):
                return dict(data=self.c.messages[:2] + [{"type": "compaction"}], cursor={"next": "n+/="})
            if path.endswith("?cursor=n%2B%2F%3D"):
                return dict(data=self.c.messages[2:], cursor={"next": "older"})
            if "?cursor=" in path:
                self.fail("读取超出本轮")
            return original(path)
        self.c.get = paged
        sync(self.db, self.c, self.t)
        self.assertEqual(self.t["state"], "delivered")
        self.assertEqual(self.t["reply"], "reply")
        self.assertEqual(self.c.sent, 1)

    def test_repeated_cursor_is_not_a_delivery(self):
        self.send()
        self.c.complete()
        self.c.get = lambda path: dict(data=self.c.messages[:2], cursor={"next": "loop"})
        with self.assertRaisesRegex(ValueError, "游标重复"):
            sync(self.db, self.c, self.t)
        self.assertNotIn(self.t["state"], ("delivered", "accepted"))

    def test_changed_prompt(self):
        self.send()
        self.c.complete()
        self.c.messages.insert(0, dict(type="user", text="change"))
        sync(self.db, self.c, self.t)
        self.assertEqual(self.t["state"], "stopped")
        self.assertTrue(self.c.interrupted)
        self.assertEqual(self.c.sent, 1)

    def test_unconfirmed_repair_is_not_a_new_direction(self):
        self.send()
        self.c.complete()
        old = self.c.messages
        self.write([])
        self.c.lost = True
        sync(self.db, self.c, self.t)
        with self.assertRaises(TimeoutError):
            auto_check(self.db, self.c, self.t, self.root)
        self.c.messages = old
        sync(self.db, self.c, self.t)
        self.assertEqual(self.t["state"], "sending")
        self.t["pending_since"] = 0
        sync(self.db, self.c, self.t)
        self.assertFalse(self.c.interrupted)
        self.assertEqual(self.t["state"], "review")
        self.assertEqual(self.c.sent, 2)

    def test_wrong_actual_model(self):
        self.send()
        self.c.complete()
        # 旧积分 Kimi 通道已在实际会话中运行，核对时按模型不符停用。
        self.c.messages[1]["model"] = dict(providerID="workbuddy-vps", id="kimi-k3.2-flash", variant="max")
        self.c.messages.pop(0)
        with self.assertRaises(ValueError):
            sync(self.db, self.c, self.t)
        self.assertTrue(self.c.interrupted)
        self.assertEqual(self.t["state"], "stopped")

    def test_stop_with_pending_steer(self):
        self.send()
        self.c.inbox.append({"type": "user"})
        with self.assertRaises(ValueError):
            stop(self.db, self.c, self.t)
        self.assertEqual(self.db.read("test")["state"], "stopping")
        self.assertFalse(self.t["auto"])
        self.c.inbox.clear()
        stop(self.db, self.c, self.t)
        self.assertEqual(self.t["state"], "stopped")

    def test_outage_is_not_an_author_failure(self):
        self.send()
        self.c.complete()
        self.c.info["outcome"] = "error"
        sync(self.db, self.c, self.t)
        self.assertEqual(self.db.events()[-1]["kind"], "outage")
        self.assertEqual(self.c.sent, 1)

    def test_idle_is_not_pass(self):
        self.send()
        self.c.complete()
        sync(self.db, self.c, self.t)
        self.assertEqual(self.t["state"], "delivered")
        with self.assertRaises(ValueError):
            record(self.db, self.t, "accept", SimpleNamespace(), self.root)

    def test_human_revision_discards_old_acceptance(self):
        self.send()
        self.write(COMMANDS)
        self.finish()
        transmit(self.db, self.c, self.t, "核对监听超时说明", revise=True)
        self.assertEqual(self.t["state"], "running")
        self.assertEqual(self.t["attempt"], 2)
        self.assertNotIn("checked", self.t)
        self.assertFalse(self.t["auto"])
        self.assertEqual(self.db.events()[-2]["status"], "reassign")
        with self.assertRaises(ValueError):
            transmit(self.db, self.c, self.t, "禁止重复", revise=True)

    def test_unrelated_suite_rejected(self):
        self.assertFalse(match_suite(self.t, "api"))
        self.assertFalse(match_suite(self.t, "hills"))
        self.assertTrue(match_suite(dict(files=["tools/team_hills.py"]), "hills"))

    def test_disable_survives_restart(self):
        self.send()
        record(self.db, self.t, "disable", SimpleNamespace(), self.root)
        next_run = Ledger(self.root / ".local")
        self.addCleanup(next_run.db.close)
        saved = next_run.read("test")
        self.assertFalse(saved["watching"])
        self.assertFalse(saved["auto"])
        self.c.complete()
        sync(next_run, self.c, saved)
        with self.assertRaises(ValueError):
            auto_check(next_run, self.c, saved, self.root)
        self.assertEqual(self.c.sent, 1)

    def test_real_event_shape_repair_then_accept(self):
        self.test_complete_loop()
        with patch("team.Ledger", return_value=self.db):
            report = run(SimpleNamespace(cmd="stats", full=True))
        group = report["overall"]
        self.assertEqual(group["first_pass_rate"]["value"], 0)
        self.assertEqual(group["independent_delivery_rate"]["value"], 1)
        self.assertEqual(group["management_cost"]["auto_repair_events"], 1)
        self.assertEqual(report["totals"]["events_ignored"], 0)


if __name__ == "__main__":
    unittest.main()
