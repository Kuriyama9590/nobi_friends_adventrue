"""五小只过圣诞 Web 单线程构建，沿用正式试玩包的依赖与模型检查。"""
import argparse
from datetime import datetime
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / "game/builds/web-work"
ENGINE = Path(os.environ.get("LOCALAPPDATA", "")) / "Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe"
TEMPLATE = "web_nothreads_release.zip"
DIGEST = "db4f4b1b66353f7e33e0f190dc2e608e50970a1995e8ad9628e8d2852e57105a"


def build(args):
    out = WORK / datetime.now().strftime("web-%Y%m%d-%H%M%S")
    site = out / "site"
    site.mkdir(parents=True)
    print(out, flush=True)
    app = out / "appdata"
    tpl = app / "Godot/export_templates/4.8.stable" / TEMPLATE
    tpl.parent.mkdir(parents=True)
    src = args.templates
    if src.suffix == ".tpz":
        with zipfile.ZipFile(src) as z:
            tpl.write_bytes(z.read("templates/" + TEMPLATE))
    else:
        shutil.copyfile(src, tpl)
    if hashlib.sha256(tpl.read_bytes()).hexdigest() != DIGEST:
        raise ValueError("请使用 Godot 4.8 stable 官方单线程 Web 模板")
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    stage = args.stage
    if not stage:
        subprocess.run(["pwsh", "-NoProfile", "-File", "tools/build_winter_demo.ps1",
                        "-StageOnly", "-Version", args.version, "-OutRoot", str(out / "stages")],
                       cwd=ROOT, check=True, creationflags=flags)
        stage, = (out / "stages").iterdir()
    if not (stage / "manifest.txt").read_text("utf-8-sig").strip().endswith("结果: 成功"):
        raise ValueError("暂存未通过检查")
    project = out / "project"
    shutil.copytree(stage / "project", project)
    cfg = project / "project.godot"
    s = cfg.read_text("utf-8-sig")
    if 'run/main_scene="res://snow_street/life.tscn"' not in s:
        raise ValueError("请检查试玩入口")
    s = s.replace('"Mobile"', '"GL Compatibility"').replace('="mobile"', '="gl_compatibility"')
    cfg.write_text(s, "utf-8")
    preset = project / "export_presets.cfg"
    filters = next(l for l in preset.read_text("utf-8-sig").splitlines() if l.startswith("include_filter="))
    preset.write_text(f"""[preset.0]
name="WinterWeb"
platform="Web"
runnable=true
export_filter="all_resources"
exclude_filter=""
{filters}
export_path="../site/index.html"

[preset.0.options]
variant/thread_support=false
variant/extensions_support=false
texture_format/s3tc_bptc=true
texture_format/etc2_astc=true
html/canvas_resize_policy=2
html/experimental_virtual_keyboard=true
progressive_web_app/enabled=false
""", "utf-8")
    for name, command in [("import", ["--import"]), ("export", ["--export-release", "WinterWeb", str(site/"index.html")])]:
        log = out / (name + ".log")
        with log.open("wb") as f:
            p = subprocess.run([args.godot, "--headless", "--audio-driver", "Dummy", "--path", project, *command],
                               env=dict(os.environ, APPDATA=str(app), LOCALAPPDATA=str(app)),
                               stdout=f, stderr=subprocess.STDOUT, creationflags=flags, timeout=1200)
        if p.returncode or "ERROR:" in log.read_text("utf-8", errors="replace"):
            raise RuntimeError(f"请核查 {log}")
    for suffix in ["html", "js", "pck", "wasm"]:
        file = site / ("index." + suffix)
        if file.stat().st_size < 1024:
            raise ValueError(file)
    index = site / "index.html"
    html = index.read_text("utf-8")
    if not re.search(r'GODOT_THREADS_ENABLED\s*=\s*false', html) or "engine.startGame({" not in html:
        raise ValueError("Web 模板不匹配")
    html = html.replace("</head>", (ROOT / "tools/winter_web_head.html").read_text("utf-8") + "\n</head>")
    html = html.replace("engine.startGame({", "winterStart(() => engine.startGame({").replace(
        "}, displayFailureNotice);", "}, displayFailureNotice), displayFailureNotice);")
    html = html.replace("statusProgress.max = total;", "statusProgress.max = total; winterProgress(current,total);")
    html = html.replace("statusOverlay.remove();", "statusOverlay.remove(); winterReady();")
    html = html.replace("console.error(err);", "winterReady(); console.error(err);")
    html = html.replace("The following features required to run Godot projects on the Web are missing:",
                        "请用支持下列功能的新版 Safari、Chrome 或 Edge 打开：")
    index.write_text(html, "utf-8")
    print(site, sum(p.stat().st_size for p in site.iterdir()), "bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, help="调试用，复用已验收的静态快照，不含之后的代码修改")
    parser.add_argument("--templates", type=Path, default=WORK/"templates.tpz")
    parser.add_argument("--godot", type=Path, default=ENGINE)
    parser.add_argument("--version", default="0.6.2")
    build(parser.parse_args())
