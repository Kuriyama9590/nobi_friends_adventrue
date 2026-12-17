"""工作台连接迁移。密码和明文只在进程内处理，解锁后仍由 Windows 保管。"""
import getpass
import json
import os
import sys
import warnings

import core


VAULT = core.BASE / "connections.nobivault"
MAGIC = b"NobiTeam-v1\0"
LIMIT = 8192


def _cipher(password, salt):
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives.kdf.argon2 import Argon2id

    if not password:
        raise ValueError("请输入迁移密码。")
    kdf = Argon2id(salt=salt, length=32, iterations=4, lanes=2, memory_cost=131072)
    return AESGCM(kdf.derive(password.encode("utf-8")))


def seal(values, password):
    salt, nonce = os.urandom(16), os.urandom(12)
    data = json.dumps(values, ensure_ascii=True).encode("ascii")
    return MAGIC + salt + nonce + _cipher(password, salt).encrypt(nonce, data, MAGIC)


def unseal(blob, password):
    from cryptography.exceptions import InvalidTag

    offset = len(MAGIC)
    if not blob.startswith(MAGIC) or not offset + 44 < len(blob) <= LIMIT:
        raise ValueError("无法识别连接备份，请检查文件。")
    salt, nonce = blob[offset:offset+16], blob[offset+16:offset+28]
    try:
        data = _cipher(password, salt).decrypt(nonce, blob[offset+28:], MAGIC)
        values = json.loads(data)
    except (InvalidTag, ValueError):
        raise ValueError("密码不对或备份已损坏，未修改任何连接。") from None
    if not isinstance(values, dict) or not values or not values.keys() <= core.ENV.keys():
        raise ValueError("连接备份内容无效。")
    for value in values.values():
        if (not isinstance(value, str) or not 12 <= len(value) <= 1200
                or not value.isascii() or not value.isprintable() or " " in value):
            raise ValueError("连接备份格式无效。")
    return values


def backup(password):
    if core.SANDBOX:
        raise ValueError("隔离测试中禁止导出连接。")
    values = {p: v for p in core.ENV if (v := core._key(p))}
    if not values:
        raise ValueError("没有可备份的连接。")
    blob = seal(values, password)
    if unseal(blob, password) != values:
        raise ValueError("备份自检未通过。")
    try:
        with VAULT.open("xb") as stream:
            stream.write(blob)
    except FileExistsError:
        raise ValueError("已有备份，请先将旧备份移至私人目录。") from None
    return f"已备份 {len(values)} 项连接。请私下保管 {VAULT.name}，勿公开上传。"


def restore(password):
    if core.SANDBOX:
        raise ValueError("隔离测试中禁止写入凭据。")
    with VAULT.open("rb") as stream:
        values = unseal(stream.read(LIMIT + 1), password)
    missing = {p: v for p, v in values.items() if not core._key(p)}
    for provider, value in missing.items():
        core.set_key(provider, value)
    return f"已恢复 {len(missing)} 项连接，原有连接保持不变。"


def interactive(command):
    if not sys.stdin.isatty():
        raise ValueError("请在交互式终端输入密码。")
    with warnings.catch_warnings():
        warnings.simplefilter("error", getpass.GetPassWarning)
        try:
            password = getpass.getpass("迁移密码（不回显）　")
            if command == "unlock":
                return restore(password)
            if password != getpass.getpass("再次输入　"):
                raise ValueError("两次密码不一致。")
            return backup(password)
        except getpass.GetPassWarning:
            raise ValueError("终端无法隐藏密码，已取消。") from None


def offer_restore():
    if core.SANDBOX or not VAULT.is_file():
        return
    from PySide6.QtWidgets import QInputDialog, QLineEdit, QMessageBox

    try:
        if all(core._key(p) for p in core.ENV):
            return
        while True:
            password, ok = QInputDialog.getText(
                None, "解锁小队工作台",
                "输入迁移密码，将缺失的连接保存在当前 Windows 用户的凭据管理器。\n"
                "已有连接会保留。取消后仍可离线使用。", QLineEdit.Password)
            if not ok:
                return
            try:
                restore(password)
                return
            except ValueError as exc:
                QMessageBox.warning(None, "未能解锁", str(exc))
    except (ImportError, RuntimeError, OSError):
        QMessageBox.warning(None, "未能恢复连接", "请检查备份文件、安装环境和 Windows 凭据管理器。")
