"""按圣诞篇依赖清单准备工程。不联网，日常版仅供本机导出。"""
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
# 0.6.0 的缝纫机改从 tailor.res 取。只允许删去被它替代的脚本和同名 UID。
RETIRED_DAILY = ("snow_street/sewing_table.gd", "snow_street/sewing_table.gd.uid")
# 原街区脚本只留给历史素材提取和对照。新包直接读取 Blender 布局。
LAYOUT_BUILDERS = (
    "arcade_gallery", "backyard_handmade", "bridge_handmade", "home_handmade",
    "listening_booth", "river_handmade", "shop_handmade", "snow_architecture",
    "toy_shopfront", "winter_shopfronts", "winter_stalls",
)
RETIRED_LAYOUT = tuple(f"snow_street/{name}.gd{suffix}" for name in LAYOUT_BUILDERS for suffix in ("", ".uid"))
# 0.5 的八份衣帽脚本只用于开发对照。新包只装配 Blender 衣帽库。
WARDROBE_BUILDERS = (
    "counter_mitts", "neighbor_knits", "orchard_folk", "orchard_paws",
    "riverside_folk", "riverside_paws", "vendor_hats", "walker_hats",
)
RETIRED_WARDROBE = tuple(f"snow_street/{name}.gd{suffix}" for name in WARDROBE_BUILDERS for suffix in ("", ".uid"))
DAILY_BASE_DIGEST = "fa2494a6a97c6d5ca935621684abc3b6b9bc5144cbccfb62abe044665b2f0ddb"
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


def _base_rows(rows, version):
    """日常版逐项列出新增依赖。原 0.5.0 名单照旧整份核对。"""
    if version == "0.5.0":
        return rows
    if version not in ("0.6.0", "0.6.1", "0.6.2"):
        raise ValueError("未登记的圣诞篇版本")
    additions = regular(ROOT, "tools/winter_daily_files.txt").read_text(encoding="utf8").splitlines()
    for key in additions:
        validate(key)
        if not key.startswith("snow_street/"):
            raise ValueError(f"日常版新增依赖越界 {key}")
    required = set(additions)
    if len(required) != len(additions) or not required.issubset(rows):
        raise ValueError(f"日常版新增项重复或缺失 {sorted(required.difference(rows))[:5]}")
    if "snow_street/library/tailor.res" not in required or set(RETIRED_DAILY).intersection(rows):
        raise ValueError("日常版的缝纫机须来自裁缝铺模型库，旧建模脚本不能随附")
    layout = {"snow_street/winter_layout.res", "snow_street/winter_fittings.gd", "snow_street/library/street_parts.res"}
    if not layout.issubset(required) or set(RETIRED_LAYOUT).intersection(rows):
        raise ValueError("日常版需完整的 Blender 摆位和街坊零件，不能混入旧街区建模脚本")
    if "art/creatures/winter_looks.res" not in rows or set(RETIRED_WARDROBE).intersection(rows):
        raise ValueError("日常版需完整的街坊衣帽库，不能混入旧衣帽制作脚本")
    if version == "0.6.2":
        # 新版操作由 eve_controls 接管。只在历史名单比对时还原已退出的输入脚本。
        retired = ("snow_street/eve_input.gd", "snow_street/eve_input.gd.uid")
        current = {
            f"snow_street/{name}.gd{suffix}"
            for name in (
                "cloud_save", "river_cut_gles3", "save_desk", "save_desk_view", "save_payload",
                "save_transfer", "touch_walk", "touch_walk_view", "winter_fonts", "winter_web",
            )
            for suffix in ("", ".uid")
        }
        if not current.issubset(rows) or set(retired).intersection(rows):
            raise ValueError("0.6.2 操作、存档与平台依赖不全，或混入旧输入脚本")
        rows = [key for key in rows if key not in current] + list(retired)
    # 编辑器第一次打开源码后才生成 UID，只接收本次新增脚本和着色器的同名侧车。
    sidecars = {k + ".uid" for k in required if k.endswith((".gd", ".gdshader"))}
    return [key for key in rows if key not in required and key not in sidecars]


def sources(stage, *, version="0.5.0"):
    manifest = regular(stage, "manifest.txt").read_text(encoding="utf-8-sig")
    rows = [s[4:] for s in manifest.splitlines() if s.startswith("  + ")]
    if not rows or "结果: 成功" not in manifest or "PACK_TITLE_OK" not in manifest:
        raise ValueError("需要成功的打包记录")
    if len(set(k.casefold() for k in rows)) != len(rows) or not ART_JSON.issubset(rows):
        raise ValueError("重名或缺少美术清单")
    if "snow_street/life.tscn" not in rows or "snow_street/playtest.gd" not in rows:
        raise ValueError("缺少圣诞篇入口")
    # 清单只规定依赖范围。两处大场景在暂存时会被重烘，不能直接拿暂存字节作开发源。
    base = _base_rows(rows, version)
    names = (["project/" + k for k in (*base, *ICONS, "project.godot", "export_presets.cfg")] +
             ["WinterDemo.ico", "Godot-NOTICES.txt"] + ["checks/" + PurePosixPath(k).name for k in BUILD_CHECKS])
    if version in ("0.6.0", "0.6.1", "0.6.2"):
        # 只为核对 1322 项固定名单补回历史项。上面已拒绝实际包里的旧脚本和 UID。
        names.extend("project/" + key for key in (*RETIRED_LAYOUT, *RETIRED_WARDROBE))
        digest = hashlib.sha256(("\n".join(sorted(names)) + "\n").encode("utf8")).hexdigest()
        if digest != DAILY_BASE_DIGEST:
            raise ValueError("日常版基础依赖与已核对的 1322 项名单不符")
        # 把退役项放回比较名单，仍须严格符合 0.5.0。实际产出始终只取上面的清单。
        names.extend("project/" + key for key in RETIRED_DAILY)
    check_closure(names)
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


def read_source(key, file, *, version="0.5.0"):
    if version not in {"0.5.0", "0.6.0", "0.6.1", "0.6.2"}:
        raise ValueError("未登记的圣诞篇版本")
    raw = file.read_bytes()
    if key == "project/export_presets.cfg":
        raw, n = re.subn(rb'(?m)^application/icon="[^"]*"', b'application/icon="../WinterDemo.ico"', raw)
        if n != 1 or b'custom_template/release=""' not in raw or b'codesign/enable=false' not in raw:
            raise ValueError("需要 StageOnly 的未签名导出预设")
    if key == "project/project.godot" and (b'run/main_scene="res://snow_street/life.tscn"' not in raw or
                                          re.findall(rb'(?m)^config/version="([^"]+)"\r?$', raw) != [version.encode()]):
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
