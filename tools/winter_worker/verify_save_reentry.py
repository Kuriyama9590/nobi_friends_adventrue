#!/usr/bin/env python3
"""Run the four-process, same-user-dir save re-entry regression.

Usage from a staged QA workspace (or the repository root):

    python -X utf8 tools/winter_worker/verify_save_reentry.py
    python -X utf8 tools/winter_worker/verify_save_reentry.py --output game/builds/verify/dec30Runner2/save-reentry

The runner snapshots the project into a private copy, imports that copy, then
runs exactly ``seed -> cold -> again -> verify`` in four separate Godot 4.8
processes.  All four processes share one freshly-created isolated appdata
directory inside the copy; no player directory or other run's directory is
ever read or written.  Logs, receipt snapshots, a manifest and a JSON report
remain after the temporary project copy has been removed.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import math
import os
import re
import secrets
import shutil
import stat
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

sys.dont_write_bytecode = True

PHASES = ("seed", "cold", "again", "verify")
EXPECTED_CHECKS = {"seed": 350, "cold": 450, "again": 414, "verify": 418}
EXPECTED_CASES = 50
HEADLESS = ["--headless", "--audio-driver", "Dummy"]
HIDDEN = getattr(subprocess, "CREATE_NO_WINDOW", 0)
LOW_PRIORITY = getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
LAUNCH_FLAGS = HIDDEN | LOW_PRIORITY

ENV_RE = re.compile(
    r"^ENV (?P<version>4\.8(?:-[A-Za-z0-9]+(?: \([^()\r\n]+\))?|\.[A-Za-z0-9._-]+)) "
    r"headless Dummy phase=(?P<phase>seed|cold|again|verify) "
    r"pid=(?P<pid>[1-9]\d*)$"
)
RESULT_RE = re.compile(
    r"^REENTRY (?P<phase>seed|cold|again|verify) checks=(?P<checks>\d+) "
    r"failures=(?P<failures>\d+) cases=(?P<cases>\d+)$"
)
ERROR_LINE_RE = re.compile(
    r"^\s*(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:|FATAL\b|FAIL(?:ED)?\b|ABORT\b|"
    r"Assertion failed|\[FAIL\]|Parse Error:|Unable to open|WARN cannot write|"
    r"SKIP\b|PENDING\b|PEND\b|UNTESTED\b|FIXTURE-SKIP\b)"
)
PASS_RE = re.compile(r"^PASS (?P<mode>story|daily)/(?P<case>[a-z][a-z0-9_]*) (?P<label>.+)$")
FORBIDDEN_PARTS = {".git", ".godot"}


class RunnerError(RuntimeError):
    exit_code = 1


class RunnerRefused(RunnerError):
    exit_code = 2


class StageLogError(RunnerError):
    pass


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def is_reparse_point(path: Path) -> bool:
    try:
        info = os.lstat(path)
    except FileNotFoundError:
        return False
    except OSError as error:
        raise RunnerRefused(f"无法检查路径属性 {path}: {error}") from error
    if stat.S_ISLNK(info.st_mode):
        return True
    attributes = getattr(info, "st_file_attributes", 0)
    reparse_flag = getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0)
    return bool(attributes & reparse_flag)


def is_within(root: Path, candidate: Path, *, allow_equal: bool = False) -> bool:
    root_abs = Path(os.path.abspath(root))
    candidate_abs = Path(os.path.abspath(candidate))
    try:
        relative = candidate_abs.relative_to(root_abs)
    except ValueError:
        return False
    return allow_equal or relative != Path(".")


def require_real_directory(path: Path) -> Path:
    path = Path(os.path.abspath(path))
    if is_reparse_point(path):
        raise RunnerRefused(f"禁止重解析点或符号链接: {path}")
    if not os.path.lexists(path):
        raise RunnerRefused(f"目录不存在: {path}")
    if not stat.S_ISDIR(os.lstat(path).st_mode):
        raise RunnerRefused(f"不是目录: {path}")
    return path


def require_regular_file(root: Path, path: Path, label: str) -> Path:
    path = Path(os.path.abspath(path))
    if not is_within(root, path):
        raise RunnerRefused(f"{label} 越界: {path}")
    current = Path(os.path.abspath(root))
    relative = path.relative_to(current)
    for part in relative.parts:
        current = current / part
        if is_reparse_point(current):
            raise RunnerRefused(f"{label} 路径含重解析点: {current}")
    if not os.path.lexists(path) or not stat.S_ISREG(os.lstat(path).st_mode):
        raise RunnerRefused(f"缺少普通文件 {label}: {path}")
    if os.lstat(path).st_nlink != 1:
        raise RunnerRefused(f"{label} 是硬链接: {path}")
    return path


def ensure_output_directory(source_root: Path, output: str | None) -> Path:
    root = Path(os.path.abspath(source_root))
    require_real_directory(root)
    raw = Path(output) if output else Path("game/builds/verify/save-reentry")
    candidate = Path(os.path.abspath(raw if raw.is_absolute() else root / raw))
    if not is_within(root, candidate):
        raise RunnerRefused(f"输出必须位于工程根内: {candidate}")
    current = root
    for part in candidate.relative_to(root).parts:
        current = current / part
        if is_reparse_point(current):
            raise RunnerRefused(f"输出路径含重解析点: {current}")
        if os.path.lexists(current):
            if not stat.S_ISDIR(os.lstat(current).st_mode):
                raise RunnerRefused(f"输出路径分量不是目录: {current}")
        else:
            os.mkdir(current)
    return require_real_directory(candidate)


def load_suite(source_root: Path):
    suite_path = require_regular_file(
        source_root, source_root / "game/tests/verify_snow_suite.py", "verify_snow_suite.py"
    )
    spec = importlib.util.spec_from_file_location("_dec30_reentry_verify_snow_suite", suite_path)
    if spec is None or spec.loader is None:
        raise RunnerError(f"无法载入 {suite_path}")
    module = importlib.util.module_from_spec(spec)
    try:
        spec.loader.exec_module(module)
    except Exception as error:
        raise RunnerError(f"载入 verify_snow_suite 失败: {error}") from error
    if Path(module.GAME).resolve() != (source_root / "game").resolve() or not callable(getattr(module, "snapshot", None)):
        raise RunnerRefused("verify_snow_suite.snapshot 与工程根不一致")
    return module


def scan_copy(root: Path) -> None:
    root = require_real_directory(root)
    for current, directories, files in os.walk(root, topdown=True, followlinks=False):
        current_path = Path(current)
        if is_reparse_point(current_path):
            raise RunnerRefused(f"副本含重解析点: {current_path}")
        kept = []
        for name in directories:
            child = current_path / name
            if name in FORBIDDEN_PARTS:
                raise RunnerRefused(f"副本含禁止目录 {name}: {child}")
            if is_reparse_point(child):
                raise RunnerRefused(f"副本含重解析点: {child}")
            if not stat.S_ISDIR(os.lstat(child).st_mode):
                raise RunnerRefused(f"副本含非常规目录项: {child}")
            kept.append(name)
        directories[:] = kept
        for name in files:
            child = current_path / name
            if name in FORBIDDEN_PARTS:
                raise RunnerRefused(f"副本含禁止文件 {name}: {child}")
            if is_reparse_point(child) or os.lstat(child).st_nlink != 1:
                raise RunnerRefused(f"副本含链接或硬链接: {child}")
            if not stat.S_ISREG(os.lstat(child).st_mode):
                raise RunnerRefused(f"副本含非常规文件: {child}")


def remove_work_tree(run_root: Path, work_root: Path) -> None:
    run_root = require_real_directory(run_root)
    work_root = Path(os.path.abspath(work_root))
    if not is_within(run_root, work_root) or is_reparse_point(work_root):
        raise RunnerRefused(f"拒绝清理不安全副本路径: {work_root}")
    if not os.path.lexists(work_root):
        return
    for current, directories, files in os.walk(work_root, topdown=False, followlinks=False):
        current_path = Path(current)
        if is_reparse_point(current_path):
            raise RunnerRefused(f"清理遇到重解析点: {current_path}")
        for name in files:
            child = current_path / name
            if is_reparse_point(child):
                raise RunnerRefused(f"清理遇到重解析文件: {child}")
            os.unlink(child)
        for name in directories:
            child = current_path / name
            if is_reparse_point(child):
                raise RunnerRefused(f"清理遇到重解析目录: {child}")
            os.rmdir(child)
    os.rmdir(work_root)


def build_isolated_env(
    *, user_dir: Path, temp_dir: Path, home_dir: Path, config_dir: Path,
    cache_dir: Path, runtime_dir: Path, base: dict | None = None,
) -> dict:
    env = dict(os.environ if base is None else base)
    env.update(
        APPDATA=str(user_dir),
        LOCALAPPDATA=str(user_dir),
        TEMP=str(temp_dir),
        TMP=str(temp_dir),
        HOME=str(home_dir),
        XDG_DATA_HOME=str(user_dir),
        XDG_CONFIG_HOME=str(config_dir),
        XDG_CACHE_HOME=str(cache_dir),
        XDG_RUNTIME_DIR=str(runtime_dir),
    )
    return env


def prepare_isolated_env(work_root: Path, user_dir: Path, tag: str) -> dict:
    work_root = require_real_directory(work_root)
    env_root = work_root / "env"
    if not os.path.lexists(env_root):
        os.mkdir(env_root)
    require_real_directory(env_root)
    base = env_root / tag
    directories = {
        "temp": base / "temp",
        "home": base / "home",
        "config": base / "config",
        "cache": base / "cache",
        "runtime": base / "runtime",
    }
    if not os.path.lexists(base):
        os.mkdir(base)
    require_real_directory(base)
    for directory in directories.values():
        if not is_within(work_root, directory):
            raise RunnerRefused(f"环境目录越界: {directory}")
        if not os.path.lexists(directory):
            os.mkdir(directory)
        require_real_directory(directory)
    if not is_within(work_root, user_dir):
        raise RunnerRefused(f"隔离用户目录越界: {user_dir}")
    require_real_directory(user_dir)
    return build_isolated_env(
        user_dir=user_dir,
        temp_dir=directories["temp"],
        home_dir=directories["home"],
        config_dir=directories["config"],
        cache_dir=directories["cache"],
        runtime_dir=directories["runtime"],
    )


def resolve_engine(godot: str | None, work_root: Path) -> Path:
    raw = godot or os.getenv("GODOT_EXE") or (
        Path(os.getenv("LOCALAPPDATA", "")) / "Godot/4.8-stable/Godot_v4.8-stable_win64.exe"
    )
    engine = Path(raw).expanduser().resolve()
    if engine.name.lower().endswith("_console.exe"):
        engine = engine.with_name(engine.name[:-12] + ".exe")
    if not engine.is_file():
        raise RunnerRefused(f"需要 Godot 4.8 可执行文件: {engine}")
    return engine


def build_stage_command(engine: Path, project: Path, engine_log: Path, phase: str) -> list[str]:
    if phase not in PHASES:
        raise RunnerRefused(f"未知阶段: {phase}")
    return [
        str(engine), *HEADLESS, "--path", str(project),
        "--log-file", str(engine_log),
        "--script", "res://tests/snow_save_reentry.gd",
        "--", "--isolated", f"--phase={phase}",
    ]


def expected_info_version(cli_version: str) -> str:
    match = re.fullmatch(
        r"4\.8\.(stable|beta\d*|rc\d*|dev\d*)\.official\.[0-9a-fA-F]+", cli_version
    )
    if not match:
        raise RunnerRefused(f"需要官方 Godot 4.8，实际 --version={cli_version!r}")
    return f"4.8-{match.group(1)} (official)"


def valid_receipt_stamp(value: object) -> bool:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return False
    if isinstance(value, float) and not math.isfinite(value):
        return False
    return value > 0 and float(value).is_integer()


def parse_stage_log(
    source: str, phase: str, *, expected_pid: int | None = None,
    expected_version: str | None = None,
) -> dict:
    if phase not in PHASES:
        raise StageLogError(f"未知阶段 {phase}")
    lines = source.splitlines()
    reasons = []
    if not lines or not lines[0].startswith("Godot Engine v4.8."):
        reasons.append("日志首行不是 Godot Engine v4.8")
    env_lines = [line for line in lines if line.startswith("ENV ")]
    result_lines = [line for line in lines if line.startswith("REENTRY ")]
    bad_lines = [line.strip() for line in lines if ERROR_LINE_RE.search(line)]
    if bad_lines:
        reasons.append("日志含异常或失败行: " + bad_lines[0][:120])
    if len(env_lines) != 1:
        reasons.append(f"ENV 行数量为 {len(env_lines)}，应为 1")
    if len(result_lines) != 1:
        reasons.append(f"REENTRY 行数量为 {len(result_lines)}，应为 1")
    env_match = ENV_RE.fullmatch(env_lines[0]) if len(env_lines) == 1 else None
    result_match = RESULT_RE.fullmatch(result_lines[0]) if len(result_lines) == 1 else None
    if len(env_lines) == 1 and env_match is None:
        reasons.append("ENV 行格式不符")
    if len(result_lines) == 1 and result_match is None:
        reasons.append("REENTRY 行格式不符")
    pass_lines = [line for line in lines if line.startswith("PASS ")]
    parsed_passes = [PASS_RE.fullmatch(line) for line in pass_lines]
    if any(match is None for match in parsed_passes):
        reasons.append("存在无法归入 story/daily 案例上下文的 PASS 行")
    if reasons:
        raise StageLogError("；".join(reasons))
    assert env_match is not None and result_match is not None
    version = env_match.group("version")
    env_phase = env_match.group("phase")
    pid = int(env_match.group("pid"))
    result_phase = result_match.group("phase")
    checks = int(result_match.group("checks"))
    failures = int(result_match.group("failures"))
    cases = int(result_match.group("cases"))
    if env_phase != phase or result_phase != phase:
        raise StageLogError(f"阶段标记不符，期望 {phase}，ENV={env_phase} REENTRY={result_phase}")
    if expected_pid is not None and pid != expected_pid:
        raise StageLogError(f"ENV pid={pid} 与进程 pid={expected_pid} 不符")
    if expected_version is not None and version != expected_version:
        raise StageLogError(f"ENV 版本 {version} 与 --version {expected_version} 不符")
    if checks != EXPECTED_CHECKS[phase]:
        raise StageLogError(f"{phase} 检查数 {checks} 不等于冻结值 {EXPECTED_CHECKS[phase]}")
    if failures != 0:
        raise StageLogError(f"{phase} 存在 {failures} 个失败")
    if cases != EXPECTED_CASES:
        raise StageLogError(f"{phase} 执行案例数 {cases} 不等于冻结值 {EXPECTED_CASES}")
    env_index = lines.index(env_lines[0])
    result_index = lines.index(result_lines[0])
    if env_index >= result_index:
        raise StageLogError("ENV 必须在 REENTRY 之前")
    pass_indices = [index for index, line in enumerate(lines) if line.startswith("PASS ")]
    if len(pass_lines) != checks:
        raise StageLogError(f"{phase} 实际 PASS 行 {len(pass_lines)} 与 checks={checks} 不符")
    if pass_indices and env_index >= pass_indices[0]:
        raise StageLogError("ENV 必须出现在全部 PASS 断言之前")
    if any(line.strip() for line in lines[result_index + 1:]):
        raise StageLogError("REENTRY 汇总必须是最后一行非空输出")
    story_cases = sorted({match.group("case") for match in parsed_passes
                          if match and match.group("mode") == "story"})
    daily_cases = sorted({match.group("case") for match in parsed_passes
                          if match and match.group("mode") == "daily"})
    if len(story_cases) != EXPECTED_CASES // 2 or len(daily_cases) != EXPECTED_CASES // 2:
        raise StageLogError(
            f"{phase} 案例上下文覆盖不足: story={len(story_cases)} daily={len(daily_cases)}"
        )
    if story_cases != daily_cases:
        raise StageLogError(f"{phase} story/daily 案例集合不一致")
    story_indices = [index for index, line in enumerate(lines)
                     if line.startswith("PASS story/")]
    daily_indices = [index for index, line in enumerate(lines)
                     if line.startswith("PASS daily/")]
    if not story_indices or not daily_indices or max(story_indices) >= min(daily_indices):
        raise StageLogError(f"{phase} story 与 daily 断言块乱序或缺失")
    return {
        "version": version,
        "phase": phase,
        "pid": pid,
        "checks": checks,
        "failures": failures,
        "cases": cases,
        "env_line": env_lines[0],
        "result_line": result_lines[0],
        "passes": len(pass_lines),
        "contexts": {"story": story_cases, "daily": daily_cases},
    }


def validate_sequence(records: list[dict]) -> None:
    reasons = []
    phases = [record.get("phase") for record in records]
    if phases != list(PHASES):
        reasons.append(f"阶段顺序不符: {phases}")
    if len(records) != len(PHASES):
        reasons.append(f"阶段数 {len(records)} 不等于 4")
    pids = []
    appdirs = []
    stamps = []
    context_sets = []
    for record in records:
        phase = record.get("phase")
        if record.get("reasons"):
            reasons.append(f"{phase} 已有失败原因")
        if record.get("code") != 0:
            reasons.append(f"{phase} 退出码 {record.get('code')} 非零")
        if record.get("failures") != 0:
            reasons.append(f"{phase} failures={record.get('failures')}")
        if phase in EXPECTED_CHECKS and record.get("checks") != EXPECTED_CHECKS[phase]:
            reasons.append(f"{phase} checks={record.get('checks')}")
        if record.get("cases") != EXPECTED_CASES:
            reasons.append(f"{phase} cases={record.get('cases')}")
        if record.get("receipt_phase") != phase:
            reasons.append(f"{phase} 回执阶段为 {record.get('receipt_phase')}")
        stamp = record.get("receipt_stamp")
        if not valid_receipt_stamp(stamp):
            reasons.append(f"{phase} 回执 stamp 无效: {stamp!r}")
        else:
            stamps.append(int(stamp))
        contexts = record.get("contexts")
        if (not isinstance(contexts, dict) or
                len(contexts.get("story", [])) != EXPECTED_CASES // 2 or
                len(contexts.get("daily", [])) != EXPECTED_CASES // 2 or
                list(contexts.get("story", [])) != list(contexts.get("daily", []))):
            reasons.append(f"{phase} 日志案例上下文不完整或不配对")
        else:
            context_sets.append((tuple(contexts["story"]), tuple(contexts["daily"])))
        pid = record.get("pid")
        process_pid = record.get("process_pid")
        if not isinstance(pid, int) or pid <= 0 or pid != process_pid:
            reasons.append(f"{phase} pid 不一致: ENV={pid} process={process_pid}")
        else:
            pids.append(pid)
        appdata = record.get("appdata")
        if not appdata:
            reasons.append(f"{phase} 缺少隔离用户目录")
        else:
            appdirs.append(os.path.normcase(os.path.abspath(appdata)))
    if len(pids) != len(set(pids)):
        reasons.append("四个阶段必须使用四个不同进程 PID")
    if len(appdirs) != len(records) or len(set(appdirs)) != 1:
        reasons.append("四个阶段未共享同一个隔离用户目录")
    if len(stamps) != len(records) or len(set(stamps)) != 1:
        reasons.append("四个阶段回执 fixture stamp 未保持一致")
    if len(context_sets) != len(records) or len(set(context_sets)) != 1:
        reasons.append("四个阶段日志案例上下文不一致")
    if reasons:
        raise RunnerError("；".join(reasons))


def write_json(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


def import_project(engine: Path, project: Path, run_root: Path, work_root: Path, timeout: int) -> dict:
    user_dir = work_root / "import-user"
    if os.path.lexists(user_dir):
        raise RunnerRefused(f"导入用户目录不是全新的: {user_dir}")
    os.mkdir(user_dir)
    env = prepare_isolated_env(work_root, user_dir, "import")
    log_path = run_root / "logs/import.log"
    if os.path.lexists(log_path):
        raise RunnerRefused(f"导入日志已存在: {log_path}")
    command = [str(engine), *HEADLESS, "--path", str(project), "--import"]
    start = time.monotonic()
    with log_path.open("xb") as output:
        try:
            proc = subprocess.run(
                command, cwd=project, env=env, stdin=subprocess.DEVNULL,
                stdout=output, stderr=subprocess.STDOUT, creationflags=LAUNCH_FLAGS,
                timeout=timeout, check=False,
            )
        except subprocess.TimeoutExpired as error:
            raise RunnerError(f"独立副本导入超时({timeout}s)") from error
        except OSError as error:
            raise RunnerError(f"无法启动独立副本导入: {error}") from error
    output = log_path.read_text("utf8", errors="replace")
    errors = [line.strip() for line in output.splitlines()
              if line.lstrip().startswith(("ERROR:", "FATAL:", "SCRIPT ERROR:"))]
    reasons = []
    if proc.returncode != 0:
        reasons.append(f"导入退出码 {proc.returncode}")
    if errors:
        reasons.append("导入日志含错误: " + errors[0][:120])
    if not (project / ".godot/imported").is_dir():
        reasons.append("独立副本缺少 .godot/imported")
    if reasons:
        raise RunnerError("；".join(reasons))
    return {
        "command": command,
        "code": proc.returncode,
        "seconds": round(time.monotonic() - start, 2),
        "log": "logs/import.log",
        "sha256": sha256_file(log_path),
    }


def run_stage(
    engine: Path, project: Path, run_root: Path, work_root: Path,
    appdata: Path, phase: str, timeout: int,
) -> dict:
    log_path = run_root / "logs" / f"{phase}.log"
    engine_log = run_root / "logs" / f"{phase}.engine.log"
    for path in (log_path, engine_log):
        if os.path.lexists(path):
            raise RunnerRefused(f"阶段日志不是全新的: {path}")
    env = prepare_isolated_env(work_root, appdata, phase)
    command = build_stage_command(engine, project, engine_log, phase)
    record = {
        "phase": phase,
        "command": command,
        "log": f"logs/{phase}.log",
        "engine_log": f"logs/{phase}.engine.log",
        "appdata": str(appdata),
        "code": None,
        "process_pid": None,
        "reasons": [],
    }
    start = time.monotonic()
    with log_path.open("xb") as output:
        try:
            proc = subprocess.Popen(
                command, cwd=project, env=env, stdin=subprocess.DEVNULL,
                stdout=output, stderr=subprocess.STDOUT, creationflags=LAUNCH_FLAGS,
            )
        except OSError as error:
            record["reasons"].append(f"无法启动阶段 {phase}: {error}")
            record["seconds"] = round(time.monotonic() - start, 2)
            return record
        record["process_pid"] = proc.pid
        try:
            record["code"] = proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            record["reasons"].append(f"阶段 {phase} 超时({timeout}s)")
            proc.kill()
            proc.wait()
            record["code"] = proc.returncode
        except BaseException:
            proc.kill()
            proc.wait()
            raise
    record["seconds"] = round(time.monotonic() - start, 2)
    return record


def collect_receipt(appdata: Path, phase: str, run_root: Path) -> dict:
    matches = []
    for current, directories, files in os.walk(appdata, topdown=True, followlinks=False):
        current_path = Path(current)
        if is_reparse_point(current_path):
            raise RunnerRefused(f"隔离用户目录出现重解析点: {current_path}")
        for name in directories:
            if is_reparse_point(current_path / name):
                raise RunnerRefused(f"隔离用户目录出现重解析点: {current_path / name}")
        for name in files:
            child = current_path / name
            if is_reparse_point(child):
                raise RunnerRefused(f"隔离用户目录出现重解析文件: {child}")
            if name == "reentry_fixture.json":
                matches.append(child)
    if len(matches) != 1:
        raise StageLogError(f"隔离用户目录应有唯一 reentry_fixture.json，实际 {len(matches)}")
    receipt_path = matches[0]
    try:
        data = json.loads(receipt_path.read_text("utf8"))
    except (OSError, ValueError) as error:
        raise StageLogError(f"无法解析阶段回执: {error}") from error
    if not isinstance(data, dict):
        raise StageLogError("阶段回执不是对象")
    if data.get("phase") != phase:
        raise StageLogError(f"阶段回执 phase={data.get('phase')} 与当前 {phase} 不符")
    if not valid_receipt_stamp(data.get("stamp")):
        raise StageLogError("阶段回执缺少有效 stamp")
    file_keys = [key for key in data if key.endswith("/files")]
    story = sum(key.startswith("story/") for key in file_keys)
    daily = sum(key.startswith("daily/") for key in file_keys)
    if len(file_keys) != EXPECTED_CASES or story != EXPECTED_CASES // 2 or daily != EXPECTED_CASES // 2:
        raise StageLogError(
            f"阶段回执案例数不符: total={len(file_keys)} story={story} daily={daily}"
        )
    copy_path = run_root / "logs" / f"{phase}.receipt.json"
    if os.path.lexists(copy_path):
        raise RunnerRefused(f"回执快照已存在: {copy_path}")
    with receipt_path.open("rb") as reader, copy_path.open("xb") as writer:
        shutil.copyfileobj(reader, writer)
    return {
        "phase": phase,
        "stamp": data["stamp"],
        "files": len(file_keys),
        "story": story,
        "daily": daily,
        "snapshot": f"logs/{phase}.receipt.json",
        "sha256": sha256_file(copy_path),
    }


def annotate_stage_log(record: dict, run_root: Path, phase: str, expected_pid: int | None, version: str) -> None:
    log_path = run_root / record["log"]
    engine_log = run_root / record["engine_log"]
    if not log_path.is_file() or not engine_log.is_file():
        record["reasons"].append(f"{phase} 缺少 stdout 或 engine 日志")
        return
    stdout = log_path.read_text("utf8", errors="replace")
    engine = engine_log.read_text("utf8", errors="replace")
    record["log_sha256"] = sha256_file(log_path)
    record["engine_log_sha256"] = sha256_file(engine_log)
    try:
        parsed = parse_stage_log(
            stdout, phase, expected_pid=expected_pid, expected_version=version,
        )
        record.update(parsed)
    except StageLogError as error:
        record["reasons"].append(str(error))
        return
    try:
        engine_parsed = parse_stage_log(
            engine, phase, expected_pid=expected_pid, expected_version=version,
        )
        if (engine_parsed["env_line"] != parsed["env_line"] or
                engine_parsed["result_line"] != parsed["result_line"]):
            raise StageLogError("engine 日志与 stdout 的 ENV/REENTRY 不一致")
    except StageLogError as error:
        record["reasons"].append("engine 日志: " + str(error))


def execute_reentry(source_root: Path, engine_path: Path, output_root: Path, timeout: int) -> tuple[int, dict]:
    if timeout <= 0:
        raise RunnerRefused("超时秒数必须为正数")
    source_root = require_real_directory(source_root)
    output_root = require_real_directory(output_root)
    stamp = time.strftime("%m%d-%H%M%S")
    run_root = Path(os.path.abspath(output_root / f"{stamp}-{secrets.token_hex(3)}"))
    if not is_within(output_root, run_root):
        raise RunnerRefused(f"运行目录越界: {run_root}")
    try:
        os.mkdir(run_root)
    except FileExistsError as error:
        raise RunnerError(f"运行目录冲突: {run_root}") from error
    logs = run_root / "logs"
    os.mkdir(logs)
    work_root = run_root / "work"
    os.mkdir(work_root)
    work_project = work_root / "game"

    report = {
        "schema": 1,
        "status": "FAIL",
        "started_utc": datetime.now(timezone.utc).isoformat(),
        "source_root": str(source_root),
        "run_root": str(run_root),
        "engine": str(engine_path),
        "engine_sha256": sha256_file(engine_path),
        "runner_sha256": sha256_file(Path(__file__).resolve()),
        "phases": [],
        "reasons": [],
        "work_cleaned": False,
    }
    manifest = {
        "schema": 1,
        "source_root": str(source_root),
        "run_root": str(run_root),
        "engine": str(engine_path),
        "engine_sha256": report["engine_sha256"],
        "runner_sha256": report["runner_sha256"],
        "phases": list(PHASES),
        "expected_checks": EXPECTED_CHECKS,
        "expected_cases": EXPECTED_CASES,
        "inputs": {},
    }
    manifest_path = run_root / "manifest.json"
    report_path = run_root / "report.json"
    exit_code = 1
    try:
        for relative in (
            "game/tests/verify_snow_suite.py",
            "game/tests/snow_save_reentry.gd",
            "game/tests/snow_save_same_mode.gd",
        ):
            path = require_regular_file(source_root, source_root / relative, relative)
            manifest["inputs"][relative] = sha256_file(path)
        if manifest["runner_sha256"] != sha256_file(Path(__file__).resolve()):
            raise RunnerRefused("运行时工具文件发生变动")

        suite = load_suite(source_root)
        if os.path.lexists(work_project):
            raise RunnerRefused(f"临时工程目标已存在: {work_project}")
        try:
            suite.snapshot(work_project)
        except Exception as error:
            raise RunnerError(f"verify_snow_suite.snapshot 失败: {error}") from error
        scan_copy(work_project)
        for relative, digest in manifest["inputs"].items():
            copied = work_project / relative.removeprefix("game/")
            if not copied.is_file() or sha256_file(copied) != digest:
                raise RunnerError(f"快照副本与输入摘要不符: {relative}")

        version_env_dir = work_root / "version-user"
        os.mkdir(version_env_dir)
        version_env = prepare_isolated_env(work_root, version_env_dir, "version")
        version_command = [str(engine_path), *HEADLESS, "--version"]
        try:
            version_proc = subprocess.run(
                version_command, cwd=run_root, env=version_env, stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf8",
                errors="replace", creationflags=LAUNCH_FLAGS, timeout=20, check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            raise RunnerError(f"读取 Godot 版本失败: {error}") from error
        version = version_proc.stdout.strip()
        if version_proc.returncode != 0:
            raise RunnerRefused(f"需要 Godot 4.8，实际 {version!r} (退出码 {version_proc.returncode})")
        info_version = expected_info_version(version)
        manifest["version"] = version
        manifest["info_version"] = info_version
        manifest["version_command"] = version_command
        manifest["version_code"] = version_proc.returncode

        import_record = import_project(engine_path, work_project, run_root, work_root, 1200)
        manifest["import"] = import_record
        appdata = work_project / "builds/verify/snow_save_reentry/appdata"
        if not is_within(work_project, appdata):
            raise RunnerRefused(f"隔离用户目录越界: {appdata}")
        if os.path.lexists(appdata):
            raise RunnerRefused(f"隔离用户目录不是全新的: {appdata}")
        parent = appdata.parent
        if not os.path.lexists(parent):
            parent.mkdir(parents=True, exist_ok=True)
        require_real_directory(parent)
        os.mkdir(appdata)
        manifest["appdata"] = str(appdata)
        write_json(manifest_path, manifest)
        if any(appdata.iterdir()):
            raise RunnerRefused("seed 前的隔离用户目录不是空目录")

        records = []
        for phase in PHASES:
            record = run_stage(engine_path, work_project, run_root, work_root, appdata, phase, timeout)
            records.append(record)
            if record.get("process_pid") is not None:
                annotate_stage_log(record, run_root, phase, record["process_pid"], info_version)
            if record.get("code") != 0:
                record["reasons"].append(f"阶段 {phase} 退出码 {record.get('code')} 非零")
            if record.get("code") == 0 and not record.get("reasons"):
                try:
                    receipt = collect_receipt(appdata, phase, run_root)
                    record["receipt_phase"] = receipt["phase"]
                    record["receipt_stamp"] = receipt["stamp"]
                    record["receipt"] = receipt
                except (StageLogError, RunnerError) as error:
                    record["reasons"].append(str(error))
            report["phases"] = records
            write_json(report_path, report)
            if record.get("reasons"):
                raise RunnerError(f"{phase} 阶段失败: " + "；".join(record["reasons"]))

        validate_sequence(records)
        report["phases"] = records
        report["status"] = "PASS"
        exit_code = 0
    except RunnerError as error:
        report["reasons"].append(str(error))
        exit_code = error.exit_code
    except Exception as error:
        report["reasons"].append(f"未预期异常: {type(error).__name__}: {error}")
        exit_code = 1
    finally:
        try:
            remove_work_tree(run_root, work_root)
            report["work_cleaned"] = not os.path.lexists(work_root)
            if not report["work_cleaned"]:
                report["reasons"].append("临时副本未能清理")
                exit_code = exit_code or 1
        except Exception as cleanup_error:
            report["reasons"].append(f"临时副本清理失败: {cleanup_error}")
            exit_code = exit_code or 1
        report["finished_utc"] = datetime.now(timezone.utc).isoformat()
        report["exit_code"] = exit_code
        if exit_code != 0:
            report["status"] = "FAIL"
        write_json(report_path, report)
        write_json(manifest_path, manifest)
    return exit_code, report


def default_source_root() -> Path:
    return Path(__file__).resolve().parents[2]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=None, help="Godot 4.8 可执行文件")
    parser.add_argument("--timeout", type=int, default=600, help="每阶段超时秒数")
    parser.add_argument(
        "--output", default=None,
        help="结果根目录（相对路径按工程根解析；必须位于工程根内）",
    )
    args = parser.parse_args(argv)
    try:
        if args.timeout <= 0:
            raise RunnerRefused("超时秒数必须为正数")
        source_root = require_real_directory(default_source_root())
        output_root = ensure_output_directory(source_root, args.output)
        engine = resolve_engine(args.godot, output_root)
        exit_code, report = execute_reentry(source_root, engine, output_root, args.timeout)
    except RunnerError as error:
        print(f"SAVE_REENTRY FAIL {error}", file=sys.stderr, flush=True)
        return error.exit_code
    except Exception as error:
        print(f"SAVE_REENTRY FAIL 未预期异常: {error}", file=sys.stderr, flush=True)
        return 1
    if exit_code == 0:
        stages = report["phases"]
        counts = ",".join(str(stage["checks"]) for stage in stages)
        pids = ",".join(str(stage["pid"]) for stage in stages)
        print(
            f"SAVE_REENTRY PASS phases=4 checks={counts} cases={EXPECTED_CASES} "
            f"pids={pids} report={report['run_root']}/report.json",
            flush=True,
        )
    else:
        print(
            f"SAVE_REENTRY FAIL exit={exit_code} reasons={'；'.join(report['reasons'][:3])} "
            f"report={report['run_root']}/report.json",
            file=sys.stderr, flush=True,
        )
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
