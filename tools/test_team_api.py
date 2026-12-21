"""离线验证 team_api：本机回环假服务、临时设置目录，不连接真实 OpenChamber。"""
from __future__ import annotations

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import tempfile
import threading
import time
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

import team_api


def json_reply(value, status=200, headers=None):
    payload = json.dumps(value, ensure_ascii=False).encode("utf-8")
    merged = {"Content-Type": "application/json"}
    if headers:
        merged.update(headers)
    return {"status": status, "body": payload, "headers": merged}


class FakeServer(ThreadingHTTPServer):
    daemon_threads = True
    block_on_close = False

    def handle_error(self, request, client_address):
        pass


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"

    def log_message(self, format, *args):
        pass

    def _serve(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length) if length > 0 else b""
        record = {
            "method": self.command,
            "target": self.path,
            "headers": {key.lower(): value for key, value in self.headers.items()},
            "body": raw,
        }
        self.server.requests.append(record)
        try:
            response = self.server.responder(record)
        except Exception as exc:
            response = {"status": 500, "body": f"responder error: {exc}".encode("utf-8")}
        status = response.get("status", 200)
        body = response.get("body", b"")
        if isinstance(body, str):
            body = body.encode("utf-8")
        elif body is None:
            body = b""
        headers = dict(response.get("headers") or {})
        hold = response.get("hold")
        self.send_response(status)
        for name, value in headers.items():
            self.send_header(name, value)
        if "Content-Length" not in headers and hold is None:
            self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        try:
            if body:
                self.wfile.write(body)
                self.wfile.flush()
        except OSError:
            return
        if hold is not None:
            hold.wait(4)

    do_GET = _serve
    do_POST = _serve
    do_PATCH = _serve


class TeamAPITests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.base = Path(self.temp.name)
        self.home = self.base / "home"
        self.root = self.base / "repo"
        self.home.mkdir()
        self.root.mkdir()
        self.settings = self.home / ".config" / "openchamber" / "settings.json"
        self.settings.parent.mkdir(parents=True)
        self.server = FakeServer(("127.0.0.1", 0), Handler)
        self.server.requests = []
        self.server.responder = lambda record: json_reply({"error": "未配置响应"}, 404)
        self.thread = threading.Thread(target=self.server.serve_forever,
                                        kwargs={"poll_interval": 0.01}, daemon=True)
        self.thread.start()
        self.write_settings({"desktopLocalPort": self.server.server_address[1]})
        self.home_patcher = patch.object(team_api, "_home_dir", return_value=self.home)
        self.home_patcher.start()
        self.client = team_api.Client(self.root)

    def tearDown(self):
        self.home_patcher.stop()
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=2)
        self.temp.cleanup()

    def write_settings(self, value=None, *, raw=None):
        if raw is None:
            raw = json.dumps(value, ensure_ascii=False)
        self.settings.write_text(raw, encoding="utf-8")

    def request_parts(self, record):
        parsed = urlsplit(record["target"])
        return parsed.path, parse_qs(parsed.query, keep_blank_values=True)

    def assert_location(self, record):
        path, query = self.request_parts(record)
        self.assertEqual(query.get("location[directory]"), [str(self.root)])
        return path, query

    def test_settings_and_port_parsing(self):
        self.write_settings({"desktopLocalPort": "8123"})
        self.assertEqual(self.client._port(), 8123)
        self.write_settings({"desktopLocalPort": 8123})
        self.assertEqual(self.client._port(), 8123)
        for bad in (
            {"desktopLocalPort": True},
            {"desktopLocalPort": False},
            {"desktopLocalPort": 0},
            {"desktopLocalPort": 65536},
            {"desktopLocalPort": -1},
            {"desktopLocalPort": 80.0},
            {"desktopLocalPort": "0"},
            {"desktopLocalPort": "65536"},
            {"desktopLocalPort": " 80"},
            {"desktopLocalPort": "80 "},
            {"desktopLocalPort": "+80"},
            {"desktopLocalPort": "８０"},
            {"desktopLocalPort": "80a"},
            {"desktopLocalPort": ""},
            {"desktopLocalPort": None},
            {"desktopLocalPort": ["80"]},
            {},
            [],
            "80",
        ):
            with self.subTest(bad=bad):
                self.write_settings(bad)
                with self.assertRaises(team_api.TeamAPIError):
                    self.client._port()
        self.write_settings(raw="{not json")
        with self.assertRaises(team_api.TeamAPIError):
            self.client._port()
        self.settings.unlink()
        with self.assertRaises(team_api.TeamAPIError):
            self.client._port()

    def test_client_root_validation(self):
        for bad in (None, 123, "", "   ", b"repo"):
            with self.subTest(bad=bad):
                with self.assertRaises(team_api.TeamAPIError):
                    team_api.Client(bad)
        client = team_api.Client(str(self.root))
        self.assertEqual(client.root, self.root.resolve())

    def test_api_target_validation_and_location_encoding(self):
        for bad in (
            "", None, 5, "/session", "api", "API", "api/session", "Api/session",
            "session#frag", "session x", "session\tx", "session\nx", "session\\x",
            "session//x", "session/", "/", "./session", "session/../x",
            "session?location[directory]=x", "session?Location%5BDirectory%5D=x",
            "session?x=1&location%5bdirectory%5d=x",
        ):
            with self.subTest(bad=bad):
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.get(bad)
                self.assertEqual(self.server.requests, [])
        target = self.client._api_target("session?limit=50&foo=a%20b")
        base, query = target.split("?", 1)
        self.assertEqual(base, "/api/session")
        self.assertTrue(query.startswith("limit=50&foo=a%20b&location%5Bdirectory%5D="))
        parsed = parse_qs(query)
        self.assertEqual(parsed["limit"], ["50"])
        self.assertEqual(parsed["foo"], ["a b"])
        self.assertEqual(parsed["location[directory]"], [str(self.root)])
        self.assertEqual(
            parse_qs(self.client._api_target("session").split("?", 1)[1]),
            {"location[directory]": [str(self.root)]},
        )

    def test_escaped_directory_in_query(self):
        special = self.base / "仓库 目录"
        special.mkdir()
        client = team_api.Client(special)
        self.server.responder = lambda record: json_reply({"data": {"ok": True}})
        self.assertEqual(client.get("session?limit=1"), {"data": {"ok": True}})
        path, query = self.request_parts(self.server.requests[0])
        self.assertEqual(path, "/api/session")
        self.assertEqual(query["limit"], ["1"])
        self.assertEqual(query["location[directory]"], [str(special.resolve())])

    def test_get_post_patch_raw_json_and_headers(self):
        def responder(record):
            if record["method"] == "GET":
                return json_reply({"data": {"id": "s1"}, "raw": "原样"})
            if not record["body"]:
                return json_reply({"data": {"interrupted": True}})
            return json_reply({"data": {"echo": json.loads(record["body"].decode("utf-8"))}})

        self.server.responder = responder
        self.assertEqual(self.client.get("session?limit=50"),
                         {"data": {"id": "s1"}, "raw": "原样"})
        record = self.server.requests[-1]
        path, query = self.assert_location(record)
        self.assertEqual(path, "/api/session")
        self.assertEqual(query["limit"], ["50"])
        self.assertEqual(record["headers"].get("accept"), "application/json")
        body = {"标题": "任务", "nested": [1, True, None]}
        result = self.client.post("session", body)
        self.assertEqual(result, {"data": {"echo": body}})
        record = self.server.requests[-1]
        self.assertEqual(record["method"], "POST")
        self.assert_location(record)
        self.assertEqual(record["headers"].get("content-type"), "application/json")
        self.assertEqual(json.loads(record["body"].decode("utf-8")), body)
        result = self.client.patch("session/s1", {"metadata": {"a": 1}})
        self.assertEqual(result, {"data": {"echo": {"metadata": {"a": 1}}}})
        record = self.server.requests[-1]
        self.assertEqual(record["method"], "PATCH")
        self.assert_location(record)
        self.assertEqual(json.loads(record["body"].decode("utf-8")), {"metadata": {"a": 1}})
        self.assertEqual(self.client.post("session/s1/interrupt"),
                         {"data": {"interrupted": True}})
        record = self.server.requests[-1]
        self.assertEqual(record["body"], b"")
        self.assertNotIn("content-type", record["headers"])

    def test_health_has_no_location_and_empty_response_is_none(self):
        self.server.responder = lambda record: (
            json_reply({"isOpenCodeReady": True})
            if record["target"] == "/health" else {"status": 204, "body": b""}
        )
        self.assertEqual(self.client.health(), {"isOpenCodeReady": True})
        record = self.server.requests[-1]
        self.assertEqual(record["method"], "GET")
        self.assertEqual(record["target"], "/health")
        self.assertNotIn("location", record["target"])
        self.assertIsNone(self.client.get("session/s1"))

    def test_http_errors_redirects_and_bad_json(self):
        for status in (302, 307):
            self.server.requests.clear()
            self.server.responder = lambda record, status=status: {
                "status": status, "headers": {"Location": "/api/else"}, "body": b"",
            }
            with self.subTest(status=status):
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.get("session")
                self.assertEqual(len(self.server.requests), 1)
        self.server.responder = lambda record: {
            "status": 400, "body": b"bad request\r\ndetail",
        }
        with self.assertRaises(team_api.TeamAPIError) as ctx:
            self.client.get("session")
        self.assertIn("HTTP 400", str(ctx.exception))
        self.assertIn("bad request detail", str(ctx.exception))
        self.server.responder = lambda record: {"status": 500, "body": b""}
        with self.assertRaises(team_api.TeamAPIError) as ctx:
            self.client.post("session", {"a": 1})
        self.assertIn("HTTP 500", str(ctx.exception))
        for body in (b"not json", b"\xff\xfe"):
            with self.subTest(body=body):
                self.server.responder = lambda record, body=body: {
                    "status": 200, "body": body,
                }
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.get("session")
        self.server.responder = lambda record: {"status": 204, "body": b""}
        self.assertIsNone(self.client.patch("session/s1", {"metadata": {}}))

    def test_get_session_and_sid_validation(self):
        payload = {"data": {"id": "s1", "location": {"directory": str(self.root)}}}
        self.server.responder = lambda record: json_reply(payload)
        self.assertEqual(self.client.get_session("s1"), payload["data"])
        self.client.get_session("sid:甲")
        record = self.server.requests[-1]
        path, _ = self.request_parts(record)
        self.assertEqual(path, "/api/session/sid%3A%E7%94%B2")
        self.assert_location(record)
        for bad in ("", ".", "..", "a/b", "a\\b", "a?b", "a#b", "a b", "a\nb", "\x00", None, 1):
            with self.subTest(bad=bad):
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.get_session(bad)
                self.assertEqual(self.server.requests, [])
        for bad_payload in ({"data": []}, {"foo": 1}, [], None):
            with self.subTest(bad_payload=bad_payload):
                self.server.responder = lambda record, p=bad_payload: json_reply(p)
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.get_session("s1")

    def session_data(self, sid, directory=None, agent="plan", model=None, parent_id=None):
        data = {
            "id": sid,
            "location": {"directory": str(self.root) if directory is None else directory},
            "agent": agent,
            "model": {
                "id": "glm-5.3-flash",
                "providerID": "zhipuai-coding-plan",
                "variant": "high",
            } if model is None else model,
        }
        if parent_id is not None:
            data["parentID"] = parent_id
        return data

    def install_create(self, sid, readback, create_raw=None):
        def responder(record):
            path, _ = self.request_parts(record)
            if record["method"] == "POST" and path == "/api/session":
                return json_reply({"data": {"id": sid}} if create_raw is None else create_raw)
            if record["method"] == "GET" and path == "/api/session/" + team_api.quote(sid, safe=""):
                return json_reply({"data": readback})
            return json_reply({"unexpected": True}, 404)

        self.server.responder = responder

    def test_create_success_and_readback_body(self):
        model = {"id": "glm-5.3-flash", "providerID": "zhipuai-coding-plan",
                 "variant": "high", "extra": "忽略"}
        sid = "new:1"
        self.install_create(sid, self.session_data(sid, parent_id="parent-1"))
        result = self.client.create("新任务", "plan", model, parent="parent-1")
        self.assertEqual(result, sid)
        self.assertEqual([r["method"] for r in self.server.requests], ["POST", "GET"])
        post, get = self.server.requests
        self.assertEqual(self.request_parts(post)[0], "/api/session")
        self.assert_location(post)
        self.assert_location(get)
        self.assertEqual(json.loads(post["body"].decode("utf-8")), {
            "title": "新任务",
            "agent": "plan",
            "model": {"id": "glm-5.3-flash", "providerID": "zhipuai-coding-plan",
                      "variant": "high"},
            "location": {"directory": str(self.root.resolve())},
            "parentID": "parent-1",
        })
        self.server.requests.clear()
        self.install_create(
            "direct-1",
            self.session_data("direct-1", agent="build"),
            create_raw={"id": "direct-1"},
        )
        self.assertEqual(self.client.create("无父", "build", model), "direct-1")
        post = self.server.requests[0]
        self.assertNotIn("parentID", json.loads(post["body"].decode("utf-8")))

    def test_create_rejects_mismatched_readback(self):
        model = {"id": "glm-5.3-flash", "providerID": "zhipuai-coding-plan", "variant": "high"}
        good = self.session_data("new-1", parent_id="parent-1")
        other = str(self.base / "other")
        cases = [
            ("目录", lambda d: d.update(location={"directory": other})),
            ("目录", lambda d: d.update(location={"directory": "relative"})),
            ("目录", lambda d: d.pop("location")),
            ("模式", lambda d: d.update(agent="build")),
            ("模型", lambda d: d["model"].update(id="other")),
            ("模型", lambda d: d["model"].update(providerID="other")),
            ("模型", lambda d: d["model"].update(variant="max")),
            ("模型", lambda d: d["model"].pop("variant")),
            ("父会话", lambda d: d.pop("parentID")),
        ]
        for label, change in cases:
            with self.subTest(label=label, change=change):
                data = json.loads(json.dumps(good))
                change(data)
                self.install_create("new-1", data)
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError) as ctx:
                    self.client.create("任务", "plan", model, parent="parent-1")
                self.assertIn(label, str(ctx.exception))
                self.assertEqual([r["method"] for r in self.server.requests], ["POST", "GET"])
        no_parent = self.session_data("new-2", parent_id="surprise")
        self.install_create("new-2", no_parent)
        with self.assertRaises(team_api.TeamAPIError) as ctx:
            self.client.create("任务", "plan", model)
        self.assertIn("父会话", str(ctx.exception))

    def test_create_malformed_responses_and_arguments(self):
        model = {"id": "glm-5.3-flash", "providerID": "zhipuai-coding-plan", "variant": "high"}
        for raw in ([], {}, {"data": []}, {"data": {}}, {"data": {"id": ""}},
                    {"data": {"id": "a/b"}}, {"data": {"id": " "}}, 123):
            with self.subTest(raw=raw):
                self.install_create("new-1", self.session_data("new-1"), create_raw=raw)
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.create("任务", "plan", model)
                self.assertEqual([r["method"] for r in self.server.requests], ["POST"])
        for title, agent, bad_model, parent in (
            ("", "plan", model, None),
            ("  ", "plan", model, None),
            ("任务", "", model, None),
            ("任务", "plan", None, None),
            ("任务", "plan", {}, None),
            ("任务", "plan", {"id": "m", "providerID": "p"}, None),
            ("任务", "plan", {"id": "", "providerID": "p", "variant": "high"}, None),
            ("任务", "plan", model, ""),
            ("任务", "plan", model, "a/b"),
            ("任务", "plan", model, " "),
        ):
            with self.subTest(title=title, agent=agent, bad_model=bad_model, parent=parent):
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.create(title, agent, bad_model, parent)
                self.assertEqual(self.server.requests, [])

    def test_set_state_preserves_metadata_and_patches_full_object(self):
        metadata = {
            "keep": {"nested": [1, 2]},
            "openchamber": {
                "theme": "dark",
                "work": {"state": "open", "note": "保留", "items": [{"a": 1}]},
            },
        }
        patched_bodies = []

        def responder(record):
            path, _ = self.request_parts(record)
            if path != "/api/session/s1":
                return json_reply({"unexpected": True}, 404)
            if record["method"] == "GET":
                return json_reply({"data": {"id": "s1", "metadata": metadata}})
            body = json.loads(record["body"].decode("utf-8"))
            patched_bodies.append(body)
            return json_reply({"data": {"metadata": body["metadata"]}, "ok": True})

        self.server.responder = responder
        result = self.client.set_state("s1", "done")
        expected = {
            "keep": {"nested": [1, 2]},
            "openchamber": {
                "theme": "dark",
                "work": {"state": "done", "note": "保留", "items": [{"a": 1}]},
            },
        }
        self.assertEqual(patched_bodies, [{"metadata": expected}])
        self.assertEqual(result, {"data": {"metadata": expected}, "ok": True})
        self.assertEqual([r["method"] for r in self.server.requests], ["GET", "PATCH"])
        for record in self.server.requests:
            self.assert_location(record)
        self.assertEqual(metadata["openchamber"]["work"]["state"], "open")

    def test_set_state_default_metadata_and_validation(self):
        for original, expected in (
            (None, {"openchamber": {"work": {"state": "open"}}}),
            ({}, {"openchamber": {"work": {"state": "open"}}}),
            ({"a": 1}, {"a": 1, "openchamber": {"work": {"state": "open"}}}),
        ):
            with self.subTest(original=original):
                bodies = []

                def responder(record, original=original):
                    path, _ = self.request_parts(record)
                    if record["method"] == "GET":
                        data = {"id": "s1"}
                        if original is not None:
                            data["metadata"] = original
                        else:
                            data["metadata"] = None
                        return json_reply({"data": data})
                    body = json.loads(record["body"].decode("utf-8"))
                    bodies.append(body)
                    return json_reply({"data": body})

                self.server.responder = responder
                self.server.requests.clear()
                self.client.set_state("s1", "open")
                self.assertEqual(bodies, [{"metadata": expected}])
                self.assertEqual([r["method"] for r in self.server.requests], ["GET", "PATCH"])
        for metadata in ([], "bad", 5, {"openchamber": []}, {"openchamber": {"work": "open"}}):
            with self.subTest(metadata=metadata):
                self.server.responder = lambda record, metadata=metadata: json_reply(
                    {"data": {"id": "s1", "metadata": metadata}})
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.set_state("s1", "done")
                self.assertEqual([r["method"] for r in self.server.requests], ["GET"])
        for sid, state in (("", "done"), ("a/b", "done"), ("s1", ""), ("s1", "  "), ("s1", None)):
            with self.subTest(sid=sid, state=state):
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.set_state(sid, state)
                self.assertEqual(self.server.requests, [])

    def install_send(self, session, prompt_reply=None):
        def responder(record):
            path, _ = self.request_parts(record)
            if record["method"] == "GET" and path == "/api/session/send-1":
                return json_reply({"data": session})
            if record["method"] == "POST" and path == "/api/session/send-1/prompt":
                return json_reply({"data": {"accepted": True}} if prompt_reply is None else prompt_reply)
            return json_reply({"unexpected": True}, 404)

        self.server.responder = responder

    def test_send_checks_directory_and_agent_then_posts_exact_body(self):
        session = self.session_data(
            "send-1", agent="build",
            model={"id": "glm-5.3-flash", "providerID": "zhipuai-coding-plan", "variant": "high"})
        self.install_send(session)
        model = {"id": "deepseek-v4.1-flash", "providerID": "workbuddy", "variant": "max",
                 "extra": "忽略"}
        text = "  第一行\n第二行  "
        self.assertIsNone(self.client.send("send-1", text, "build", model))
        self.assertEqual([r["method"] for r in self.server.requests], ["GET", "POST"])
        get, post = self.server.requests
        self.assert_location(get)
        path, _ = self.assert_location(post)
        self.assertEqual(path, "/api/session/send-1/prompt")
        self.assertEqual(post["headers"].get("content-type"), "application/json")
        self.assertEqual(json.loads(post["body"].decode("utf-8")), {
            "agent": "build",
            "model": {"id": "deepseek-v4.1-flash", "providerID": "workbuddy", "variant": "max"},
            "text": text,
        })

    def test_send_refuses_wrong_directory_agent_and_bad_arguments(self):
        model = {"id": "glm-5.3-flash", "providerID": "zhipuai-coding-plan", "variant": "high"}
        other = self.base / "外目录"
        for directory in (str(other), "relative", ""):
            with self.subTest(directory=directory):
                session = self.session_data("send-1", directory=directory, agent="build")
                self.install_send(session)
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.send("send-1", "正文", "build", model)
                self.assertEqual([r["method"] for r in self.server.requests], ["GET"])
        no_location = self.session_data("send-1", agent="build")
        no_location.pop("location")
        for session in (no_location, self.session_data("send-1", agent="plan")):
            with self.subTest(session=session):
                self.install_send(session)
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.send("send-1", "正文", "build", model)
                self.assertEqual([r["method"] for r in self.server.requests], ["GET"])
        for sid, text, agent, wanted in (
            ("", "正文", "build", model),
            ("a/b", "正文", "build", model),
            ("send-1", "", "build", model),
            ("send-1", "   ", "build", model),
            ("send-1", "正文", "", model),
            ("send-1", "正文", "build", {}),
            ("send-1", "正文", "build", {"id": "m", "providerID": "p"}),
        ):
            with self.subTest(sid=sid, text=text, agent=agent, wanted=wanted):
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.send(sid, text, agent, wanted)
                self.assertEqual(self.server.requests, [])

    def test_interrupt_posts_without_body(self):
        self.server.responder = lambda record: json_reply({"data": {"stopped": True}})
        self.assertEqual(self.client.interrupt("sid:1"), {"data": {"stopped": True}})
        record = self.server.requests[-1]
        path, _ = self.assert_location(record)
        self.assertEqual(record["method"], "POST")
        self.assertEqual(path, "/api/session/sid%3A1/interrupt")
        self.assertEqual(record["body"], b"")
        self.assertNotIn("content-type", record["headers"])
        for bad in ("", ".", "..", "a/b", "a?b", "a b", "\x00", None):
            with self.subTest(bad=bad):
                self.server.requests.clear()
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.interrupt(bad)
                self.assertEqual(self.server.requests, [])
        self.server.responder = lambda record: {"status": 500, "body": b"boom"}
        with self.assertRaises(team_api.TeamAPIError):
            self.client.interrupt("s1")

    def test_events_stream_parsing_and_request_shape(self):
        payload = (
            b": keepalive\r\n"
            b"event: ignored\r\n"
            b"id: 7\r\n"
            b"retry: 100\r\n"
            b'data: {"n": 1}\r\n'
            b"\r\n"
            b'data: {"multi":\r\n'
            b"data:  true}\r\n"
            b"\r\n"
            b"data: plain text\r\n"
            b"\r\n"
            b"data: 42\r\n"
            b"\r\n"
            b"data:\r\n"
            b"\r\n"
            b"event: only\r\n"
            b"\r\n"
            b'data: {"end": true}\r\n'
        )
        self.server.responder = lambda record: {
            "status": 200, "headers": {"Content-Type": "text/event-stream"}, "body": payload,
        }
        self.assertEqual(
            list(self.client.events(1)),
            [{"n": 1}, {"multi": True}, "plain text", 42, "", {"end": True}],
        )
        record = self.server.requests[-1]
        path, _ = self.assert_location(record)
        self.assertEqual(record["method"], "GET")
        self.assertEqual(path, "/api/event")
        self.assertEqual(record["headers"].get("accept"), "text/event-stream")
        self.assertNotIn("content-type", record["headers"])

    def test_events_parameter_validation_is_eager(self):
        for bad in (True, False, -1, -0.01, float("nan"), float("inf"), float("-inf"),
                    "1", None, [1], 10 ** 1000):
            with self.subTest(bad=bad):
                with self.assertRaises(team_api.TeamAPIError):
                    self.client.events(bad)
        self.assertEqual(self.server.requests, [])
        self.settings.unlink()
        self.assertEqual(list(self.client.events(0)), [])
        self.assertEqual(list(self.client.events(0.0)), [])
        self.assertEqual(self.server.requests, [])

    def test_events_empty_stream_and_http_errors(self):
        self.server.responder = lambda record: {
            "status": 200, "headers": {"Content-Type": "text/event-stream"}, "body": b"",
        }
        self.assertEqual(list(self.client.events(1)), [])
        for status in (302, 307):
            self.server.responder = lambda record, status=status: {
                "status": status, "headers": {"Location": "/api/other"}, "body": b"",
            }
            with self.subTest(status=status):
                with self.assertRaises(team_api.TeamAPIError):
                    list(self.client.events(1))
        self.server.responder = lambda record: {"status": 500, "body": b"stream bad"}
        with self.assertRaises(team_api.TeamAPIError) as ctx:
            list(self.client.events(1))
        self.assertIn("HTTP 500", str(ctx.exception))
        self.assertIn("stream bad", str(ctx.exception))

    def test_events_stops_at_deadline(self):
        hold = threading.Event()
        self.server.responder = lambda record: {
            "status": 200,
            "headers": {"Content-Type": "text/event-stream"},
            "body": b'data: {"first": 1}\n\ndata: {"tail": 2}\n',
            "hold": hold,
        }
        try:
            start = time.monotonic()
            got = list(self.client.events(0.25))
            elapsed = time.monotonic() - start
        finally:
            hold.set()
        self.assertEqual(got, [{"first": 1}, {"tail": 2}])
        self.assertGreaterEqual(elapsed, 0.1)
        self.assertLess(elapsed, 1.5)


if __name__ == "__main__":
    unittest.main()
