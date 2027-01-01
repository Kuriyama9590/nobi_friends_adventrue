"""集成专项。默认 R-03 八组五进程。--nc044 单独跑含隔离快门的四进程路线。
从根目录 python -B -X utf8 game/tests/verify_integration_routes.py [--nc044] [--godot ...]
所有进程只在新副本内运行。NC044 限已验证隔离桌面的 Windows 主机，无前台回退。
"""
import argparse
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tempfile

import verify_snow_suite as suite


def window_command(project, command):
    helper = project / "tests/verify_render.ps1"
    digest = hashlib.sha256(helper.read_text("utf8").encode()).hexdigest()
    if digest != "07f4f29967b1fefc0153489d87a1be97971800f5d7e4d71dbe95c07ed8a1d88c":
        raise RuntimeError("隔离桌面助手已变更，需重新审核")
    # 只用既有的 CreateDesktop + CreateProcess，不执行渲染套件的导入与目录准备。
    script = r"""
$ErrorActionPreference='Stop'
$source=Get-Content -LiteralPath 'tests/verify_render.ps1' -Raw -Encoding UTF8
$m=[regex]::Match($source,'(?s)Add-Type -TypeDefinition @"(.*?)"@')
if(!$m.Success -or !$m.Value.Contains('CreateDesktop(start.desktop') -or !$m.Value.Contains('0, 0x83') -or $m.Value.Contains('SwitchDesktop')){throw 'Isolation helper unavailable'}
Add-Type -TypeDefinition $m.Groups[1].Value
$env:NOBI_ISOLATED_DESKTOP='1'
exit [Nobi.RenderTest]::Run($env:ROUTE_ENGINE,$env:ROUTE_ARGS,(Get-Location).Path)
"""
    return ["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", script], {
        "ROUTE_ENGINE": command[0], "ROUTE_ARGS": subprocess.list2cmdline(command)}


def stage(engine, project, folder, env, label, phase, options):
    folder.mkdir()
    window = phase == "window"
    route = label == "nc044"
    script = "integration_route" if route else "integration_milk"
    log = folder / "engine.log"
    flags = ["--audio-driver", "Dummy", "--resolution", "1280x800"] if window else [
        *suite.HEADLESS, "--fixed-fps", "60", "--delta-smoothing", "disable"]
    command = [str(engine), *flags, "--path", str(project), "--log-file", str(log),
               "--script", f"res://tests/{script}.gd", "--", "--free-life", "--isolated",
               "--touch-preview", *options, "--" + phase]
    launch, extra = window_command(project, command) if window else (command, {})
    stdout = folder / "stdout.log"
    with stdout.open("xb") as f:
        proc = subprocess.run(launch, cwd=project, env=env | extra, creationflags=suite.LAUNCH_FLAGS,
                              stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT, timeout=240)
    text = log.read_text("utf8") if log.is_file() else ""
    errors = [line for line in (text + "\n" + stdout.read_text("utf8", errors="replace")).splitlines()
              if suite.ERROR.search(line) or line.startswith(("WARNING:", "SKIP ", "FAIL "))]
    if route:
        pattern = r"NC044 pid=([1-9]\d*) checks=([1-9]\d*) failures=0 taps=\d+"
        minimum = dict(kitchen=85, window=34, picnic=50, reopen=21)[phase]
    else:
        pattern = (f"R03 phase={phase} buyer={int('d' in label)} meal={str('m' in label).lower()} "
                   f"manual={str('x' in label).lower()}" + r" pid=([1-9]\d*) checks=([1-9]\d*) failures=0")
        minimum = dict(seed=62, resume=59, readback=20, complete=46, post=19)[phase]
    rows = [line for line in text.splitlines() if line.startswith(("NC044 ", "R03 "))]
    match = re.fullmatch(pattern, rows[0]) if len(rows) == 1 else None
    ok = bool(proc.returncode == 0 and not errors and text.startswith("Godot Engine v4.8.")
              and match and int(match[2]) >= minimum)
    data = dict(command=command, cwd=str(project), appdata=env["APPDATA"], code=proc.returncode,
                errors=errors, rows=rows, passed=ok, source=suite.fingerprint(project / f"tests/{script}.gd"))
    suite.dump(folder / "result.json", data)
    print(label, phase, rows, errors[:1], flush=True)
    if not ok:
        raise RuntimeError(f"阶段未通过 {folder}")
    return int(match[1])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=os.getenv("GODOT_EXE") or
                        Path(os.getenv("LOCALAPPDATA", "")) / "Godot/4.8-stable/Godot_v4.8-stable_win64.exe")
    parser.add_argument("--nc044", action="store_true")
    args = parser.parse_args()
    engine = args.godot.resolve(strict=True)
    if engine.name.lower().endswith("_console.exe") or (args.nc044 and os.name != "nt"):
        parser.error("需引擎本体，隔离快门仅支持 Windows")
    root = suite.GAME / "builds/verify/routes"
    root.mkdir(parents=True, exist_ok=True)
    for path in (root, *root.parents):
        suite.check_path(path)
    run = Path(tempfile.mkdtemp(dir=root))
    print(run, flush=True)
    project = run / "game"
    suite.snapshot(project, compact=True)
    version = subprocess.check_output([str(engine), *suite.HEADLESS, "--version"], cwd=run,
                                      env=suite.environment(run / "version"), timeout=20,
                                      creationflags=suite.LAUNCH_FLAGS, text=True).strip()
    if not re.match(r"4\.8[.-]", version):
        raise RuntimeError(version)
    suite.dump(run / "inputs.json", dict(version=version, files={
        p.relative_to(project).as_posix(): suite.fingerprint(p)
        for p in sorted(project.rglob("*")) if p.is_file()}))
    suite.import_project(engine, project, run)
    for label in (["nc044"] if args.nc044 else ["s", "d", "sm", "dm", "sx", "dx", "smx", "dmx"]):
        folder = run / label
        folder.mkdir()
        env = suite.environment(project / "builds/verify/routes" / label)
        if args.nc044:
            phases = ("kitchen", "window", "picnic", "reopen")
            options = ["--nc044"]
        else:
            phases = ("seed", "resume", "readback", "complete", "post")
            options = ["--r03"] + [flag for char, flag in (
                ("d", "--delegate"), ("m", "--meal"), ("x", "--manual")) if char in label]
        pids = [stage(engine, project, folder / phase, env, label, phase, options) for phase in phases]
        if len(set(pids)) != len(phases):
            raise RuntimeError(f"阶段进程号重复 {pids}")


if __name__ == "__main__":
    main()
