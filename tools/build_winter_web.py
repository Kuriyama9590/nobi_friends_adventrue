"""五小只过圣诞 Web 单线程构建，沿用正式试玩包的依赖与模型检查。"""
import argparse
from datetime import datetime
import hashlib
import json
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
WEB_FILES = ("index.html", "index.js", "index.pck", "index.wasm", "index.png", "index.icon.png",
             "index.apple-touch-icon.png", "index.audio.worklet.js", "index.audio.position.worklet.js")


def once(text, source, target):
    if text.count(source) != 1:
        raise ValueError(f"请检查 Godot 4.8 单线程模板，预期只有一处 {source[:65]!r}")
    return text.replace(source, target)


def prepare_site(site):
    """只修改已核对版本的导出副本。拒绝带有其他文件或未知加载器的结果。"""
    if {f.name for f in site.iterdir()} != set(WEB_FILES):
        raise ValueError(f"网页资源清单不符，请检查 {site}")
    for name in WEB_FILES:
        file = site / name
        if not file.is_file() or file.is_symlink() or file.stat().st_size < 1024:
            raise ValueError(file)
    index = site / "index.html"
    html = index.read_text("utf-8")
    if not re.search(r'GODOT_THREADS_ENABLED\s*=\s*false', html):
        raise ValueError("需要单线程 Web 模板")
    config = json.loads(re.search(r'const GODOT_CONFIG = (.+);', html)[1])
    for key in ("index.pck", "index.wasm"):
        if config["fileSizes"][key] != (site / key).stat().st_size:
            raise ValueError(f"{key} 文件长度不符")
    head = (ROOT / "tools/winter_web_head.html").read_text("utf-8")
    for old, new in (
        ('<html lang="en">', '<html lang="zh-CN">'),
        ('initial-scale=1.0"', 'initial-scale=1.0, viewport-fit=cover"'),
        ("</head>", head + "\n</head>"),
        ("engine.startGame({", "WinterWeb.start(() => engine.startGame({\n\t\t\t'onExit': WinterWeb.exit,"),
        ("}, displayFailureNotice);", "}), displayFailureNotice);"),
        ("statusProgress.max = total;", "statusProgress.max = total; winterProgress(current,total);"),
        ("statusOverlay.remove();", "statusOverlay.remove(); winterReady();"),
        ("console.error(err);", "winterReady(); console.error(err);"),
        ("An unknown error occurred.", "小屋没能加载，请检查网络和浏览器设置。"),
        ("Your browser does not support the canvas tag.", "当前浏览器无法显示游戏画面。"),
        ("Your browser does not support JavaScript.", "请在浏览器中启用 JavaScript。"),
        ("Error\\nThe following features required to run Godot projects on the Web are missing:",
         "请用支持下列功能的新版 Safari、Chrome 或 Edge 打开："),
    ):
        html = once(html, old, new)
    # Godot 4.8 的 force_fs_sync 仅安排下一帧写入，原模板也会忽略读取失败。
    # 监听实际 syncfs 回执，挂起前立即入队。读取失败时停止启动，避免覆盖既有档案。
    loader = site / "index.js"
    loader.write_text(prepare_loader(loader.read_text("utf-8")), "utf-8", newline="\n")
    index.write_text(html, "utf-8", newline="\n")
    hashes = []
    for name in WEB_FILES:
        digest = hashlib.sha256()
        with (site / name).open("rb") as f:
            for block in iter(lambda: f.read(1024 * 1024), b""):
                digest.update(block)
        hashes.append(digest.hexdigest() + "  " + name)
    (site.parent / "SHA256SUMS.txt").write_text("\n".join(hashes) + "\n", "utf-8")


def prepare_loader(js):
    """在官方单线程模板的独立导出副本上连接存档、启动与下载错误处理。"""
    # WebKit 在保留上帧画布时，第二帧起可能把最终颜色拷贝判为同一张图。
    # Godot 每帧完整绘制，拍照在提交当前帧前读取视口，不需要跨帧保留画布。
    ctx = 'var ctx=webGLContextAttributes.majorVersion>1?canvas.getContext("webgl2",webGLContextAttributes)'
    js = once(js, ctx, 'webGLContextAttributes.preserveDrawingBuffer=false;' + ctx)
    hook = 'Module["initFS"]=GodotFS.init;'
    js = once(js, hook, hook + "window.WinterWeb.mount(GodotFS,GodotOS);")
    # 保留原有 init 的导出接口，使每层同步异常和异步失败都能到达调用端。
    js = once(js, "promise.then(function (response) {", "return promise.then(function (response) {")
    factory = "Godot(me.config.getModuleConfig(loadPath, cloned)).then(function (module) {"
    js = once(js, factory, "return " + factory)
    js = once(js, "module['initFS'](paths).then(function (err) {",
              "return window.WinterWeb.readFS(module['initFS'](paths)).then(function () {")
    nested = "\n".join("\t" * n + "});" for n in (8, 7, 6))
    js = once(js, "resolve();\n" + nested, "resolve();\n" + nested[:-1] + ".catch(reject);")
    main = "me.rtenv['callMain'](me.config.args);"
    js = once(js, main, "window.WinterWeb.enter(); " + main)
    # 两个大文件都先按清单长度完整接收。模板对 wasm 的流 clone 会留下未读分支，
    # 在繁忙的主线程上可能导致 Chromium 报网络取消。只给编译器一份内存响应。
    request = "return fetch(file).then(function (response) {"
    js = once(js, request, "if (fileSize > 0 && ((!raw && file.endsWith('.pck')) || "
              "(raw && file.endsWith('.wasm')))) { "
              "return window.WinterWeb.readPack(file, tracker[file], fileSize).then(buffer => "
              "raw ? new Response(buffer, {headers:{'content-type':'application/wasm'}}) : buffer); }\n\t\t" + request)
    js = once(js, "const cloned = new Response(response.clone().body, { 'headers': [['content-type', 'application/wasm']] });",
              "const cloned = response;")
    # 读取中途断开也必须结束流，由原模板的有限重试和加载失败提示接手。
    progress = "onloadprogress(reader, controller).then(function () {\n\t\t\t\t\tcontroller.close();\n\t\t\t\t});"
    return once(js, progress, progress[:-3] + "}, function (error) { controller.error(error); });")


def portable(site, stage):
    """便携包只收九份校验过的网页资源、启动器、说明和许可。"""
    out = site.parent
    tools = ROOT / "tools"
    font = ROOT / "game/snow_street/diary"
    files = {"site/" + name: site / name for name in WEB_FILES}
    for path in (out / "SHA256SUMS.txt", tools / "serve_winter_web.py", tools / "serve_winter_web.cmd",
                 stage / "Godot-NOTICES.txt", font / "ChillRoundF-OFL.txt", font / "MaokenAssortedSans-Lite-OFL.txt"):
        files[path.name] = path
    instructions = """五小只过圣诞 · 本机网页试玩

完整解压到本机文件夹。需要 Python 3.10 或更新版本和支持 WebGL 2 的新版浏览器。
Windows 双击 serve_winter_web.cmd。其他系统在解压目录运行 python3 -I -S -B -X utf8 serve_winter_web.py。
看到校验成功提示后，在同一台电脑打开 http://127.0.0.1:8765/ 。游戏首次载入需要一点时间。
请保留启动窗口。直接双击 index.html 或从手机访问电脑上的地址都无法进入。

存档留在当前浏览器中。下次请继续使用同一用户、同一浏览器、同一网址。
更换浏览器、清理站点数据、隐私浏览或重装系统可能使进度无法找回。
点菜单里的「存档与设置」再点「保存」，等到浏览器确认保存成功，再关闭页面。
在同一页选「备份与同步」可导出 .cfg 进度。换设备后先进入对应的家庭，再导入核对。
两种家庭的进度分开，照片原图请另存。云存档按钮只连接另行启动的本机同步服务。
关闭游戏页后，回到启动窗口按 Ctrl+C 停止服务。服务只监听本机，不会对外发布。
"""
    path = out / "winter-web.zip"
    with zipfile.ZipFile(path, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for name, src in files.items():
            if not src.is_file() or src.is_symlink() or not src.stat().st_size:
                raise ValueError(f"缺少交付文件 {name}")
            z.write(src, name)
        z.writestr("开始试玩.txt", instructions.encode("utf-8-sig"))
    with zipfile.ZipFile(path) as z:
        if set(z.namelist()) != set(files) | {"开始试玩.txt"} or z.testzip():
            raise ValueError("便携包内容校验未通过")
        for name, src in files.items():
            if z.getinfo(name).file_size != src.stat().st_size:
                raise ValueError(f"便携包文件长度不符 {name}")
    with path.open("rb") as f:
        digest = hashlib.sha256()
        for block in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(block)
    path.with_suffix(".zip.sha256").write_text(digest.hexdigest() + "  " + path.name + "\n", "ascii")
    print(path, path.stat().st_size, "bytes")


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
    s = once(s, '"Mobile"', '"GL Compatibility"').replace('="mobile"', '="gl_compatibility"')
    # 4.8 的无线程模板仍会为物理步和并行剔除分配任务组，但未编译回收分支。
    # 小屋移动与碰撞由自己的通行图负责，网页无需给空的物理世界分配任务。
    s = once(s, 'anti_aliasing/quality/msaa_2d=2',
             'anti_aliasing/quality/msaa_2d=0\nlimits/spatial_indexer/threaded_cull_minimum_instances=65536')
    if "[physics]" in s:
        raise ValueError("请核对试玩工程已有的物理配置")
    s += '\n[physics]\n\n2d/physics_engine="Dummy"\n3d/physics_engine="Dummy"\n'
    # 设备拒绝 Web Audio 时 Dummy 驱动没有 Sample 播放器，沿用流式混音。
    if "[audio]" in s:
        raise ValueError("请核对试玩工程已有的音频配置")
    s += "\n[audio]\n\ngeneral/default_playback_type.web=0\n"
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
    prepare_site(site)
    print(site, sum(p.stat().st_size for p in site.iterdir()), "bytes")
    if args.portable:
        portable(site, stage)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, help="调试用，复用已验收的静态快照，不含之后的代码修改")
    parser.add_argument("--templates", type=Path, default=WORK/"templates.tpz")
    parser.add_argument("--godot", type=Path, default=ENGINE)
    parser.add_argument("--version", default="0.6.2")
    parser.add_argument("--portable", action="store_true", help="生成经校验的本机试玩压缩包，附启动脚本和许可")
    build(parser.parse_args())
