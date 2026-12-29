from __future__ import annotations

import json
import re
from dataclasses import dataclass
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Iterable
from urllib.parse import urlsplit

from . import store
from .contract import (
    ConflictError,
    MAX_REVISION,
    MAX_REQUEST_BYTES,
    PayloadTooLargeError,
    ServiceUnavailableError,
    StorageError,
    UnauthorizedError,
    ValidationError,
    canonical_origin,
    parse_authorization,
    validate_base_path,
)

_SAVE_ROUTE_RE = re.compile(r"/v1/(daily|story)\Z")
_HISTORY_ROUTE_RE = re.compile(r"/v1/(daily|story)/history\Z")
_REVISION_ROUTE_RE = re.compile(r"/v1/(daily|story)/([1-9][0-9]{0,18})\Z")
_CONTENT_LENGTH_RE = re.compile(r"[0-9]{1,10}\Z")
_ALLOWED_REQUEST_HEADERS = frozenset({"authorization", "content-type"})
_ALLOWED_CORS_METHODS = ("GET", "PUT", "OPTIONS")
_ALLOWED_CORS_HEADERS = ("Authorization", "Content-Type")


@dataclass(frozen=True)
class ServerConfig:
    db_path: Path
    base_path: str
    cors_origins: frozenset[str]
    public_origin: str | None
    request_timeout: float = 15.0


@dataclass(frozen=True)
class Route:
    kind: str
    slot: str
    revision: int | None
    allowed_methods: frozenset[str]


class _DuplicateKey(ValueError):
    pass


def _reject_constant(value: str):
    raise ValueError(f"invalid JSON constant: {value}")


def _no_duplicate_keys(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise _DuplicateKey(key)
        obj[key] = value
    return obj


def parse_json_object(raw: bytes) -> dict:
    try:
        text = raw.decode("utf-8", "strict")
        data = json.loads(
            text,
            object_pairs_hook=_no_duplicate_keys,
            parse_constant=_reject_constant,
        )
    except (UnicodeDecodeError, json.JSONDecodeError, ValueError, TypeError, RecursionError) as exc:
        raise ValidationError("invalid JSON body") from exc
    if type(data) is not dict:
        raise ValidationError("JSON body must be an object")
    return data


class CloudSaveHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 64

    def __init__(self, address, handler, config: ServerConfig):
        self.config = config
        super().__init__(address, handler)

    def handle_error(self, request, client_address) -> None:
        return


class CloudSaveHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "CloudSave"
    sys_version = ""
    server: CloudSaveHTTPServer

    def setup(self) -> None:
        super().setup()
        self.connection.settimeout(self.server.config.request_timeout)
        self._responded = False

    def version_string(self) -> str:
        return self.server_version

    def handle_one_request(self) -> None:
        self._responded = False
        super().handle_one_request()

    def log_message(self, format, *args) -> None:
        return

    def log_request(self, code="-", size="-") -> None:
        return

    def log_error(self, format, *args) -> None:
        return

    def send_error(self, code, message=None, explain=None) -> None:
        if self._responded:
            return
        self.close_connection = True
        try:
            self._send_json(code, {"error": "bad_request"}, close=True)
        except OSError:
            self.close_connection = True

    def handle_expect_100(self) -> bool:
        values = self.headers.get_all("Content-Length", [])
        if not values:
            self._send_json(411, {"error": "length_required"}, close=True)
            return False
        if len(values) != 1 or _CONTENT_LENGTH_RE.fullmatch(values[0]) is None:
            self._send_json(400, {"error": "bad_request"}, close=True)
            return False
        if int(values[0]) > MAX_REQUEST_BYTES:
            self._send_json(413, {"error": "payload_too_large"}, close=True)
            return False
        self.send_response_only(100)
        self.end_headers()
        return True

    def do_GET(self) -> None:
        self._safe_dispatch("GET")

    def do_PUT(self) -> None:
        self._safe_dispatch("PUT")

    def do_OPTIONS(self) -> None:
        self._safe_dispatch("OPTIONS")

    def do_POST(self) -> None:
        self._safe_dispatch("POST")

    def do_DELETE(self) -> None:
        self._safe_dispatch("DELETE")

    def do_PATCH(self) -> None:
        self._safe_dispatch("PATCH")

    def do_HEAD(self) -> None:
        self._safe_dispatch("HEAD")

    def _safe_dispatch(self, method: str) -> None:
        try:
            self._dispatch(method)
        except (BrokenPipeError, ConnectionResetError, TimeoutError):
            self.close_connection = True
        except Exception:
            self.close_connection = True
            if not self._responded:
                try:
                    self._send_json(500, {"error": "internal_error"}, close=True)
                except OSError:
                    pass

    def _dispatch(self, method: str) -> None:
        parsed = self._split_target()
        if parsed is None:
            self._send_json(400, {"error": "bad_request"}, close=True)
            return
        path, has_query, in_scope = parsed

        origin_header = self._cors_origin()
        if origin_header is False:
            self._send_json(403, {"error": "origin_not_allowed"}, close=True)
            return
        if origin_header is not None and not self._origin_allowed(origin_header):
            self._send_json(403, {"error": "origin_not_allowed"}, close=True)
            return

        route = None if has_query or not in_scope else self._parse_route(path)
        if method == "OPTIONS":
            self._handle_options(route, origin_header)
            return
        if route is None:
            self._send_json(404, {"error": "not_found"}, origin=origin_header)
            return
        if method not in route.allowed_methods:
            extra = [("Allow", self._allow_header(route.allowed_methods))]
            self._send_json(
                405,
                {"error": "method_not_allowed"},
                origin=origin_header,
                extra_headers=extra,
            )
            return

        auth_headers = self.headers.get_all("Authorization", [])
        token = parse_authorization(auth_headers[0]) if len(auth_headers) == 1 else None
        if token is None:
            self._unauthorized(origin_header, close=method == "PUT")
            return
        try:
            account_id = store.authenticate_sync_code(self.server.config.db_path, token)
        except ServiceUnavailableError:
            self._send_json(
                503, {"error": "service_unavailable"}, origin=origin_header
            )
            return
        except StorageError:
            self._send_json(500, {"error": "internal_error"}, origin=origin_header)
            return
        if account_id is None:
            self._unauthorized(origin_header, close=method == "PUT")
            return

        if method == "GET":
            self._handle_get(route, token, origin_header)
        else:
            self._handle_put(route, token, origin_header)

    def _split_target(self) -> tuple[str, bool, bool] | None:
        try:
            target = urlsplit(self.path)
        except ValueError:
            return None
        if target.scheme or target.netloc or target.fragment:
            return None
        path = target.path
        base_path = self.server.config.base_path
        if base_path:
            if not path.startswith(base_path + "/"):
                return path, bool(target.query), False
            path = path[len(base_path):]
        return path, bool(target.query), True

    def _parse_route(self, path: str) -> Route | None:
        match = _SAVE_ROUTE_RE.fullmatch(path)
        if match is not None:
            return Route("save", match.group(1), None, frozenset({"GET", "PUT"}))
        match = _HISTORY_ROUTE_RE.fullmatch(path)
        if match is not None:
            return Route("history", match.group(1), None, frozenset({"GET"}))
        match = _REVISION_ROUTE_RE.fullmatch(path)
        if match is not None:
            revision = int(match.group(2))
            if revision > MAX_REVISION:
                return None
            return Route("revision", match.group(1), revision, frozenset({"GET"}))
        return None

    def _handle_get(
        self, route: Route, token: str, origin: str | None
    ) -> None:
        self._reject_get_body(origin)
        if self._responded:
            return
        try:
            if route.kind == "save":
                version = store.get_save(
                    self.server.config.db_path, token, route.slot
                )
            elif route.kind == "history":
                versions = store.get_history(
                    self.server.config.db_path, token, route.slot
                )
                self._send_json(200, {"versions": versions}, origin=origin)
                return
            else:
                version = store.get_revision(
                    self.server.config.db_path, token, route.slot, route.revision
                )
        except UnauthorizedError:
            self._unauthorized(origin)
            return
        except ServiceUnavailableError:
            self._send_json(503, {"error": "service_unavailable"}, origin=origin)
            return
        except StorageError:
            self._send_json(500, {"error": "internal_error"}, origin=origin)
            return
        if version is None:
            self._send_json(404, {"error": "not_found"}, origin=origin)
        else:
            self._send_json(200, version, origin=origin)

    def _handle_put(
        self, route: Route, token: str, origin: str | None
    ) -> None:
        if not self._valid_json_content_type():
            self._send_json(
                415, {"error": "unsupported_media_type"}, origin=origin, close=True
            )
            return
        if self.headers.get("Transfer-Encoding") is not None:
            self._send_json(400, {"error": "bad_request"}, origin=origin, close=True)
            return
        content_encoding = self.headers.get("Content-Encoding")
        if content_encoding is not None and content_encoding.strip().lower() != "identity":
            self._send_json(
                415, {"error": "unsupported_media_type"}, origin=origin, close=True
            )
            return
        length = self._content_length(close_on_error=True, origin=origin)
        if length is None or self._responded:
            return
        try:
            raw_body = self.rfile.read(length)
        except TimeoutError:
            self._send_json(408, {"error": "request_timeout"}, origin=origin, close=True)
            return
        if len(raw_body) != length:
            self._send_json(400, {"error": "bad_request"}, origin=origin, close=True)
            return
        try:
            data = parse_json_object(raw_body)
        except ValidationError:
            self._send_json(400, {"error": "bad_request"}, origin=origin)
            return
        if frozenset(data) != frozenset({"base_revision", "payload", "sha256"}):
            self._send_json(400, {"error": "bad_request"}, origin=origin)
            return
        try:
            saved = store.put_save(
                self.server.config.db_path,
                token,
                route.slot,
                data["base_revision"],
                data["payload"],
                data["sha256"],
            )
        except UnauthorizedError:
            self._unauthorized(origin)
            return
        except PayloadTooLargeError:
            self._send_json(413, {"error": "payload_too_large"}, origin=origin)
            return
        except ValidationError:
            self._send_json(400, {"error": "bad_request"}, origin=origin)
            return
        except ConflictError as exc:
            self._send_json(
                409,
                {
                    "error": "conflict",
                    "current_revision": exc.current_revision,
                },
                origin=origin,
            )
            return
        except ServiceUnavailableError:
            self._send_json(503, {"error": "service_unavailable"}, origin=origin)
            return
        except StorageError:
            self._send_json(500, {"error": "internal_error"}, origin=origin)
            return
        self._send_json(200, saved, origin=origin)

    def _handle_options(self, route: Route | None, origin: str | None) -> None:
        if origin is None:
            if route is None:
                self._send_json(404, {"error": "not_found"}, close=True)
            else:
                self._send_json(
                    204,
                    None,
                    extra_headers=[
                        ("Allow", self._allow_header(route.allowed_methods))
                    ],
                    close=True,
                )
            return
        if route is None:
            self._send_json(404, {"error": "not_found"})
            return
        requested_method = self.headers.get("Access-Control-Request-Method")
        if not requested_method:
            self._send_json(400, {"error": "bad_request"})
            return
        if requested_method.upper() not in route.allowed_methods:
            self._send_json(403, {"error": "cors_method_denied"})
            return
        requested_headers = self.headers.get("Access-Control-Request-Headers")
        if requested_headers:
            names = {
                item.strip().lower()
                for item in requested_headers.split(",")
                if item.strip()
            }
            if not names <= _ALLOWED_REQUEST_HEADERS:
                self._send_json(403, {"error": "cors_header_denied"})
                return
        self._send_json(
            204,
            None,
            origin=origin,
            extra_headers=[
                ("Access-Control-Allow-Methods", ", ".join(_ALLOWED_CORS_METHODS)),
                ("Access-Control-Allow-Headers", ", ".join(_ALLOWED_CORS_HEADERS)),
                ("Access-Control-Max-Age", "600"),
            ],
        )

    def _cors_origin(self) -> str | None | bool:
        origin_headers = self.headers.get_all("Origin", [])
        if not origin_headers:
            return None
        if len(origin_headers) != 1:
            return False
        return origin_headers[0]

    def _origin_allowed(self, origin: str) -> bool:
        try:
            canonical = canonical_origin(origin)
        except ValidationError:
            return False
        config = self.server.config
        if canonical in config.cors_origins:
            return True
        if config.public_origin is not None and canonical == config.public_origin:
            return True
        host_headers = self.headers.get_all("Host", [])
        if len(host_headers) == 1:
            try:
                return canonical == canonical_origin(f"http://{host_headers[0]}")
            except ValidationError:
                return False
        return False

    def _valid_json_content_type(self) -> bool:
        values = self.headers.get_all("Content-Type", [])
        if len(values) != 1:
            return False
        parts = [part.strip() for part in values[0].split(";")]
        if not parts or parts[0].lower() != "application/json":
            return False
        for parameter in parts[1:]:
            name, separator, value = parameter.partition("=")
            if (
                not separator
                or name.strip().lower() != "charset"
                or value.strip().strip('"').lower() != "utf-8"
            ):
                return False
        return True

    def _content_length(
        self, *, close_on_error: bool, origin: str | None = None
    ) -> int | None:
        values = self.headers.get_all("Content-Length", [])
        if not values:
            self._send_json(
                411,
                {"error": "length_required"},
                origin=origin,
                close=close_on_error,
            )
            return None
        if len(values) != 1 or _CONTENT_LENGTH_RE.fullmatch(values[0]) is None:
            self._send_json(
                400,
                {"error": "bad_request"},
                origin=origin,
                close=close_on_error,
            )
            return None
        length = int(values[0])
        if length > MAX_REQUEST_BYTES:
            self._send_json(
                413,
                {"error": "payload_too_large"},
                origin=origin,
                close=close_on_error,
            )
            return None
        return length

    def _reject_get_body(self, origin: str | None) -> None:
        if self.headers.get("Transfer-Encoding") is not None:
            self._send_json(400, {"error": "bad_request"}, origin=origin, close=True)
            return
        values = self.headers.get_all("Content-Length", [])
        if values and (len(values) != 1 or values[0] != "0"):
            self._send_json(400, {"error": "bad_request"}, origin=origin, close=True)

    def _unauthorized(self, origin: str | None, *, close: bool = False) -> None:
        self._send_json(
            401,
            {"error": "unauthorized"},
            origin=origin,
            extra_headers=[("WWW-Authenticate", "Bearer")],
            close=close,
        )

    def _allow_header(self, methods: frozenset[str]) -> str:
        order = ("GET", "PUT", "OPTIONS")
        names = [name for name in order if name in methods or name == "OPTIONS"]
        return ", ".join(names)

    def _send_json(
        self,
        status: int,
        payload: dict | None,
        *,
        origin: str | None = None,
        extra_headers: Iterable[tuple[str, str]] = (),
        close: bool = False,
    ) -> None:
        if self._responded:
            return
        self._responded = True
        if close:
            self.close_connection = True
        body = b""
        if payload is not None:
            body = json.dumps(
                payload,
                ensure_ascii=True,
                separators=(",", ":"),
            ).encode("utf-8")
        self.send_response(status)
        if payload is not None:
            self.send_header("Content-Type", "application/json; charset=utf-8")
        if status != 204:
            self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Vary", "Origin")
        if origin is not None:
            self.send_header("Access-Control-Allow-Origin", origin)
        for name, value in extra_headers:
            self.send_header(name, value)
        if close:
            self.send_header("Connection", "close")
        self.end_headers()
        if self.command != "HEAD" and body:
            self.wfile.write(body)
            self.wfile.flush()


def create_server(
    db_path: str | Path,
    *,
    host: str = "127.0.0.1",
    port: int = 8787,
    base_path: str = "",
    cors_origins: Iterable[str] = (),
    public_origin: str | None = None,
) -> CloudSaveHTTPServer:
    if host != "127.0.0.1":
        raise ValidationError("本机存档服务只监听 127.0.0.1")
    if type(port) is not int or not 0 <= port <= 65535:
        raise ValidationError("port must be between 0 and 65535")
    corrected_base_path = validate_base_path(base_path)
    origins: set[str] = set()
    for origin in cors_origins:
        origins.add(canonical_origin(origin))
    public = canonical_origin(public_origin) if public_origin is not None else None
    path = Path(db_path)
    store.check_database(path)
    config = ServerConfig(
        db_path=path,
        base_path=corrected_base_path,
        cors_origins=frozenset(origins),
        public_origin=public,
    )
    return CloudSaveHTTPServer((host, port), CloudSaveHandler, config)
