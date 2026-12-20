# -*- coding: utf-8 -*-
"""圣诞小屋试玩资源打包工具（只读汇总 / --stage 复制）。

用途：盘点并复制 game/christmas/home.tscn（今晚，挤一挤）导出 Windows/安卓
所需的全部运行资源及依赖，供主会话在全新干净 Godot 项目里直接导出。

行为约定（与派单一致）：
- 默认只读汇总；仅当给定 --stage <绝对空目录> 时复制资源，其余一律不写盘。
- 复制时保留 res:// 相对路径：源项目根（game/）即目标项目根，
  例如 game/christmas/home.tscn -> <stage>/christmas/home.tscn。
- 不生成、不覆盖 project.godot / icon / export_presets，这些由主会话准备。
- 禁止删除任何文件；目标目录必须为全新空目录，遇同名目标立即中止，不覆盖。
- 覆盖范围 = christmas/ 整目录正式运行资源（含后续新增）∪
  从 home.tscn 出发按文件文本中的 res:// 引用递归闭包（preload/load/
  ext_resource/着色器字符串等字面量动态路径），并附带 .uid / .import 伴随文件。
- 排除无关玩法、测试、文档、构建产物、凭据；只随引用闭包收录，绝不扫全仓。
- Python 标准库实现，无第三方依赖。控制台输出固定 ASCII，避免编码问题。

已知限制（人工确认项）：
- 注释里的 res:// 路径也会被收录（保守策略，宁多勿漏）。
- 由运行时字符串拼接出的动态路径无法静态发现；christmas/ 内部由整目录
  兜底，christmas/ 之外的此类路径会在「dynamic」检查中提示人工核对。
"""

from __future__ import annotations

import argparse
import fnmatch
import re
import shutil
import sys
from pathlib import Path

# 文本类资源：会继续扫描其中的 res:// 引用。
TEXT_RESOURCE_EXTS = {".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc",
                      ".cfg", ".tres.import"}
# 圣诞目录整扫时排除的非运行资源（文档/测试/工具/构建产物/临时备份）。
NON_RUNTIME_PATTERNS = [
    "*test*", "*测试*", "*.md", "*.txt", "*.py", "*.log", "*.bak", "*.tmp",
    "*.orig", "*.cmd", "*.bat", "*.ps1", "*.sh", "*.html", "*.css", "*.js",
]
# 这些名字只允许出现在项目根，由主会话亲自编写，本工具绝不复制。
ROOT_RESERVED = {"project.godot", "export_presets.cfg", "icon.svg", "icon.png",
                 "icon.ico", "icon.import"}
FONT_EXTS = {".ttf", ".otf", ".ttc", ".fnt", ".woff", ".woff2", ".pfb"}

QUOTED_RE = re.compile(r'"([^"\n]*)"|\'([^\'\n]*)\'')
UNQUOTED_RES_RE = re.compile(r"res://[A-Za-z0-9_./%-]+")
DYNAMIC_CALL_RE = re.compile(r"(?<!\.)\b(?:preload|load)\s*\(")


def say(text: str) -> None:
    """固定 ASCII 之外的输出按 UTF-8 容错打印，Windows 控制台不报错。"""
    try:
        sys.stdout.write(text + "\n")
    except UnicodeEncodeError:
        sys.stdout.buffer.write((text + "\n").encode("utf-8", "replace"))


def category_of(rel: str) -> str:
    name = rel.lower()
    if name.endswith(".uid"):
        return "uid sidecars (.uid)"
    if name.endswith(".import"):
        return "import sidecars (.import)"
    ext = Path(name).suffix
    if ext == ".tscn":
        return "scenes (.tscn)"
    if ext == ".gd":
        return "scripts (.gd)"
    if ext in {".gdshader", ".gdshaderinc"}:
        return "shaders (.gdshader)"
    if ext in FONT_EXTS:
        return "fonts"
    if ext in {".png", ".jpg", ".jpeg", ".webp", ".svg", ".wav", ".ogg", ".mp3"}:
        return "media assets"
    return "other data"


def is_text_resource(path: Path) -> bool:
    return path.suffix.lower() in TEXT_RESOURCE_EXTS


def quoted_strings(text: str) -> list[str]:
    found = []
    for a, b in QUOTED_RE.findall(text):
        if a:
            found.append(a)
        if b:
            found.append(b)
    return found


def res_paths_in(text: str) -> set[str]:
    """提取文本里的 res:// 引用（带引号优先，另收无引号严格词法）。"""
    paths: set[str] = set()
    for s in quoted_strings(text):
        for m in re.finditer(r"res://[^\s\"'()\\]+", s):
            paths.add(m.group(0))
    for m in UNQUOTED_RES_RE.finditer(text):
        paths.add(m.group(0))
    # 只保留项目内真实资源路径，剔除缓存目录与用户目录。
    return {p for p in paths
            if not p.startswith("res://.godot/") and len(p) > len("res://")}


def dynamic_call_sites(text: str) -> list[tuple[int, str]]:
    """找出 preload/load 调用中参数不是纯字符串字面量的行，供人工核对。"""
    hits = []
    for i, line in enumerate(text.splitlines(), 1):
        for m in DYNAMIC_CALL_RE.finditer(line):
            rest = line[m.end():].lstrip()
            if rest[:1] not in {'"', "'"} and not rest.startswith(")"):
                hits.append((i, line.strip()[:96]))
    return hits


def build_plan(root: Path) -> tuple[dict[str, Path], list[str], list[tuple[str, int, str]]]:
    """返回 {res路径: 磁盘文件}、缺失引用、非字面量动态调用。"""
    plan: dict[str, Path] = {}
    missing: list[str] = []
    dynamic: list[tuple[str, int, str]] = []

    def add_file(disk: Path) -> str | None:
        rel = disk.relative_to(root).as_posix()
        if rel in plan:
            return None
        plan[rel] = disk
        return rel

    def add_sidecars(disk: Path) -> None:
        for suffix in (".uid", ".import"):
            side = disk.with_name(disk.name + suffix)
            if side.is_file():
                add_file(side)

    def enqueue(disk: Path) -> None:
        if not add_file(disk):
            return
        add_sidecars(disk)
        if not is_text_resource(disk):
            return
        try:
            text = disk.read_text(encoding="utf-8-sig", errors="replace")
        except OSError as exc:
            say(f"warning: unreadable {disk}: {exc}")
            return
        for _, line in dynamic_call_sites(text):
            dynamic.append((disk.relative_to(root).as_posix(), 0, line))
        for ref in sorted(res_paths_in(text)):
            target = root / Path(ref[len("res://"):])
            if target.is_file():
                enqueue(target)
            else:
                missing.append(f"{ref}  <- referenced by {disk.name}")

    # 入口场景 + christmas/ 整目录正式运行资源（含后续新增，滤除非运行文件）。
    entry = root / "christmas" / "home.tscn"
    if not entry.is_file():
        say(f"error: entry scene not found: {entry}")
        raise SystemExit(1)
    enqueue(entry)
    for disk in sorted((root / "christmas").rglob("*")):
        if not disk.is_file():
            continue
        if any(fnmatch.fnmatch(disk.name.lower(), pat) for pat in NON_RUNTIME_PATTERNS):
            continue
        enqueue(disk)
    return plan, missing, dynamic


def guard_reserved(plan: dict[str, Path]) -> list[str]:
    """拒绝随包复制仅属于项目根的配置/图标/导出预设。"""
    dropped = []
    for rel in sorted(plan):
        if Path(rel).as_posix() in ROOT_RESERVED:
            dropped.append(rel)
    for rel in dropped:
        del plan[rel]
    return dropped


def validate_stage(raw: str, root: Path) -> Path:
    stage = Path(raw).expanduser()
    if not stage.is_absolute():
        say("error: --stage needs an absolute directory path")
        raise SystemExit(1)
    stage = stage.resolve()
    godot_cache = root / ".godot"
    if stage == root or stage in root.parents:
        say("error: --stage must not be the source project or its ancestor")
        raise SystemExit(1)
    if stage == godot_cache or godot_cache in stage.parents:
        say("error: --stage must not sit inside the editor cache (.godot)")
        raise SystemExit(1)
    if not stage.is_dir():
        say(f"error: --stage is not an existing directory: {stage}")
        raise SystemExit(1)
    if any(stage.iterdir()):
        say(f"error: --stage must be an EMPTY directory (found entries): {stage}")
        raise SystemExit(1)
    return stage


def human(n: int) -> str:
    return f"{n / 1024:.1f} KiB" if n >= 1024 else f"{n} B"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Stage christmas home.tscn runtime assets for export.")
    parser.add_argument("--stage", metavar="ABS_EMPTY_DIR", default=None,
                        help="copy planned assets into this empty directory")
    args = parser.parse_args(argv)

    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")

    tests_dir = Path(__file__).resolve().parent
    root = tests_dir.parent
    if not (root / "christmas" / "home.tscn").is_file():
        say(f"error: this tool expects to live in <project>/tests/ with "
            f"christmas/home.tscn beside it; got root: {root}")
        return 1

    plan, missing, dynamic = build_plan(root)
    dropped = guard_reserved(plan)
    rels = sorted(plan)
    total = sum(plan[r].stat().st_size for r in rels)

    buckets: dict[str, list[str]] = {}
    for rel in rels:
        buckets.setdefault(category_of(rel), []).append(rel)

    say("christmas-assets: read-only plan")
    say(f"source project : {root}  (res:// root)")
    say("entry          : res://christmas/home.tscn")
    say(f"planned files  : {len(rels)}  ({human(total)})")
    for cat in sorted(buckets):
        say(f"  {cat:<24} {len(buckets[cat])}")
    say("by folder:")
    folders: dict[str, int] = {}
    for rel in rels:
        folders[rel.split("/", 1)[0]] = folders.get(rel.split("/", 1)[0], 0) + 1
    for folder in sorted(folders):
        say(f"  {folder + '/':<24} {folders[folder]}")
    say("file list (res:// paths preserved on copy):")
    for rel in rels:
        say(f"  res://{rel}")
    if missing:
        say(f"missing refs    : {len(missing)}  (staged plan unaffected)")
        for item in missing:
            say(f"  MISSING {item}")
    else:
        say("missing refs    : 0")
    say(f"dynamic calls   : {len(dynamic)} non-literal preload/load site(s)")
    for fname, _, line in dynamic:
        say(f"  REVIEW {fname}: {line}")
    fonts = buckets.get("fonts", [])
    if fonts:
        say("fonts           : " + ", ".join(res for res in fonts))
    else:
        say("fonts           : none referenced (UI uses Godot built-in "
            "default font, embedded in export templates)")
    if dropped:
        say(f"reserved skipped: {', '.join(dropped)}")

    if not args.stage:
        say("mode            : summary only (pass --stage ABS_EMPTY_DIR to copy)")
        return 0

    stage = validate_stage(args.stage, root)
    targets = {rel: stage / Path(rel) for rel in rels}
    clash = [rel for rel, dst in targets.items() if dst.exists()]
    if clash:
        say(f"error: refusing to overwrite existing entries in stage "
            f"({len(clash)}), aborting before any copy: {clash[:5]}")
        return 1
    copied = 0
    for rel in rels:
        dst = targets[rel]
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(plan[rel], dst)  # 仅复制，绝不删除、绝不覆盖已有文件。
        copied += 1
    bad = [rel for rel, dst in targets.items()
           if not dst.is_file() or dst.stat().st_size != plan[rel].stat().st_size]
    say(f"stage dir       : {stage}")
    say(f"staged files    : {copied}/{len(rels)}  ({human(total)}), "
        f"size-verified {len(rels) - len(bad)}/{len(rels)}")
    if bad:
        say(f"error: size mismatch after copy: {bad}")
        return 1
    say("not written     : project.godot / icon / export_presets (by design)")
    say("next step       : main session adds project.godot + export presets, "
        "then exports Windows/Android")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
