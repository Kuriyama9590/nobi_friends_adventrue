# -*- coding: utf-8 -*-
"""雪灯街坊可选试玩统计的本地接收服务（纯标准库 SQLite + WSGI）。

只做本机回环接收与离线汇总，不部署、不联网、不保存 IP/请求头/明文玩家资料。
数据只按 128 位随机 client 编号保留最新一份，滚动保留 30 天。

命令行：
    python -X utf8 tools/playtest_service.py serve --db PATH --port 0
        只在 127.0.0.1 监听；打印实际端口并 flush；关闭访问日志。
    python -X utf8 tools/playtest_service.py report --db PATH
        输出简体中文聚合统计，不输出 client / 玩家级明细。

接口：POST /v1/playtest，Content-Type: application/json，UTF-8 体不超过 16384 字节。
成功（含重复或过期 seq）回复 204 无正文；其余非法请求一律 4xx 安静拒绝。

留存清理：create_app 初始化时清一次过期记录并暴露 app.purge_expired()；
回环 serve 由 _QuietServer.service_actions 按 monotonic 每 5 分钟清理一次，
不启动后台线程；report 仍以只读连接按 expires_at 过滤。
"""
from __future__ import annotations

import argparse
import json
import math
import re
import secrets
import socketserver
import sqlite3
import sys
import time
from pathlib import Path
from wsgiref.simple_server import WSGIRequestHandler, WSGIServer, make_server

MAX_BODY_BYTES = 16384
MAX_SEQ = 2147483647
MAX_VALUE = 999999
MAX_STEP = 41
MAX_STEP_ITEMS = 412
MAX_ROLE = 4
MAX_DICT_ROWS = 256
DEFAULT_RETENTION_SECONDS = 30 * 24 * 60 * 60
PURGE_INTERVAL_SECONDS = 5 * 60.0

PATH = "/v1/playtest"
BUILD = "winter1"
FIELDS = frozenset({
    "schema", "build", "consent", "client", "seq", "minutes", "step",
    "opens", "choices", "plays", "tried", "bought",
})

_CLIENT_RE = re.compile(r"[0-9a-f]{32}\Z")
_ITEM_RE = re.compile(r"(0|[1-9][0-9]{0,2}):[0-4]\Z")
_INT_RE = re.compile(r"[0-9]+\Z")

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS playtest_latest (
    client TEXT PRIMARY KEY,
    seq INTEGER NOT NULL,
    minutes INTEGER NOT NULL,
    step INTEGER NOT NULL,
    opens INTEGER NOT NULL,
    choices TEXT NOT NULL,
    plays TEXT NOT NULL,
    tried TEXT NOT NULL,
    bought TEXT NOT NULL,
    updated_at REAL NOT NULL,
    expires_at REAL NOT NULL
)
"""
INDEX_SQL = (
    "CREATE INDEX IF NOT EXISTS idx_playtest_latest_expires "
    "ON playtest_latest(expires_at)"
)

_CHOICE_LABELS = (
    ("换圣诞装", "收圣诞装"),
    ("蓝线", "红线"),
    ("矮柜", "树旁"),
)
_PLAY_LABELS = ("抓娃娃", "气垫球", "双鼓舞台", "厨房木勺")


class _DuplicateKey(ValueError):
    pass


def _reject_constant(value: str):
    raise ValueError("non-finite number")


def _no_duplicate_keys(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise _DuplicateKey(key)
        obj[key] = value
    return obj


def _is_int_range(value, low: int, high: int) -> bool:
    return type(value) is int and low <= value <= high


def _valid_wardrobe_rows(value) -> bool:
    if type(value) is not dict or len(value) > MAX_DICT_ROWS:
        return False
    for key, count in value.items():
        if type(key) is not str or _ITEM_RE.match(key) is None:
            return False
        item, role = key.split(":")
        if int(item) > MAX_STEP_ITEMS or int(role) > MAX_ROLE:
            return False
        if not _is_int_range(count, 0, MAX_VALUE):
            return False
    return True


def validate_payload(raw: bytes):
    """严格解码并校验请求体；合法返回 dict，否则返回 None。"""
    try:
        text = raw.decode("utf-8", "strict")
        data = json.loads(
            text,
            object_pairs_hook=_no_duplicate_keys,
            parse_constant=_reject_constant,
        )
    except (UnicodeDecodeError, ValueError, TypeError, RecursionError):
        return None
    if type(data) is not dict or frozenset(data.keys()) != FIELDS:
        return None
    if not _is_int_range(data["schema"], 1, 1):
        return None
    if type(data["build"]) is not str or data["build"] != BUILD:
        return None
    if data["consent"] is not True:
        return None
    client = data["client"]
    if type(client) is not str or _CLIENT_RE.match(client) is None:
        return None
    if not _is_int_range(data["seq"], 1, MAX_SEQ):
        return None
    if not _is_int_range(data["step"], 0, MAX_STEP):
        return None
    for field in ("minutes", "opens"):
        if not _is_int_range(data[field], 0, MAX_VALUE):
            return None
    choices = data["choices"]
    if type(choices) is not list or len(choices) != 6:
        return None
    if not all(_is_int_range(v, 0, MAX_VALUE) for v in choices):
        return None
    plays = data["plays"]
    if type(plays) is not list or len(plays) != 4:
        return None
    if not all(_is_int_range(v, 0, MAX_VALUE) for v in plays):
        return None
    if not _valid_wardrobe_rows(data["tried"]):
        return None
    if not _valid_wardrobe_rows(data["bought"]):
        return None
    return data


def _connect(db_target: str, uri: bool = False) -> sqlite3.Connection:
    conn = sqlite3.connect(db_target, timeout=30.0, isolation_level=None, uri=uri)
    conn.execute("PRAGMA busy_timeout = 30000")
    return conn


def os_fspath(path) -> str:
    if isinstance(path, bytes):
        return path.decode("utf-8", "surrogateescape")
    return str(path)


def _init_db(db_target: str, uri: bool = False) -> None:
    if not uri and db_target != ":memory:":
        path = Path(db_target)
        if path.parent and str(path.parent) not in ("", "."):
            path.parent.mkdir(parents=True, exist_ok=True)
    conn = _connect(db_target, uri)
    try:
        conn.execute("BEGIN IMMEDIATE")
        conn.execute(SCHEMA_SQL)
        conn.execute(INDEX_SQL)
        conn.execute("COMMIT")
    except Exception:
        try:
            conn.execute("ROLLBACK")
        except sqlite3.Error:
            pass
        raise
    finally:
        conn.close()


def _is_busy_error(exc: sqlite3.OperationalError) -> bool:
    message = str(exc).lower()
    return "locked" in message or "busy" in message


def _store_payload(db_target: str, data: dict, now: float,
                   retention_seconds: float, uri: bool = False) -> None:
    """事务内只保留每个 client 最新一份；旧/重复 seq 不改写也不延长保留期。"""
    choices_json = json.dumps(data["choices"], separators=(",", ":"))
    plays_json = json.dumps(data["plays"], separators=(",", ":"))
    tried_json = json.dumps(data["tried"], separators=(",", ":"), sort_keys=True)
    bought_json = json.dumps(data["bought"], separators=(",", ":"), sort_keys=True)
    expires_at = now + retention_seconds

    last_error = None
    for attempt in range(12):
        conn = _connect(db_target, uri)
        try:
            conn.execute("BEGIN IMMEDIATE")
            conn.execute(
                "DELETE FROM playtest_latest WHERE expires_at <= ?", (now,)
            )
            row = conn.execute(
                "SELECT seq FROM playtest_latest WHERE client = ?",
                (data["client"],),
            ).fetchone()
            if row is not None and data["seq"] <= row[0]:
                conn.execute("COMMIT")
                return
            values = (
                data["seq"], data["minutes"], data["step"], data["opens"],
                choices_json, plays_json, tried_json, bought_json,
                now, expires_at,
            )
            if row is None:
                conn.execute(
                    "INSERT INTO playtest_latest "
                    "(client, seq, minutes, step, opens, choices, plays, tried, "
                    "bought, updated_at, expires_at) "
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    (data["client"],) + values,
                )
            else:
                conn.execute(
                    "UPDATE playtest_latest SET seq = ?, minutes = ?, step = ?, "
                    "opens = ?, choices = ?, plays = ?, tried = ?, bought = ?, "
                    "updated_at = ?, expires_at = ? WHERE client = ?",
                    values + (data["client"],),
                )
            conn.execute("COMMIT")
            return
        except sqlite3.OperationalError as exc:
            last_error = exc
            try:
                conn.execute("ROLLBACK")
            except sqlite3.Error:
                pass
            if not _is_busy_error(exc) or attempt == 11:
                raise
            time.sleep(0.01 * (attempt + 1))
        except Exception:
            try:
                conn.execute("ROLLBACK")
            except sqlite3.Error:
                pass
            raise
        finally:
            conn.close()
    if last_error is not None:
        raise last_error


def _delete_expired(db_target: str, now: float, uri: bool = False) -> int:
    """事务内删除 expires_at <= now 的记录并返回删除行数；忙时短暂重试。"""
    last_error = None
    for attempt in range(12):
        conn = _connect(db_target, uri)
        try:
            conn.execute("BEGIN IMMEDIATE")
            cursor = conn.execute(
                "DELETE FROM playtest_latest WHERE expires_at <= ?", (now,)
            )
            deleted = cursor.rowcount
            conn.execute("COMMIT")
            return int(deleted) if type(deleted) is int and deleted > 0 else 0
        except sqlite3.OperationalError as exc:
            last_error = exc
            try:
                conn.execute("ROLLBACK")
            except sqlite3.Error:
                pass
            if not _is_busy_error(exc) or attempt == 11:
                raise
            time.sleep(0.01 * (attempt + 1))
        except Exception:
            try:
                conn.execute("ROLLBACK")
            except sqlite3.Error:
                pass
            raise
        finally:
            conn.close()
    if last_error is not None:
        raise last_error
    return 0


def _respond(start_response, status: str, extra_headers=None):
    headers = list(extra_headers or [])
    start_response(status, headers)
    return []


def create_app(db_path, *, retention_seconds: float = DEFAULT_RETENTION_SECONDS,
               clock=None):
    """返回处理 POST /v1/playtest 的 WSGI callable，并带 purge_expired() 方法。

    retention_seconds / clock 仅供本地验证滚动保留使用，正常服务用默认 30 天与系统时钟。
    初始化时立即清理一次已过期记录。
    """
    db_path_str = os_fspath(db_path)
    retention = float(retention_seconds)
    if not math.isfinite(retention) or retention <= 0:
        raise ValueError("retention_seconds must be finite and positive")
    db_target = db_path_str
    db_uri = False
    anchor = None
    if db_path_str == ":memory:":
        # 共享缓存内存库：必须保留一条锚连接，否则每条请求会各自新建空库。
        db_target = "file:playtest_mem_%s?mode=memory&cache=shared" % secrets.token_hex(12)
        db_uri = True
        anchor = sqlite3.connect(
            db_target, uri=True, timeout=30.0, isolation_level=None,
            check_same_thread=False,
        )
    _init_db(db_target, db_uri)

    def now() -> float:
        return float(clock()) if clock is not None else time.time()

    def purge_expired() -> int:
        return _delete_expired(db_target, now(), db_uri)

    # 初始化时执行一次，确保无人发请求也会清掉已过期记录。
    purge_expired()

    def app(environ, start_response):
        _keep_anchor = anchor  # noqa: F841 - 闭包保活内存库锚连接
        try:
            method = environ.get("REQUEST_METHOD")
            if method != "POST":
                if environ.get("PATH_INFO") == PATH:
                    return _respond(start_response, "405 Method Not Allowed")
                return _respond(start_response, "404 Not Found")
            if environ.get("PATH_INFO") != PATH:
                return _respond(start_response, "404 Not Found")
            if environ.get("QUERY_STRING"):
                return _respond(start_response, "400 Bad Request")
            if environ.get("CONTENT_TYPE") != "application/json":
                return _respond(start_response, "415 Unsupported Media Type")

            raw_length = environ.get("CONTENT_LENGTH")
            if (
                type(raw_length) is not str
                or _INT_RE.match(raw_length) is None
            ):
                return _respond(start_response, "400 Bad Request")
            length = int(raw_length)
            if length > MAX_BODY_BYTES:
                return _respond(start_response, "413 Payload Too Large")
            if length == 0:
                return _respond(start_response, "400 Bad Request")

            stream = environ.get("wsgi.input")
            if stream is None:
                return _respond(start_response, "400 Bad Request")
            try:
                raw = stream.read(length)
            except Exception:
                return _respond(start_response, "400 Bad Request")
            if type(raw) not in (bytes, bytearray) or len(raw) != length:
                return _respond(start_response, "400 Bad Request")
            raw = bytes(raw)

            data = validate_payload(raw)
            if data is None:
                return _respond(start_response, "400 Bad Request")

            try:
                _store_payload(db_target, data, now(), retention, db_uri)
            except Exception:
                return _respond(start_response, "503 Service Unavailable")
            return _respond(start_response, "204 No Content")
        except Exception:
            return _respond(start_response, "400 Bad Request")

    app.purge_expired = purge_expired
    return app


def _read_report_rows(db_path: str, now: float):
    path = Path(os_fspath(db_path))
    if not path.exists() or not path.is_file():
        return None
    try:
        uri = path.resolve().as_uri() + "?mode=ro"
        conn = sqlite3.connect(uri, uri=True, timeout=5.0)
    except (OSError, sqlite3.Error):
        return None
    try:
        return conn.execute(
            "SELECT minutes, step, opens, choices, plays, tried, bought "
            "FROM playtest_latest WHERE expires_at > ?",
            (now,),
        ).fetchall()
    except sqlite3.Error:
        return None
    finally:
        conn.close()


def build_report_text(db_path: str, *, clock=None) -> str:
    now = float(clock()) if clock is not None else time.time()
    rows = _read_report_rows(db_path, now)
    if rows is None:
        return "雪灯街坊试玩统计\n暂无试玩统计记录。\n"
    if not rows:
        return "雪灯街坊试玩统计\n暂无未过期的试玩统计记录。\n"

    clients = len(rows)
    minutes = 0
    opens = 0
    step_counts = [0] * (MAX_STEP + 1)
    choice_counts = [0] * 6
    play_counts = [0] * 4
    tried_total = 0
    bought_total = 0
    tried_keys = set()
    bought_keys = set()
    tried_roles = [0] * (MAX_ROLE + 1)
    bought_roles = [0] * (MAX_ROLE + 1)

    for row in rows:
        row_minutes, step, row_opens, choices_raw, plays_raw, tried_raw, bought_raw = row
        minutes += int(row_minutes)
        opens += int(row_opens)
        if type(step) is int and 0 <= step <= MAX_STEP:
            step_counts[step] += 1
        try:
            choices = json.loads(choices_raw)
            if type(choices) is list and len(choices) == 6:
                for i, value in enumerate(choices):
                    if type(value) is int and 0 <= value <= MAX_VALUE:
                        choice_counts[i] += value
            plays = json.loads(plays_raw)
            if type(plays) is list and len(plays) == 4:
                for i, value in enumerate(plays):
                    if type(value) is int and 0 <= value <= MAX_VALUE:
                        play_counts[i] += value
            tried = json.loads(tried_raw)
            if type(tried) is dict:
                for key, value in tried.items():
                    if type(key) is str and type(value) is int and 0 <= value <= MAX_VALUE:
                        tried_total += value
                        tried_keys.add(key)
                        try:
                            role = int(key.split(":")[1])
                        except (ValueError, IndexError):
                            role = -1
                        if 0 <= role <= MAX_ROLE:
                            tried_roles[role] += value
            bought = json.loads(bought_raw)
            if type(bought) is dict:
                for key, value in bought.items():
                    if type(key) is str and type(value) is int and 0 <= value <= MAX_VALUE:
                        bought_total += value
                        bought_keys.add(key)
                        try:
                            role = int(key.split(":")[1])
                        except (ValueError, IndexError):
                            role = -1
                        if 0 <= role <= MAX_ROLE:
                            bought_roles[role] += value
        except (ValueError, TypeError):
            continue

    lines = [
        "雪灯街坊试玩统计（本机保留 30 天内，每个随机编号只计最新一份）",
        f"参与随机编号数: {clients}",
        f"游玩分钟合计: {minutes}",
        f"进入次数合计: {opens}",
        "最远场次分布（0 未进场，1..41 依次到散场）:",
    ]
    for index, count in enumerate(step_counts):
        if count:
            lines.append(f"  {index}: {count}")
    if not any(step_counts):
        lines.append("  无")
    lines.append("选择次数（换/收圣诞装、蓝/红线、矮柜/树旁）:")
    for pair_index, (left, right) in enumerate(_CHOICE_LABELS):
        lines.append(
            f"  {left}: {choice_counts[pair_index * 2]} / "
            f"{right}: {choice_counts[pair_index * 2 + 1]}"
        )
    lines.append("小游戏次数（抓娃娃、气垫球、双鼓舞台、厨房木勺）:")
    for index, label in enumerate(_PLAY_LABELS):
        lines.append(f"  {label}: {play_counts[index]}")
    lines.append(
        f"衣橱试穿: 合计 {tried_total} 次，涉及 {len(tried_keys)} 个编号组合"
    )
    lines.append(
        "  角色分布（0..4）: " + " / ".join(
            f"{role}: {tried_roles[role]}" for role in range(MAX_ROLE + 1)
        )
    )
    lines.append(
        f"衣橱购入: 合计 {bought_total} 次，涉及 {len(bought_keys)} 个编号组合"
    )
    lines.append(
        "  角色分布（0..4）: " + " / ".join(
            f"{role}: {bought_roles[role]}" for role in range(MAX_ROLE + 1)
        )
    )
    return "\n".join(lines) + "\n"


class _QuietRequestHandler(WSGIRequestHandler):
    timeout = 15

    def log_message(self, format, *args):  # noqa: A002 - 父类签名
        return

    def log_error(self, format, *args):  # noqa: A002
        return


class _QuietServer(WSGIServer):
    allow_reuse_address = True
    request_queue_size = 16
    purge_interval = PURGE_INTERVAL_SECONDS

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._last_purge = time.monotonic()

    def server_bind(self):
        # 不走 HTTPServer 默认的 socket.getfqdn，避免本机回环服务做 DNS 查询。
        socketserver.TCPServer.server_bind(self)
        host, port = self.server_address[:2]
        self.server_name = host
        self.server_port = port
        self.setup_environ()

    def service_actions(self):
        # 由 serve_forever 循环主动调用，不另起后台线程；无请求时也按间隔清理。
        now = time.monotonic()
        interval = self.purge_interval
        if interval <= 0 or now - self._last_purge < interval:
            return
        self._last_purge = now
        app = self.get_app()
        purge = getattr(app, "purge_expired", None)
        if callable(purge):
            try:
                purge()
            except Exception:
                pass

    def handle_error(self, request, client_address):
        return


def _serve(db_path: str, port: int) -> int:
    if not (0 <= port <= 65535):
        return 2
    try:
        app = create_app(db_path)
    except Exception as exc:
        sys.stderr.write("无法打开数据库: %s\n" % exc)
        return 1
    httpd = make_server(
        "127.0.0.1", port, app,
        server_class=_QuietServer, handler_class=_QuietRequestHandler,
    )
    actual_port = httpd.server_address[1]
    print(actual_port, flush=True)
    try:
        httpd.serve_forever(poll_interval=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
    return 0


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="playtest_service.py",
        description="雪灯街坊本地试玩统计接收与汇总服务",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    serve_parser = sub.add_parser("serve", help="在本机回环监听接收接口")
    serve_parser.add_argument("--db", required=True, help="SQLite 数据库路径")
    serve_parser.add_argument("--port", type=int, default=0, help="监听端口，0 为自动分配")

    report_parser = sub.add_parser("report", help="输出简中聚合统计")
    report_parser.add_argument("--db", required=True, help="SQLite 数据库路径")

    args = parser.parse_args(argv)
    if args.command == "serve":
        return _serve(args.db, args.port)
    if args.command == "report":
        try:
            sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass
        sys.stdout.write(build_report_text(args.db))
        sys.stdout.flush()
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
