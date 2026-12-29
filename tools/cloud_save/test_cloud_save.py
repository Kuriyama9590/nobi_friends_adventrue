from __future__ import annotations

import base64
import concurrent.futures
import hashlib
import http.client
import json
import os
import queue
import re
import socket
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from tools.cloud_save import (  # noqa: E402
    HISTORY_LIMIT,
    MAX_SAVE_BYTES,
    ConflictError,
    PayloadTooLargeError,
    UnauthorizedError,
    ValidationError,
    authenticate_sync_code,
    create_server,
    get_history,
    get_revision,
    get_save,
    init_database,
    issue_sync_code,
    put_save,
    revoke_account_sync_codes,
    revoke_sync_code,
    validate_base_url,
)
from tools.cloud_save.contract import (  # noqa: E402
    MAX_REQUEST_BYTES,
    StorageError,
    canonical_origin,
    decode_payload,
    hash_sync_code,
    parse_authorization,
    validate_base_path,
    validate_revision,
)

CLI_PATH = Path(__file__).resolve().parent / "cli.py"
SYNC_CODE_RE = re.compile(r"[0-9a-f]{64}\Z")
HIDDEN_FLAGS = getattr(subprocess, "CREATE_NO_WINDOW", 0) if os.name == "nt" else 0


def encode_save(raw: bytes) -> tuple[str, str]:
    return (
        base64.b64encode(raw).decode("ascii"),
        hashlib.sha256(raw).hexdigest(),
    )


def save_document(base_revision: int, raw: bytes) -> dict:
    payload, digest = encode_save(raw)
    return {
        "base_revision": base_revision,
        "payload": payload,
        "sha256": digest,
    }


def encode_json(value: object) -> bytes:
    return json.dumps(value, ensure_ascii=True, separators=(",", ":")).encode("utf-8")


def make_request(
    server,
    method: str,
    path: str,
    *,
    body: bytes | None = None,
    headers: dict[str, str] | None = None,
    timeout: float = 15.0,
):
    connection = http.client.HTTPConnection(
        "127.0.0.1", server.server_address[1], timeout=timeout
    )
    try:
        connection.request(method, path, body=body, headers=headers or {})
        response = connection.getresponse()
        raw = response.read()
        return response.status, response.headers, raw
    finally:
        connection.close()


def put_headers(token: str, **extra: str) -> dict[str, str]:
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
    }
    headers.update(extra)
    return headers


def get_json(raw: bytes):
    return json.loads(raw.decode("utf-8"))


class ContractTests(unittest.TestCase):
    def test_revision_is_lossless_across_web_and_godot(self):
        self.assertEqual(validate_revision((1 << 53) - 1), (1 << 53) - 1)
        with self.assertRaises(ValidationError):
            validate_revision(1 << 53)

    def test_base_url_accepts_only_https_or_loopback_http(self):
        accepted = (
            "https://example.org/api/saves",
            "https://example.org",
            "http://127.0.0.1:8787",
            "http://127.0.0.1:8787/api/saves",
        )
        for value in accepted:
            with self.subTest(value=value):
                self.assertEqual(validate_base_url(value), value)

        rejected = (
            "https://example.org/api/saves/",
            "https://example.org/",
            "http://example.org/api/saves",
            "http://localhost:8787",
            "http://[::1]:8787",
            "http://127.0.0.2:8787",
            "ftp://example.org/saves",
            "https://user:pass@example.org/saves",
            "https://example.org/saves?x=1",
            "https://example.org/saves#frag",
            " https://example.org/saves",
            "https://example.org/a//b",
            "https://example.org/../saves",
            "https://example.org?",
            "https://example.org#",
            "",
        )
        for value in rejected:
            with self.subTest(value=value):
                with self.assertRaises(ValidationError):
                    validate_base_url(value)

    def test_origin_and_base_path_validation(self):
        self.assertEqual(
            canonical_origin("https://Example.org:443"), "https://example.org"
        )
        self.assertEqual(
            canonical_origin("http://127.0.0.1:8787"), "http://127.0.0.1:8787"
        )
        for origin in (
            "*",
            "https://*.example.org",
            "https://example.org/",
            "https://example.org/path",
            "null",
            "https://user@example.org",
            "https://example.org?",
            "https://example.org#",
            "https://example.org:",
        ):
            with self.subTest(origin=origin):
                with self.assertRaises(ValidationError):
                    canonical_origin(origin)
        self.assertEqual(validate_base_path(""), "")
        self.assertEqual(validate_base_path("/api/saves"), "/api/saves")
        for path in ("api/saves", "/api/saves/", "/api//saves", "/../saves", "/a?b"):
            with self.subTest(path=path):
                with self.assertRaises(ValidationError):
                    validate_base_path(path)

    def test_authorization_and_payload_validation(self):
        token = "0123456789abcdef" * 4
        self.assertEqual(parse_authorization(f"Bearer {token}"), token)
        self.assertEqual(parse_authorization(f"bearer {token}"), token)
        self.assertIsNone(parse_authorization(f"Basic {token}"))
        self.assertIsNone(parse_authorization(f"Bearer {token.upper()}"))
        self.assertIsNone(parse_authorization(f"Bearer  {token}"))
        self.assertEqual(hash_sync_code(token), hash_sync_code(token))
        self.assertNotIn(token, hash_sync_code(token))

        raw = b"\x00cfg\xff\x10binary"
        wrapped, digest = encode_save(raw)
        decoded, actual_digest = decode_payload(wrapped, digest)
        self.assertEqual(decoded, raw)
        self.assertEqual(actual_digest, digest)
        self.assertEqual(decode_payload("", hashlib.sha256(b"").hexdigest())[0], b"")
        with self.assertRaises(ValidationError):
            decode_payload(wrapped + "\n", digest)
        with self.assertRaises(ValidationError):
            decode_payload("Zh==", hashlib.sha256(b"f").hexdigest())
        with self.assertRaises(ValidationError):
            decode_payload(wrapped, "0" * 64)
        with self.assertRaises(PayloadTooLargeError):
            huge = base64.b64encode(b"x" * (MAX_SAVE_BYTES + 1)).decode("ascii")
            decode_payload(huge, hashlib.sha256(b"x" * (MAX_SAVE_BYTES + 1)).hexdigest())


class StoreTests(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory()
        self.addCleanup(self.tempdir.cleanup)
        self.db = Path(self.tempdir.name) / "saves.sqlite3"
        init_database(self.db)
        self.issued = issue_sync_code(self.db, now=1000)
        self.token = str(self.issued["sync_code"])

    def test_init_is_idempotent_and_uninitialized_db_is_rejected(self):
        init_database(self.db)
        init_database(self.db)
        self.assertRegex(self.token, SYNC_CODE_RE)
        uninitialized = Path(self.tempdir.name) / "plain.sqlite3"
        uninitialized.touch()
        with self.assertRaises(StorageError):
            issue_sync_code(uninitialized)

    def test_issue_stores_only_hash_and_revoke_is_immediate(self):
        second = issue_sync_code(self.db, now=1001)
        third = issue_sync_code(self.db, account_id=self.issued["account_id"], now=1002)
        self.assertNotEqual(second["account_id"], self.issued["account_id"])
        self.assertEqual(third["account_id"], self.issued["account_id"])
        self.assertRegex(str(third["sync_code"]), SYNC_CODE_RE)
        self.assertEqual(authenticate_sync_code(self.db, self.token), self.issued["account_id"])
        self.assertEqual(
            authenticate_sync_code(self.db, third["sync_code"]),
            self.issued["account_id"],
        )

        for path in Path(self.tempdir.name).iterdir():
            if path.is_file():
                self.assertNotIn(self.token.encode("ascii"), path.read_bytes())
                self.assertNotIn(str(third["sync_code"]).encode("ascii"), path.read_bytes())

        self.assertTrue(revoke_sync_code(self.db, self.token, now=2000))
        self.assertFalse(revoke_sync_code(self.db, self.token, now=2001))
        self.assertIsNone(authenticate_sync_code(self.db, self.token))
        self.assertEqual(
            authenticate_sync_code(self.db, third["sync_code"]),
            self.issued["account_id"],
        )
        self.assertEqual(
            revoke_account_sync_codes(self.db, self.issued["account_id"], now=3000),
            1,
        )
        self.assertIsNone(authenticate_sync_code(self.db, third["sync_code"]))

    def test_save_roundtrip_conflict_and_revision_history(self):
        self.assertIsNone(get_save(self.db, self.token, "daily"))
        self.assertEqual(get_history(self.db, self.token, "daily"), [])
        first_raw = bytes(range(256)) + b"\x00cfg-opaque\xff"
        first_payload, first_sha = encode_save(first_raw)
        first = put_save(
            self.db,
            self.token,
            "daily",
            0,
            first_payload,
            first_sha,
            now=1700000000,
        )
        self.assertEqual(
            first,
            {"revision": 1, "updated": 1700000000, "sha256": first_sha},
        )
        current = get_save(self.db, self.token, "daily")
        self.assertEqual(
            current,
            {
                "revision": 1,
                "updated": 1700000000,
                "payload": first_payload,
                "sha256": first_sha,
            },
        )
        self.assertEqual(get_history(self.db, self.token, "daily"), [
            {"revision": 1, "updated": 1700000000, "sha256": first_sha}
        ])
        self.assertEqual(get_revision(self.db, self.token, "daily", 1), current)
        self.assertIsNone(get_revision(self.db, self.token, "daily", 99))

        with self.assertRaises(ConflictError) as caught:
            put_save(self.db, self.token, "daily", 0, first_payload, first_sha)
        self.assertEqual(caught.exception.current_revision, 1)
        with self.assertRaises(ValidationError):
            put_save(self.db, self.token, "daily", 1, first_payload, "0" * 64)
        self.assertEqual(get_save(self.db, self.token, "daily")["revision"], 1)

        second_raw = b"cfg-version-2\x00"
        second_payload, second_sha = encode_save(second_raw)
        second = put_save(
            self.db,
            self.token,
            "daily",
            1,
            second_payload,
            second_sha,
            now=1700000100,
        )
        self.assertEqual(second["revision"], 2)
        self.assertEqual(get_revision(self.db, self.token, "daily", 2)["payload"], second_payload)
        self.assertEqual(
            [item["revision"] for item in get_history(self.db, self.token, "daily")],
            [2, 1],
        )

    def test_exact_2mib_is_allowed_and_over_limit_is_rejected(self):
        raw = b"a" * MAX_SAVE_BYTES
        payload, digest = encode_save(raw)
        saved = put_save(self.db, self.token, "story", 0, payload, digest)
        self.assertEqual(saved["revision"], 1)
        self.assertEqual(get_save(self.db, self.token, "story")["payload"], payload)

        oversized = base64.b64encode(raw + b"b").decode("ascii")
        digest = hashlib.sha256(raw + b"b").hexdigest()
        with self.assertRaises(PayloadTooLargeError):
            put_save(self.db, self.token, "story", 1, oversized, digest)
        self.assertEqual(get_save(self.db, self.token, "story")["revision"], 1)

    def test_retains_latest_twenty_versions_newest_first(self):
        for revision in range(1, HISTORY_LIMIT + 6):
            raw = f"cfg-{revision}".encode("ascii")
            payload, digest = encode_save(raw)
            saved = put_save(
                self.db,
                self.token,
                "daily",
                revision - 1,
                payload,
                digest,
                now=10000 + revision,
            )
            self.assertEqual(saved["revision"], revision)
        history = get_history(self.db, self.token, "daily")
        self.assertEqual(len(history), 20)
        self.assertEqual(
            [item["revision"] for item in history],
            list(range(25, 5, -1)),
        )
        self.assertEqual([item["updated"] for item in history], list(range(10025, 10005, -1)))
        self.assertIsNone(get_revision(self.db, self.token, "daily", 5))
        self.assertIsNotNone(get_revision(self.db, self.token, "daily", 6))
        self.assertEqual(get_save(self.db, self.token, "daily")["revision"], 25)

    def test_accounts_slots_and_disabled_codes_are_isolated(self):
        other_token = str(issue_sync_code(self.db)["sync_code"])
        payload_a, digest_a = encode_save(b"account-a-daily")
        payload_b, digest_b = encode_save(b"account-b-daily")
        payload_story, digest_story = encode_save(b"account-a-story")
        put_save(self.db, self.token, "daily", 0, payload_a, digest_a)
        put_save(self.db, self.token, "story", 0, payload_story, digest_story)
        put_save(self.db, other_token, "daily", 0, payload_b, digest_b)

        self.assertEqual(get_save(self.db, self.token, "daily")["payload"], payload_a)
        self.assertEqual(get_save(self.db, other_token, "daily")["payload"], payload_b)
        self.assertEqual(get_save(self.db, self.token, "story")["payload"], payload_story)
        self.assertIsNone(get_save(self.db, other_token, "story"))
        self.assertEqual(get_history(self.db, other_token, "daily")[0]["sha256"], digest_b)

        revoke_sync_code(self.db, self.token)
        for call in (
            lambda: get_save(self.db, self.token, "daily"),
            lambda: get_history(self.db, self.token, "daily"),
            lambda: get_revision(self.db, self.token, "daily", 1),
            lambda: put_save(self.db, self.token, "daily", 1, payload_a, digest_a),
        ):
            with self.assertRaises(UnauthorizedError):
                call()
        self.assertEqual(get_save(self.db, other_token, "daily")["payload"], payload_b)


class HttpTests(unittest.TestCase):
    def test_only_local_service_can_be_started(self):
        for host in ("", "0.0.0.0", "localhost", "::"):
            with self.assertRaises(ValidationError):
                create_server(self.db, host=host, port=0)

    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory()
        self.addCleanup(self.tempdir.cleanup)
        self.db = Path(self.tempdir.name) / "saves.sqlite3"
        init_database(self.db)
        self.token = str(issue_sync_code(self.db)["sync_code"])
        self.server = create_server(self.db, port=0)
        self.thread = threading.Thread(
            target=self.server.serve_forever,
            kwargs={"poll_interval": 0.02},
            daemon=True,
        )
        self.thread.start()
        self.addCleanup(self._stop_server)

    def _stop_server(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=5)

    def test_auth_errors_and_revocation_do_not_echo_secret(self):
        for headers in (
            {},
            {"Authorization": "Bearer " + "a" * 64},
            {"Authorization": "Bearer " + self.token.upper()},
        ):
            status, response_headers, raw = make_request(
                self.server, "GET", "/v1/daily", headers=headers
            )
            self.assertEqual(status, 401)
            self.assertEqual(response_headers.get("WWW-Authenticate"), "Bearer")
            self.assertNotIn(self.token.encode("ascii"), raw)
            self.assertNotIn(b"a" * 64, raw)

        status, _, raw = make_request(
            self.server,
            "PUT",
            "/v1/daily",
            body=encode_json(save_document(0, b"cfg")),
            headers=put_headers(self.token),
        )
        self.assertEqual(status, 200)
        revoke_sync_code(self.db, self.token)
        for method, path, body in (
            ("GET", "/v1/daily", None),
            ("GET", "/v1/daily/history", None),
            ("GET", "/v1/daily/1", None),
            ("PUT", "/v1/daily", encode_json(save_document(1, b"cfg"))),
        ):
            status, _, raw = make_request(
                self.server,
                method,
                path,
                body=body,
                headers={"Authorization": f"Bearer {self.token}"}
                | ({"Content-Type": "application/json"} if body else {}),
            )
            self.assertEqual(status, 401)
            self.assertNotIn(self.token.encode("ascii"), raw)

    def test_put_get_history_revision_roundtrip_and_headers(self):
        raw_cfg = bytes(range(256)) * 4 + b"\x00\xffcfg"
        document = save_document(0, raw_cfg)
        status, _, raw = make_request(
            self.server,
            "GET",
            "/v1/story/history",
            headers={"Authorization": f"Bearer {self.token}"},
        )
        self.assertEqual(status, 200)
        self.assertEqual(get_json(raw), {"versions": []})
        status, headers, raw = make_request(
            self.server,
            "PUT",
            "/v1/story",
            body=encode_json(document),
            headers=put_headers(self.token),
        )
        self.assertEqual(status, 200)
        result = get_json(raw)
        self.assertEqual(set(result), {"revision", "updated", "sha256"})
        self.assertEqual(result["revision"], 1)
        self.assertEqual(result["sha256"], document["sha256"])
        self.assertIs(type(result["updated"]), int)
        self.assertEqual(headers.get("Cache-Control"), "no-store")
        self.assertEqual(headers.get("X-Content-Type-Options"), "nosniff")
        self.assertTrue(headers.get("Content-Type", "").startswith("application/json"))

        status, _, raw = make_request(
            self.server,
            "GET",
            "/v1/story",
            headers={"Authorization": f"Bearer {self.token}"},
        )
        self.assertEqual(status, 200)
        fetched = get_json(raw)
        self.assertEqual(set(fetched), {"revision", "updated", "payload", "sha256"})
        self.assertEqual(fetched["revision"], 1)
        self.assertEqual(fetched["payload"], document["payload"])
        self.assertEqual(fetched["sha256"], document["sha256"])
        self.assertEqual(base64.b64decode(fetched["payload"], validate=True), raw_cfg)

        status, _, raw = make_request(
            self.server,
            "GET",
            "/v1/story/history",
            headers={"Authorization": f"Bearer {self.token}"},
        )
        self.assertEqual(status, 200)
        history = get_json(raw)
        self.assertEqual(set(history), {"versions"})
        self.assertEqual(history["versions"], [
            {
                "revision": result["revision"],
                "updated": result["updated"],
                "sha256": result["sha256"],
            }
        ])
        self.assertNotIn("payload", history["versions"][0])

        status, _, raw = make_request(
            self.server,
            "GET",
            "/v1/story/1",
            headers={"Authorization": f"Bearer {self.token}"},
        )
        self.assertEqual(status, 200)
        self.assertEqual(get_json(raw), fetched)
        status, _, _ = make_request(
            self.server,
            "GET",
            "/v1/story/99",
            headers={"Authorization": f"Bearer {self.token}"},
        )
        self.assertEqual(status, 404)

    def test_conflicts_input_limits_methods_and_routes(self):
        raw_cfg = b"cfg-v1"
        document = save_document(0, raw_cfg)
        auth = {"Authorization": f"Bearer {self.token}"}

        status, _, raw = make_request(
            self.server,
            "GET",
            "/v1/daily",
            headers=auth,
        )
        self.assertEqual(status, 404)
        status, _, raw = make_request(
            self.server,
            "PUT",
            "/v1/daily",
            body=encode_json(save_document(1, raw_cfg)),
            headers=put_headers(self.token),
        )
        self.assertEqual(status, 409)
        self.assertEqual(get_json(raw)["current_revision"], 0)

        status, _, _ = make_request(
            self.server,
            "PUT",
            "/v1/daily",
            body=encode_json(document),
            headers=put_headers(self.token),
        )
        self.assertEqual(status, 200)
        status, _, raw = make_request(
            self.server,
            "PUT",
            "/v1/daily",
            body=encode_json(save_document(0, b"stale")),
            headers=put_headers(self.token),
        )
        self.assertEqual(status, 409)
        self.assertEqual(get_json(raw)["current_revision"], 1)

        bad_payloads = (
            b"{broken",
            b"[]",
            b'{"base_revision":1,"base_revision":1,"payload":"","sha256":""}',
            encode_json({**save_document(1, raw_cfg), "extra": True}),
            encode_json({**save_document(1, raw_cfg), "base_revision": True}),
            encode_json({"base_revision": 1, "payload": "not-base64", "sha256": "0" * 64}),
            encode_json({**save_document(1, raw_cfg), "sha256": "0" * 64}),
        )
        for body in bad_payloads:
            status, _, raw = make_request(
                self.server,
                "PUT",
                "/v1/daily",
                body=body,
                headers=put_headers(self.token),
            )
            self.assertEqual(status, 400)
            self.assertNotIn(b"not-base64", raw)

        oversized_raw = b"x" * (MAX_SAVE_BYTES + 1)
        status, _, raw = make_request(
            self.server,
            "PUT",
            "/v1/daily",
            body=encode_json(save_document(1, oversized_raw)),
            headers=put_headers(self.token),
        )
        self.assertEqual(status, 413)

        status, _, _ = make_request(
            self.server,
            "PUT",
            "/v1/daily",
            body=encode_json(document),
            headers={
                "Authorization": f"Bearer {self.token}",
                "Content-Type": "text/plain",
            },
        )
        self.assertEqual(status, 415)

        status, response_headers, _ = make_request(
            self.server, "POST", "/v1/daily", body=b"{}", headers=auth
        )
        self.assertEqual(status, 405)
        self.assertIn("GET", response_headers.get("Allow", ""))
        self.assertIn("PUT", response_headers.get("Allow", ""))
        for path in ("/v1/daily/", "/v1/weekly", "/v1/daily?x=1", "/v1/daily/0"):
            status, _, _ = make_request(self.server, "GET", path, headers=auth)
            self.assertEqual(status, 404)

        with socket.create_connection(("127.0.0.1", self.server.server_address[1]), timeout=5) as sock:
            request = (
                "PUT /v1/daily HTTP/1.1\r\n"
                f"Host: 127.0.0.1:{self.server.server_address[1]}\r\n"
                f"Authorization: Bearer {self.token}\r\n"
                "Content-Type: application/json\r\n"
                f"Content-Length: {MAX_REQUEST_BYTES + 1}\r\n"
                "Connection: close\r\n\r\n"
            ).encode("ascii")
            sock.sendall(request)
            response = sock.recv(4096)
        self.assertIn(b" 413 ", response.split(b"\r\n", 1)[0])

        self.assertEqual(get_save(self.db, self.token, "daily")["revision"], 1)

    def test_concurrent_puts_are_atomic(self):
        workers = 12
        barrier = threading.Barrier(workers)

        def submit(index: int):
            raw_cfg = f"concurrent-{index}".encode("ascii")
            body = encode_json(save_document(0, raw_cfg))
            barrier.wait(timeout=10)
            status, _, response_body = make_request(
                self.server,
                "PUT",
                "/v1/daily",
                body=body,
                headers=put_headers(self.token),
                timeout=20,
            )
            return status, response_body, raw_cfg

        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            results = list(pool.map(submit, range(workers)))
        statuses = [item[0] for item in results]
        self.assertEqual(statuses.count(200), 1)
        self.assertEqual(statuses.count(409), workers - 1)
        winners = [item for item in results if item[0] == 200]
        winner = winners[0][2]
        current = get_save(self.db, self.token, "daily")
        self.assertEqual(current["revision"], 1)
        self.assertEqual(base64.b64decode(current["payload"]), winner)
        self.assertEqual(len(get_history(self.db, self.token, "daily")), 1)


class CorsAndBasePathTests(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory()
        self.addCleanup(self.tempdir.cleanup)
        self.db = Path(self.tempdir.name) / "saves.sqlite3"
        init_database(self.db)
        self.token = str(issue_sync_code(self.db)["sync_code"])
        self.server = create_server(
            self.db,
            port=0,
            base_path="/api/saves",
            cors_origins=("https://friends.example",),
            public_origin="https://save.example",
        )
        self.thread = threading.Thread(
            target=self.server.serve_forever,
            kwargs={"poll_interval": 0.02},
            daemon=True,
        )
        self.thread.start()
        self.addCleanup(self._stop_server)

    def _stop_server(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=5)

    def test_exact_whitelist_public_origin_and_default_same_origin(self):
        port = self.server.server_address[1]
        path = "/api/saves/v1/daily"
        auth = {"Authorization": f"Bearer {self.token}"}
        for origin in (
            "https://friends.example",
            "https://save.example",
            f"http://127.0.0.1:{port}",
        ):
            status, headers, _ = make_request(
                self.server, "GET", path, headers=auth | {"Origin": origin}
            )
            self.assertEqual(status, 404)
            self.assertEqual(headers.get("Access-Control-Allow-Origin"), origin)
            self.assertIn("Origin", headers.get("Vary", ""))

        for origin in (
            "https://friends.example.evil",
            "http://friends.example",
            "https://sub.friends.example",
            "https://friends.example:444",
            "null",
        ):
            status, headers, _ = make_request(
                self.server, "GET", path, headers=auth | {"Origin": origin}
            )
            self.assertEqual(status, 403)
            self.assertIsNone(headers.get("Access-Control-Allow-Origin"))

        status, headers, _ = make_request(self.server, "GET", path, headers=auth)
        self.assertEqual(status, 404)
        self.assertIsNone(headers.get("Access-Control-Allow-Origin"))
        status, _, _ = make_request(
            self.server,
            "GET",
            "/v1/daily",
            headers=auth | {"Origin": "https://friends.example"},
        )
        self.assertEqual(status, 404)

    def test_preflight_policy_and_invalid_server_cors_config(self):
        path = "/api/saves/v1/daily"
        base_headers = {
            "Origin": "https://friends.example",
            "Access-Control-Request-Method": "PUT",
            "Access-Control-Request-Headers": "authorization, content-type",
        }
        status, headers, raw = make_request(
            self.server, "OPTIONS", path, headers=base_headers
        )
        self.assertEqual(status, 204)
        self.assertEqual(raw, b"")
        self.assertIsNone(headers.get("Content-Length"))
        self.assertEqual(
            headers.get("Access-Control-Allow-Origin"), "https://friends.example"
        )
        self.assertEqual(headers.get("Access-Control-Allow-Methods"), "GET, PUT, OPTIONS")
        self.assertEqual(
            headers.get("Access-Control-Allow-Headers"), "Authorization, Content-Type"
        )
        self.assertEqual(headers.get("Access-Control-Max-Age"), "600")

        status, headers, _ = make_request(
            self.server,
            "OPTIONS",
            path,
            headers=base_headers | {"Origin": "https://friends.example.evil"},
        )
        self.assertEqual(status, 403)
        self.assertIsNone(headers.get("Access-Control-Allow-Origin"))
        status, _, _ = make_request(
            self.server,
            "OPTIONS",
            path,
            headers=base_headers | {"Access-Control-Request-Headers": "x-secret"},
        )
        self.assertEqual(status, 403)
        status, _, _ = make_request(
            self.server,
            "OPTIONS",
            path,
            headers=base_headers | {"Access-Control-Request-Method": "DELETE"},
        )
        self.assertEqual(status, 403)

        status, headers, _ = make_request(
            self.server,
            "OPTIONS",
            path,
            headers={"Origin": "https://friends.example"},
        )
        self.assertEqual(status, 400)
        self.assertIsNone(headers.get("Access-Control-Allow-Origin"))

        with self.assertRaises(ValidationError):
            create_server(self.db, port=0, cors_origins=("*",))
        with self.assertRaises(ValidationError):
            create_server(self.db, port=0, base_path="/api/saves/")

    def test_default_server_accepts_same_origin_and_rejects_other_origin(self):
        server = create_server(self.db, port=0)
        thread = threading.Thread(
            target=server.serve_forever,
            kwargs={"poll_interval": 0.02},
            daemon=True,
        )
        thread.start()
        try:
            port = server.server_address[1]
            same_origin = f"http://127.0.0.1:{port}"
            status, headers, _ = make_request(
                server,
                "GET",
                "/v1/daily",
                headers={"Origin": same_origin},
            )
            self.assertEqual(status, 401)
            self.assertEqual(headers.get("Access-Control-Allow-Origin"), same_origin)
            status, headers, _ = make_request(
                server,
                "GET",
                "/v1/daily",
                headers={"Origin": "http://127.0.0.1:1"},
            )
            self.assertEqual(status, 403)
            self.assertIsNone(headers.get("Access-Control-Allow-Origin"))
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=5)


class CliTests(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory()
        self.addCleanup(self.tempdir.cleanup)
        self.db = Path(self.tempdir.name) / "saves.sqlite3"
        self.env = os.environ.copy()
        self.env["PYTHONUTF8"] = "1"
        self.env["PYTHONDONTWRITEBYTECODE"] = "1"

    def run_cli(self, *args: str):
        return subprocess.run(
            [sys.executable, "-X", "utf8", str(CLI_PATH), *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            env=self.env,
            timeout=15,
            creationflags=HIDDEN_FLAGS,
            check=False,
        )

    def test_init_issue_and_revoke_commands(self):
        result = self.run_cli("init", "--db", str(self.db), "--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(json.loads(result.stdout)["ok"])

        first = self.run_cli("issue", "--db", str(self.db), "--json")
        second = self.run_cli("issue", "--db", str(self.db), "--json")
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertEqual(second.returncode, 0, second.stderr)
        first_data = json.loads(first.stdout)
        second_data = json.loads(second.stdout)
        self.assertRegex(first_data["sync_code"], SYNC_CODE_RE)
        self.assertNotEqual(first_data["account_id"], second_data["account_id"])

        extra = self.run_cli(
            "issue",
            "--db",
            str(self.db),
            "--account-id",
            str(first_data["account_id"]),
            "--json",
        )
        self.assertEqual(extra.returncode, 0, extra.stderr)
        extra_data = json.loads(extra.stdout)
        self.assertEqual(extra_data["account_id"], first_data["account_id"])
        self.assertEqual(
            authenticate_sync_code(self.db, extra_data["sync_code"]),
            first_data["account_id"],
        )

        revoked = self.run_cli(
            "revoke", "--db", str(self.db), "--code", first_data["sync_code"], "--json"
        )
        self.assertEqual(revoked.returncode, 0, revoked.stderr)
        self.assertEqual(json.loads(revoked.stdout)["disabled"], 1)
        self.assertNotIn(first_data["sync_code"], revoked.stdout)
        self.assertIsNone(authenticate_sync_code(self.db, first_data["sync_code"]))

        revoked_account = self.run_cli(
            "revoke",
            "--db",
            str(self.db),
            "--account-id",
            str(first_data["account_id"]),
            "--json",
        )
        self.assertEqual(revoked_account.returncode, 0, revoked_account.stderr)
        self.assertEqual(json.loads(revoked_account.stdout)["disabled"], 1)
        self.assertIsNone(authenticate_sync_code(self.db, extra_data["sync_code"]))
        self.assertEqual(
            authenticate_sync_code(self.db, second_data["sync_code"]),
            second_data["account_id"],
        )

    def test_serve_cli_starts_hidden_and_serves_loopback(self):
        self.assertEqual(self.run_cli("init", "--db", str(self.db)).returncode, 0)
        issued = self.run_cli("issue", "--db", str(self.db), "--json")
        self.assertEqual(issued.returncode, 0, issued.stderr)
        token = json.loads(issued.stdout)["sync_code"]

        process = subprocess.Popen(
            [
                sys.executable,
                "-X",
                "utf8",
                str(CLI_PATH),
                "serve",
                "--db",
                str(self.db),
                "--host",
                "127.0.0.1",
                "--port",
                "0",
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            env=self.env,
            creationflags=HIDDEN_FLAGS,
        )
        lines: queue.Queue[str | None] = queue.Queue()

        def read_stdout():
            assert process.stdout is not None
            for line in process.stdout:
                lines.put(line.strip())
            lines.put(None)

        reader = threading.Thread(target=read_stdout, daemon=True)
        reader.start()
        try:
            first_line = lines.get(timeout=10)
            self.assertIsNotNone(first_line)
            match = re.search(r"http://127\.0\.0\.1:(\d+)", first_line or "")
            self.assertIsNotNone(match, first_line)
            port = int(match.group(1))
            connection = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
            try:
                connection.request(
                    "PUT",
                    "/v1/daily",
                    body=encode_json(save_document(0, b"cli-served")),
                    headers=put_headers(token),
                )
                response = connection.getresponse()
                put_response = response.read()
                self.assertEqual(response.status, 200, put_response)
                connection.request(
                    "GET",
                    "/v1/daily",
                    headers={"Authorization": f"Bearer {token}"},
                )
                response = connection.getresponse()
                get_response = response.read()
                self.assertEqual(response.status, 200)
                self.assertEqual(
                    base64.b64decode(json.loads(get_response)["payload"]),
                    b"cli-served",
                )
            finally:
                connection.close()
            self.assertNotIn(token, first_line or "")
        finally:
            if process.poll() is None:
                process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
            reader.join(timeout=2)
            self.assertNotIn(token, process.stderr.read() if process.stderr else "")
            if process.stdout:
                process.stdout.close()
            if process.stderr:
                process.stderr.close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
