from __future__ import annotations

import base64
import binascii
import hashlib
import hmac
import re
from urllib.parse import urlsplit

SLOTS = ("daily", "story")
HISTORY_LIMIT = 20
SYNC_CODE_BYTES = 32
SYNC_CODE_LENGTH = 64
MAX_SAVE_BYTES = 2 * 1024 * 1024
MAX_BASE64_CHARS = 4 * ((MAX_SAVE_BYTES + 2) // 3)
MAX_REQUEST_BYTES = 3 * 1024 * 1024
# Godot JSON 和网页使用双精度表示数字。超过此值的相邻修订号无法可靠区分。
MAX_REVISION = (1 << 53) - 1

_SYNC_CODE_RE = re.compile(r"[0-9a-f]{64}\Z")
_SHA256_RE = re.compile(r"[0-9a-f]{64}\Z")
_TOKEN_HASH_PREFIX = b"nobi-cloud-save-sync-code-v1\0"


class CloudSaveError(Exception):
    """云存档服务的基础异常。"""


class ValidationError(CloudSaveError, ValueError):
    """输入不符合接口限制。"""


class PayloadTooLargeError(CloudSaveError):
    """原始存档或请求体超过限制。"""


class UnauthorizedError(CloudSaveError):
    """个人同步码无效或已禁用。"""


class ConflictError(CloudSaveError):
    """提交的版本基础与当前版本不一致。"""

    def __init__(self, current_revision: int):
        super().__init__("revision conflict")
        self.current_revision = current_revision


class StorageError(CloudSaveError):
    """本地数据库不可用或结构不符合预期。"""


class ServiceUnavailableError(CloudSaveError):
    """数据库暂时繁忙，可稍后重试。"""


def is_valid_sync_code(value: object) -> bool:
    return type(value) is str and _SYNC_CODE_RE.fullmatch(value) is not None


def validate_sync_code(value: object) -> str:
    if not is_valid_sync_code(value):
        raise ValidationError("invalid sync code")
    return value  # type: ignore[return-value]


def hash_sync_code(sync_code: str) -> str:
    validate_sync_code(sync_code)
    return hashlib.sha256(
        _TOKEN_HASH_PREFIX + sync_code.encode("ascii")
    ).hexdigest()


def parse_authorization(value: object) -> str | None:
    if type(value) is not str:
        return None
    parts = value.split(" ")
    if len(parts) != 2 or parts[0].lower() != "bearer":
        return None
    if not is_valid_sync_code(parts[1]):
        return None
    return parts[1]


def validate_slot(slot: object) -> str:
    if type(slot) is not str or slot not in SLOTS:
        raise ValidationError("unsupported save slot")
    return slot


def validate_revision(value: object, *, allow_zero: bool = False) -> int:
    low = 0 if allow_zero else 1
    if type(value) is not int or not low <= value <= MAX_REVISION:
        raise ValidationError("invalid revision")
    return value


def decode_payload(payload: object, expected_sha256: object) -> tuple[bytes, str]:
    if type(payload) is not str:
        raise ValidationError("payload must be base64 text")
    try:
        encoded = payload.encode("ascii")
    except UnicodeEncodeError as exc:
        raise ValidationError("payload must be ASCII base64") from exc
    if len(encoded) > MAX_BASE64_CHARS:
        raise PayloadTooLargeError("save payload exceeds 2 MiB")
    try:
        raw = base64.b64decode(encoded, validate=True)
    except (binascii.Error, ValueError) as exc:
        raise ValidationError("invalid base64 payload") from exc
    if base64.b64encode(raw).decode("ascii") != payload:
        raise ValidationError("payload must use canonical padded base64")
    if len(raw) > MAX_SAVE_BYTES:
        raise PayloadTooLargeError("save payload exceeds 2 MiB")
    if type(expected_sha256) is not str or _SHA256_RE.fullmatch(expected_sha256) is None:
        raise ValidationError("sha256 must be 64 lowercase hex characters")
    actual = hashlib.sha256(raw).hexdigest()
    if not hmac.compare_digest(actual, expected_sha256):
        raise ValidationError("sha256 does not match payload")
    return raw, actual


def validate_base_url(base_url: object) -> str:
    if type(base_url) is not str or not base_url or base_url != base_url.strip():
        raise ValidationError("base_url must be a non-empty string")
    if any(ord(ch) < 0x21 or ord(ch) == 0x7F for ch in base_url):
        raise ValidationError("base_url contains control or whitespace characters")
    if "?" in base_url or "#" in base_url:
        raise ValidationError("base_url must not contain query or fragment")
    if base_url.endswith("/"):
        raise ValidationError("base_url must not end with /")
    try:
        parts = urlsplit(base_url)
        port = parts.port
    except ValueError as exc:
        raise ValidationError("invalid base_url") from exc
    scheme = parts.scheme.lower()
    if scheme not in ("https", "http"):
        raise ValidationError("base_url must use https or loopback http")
    if not parts.netloc or parts.username is not None or parts.password is not None:
        raise ValidationError("base_url must not contain credentials")
    if not parts.hostname:
        raise ValidationError("base_url requires a host")
    if parts.netloc.endswith(":"):
        raise ValidationError("base_url has an empty port")
    if parts.path and not parts.path.startswith("/"):
        raise ValidationError("invalid base_url path")
    if "//" in parts.path:
        raise ValidationError("base_url path must not contain empty segments")
    if any(segment in (".", "..") for segment in parts.path.split("/")):
        raise ValidationError("base_url path must not contain dot segments")
    if scheme == "http" and parts.hostname != "127.0.0.1":
        raise ValidationError("plain http base_url is only allowed for 127.0.0.1")
    return base_url


def validate_base_path(base_path: object) -> str:
    if type(base_path) is not str:
        raise ValidationError("base path must be a string")
    if base_path == "":
        return ""
    if (
        not base_path.startswith("/")
        or base_path.endswith("/")
        or "//" in base_path
        or any(ord(ch) < 0x21 or ord(ch) == 0x7F for ch in base_path)
    ):
        raise ValidationError("base path must be empty or start with a single /")
    segments = base_path.split("/")[1:]
    if not segments or any(
        not segment
        or segment in (".", "..")
        or re.fullmatch(r"[A-Za-z0-9._~-]+", segment) is None
        for segment in segments
    ):
        raise ValidationError("invalid base path segment")
    return base_path


def canonical_origin(origin: object) -> str:
    if type(origin) is not str or not origin or origin != origin.strip():
        raise ValidationError("origin must be a non-empty string")
    if any(ord(ch) < 0x21 or ord(ch) == 0x7F for ch in origin):
        raise ValidationError("origin contains control or whitespace characters")
    if "?" in origin or "#" in origin:
        raise ValidationError("origin must not contain query or fragment")
    if "*" in origin or origin.endswith("/"):
        raise ValidationError("origin must be an exact scheme, host and optional port")
    try:
        parts = urlsplit(origin)
        port = parts.port
    except ValueError as exc:
        raise ValidationError("invalid origin") from exc
    scheme = parts.scheme.lower()
    if scheme not in ("http", "https"):
        raise ValidationError("origin must use http or https")
    if parts.netloc.endswith(":"):
        raise ValidationError("origin has an empty port")
    if (
        not parts.netloc
        or not parts.hostname
        or parts.username is not None
        or parts.password is not None
        or parts.path
        or parts.query
        or parts.fragment
    ):
        raise ValidationError("origin must not contain credentials, path, query or fragment")
    host = parts.hostname.lower()
    if ":" in host:
        host = f"[{host}]"
    default_port = 443 if scheme == "https" else 80
    if port is not None and port != default_port:
        host = f"{host}:{port}"
    return f"{scheme}://{host}"
