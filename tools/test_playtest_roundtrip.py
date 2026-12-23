"""在临时回环端口跑真 Godot 客户端、接收端和 SQLite。无需也不接受公网地址。"""
import argparse
import io
import json
import os
import sqlite3
import subprocess
import tempfile
import threading
from pathlib import Path
from wsgiref.simple_server import WSGIRequestHandler, make_server

import playtest_service as service


ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
WORK = GAME / "builds" / "verify" / "evening23"


class NoLog(WSGIRequestHandler):
    def log_message(self, *args):
        pass


def exercise(executable: str, folder: Path) -> None:
    db = folder / "local.sqlite3"
    receiver = service.create_app(db)
    sent = []
    paths = []

    def intercept(env, start):
        paths.append((env["PATH_INFO"], env.get("QUERY_STRING", "")))
        body = env["wsgi.input"].read(int(env.get("CONTENT_LENGTH") or 0))
        sent.append(body)
        if len(sent) == 1:
            start("503 Service Unavailable", [("Content-Length", "0")])
            return []
        if len(sent) == 4:
            redirect = "http://127.0.0.1:%s/refused" % server.server_port
            start("307 Temporary Redirect", [("Location", redirect), ("Content-Length", "0")])
            return []
        env["wsgi.input"] = io.BytesIO(body)
        return receiver(env, start)

    server = make_server("127.0.0.1", 0, intercept, handler_class=NoLog)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        env = dict(os.environ, APPDATA=str(folder), XDG_DATA_HOME=str(folder),
                   XDG_CONFIG_HOME=str(folder), XDG_CACHE_HOME=str(folder))
        command = [executable, "--headless", "--audio-driver", "Dummy", "--path", str(GAME),
                   "--log-file", str(folder / "play.log"), "--script",
                   "res://tests/snow_share_roundtrip.gd", "--", "--port", str(server.server_port)]
        result = subprocess.run(command, env=env, cwd=ROOT, timeout=50, encoding="utf-8", errors="replace",
                                capture_output=True, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        logs = result.stdout + result.stderr
        print(logs.strip())
        if result.returncode or "ERROR:" in logs or "0 failures" not in logs:
            raise AssertionError(f"回环联调失败，客户端退出码 {result.returncode}")
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=3)

    assert len(sent) == 6, len(sent)
    assert all(p == ("/v1/playtest", "") for p in paths)
    assert sent[0] == sent[1] and sent[3] == sent[4]
    messages = [json.loads(body) for body in sent]
    assert all(service.validate_payload(body) is not None for body in sent)
    assert [m["seq"] for m in messages] == [1, 1, 2, 3, 3, 1]
    assert all(m["client"] == messages[0]["client"] for m in messages[:-1])
    assert messages[-1]["client"] != messages[0]["client"]
    assert all(not (set(m) & {"id", "name", "grant", "seconds", "file", "photo", "path"}) for m in messages)
    assert not any("灯下玩家88" in json.dumps(m, ensure_ascii=False) for m in messages)
    with sqlite3.connect(db) as conn:
        rows = conn.execute("SELECT seq, minutes, step, choices, plays, tried, bought "
                            "FROM playtest_latest ORDER BY seq DESC").fetchall()
    conn.close()
    assert len(rows) == 2 and rows[0][:3] == (3, 1, 40) and rows[1][:3] == (1, 0, 0)
    assert list(map(json.loads, rows[0][3:])) == [[0, 1, 1, 0, 0, 1], [0, 0, 1, 0], {"9:1": 1}, {"10:1": 1}]
    assert list(map(json.loads, rows[1][3:])) == [[0] * 6, [0, 0, 0, 1], {"10:3": 1}, {}]
    report = service.build_report_text(db)
    assert all(m["client"] not in report for m in messages)
    assert "灯下玩家88" not in report
    print("ROUNDTRIP 6 requests, 2 summaries, 1 retry after 503, 1 refused redirect, 0 unexpected fields")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    args = parser.parse_args()
    WORK.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=WORK, prefix="roundtrip-") as directory:
        exercise(args.godot, Path(directory))


if __name__ == "__main__":
    main()
