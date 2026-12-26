"""按已验证的圣诞篇依赖清单组装干净的 Linux 工作包，不联网。"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import zipfile

from winter_worker.input_guard import check_closure, check_tests

ROOT = Path(__file__).resolve().parents[1]
ART_JSON = {"art/manifest.json", "art/materials/palette.json", "art/outfits/catalog.json",
            "art/props/plush/index.json"}
EXT = {".gd", ".uid", ".glb", ".tscn", ".scn", ".tres", ".res", ".gdshader",
       ".gdshaderinc", ".png"}
ICONS = ("winter_arrival.png", "winter_icon.png", "winter_monochrome.png", "winter_adaptive.png")
BUILD_CHECKS = (
    "tools/prepare_winter_meshes.gd", "tools/prepare_winter_cast.gd",
    "game/tests/snow_pack_art.gd", "game/tests/snow_pack_outfits.gd",
    "game/tests/snow_pack_title.gd", "game/tests/friend_version.gd",
)


def regular(root, key):
    path = root / key
    if not path.is_file() or path.is_symlink() or not path.resolve().is_relative_to(root.resolve()):
        raise ValueError(f"文件缺失或链接越界 {key}")
    return path


def validate(key):
    rel = PurePosixPath(key)
    if (key != rel.as_posix() or "\\" in key or ":" in key or len(rel.parts) < 2
            or any(not s or s.startswith(".") for s in rel.parts)
            or rel.parts[0] not in {"art", "actor", "nobi_study", "snow_street"}
            or (rel.parts[0] == "actor" and key not in {"actor/art.gd", "actor/art.gd.uid"})
            or (rel.suffix not in EXT and key not in ART_JSON)):
        raise ValueError(f"非圣诞篇文件 {key}")


def sources(stage):
    manifest = regular(stage, "manifest.txt").read_text(encoding="utf-8-sig")
    rows = [s[4:] for s in manifest.splitlines() if s.startswith("  + ")]
    if not rows or "结果: 成功" not in manifest or "PACK_TITLE_OK" not in manifest:
        raise ValueError("需要成功的打包记录")
    if len(set(k.casefold() for k in rows)) != len(rows) or not ART_JSON.issubset(rows):
        raise ValueError("重名或缺少美术清单")
    if "snow_street/life.tscn" not in rows or "snow_street/playtest.gd" not in rows:
        raise ValueError("缺少圣诞篇入口")
    # 清单只规定依赖范围。两处大场景在暂存时会被重烘，不能直接拿暂存字节作开发源。
    check_closure(["project/" + k for k in (*rows, *ICONS, "project.godot", "export_presets.cfg")] +
                  ["WinterDemo.ico", "Godot-NOTICES.txt"] + ["checks/" + PurePosixPath(k).name for k in BUILD_CHECKS])
    for key in rows:
        validate(key)
        regular(stage / "project", key)
        yield "project/" + key, regular(ROOT / "game", key)
    for name in (*ICONS, "project.godot", "export_presets.cfg"):
        yield "project/" + name, regular(stage / "project", name)
    for name in ("WinterDemo.ico", "Godot-NOTICES.txt"):
        yield name, regular(stage, name)
    for key in BUILD_CHECKS:
        yield "checks/" + PurePosixPath(key).name, regular(ROOT, key)


def read_source(key, file):
    raw = file.read_bytes()
    if key == "project/export_presets.cfg":
        raw, n = re.subn(rb'(?m)^application/icon="[^"]*"', b'application/icon="../WinterDemo.ico"', raw)
        if n != 1 or b'custom_template/release=""' not in raw or b'codesign/enable=false' not in raw:
            raise ValueError("需要 StageOnly 的未签名导出预设")
    if key == "project/project.godot" and (b'run/main_scene="res://snow_street/life.tscn"' not in raw or
                                          b'config/version="0.5.0"' not in raw):
        raise ValueError("主场景不匹配")
    if key.endswith("/playtest.gd") and b'const SERVICE:=""' not in raw:
        raise ValueError("联网地址未清空")
    if file.suffix in {".gd", ".godot", ".cfg", ".json", ".tscn", ".tres", ".gdshader", ".gdshaderinc", ".py"}:
        if re.search(rb"(?i)([A-Z]:[\\/](Users|projects)[\\/]|BEGIN [A-Z ]*PRIVATE KEY|"
                     rb"(password|api_key|secret|access_token)\s*[:=]+\s*['\"][^'\"]{8,})", raw):
            raise ValueError(f"发现本地信息，需检查 {key}")
    return raw


def build(stage, target, previous=None):
    files = list(sources(stage))
    old = json.loads(previous.read_text(encoding="utf-8")) if previous else {}
    digests = {}
    with zipfile.ZipFile(target, "x", compression=zipfile.ZIP_STORED) as z:
        for name, file in files:
            raw = read_source(name, file)
            digest = hashlib.sha256(raw).hexdigest()
            digests[name] = digest
            if old.get(name) != digest:
                z.writestr(name, raw)
        if old and old.keys() != digests.keys():
            raise ValueError("清单成员增减，请生成新工作包")
        payload = json.dumps(digests, ensure_ascii=False, indent=2) + "\n"
        z.writestr("sources.json", payload)
        print(f"清单 {len(digests)} 项，传输 {len(z.filelist)-1} 项")
    target.with_suffix(".json").write_text(payload, encoding="utf-8")
    print(target.name, target.stat().st_size)



def build_suite(target):
    """测试脚本逐个取自无头套件白名单，额外夹具只带固定文件。"""
    suite = "game/tests/verify_snow_suite.py"
    script = regular(ROOT, suite).read_text(encoding="utf8")
    cases = re.search(r'(?s)^.*?CASES = """(.*?)"""', script)
    if not cases or not all(re.fullmatch(r"[a-z0-9_]+", s) for s in cases[1].split()):
        raise ValueError("无头套件清单格式已变，请复查")
    selected = {suite, "game/nobi_study/ensemble.gd", "game/nobi_study/relay.gd",
                "game/snow_street/tale_movie.gd", "tools/pack_snow_street.gd",
                "game/builds/verify/street-bake/scene.json", "game/builds/art-work/menu_items/index.json",
                "game/builds/verify/gate-walk23/walk_head.gd", "game/builds/verify/gate-walk23/district_head.scn"}
    selected.update("game/tests/snow_" + case + ".gd" for case in cases[1].split())
    checked = {name: read_source(name, regular(ROOT, name)) for name in sorted(selected)}
    check_tests(checked, checked.__getitem__)
    with zipfile.ZipFile(target, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for name, data in checked.items():
            z.writestr(name, data)
    print("回归脚本与夹具", len(selected))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("stage", type=Path, help="已验收的 StageOnly 目录，用它的文件名读取当前源码")
    p.add_argument("output", type=Path, help="新建 zip 工作包")
    p.add_argument("--previous", type=Path, help="同一闭包上次生成的 JSON，仅传差异")
    p.add_argument("--tests", type=Path, help="另存圣诞篇无头回归脚本及固定夹具包")
    a = p.parse_args()
    build(a.stage, a.output, a.previous)
    if a.tests:
        build_suite(a.tests)
