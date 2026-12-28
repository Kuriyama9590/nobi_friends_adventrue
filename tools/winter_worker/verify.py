"""仅在工作站核对回传摘要、当前源码和模板。不会运行安装包或访问签名材料。"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path, PurePosixPath
import zipfile

from build import APK, BANNED, FONTS, VERSION, archive_names, digest, require
from payload_guard import (compare_aligned, local_check, validate_android_layout, validate_game,
                           windows_payload)

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from winter_source_bundle import read_source, regular, sources


DAILY_DIGEST = "410cdb09eec016dd23e3cf2978f77e75d8bffcb9e386d49672f7d950961f5156"


def check_daily_digest(version):
    """0.6.0 新增名单按内容摘要固定，原 112 项加雪人绘本与街区摆位读取入口。
    含推荐、怪味料理、电视角、演出总览和近景操作共 122 项（96 .gd + 23 .res + 3 .gdshader）。
    名单变动须测试岗显式复核并更新摘要；历史复核记录与快照锚点见
    game/builds/verify/glm-pack-060/daily_digest_review.md。0.5.0 不看此表。"""
    if version == "0.5.0":
        return
    root = Path(__file__).resolve().parents[2]
    rows = sorted(x.strip() for x in (root / "tools/winter_daily_files.txt").read_text(encoding="utf8").splitlines()
                  if x.strip())
    require(len(rows) == len(set(rows)), "0.6.0 新增名单出现重复条目")
    profile = {}
    for row in rows:
        profile[PurePosixPath(row).suffix] = profile.get(PurePosixPath(row).suffix, 0) + 1
    require(profile == {".gd": 96, ".res": 23, ".gdshader": 3},
            "0.6.0 新增名单类型画像变动，须显式复核 " + str(sorted(profile.items())))
    require(not any(row.endswith(".uid") for row in rows), "0.6.0 新增名单不得直接列 .uid 侧车")
    require("snow_street/library/front_yard.res" in rows, "0.6.0 前院资源须显式在册")
    require("snow_street/family_snow_book.gd" in rows, "0.6.0 雪人绘本须显式在册")
    require("snow_street/eve_controls.gd" in rows, "平安夜近景操作入口须显式在册")
    require("snow_street/library/hearth_globe.res" in rows, "0.6.0 壁炉礼物资源须显式在册")
    require("snow_street/library/tableware.res" in rows, "0.6.0 餐具资源须显式在册")
    require("snow_street/library/fair_food.res" in rows, "0.6.0 夜市资源须显式在册")
    require("snow_street/library/handgifts.res" in rows, "0.6.0 手礼资源须显式在册")
    require("snow_street/library/notions.res" in rows, "0.6.0 针线包资源须显式在册")
    require("snow_street/library/home_props.res" in rows, "0.6.0 家居资源须显式在册")
    require("snow_street/library/tailor.res" in rows, "0.6.0 裁缝资源须显式在册")
    require("snow_street/library/sleigh_props.res" in rows, "0.6.0 雪橇资源须显式在册")
    require("snow_street/library/eve_props.res" in rows, "0.6.0 平安夜资源须显式在册")
    require("snow_street/library/room_details.res" in rows, "0.6.0 房间细节资源须显式在册")
    require("snow_street/library/street_parts.res" in rows, "0.6.0 街景构件资源须显式在册")
    require("snow_street/winter_fittings.gd" in rows, "0.6.0 街区摆位入口须显式在册")
    missing = [row for row in rows if not (root / "game" / row).exists()]
    require(not missing, "0.6.0 新增名单缺少源文件 " + str(missing[:5]))
    s = ("\n".join(rows) + "\n").encode("utf8")
    require(hashlib.sha256(s).hexdigest() == DAILY_DIGEST, "0.6.0 日常版新增名单变动，须显式复核并更新摘要")

def payload(z, name):
    with z.open(name) as fp:
        result = hashlib.sha256()
        for chunk in iter(lambda: fp.read(1 << 20), b""):
            result.update(chunk)
        return result.hexdigest()


def check_android(package, template, report, src):
    require(digest(template) == report["template"] == APK, "模板错误")
    require(digest(package) == report["unsigned"], "未签名文件与回传摘要不符")
    with zipfile.ZipFile(package) as z, zipfile.ZipFile(template) as stock:
        files, read = validate_android_layout(z, stock, report["payload"])
        validate_game(files, read, src, report, True)
        names = archive_names(z)
        for item in names:
            require(not BANNED.search(item) and not item.upper().endswith((".RSA", ".DSA", ".SF")),
                    "回传件含签名或无关文件 " + item)
        code = {k for k in names if k.lower().endswith((".so", ".dex", ".jar"))}
        baseline = {k for k in stock.namelist() if k.lower().endswith((".dex", ".jar")) or
                    re.fullmatch(r"lib/(?:arm64-v8a|x86_64)/[^/]+\.so", k)}
        require(code == baseline, "架构或可执行文件清单异常")
        for item in sorted(code):
            require(payload(z, item) == payload(stock, item), "偏离官方发行模板 " + item)
        items = report["imports"]
        expected = {key[8:] for key in src if key.startswith("project/art/") and key.endswith((".png", ".glb"))}
        require(set(items) == expected and len(expected) == 738, "模型与贴图回执不完整")
        actual = {s[7:-7] for s in names if s.startswith("assets/art/") and s.endswith((".png.import", ".glb.import"))}
        require(actual == expected, "包内导入映射清单异常")
        for name, rec in items.items():
            suffix = "scn" if name.endswith(".glb") else "ctex"
            match = re.search(rf'(?m)^path="res://(\.godot/imported/[^/"]+\.{suffix})"',
                              z.read("assets/" + name + ".import").decode("utf8"))
            require(match and match[1] == rec["target"] and
                    payload(z, "assets/" + rec["target"]) == rec["sha256"], "导入资源不符 " + name)
        for name in ("art/manifest.json", "art/outfits/catalog.json", "art/materials/palette.json",
                     "art/props/plush/index.json", "art/creatures/winter_looks.res"):
            require(payload(z, "assets/" + name) == src["project/" + name], "动态文件不符 " + name)
        require(payload(z, "assets/Godot-NOTICES.txt") == src["Godot-NOTICES.txt"], "缺少引擎许可")
        for name in FONTS:
            path = Path(__file__).resolve().parents[2] / "game/snow_street/diary" / name
            require(payload(z, "assets/snow_street/diary/" + name) == digest(path), "字体许可异常")
    print("ANDROID_RETURN_OK models=226 textures=512 official_binaries=" + str(len(code)))


def check_windows(portable, report, src):
    require(digest(portable) == report["portable"], "免安装包 SHA-256 与回传摘要不符")
    with zipfile.ZipFile(portable) as z:
        require(archive_names(z) == {"WinterDemo.exe", "WinterDemo.exe.sha256", "Godot-NOTICES.txt", *FONTS},
                "Windows 发布清单异常")
        require(payload(z, "WinterDemo.exe") == report["exe"] ==
                z.read("WinterDemo.exe.sha256").decode().split()[0], "可执行文件摘要不符")
        windows_payload(z, report, src)
        require(payload(z, "Godot-NOTICES.txt") == src["Godot-NOTICES.txt"], "引擎许可摘要异常")
        for name in FONTS:
            require(payload(z, name) == digest(Path(__file__).resolve().parents[2] / "game/snow_street/diary" / name),
                    "字体许可异常")
    print("WINDOWS_RETURN_OK")


def local_sources(stage, project, version="0.5.0"):
    """取独立的开发源清单，逐项核实实际送入 Android 导出器的副本。"""
    check_daily_digest(version)
    current = {}
    for key, source in sources(stage, version=version):
        if key == "project/export_presets.cfg":
            continue  # Windows 的导出预设不进 APK，Android 单独写入预设。
        if key in {"project/snow_street/district.scn", "project/snow_street/rooms.scn"}:
            source = regular(stage, key)  # 这两处场景在 Windows 暂存时已经重烘。
        current[key] = hashlib.sha256(read_source(key, source, version=version)).hexdigest()
        if key.startswith("project/") and key != "project/project.godot":
            require(digest(regular(project, key[8:])) == current[key], "安卓暂存与当前源文件不符 " + key)
    for name in FONTS:
        rel = "snow_street/diary/" + name
        current[rel] = digest(regular(Path(__file__).resolve().parents[2] / "game", rel))
    return current


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("stage", nargs="?", type=Path)
    p.add_argument("receipt", nargs="?", type=Path)
    p.add_argument("--receipt-sha256", help="从本次构建的 SSH 输出单独取得")
    p.add_argument("--local-baseline", type=Path)
    p.add_argument("--local-project", type=Path)
    p.add_argument("--pack-content")
    p.add_argument("--aligned", type=Path)
    p.add_argument("--signed", type=Path)
    p.add_argument("--portable", type=Path)
    p.add_argument("--unsigned", type=Path)
    p.add_argument("--template", type=Path)
    p.add_argument("--local-version", choices=("0.5.0", "0.6.0", "0.6.1", "0.6.2"),
                   help="本机校验的圣诞篇版本，默认 0.5.0；远端与对齐/签名路径不可用")
    a = p.parse_args()
    local = (a.local_baseline, a.local_project, a.pack_content)
    if a.local_version and not all(local):
        p.error("--local-version 仅限本机校验路径")
    if a.aligned or a.signed:
        if (not a.unsigned or bool(a.signed) == bool(a.aligned) or a.template or any(local) or a.receipt
                or a.stage or a.receipt_sha256 or a.portable or a.local_version):
            p.error("对齐与签名前后内容检查只应指定两份 APK")
        return compare_aligned(a.unsigned, a.aligned or a.signed, bool(a.signed))
    if any(local):
        if (not all(local) or not a.stage or not a.unsigned or not a.template or a.receipt or a.receipt_sha256
                or a.portable or not re.fullmatch(r"[a-f0-9]{64}", a.pack_content) or digest(a.template) != APK):
            p.error("本机校验需要原暂存目录、安卓工程、PACK_CONTENT、发行模板和独立导出数据包")
        version = a.local_version or "0.5.0"
        src = local_sources(a.stage, a.local_project, version)
        return local_check(a.unsigned, a.template, a.local_baseline, src, a.pack_content, version)
    if not a.stage or not a.receipt or not a.receipt_sha256:
        p.error("远端复核需要暂存目录、回执与独立回传摘要")
    if not a.portable and not a.unsigned or bool(a.unsigned) != bool(a.template):
        p.error("指定 --portable 或同时指定 --unsigned 和 --template")
    require(digest(a.receipt) == a.receipt_sha256.lower(), "回执摘要不符")
    data = json.loads(a.receipt.read_text(encoding="utf8"))
    require(data["version"] == VERSION and data["code"] == 500, "版本不符")
    current = {k: hashlib.sha256(read_source(k, path)).hexdigest() for k, path in sources(a.stage)}
    if current != data["sources"]:
        changes = sorted(k for k in current.keys() | data["sources"].keys()
                         if current.get(k) != data["sources"].get(k))
        raise ValueError("源码在生成回传件后出现变动 " + str(changes[:8]))
    for key in current:
        if key.startswith("project/") and key.endswith(".gd"):
            dest = key[8:] + "c"
            require(data["windows"]["payload"][dest] == data["android"]["payload"][dest],
                    "跨平台脚本不一致 " + key)
    if a.portable:
        check_windows(a.portable, data["windows"], current)
    if a.unsigned:
        check_android(a.unsigned, a.template, data["android"], current)


if __name__ == "__main__":
    main()
