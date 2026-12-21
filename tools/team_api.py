"""OpenChamber 本机回环接口的最小安全客户端。

只读取 ~/.config/openchamber/settings.json 中的 desktopLocalPort，
始终连接 127.0.0.1，不跟随重定向，也不使用系统代理。
"""
from __future__ import annotations

import copy
from http.client import HTTPConnection, HTTPException
import json
import math
import os
from pathlib import Path
import socket
import time
from urllib.parse import quote, urlencode

SETTINGS_RELATIVE = Path(".config") / "openchamber" / "settings.json"
LOOPBACK = "127.0.0.1"
TIMEOUT = 15.0
MODEL_KEYS = ("id", "providerID", "variant")


class TeamAPIError(ValueError):
    """参数、接口响应或创建后回读校验失败。"""


def _home_dir():
    return Path.home()


def _require_text(value, name):
    if not isinstance(value, str) or not value.strip():
        raise TeamAPIError(f"{name} 必须是非空字符串")
    return value


def _checked_model(model):
    if not isinstance(model, dict):
        raise TeamAPIError("model 必须是包含 id、providerID、variant 的字典")
    checked = {}
    for key in MODEL_KEYS:
        value = model.get(key)
        if not isinstance(value, str) or not value.strip():
            raise TeamAPIError(f"model.{key} 必须是非空字符串")
        checked[key] = value
    return checked


def _checked_sid(sid, name="会话编号"):
    if not isinstance(sid, str) or not sid or sid in (".", ".."):
        raise TeamAPIError(f"{name}无效")
    if any(ch.isspace() or ord(ch) < 32 or ord(ch) == 127 or ch in "/\\?#" for ch in sid):
        raise TeamAPIError(f"{name}无效")
    return sid


def _norm_directory(value):
    if not isinstance(value, str) or not value:
        return None
    path = Path(value)
    if not path.is_absolute():
        return None
    return os.path.normcase(os.path.normpath(str(path)))


def _same_directory(actual, expected):
    normalized = _norm_directory(actual)
    return normalized is not None and normalized == _norm_directory(str(expected))


def _decode_sse_data(payload):
    try:
        return json.loads(payload)
    except json.JSONDecodeError:
        return payload


def _error_detail(response):
    try:
        raw = response.read(300)
    except Exception:
        return ""
    if not isinstance(raw, (bytes, bytearray)) or not raw:
        return ""
    normalized = bytes(raw).decode("utf-8", errors="replace").replace("\r\n", " ")
    text = normalized.replace("\r", " ").replace("\n", " ").strip()
    return f"（{text[:200]}）" if text else ""


def _set_socket_timeout(sock, remaining):
    if sock is None:
        return
    try:
        sock.settimeout(max(remaining, 1e-6))
    except OSError:
        pass


def _set_response_timeout(response, remaining):
    fp = getattr(response, "fp", None)
    raw = getattr(fp, "raw", None)
    _set_socket_timeout(getattr(raw, "_sock", None), remaining)


class Client:
    """绑定一个仓库目录的 OpenChamber/OpenCode 会话客户端。"""

    def __init__(self, root: Path):
        if not isinstance(root, (str, os.PathLike)):
            raise TeamAPIError("仓库根目录无效")
        raw = os.fspath(root)
        if not isinstance(raw, str) or not raw.strip():
            raise TeamAPIError("仓库根目录无效")
        self.root = Path(raw).resolve()

    def _settings_file(self):
        return _home_dir() / SETTINGS_RELATIVE

    def _port(self):
        path = self._settings_file()
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeError) as exc:
            raise TeamAPIError(f"无法读取本机 OpenChamber 设置：{path}") from exc
        try:
            data = json.loads(text)
        except (json.JSONDecodeError, ValueError) as exc:
            raise TeamAPIError(f"本机 OpenChamber 设置不是有效 JSON：{path}") from exc
        if not isinstance(data, dict):
            raise TeamAPIError("本机 OpenChamber 设置格式无效")
        raw = data.get("desktopLocalPort")
        if isinstance(raw, bool):
            raise TeamAPIError("desktopLocalPort 无效")
        if isinstance(raw, int):
            port = raw
        elif isinstance(raw, str) and raw.isascii() and raw.isdigit():
            port = int(raw)
        else:
            raise TeamAPIError("desktopLocalPort 缺失或无效")
        if not 1 <= port <= 65535:
            raise TeamAPIError("desktopLocalPort 超出端口范围")
        return port

    def _api_target(self, path):
        if not isinstance(path, str) or not path:
            raise TeamAPIError("接口路径必须是非空字符串")
        if "#" in path:
            raise TeamAPIError("接口路径不能包含片段")
        if any(ord(ch) < 32 or ord(ch) == 127 or ch.isspace() or ch == "\\" for ch in path):
            raise TeamAPIError("接口路径包含非法字符")
        base, _, query = path.partition("?")
        folded = base.casefold()
        if base.startswith("/") or folded == "api" or folded.startswith("api/"):
            raise TeamAPIError("接口路径应相对 /api，且不要自带 /api 前缀")
        parts = base.split("/")
        if any(part in ("", ".", "..") for part in parts):
            raise TeamAPIError("接口路径非法")
        lower_query = query.casefold()
        if "location[directory]" in lower_query or "location%5bdirectory%5d" in lower_query:
            raise TeamAPIError("接口路径不得自带 location[directory]")
        location = urlencode({"location[directory]": str(self.root)})
        target = "/api/" + base + "?"
        if query:
            target += query + "&"
        return target + location

    def _session_path(self, sid, suffix=""):
        return "session/" + quote(_checked_sid(sid), safe="") + suffix

    def _request(self, method, target, *, body=None, accept="application/json"):
        port = self._port()
        headers = {"Accept": accept}
        payload = None
        if body is not None:
            payload = json.dumps(body, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
            headers["Content-Type"] = "application/json"
        connection = HTTPConnection(LOOPBACK, port, timeout=TIMEOUT)
        try:
            try:
                connection.request(method, target, body=payload, headers=headers)
                response = connection.getresponse()
                status = response.status
                if 300 <= status < 400:
                    raise TeamAPIError(f"拒绝重定向：{method} {target} -> HTTP {status}")
                if not 200 <= status < 300:
                    detail = _error_detail(response)
                    raise TeamAPIError(f"HTTP {status}：{method} {target}{detail}")
                try:
                    raw = response.read()
                except HTTPException as exc:
                    raise TeamAPIError(f"读取响应失败：{method} {target}") from exc
            except TeamAPIError:
                raise
            except OSError:
                raise
            except HTTPException as exc:
                raise TeamAPIError(f"HTTP 通信失败：{method} {target}：{exc}") from exc
        finally:
            connection.close()
        if not raw:
            return None
        try:
            return json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise TeamAPIError(f"接口返回不是有效 JSON：{method} {target}") from exc

    def get(self, path):
        """GET /api/<path>，返回未拆包的原始 JSON。"""
        return self._request("GET", self._api_target(path))

    def post(self, path, body=None):
        """POST /api/<path>，返回未拆包的原始 JSON。"""
        return self._request("POST", self._api_target(path), body=body)

    def patch(self, path, body=None):
        """PATCH /api/<path>，返回未拆包的原始 JSON。"""
        return self._request("PATCH", self._api_target(path), body=body)

    def health(self):
        """GET /health，返回原始 JSON。"""
        return self._request("GET", "/health")

    def get_session(self, sid):
        raw = self.get(self._session_path(sid))
        if not isinstance(raw, dict) or not isinstance(raw.get("data"), dict):
            raise TeamAPIError("会话详情缺少 data 对象")
        return raw["data"]

    def _verify_directory(self, sid, data):
        location = data.get("location")
        directory = location.get("directory") if isinstance(location, dict) else None
        if not _same_directory(directory, self.root):
            raise TeamAPIError(f"会话 {sid} 的目录与目标仓库不一致")

    def create(self, title, agent, model, parent=None):
        title = _require_text(title, "title")
        agent = _require_text(agent, "agent")
        wanted_model = _checked_model(model)
        if parent is not None:
            parent = _checked_sid(parent, "parent")
        body = {
            "title": title,
            "agent": agent,
            "model": wanted_model,
            "location": {"directory": str(self.root)},
        }
        if parent is not None:
            body["parentID"] = parent
        raw = self.post("session", body)
        if not isinstance(raw, dict):
            raise TeamAPIError("创建会话返回格式无效")
        created = raw["data"] if "data" in raw else raw
        if not isinstance(created, dict):
            raise TeamAPIError("创建会话返回格式无效")
        sid = created.get("id")
        if not isinstance(sid, str) or not sid.strip():
            raise TeamAPIError("创建会话返回缺少 id")
        sid = _checked_sid(sid, "返回的会话编号")
        data = self.get_session(sid)
        problems = []
        location = data.get("location")
        directory = location.get("directory") if isinstance(location, dict) else None
        if not _same_directory(directory, self.root):
            problems.append("目录")
        if data.get("agent") != agent:
            problems.append("模式")
        actual_model = data.get("model")
        if not isinstance(actual_model, dict) or any(
                actual_model.get(key) != wanted_model[key] for key in MODEL_KEYS):
            problems.append("模型")
        if data.get("parentID") != parent:
            problems.append("父会话")
        if problems:
            raise TeamAPIError(f"创建会话 {sid} 后回读不一致：{'、'.join(problems)}")
        return sid

    def set_state(self, sid, state):
        sid = _checked_sid(sid)
        state = _require_text(state, "state")
        data = self.get_session(sid)
        metadata = data.get("metadata")
        if metadata is None:
            metadata = {}
        if not isinstance(metadata, dict):
            raise TeamAPIError("会话 metadata 不是对象，拒绝覆盖")
        updated = copy.deepcopy(metadata)
        openchamber = updated.setdefault("openchamber", {})
        if not isinstance(openchamber, dict):
            raise TeamAPIError("metadata.openchamber 不是对象，拒绝覆盖")
        work = openchamber.setdefault("work", {})
        if not isinstance(work, dict):
            raise TeamAPIError("metadata.openchamber.work 不是对象，拒绝覆盖")
        work["state"] = state
        return self.patch(self._session_path(sid), {"metadata": updated})

    def send(self, sid, text, agent, model):
        sid = _checked_sid(sid)
        text = _require_text(text, "text")
        agent = _require_text(agent, "agent")
        wanted_model = _checked_model(model)
        data = self.get_session(sid)
        self._verify_directory(sid, data)
        if data.get("agent") != agent:
            raise TeamAPIError(f"会话 {sid} 的模式与发送要求不一致")
        self.post(self._session_path(sid, "/prompt"), {
            "agent": agent,
            "model": wanted_model,
            "text": text,
        })
        return None

    def interrupt(self, sid):
        return self.post(self._session_path(sid, "/interrupt"))

    def events(self, seconds):
        """有限时读取 /api/event，逐条产出 data 的 JSON（非 JSON 时为原文）。"""
        if isinstance(seconds, bool) or not isinstance(seconds, (int, float)):
            raise TeamAPIError("seconds 必须是有限非负数")
        try:
            budget = float(seconds)
        except OverflowError as exc:
            raise TeamAPIError("seconds 必须是有限非负数") from exc
        if not math.isfinite(budget) or budget < 0:
            raise TeamAPIError("seconds 必须是有限非负数")
        return self._events(budget)

    def _events(self, budget):
        if budget == 0:
            return
        deadline = time.monotonic() + budget
        port = self._port()
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            return
        target = self._api_target("event")
        connection = HTTPConnection(LOOPBACK, port, timeout=remaining)
        try:
            try:
                connection.request("GET", target, headers={
                    "Accept": "text/event-stream",
                    "Cache-Control": "no-cache",
                })
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    return
                _set_socket_timeout(connection.sock, remaining)
                response = connection.getresponse()
            except (TimeoutError, socket.timeout):
                return
            except OSError:
                raise
            except HTTPException as exc:
                raise TeamAPIError(f"事件流通信失败：{exc}") from exc
            status = response.status
            if 300 <= status < 400:
                raise TeamAPIError(f"拒绝重定向：GET {target} -> HTTP {status}")
            if not 200 <= status < 300:
                detail = _error_detail(response)
                raise TeamAPIError(f"HTTP {status}：GET {target}{detail}")
            data_lines = []
            while True:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    break
                _set_response_timeout(response, remaining)
                try:
                    raw = response.readline()
                except (TimeoutError, socket.timeout):
                    break
                except OSError:
                    raise
                except HTTPException as exc:
                    raise TeamAPIError(f"事件流读取失败：{exc}") from exc
                if not raw:
                    break
                line = raw.decode("utf-8", errors="replace").rstrip("\r\n")
                if line == "":
                    if data_lines:
                        yield _decode_sse_data("\n".join(data_lines))
                        data_lines = []
                    continue
                if line.startswith(":"):
                    continue
                field, sep, value = line.partition(":")
                if not sep:
                    value = ""
                elif value.startswith(" "):
                    value = value[1:]
                if field == "data":
                    data_lines.append(value)
            if data_lines:
                yield _decode_sse_data("\n".join(data_lines))
        finally:
            connection.close()
