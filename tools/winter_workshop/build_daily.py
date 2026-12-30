"""按原件名从 Blender 回导已有日常模型。结果只进入全新的工作目录。"""

import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


TOOLS = Path(__file__).resolve().parent / "daily_library"
ROOT = TOOLS.parents[2]
LIBRARY = ROOT / "artwork/winter/library"
# 林木与石基需要街区编号，河面与坡地要合并地形，各有独立导出器。
STANDARD = (
    "garden", "park", "outing", "market", "furniture", "craft", "front_yard",
    "hearth_globe", "tableware", "fair_food", "handgifts", "notions",
    "home_props", "tailor", "sleigh_props", "eve_props", "room_details", "street_parts",
)


MASTERS = (*STANDARD, "wardrobe", "terrace_lunch")


def installed(local, command):
    if local.is_file():
        return local
    found = shutil.which(command)
    return Path(found) if found else local


def arguments():
    relative = "Blender Foundation/Blender 5.2/blender.exe"
    blender = Path(os.getenv("ProgramFiles", "")) / relative
    if not blender.is_file() and os.getenv("LOCALAPPDATA"):
        blender = Path(os.environ["LOCALAPPDATA"]) / "Programs" / relative
    godot = Path(os.getenv("LOCALAPPDATA", "")) / "Godot/4.8-stable/Godot_v4.8-stable_win64.exe"
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("names", metavar="NAME", nargs="*", help="原件名，不含扩展名")
    parser.add_argument("--all", action="store_true", help="导出全部普通原件、街坊衣帽和露台午餐")
    parser.add_argument("--library", type=Path, default=LIBRARY, help="要导出的原件所在目录")
    parser.add_argument("--work-root", type=Path, default=ROOT / ".asset-local", help="新工作目录的父目录")
    parser.add_argument("--blender", type=Path, default=os.getenv("BLENDER_EXE") or installed(blender, "blender"))
    parser.add_argument("--godot", type=Path, default=installed(godot, "godot"))
    args = parser.parse_args()
    if args.all == bool(args.names):
        parser.error("请指定一个或多个原件名，或者只用 --all")
    if args.all:
        args.names = MASTERS
    if any(name not in MASTERS for name in args.names):
        parser.error("可选原件有 " + "、".join(MASTERS))
    if len(args.names) != len(set(args.names)):
        parser.error("同一原件只需指定一次")
    return args


def isolated_environment(work):
    env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1", OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="1")
    for key in ("TEMP", "TMP", "APPDATA", "LOCALAPPDATA", "HOME", "USERPROFILE",
                "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "BLENDER_USER_CONFIG",
                "BLENDER_USER_SCRIPTS", "BLENDER_USER_DATAFILES"):
        folder = work / key.lower()
        folder.mkdir()
        env[key] = str(folder)
    return env


def run(command, folder, env, label):
    log = folder / (label + ".log")
    flags = 0
    if os.name == "nt":
        flags = subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS
    with log.open("xb") as stream:
        result = subprocess.run(
            list(map(str, command)), cwd=folder, env=env, creationflags=flags,
            stdin=subprocess.DEVNULL, stdout=stream, stderr=subprocess.STDOUT,
        )
    if result.returncode:
        raise RuntimeError(f"{label} 未完成，退出码 {result.returncode}。日志见 {log}")


def digest(path):
    value = sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(chunk)
    return value.hexdigest()


def wardrobe(engine, project, pieces, work, env, clothes=None):
    """用本轮街坊构件和现有衣帽的原始批次，生成一份配套候选。"""
    branch = project / "snow_street"
    library = branch / "library"
    library.mkdir(parents=True)
    table = project / "art/creatures/winter_looks.res"
    table.parent.mkdir(parents=True)
    original = ROOT / "game/art/creatures/winter_looks.res"
    start = digest(original)
    shutil.copyfile(original, table)
    for script in ("winter_library.gd", "winter_joinery.gd"):
        shutil.copyfile(ROOT / "game/snow_street" / script, branch / script)
    pieces_hash = digest(pieces)
    shutil.copyfile(pieces, library / "street_parts.res")
    dest = work / "wardrobe"
    dest.mkdir()
    run([engine, "--headless", "--audio-driver", "Dummy", "--log-file", dest / "engine.log",
         "--path", project, "--script", TOOLS.parent / "link_wardrobe.gd"],
        dest, dict(env, WINTER_WARDROBE_OUT=str(dest), WINTER_CLOTHES=str(clothes or "")), "link")
    if digest(original) != start or digest(table) != start or digest(pieces) != pieces_hash:
        raise RuntimeError("关联过程中衣帽表发生变化，请在保存后重新导出")
    return digest(dest / table.name)


def build(args):
    sources = {name: (args.library / (name + ".blend")).resolve(strict=True) for name in args.names}
    blender = args.blender.resolve(strict=True)
    engine = args.godot.resolve(strict=True)
    args.work_root.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="winter-daily-", dir=args.work_root.resolve()))
    print(f"本地导出目录 {work}", flush=True)
    env = isolated_environment(work)
    project = work / "project"
    project.mkdir()
    (project / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="冬日原件回导"\n', encoding="utf-8"
    )
    pending = work / "pending"
    pending.mkdir()
    manifest = {}
    clothes = None
    for name, master in sources.items():
        print(f"导出 {name}", flush=True)
        folder = work / ("clothes" if name == "wardrobe" else name)
        folder.mkdir()
        export = folder / "export"
        dest = pending / (name + ".res")
        original = digest(master)
        if name == "wardrobe":
            clothes = export
            run([blender, "--background", "--factory-startup", "--disable-autoexec", "-noaudio",
                 "--threads", "4", "--python-exit-code", "1", "--python", TOOLS / "wardrobe.py",
                 "--", "export", master, clothes], folder, env, "blender")
            if digest(master) != original:
                raise RuntimeError("导出过程中衣帽原件有变化，请保存后重试")
            data = json.loads((clothes / "clothes.json").read_text(encoding="utf-8"))
            manifest[name] = {
                "source_sha256": original, "identities": len({a[0] for a in data["batches"]}),
                "batches": len(data["batches"]), "instances": sum(a[3] for a in data["batches"]),
            }
            continue
        run([blender, "--background", "--factory-startup", "--disable-autoexec", "-noaudio",
             "--threads", "4", "--python-exit-code", "1", "--python", TOOLS / "library.py",
             "--", "export", master, export], folder, env, "blender")
        parts = folder / "plates.res" if name == "terrace_lunch" else dest
        run([engine, "--headless", "--audio-driver", "Dummy", "--log-file", folder / "engine.log",
             "--path", project, "--script", TOOLS / "pack.gd", "--", export, parts],
            folder, env, "pack")
        if name == "terrace_lunch":
            dest = pending / "terrace_lunch.scn"
            run([engine, "--headless", "--audio-driver", "Dummy", "--log-file", folder / "scene.log",
                 "--path", project, "--script", ROOT / "tools/pack_snow_lunch.gd", "--",
                 ROOT / "game/snow_street/winter_library.gd", parts, dest], folder, env, "lunch")
        if digest(master) != original:
            raise RuntimeError(f"导出过程中 {name}.blend 已改变，请用保存后的版本重新导出")
        data = json.loads((export / "layout.json").read_text(encoding="utf-8"))
        manifest[name] = {
            "source_sha256": original, "resource_sha256": digest(dest),
            "collections": list(data["models"]), "meshes": len(data["meshes"]),
        }
    if "street_parts" in manifest or clothes:
        pieces = pending if "street_parts" in manifest else ROOT / "game/snow_street/library"
        linked = wardrobe(engine, project, pieces / "street_parts.res", work, env, clothes)
        if "street_parts" in manifest:
            manifest["street_parts"]["wardrobe_sha256"] = linked
        if clothes:
            manifest["wardrobe"]["resource_sha256"] = linked
    (work / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    destination = work / "library"
    pending.rename(destination)
    count = len(sources) - int(clothes is not None)
    if count:
        print(f"{count} 份候选资源位于 {destination}")
    if "street_parts" in manifest or clothes:
        print(f"配套的衣帽候选位于 {work / 'wardrobe/winter_looks.res'}")


if __name__ == "__main__":
    build(arguments())
