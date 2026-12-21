import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from team import COMMANDS, auto_check, match_suite, record, run
from team_flow import (
    CODEBOOK,
    Ledger,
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
        self.c.messages[1]["model"] = route("ds", "max")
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
