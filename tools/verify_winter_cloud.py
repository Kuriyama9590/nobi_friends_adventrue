"""T007 本机双设备联调。python -B -X utf8 tools/verify_winter_cloud.py --godot <Godot 4.8>

同一份独立导入工程，A、B 使用不同的隔离用户目录。只保留不含请求内容的验收回执。
"""

import argparse
import base64
from contextlib import contextmanager
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from threading import Thread
from unittest.mock import patch

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "game/tests"))
import verify_snow_suite as suite

if __package__:
    from .cloud_save import http_server, store
else:
    from cloud_save import http_server, store


PHASES = (("seed", "A"), ("receive", "B"), ("trade", "A"),
          ("rollback", "B"), ("revoked", "B"), ("verify", "A"))
SLOTS = {"daily": "winter_life_1.daily.cfg", "story": "winter_life_1.cfg"}
TOKEN_ENV = "NOBI_T007_EPHEMERAL"


def require(condition, label):
    if not condition:
        raise RuntimeError(label)


@contextmanager
def local_cloud(database):
    with http_server.create_server(database, host="127.0.0.1", port=0) as server:
        host, port = server.server_address
        require(host == "127.0.0.1" and 0 < port <= 65535, "回环地址")
        thread = Thread(target=server.serve_forever, args=(0.1,), daemon=True)
        thread.start()
        try:
            yield port
        finally:
            server.shutdown()
            thread.join(timeout=5)
            require(not thread.is_alive(), "服务未退出")


def device_env(home):
    env = suite.environment(home)
    env.update(HOME=str(home), USERPROFILE=str(home), TMPDIR=str(home),
               NO_PROXY="127.0.0.1", no_proxy="127.0.0.1")
    return env


def run_script(engine, project, env, phase, args, report, timeout, token=None):
    old = phase == "legacy"
    name = "snow_cloud_save" if old else "snow_cloud_roundtrip"
    cmd = [str(engine), *suite.HEADLESS, "--path", str(project), "--disable-crash-handler",
           "--script", f"res://tests/{name}.gd", "--", *args]
    child = env.copy()
    if token is not None:
        child[TOKEN_ENV] = token
    # 只有内存管道接收引擎输出。日志仅摘录固定格式的测试编号和计数。
    result = subprocess.run(cmd, cwd=project, env=child, stdin=subprocess.DEVNULL,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            creationflags=suite.LAUNCH_FLAGS, timeout=timeout)
    text = result.stdout.decode("utf-8", errors="replace")
    pattern = (r"Snow cloud save: ([1-9]\d*) checks, 0 failures" if old else
               rf"T007 {phase} ([1-9]\d*) checks, 0 failures")
    lines = text.splitlines()
    counts = [int(m[1]) for line in lines if (m := re.fullmatch(pattern, line.strip()))]
    errors = sum(bool(suite.ERROR.search(line) or suite.GAP.search(line)) for line in lines)
    failed = [{"check": int(m[1]), "line": int(m[2])} for line in lines
              if (m := re.fullmatch(r"FAIL T007 #(\d{1,6}) line=(\d{1,6})", line.strip()))]
    http = [m.groups() for line in lines if (m := re.fullmatch(
        r"T007_HTTP (daily|story) (upload|fetch|download|history) (\d{1,3})", line.strip()))]
    balances = [m.groups() for line in lines if (m := re.fullmatch(
        r"T007_WALLET (daily|story) (\d{1,6}) (\d{1,6})", line.strip()))]
    entry = {"phase": phase, "exit": result.returncode, "checks": counts, "errors": errors,
             "failed_checks": failed, "http": http, "wallet": balances}
    report["runs"].append(entry)
    require(not token or token.lower() not in text.lower(), "输出包含敏感内容")
    require(result.returncode == 0 and not errors and len(counts) == 1, "进程或日志未通过")
    if not old:
        for slot in SLOTS:
            require(any(row[0] == slot for row in http), "缺少分槽请求记录")
            require(any(row[0] == slot for row in balances), "缺少分槽账本记录")
    print(f"{phase} 通过 {counts[0]} 项", flush=True)


def single_file(home, name):
    matches = list(home.rglob(name))
    require(len(matches) == 1, "设备存档缺失或不唯一")
    return matches[0]


def audit(database, code, homes, report):
    """独立比对 SQLite 中的各版本与 A 的原件、B 的回滚结果，不把存档内容写进报告。"""
    images = list(homes["A"].rglob("winter_album/*.png"))
    require(len(images) == 2 and not list(homes["B"].rglob("winter_album/*.png")), "相片隔离")
    pngs = [path.read_bytes() for path in images]
    require(all(png.startswith(b"\x89PNG\r\n\x1a\n") for png in pngs), "本地相片夹具")
    for slot, name in SLOTS.items():
        manual = single_file(homes["A"], name)
        first = manual.read_bytes()
        second = manual.with_suffix(".auto_a.cfg").read_bytes()
        require(first != second and single_file(homes["B"], name).read_bytes() == first, "回滚原件")
        history = store.get_history(database, code, slot)
        require([row["revision"] for row in history] == [3, 2, 1], "云端版本序列")
        for revision, expected in enumerate((first, second, first), 1):
            row = store.get_revision(database, code, slot, revision)
            raw = base64.b64decode(row["payload"], validate=True)
            require(raw == expected and hashlib.sha256(raw).hexdigest() == row["sha256"], "云端字节")
            require(all(png not in raw and base64.b64encode(png) not in raw for png in pngs), "相片内容")
        report["slots"][slot] = {"revisions": [3, 2, 1], "exact_bytes": True, "local_photos_only": True}


def verify(engine, temp, options, report):
    report["stage"] = "version"
    version = subprocess.check_output([str(engine), *suite.HEADLESS, "--version"], cwd=temp,
                                      env=device_env(temp / "version"), stdin=subprocess.DEVNULL,
                                      stderr=subprocess.STDOUT, creationflags=suite.LAUNCH_FLAGS, timeout=20)
    require(re.match(rb"4\.8[.-]", version.strip()), "需要 Godot 4.8")
    report["stage"] = "import"
    project = temp / "game"
    suite.snapshot(project)
    # 禁止本轮 Godot 额外保留原始文件日志。导入阶段尚未签发任何临时码。
    (project / "override.cfg").write_text("[debug]\nfile_logging/enable_file_logging=false\n", "utf-8")
    receipt = suite.import_project(engine, project, temp)
    report["import"] = {"exit": receipt["code"], "errors": receipt["errors"]}
    base = project / "builds/verify"
    if options.with_legacy:
        report["stage"] = "legacy"
        work = base / "snow-cloud-save" / "legacy"
        run_script(engine, project, device_env(work / "appdata"), "legacy",
                   ["--work", str(work)], report, options.timeout)
    homes = {key: base / "snow-cloud-roundtrip" / key / "appdata" for key in ("A", "B")}
    envs = {key: device_env(path) for key, path in homes.items()}
    report["stage"] = "local_cloud"
    database = temp / "cloud.sqlite3"
    store.init_database(database)
    first = store.issue_sync_code(database)
    second = store.issue_sync_code(database, account_id=first["account_id"])
    codes = {"A": first["sync_code"], "B": second["sync_code"]}
    with local_cloud(database) as port:
        for phase, device in PHASES:
            report["stage"] = phase
            if phase == "revoked":
                require(store.revoke_sync_code(database, codes["B"]), "撤销 B")
            run_script(engine, project, envs[device], phase,
                       ["--isolated", phase, device, str(port)], report, options.timeout, codes[device])
        report["stage"] = "sqlite_audit"
        audit(database, codes["A"], homes, report)
        require(store.revoke_sync_code(database, codes["A"]), "撤销 A")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=os.getenv("GODOT_EXE") or shutil.which("godot"))
    parser.add_argument("--timeout", type=int, default=180, help="每个测试进程的超时秒数")
    parser.add_argument("--with-legacy", action="store_true", help="先在同一副本运行旧 snow_cloud_save 专项")
    options = parser.parse_args()
    if not options.godot or options.timeout <= 0:
        parser.error("请用 --godot 指定本机 Godot 4.8，超时秒数必须为正")
    engine = Path(options.godot)
    if str(engine).startswith(("//", "\\\\")):
        parser.error("仅允许本机引擎")
    engine = engine.resolve()
    if engine.name.lower().endswith("_console.exe"):
        engine = engine.with_name(engine.name[:-12] + ".exe")
    if not engine.is_file():
        parser.error("找不到 Godot 4.8 主程序")
    output = suite.GAME / "builds/verify/snow-cloud-roundtrip"
    output.mkdir(parents=True, exist_ok=True)
    run = Path(tempfile.mkdtemp(prefix=datetime.now().strftime("%Y%m%d-%H%M%S-"), dir=output))
    report = {"stage": "setup", "runs": [], "slots": {}, "ok": False}
    print(run, flush=True)
    # suite.environment 会继承调用者环境。只向隔离工程传递启动引擎需要的系统项。
    clean = {k: v for k, v in os.environ.items() if k.upper() in {
        "SYSTEMROOT", "WINDIR", "COMSPEC", "PATH", "PATHEXT", "PROCESSOR_ARCHITECTURE",
        "NUMBER_OF_PROCESSORS", "LANG", "LC_ALL", "TZ",
    }}
    try:
        with tempfile.TemporaryDirectory(prefix="isolated-", dir=run) as folder:
            clean.update(HOME=folder, USERPROFILE=folder, TEMP=folder, TMP=folder)
            with patch.dict(os.environ, clean, clear=True):
                verify(engine, Path(folder), options, report)
        report.update(stage="complete", ok=True)
    except Exception as exc:
        # 异常可能附带请求、环境或引擎输出，只允许输出异常类型。
        report["error_type"] = type(exc).__name__
    (run / "summary.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), "utf-8")
    print("T007", "PASS" if report["ok"] else "FAIL", report["stage"], flush=True)
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
