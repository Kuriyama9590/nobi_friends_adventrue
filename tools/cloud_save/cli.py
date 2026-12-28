from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.cloud_save.contract import (
    CloudSaveError,
    StorageError,
    ValidationError,
)
from tools.cloud_save.http_server import create_server
from tools.cloud_save.store import (
    init_database,
    issue_sync_code,
    revoke_account_sync_codes,
    revoke_sync_code,
)


def _json_print(value: object) -> None:
    print(json.dumps(value, ensure_ascii=False, separators=(",", ":")))


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="cloud_save",
        description="本地回环云存档服务与离线个人同步码管理（标准库 + SQLite）",
    )
    commands = parser.add_subparsers(dest="command", required=True)

    init_parser = commands.add_parser("init", help="初始化 SQLite 数据库")
    init_parser.add_argument("--db", required=True, type=Path, help="SQLite 文件路径")
    init_parser.add_argument("--json", action="store_true", help="输出 JSON")

    issue_parser = commands.add_parser("issue", help="签发随机个人同步码")
    issue_parser.add_argument("--db", required=True, type=Path, help="SQLite 文件路径")
    issue_parser.add_argument(
        "--account-id",
        type=int,
        default=None,
        help="给已有账号追加一个个人同步码；省略则创建新账号",
    )
    issue_parser.add_argument("--json", action="store_true", help="输出 JSON")

    revoke_parser = commands.add_parser("revoke", help="禁用个人同步码或账号下全部码")
    revoke_parser.add_argument("--db", required=True, type=Path, help="SQLite 文件路径")
    target = revoke_parser.add_mutually_exclusive_group(required=True)
    target.add_argument(
        "--code",
        help="要禁用的 64 位个人同步码；传 - 从标准输入读取",
    )
    target.add_argument("--account-id", type=int, help="禁用该账号下所有有效个人码")
    revoke_parser.add_argument("--json", action="store_true", help="输出 JSON")

    serve_parser = commands.add_parser("serve", help="启动本地 HTTP 云存档服务")
    serve_parser.add_argument("--db", required=True, type=Path, help="已初始化的 SQLite 文件")
    serve_parser.add_argument("--host", default="127.0.0.1", help="监听地址，默认回环")
    serve_parser.add_argument("--port", type=int, default=8787, help="监听端口，0 为临时端口")
    serve_parser.add_argument(
        "--base-path",
        default="",
        help="服务外部路径前缀，例如 /api/saves；默认无前缀",
    )
    serve_parser.add_argument(
        "--cors-origin",
        action="append",
        default=[],
        metavar="ORIGIN",
        help="精确允许的跨源 Origin，可重复指定",
    )
    serve_parser.add_argument(
        "--public-origin",
        default=None,
        metavar="ORIGIN",
        help="反向代理后的本站 Origin，例如 https://example.org",
    )
    return parser


def _run_init(args: argparse.Namespace) -> int:
    path = init_database(args.db)
    if args.json:
        _json_print({"ok": True, "db": str(path)})
    else:
        print(f"已初始化云存档数据库: {path}")
    return 0


def _run_issue(args: argparse.Namespace) -> int:
    result = issue_sync_code(args.db, account_id=args.account_id)
    if args.json:
        _json_print(result)
    else:
        print(f"账号 ID: {result['account_id']}")
        print(f"个人同步码（仅显示一次，请安全保存）: {result['sync_code']}")
    return 0


def _run_revoke(args: argparse.Namespace) -> int:
    if args.account_id is not None:
        disabled = revoke_account_sync_codes(args.db, args.account_id)
    else:
        code = sys.stdin.readline().strip() if args.code == "-" else args.code
        disabled = int(revoke_sync_code(args.db, code))
    if args.json:
        _json_print({"ok": True, "disabled": disabled})
    elif args.account_id is not None:
        print(f"已禁用账号 {args.account_id} 的 {disabled} 个个人同步码")
    elif disabled:
        print("已禁用个人同步码")
    else:
        print("未找到匹配的有效个人同步码")
    return 0


def _run_serve(args: argparse.Namespace) -> int:
    server = create_server(
        args.db,
        host=args.host,
        port=args.port,
        base_path=args.base_path,
        cors_origins=args.cors_origin,
        public_origin=args.public_origin,
    )
    actual_host, actual_port = server.server_address[:2]
    display_host = actual_host
    if ":" in str(display_host) and not str(display_host).startswith("["):
        display_host = f"[{display_host}]"
    url = f"http://{display_host}:{actual_port}{server.config.base_path}"
    print(f"cloud_save listening: {url}", flush=True)
    try:
        server.serve_forever(poll_interval=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "init":
            return _run_init(args)
        if args.command == "issue":
            return _run_issue(args)
        if args.command == "revoke":
            return _run_revoke(args)
        if args.command == "serve":
            return _run_serve(args)
    except ValidationError as exc:
        print(f"输入无效: {exc}", file=sys.stderr)
        return 2
    except StorageError as exc:
        print(f"数据库错误: {exc}", file=sys.stderr)
        return 2
    except (CloudSaveError, OSError) as exc:
        print(f"操作失败: {exc}", file=sys.stderr)
        return 2
    parser.error("unknown command")
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
