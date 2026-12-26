"""在圣诞篇专用 Linux 目录内验证工作包、构建、复读并产出回传清单。"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import zipfile

from input_guard import check_closure, check_tests

HERE = Path(__file__).resolve().parent
VERSION = "0.5.0"
EXE = "582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb"
APK = "6318a9e7dc145a42da13f5223402efc3012dac2bafab33844ffcf4b876e34e48"
FONTS = ("ChillRoundF-OFL.txt", "MaokenAssortedSans-Lite-OFL.txt")
BANNED = re.compile(r"(^|/)(tests|builds|\.git)/|\.(p12|jks|keystore|dpapi|pem)$", re.I)
SOURCE = re.compile(r"(?:project/(?:actor|art|snow_street|nobi_study)/.+|project/(?:winter_(?:arrival|adaptive|icon|monochrome)\.png|project\.godot|export_presets\.cfg)|Godot-NOTICES\.txt|WinterDemo\.ico|checks/[\w]+\.gd)")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def save(path, data):
    with path.open("x", encoding="utf8") as out:
        json.dump(data, out, ensure_ascii=False, indent=2)
        out.write("\n")


def safe_name(name):
    p = PurePosixPath(name)
    require(p.as_posix() == name and not p.is_absolute() and ".." not in p.parts and
            "\\" not in name and ":" not in name and name not in ("", "."), name)


def archive_names(z):
    names = z.namelist()
    require(len({s.casefold() for s in names}) == len(names), "包含重名文件")
    for name in names:
        safe_name(name.rstrip("/"))
        require(z.getinfo(name).external_attr >> 28 != 10, "不允许归档内链接")
    return set(names)


def unpack(base, delta, root):
    # 仅向全新目录写入。先核对闭包，再逐文件验证对应版本。
    with zipfile.ZipFile(base) as z:
        original = json.loads(z.read("sources.json"))
        check_closure(original)
        require(archive_names(z) == set(original) | {"sources.json"}, "基础包成员不符")
        for key in original:
            safe_name(key)
            require(SOURCE.fullmatch(key) and not BANNED.search(key), key)
        require({"project/project.godot", "project/snow_street/life.tscn",
                 "project/art/manifest.json", "project/snow_street/playtest.gd"} <= set(original), "缺少入口")
        for key, sha in original.items():
            raw = z.read(key)
            require(hashlib.sha256(raw).hexdigest() == sha, key)
            f = root / key
            f.parent.mkdir(parents=True, exist_ok=True)
            with f.open("xb") as out:
                out.write(raw)
    current = original
    if delta:
        with zipfile.ZipFile(delta) as z:
            current = json.loads(z.read("sources.json"))
            require(original.keys() == current.keys(), "增量清单增减成员，需新基础包")
            changed = {k for k in original if original[k] != current[k]}
            require(archive_names(z) == changed | {"sources.json"}, "增量成员不符")
            for key in changed:
                raw = z.read(key)
                require(hashlib.sha256(raw).hexdigest() == current[key], key)
                (root / key).write_bytes(raw)
    for key, sha in current.items():
        require(digest(root / key) == sha, key)
    save(root / "sources.json", current)
    print(f"VERIFIED files={len(current)}", flush=True)
    return current


def run_env(root):
    env = os.environ.copy()
    for var, sub in (("HOME", "home"), ("XDG_DATA_HOME", "appdata"), ("APPDATA", "appdata"),
                     ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache"), ("TMPDIR", "tmp")):
        folder = root / sub
        folder.mkdir(parents=True, exist_ok=True)
        env[var] = str(folder)
    for sub in ("out", "logs"):
        (root / sub).mkdir(exist_ok=True)
    return env


def run(root, key, args, proof=(), timeout=1000):
    log = root / "logs" / (key + ".log")
    with log.open("xb") as out:
        proc = subprocess.run(args, env=run_env(root), cwd=root, stdin=subprocess.DEVNULL,
                              stdout=out, stderr=subprocess.STDOUT, timeout=timeout)
    data = log.read_text(encoding="utf8", errors="replace")
    if proc.returncode or re.search(r"(?m)^\s*((SCRIPT |SHADER )?ERROR:|FATAL|WARNING: .*ObjectDB.*leak)", data):
        print(data[-1300:], file=sys.stderr)
        raise ValueError(f"{key} 失败，见 {log}")
    for expected in proof:
        matches = re.findall("^(?:" + expected + ")$", data, re.M)
        require(len(matches) == 1, f"校验未通过 {key} / {expected}，见 {log}")
        print(matches[0], flush=True)
    return data


def godot(root, key, args, proof=(), pack=None, android=False):
    # Android 编辑器工具会启动 adb，只在临时 PID 和网络空间内工作。
    cmd = []
    if android:
        cmd = ["unshare", "--mount", "--propagation", "private", "--net", "--pid", "--fork",
               "--kill-child=TERM", "--mount-proc", "bash", "-c", 'ip link set dev lo up && exec "$@"', "--"]
    cmd.extend([os.environ["G"], "--headless", "--audio-driver", "Dummy"])
    cmd.extend(["--main-pack", str(pack)] if pack else ["--path", str(root / "project")])
    return run(root, key, [*cmd, *map(str, args)], proof)


def art(root, checks, pack=None, android=False):
    mode = "embedded" if pack else "stage"
    data = godot(root, mode, ["--script", checks / "snow_pack_art.gd", "--", "--" + mode, VERSION],
                 ["PACK_TEXTURES png=512 materials=7", "PACK_ART mode=" + mode + " glb=226 json=4 errors=0",
                  "PACK_CONTENT sha256=[a-f0-9]{64} rigs=5 identities=62 actors=74"], pack, android)
    return re.search(r"^PACK_CONTENT sha256=([a-f0-9]{64}) ", data, re.M)[1]


def baseline(root, preset, android=False):
    # 独立走一次数据包导出。用它确定预期文件和摘要，不能让待验 APK 或 EXE 自报包内清单。
    dest = root / "out/baseline.zip"
    godot(root, "baseline", ["--export-pack", preset, dest], android=android)
    with zipfile.ZipFile(dest) as z:
        files = {k: hashlib.sha256(z.read(k)).hexdigest() for k in sorted(archive_names(z))}
    require("project.binary" in files and "snow_street/winter_cast.res" in files, "数据包导出不完整")
    print("BASELINE", preset, len(files), flush=True)
    return files


def windows(work, root):
    path = root / "project"
    cfg = path / "export_presets.cfg"
    script = cfg.read_text(encoding="utf8")
    exe = work / "opt/templates/windows_release_x86_64.exe"
    require(digest(exe) == EXE, "Windows 模板摘要不符")
    require('custom_template/release=""' in script and 'codesign/enable=false' in script, "只支持未签名模板")
    script = script.replace('custom_template/release=""', f'custom_template/release="{exe}"')
    cfg.write_text(script.replace("../WinterDemo.ico", str(root / "WinterDemo.ico")), encoding="utf8")
    checks = root / "checks"
    godot(root, "import", ["--import"])
    content = art(root, checks)
    for tag, file, proof, args in [
        ("geometry", "prepare_winter_meshes", "WINTER_MESHES .* errors=0", ["--", "--winter-stage"]),
        ("cast", "prepare_winter_cast", "WINTER_CAST parts=36 .* errors=0", ["--", "--winter-stage"]),
        ("five", "friend_version", "Approved cast 5 actors, 0 errors", ["--quit-after", "200"]),
        ("closet", "snow_pack_outfits", "PACK_WARDROBE checks=[1-9][0-9]* errors=0",
         ["--quit-after", "1800", "--", "--free-life", "--isolated"]),
        ("launch", "snow_pack_title", "PACK_TITLE_OK", ["--quit-after", "460", "--", "--isolated"]),
    ]:
        godot(root, tag, ["--script", checks / (file + ".gd"), *args], [proof])
    output = root / "out"
    demo = output / "WinterDemo.exe"
    godot(root, "windows", ["--export-release", "WinterDemo", demo])
    require(art(root, checks, demo) == content, "Windows 内嵌资源与导出前不一致")
    checksum = digest(demo)
    portable = output / "portable.zip"
    with zipfile.ZipFile(portable, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=2) as z:
        z.write(demo, demo.name)
        z.writestr("WinterDemo.exe.sha256", f"{checksum}  WinterDemo.exe\n")
        z.write(root / "Godot-NOTICES.txt", "Godot-NOTICES.txt")
        for name in FONTS:
            z.write(HERE / name, name)
    return {"exe": checksum, "portable": digest(portable), "content": content,
            "payload": baseline(root, "WinterDemo")}

def android(work, source, root):
    path = root / "project"
    checks = source / "checks"
    template = work / "opt/templates/android_release.apk"
    require(digest(template) == APK, "Android 模板摘要不符")
    for sub in ("actor", "art", "nobi_study", "snow_street"):
        shutil.copytree(source / "project" / sub, path / sub)
    for name in ("winter_arrival.png", "winter_adaptive.png", "winter_monochrome.png", "winter_icon.png"):
        shutil.copyfile(source / "project" / name, path / name)
    config = (source / "project/project.godot").read_text(encoding="utf8")
    require(config.count("[rendering]") == 1, "渲染配置不完整")
    (path / "project.godot").write_text(config.replace("[rendering]",
        "[rendering]\ntextures/vram_compression/import_etc2_astc=true"), encoding="utf8")
    shutil.copyfile(source / "Godot-NOTICES.txt", path / "Godot-NOTICES.txt")
    for name in FONTS:
        shutil.copyfile(HERE / name, path / "snow_street/diary" / name)
    preset = (HERE / "android.cfg").read_text(encoding="utf8")
    require("package/signed=false" in preset and "permissions/internet=false" in preset, "只支持离线未签名导出")
    (path / "export_presets.cfg").write_text(preset.replace("__TEMPLATE__", str(template)), encoding="utf8")
    java, sdk = work / "opt/jdk21", work / "opt/android"
    os.environ.update(JAVA_HOME=str(java), ANDROID_HOME=str(sdk), ANDROID_SDK_ROOT=str(sdk),
                      PATH=f'{java}/bin:{sdk}/platform-tools:' + os.environ["PATH"],
                      ANDROID_ADB_SERVER_PORT="5963", JAVA_TOOL_OPTIONS="-XX:ActiveProcessorCount=4")
    folder = root / "config/godot"
    folder.mkdir(parents=True)
    (folder / "editor_settings-4.8.tres").write_text(
        '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        f'export/android/android_sdk_path = "{sdk}"\nexport/android/java_sdk_path = "{java}"\n', encoding="utf8")
    godot(root, "import", ["--import"], android=True)
    content = art(root, checks, android=True)
    apk = root / "out/unsigned.apk"
    godot(root, "android", ["--export-release", "WinterAndroid", apk], android=True)
    output = root / "out/assets.zip"
    # 引擎只能把 assets/ 下的文件当作资源根目录。原字节不变，只在私有副本中去掉一层前缀。
    imports = {}
    with zipfile.ZipFile(apk) as z, zipfile.ZipFile(output, "x") as pack, zipfile.ZipFile(template) as abi:
        entries = archive_names(z)
        for entry in sorted(entries):
            require(not BANNED.search(entry), entry)
            if entry.endswith((".dex", ".so", ".jar")):
                require(z.read(entry) == abi.read(entry), "可执行内容偏离发行模板 " + entry)
            if entry.startswith("assets/") and not entry.endswith("/"):
                pack.writestr(entry[7:], z.read(entry))
        for source_file in (path / "art").rglob("*"):
            if source_file.suffix not in (".glb", ".png"):
                continue
            key = source_file.relative_to(path).as_posix()
            suffix = "scn" if key.endswith(".glb") else "ctex"
            pattern = rf'(?m)^path="res://(\.godot/imported/[^/"]+\.{suffix})"'
            ref = re.search(pattern, z.read("assets/" + key + ".import").decode("utf8"))
            require(ref and "\\" not in ref[1] and ":" not in ref[1], "映射错误 " + key)
            local = digest(path / ref[1])
            require(local == hashlib.sha256(z.read("assets/" + ref[1])).hexdigest(), "导出资源不符 " + key)
            imports[key] = {"target": ref[1], "sha256": local}
    require(sum(s.endswith(".glb") for s in imports) == 226 and
            sum(s.endswith(".png") for s in imports) == 512, "安卓模型或贴图数量不符")
    require(art(root, checks, output) == content, "APK 内嵌资源与导出前不一致")
    return {"unsigned": digest(apk), "template": APK, "imports": imports, "content": content,
            "payload": baseline(root, "WinterAndroid", android=True)}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("name", help="新建 runs 子目录名")
    ap.add_argument("base", type=Path, help="冬季最小源包")
    ap.add_argument("--delta", type=Path, help="基于上述基础包的单个增量")
    ap.add_argument("--tests", type=Path, help="提供审核过的测试包时仅跑无头回归")
    ap.add_argument("--jobs", type=int, default=5, choices=range(1, 9))
    args = ap.parse_args()
    os.umask(0o077)
    work = Path(os.environ["W"]).resolve()
    require(sys.platform == "linux" and work == Path.cwd() and
            (work / ".worker").read_text().strip() == "winter-050", "需在已部署的私有工作目录运行")
    require(re.fullmatch("[a-z][a-z0-9_-]{0,44}", args.name), "无效批次")
    require(not (os.sched_getaffinity(0) - (set(range(80)) - {0, 1, 20, 21, 41, 49, 60, 61}))
            and re.search(r":cpuset:/winter050-\d+$", Path("/proc/self/cgroup").read_text(), re.M),
            "请通过 tools/cpus 在专用节点启动，禁止无上限运行")
    root = work / "runs" / args.name
    root.mkdir()
    run_env(root)
    sources = unpack(args.base, args.delta, root)
    if args.tests:
        suite(root, args.tests, args.jobs)
        return
    phone = work / "runs" / (args.name + "_android")
    phone.mkdir()
    run_env(phone)
    win = windows(work, root)
    mobile = android(work, root, phone)
    receipt = dict(version=VERSION, code=500, sources=sources, windows=win, android=mobile)
    save(root / "out/receipt.json", receipt)
    for f in [root / "out/receipt.json", root / "out/portable.zip", phone / "out/unsigned.apk"]:
        print(digest(f), f.name, flush=True)

def suite(root, archive, jobs):
    project = root / "project"
    require(not (project / "snow_street/winter_cast.res").exists(), "回归需开发源，不能使用烘焙后的包")
    config = project / "project.godot"
    text = config.read_text(encoding="utf-8-sig")
    # 模型快检按游戏标题区分阶段。开发副本不应触发仅打包后存在的 36 处远景索引检查。
    old = 'config/name="五小只过圣诞"'
    require(text.count(old) == 1, "源项目名不符")
    config.write_text(text.replace(old, 'config/name="五小只的训练场"'), encoding="utf8")
    (project / "builds").mkdir()
    (project / "builds/.gdignore").touch()
    (project / "tests").mkdir()
    with zipfile.ZipFile(archive) as z:
        names = archive_names(z)
        check_tests(names, z.read)
        for key in sorted(names):
            require(re.fullmatch(r"game/tests/(?:snow_[a-z0-9_]+\.gd|verify_snow_suite\.py)|"
                                 r"game/nobi_study/(?:ensemble|relay)\.gd|game/snow_street/tale_movie\.gd|"
                                 r"game/builds/(?:verify/(?:street-bake/scene\.json|gate-walk23/(?:walk_head\.gd|"
                                 r"district_head\.scn))|art-work/menu_items/index\.json)|tools/pack_snow_street\.gd", key),
                    "额外文件未审核 " + key)
            target = project / key[5:] if key.startswith("game/") else root / key
            if target.exists():
                require(target.read_bytes() == z.read(key), "回归包不得改写被测源码 " + key)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open("xb") as out:
                out.write(z.read(key))
    game = root / "game"
    project.rename(game)
    # 在最终路径导入，让 Godot 的缓存与 user:// 隔离检查指向同一副本。
    run(root, "import", [os.environ["G"], "--headless", "--audio-driver", "Dummy",
                         "--path", str(game), "--import"])
    with (root / "logs/suite.log").open("xb") as out:
        proc = subprocess.run([sys.executable, "-B", "-X", "utf8", str(game / "tests/verify_snow_suite.py"),
                               "--jobs", str(jobs), "--godot", os.environ["G"]], cwd=root, env=run_env(root),
                              stdout=out, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, timeout=7200)
    rows = (root / "logs/suite.log").read_text(encoding="utf8").splitlines()
    print("\n".join(s for s in rows if re.search(r" FAIL | PARTIAL |/report\.md ", s)))
    raise SystemExit(proc.returncode)


if __name__ == "__main__":
    main()
