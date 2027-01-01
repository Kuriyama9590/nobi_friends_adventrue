"""工程资产目录与精选快照。仅写项目根目录下的 .asset-local。"""
import argparse
from collections import Counter
from datetime import datetime
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import sys
from tempfile import NamedTemporaryFile
from zipfile import ZipFile, BadZipFile

from asset_scan import scan

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / ".asset-local"
TOOLS = ROOT / "tools"
GB = 10 ** 9

# 这些输入由本机工具生成，缺失时对应测试仍会失败。仅豁免登记的测试与文件组合。
_TEST_INPUTS = {
    "game/tests/snow_goods_registry.gd": (
        "game/builds/art-work/menu_items/index.json",
        "python -X utf8 tools/slice_menu_atlas.py",
    ),
    "game/tests/snow_lane_river_audit.gd": (
        "game/builds/verify/street-bake/scene.json",
        "powershell -File tools/build_snow_street.ps1 -Geometry",
    ),
    "game/tests/snow_open_walk.gd": (
        "game/builds/verify/street-bake/scene.json",
        "powershell -File tools/build_snow_street.ps1 -Geometry",
    ),
}


def catalog():
    rows = json.loads((TOOLS / "asset_catalog.json").read_text(encoding="utf-8"))
    ids, paths = set(), set()
    for row in rows:
        key, path = row["id"], row["path"]
        if (not re.fullmatch("[A-Z0-9-]+", key) or key in ids or path.casefold() in paths
                or path.startswith("/") or "\\" in path or ":" in path
                or any(not p or p.startswith(".") or p.endswith((" ", ".")) for p in path.split("/"))):
            raise ValueError(f"重复或非法的编号/路径 {key} {path}")
        ids.add(key)
        paths.add(path.casefold())
        if "sha256" in row:
            if (not re.fullmatch("[a-f0-9]{64}", row["sha256"])
                    or PurePosixPath(path).suffix.lower() not in {".png", ".jpg", ".jpeg", ".gif", ".webp"}):
                raise ValueError(f"精选图格式或校验值无效 {key}")
    return rows


def local_dir():
    LOCAL.mkdir(exist_ok=True)
    if LOCAL.is_symlink() or LOCAL.resolve() != LOCAL:
        raise ValueError("本地报告目录不能是外部链接")


def save(name, content):
    with NamedTemporaryFile("w", encoding="utf-8", dir=LOCAL, delete=False) as f:
        f.write(content)
    Path(f.name).replace(LOCAL / name)


def album_links():
    """只在本机网页显示已核验的相册入口。"""
    path = LOCAL / "space.json"
    if not path.is_file() or path.is_symlink() or path.resolve() != path:
        return {}
    try:
        record = json.loads(path.read_text(encoding="utf-8"))
        links = {"私有美术资料馆": record["url"]}
        links.update({f["id"] + ":" + f["sha256"]: page["url"]
                      for page in record["pages"] for f in page["files"] if f.get("verified")})
        return {title: url for title, url in links.items()
                if re.fullmatch(r"https://chatgpt\.com/space/page_[a-zA-Z0-9_-]+", url)}
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        print("无法读取本地相册记录，仍生成离线目录", file=sys.stderr)
        return {}


def handoff_manifest():
    """只读本机缓存，按当前交接包登记的清单哈希识别可恢复的文件。"""
    spec_path = TOOLS / "asset_packs.json"
    if not spec_path.is_file():
        return {}
    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    archive = LOCAL / f"pack-{int(spec['id'])}.zip"
    if not archive.is_file() or archive.resolve() != archive:
        return {}
    with ZipFile(archive) as z:
        raw = z.read("manifest.json")
    if hashlib.sha256(raw).hexdigest() != spec["manifest"]:
        raise ValueError("本机交接清单与登记版本不符")
    return {entry["path"]: entry["sha256"] for entry in json.loads(raw)}


def index(report, rows, manifest=None):
    report["notes"] = [w for w in report["warnings"] if w.startswith("跳过凭据类文件 ")]
    report["warnings"] = [w for w in report["warnings"] if w not in report["notes"]]
    pending = []
    missing = []
    for item in report["missing"]:
        recipe = _TEST_INPUTS.get(item["source"])
        if recipe and item["target"] == recipe[0]:
            pending.append({**item, "generate": recipe[1]})
        else:
            missing.append(item)
    report["missing"] = missing
    report["test_inputs_missing"] = pending
    if pending:
        report["notes"].append(f"{len(pending)} 项测试引用待生成，相关测试受阻")
    # 只将已登记、单独交接的 Blender 原件链接另列。拼错的文件名、游戏内引用仍须报缺。
    from winter_sources import ART, DAILY
    private = {ART + "/" + name for name in DAILY}
    report["private_missing"] = [
        item for item in report["missing"]
        if item["target"] in private and item["source"].endswith(".md")
        and item["source"].startswith(("artwork/winter/", "tools/winter_workshop/"))
    ]
    if report["private_missing"]:
        paths = {item["target"] for item in report["private_missing"]}
        report["notes"].append(f"另有 {len(paths)} 份私有母版链接待接回，完整清单见 winter-sources/status.json")
        report["missing"] = [item for item in report["missing"] if item not in report["private_missing"]]
    files = {f["path"]: f for f in report["files"]}
    for row in rows:
        f = files.get(row["path"])
        if not f:
            report["warnings"].append(f"登记文件不在本机清单 {row['path']}")
            continue
        if "sha256" in row and f["sha256"] != row["sha256"]:
            report["warnings"].append(f"与精选快照不同 {row['path']}")
        f.update({k: v for k, v in row.items() if k != "sha256"})
        f["pinned"] = f["sha256"] == row.get("sha256")
    counts = Counter(f["sha256"] for f in files.values() if f["size"] and f["sha256"])
    for f in files.values():
        f["copies"] = counts[f["sha256"]]
        path = f["path"]
        if manifest and path in manifest:
            f["handoff"] = "交接包一致" if manifest[path] == f["sha256"] else "与交接包不同"
        if (path.startswith("game/") and not path.startswith("game/builds/")
                and PurePosixPath(path).suffix.lower() in {
                    ".png", ".jpg", ".webp", ".svg", ".wav", ".mp3", ".ogg",
                    ".glb", ".gltf", ".obj", ".res", ".tres", ".fbx", ".blend"
                } and not report["references"].get(path)):
            f["unreferenced"] = True
    report["summary"] = dict(files=len(files), bytes=sum(f["size"] for f in files.values()),
                             duplicate_groups=sum(n > 1 for n in counts.values()),
                             missing=len(report["missing"]), warnings=len(report["warnings"]))
    build_bytes = build_files = verify_bytes = verify_files = 0
    for path, f in files.items():
        if not path.startswith("game/builds/"):
            continue
        build_bytes += f["size"]
        build_files += 1
        if path.startswith("game/builds/verify/"):
            verify_bytes += f["size"]
            verify_files += 1
    report["builds"] = dict(files=build_files, bytes=build_bytes,
                            verify_files=verify_files, verify_bytes=verify_bytes)
    report["generated"] = datetime.now().astimezone().isoformat(timespec="seconds")
    return report


def builds_note(report):
    builds = report["builds"]
    return (f"本次扫描中，game/builds 共 {builds['files']:,} 个文件、{builds['bytes'] / GB:.2f} GB，"
            f"其中 verify 占 {builds['verify_files']:,} 个文件、{builds['verify_bytes'] / GB:.2f} GB。")


def snapshot(rows, check):
    """按清单写入精选图。已有快照只验不覆盖。"""
    pinned = [row for row in rows if "sha256" in row]
    if not pinned:
        raise ValueError("没有登记精选图")
    manifest = json.dumps(pinned, ensure_ascii=False, indent=2).encode()
    key = hashlib.sha256(manifest).hexdigest()[:16]
    target = LOCAL / f"gallery-{key}.zip"
    if target.is_symlink():
        raise ValueError("快照不能是链接")
    if not check and not target.exists():
        images = []
        for row in pinned:
            path = ROOT / row["path"]
            if path.resolve(strict=True) != path or not path.is_file():
                raise ValueError(f"路径不安全 {path}")
            data = path.read_bytes()
            if hashlib.sha256(data).hexdigest() != row["sha256"]:
                raise ValueError(f"与登记版本不同 {path}")
            images.append((row["path"], data))
        with ZipFile(target, "x") as z:
            z.writestr("manifest.json", manifest)
            for name, data in images:
                z.writestr(name, data)
    with ZipFile(target) as z:
        if (z.namelist() != ["manifest.json"] + [r["path"] for r in pinned]
                or z.read("manifest.json") != manifest):
            raise ValueError("快照清单不一致")
        for row in pinned:
            with z.open(row["path"]) as f:
                digest = hashlib.sha256()
                for chunk in iter(lambda: f.read(1024 * 1024), b""):
                    digest.update(chunk)
                if digest.hexdigest() != row["sha256"]:
                    raise ValueError(f"快照内容异常 {row['path']}")
    print(f"快照校验通过，共 {len(pinned)} 张图，{target.name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["scan", "pack", "verify"],
                        help="生成本地目录 / 打包登记的精选图 / 对照登记表验证快照")
    args = parser.parse_args()
    local_dir()
    rows = catalog()
    if args.command == "scan":
        report = index(scan(ROOT), rows, handoff_manifest())
        payload = json.dumps(report, ensure_ascii=False, separators=(",", ":"))
        template = (TOOLS / "assets.html").read_text(encoding="utf-8")
        save("inventory.json", payload + "\n")
        template = template.replace("/*ALBUMS*/", json.dumps(album_links()).replace("<", r"\u003c"))
        save("index.html", template.replace("/*INVENTORY*/", payload.replace("<", r"\u003c")))
        print(report["summary"], ".asset-local/index.html", *report["notes"])
        for item in report["test_inputs_missing"]:
            print(f"{item['source']} → {item['target']}，{item['generate']}")
        print(builds_note(report))
        return int(bool(report["missing"] or report["warnings"]))
    snapshot(rows, args.command == "verify")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, OSError, BadZipFile, KeyError) as error:
        sys.exit(f"资产工具未完成，{error}")
