# -*- coding: utf-8 -*-
"""安全 ZIP 选择性恢复（Python 标准库，只读匹配成员，仅补缺失资产）。

``restore(root, archive, entries)`` 的约定：

- ``root``：仓库根目录，只允许写入以下白名单路径：
  * ``music/`` 下的 ``.mp3``、``.wav``；
  * ``game/builds/`` 下的 ``.png``、``.jpg``、``.gif``；
  * ``参考资料/`` 下的非可执行图片和文档（扩展名白名单，含参考用的
    ``.jpg``、``.png``、``.gif``、``.html``、``.txt``、``.json``、``.csv``，
    排除脚本、可执行文件和宏文档）。
- ``archive``：ZIP 文件；匹配成员的名称必须与 ``entry["path"]`` 完全一致。
- ``entries``：清单条目列表，每项为 dict，至少包含 ``path``（仓库相对 POSIX
  路径，ZIP 内同名）、``sha256``（64 位十六进制）和 ``size``（非负整数）。

安全与行为约束：

- 严格拒绝越界/绝对路径、反斜杠、ADS（冒号）、控制字符、Windows 保留名、
  大小写重名、ZIP 成员重名、符号链接/重解析点、非普通文件和加密成员。
- 先校验全部请求条目及 ZIP 成员内容（完整 SHA-256 和大小），再仅写入缺失文件；
  已有内容不同的原件抛 ``ValueError`` 冲突且不覆盖，已有相同文件保持不动。
- 只打开与清单匹配的 ZIP 成员，包内其余成员忽略。
- 写入时在目标同目录创建临时文件，复核完整哈希和大小后原子替换；失败时清理临时文件。
- 预期失败抛 ``ValueError``（输入、清单、ZIP、冲突）或 ``OSError``（文件系统）。

返回值：本次新写入的仓库相对路径列表（按路径排序）；已存在且一致的文件不计入。
"""

from __future__ import annotations

import hashlib
import os
import re
import stat
import tempfile
import unicodedata
import zipfile
from collections.abc import Mapping
from pathlib import Path

_CHUNK = 1024 * 1024
_SHA256_RE = re.compile(r"[0-9a-fA-F]{64}")

_MUSIC_EXTS = {".mp3", ".wav"}
_BUILD_EXTS = {".png", ".jpg", ".gif"}
_REF_IMAGE_EXTS = {
    ".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp",
    ".tif", ".tiff", ".avif", ".heic", ".heif",
}
_REF_DOC_EXTS = {
    ".md", ".markdown", ".txt", ".rst", ".csv", ".tsv", ".json",
    ".html", ".htm", ".pdf", ".doc", ".docx", ".xls", ".xlsx",
    ".ppt", ".pptx", ".odt", ".ods", ".odp", ".rtf", ".epub",
}
_WINDOWS_RESERVED = {
    "CON", "PRN", "AUX", "NUL",
    *(f"COM{i}" for i in range(1, 10)),
    *(f"LPT{i}" for i in range(1, 10)),
}
_INVALID_NAME_CHARS = set('<>:"|?*\\')


def _is_link_or_reparse(st: os.stat_result) -> bool:
    if stat.S_ISLNK(st.st_mode):
        return True
    attrs = getattr(st, "st_file_attributes", 0)
    flag = getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0)
    return bool(attrs & flag)


def _lstat_optional(path: Path) -> os.stat_result | None:
    try:
        return os.lstat(path)
    except FileNotFoundError:
        return None


def _case_key(name: str) -> str:
    return unicodedata.normalize("NFC", name).casefold()


def _allowed_extension(rel: str) -> bool:
    suffix = os.path.splitext(rel)[1].lower()
    if rel.startswith("music/"):
        return suffix in _MUSIC_EXTS
    if rel.startswith("game/builds/"):
        return suffix in _BUILD_EXTS
    if rel.startswith("参考资料/"):
        return suffix in _REF_IMAGE_EXTS or suffix in _REF_DOC_EXTS
    return False


def _validate_path(path: object) -> str:
    if not isinstance(path, str) or not path:
        raise ValueError("清单 path 必须是非空字符串")
    if path != path.strip():
        raise ValueError(f"清单 path 含首尾空白: {path!r}")
    if "\\" in path or path.startswith("/"):
        raise ValueError(f"清单 path 含反斜杠或为绝对路径: {path!r}")
    if path.endswith("/"):
        raise ValueError(f"清单 path 不能以斜杠结尾: {path!r}")
    parts = path.split("/")
    for part in parts:
        if not part or part in {".", ".."}:
            raise ValueError(f"清单 path 含空段或越界段: {path!r}")
        if len(part) > 255:
            raise ValueError(f"清单 path 文件名过长: {path!r}")
        if part != part.rstrip(" ."):
            raise ValueError(f"清单 path 含尾随点或空格: {path!r}")
        if any(ord(ch) < 32 or ord(ch) == 127 for ch in part):
            raise ValueError(f"清单 path 含控制字符: {path!r}")
        if any(ch in _INVALID_NAME_CHARS for ch in part):
            raise ValueError(f"清单 path 含非法字符或 ADS: {path!r}")
        stem = part.split(".", 1)[0].rstrip(" ").upper()
        if stem in _WINDOWS_RESERVED:
            raise ValueError(f"清单 path 使用 Windows 保留名: {path!r}")
    if not _allowed_extension(path):
        raise ValueError(f"清单 path 不在允许的资产范围和扩展名内: {path!r}")
    return path


def _validate_entries(entries: object) -> list[dict]:
    if not isinstance(entries, (list, tuple)):
        raise ValueError("entries 必须是 list[dict]")
    result: list[dict] = []
    seen: set[str] = set()
    for index, item in enumerate(entries):
        if not isinstance(item, Mapping):
            raise ValueError(f"entries[{index}] 不是 dict")
        try:
            raw_path = item["path"]
            raw_sha = item["sha256"]
            raw_size = item["size"]
        except KeyError as exc:
            raise ValueError(f"entries[{index}] 缺少字段: {exc}") from exc
        path = _validate_path(raw_path)
        if not isinstance(raw_sha, str) or not _SHA256_RE.fullmatch(raw_sha):
            raise ValueError(f"entries[{index}].sha256 不是 64 位十六进制")
        if not isinstance(raw_size, int) or isinstance(raw_size, bool) or raw_size < 0:
            raise ValueError(f"entries[{index}].size 必须是非负整数")
        key = _case_key(path)
        if key in seen:
            raise ValueError(f"entries 存在重名条目（含仅大小写不同）: {path!r}")
        seen.add(key)
        result.append({"path": path, "sha256": raw_sha.lower(), "size": raw_size})
    keys = {_case_key(item["path"]) for item in result}
    for item in result:
        parts = item["path"].split("/")
        for depth in range(1, len(parts)):
            prefix_key = _case_key("/".join(parts[:depth]))
            if prefix_key in keys:
                raise ValueError(f"entries 路径与另一文件路径重名冲突: {item['path']!r}")
    return result


def _prepare_root(root: object) -> Path:
    try:
        path = Path(root)
    except TypeError as exc:
        raise ValueError("root 必须是路径") from exc
    st = os.lstat(path)
    if _is_link_or_reparse(st):
        raise ValueError("root 是符号链接或重解析点")
    if not stat.S_ISDIR(st.st_mode):
        raise ValueError("root 不是目录")
    return path.resolve(strict=True)


def _prepare_archive(archive: object) -> Path:
    try:
        path = Path(archive)
    except TypeError as exc:
        raise ValueError("archive 必须是路径") from exc
    st = os.lstat(path)
    if _is_link_or_reparse(st):
        raise ValueError("archive 是符号链接或重解析点")
    if not stat.S_ISREG(st.st_mode):
        raise ValueError("archive 不是普通文件")
    return path.resolve(strict=True)


def _open_zip(archive: Path) -> zipfile.ZipFile:
    try:
        return zipfile.ZipFile(archive, "r")
    except OSError:
        raise
    except Exception as exc:
        raise ValueError(f"无法打开 ZIP: {exc}") from exc


def _validate_zip_info(info: zipfile.ZipInfo, path: str, size: int) -> None:
    if info.filename != path or info.is_dir() or path.endswith("/"):
        raise ValueError(f"ZIP 成员不是请求的普通文件: {path!r}")
    mode = info.external_attr >> 16
    fmt = stat.S_IFMT(mode)
    if fmt and not stat.S_ISREG(mode):
        raise ValueError(f"ZIP 成员是链接或特殊文件: {path!r}")
    if info.external_attr & 0x400:
        raise ValueError(f"ZIP 成员带重解析属性: {path!r}")
    if info.flag_bits & 0x1:
        raise ValueError(f"ZIP 成员已加密: {path!r}")
    if info.file_size != size:
        raise ValueError(f"ZIP 成员大小与清单不符: {path!r}")


def _select_members(zf: zipfile.ZipFile, entries: list[dict]):
    found: dict[str, list[zipfile.ZipInfo]] = {entry["path"]: [] for entry in entries}
    for info in zf.infolist():
        bucket = found.get(info.filename)
        if bucket is not None:
            bucket.append(info)
    selected = []
    for entry in entries:
        infos = found[entry["path"]]
        if not infos:
            raise ValueError(f"ZIP 中缺少成员: {entry['path']!r}")
        if len(infos) > 1:
            raise ValueError(f"ZIP 成员重名: {entry['path']!r}")
        info = infos[0]
        _validate_zip_info(info, entry["path"], entry["size"])
        selected.append((entry, info))
    return selected


def _case_collision(parent: Path, name: str) -> bool:
    target_key = _case_key(name)
    try:
        with os.scandir(parent) as iterator:
            for entry in iterator:
                if entry.name != name and _case_key(entry.name) == target_key:
                    return True
    except FileNotFoundError:
        return False
    return False


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        while True:
            chunk = handle.read(_CHUNK)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()


def _inspect_target(root: Path, rel: str, size: int, sha256: str) -> str:
    parts = rel.split("/")
    current = root
    for part in parts[:-1]:
        if _case_collision(current, part):
            raise ValueError(f"目标路径存在仅大小写不同的重名: {rel!r}")
        child = current / part
        st = _lstat_optional(child)
        if st is None:
            return "missing"
        if _is_link_or_reparse(st):
            raise ValueError(f"目标路径含符号链接或重解析点: {rel!r}")
        if not stat.S_ISDIR(st.st_mode):
            raise ValueError(f"目标路径父级不是目录: {rel!r}")
        current = child

    name = parts[-1]
    if _case_collision(current, name):
        raise ValueError(f"目标存在仅大小写不同的重名: {rel!r}")
    target = current / name
    st = _lstat_optional(target)
    if st is None:
        return "missing"
    if _is_link_or_reparse(st):
        raise ValueError(f"目标是符号链接或重解析点: {rel!r}")
    if not stat.S_ISREG(st.st_mode):
        raise ValueError(f"目标已存在且不是普通文件: {rel!r}")
    if st.st_size != size or _sha256_file(target) != sha256:
        raise ValueError(f"已有原件内容不同，拒绝覆盖: {rel!r}")
    return "present"


def _stream_member(zf: zipfile.ZipFile, info: zipfile.ZipInfo, size: int, sha256: str, sink=None) -> None:
    digest = hashlib.sha256()
    total = 0
    try:
        with zf.open(info, "r") as stream:
            while True:
                chunk = stream.read(_CHUNK)
                if not chunk:
                    break
                total += len(chunk)
                if total > size:
                    raise ValueError(f"ZIP 成员大小超过清单: {info.filename!r}")
                digest.update(chunk)
                if sink is not None:
                    sink.write(chunk)
    except ValueError:
        raise
    except OSError:
        raise
    except Exception as exc:
        raise ValueError(f"无法读取 ZIP 成员 {info.filename!r}: {exc}") from exc
    if total != size:
        raise ValueError(f"ZIP 成员大小不符: {info.filename!r}")
    if digest.hexdigest() != sha256:
        raise ValueError(f"ZIP 成员 SHA-256 不符: {info.filename!r}")


def _ensure_parent(root: Path, rel: str) -> tuple[Path, Path]:
    parts = rel.split("/")
    current = root
    for part in parts[:-1]:
        if _case_collision(current, part):
            raise ValueError(f"目标路径存在仅大小写不同的重名: {rel!r}")
        child = current / part
        st = _lstat_optional(child)
        if st is None:
            try:
                os.mkdir(child)
            except FileExistsError:
                pass
            st = _lstat_optional(child)
            if st is None:
                raise OSError(f"无法创建目录: {child}")
        if _is_link_or_reparse(st):
            raise ValueError(f"目标路径含符号链接或重解析点: {rel!r}")
        if not stat.S_ISDIR(st.st_mode):
            raise ValueError(f"目标路径父级不是目录: {rel!r}")
        current = child

    name = parts[-1]
    if _case_collision(current, name):
        raise ValueError(f"目标存在仅大小写不同的重名: {rel!r}")
    target = current / name
    if _lstat_optional(target) is not None:
        raise ValueError(f"目标已存在，拒绝覆盖: {rel!r}")
    return current, target


def _write_missing(root: Path, zf: zipfile.ZipFile, entry: dict, info: zipfile.ZipInfo) -> None:
    rel = entry["path"]
    parent, target = _ensure_parent(root, rel)
    fd: int | None = None
    temp_path: Path | None = None
    try:
        fd, temp_name = tempfile.mkstemp(prefix=".restore-", suffix=".tmp", dir=parent)
        temp_path = Path(temp_name)
        with os.fdopen(fd, "wb") as handle:
            fd = None
            _stream_member(zf, info, entry["size"], entry["sha256"], sink=handle)
            handle.flush()
            os.fsync(handle.fileno())
        if _lstat_optional(target) is not None or _case_collision(parent, entry["path"].split("/")[-1]):
            raise ValueError(f"目标在恢复期间出现，拒绝覆盖: {rel!r}")
        os.replace(temp_path, target)
        temp_path = None
    finally:
        if fd is not None:
            try:
                os.close(fd)
            except OSError:
                pass
        if temp_path is not None:
            try:
                os.unlink(temp_path)
            except FileNotFoundError:
                pass


def restore(root: Path, archive: Path, entries: list[dict]) -> list[str]:
    """从 ZIP 选择性恢复缺失的白名单资产；返回本次新写入的相对路径列表。"""
    root_path = _prepare_root(root)
    archive_path = _prepare_archive(archive)
    validated = _validate_entries(entries)

    with _open_zip(archive_path) as zf:
        selected = _select_members(zf, validated)
        plans = [
            (entry, info, _inspect_target(root_path, entry["path"], entry["size"], entry["sha256"]))
            for entry, info in selected
        ]
        for entry, info, _state in plans:
            _stream_member(zf, info, entry["size"], entry["sha256"])
        restored: list[str] = []
        for entry, info, state in plans:
            if state == "present":
                continue
            _write_missing(root_path, zf, entry, info)
            restored.append(entry["path"])
    return sorted(restored)
