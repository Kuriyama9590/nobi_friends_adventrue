from __future__ import annotations

import base64
import os
import secrets
import sqlite3
import time
from pathlib import Path

from .contract import (
    ConflictError,
    HISTORY_LIMIT,
    MAX_REVISION,
    ServiceUnavailableError,
    StorageError,
    UnauthorizedError,
    ValidationError,
    decode_payload,
    hash_sync_code,
    is_valid_sync_code,
    validate_revision,
    validate_slot,
    validate_sync_code,
)

SCHEMA_VERSION = "1"
BUSY_TIMEOUT_MS = 15000

_SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS cloud_save_meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS accounts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS sync_codes (
    token_hash TEXT PRIMARY KEY CHECK(length(token_hash) = 64),
    account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    disabled_at INTEGER
);

CREATE INDEX IF NOT EXISTS idx_sync_codes_account
    ON sync_codes(account_id);

CREATE TABLE IF NOT EXISTS save_versions (
    account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    slot TEXT NOT NULL CHECK(slot IN ('daily', 'story')),
    revision INTEGER NOT NULL CHECK(revision > 0),
    updated INTEGER NOT NULL,
    payload BLOB NOT NULL,
    sha256 TEXT NOT NULL CHECK(length(sha256) = 64),
    PRIMARY KEY (account_id, slot, revision)
);
"""


def _now(now: int | None) -> int:
    return int(time.time()) if now is None else int(now)


def _connect(db_path: str | os.PathLike[str]) -> sqlite3.Connection:
    path = Path(db_path)
    if not str(path):
        raise StorageError("database path is empty")
    try:
        conn = sqlite3.connect(
            str(path),
            timeout=BUSY_TIMEOUT_MS / 1000.0,
            isolation_level=None,
        )
    except sqlite3.Error as exc:
        raise StorageError("cannot open database") from exc
    conn.row_factory = sqlite3.Row
    try:
        conn.execute("PRAGMA foreign_keys = ON")
        conn.execute(f"PRAGMA busy_timeout = {BUSY_TIMEOUT_MS}")
    except sqlite3.Error as exc:
        conn.close()
        raise StorageError("cannot configure database connection") from exc
    return conn


def _assert_initialized(conn: sqlite3.Connection) -> None:
    try:
        row = conn.execute(
            "SELECT value FROM cloud_save_meta WHERE key = 'schema_version'"
        ).fetchone()
    except sqlite3.Error as exc:
        if _is_busy(exc):
            raise ServiceUnavailableError("database is busy") from exc
        raise StorageError("database is not initialized; run init first") from exc
    if row is None or row["value"] != SCHEMA_VERSION:
        raise StorageError("unsupported cloud save database schema")


def init_database(db_path: str | os.PathLike[str]) -> Path:
    path = Path(db_path)
    parent = path.parent
    if str(parent) not in ("", "."):
        parent.mkdir(parents=True, exist_ok=True)
    existed = path.exists()
    conn = _connect(path)
    try:
        conn.execute("PRAGMA journal_mode = WAL")
        conn.execute("PRAGMA synchronous = FULL")
        conn.executescript(_SCHEMA_SQL)
        conn.execute("BEGIN IMMEDIATE")
        existing = conn.execute(
            "SELECT value FROM cloud_save_meta WHERE key = 'schema_version'"
        ).fetchone()
        if existing is not None and existing["value"] != SCHEMA_VERSION:
            raise StorageError("unsupported cloud save database schema")
        conn.execute(
            "INSERT INTO cloud_save_meta(key, value) VALUES('schema_version', ?) "
            "ON CONFLICT(key) DO NOTHING",
            (SCHEMA_VERSION,),
        )
        conn.execute("PRAGMA user_version = 1")
        conn.execute("COMMIT")
    except StorageError:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        raise
    except (sqlite3.Error, OSError) as exc:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        raise StorageError("cannot initialize database") from exc
    finally:
        conn.close()
    if not existed and os.name == "posix":
        try:
            path.chmod(0o600)
        except OSError:
            pass
    return path


def check_database(db_path: str | os.PathLike[str]) -> None:
    conn = _connect(db_path)
    try:
        _assert_initialized(conn)
    finally:
        conn.close()


def _account_for_token(conn: sqlite3.Connection, token: object) -> int | None:
    if not is_valid_sync_code(token):
        return None
    token_hash = hash_sync_code(token)  # type: ignore[arg-type]
    row = conn.execute(
        "SELECT account_id FROM sync_codes "
        "WHERE token_hash = ? AND disabled_at IS NULL",
        (token_hash,),
    ).fetchone()
    return None if row is None else int(row["account_id"])


def authenticate_sync_code(
    db_path: str | os.PathLike[str], token: object
) -> int | None:
    if not is_valid_sync_code(token):
        return None
    conn = _connect(db_path)
    try:
        _assert_initialized(conn)
        return _account_for_token(conn, token)
    except sqlite3.Error as exc:
        if _is_busy(exc):
            raise ServiceUnavailableError("database is busy") from exc
        raise StorageError("database read failed") from exc
    finally:
        conn.close()


def issue_sync_code(
    db_path: str | os.PathLike[str],
    *,
    account_id: int | None = None,
    now: int | None = None,
) -> dict[str, int | str]:
    if account_id is not None and (
        type(account_id) is not int or account_id < 1 or account_id > MAX_REVISION
    ):
        raise ValidationError("invalid account id")
    created_at = _now(now)
    conn = _connect(db_path)
    try:
        _assert_initialized(conn)
        conn.execute("BEGIN IMMEDIATE")
        if account_id is None:
            cursor = conn.execute(
                "INSERT INTO accounts(created_at) VALUES(?)",
                (created_at,),
            )
            actual_account_id = int(cursor.lastrowid)
        else:
            row = conn.execute(
                "SELECT 1 FROM accounts WHERE id = ?",
                (account_id,),
            ).fetchone()
            if row is None:
                raise ValidationError("account does not exist")
            actual_account_id = account_id
        token = secrets.token_hex(32)
        conn.execute(
            "INSERT INTO sync_codes(token_hash, account_id, created_at) "
            "VALUES(?, ?, ?)",
            (hash_sync_code(token), actual_account_id, created_at),
        )
        conn.execute("COMMIT")
    except sqlite3.Error as exc:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        if _is_busy(exc):
            raise ServiceUnavailableError("database is busy") from exc
        raise StorageError("database write failed") from exc
    except Exception:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        raise
    finally:
        conn.close()
    return {
        "account_id": actual_account_id,
        "sync_code": token,
        "created_at": created_at,
    }


def revoke_sync_code(
    db_path: str | os.PathLike[str],
    token: object,
    *,
    now: int | None = None,
) -> bool:
    sync_code = validate_sync_code(token)
    disabled_at = _now(now)
    conn = _connect(db_path)
    try:
        _assert_initialized(conn)
        conn.execute("BEGIN IMMEDIATE")
        cursor = conn.execute(
            "UPDATE sync_codes SET disabled_at = ? "
            "WHERE token_hash = ? AND disabled_at IS NULL",
            (disabled_at, hash_sync_code(sync_code)),
        )
        changed = cursor.rowcount > 0
        conn.execute("COMMIT")
        return changed
    except sqlite3.Error as exc:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        if _is_busy(exc):
            raise ServiceUnavailableError("database is busy") from exc
        raise StorageError("database write failed") from exc
    except Exception:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        raise
    finally:
        conn.close()


def revoke_account_sync_codes(
    db_path: str | os.PathLike[str],
    account_id: object,
    *,
    now: int | None = None,
) -> int:
    if type(account_id) is not int or account_id < 1 or account_id > MAX_REVISION:
        raise ValidationError("invalid account id")
    disabled_at = _now(now)
    conn = _connect(db_path)
    try:
        _assert_initialized(conn)
        conn.execute("BEGIN IMMEDIATE")
        cursor = conn.execute(
            "UPDATE sync_codes SET disabled_at = ? "
            "WHERE account_id = ? AND disabled_at IS NULL",
            (disabled_at, account_id),
        )
        changed = int(cursor.rowcount)
        conn.execute("COMMIT")
        return changed
    except sqlite3.Error as exc:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        if _is_busy(exc):
            raise ServiceUnavailableError("database is busy") from exc
        raise StorageError("database write failed") from exc
    except Exception:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        raise
    finally:
        conn.close()


def _read_version_row(row: sqlite3.Row) -> dict[str, int | str]:
    payload = base64.b64encode(bytes(row["payload"])).decode("ascii")
    return {
        "revision": int(row["revision"]),
        "updated": int(row["updated"]),
        "payload": payload,
        "sha256": str(row["sha256"]),
    }


def _with_authenticated_read(db_path, token, callback):
    if not is_valid_sync_code(token):
        raise UnauthorizedError("invalid or disabled sync code")
    conn = _connect(db_path)
    try:
        _assert_initialized(conn)
        account_id = _account_for_token(conn, token)
        if account_id is None:
            raise UnauthorizedError("invalid or disabled sync code")
        return callback(conn, account_id)
    except sqlite3.Error as exc:
        if _is_busy(exc):
            raise ServiceUnavailableError("database is busy") from exc
        raise StorageError("database read failed") from exc
    finally:
        conn.close()


def get_save(
    db_path: str | os.PathLike[str], token: object, slot: object
) -> dict[str, int | str] | None:
    valid_slot = validate_slot(slot)

    def read(conn: sqlite3.Connection, account_id: int):
        row = conn.execute(
            "SELECT revision, updated, payload, sha256 FROM save_versions "
            "WHERE account_id = ? AND slot = ? "
            "ORDER BY revision DESC LIMIT 1",
            (account_id, valid_slot),
        ).fetchone()
        return None if row is None else _read_version_row(row)

    return _with_authenticated_read(db_path, token, read)


def get_history(
    db_path: str | os.PathLike[str], token: object, slot: object
) -> list[dict[str, int | str]]:
    valid_slot = validate_slot(slot)

    def read(conn: sqlite3.Connection, account_id: int):
        rows = conn.execute(
            "SELECT revision, updated, sha256 FROM save_versions "
            "WHERE account_id = ? AND slot = ? "
            "ORDER BY revision DESC LIMIT ?",
            (account_id, valid_slot, HISTORY_LIMIT),
        ).fetchall()
        return [
            {
                "revision": int(row["revision"]),
                "updated": int(row["updated"]),
                "sha256": str(row["sha256"]),
            }
            for row in rows
        ]

    return _with_authenticated_read(db_path, token, read)


def get_revision(
    db_path: str | os.PathLike[str],
    token: object,
    slot: object,
    revision: object,
) -> dict[str, int | str] | None:
    valid_slot = validate_slot(slot)
    valid_revision = validate_revision(revision)

    def read(conn: sqlite3.Connection, account_id: int):
        row = conn.execute(
            "SELECT revision, updated, payload, sha256 FROM save_versions "
            "WHERE account_id = ? AND slot = ? AND revision = ?",
            (account_id, valid_slot, valid_revision),
        ).fetchone()
        return None if row is None else _read_version_row(row)

    return _with_authenticated_read(db_path, token, read)


def put_save(
    db_path: str | os.PathLike[str],
    token: object,
    slot: object,
    base_revision: object,
    payload: object,
    sha256: object,
    *,
    now: int | None = None,
) -> dict[str, int | str]:
    if not is_valid_sync_code(token):
        raise UnauthorizedError("invalid or disabled sync code")
    conn = _connect(db_path)
    try:
        _assert_initialized(conn)
        conn.execute("BEGIN IMMEDIATE")
        account_id = _account_for_token(conn, token)
        if account_id is None:
            raise UnauthorizedError("invalid or disabled sync code")
        valid_slot = validate_slot(slot)
        base = validate_revision(base_revision, allow_zero=True)
        raw_payload, valid_sha256 = decode_payload(payload, sha256)
        row = conn.execute(
            "SELECT revision FROM save_versions "
            "WHERE account_id = ? AND slot = ? "
            "ORDER BY revision DESC LIMIT 1",
            (account_id, valid_slot),
        ).fetchone()
        current_revision = 0 if row is None else int(row["revision"])
        if base != current_revision:
            raise ConflictError(current_revision)
        revision = current_revision + 1
        if revision > MAX_REVISION:
            raise ConflictError(current_revision)
        updated = _now(now)
        conn.execute(
            "INSERT INTO save_versions"
            "(account_id, slot, revision, updated, payload, sha256) "
            "VALUES(?, ?, ?, ?, ?, ?)",
            (
                account_id,
                valid_slot,
                revision,
                updated,
                sqlite3.Binary(raw_payload),
                valid_sha256,
            ),
        )
        conn.execute(
            "DELETE FROM save_versions "
            "WHERE account_id = ? AND slot = ? AND revision NOT IN ("
            "SELECT revision FROM save_versions "
            "WHERE account_id = ? AND slot = ? "
            "ORDER BY revision DESC LIMIT ?)",
            (
                account_id,
                valid_slot,
                account_id,
                valid_slot,
                HISTORY_LIMIT,
            ),
        )
        conn.execute("COMMIT")
        return {
            "revision": revision,
            "updated": updated,
            "sha256": valid_sha256,
        }
    except sqlite3.Error as exc:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        if _is_busy(exc):
            raise ServiceUnavailableError("database is busy") from exc
        raise StorageError("database write failed") from exc
    except Exception:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        raise
    finally:
        conn.close()


def _is_busy(exc: sqlite3.Error) -> bool:
    message = str(exc).lower()
    return "locked" in message or "busy" in message
