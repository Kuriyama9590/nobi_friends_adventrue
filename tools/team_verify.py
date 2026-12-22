"""只读山镇回归，在独立副本中执行。正式地图及旧报告不作为写入目标。"""

import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / ".asset-local/team"
FLAGS = ["--headless", "--audio-driver", "Dummy"]
TESTS = ("hills_edges", "hills_field")
HIDDEN = getattr(subprocess, "CREATE_NO_WINDOW", 0)


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def signature(obj):
    return hashlib.sha256(json.dumps(obj, sort_keys=True).encode()).hexdigest()


def missing_sites(rows):
    """独立对照三份历史实走的编号。整栋替换或末尾少一个角也必须具名。"""
    ids = ["01", "02", "03", "04", "05", "06", "07", "09", "10", "11", "12", "17", "18"]
    for group, count in (("C", 4), ("H", 12), ("L", 10), ("N", 42)):
        ids.extend(f"{group}{n:02d}" for n in range(1, count + 1))
    expected = {f"{name} 门" for name in ids}
    for name in ids:
        sides = {"L01": 8, "L02": 8, "N02": 8, "N03": 5}.get(name, 4)
        expected.update(f"{name} {kind}{i}" for i in range(sides) for kind in ("墙", "角"))
    actual = {f"{r['id']} {r['point']}" for r in rows}
    return sorted(expected - actual), sorted(actual - expected)


def game_files(game):
    for p in sorted(game.iterdir()):
        if p.name in ("builds", ".godot") or p.name.startswith("."):
            continue
        for f in sorted(p.rglob("*")) if p.is_dir() else [p]:
            if f.is_file() and f.suffix.lower() in {
                ".gd",
                ".tres",
                ".tscn",
                ".res",
                ".scn",
                ".gdshader",
                ".gdshaderinc",
                ".godot",
                ".json",
                ".uid",
                ".png",
                ".webp",
                ".jpg",
                ".import",
                ".svg",
                ".glb",
                ".ttf",
                ".otf",
                ".ogg",
                ".wav",
                ".mp3",
                ".csv",
                ".obj",
                ".txt",
            }:
                yield f
    for name in ("global_script_class_cache.cfg", "uid_cache.bin"):
        cached = game / ".godot" / name
        if cached.is_file():
            yield cached
    yield from (p for p in sorted((game / ".godot/imported").glob("*")) if p.is_file())


def inputs(game):
    return {
        p.relative_to(game).as_posix(): digest(p)
        for p in game_files(game)
        if not p.is_symlink() and p.resolve().is_relative_to(game.resolve())
    }


def versions(root):
    return {
        p.name: digest(p)
        for p in [
            root / "tools/team_hills.py",
            root / "tools/hills_baseline.json",
            root / "tools/team_verify.py",
            root / "docs/磨坊镇/逐栋实走.md",
        ]
        if p.is_file()
    }


def validate_baseline(root):
    """正式验收要求原表与机器清单相符，拒绝自动沿用损坏或缺失的输入。"""
    import re

    doc = (root / "docs/磨坊镇/逐栋实走.md").read_text(encoding="utf-8")
    points = re.findall(r"^\| (\w+) [^|]+\| ([墙角]\d+) \| ([\d.]+), ([\d.]+) \|", doc, re.MULTILINE)
    expected = {(key, point, float(x), float(y)) for key, point, x, y in points}
    items = json.loads((root / "tools/hills_baseline.json").read_text(encoding="utf-8"))["items"]
    actual = {(r["id"], r["kind"] + str(r["index"]), *r["origin"]) for r in items}
    if len(expected) != 19 or len(items) != 19 or actual != expected:
        raise ValueError("逐栋实走原表与机器基线不符，需核对后再验收")


def current_report(path, root=ROOT):
    """结果只能证明当次输入。复核和终审前重新核对报告的原件。"""
    try:
        result = json.loads(path.read_text(encoding="utf-8"))
        outputs = result["outputs"]
        return (
            result["status"] == "PASS"
            and result["flags"] == FLAGS
            and result["scripts"] == list(TESTS)
            and result["source"] == signature(inputs(root / "game"))
            and result["checks"] == versions(root)
            and {"walk.jsonl", "hills_field.log", "hills_edges.log"} <= outputs.keys()
            and all(
                Path(name).name == name and digest(path.parent / name) == value
                for name, value in outputs.items()
            )
        )
    except (ValueError, KeyError, TypeError, OSError):
        return False


def godot_run(args, log, stopped, timeout, cwd=None):
    with log.open("wb") as stream:
        proc = subprocess.Popen(
            args,
            stdout=stream,
            stderr=subprocess.STDOUT,
            creationflags=HIDDEN,
            stdin=subprocess.DEVNULL,
            cwd=cwd,
        )
        try:
            limit = time.monotonic() + timeout
            while proc.poll() is None:
                if stopped():
                    raise InterruptedError("任务已停止")
                if time.monotonic() >= limit:
                    raise TimeoutError("无头检查超时")
                time.sleep(0.25)
            return proc.returncode
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()


SUITES = {
    "api": ("api",),
    "stats": ("stats",),
    "flow": ("flow", "queue", "verify"),
    "team": ("api", "stats", "flow", "queue", "verify", "hills"),
}


def suite_files(suite):
    files = {"team_flow.py", "team_verify.py", "team.py"} if "flow" in SUITES[suite] else set()
    for module in SUITES[suite]:
        files.update(("team_" + module + ".py", "test_team_" + module + ".py"))
    if "hills" in SUITES[suite]:
        files.update(p.name for p in (ROOT / "tools").glob("*hills*.json"))
    return {name: digest(ROOT / "tools" / name) for name in sorted(files)}


def run_suite(suite, stopped=lambda: False):
    """只执行已审阅且列入清单的离线用例。零样本、缺模块或日志不完整均不得通过。"""
    import re

    out = LOCAL / "runs" / uuid.uuid4().hex
    out.mkdir(parents=True)
    proof = out / "result.json"
    result = dict(status="BLOCKED", suite=suite, evidence=proof.relative_to(ROOT).as_posix())
    try:
        before = suite_files(suite)
        result["inputs"] = before
        log = out / "tests.log"
        if stopped():
            raise InterruptedError("任务已停止")
        args = [sys.executable, "-X", "utf8", "-m", "unittest", "-v"] + [
            "test_team_" + name for name in SUITES[suite]
        ]
        code = godot_run(args, log, stopped, 180, cwd=ROOT / "tools")
        text = log.read_text(encoding="utf-8", errors="replace")
        rows = re.findall(r"^Ran (\d+) tests? in ", text, re.M)
        result.update(exit=code, log=digest(log))
        if stopped() or suite_files(suite) != before:
            result.update(status="STALE")
        elif len(rows) == 1 and int(rows[0]) > 0:
            result["count"] = int(rows[0])
            if (
                code == 0
                and text.rstrip().endswith("\nOK")
                and len(re.findall(r" \.\.\. ok$", text, re.M)) == int(rows[0])
            ):
                result["status"] = "PASS"
            elif code != 0 and "FAILED (" in text:
                result["status"] = "FAIL"
    except (OSError, ValueError) as exc:
        result.update(reason=type(exc).__name__)
    proof.write_text(json.dumps(result, indent=2), encoding="utf-8")
    return result


def run_hills(exe=None, stopped=lambda: False, timeout=600):
    exe = Path(
        exe
        or os.environ.get("TEAM_GODOT")
        or Path(os.getenv("LOCALAPPDATA", "")) / "Godot/4.8-stable/Godot_v4.8-stable_win64.exe"
    ).resolve()
    out = LOCAL / "runs" / uuid.uuid4().hex
    out.mkdir(parents=True)
    result = {"status": "BLOCKED", "evidence": (out / "result.json").relative_to(ROOT).as_posix()}
    try:
        if not exe.is_file() or exe.stem.endswith("_console"):
            raise ValueError("请指定 Godot 4.8 引擎本体")
        version = (
            subprocess.check_output(
                [str(exe), "--version"], creationflags=HIDDEN, timeout=15, stderr=subprocess.STDOUT
            )
            .decode()
            .strip()
        )
        if not version.startswith("4.8."):
            raise ValueError("需要 Godot 4.8")
        game = ROOT / "game"
        validate_baseline(ROOT)
        manifest = inputs(game)
        tools = versions(ROOT)
        result.update(
            engine=version, flags=FLAGS, scripts=TESTS, source=signature(manifest), checks=tools
        )
        codes, logs = {}, {}
        with tempfile.TemporaryDirectory(dir=out) as tmp:
            snapshot = Path(tmp)
            for rel in manifest:
                (snapshot / rel).parent.mkdir(exist_ok=True, parents=True)
                shutil.copyfile(game / rel, snapshot / rel)
            if inputs(snapshot) != manifest:
                result["status"] = "STALE"
                raise ValueError("制作测试副本时输入已变化")
            for test in TESTS:
                if stopped():
                    raise InterruptedError("任务已停止")
                log = out / (test + ".log")
                codes[test] = godot_run(
                    [
                        str(exe),
                        *FLAGS,
                        "--path",
                        tmp,
                        "--log-file",
                        str(out / (test + ".engine.log")),
                        "--script",
                        "res://tests/" + test + ".gd",
                    ],
                    log,
                    stopped,
                    timeout,
                )
                logs[test] = log.read_text(encoding="utf-8-sig", errors="replace")
            rows = out / "walk.jsonl"
            shutil.copyfile(snapshot / "builds/verify/hills_field/walk.jsonl", rows)
        result["exit"] = codes
        result["outputs"] = {p.name: digest(p) for p in out.iterdir() if p.is_file()}
        from team_hills import evaluate

        result.update(
            evaluate(
                rows,
                logs["hills_field"],
                codes["hills_field"],
                logs["hills_edges"],
                codes["hills_edges"],
            )
        )
        if result["status"] != "BLOCKED":
            with rows.open(encoding="utf-8-sig") as stream:
                missing, extra = missing_sites(json.loads(line) for line in stream)
            if missing or extra:
                result.update(status="FAIL", missing_sites=missing, unexpected_sites=extra)
        if stopped() or manifest != inputs(game) or tools != versions(ROOT):
            result.update(status="STALE", reason="被测输入、测试或任务已变更")
    except (OSError, ValueError, KeyError, TypeError, ImportError, subprocess.SubprocessError) as e:
        result.update(
            status="STALE" if result["status"] == "STALE" else "BLOCKED",
            reason=str(e).replace(str(ROOT), ".").replace(str(exe), "Godot"),
        )
    (out / "result.json").write_text(
        json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    return result
