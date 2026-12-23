r"""tools/playtest_service.py 的独立验收测试(纯标准库 unittest,先行交付)。

被测服务由另一位成员并行实现。在 tools/playtest_service.py 落地之前,
除 HarnessSanityTest 外的服务用例会以明确的 ImportError 失败——这是预期状态,
不要为此轮询等待;实现合入后直接重跑本文件即可。

测试只做进程内 WSGI 直调(create_app(db_path) 返回的 callable),
不监听端口、不发公网请求、不开窗口、不发声;所有数据只写进本用例自建的
临时目录(TMP/TEMP 指到 game/builds/verify/evening23/snow-serverqa24/ 下)。

运行方式(Windows,后台静音,独立 APPDATA 与临时目录):
    $qa = '<仓库>\game\builds\verify\evening23\snow-serverqa24\playtest_service_ut'
    New-Item -ItemType Directory -Force -Path "$qa\appdata", "$qa\tmp" | Out-Null
    $env:APPDATA = "$qa\appdata"; $env:LOCALAPPDATA = "$qa\appdata"
    $env:TMP = "$qa\tmp"; $env:TEMP = "$qa\tmp"; $env:PYTHONUTF8 = "1"
    python -X utf8 tools\test_playtest_service.py -v

滚动保留验收组见 PlaytestPurgeExpiredTest:用受控时钟与短 TTL 验证"仅删过期、
不等下一条数据也能清、重放与倒序不延长保留期、到期边界、内存库、report 只读
过滤"。服务已增补 app.purge_expired()->int(create_app 打开时清一次)与
_QuietServer.service_actions 周期清理。缺失任一必要清理接口应判为回归。
该组的隔离目录用
game/builds/verify/evening23/snow-retentionqa24/(结构同上:appdata/tmp/logs)。

契约速记(与派单一致):
- create_app(db_path) 返回 WSGI callable;POST /v1/playtest;
  Content-Type application/json;UTF-8 体不超过 16384 字节。
- 成功(含重复或过期 seq)回复 204 无正文;其余客户端错误按 4xx 拒绝。
- 字段精确白名单,共 12 个:{"schema","build","consent","client","seq",
  "minutes","step","opens","choices","plays","tried","bought"},多一个即拒。
- 数值范围:minutes/opens、choices(6 位)/plays(4 位)各元素、tried/bought
  的值均为 0..999999 的纯整数,拒 bool/浮点/NaN/Infinity;
  seq 1..2147483647;step 0..41(对应 tale_state.ORDER 的 41 场,0 为未进场);
  tried/bought 键为 "衣橱0..412(无前导零):角色0..4",各最多 256 行。
- client 是 32 位小写十六进制(128 位随机);seq 仅递增,
  服务器对每个 client 只保留最新一份。
- 数据库与 report --db PATH 的离线汇总里,都不得出现明文玩家 ID、
  路径、照片、设备资料等外部内容;访问日志关闭。

解释性假设(实现如不符,请改实现或回报主会话修订本测试):
1) build 按短安全 token 处理:含路径分隔符、空白、换行、非可见字符或超长
   自由文本的一律拒绝。否则自由文本会借 build 绕过"无明文外部内容入库"。
2) 同一 client 重复投递相同 seq 视为网络重试:仍回复 204,但忽略该次内容;
   只有严格更大的 seq 才更新最新记录(防止同 seq 改写已入库数据)。
"""

from __future__ import annotations

import importlib.util
import io
import json
import os
import secrets
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

SERVICE_PATH = Path(__file__).resolve().parent / "playtest_service.py"
REPO_ROOT = Path(__file__).resolve().parents[1]

MAX_BODY_BYTES = 16384
MAX_SEQ = 2147483647
MAX_VALUE = 999999
MAX_STEP = 41
MAX_DICT_ROWS = 256

# base_payload(field=DELETE) 表示删除该字段,用于"缺字段"用例。
DELETE = object()

# 合成的"外部内容"标记:被拒绝的载荷带上它们,之后检查库里和 report 输出里
# 都不得出现(全部为虚构值,不含真实用户名、真实路径或凭据)。
PII_MARKERS = (
    "player-wang-001",
    "C:\\Users\\leak\\saves\\slot1.bin",
    "screenshot_leak.png",
    "serial-XYZ-789",
    "E:\\private\\notes.txt",
    "leakuser42",
)


# ---------------------------------------------------------------------------
# 被测模块装载:目标未落地时给出明确报错,而不是含糊的 ModuleNotFoundError。
# ---------------------------------------------------------------------------

_SERVICE_CACHE = {}


def load_service():
    if "svc" in _SERVICE_CACHE:
        return _SERVICE_CACHE["svc"]
    if not SERVICE_PATH.exists():
        raise ImportError(
            f"被测服务不存在: {SERVICE_PATH}"
            "(本测试先行交付,实现合入后重跑;不要轮询等待)"
        )
    try:
        import playtest_service as svc  # 以脚本/发现方式运行时可直接导入
    except ImportError:
        spec = importlib.util.spec_from_file_location(
            "_playtest_service_under_test", SERVICE_PATH
        )
        svc = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(svc)
    _SERVICE_CACHE["svc"] = svc
    return svc


# ---------------------------------------------------------------------------
# 合成数据与 WSGI 直调工具(不依赖被测模块,HarnessSanityTest 也会用到)。
# ---------------------------------------------------------------------------

def new_client():
    """128 位随机值,编码为 32 位小写十六进制。"""
    return secrets.token_hex(16)


def new_marker():
    """6 位且 91 开头的整数标记,用于辨认某份载荷是否入库。

    全部取值 910000..999999,与载荷里其余小数值(0..41、seq)没有子串
    重叠;同一用例内的多个标记位数相同且互不相同,因此互不为子串。
    """
    return 910000 + secrets.randbelow(90000)


def base_payload(**overrides):
    """派单给定的精确字段模板;随机 client 保证用例互不串扰。"""
    payload = {
        "schema": 1,
        "build": "winter1",
        "consent": True,
        "client": new_client(),
        "seq": 1,
        "minutes": 0,
        "step": 0,
        "opens": 1,
        "choices": [0, 0, 0, 0, 0, 0],
        "plays": [0, 0, 0, 0],
        "tried": {"10:0": 1},
        "bought": {},
    }
    for key, value in overrides.items():
        if value is DELETE:
            payload.pop(key, None)
        else:
            payload[key] = value
    return payload


def encode(payload):
    """按线上的 UTF-8 JSON 体编码;allow_nan 用于构造字面 NaN/Infinity。"""
    return json.dumps(payload, ensure_ascii=False, allow_nan=True).encode("utf-8")


def call_wsgi(app, body=b"", method="POST", path="/v1/playtest",
              content_type="application/json"):
    """对 create_app 返回的 callable 做一次进程内 WSGI 调用。

    返回 (状态码 int, 响应头 list, 响应体 bytes, wsgi.errors 文本)。
    """
    environ = {
        "REQUEST_METHOD": method,
        "SCRIPT_NAME": "",
        "PATH_INFO": path,
        "QUERY_STRING": "",
        "REMOTE_ADDR": "127.0.0.1",
        "SERVER_NAME": "127.0.0.1",
        "SERVER_PORT": "80",
        "SERVER_PROTOCOL": "HTTP/1.1",
        "wsgi.version": (1, 0),
        "wsgi.url_scheme": "http",
        "wsgi.input": io.BytesIO(body),
        "wsgi.errors": io.StringIO(),
        "wsgi.multithread": True,
        "wsgi.multiprocess": False,
        "wsgi.run_once": False,
        "wsgi.file_wrapper": None,
    }
    if content_type is not None:
        environ["CONTENT_TYPE"] = content_type
    if body or method in ("POST", "PUT"):
        environ["CONTENT_LENGTH"] = str(len(body))
    captured = {}
    written = []

    def start_response(status, headers, exc_info=None):
        captured["status"] = status
        captured["headers"] = list(headers)
        return written.append

    result = app(environ, start_response)
    chunks = []
    try:
        for chunk in result:
            chunks.append(chunk)
    finally:
        closer = getattr(result, "close", None)
        if closer is not None:
            closer()
    status_line = captured.get("status", "")
    code = int(status_line.split()[0]) if status_line else 0
    body_out = b"".join(list(written) + chunks)
    return code, captured.get("headers", []), body_out, environ["wsgi.errors"].getvalue()


def expect_204(testcase, app, payload=None, raw=None, note="", **kw):
    """断言成功:204、无正文、wsgi.errors 保持为空(访问日志关闭)。"""
    if raw is None:
        raw = encode(payload)
    code, _headers, body, errors = call_wsgi(app, body=raw, **kw)
    testcase.assertEqual(
        204, code, f"{note}: 期望 204(含重复/过期 seq 的成功),实际 {code}")
    testcase.assertEqual(b"", body, f"{note}: 204 不得携带正文")
    testcase.assertEqual("", errors, f"{note}: wsgi.errors 应保持为空")
    return code


def expect_rejected(testcase, app, payload=None, raw=None, note="", **kw):
    """断言客户端错误:4xx 区间拒绝(5xx 或 204 都算实现缺陷)。"""
    if raw is None:
        raw = encode(payload)
    code, _headers, _body, _errors = call_wsgi(app, body=raw, **kw)
    testcase.assertTrue(
        400 <= code < 500, f"{note}: 期望 4xx 拒绝,实际 {code}")
    return code


def dump_db_text(db_path):
    """按未知库结构把 SQLite 全表逐行拼成文本(只读打开,不建文件)。

    库尚未创建或打不开时返回空列表;行文本 = 表名 + 各列值的 str 拼接,
    因此对任意实现方案(宽表/规范表)都能做标记存在性检查。
    """
    path = Path(db_path)
    if not path.exists():
        return []
    uri = "file:" + path.as_posix().replace("?", "%3f").replace("#", "%23") + "?mode=ro"
    try:
        conn = sqlite3.connect(uri, uri=True)
    except sqlite3.Error:
        return []
    rows = []
    try:
        tables = [
            row[0]
            for row in conn.execute(
                "SELECT name FROM sqlite_master WHERE type='table' "
                "AND name NOT LIKE 'sqlite_%'"
            )
        ]
        for table in tables:
            quoted = '"' + table.replace('"', '""') + '"'
            try:
                for row in conn.execute(f"SELECT * FROM {quoted}"):
                    cells = "".join(str(v) + " | " for v in row if v is not None)
                    rows.append(f"{table} :: {cells}")
            except sqlite3.Error:
                continue
    finally:
        conn.close()
    return rows


def assert_stored(testcase, db_path, *markers):
    text = "\n".join(dump_db_text(db_path))
    for marker in markers:
        testcase.assertIn(
            str(marker), text,
            f"应已入库的标记未找到: {marker}\n--- 当前库内容(截断) ---\n{text[:2000]}",
        )


def assert_not_stored(testcase, db_path, *markers):
    text = "\n".join(dump_db_text(db_path))
    for marker in markers:
        testcase.assertNotIn(
            str(marker), text,
            f"不应入库的标记出现在库里: {marker}\n--- 当前库内容(截断) ---\n{text[:2000]}",
        )


def sized_body(total_bytes):
    """构造恰好 total_bytes 字节的 UTF-8 JSON 体(借一个超限占位字段)。"""
    probe = base_payload()
    probe["pad"] = ""
    base_len = len(encode(probe))
    pad_len = total_bytes - base_len
    assert pad_len > 0, f"基准体已超过目标长度: {base_len} >= {total_bytes}"
    probe["pad"] = "x" * pad_len
    raw = encode(probe)
    assert len(raw) == total_bytes, (len(raw), total_bytes)
    return raw


# ---------------------------------------------------------------------------
# 测试脚手架:每个用例独立的临时目录;report 子进程使用隔离开的环境。
# ---------------------------------------------------------------------------

class PlaytestQABase(unittest.TestCase):

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="playtest_qa_"))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def db_path(self, name="events.sqlite"):
        return self.tmp / name

    def make_app(self, db=None):
        svc = load_service()
        db = Path(db) if db is not None else self.db_path()
        app = svc.create_app(str(db))
        self.assertTrue(callable(app), "create_app 必须返回可调用对象(WSGI callable)")
        return app, db

    def run_report(self, db):
        """离线运行 report --db PATH;子进程环境隔离到本用例临时目录。"""
        load_service()  # 目标未落地时给出与其他用例一致的明确 ImportError
        env = dict(os.environ)
        for var in ("APPDATA", "LOCALAPPDATA", "TMP", "TEMP"):
            env[var] = str(self.tmp)
        env["PYTHONUTF8"] = "1"
        cmd = [sys.executable, "-X", "utf8", str(SERVICE_PATH),
               "report", "--db", str(db)]
        return subprocess.run(
            cmd, cwd=str(REPO_ROOT), env=env, capture_output=True, timeout=120)


# ---------------------------------------------------------------------------
# 测试工具自检:不依赖 playtest_service,验证直调/巡检工具本身可用。
# ---------------------------------------------------------------------------

def _stub_app(db_path):
    """最小参考实现:只用于自检 HarnessSanityTest 的工具链,非交付物。"""

    def app(environ, start_response):
        length = int(environ.get("CONTENT_LENGTH") or 0)
        raw = environ["wsgi.input"].read(length)
        try:
            data = json.loads(raw.decode("utf-8"))
        except Exception:
            start_response("400 Bad Request",
                           [("Content-Type", "text/plain; charset=utf-8")])
            return [b"bad json"]
        conn = sqlite3.connect(str(db_path))
        try:
            conn.execute(
                "CREATE TABLE IF NOT EXISTS events ("
                "client TEXT PRIMARY KEY, seq INTEGER, opens INTEGER)")
            row = conn.execute(
                "SELECT seq FROM events WHERE client=?",
                (data["client"],)).fetchone()
            if row is None:
                conn.execute(
                    "INSERT INTO events (client, seq, opens) VALUES (?, ?, ?)",
                    (data["client"], data["seq"], data["opens"]))
            elif data["seq"] > row[0]:
                conn.execute(
                    "UPDATE events SET seq=?, opens=? WHERE client=?",
                    (data["seq"], data["opens"], data["client"]))
            conn.commit()
        finally:
            conn.close()
        start_response("204 No Content", [])
        return []

    return app


class HarnessSanityTest(unittest.TestCase):
    """只校验本文件的直调与巡检工具,不校验被测服务;任何情况下都应通过。"""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="playtest_qa_harness_"))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_wsgi_helpers_roundtrip(self):
        app = _stub_app(self.tmp / "stub.sqlite")
        expect_204(self, app, base_payload(), note="合法载荷")
        expect_rejected(self, app, raw=b"not json", note="坏 JSON")

    def test_db_dump_latest_only(self):
        db = self.tmp / "stub.sqlite"
        app = _stub_app(db)
        client = new_client()
        m1, m2 = new_marker(), new_marker()
        expect_204(self, app, base_payload(client=client, seq=1, opens=m1))
        expect_204(self, app, base_payload(client=client, seq=2, opens=m2))
        assert_stored(self, db, client, m2)
        assert_not_stored(self, db, m1)


# ---------------------------------------------------------------------------
# 服务契约:入口、成功路径、同意/不同意、精确字段与格式边界。
# ---------------------------------------------------------------------------

class PlaytestContractTest(PlaytestQABase):

    def test_create_app_returns_wsgi_callable(self):
        app1, db = self.make_app()
        app2, _ = self.make_app(db)  # 同一路径重复 create_app 也应可用
        self.assertIsNotNone(app1)
        self.assertIsNotNone(app2)

    def test_valid_payload_returns_204_and_is_stored(self):
        app, db = self.make_app()
        client = new_client()
        m_minutes, m_opens, m_tried = new_marker(), new_marker(), new_marker()
        payload = base_payload(
            client=client, minutes=m_minutes, opens=m_opens,
            tried={"10:0": m_tried},
        )
        expect_204(self, app, payload, note="基线载荷")
        assert_stored(self, db, client, m_minutes, m_opens, m_tried)

    # ----- 同意与不同意 -----

    def test_consent_false_rejected_and_not_stored(self):
        app, db = self.make_app()
        client = new_client()
        expect_rejected(self, app, base_payload(client=client, consent=False),
                        note="consent=false 必须拒绝")
        assert_not_stored(self, db, client)

    def test_consent_type_and_missing_rejected(self):
        app, _ = self.make_app()
        for bad, note in [
            (0, "consent=0"), (1, "consent=1"), ("true", "consent 字符串"),
            (None, "consent=null"), (DELETE, "缺少 consent"),
        ]:
            with self.subTest(case=note):
                expect_rejected(self, app, base_payload(consent=bad), note=note)

    # ----- 精确字段 -----

    def test_missing_each_required_field_rejected(self):
        app, _ = self.make_app()
        for field in sorted(base_payload()):
            with self.subTest(field=field):
                expect_rejected(self, app, base_payload(**{field: DELETE}),
                                note=f"缺少 {field}")

    def test_unknown_fields_rejected(self):
        app, db = self.make_app()
        extras = {
            "player_id": "player-wang-001",
            "device": "serial-XYZ-789",
            "note": "你好",
            "photo": "screenshot_leak.png",
            "save_path": "C:\\Users\\leak\\saves\\slot1.bin",
            "meta": {"a": 1},
            "SEQ": 5,  # 大小写变体也算未知字段
        }
        for key, value in extras.items():
            with self.subTest(field=key):
                expect_rejected(self, app, base_payload(**{key: value}),
                                note=f"多余字段 {key}")
        assert_not_stored(self, db, *PII_MARKERS)

    def test_schema_must_be_exact_integer_one(self):
        app, _ = self.make_app()
        for bad, note in [
            (0, "schema=0"), (2, "schema=2"), ("1", "schema 字符串"),
            (1.0, "schema 浮点"), (True, "schema 布尔"), (None, "schema null"),
        ]:
            with self.subTest(case=note):
                expect_rejected(self, app, base_payload(schema=bad), note=note)

    # ----- seq -----

    def test_seq_range_boundaries(self):
        app, _ = self.make_app()
        for good, note in [(1, "seq 下界 1"), (2, "seq 常规"),
                           (MAX_SEQ, "seq 上界 2147483647")]:
            with self.subTest(case=note):
                expect_204(self, app, base_payload(seq=good), note=note)

    def test_seq_invalid_values_rejected(self):
        app, _ = self.make_app()
        for bad, note in [
            (0, "seq=0"), (-1, "seq 负数"), (MAX_SEQ + 1, "seq 超上界"),
            (99999999999, "seq 远超上界"), (True, "seq 布尔 true"),
            (False, "seq 布尔 false"), (1.0, "seq 浮点"), (1.5, "seq 小数"),
            ("1", "seq 字符串"), (None, "seq null"), ([], "seq 列表"),
            (float("nan"), "seq NaN"), (float("inf"), "seq Infinity"),
        ]:
            with self.subTest(case=note):
                expect_rejected(self, app, base_payload(seq=bad), note=note)

    # ----- step -----

    def test_step_range_boundaries(self):
        app, _ = self.make_app()
        for good, note in [(0, "step=0 未进场"), (1, "step=1 首场"),
                           (MAX_STEP, "step=41 散场")]:
            with self.subTest(case=note):
                expect_204(self, app, base_payload(step=good), note=note)

    def test_step_invalid_values_rejected(self):
        app, _ = self.make_app()
        for bad, note in [
            (MAX_STEP + 1, "step=42 越界"), (-1, "step 负数"),
            (True, "step 布尔"), (2.5, "step 小数"), ("3", "step 字符串"),
            (None, "step null"),
        ]:
            with self.subTest(case=note):
                expect_rejected(self, app, base_payload(step=bad), note=note)

    # ----- minutes / opens -----

    def test_minutes_and_opens_range_boundaries(self):
        app, _ = self.make_app()
        for field in ("minutes", "opens"):
            for good, note in [(0, "0 下界"), (1, "1 常规"),
                               (MAX_VALUE, "999999 上界")]:
                with self.subTest(field=field, case=note):
                    expect_204(self, app, base_payload(**{field: good}),
                               note=f"{field}={good}")

    def test_minutes_and_opens_invalid_values_rejected(self):
        app, _ = self.make_app()
        for field in ("minutes", "opens"):
            for bad, note in [
                (-1, "负数"), (MAX_VALUE + 1, "超上界"), (True, "布尔 true"),
                (False, "布尔 false"), (0.5, "小数"), (5.0, "整值浮点"),
                ("30", "字符串"), (None, "null"),
                (float("nan"), "NaN"), (float("inf"), "Infinity"),
            ]:
                with self.subTest(field=field, case=note):
                    expect_rejected(self, app, base_payload(**{field: bad}),
                                    note=f"{field} {note}")

    # ----- choices(6 位)/ plays(4 位)-----

    def test_choices_shape_and_elements(self):
        app, _ = self.make_app()
        with self.subTest(case="六位全部 999999"):
            expect_204(self, app, base_payload(choices=[MAX_VALUE] * 6))
        for bad_choices, note in [
            ([], "空列表"), ([0] * 5, "只有五位"), ([0] * 7, "七位"),
            ("000000", "字符串"), ({"0": 0}, "字典"), (None, "null"), (5, "整数"),
        ]:
            with self.subTest(case=f"choices {note}"):
                expect_rejected(self, app, base_payload(choices=bad_choices),
                                note=f"choices {note}")
        for bad_elem, note in [
            (True, "布尔"), (-1, "负数"), (MAX_VALUE + 1, "超上界"),
            (1.5, "小数"), ("0", "字符串"), (None, "null"), (float("nan"), "NaN"),
        ]:
            for index in (0, 5):
                with self.subTest(case=f"choices[{index}] {note}"):
                    elems = [0] * 6
                    elems[index] = bad_elem
                    expect_rejected(self, app, base_payload(choices=elems),
                                    note=f"choices[{index}] {note}")

    def test_plays_shape_and_elements(self):
        app, _ = self.make_app()
        with self.subTest(case="四位全部 999999"):
            expect_204(self, app, base_payload(plays=[MAX_VALUE] * 4))
        for bad_plays, note in [
            ([], "空列表"), ([0] * 3, "只有三位"), ([0] * 5, "五位"),
            ("0000", "字符串"), (None, "null"),
        ]:
            with self.subTest(case=f"plays {note}"):
                expect_rejected(self, app, base_payload(plays=bad_plays),
                                note=f"plays {note}")
        for bad_elem, note in [
            (True, "布尔"), (-1, "负数"), (MAX_VALUE + 1, "超上界"),
            (1.5, "小数"), ("0", "字符串"), (None, "null"), (float("nan"), "NaN"),
        ]:
            with self.subTest(case=f"plays[0] {note}"):
                elems = [0] * 4
                elems[0] = bad_elem
                expect_rejected(self, app, base_payload(plays=elems),
                                note=f"plays[0] {note}")

    # ----- tried / bought -----

    def test_tried_and_bought_valid_keys_accepted(self):
        app, db = self.make_app()
        valid_keys = ["0:0", "9:3", "10:1", "99:4", "100:0", "411:2", "412:4"]
        seq = 0
        for field in ("tried", "bought"):
            for key in valid_keys:
                seq += 1
                client = new_client()
                payload = base_payload(client=client, seq=seq, **{field: {key: 1}})
                with self.subTest(field=field, key=key):
                    expect_204(self, app, payload, note=f"{field} 键 {key}")
                    assert_stored(self, db, client)

    def test_tried_and_bought_invalid_keys_rejected(self):
        app, _ = self.make_app()
        bad_keys = [
            "00:0", "01:1", "0412:0",           # 衣橱前导零
            "413:0", "500:0", "999:0",          # 衣橱超 412
            "-1:0", "1:-1", "1:5", "1:05",      # 角色越界/异常
            "10", "10:0:0", "10:", ":0", "",    # 缺冒号/多段
            " 10:0", "10:0 ", "10;0", "１０:0", "a:0", "0x1:0",
        ]
        for field in ("tried", "bought"):
            for key in bad_keys:
                with self.subTest(field=field, key=repr(key)):
                    expect_rejected(self, app,
                                    base_payload(**{field: {key: 1}}),
                                    note=f"{field} 键 {key!r}")

    def test_tried_and_bought_invalid_values_rejected(self):
        app, _ = self.make_app()
        for field in ("tried", "bought"):
            for bad_value, note in [
                (True, "布尔 true"), (False, "布尔 false"), (-1, "负数"),
                (MAX_VALUE + 1, "超上界"), (2.5, "小数"), (2.0, "整值浮点"),
                ("1", "字符串"), (None, "null"), (float("nan"), "NaN"),
            ]:
                with self.subTest(field=field, case=note):
                    expect_rejected(self, app,
                                    base_payload(**{field: {"10:0": bad_value}}),
                                    note=f"{field} 值 {note}")

    def test_tried_and_bought_non_dict_rejected(self):
        app, _ = self.make_app()
        for field in ("tried", "bought"):
            for bad, note in [([], "列表"), ("10:0", "字符串"),
                              (None, "null"), (5, "整数")]:
                with self.subTest(field=field, case=note):
                    expect_rejected(self, app, base_payload(**{field: bad}),
                                    note=f"{field} {note}")

    def test_tried_and_bought_row_limit_256(self):
        app, db = self.make_app()
        for field in ("tried", "bought"):
            with self.subTest(field=field, case="恰好 256 行应接受"):
                client = new_client()
                rows = {f"{i}:0": 1 for i in range(MAX_DICT_ROWS)}
                expect_204(self, app,
                           base_payload(client=client, **{field: rows}),
                           note=f"{field} 256 行")
                assert_stored(self, db, client)
            with self.subTest(field=field, case="257 行必须拒绝"):
                rows = {f"{i}:0": 1 for i in range(MAX_DICT_ROWS + 1)}
                expect_rejected(self, app,
                                base_payload(**{field: rows}),
                                note=f"{field} 257 行")

    # ----- client -----

    def test_client_format_rules(self):
        app, db = self.make_app()
        good = new_client()
        with self.subTest(case="合法 32 位小写十六进制"):
            expect_204(self, app, base_payload(client=good))
            assert_stored(self, db, good)
        for bad_client, note in [
            ("", "空串"), ("a" * 31, "31 位"), ("a" * 33, "33 位"),
            ("A" * 32, "大写十六进制"), ("g" * 32, "非十六进制字符"),
            (good + " ", "尾部空白"), (" " + good, "头部空白"),
            (123, "整数"), (None, "null"), ([good], "列表"), (True, "布尔"),
        ]:
            with self.subTest(case=note):
                expect_rejected(self, app, base_payload(client=bad_client),
                                note=f"client {note}")

    # ----- build(短安全 token,见文件头假设 1)-----

    def test_build_token_rules(self):
        app, db = self.make_app()
        with self.subTest(case="合法 winter1"):
            expect_204(self, app, base_payload())
        for bad_build, note in [
            (DELETE, "缺少 build"), ("", "空串"), (123, "整数"), (None, "null"),
            (True, "布尔"), ("winter 1", "含空格"), ("winter1\n", "含换行"),
            ("C:\\Users\\leak\\saves\\slot1.bin", "路径形态"),
            ("玩家小红", "自由中文文本"), ("winter1;drop", "含分号"),
            ("x" * 200, "超长文本"),
        ]:
            with self.subTest(case=note):
                expect_rejected(self, app, base_payload(build=bad_build),
                                note=f"build {note}")
        assert_not_stored(self, db, *PII_MARKERS)

    # ----- HTTP 层 -----

    def test_content_type_rules(self):
        app, _ = self.make_app()
        payload = base_payload()
        with self.subTest(case="application/json 应接受"):
            expect_204(self, app, payload, content_type="application/json")
        for bad_type, note in [
            ("text/plain", "text/plain"), ("application/xml", "application/xml"),
            ("", "空 Content-Type"), (None, "缺失 Content-Type"),
        ]:
            with self.subTest(case=note):
                expect_rejected(self, app, payload, content_type=bad_type,
                                note=f"Content-Type {note}")

    def test_methods_and_paths(self):
        app, _ = self.make_app()
        raw = encode(base_payload())
        for method in ("GET", "PUT", "DELETE", "PATCH"):
            with self.subTest(method=method):
                expect_rejected(self, app, raw=raw, method=method,
                                note=f"{method} /v1/playtest")
        for path in ("/v1/playtests", "/v2/playtest", "/v1/playtes", "/"):
            with self.subTest(path=path):
                expect_rejected(self, app, raw=raw, path=path,
                                note=f"POST {path}")

    def test_body_over_limit_rejected(self):
        app, _ = self.make_app()
        for total in (MAX_BODY_BYTES + 1, 20000):
            with self.subTest(bytes=total):
                raw = sized_body(total)
                expect_rejected(self, app, raw=raw, note=f"请求体 {total} 字节")

    def test_invalid_json_and_non_object_bodies(self):
        app, _ = self.make_app()
        bad_bodies = [
            (b"", "空体"), (b"   ", "纯空白"), (b"not json", "非 JSON"),
            (b"{", "截断对象"), (b"{})", "花括号错配"),
            (b"[]", "数组"), (b'"text"', "字符串"), (b"null", "null"),
            (b"123", "数字"),
            (b'{"client":"\xff\xfe"}', "非法 UTF-8 字节"),
        ]
        for raw, note in bad_bodies:
            with self.subTest(case=note):
                expect_rejected(self, app, raw=raw, note=note)


# ---------------------------------------------------------------------------
# seq 语义:只增、去重、过期忽略、多 client、并发、跨实例(重启)。
# ---------------------------------------------------------------------------

class PlaytestSeqStorageTest(PlaytestQABase):

    def test_progression_keeps_latest_only(self):
        app, db = self.make_app()
        client = new_client()
        m1, m2, m3 = new_marker(), new_marker(), new_marker()
        m4, m5 = new_marker(), new_marker()
        expect_204(self, app, base_payload(client=client, seq=1, minutes=m1),
                   note="seq=1")
        expect_204(self, app, base_payload(client=client, seq=2, minutes=m2),
                   note="seq=2")
        expect_204(self, app, base_payload(client=client, seq=3, minutes=m3),
                   note="seq=3")
        # 重复(重试旧 seq)与过期都回复 204,但不改变最新记录。
        expect_204(self, app, base_payload(client=client, seq=1, minutes=m4),
                   note="重放 seq=1 应 204")
        expect_204(self, app, base_payload(client=client, seq=2, minutes=m5),
                   note="过期 seq=2 应 204")
        assert_stored(self, db, client, m3)
        assert_not_stored(self, db, m1, m2, m4, m5)

    def test_duplicate_same_seq_with_new_content_is_ignored(self):
        # 假设 2:同 seq 视为重试,忽略内容,防止同 seq 改写已入库数据。
        app, db = self.make_app()
        client = new_client()
        m1, m2 = new_marker(), new_marker()
        expect_204(self, app, base_payload(client=client, seq=1, minutes=m1))
        expect_204(self, app, base_payload(client=client, seq=1, minutes=m2),
                   note="同 seq 重投应 204")
        assert_stored(self, db, client, m1)
        assert_not_stored(self, db, m2)

    def test_retry_with_identical_payload_is_204(self):
        app, db = self.make_app()
        client = new_client()
        m1 = new_marker()
        payload = base_payload(client=client, seq=1, minutes=m1)
        expect_204(self, app, payload, note="首次")
        expect_204(self, app, payload, note="同内容重试")
        assert_stored(self, db, client, m1)

    def test_multiple_clients_are_independent(self):
        app, db = self.make_app()
        c1, c2 = new_client(), new_client()
        m1, m2, m3 = new_marker(), new_marker(), new_marker()
        expect_204(self, app, base_payload(client=c1, seq=5, minutes=m1),
                   note="client1 seq=5")
        expect_204(self, app, base_payload(client=c2, seq=7, minutes=m2),
                   note="client2 seq=7")
        expect_204(self, app, base_payload(client=c1, seq=4, minutes=m3),
                   note="client1 过期 seq=4")
        assert_stored(self, db, c1, m1, c2, m2)
        assert_not_stored(self, db, m3)

    def test_concurrent_posts_keep_max_seq(self):
        app, db = self.make_app()
        client = new_client()
        jobs = {seq: new_marker() for seq in range(1, 25)}
        codes = []
        lock = threading.Lock()

        def worker(chunk):
            for seq in chunk:
                payload = base_payload(client=client, seq=seq, opens=jobs[seq])
                code, _h, _b, _e = call_wsgi(app, body=encode(payload))
                with lock:
                    codes.append((seq, code))

        seqs = sorted(jobs)
        chunks = [seqs[i::8] for i in range(8)]  # 交错分配,让并发写互相穿插
        threads = [threading.Thread(target=worker, args=(chunk,))
                   for chunk in chunks]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join(60)
        self.assertEqual(24, len(codes), "所有并发请求都应得到响应")
        for seq, code in codes:
            self.assertEqual(204, code, f"并发投递 seq={seq} 应成功,实际 {code}")
        assert_stored(self, db, client, jobs[max(jobs)])
        assert_not_stored(self, db,
                          *(marker for seq, marker in jobs.items()
                            if seq != max(jobs)))

    def test_state_survives_reopen_and_keeps_latest(self):
        db = self.db_path()
        app1, _ = self.make_app(db)
        client = new_client()
        m1, m2, m3 = new_marker(), new_marker(), new_marker()
        expect_204(self, app1, base_payload(client=client, seq=3, minutes=m1),
                   note="首个实例 seq=3")
        app2, _ = self.make_app(db)  # 模拟服务重启后重开同一数据库
        expect_204(self, app2, base_payload(client=client, seq=4, minutes=m2),
                   note="重启后 seq=4")
        expect_204(self, app2, base_payload(client=client, seq=2, minutes=m3),
                   note="重启后过期 seq=2")
        assert_stored(self, db, client, m2)
        assert_not_stored(self, db, m1, m3)


# ---------------------------------------------------------------------------
# 隐私与离线汇总:无明文外部内容入库、无访问日志、report 不泄露随机编号。
# ---------------------------------------------------------------------------

class PlaytestPrivacyAndReportTest(PlaytestQABase):

    def test_wsgi_errors_stream_stays_empty(self):
        app, _ = self.make_app()
        for payload, note in [
            (base_payload(), "合法"), (base_payload(consent=False), "不同意"),
            (base_payload(extra_field=1), "未知字段"),
        ]:
            _code, _h, _b, errors = call_wsgi(app, body=encode(payload))
            self.assertEqual("", errors, f"{note}: wsgi.errors 应保持为空")

    def test_no_log_files_next_to_db(self):
        app, db = self.make_app()
        expect_204(self, app, base_payload())
        expect_rejected(self, app, base_payload(note="路径泄漏"),
                        note="带未知字段的拒绝请求")
        allowed = {db.name, db.name + "-wal", db.name + "-shm",
                   db.name + "-journal"}
        names = {entry.name for entry in self.tmp.iterdir()}
        extras = names - allowed
        self.assertFalse(
            extras, f"数据库目录出现额外文件(疑似访问日志): {sorted(extras)}")

    def test_db_never_contains_plaintext_externals(self):
        app, db = self.make_app()
        clients = [new_client() for _ in range(3)]
        for index, client in enumerate(clients):
            expect_204(self, app,
                       base_payload(client=client, seq=index + 1,
                                    minutes=new_marker()),
                       note=f"合法载荷 {index}")
        poisoned = [
            {"player_id": "player-wang-001"},
            {"save_path": "C:\\Users\\leak\\saves\\slot1.bin"},
            {"photo": "screenshot_leak.png"},
            {"device": "serial-XYZ-789"},
            {"note": "E:\\private\\notes.txt"},
            {"build": "C:\\Users\\leak\\saves\\slot1.bin"},
            {"build": "leakuser42"},
        ]
        for index, extra in enumerate(poisoned):
            expect_rejected(self, app, base_payload(**extra),
                            note=f"带外部内容的载荷 {index} 必须拒绝")
        assert_not_stored(self, db, *PII_MARKERS)
        # 合法数据本身确实入库了(排除"全都没存"造成的假通过)。
        assert_stored(self, db, *clients)
        # 库里也不应出现本用例临时目录路径。
        text = "\n".join(dump_db_text(db))
        self.assertNotIn(str(self.tmp), text, "库中不应出现临时目录路径")

    def test_report_hides_random_ids_and_externals(self):
        app, db = self.make_app()
        clients = [new_client() for _ in range(3)]
        for index, client in enumerate(clients):
            expect_204(self, app,
                       base_payload(client=client, seq=index + 1,
                                    minutes=(index + 1) * 1000),
                       note=f"合法载荷 {index}")
        expect_rejected(self, app,
                        base_payload(save_path="C:\\Users\\leak\\saves\\slot1.bin"),
                        note="带路径的载荷必须拒绝")
        proc = self.run_report(db)
        out = proc.stdout.decode("utf-8", "replace")
        err = proc.stderr.decode("utf-8", "replace")
        self.assertEqual(
            0, proc.returncode,
            f"report --db 应正常退出;stderr:\n{err}\nstdout:\n{out}")
        text = out + "\n" + err
        self.assertNotIn("Traceback", text, "report 不应抛出异常")
        self.assertTrue(out.strip(), "report 应输出非空汇总")
        for client in clients:
            self.assertNotIn(client, text, "report 不得泄露随机编号(client)")
        for marker in PII_MARKERS:
            self.assertNotIn(marker, text, "report 不得输出外部内容标记")
        self.assertNotIn(str(self.tmp), text, "report 不得输出数据库所在路径")

    def test_report_on_unused_db_is_graceful(self):
        db = self.db_path("never_used.sqlite")  # 从未经过 create_app
        proc = self.run_report(db)
        out = proc.stdout.decode("utf-8", "replace")
        err = proc.stderr.decode("utf-8", "replace")
        self.assertEqual(
            0, proc.returncode,
            f"空库/缺库也应给出空汇总而非报错;stderr:\n{err}\nstdout:\n{out}")
        self.assertNotIn("Traceback", out + err)


# ---------------------------------------------------------------------------
# 滚动保留与过期清理。使用受控时钟和短 TTL。
# ---------------------------------------------------------------------------

class FakeClock:
    """受控时钟:注入 create_app(clock=...) / build_report_text(clock=...)。

    手动 advance 推进,不依赖真实睡眠即可验证到期边界与清理时机
    (test_report_cli_* 端到端用例除外,那一例用真实系统时钟)。
    """

    def __init__(self, start: float = 0.0):
        self.now = float(start)

    def __call__(self) -> float:
        return self.now

    def advance(self, seconds: float) -> float:
        self.now += float(seconds)
        return self.now


class PlaytestPurgeExpiredTest(PlaytestQABase):
    """滚动保留与过期清理验收(依赖服务增补 app.purge_expired()->int)。

    契约(与派单一致):
    - app.purge_expired() 删除 expires_at <= 当前时刻的行,返回删除行数(int);
      未到期行一律保留;到期口径与入库清理、report 过滤一致(边界到期即删)。
    - create_app 打开数据库时自动清理已过期行,不等下一条 POST。
    - 重放(同/旧 seq)与倒序投递不改写 expires_at,即不延长保留期。
    - :memory: 内存库同样支持独立清理。
    - report(进程内 build_report_text 与 CLI 子进程)只读打开、只统计未过期行。


    本组运行隔离(Windows 后台静音,独立 APPDATA/临时目录/日志,不监听端口):
        game/builds/verify/evening23/snow-retentionqa24/playtest_service_ut
    """

    RETENTION = 100.0

    def require_purge(self, app):
        purge = getattr(app, "purge_expired", None)
        self.assertTrue(callable(purge), "app.purge_expired 缺失")
        return purge

    def make_timed_app(self, clock, db=None, retention=RETENTION):
        """短 TTL + 受控时钟的 create_app;db 缺省为用例临时目录内新库。"""
        svc = load_service()
        db = Path(db) if db is not None else self.db_path()
        app = svc.create_app(str(db), retention_seconds=retention, clock=clock)
        self.assertTrue(callable(app), "create_app 必须返回可调用对象")
        return app, db

    def test_purge_removes_only_expired_rows(self):
        clock = FakeClock(1000.0)
        app, db = self.make_timed_app(clock)
        purge = self.require_purge(app)
        c_a, c_b, c_late = new_client(), new_client(), new_client()
        m_a, m_b, m_late = new_marker(), new_marker(), new_marker()
        expect_204(self, app, base_payload(client=c_a, minutes=m_a),
                   note="A t=1000 入库(到期 1100)")
        expect_204(self, app, base_payload(client=c_b, minutes=m_b),
                   note="B t=1000 入库(到期 1100)")
        clock.advance(50)  # t=1050
        expect_204(self, app, base_payload(client=c_late, minutes=m_late),
                   note="C t=1050 入库(到期 1150)")
        clock.advance(49)  # t=1099:三行都未到期
        removed = purge()
        self.assertIsInstance(removed, int, "purge_expired 必须返回 int")
        self.assertEqual(0, removed, "没有行到期时清理不得删除任何行")
        assert_stored(self, db, c_a, m_a, c_b, m_b, c_late, m_late)
        clock.advance(1)  # t=1100:A/B 恰好到期,C 还差 50 秒
        self.assertEqual(2, purge(), "到期边界应只删 A/B 两行")
        assert_not_stored(self, db, c_a, m_a, c_b, m_b)
        assert_stored(self, db, c_late, m_late)
        clock.advance(50)  # t=1150:C 到期
        self.assertEqual(1, purge(), "C 到期后应删 1 行")
        assert_not_stored(self, db, c_late, m_late)
        self.assertEqual(0, purge(), "空库再次清理应返回 0")

    def test_purge_clears_without_waiting_for_next_post(self):
        clock = FakeClock(0.0)
        app, db = self.make_timed_app(clock)
        purge = self.require_purge(app)
        client = new_client()
        m1 = new_marker()
        expect_204(self, app, base_payload(client=client, minutes=m1),
                   note="t=0 入库(到期 100)")
        clock.advance(101)  # t=101:期间没有任何 POST/重开
        assert_stored(self, db, client, m1)  # 前置:过期行确实仍物理在库
        self.assertEqual(1, purge(), "独立清理应删除唯一的过期行")
        assert_not_stored(self, db, client, m1)
        self.assertEqual([], dump_db_text(db), "清理后库中不应残留任何数据行")
        self.assertEqual(0, purge(), "重复清理返回 0")

    def test_replay_and_stale_seq_do_not_extend_retention(self):
        clock = FakeClock(0.0)
        app, db = self.make_timed_app(clock)
        purge = self.require_purge(app)
        client = new_client()
        m1, m2, m3 = new_marker(), new_marker(), new_marker()
        expect_204(self, app, base_payload(client=client, seq=5, minutes=m1),
                   note="seq=5 首次入库(到期 100)")
        clock.advance(30)  # t=30
        expect_204(self, app, base_payload(client=client, seq=5, minutes=m2),
                   note="同 seq 重放应 204")
        clock.advance(30)  # t=60
        expect_204(self, app, base_payload(client=client, seq=4, minutes=m3),
                   note="倒序 seq=4 应 204")
        assert_stored(self, db, client, m1)  # 重放/倒序都被忽略,保留首份
        assert_not_stored(self, db, m2, m3)
        clock.advance(60)  # t=120:若重放/倒序延长过保留期,此处行仍未到期
        self.assertEqual(
            1, purge(), "重放与倒序不得延长保留期:到期行必须能被清理删除")
        assert_not_stored(self, db, client, m1, m2, m3)

    def test_expiry_boundary_is_inclusive(self):
        clock = FakeClock(1000.0)
        app, db = self.make_timed_app(clock)
        purge = self.require_purge(app)
        client = new_client()
        m1 = new_marker()
        expect_204(self, app, base_payload(client=client, minutes=m1),
                   note="t=1000 入库(到期 1100)")
        clock.advance(99)  # t=1099:距到期还差 1 秒
        self.assertEqual(0, purge(), "到期前一刻必须保留")
        assert_stored(self, db, client, m1)
        clock.advance(1)  # t=1100:expires_at <= now 即过期(与 report 的 > now 对应)
        self.assertEqual(1, purge(), "恰好到期的行必须删除")
        assert_not_stored(self, db, client, m1)

    def test_memory_db_purge_without_new_data(self):
        clock = FakeClock(0.0)
        svc = load_service()
        app = svc.create_app(":memory:", retention_seconds=self.RETENTION,
                             clock=clock)
        purge = self.require_purge(app)
        client = new_client()
        m1, m2 = new_marker(), new_marker()
        expect_204(self, app, base_payload(client=client, seq=7, minutes=m1),
                   note="内存库 t=0 入库(到期 100)")
        clock.advance(150)  # t=150
        self.assertEqual(1, purge(), "内存库独立清理应删除唯一过期行")
        expect_204(self, app, base_payload(client=client, seq=7, minutes=m2),
                   note="清理后同 seq 重投应作为新记录插入")
        clock.advance(90)  # t=240:重投行(到期 250)未到期;若首次 purge 未真删,
        # 旧行(到期 100)会在此被删并返回 1,即失败
        self.assertEqual(
            0, purge(), "返回 1 说明首次清理未真正删除或重投未被插入")
        clock.advance(10)  # t=250:重投行恰好到期
        self.assertEqual(1, purge(), "重投的行应在此到期被清理")
        fresh = svc.create_app(":memory:", retention_seconds=self.RETENTION,
                               clock=clock)
        fresh_purge = self.require_purge(fresh)
        self.assertEqual(0, fresh_purge(), "全新内存库清理应返回 0")

    def test_create_app_purges_expired_on_open(self):
        clock = FakeClock(0.0)
        svc = load_service()
        db = self.db_path()
        app1 = svc.create_app(str(db), retention_seconds=self.RETENTION,
                              clock=clock)
        self.require_purge(app1)
        c_old, c_fresh = new_client(), new_client()
        m_old, m_fresh = new_marker(), new_marker()
        expect_204(self, app1, base_payload(client=c_old, minutes=m_old),
                   note="t=0 旧数据(到期 100)")
        clock.advance(90)  # t=90
        expect_204(self, app1, base_payload(client=c_fresh, minutes=m_fresh),
                   note="t=90 新数据(到期 190)")
        clock.advance(60)  # t=150:旧数据已过期,新数据还剩 40 秒
        assert_stored(self, db, c_old, m_old)  # 重开前旧行仍物理在库
        app2 = svc.create_app(str(db), retention_seconds=self.RETENTION,
                              clock=clock)  # 打开即清理,期间没有任何 POST
        assert_not_stored(self, db, c_old, m_old)
        assert_stored(self, db, c_fresh, m_fresh)
        expect_204(self, app2, base_payload(client=new_client()),
                   note="打开清理后仍可正常接收")

    def test_report_filters_expired_rows_and_stays_readonly(self):
        # 不依赖增补:report 过滤与只读行为当前实现即应满足。
        clock = FakeClock(0.0)
        app, db = self.make_timed_app(clock)
        c_a, c_b = new_client(), new_client()
        m_a, m_b = new_marker(), new_marker()
        expect_204(self, app, base_payload(client=c_a, minutes=m_a),
                   note="A t=0 入库(到期 100)")
        clock.advance(50)  # t=50
        expect_204(self, app, base_payload(client=c_b, minutes=m_b),
                   note="B t=50 入库(到期 150)")
        clock.advance(49)  # t=99:两行都未到期
        text_fresh = load_service().build_report_text(str(db), clock=clock)
        self.assertIn(f"游玩分钟合计: {m_a + m_b}", text_fresh)
        self.assertIn("参与随机编号数: 2", text_fresh)
        clock.advance(1)  # t=100:A 恰好到期(expires_at <= now 即过滤)
        text_edge = load_service().build_report_text(str(db), clock=clock)
        self.assertIn(f"游玩分钟合计: {m_b}", text_edge,
                      "report 过期口径:到期行立即不再统计")
        self.assertNotIn(str(m_a), text_edge)
        clock.advance(20)  # t=120:只剩 B
        text_mid = load_service().build_report_text(str(db), clock=clock)
        self.assertIn(f"游玩分钟合计: {m_b}", text_mid)
        self.assertIn("参与随机编号数: 1", text_mid)
        self.assertNotIn(str(m_a), text_mid)
        for client in (c_a, c_b):
            self.assertNotIn(client, text_mid, "report 不得输出随机编号")
        clock.advance(30)  # t=150:全部到期
        before = dump_db_text(db)
        assert_stored(self, db, c_a, m_a)  # 过期行仍物理在库,由 report 主动过滤
        text_empty = load_service().build_report_text(str(db), clock=clock)
        self.assertIn("暂无未过期的试玩统计记录", text_empty)
        self.assertEqual(before, dump_db_text(db),
                         "report 只读打开,不得修改或顺带清理库内容")

    def test_report_cli_filters_expired_rows_end_to_end(self):
        # 不依赖增补:真实系统时钟 + 短 TTL 的 CLI 端到端过滤。
        svc = load_service()
        db = self.db_path("cli_report.sqlite")
        retention = 12.0
        app = svc.create_app(str(db), retention_seconds=retention)
        c_a, c_b = new_client(), new_client()
        m_a, m_b = new_marker(), new_marker()
        expect_204(self, app, base_payload(client=c_a, minutes=m_a),
                   note="A 入库(约 12 秒后到期)")
        time.sleep(8.0)  # A 剩约 4 秒寿命
        expect_204(self, app, base_payload(client=c_b, minutes=m_b),
                   note="B 晚 8 秒入库(约 20 秒后到期)")
        time.sleep(5.5)  # 共约 13.5 秒:A 已过期约 1.5 秒,B 还剩约 6.5 秒
        proc = self.run_report(db)
        out = proc.stdout.decode("utf-8", "replace")
        err = proc.stderr.decode("utf-8", "replace")
        self.assertEqual(
            0, proc.returncode,
            f"CLI report 应正常退出;stderr:\n{err}\nstdout:\n{out}")
        self.assertNotIn("Traceback", out + err)
        self.assertIn(f"游玩分钟合计: {m_b}", out,
                      "CLI report 应只统计未过期的 B")
        self.assertNotIn(str(m_a), out, "CLI report 应过滤已过期的 A")
        for client in (c_a, c_b):
            self.assertNotIn(client, out, "CLI report 不得输出随机编号")


if __name__ == "__main__":
    unittest.main(verbosity=2)
