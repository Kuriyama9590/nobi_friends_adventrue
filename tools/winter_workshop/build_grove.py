"""在本机独立目录从 Blender 原件导出街区林木和花坛。只产生候选文件，不覆盖游戏。"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
from importlib.util import find_spec
import tempfile

from tree_patch import prepare

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GAME = ROOT / "game"


def default_engine():
    return Path(os.environ.get("LOCALAPPDATA", "")) / "Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe"


def default_blender():
    if os.getenv("BLENDER_EXE"):
        return Path(os.environ["BLENDER_EXE"])
    relative = "Blender Foundation/Blender 5.2/blender.exe"
    system = Path(os.environ.get("ProgramFiles", "")) / relative
    if system.is_file():
        return system
    if os.getenv("LOCALAPPDATA"):
        local = Path(os.environ["LOCALAPPDATA"]) / "Programs" / relative
        if local.is_file():
            return local
    return Path(shutil.which("blender") or system)


def build(args):
    blender = args.blender.resolve(strict=True)
    godot = args.godot.resolve(strict=True)
    master = (args.library / "snow_spruce.blend").resolve(strict=True)
    base = ROOT / ".asset-local"
    base.mkdir(exist_ok=True)
    if base.resolve() != base:
        raise ValueError("工作目录不可为外部链接")
    work = Path(tempfile.mkdtemp(prefix="winter-grove-", dir=base))
    print(f"本地导出目录 {work}", flush=True)
    inventory, exports, package = [work / name for name in ("inventory", "export", "library")]
    env = dict(os.environ, OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="1", PYTHONDONTWRITEBYTECODE="1")
    for name in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "USERPROFILE", "HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME"):
        env[name] = str(work / name.lower())
        Path(env[name]).mkdir(exist_ok=True)
    for folder in (inventory, exports, package):
        folder.mkdir()
    options = {}
    if os.name == "nt":
        options["creationflags"] = subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS

    # 隔离 APPDATA 会改变 Python 的用户包目录。只给这两个同解释器的
    # 资源整理步骤沿用 NumPy 所在目录，避免 Blender 误载外部二进制模块。
    numpy = find_spec("numpy")
    if not numpy or not numpy.origin:
        raise RuntimeError("请先在用于导出的 Python 环境安装 NumPy")
    py_env = dict(env, PYTHONPATH=os.pathsep.join(filter(None, [
        str(Path(numpy.origin).resolve().parents[1]), env.get("PYTHONPATH")
    ])))

    def run(name, command):
        print(name, flush=True)
        log = work / (name + ".log")
        with log.open("wb") as stream:
            result = subprocess.run([str(x) for x in command], env=py_env if command[0] == sys.executable else env,
                                    cwd=ROOT, stdin=subprocess.DEVNULL,
                                    stdout=stream, stderr=subprocess.STDOUT, timeout=600, **options)
        if result.returncode:
            raise RuntimeError(f"导出中止，退出码 {result.returncode}，详见 {log}")

    def engine(name, script, *params):
        run(name, [godot, "--headless", "--audio-driver", "Dummy", "--path", GAME,
                   "--log-file", work / (name + ".engine.log"), "--script", HERE / script, "--", *params])

    python = [sys.executable, "-B", "-X", "utf8"]
    run("01-river", [*python, HERE / "river_selection.py", "--out", work / "river"])
    engine("02-layout", "tree_inventory_extract.gd", inventory)
    run("03-inventory", [*python, HERE / "tree_inventory.py",
                         "--folder", inventory, "--selection", work / "river/selection.csv"])
    run("04-masters", [blender, "--background", "--factory-startup", "--disable-autoexec", "-noaudio",
                       "--threads", "4", "--python-exit-code", "2", "--python", HERE / "spruce_export.py",
                       "--", master, inventory, exports])
    prepare(exports, inventory, exports / "lamps.json")
    engine("05-lamps", "tree_patch_pack.gd", exports, package / "tree_patch.res")
    engine("06-grove", "spruce_pack.gd", exports, package / "spruces.res")
    print(f"候选资源已写入 {package}，两份文件请一起使用。")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=default_engine())
    parser.add_argument("--blender", type=Path, default=default_blender())
    parser.add_argument("--library", type=Path, default=ROOT / "artwork/winter/library",
                        help="含树木、石基、河岸和 planting.json 的同一批可编辑原件目录")
    build(parser.parse_args())
