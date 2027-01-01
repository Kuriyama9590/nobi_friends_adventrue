# -*- coding: utf-8 -*-
"""全库资产盘点与静态引用校验（只读）。

`scan(root)` 返回一个 dict：

    {
        "files": [
            {"path": "game/art/hero.png", "size": 123, "sha256": "...",
             "category": "游戏运行资产", "tracked": True},
            ...
        ],
        "missing": [
            {"source": "game/main.tscn", "target": "game/art/hero.png"},
            ...
        ],
        "references": {
            "game/art/hero.png": ["docs/guide.md", "game/main.tscn"],
            ...
        },
        "warnings": ["..."],
    }

约定：
- 只读：不写盘、不删除、不改名，也不读取凭据内容。
- `path`、`target` 与 `references` 的键都是相对 `root` 的 POSIX 路径；
  `target` 是解析后的库内路径。
- `references` 记录校验成功的引用：目标相对路径 -> 排序去重的来源路径列表；
  排除 `.import` 对其源资产的伴生自引用。缺失引用只在 `missing` 中。
- 跳过隐藏目录（.git/.godot/.wx_sticker_tools/.asset-local 等）、根目录的本机模型环境 local_ai、工具依赖与缓存
  （node_modules、venv/site-packages、__pycache__、*.pyc/*.cache 等）、凭据类文件、
  符号链接与 Windows 重解析点。引用检查不跟进目录重解析点，不采纳解码越界的路径。
- `game/builds` 内的文件照常盘点（媒体、安装包、截图、日志），跳过重复的临时工程及浏览器数据，不做引用校验：
  这些是快照副本，`res://` 的工程根与当前工程不同。
- `artwork/winter/exchange/original/` 内由 `tools/winter_sources.py` 定义的旧采集脚本只盘点，
  不按当前工程解析 `res://`；其他缺少 `project.godot` 的脚本仍告警。
- `missing` 只收静态的 Godot `res://` 字面量、`.ps1` 静态赋值和 Markdown 本地相对链接；
  外链、锚点、动态占位符（%s、{name}、字符串拼接等）不算缺失。
- `tracked` 来自 `git ls-files`；不在 Git 仓库或 Git 不可用时为 False。
- `warnings` 是中文可读字符串，包含漏读、解码替换、跳过链接/凭据等提示。

本模块不提供 CLI，也不打印；展示与参数由调用方负责。
"""

from __future__ import annotations

import hashlib
import os
import re
import stat
import subprocess
from pathlib import Path
from urllib.parse import unquote

_CHUNK = 1024 * 1024
_MAX_TEXT_BYTES = 16 * 1024 * 1024

_RELEASE_EXTS = {
    ".zip", ".7z", ".rar", ".tar", ".gz", ".tgz", ".bz2", ".xz",
    ".exe", ".msi", ".apk", ".aab", ".dmg", ".pkg", ".appimage",
    ".deb", ".rpm", ".pck",
}
_MUSIC_EXTS = {".mp3", ".wav", ".ogg", ".flac", ".m4a", ".aac", ".opus", ".mid", ".midi"}
_IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".tga", ".svg", ".ico", ".tif", ".tiff", ".exr", ".hdr"}
_MODEL_EXTS = {".glb", ".gltf", ".obj", ".fbx", ".blend", ".dae", ".stl", ".ply"}
_FONT_EXTS = {".ttf", ".otf", ".ttc", ".woff", ".woff2", ".fnt"}
_CODE_EXTS = {".gd", ".py", ".ps1", ".cmd", ".bat", ".sh", ".js", ".ts", ".gdshader", ".gdshaderinc"}
_CONFIG_EXTS = {".cfg", ".ini", ".toml", ".yaml", ".yml", ".json", ".godot"}
_DOC_EXTS = {".md", ".markdown", ".txt", ".rst"}
_RUNTIME_EXTS = (
    _IMAGE_EXTS | _MUSIC_EXTS | _MODEL_EXTS | _FONT_EXTS
    | {".tscn", ".tres", ".escn", ".res", ".import", ".uid", ".bin", ".dat", ".csv", ".npz", ".npy", ".mat"}
)
_TEMP_EXTS = {".log", ".tmp", ".bak", ".old", ".orig"}

_SKIP_DIR_NAMES = {
    "node_modules", "__pycache__", "site-packages", ".cache",
    ".mypy_cache", ".pytest_cache", ".ruff_cache", ".tox",
    ".ipynb_checkpoints", "bower_components", "dist-info", "egg-info",
}
_CREDENTIAL_NAMES = {
    ".env", ".netrc", ".npmrc", ".pypirc", ".git-credentials", ".htpasswd",
    "id_rsa", "id_dsa", "id_ecdsa", "id_ed25519",
    "credentials", "credentials.json", "secrets.json",
}
_CREDENTIAL_SUFFIXES = {
    ".nobivault", ".pem", ".key", ".p12", ".pfx", ".jks", ".keystore",
    ".kdbx", ".gpg", ".asc", ".ppk",
}
_LOCAL_JUNK_NAMES = {".ds_store", "thumbs.db", "desktop.ini"}

_GODOT_TEXT_EXTS = {".gd", ".tscn", ".tres", ".escn", ".gdshader", ".gdshaderinc", ".cfg", ".godot", ".import"}
_MD_EXTS = {".md", ".markdown"}

_QUOTED_RE = re.compile(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'')
_INLINE_LINK_RE = re.compile(r"!?\[[^\]\n]*\]\(")
_REF_DEF_RE = re.compile(r"^\s{0,3}\[[^\]\n]+\]:\s*(?:<([^>\n]+)>|(\S+))", re.M)
_HTML_ATTR_RE = re.compile(
    r"<(?:img|a|source|video|audio|iframe)\b[^>]*?\b(?:src|href)\s*=\s*([\"'])(.*?)\1",
    re.I | re.S,
)
_FENCE_RE = re.compile(r"^\s{0,3}(`{3,}|~{3,})")
_SCHEME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")
_DRIVE_RE = re.compile(r"^[A-Za-z]:[\\/]")
_TEST_OUTPUT_VAR_NAMES = {
    "out", "out_dir", "dir", "directory", "output", "output_dir",
    "folder", "filename", "file", "path", "tour", "out_root", "out_arg", "log_dir",
}
_TEST_WRITE_CALL_RE = re.compile(
    r"\b(?:save_png|save_jpg|save_jpeg|save_webp|save_exr|save_bmp|"
    r"make_dir_recursive_absolute|make_dir_recursive|make_dir)\s*\("
)
_TEST_ASSIGN_RE = re.compile(
    r"(?:^|[;\n])\s*(?:const|var)?\s*([A-Za-z_][A-Za-z0-9_]*)\s*"
    r"(?::\s*[A-Za-z_][A-Za-z0-9_\[\]]*\s*)?(?::=|=)\s*$"
)
_TEST_FILE_WRITE_RE = re.compile(
    r"\bFileAccess\.(?:WRITE|READ_WRITE|WRITE_READ|APPEND)\b"
)
_PS1_VALUE_RE = re.compile(
    r"(?<![=!<>+\-*/%&|^])=(?!=)[ \t]*"
    r"(?:\"(?P<dq>res://[^\"\r\n]*)\"|'(?P<sq>res://[^'\r\n]*)')"
)
_PS1_DYNAMIC_SUFFIX_RE = re.compile(
    r"^(?:\+|-f\b|-replace\b|-split\b|-join\b|-match\b|-like\b|"
    r"\.(?:Replace|Format|Trim|TrimEnd|TrimStart|ToLower|ToUpper|Insert|Remove|PadLeft|PadRight|Substring)\b)",
    re.I,
)


def _rel(root: Path, path: Path) -> str:
    try:
        return path.relative_to(root).as_posix()
    except ValueError:
        return path.as_posix()


def _suffix(name: str) -> str:
    return os.path.splitext(name)[1].lower()


def _is_reparse_stat(st: os.stat_result) -> bool:
    if stat.S_ISLNK(st.st_mode):
        return True
    attrs = getattr(st, "st_file_attributes", 0)
    flag = getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0)
    return bool(attrs & flag)


def _skip_dir(path: Path, name: str) -> bool:
    lower = name.lower()
    if name.startswith("."):
        return True
    if lower in _SKIP_DIR_NAMES or lower.endswith((".dist-info", ".egg-info")):
        return True
    # Python 虚拟环境：根目录有 pyvenv.cfg，或正处于其 Lib/Scripts 下。
    if (path / "pyvenv.cfg").is_file():
        return True
    parent = path.parent
    if lower in {"lib", "scripts", "include"} and (parent / "pyvenv.cfg").is_file():
        return True
    return False


def _skip_file(name: str) -> str | None:
    lower = name.lower()
    if lower in _LOCAL_JUNK_NAMES:
        return "cache"
    if lower in _CREDENTIAL_NAMES:
        return "credential"
    if lower.startswith(".env.") and lower != ".env.example":
        return "credential"
    if lower.startswith(("credentials.", "secrets.")) and _suffix(lower) in {".json", ".yaml", ".yml", ".toml", ".ini"}:
        return "credential"
    if _suffix(lower) in _CREDENTIAL_SUFFIXES:
        return "credential"
    if _suffix(lower) in {".pyc", ".pyo", ".pyd", ".cache"}:
        return "cache"
    return None


def _category(rel: str) -> str:
    parts = rel.split("/")
    name = parts[-1]
    lower_name = name.lower()
    suffix = _suffix(lower_name)
    top = parts[0].lower()

    if suffix in _RELEASE_EXTS:
        return "发布包"
    if top == "game" and len(parts) > 1 and parts[1].lower() == "builds":
        return "本地构建与截图"
    if top == "docs":
        return "文档"
    if top == "参考资料":
        return "参考资料"
    if top in {"训练场演示", "旧船的灯-河岸试玩"}:
        return "演示"
    if suffix in {".html", ".htm"}:
        return "演示"
    if suffix in _DOC_EXTS:
        return "文档"
    if top == "music":
        return "音乐"
    if suffix in _CODE_EXTS:
        return "代码"
    if suffix in _CONFIG_EXTS:
        return "配置"
    if suffix in _RUNTIME_EXTS:
        if suffix == ".sav":
            return "本地数据"
        return "游戏运行资产"
    if suffix in _TEMP_EXTS:
        return "本地构建与截图"
    if lower_name.startswith("."):
        return "配置"
    return "其他"


def _sha256_file(path: Path) -> tuple[str, int]:
    digest = hashlib.sha256()
    total = 0
    with path.open("rb") as handle:
        while True:
            chunk = handle.read(_CHUNK)
            if not chunk:
                break
            digest.update(chunk)
            total += len(chunk)
    return digest.hexdigest(), total


def _walk(root: Path, warnings: list[str]):
    stack = [root]
    credentials = 0
    while stack:
        directory = stack.pop()
        try:
            with os.scandir(directory) as iterator:
                entries = sorted(iterator, key=lambda entry: entry.name)
        except OSError as exc:
            warnings.append(f"无法读取目录: {_rel(root, directory)} ({exc})")
            continue
        for entry in entries:
            try:
                st = entry.stat(follow_symlinks=False)
            except OSError as exc:
                warnings.append(f"无法读取文件信息: {_rel(root, Path(entry.path))} ({exc})")
                continue
            path = Path(entry.path)
            if _is_reparse_stat(st):
                warnings.append(f"跳过链接或重解析点: {_rel(root, path)}")
                continue
            if stat.S_ISDIR(st.st_mode):
                # 本机音频服务自带模型和第三方文档。游戏的音频成品仍按 music/ 和 game/ 盘点。
                if directory == root and entry.name == "local_ai":
                    continue
                # 验证用的工程副本、临时玩家目录和浏览器资料不属于素材。保留同级报告、截图和成品。
                relative = path.relative_to(root).parts
                if relative[:2] == ("game", "builds") and len(relative) >= 4:
                    if relative[2] in {"verify", "web-work"} and (
                            entry.name.lower() in {"appdata", "localappdata", "profile", "userprofile", "tabs"}
                            or entry.name.startswith(("playwright-artifacts-", "winter-web-"))
                            or (entry.name in {"game", "project"} and (path / "project.godot").is_file())):
                        continue
                if not _skip_dir(path, entry.name):
                    stack.append(path)
                continue
            if not stat.S_ISREG(st.st_mode):
                warnings.append(f"跳过非普通文件: {_rel(root, path)}")
                continue
            skipped = _skip_file(entry.name)
            if skipped == "credential":
                credentials += 1
                continue
            if skipped == "cache":
                continue
            yield path, st
    if credentials:
        warnings.append(f"跳过凭据类文件 {credentials} 个（未读取内容）")


def _find_git_marker(root: Path) -> bool:
    current = root
    while True:
        if (current / ".git").exists():
            return True
        if current.parent == current:
            return False
        current = current.parent


def _tracked_info(root: Path, warnings: list[str]) -> tuple[set[str], str]:
    if not _find_git_marker(root):
        return set(), ""
    env = os.environ.copy()
    env["GIT_OPTIONAL_LOCKS"] = "0"
    env["GIT_TERMINAL_PROMPT"] = "0"
    try:
        top_run = subprocess.run(
            ["git", "-C", str(root), "rev-parse", "--show-toplevel"],
            capture_output=True, timeout=60, env=env, check=False,
        )
        if top_run.returncode != 0:
            detail = top_run.stderr.decode("utf-8", "replace").strip()
            warnings.append(f"无法读取 Git 仓库根: {detail or 'git rev-parse 失败'}")
            return set(), ""
        top = Path(top_run.stdout.decode("utf-8", "replace").strip()).resolve()
        list_run = subprocess.run(
            ["git", "-C", str(top), "ls-files", "-z"],
            capture_output=True, timeout=120, env=env, check=False,
        )
        if list_run.returncode != 0:
            detail = list_run.stderr.decode("utf-8", "replace").strip()
            warnings.append(f"无法读取 Git 跟踪状态: {detail or 'git ls-files 失败'}")
            return set(), ""
        tracked = {os.fsdecode(item) for item in list_run.stdout.split(b"\0") if item}
        prefix = os.path.relpath(root, top)
        if prefix == ".":
            prefix = ""
        else:
            prefix = prefix.replace("\\", "/")
            if prefix.startswith(".."):
                warnings.append("扫描目录不在 Git 仓库内，tracked 全部记为 False")
                return set(), ""
        return tracked, prefix
    except FileNotFoundError:
        warnings.append("找不到 git 命令，tracked 全部记为 False")
    except (OSError, subprocess.SubprocessError) as exc:
        warnings.append(f"无法读取 Git 跟踪状态: {exc}")
    return set(), ""


def _strip_comments(text: str, style: str) -> str:
    if style == "ini":
        out = []
        for line in text.splitlines(keepends=True):
            if line.lstrip().startswith((";", "#")):
                out.append("".join("\n" if ch == "\n" else "\r" if ch == "\r" else " " for ch in line))
            else:
                out.append(line)
        return "".join(out)

    out = list(text)
    index = 0
    length = len(text)
    quote = None
    block = False
    while index < length:
        ch = text[index]
        if block:
            if ch == "*" and index + 1 < length and text[index + 1] == "/":
                out[index] = out[index + 1] = " "
                block = False
                index += 2
                continue
            if ch not in "\r\n":
                out[index] = " "
            index += 1
            continue
        if quote:
            if ch == "\\":
                index += 2
                continue
            if ch == quote:
                quote = None
            index += 1
            continue
        if style == "gd" and ch == "#":
            while index < length and text[index] not in "\r\n":
                out[index] = " "
                index += 1
            continue
        if style == "shader" and ch == "/" and index + 1 < length:
            if text[index + 1] == "/":
                while index < length and text[index] not in "\r\n":
                    out[index] = " "
                    index += 1
                continue
            if text[index + 1] == "*":
                out[index] = out[index + 1] = " "
                block = True
                index += 2
                continue
        if ch in "\"'":
            if style == "gd" and text.startswith(ch * 3, index):
                end = text.find(ch * 3, index + 3)
                end = length if end < 0 else end + 3
                for pos in range(index, min(end, length)):
                    if text[pos] not in "\r\n":
                        out[pos] = " "
                index = end
                continue
            quote = ch
        index += 1
    return "".join(out)


def _is_dynamic(value: str) -> bool:
    if any(ch in value for ch in "{}<>`$*?"):
        return True
    if value.count("res://") > 1:
        return True
    for match in re.finditer("%", value):
        if not re.match(r"%[0-9A-Fa-f]{2}", value[match.start():]):
            return True
    return False


def _godot_refs(text: str, suffix: str):
    style = "gd" if suffix == ".gd" else "shader" if suffix in {".gdshader", ".gdshaderinc"} else "ini"
    clean = _strip_comments(text, style)
    for match in _QUOTED_RE.finditer(clean):
        value = match.group(1) if match.group(1) is not None else match.group(2)
        if value is None:
            continue
        value = value.strip()
        if not value.startswith("res://") or _is_dynamic(value):
            continue
        if style == "gd":
            # GDScript 的补零格式（如 plush_%02d.glb）不是 URL 转义。
            # 编码空格 %20 和普通 Markdown 链接仍按静态引用检查。
            if re.search(r"%0[1-9][0-9]*[diouxX](?=[._/-]|$)", value):
                continue
            before = clean[:match.start()].rstrip()
            after = clean[match.end():].lstrip()
            if before and before[-1] in "+%":
                continue
            if after.startswith(("+", "%", ".format", ".replace", ".join", ".path_join", ".plusfile", ".substr", ".left", ".right")):
                continue
        yield value, match.start(), match.end(), clean


def _strip_godot_annotation(value: str) -> str:
    """去掉场景名后紧跟的全角括号说明，如 `hills.tscn（五版山镇）`。"""
    if not value.endswith("）"):
        return value
    cut = value.rfind("（")
    if cut <= len("res://"):
        return value
    return value[:cut].rstrip()


# 独立工程的烘焙产物。在暂存副本中产生并由打包脚本复读，开发工程没有这些文件。
# 只匹配对应的生成器和消费该副本的导出预设，游戏脚本引用同名文件仍须报缺。
_WINTER_ICONS = frozenset(f"res://winter_{part}.png" for part in ("icon", "adaptive", "monochrome"))
_STAGE_OUTPUTS = {
    "tools/render_winter_icon.gd": _WINTER_ICONS | {"res://winter_arrival.png"},
    "tools/build_winter_android.ps1": _WINTER_ICONS,
    "tools/winter_worker/android.cfg": _WINTER_ICONS,
    "tools/prepare_winter_cast.gd": {"res://snow_street/winter_cast.res"},
    "game/tests/snow_face_align.gd": {"res://snow_street/winter_cast.res"},
    "game/tests/snow_river_terrain.gd": {"res://builds/verify/agent-mapdata/report.json"},
    # snow_overnight.gd 先用 save_at 写入基线和步骤存档，再读回验证。
    "game/tests/snow_overnight.gd": {
        "res://builds/verify/overnight_base.cfg",
        "res://builds/verify/overnight_step.cfg",
    },
    "tools/pack_snow_audio.gd": {"res://builds/verify/winter-audio/"},
    "tools/pack_snow_surfaces.gd": {"res://builds/verify/winter-surfaces/"},
    "tools/winter_workshop/capture.gd": {"res://builds/verify/workbench/"},
}
_ARCHIVED_WINTER_CAPTURES = frozenset(
    f"artwork/winter/exchange/original/{stem}.gd"
    for stem in (
        "winter_joinery winter_sun home_handmade shop_handmade snow_architecture "
        "toy_shopfront winter_shopfronts winter_stalls river_handmade bridge_handmade "
        "backyard_handmade yard_stage arcade_gallery listening_booth"
    ).split()
)


def _is_test_output_ref(source: str, clean: str, start: int, end: int, ref: str) -> bool:
    """区分测试和导出工具的临时输出与工程输入。"""
    if not source.startswith(("game/tests/", "tools/")) or not ref.startswith("res://builds/"):
        return False
    line_start = clean.rfind("\n", 0, start) + 1
    line_end = clean.find("\n", end)
    if line_end < 0:
        line_end = len(clean)
    prefix = clean[line_start:start]
    suffix = clean[end:line_end]
    # 隔离校验用的根目录或输出位置。读入的 JSON、图片等实际输入仍要逐件检查。
    if ref.startswith("res://builds/verify/") and not Path(ref.rstrip("/")).suffix:
        if (re.search(r"(?:ProjectSettings\.globalize_path\(\s*|\breturn\s+)$", prefix)
                or re.search(r"\b(?:ROOT|store)\s*:?=\s*$", prefix)):
            return True
    prefix = re.sub(r"ProjectSettings\.globalize_path\(\s*$", "", prefix)
    # 测试刻意指定空的机位配置，以隔离玩家的默认视角。
    if (source.startswith("game/tests/") and ref.startswith("res://builds/verify/")
            and ref.endswith(".cfg") and re.search(r"\.camera_file\s*=\s*$", prefix)):
        return True
    if source == "tools/pack_snow_street.gd" and ref == "res://builds/verify/street-bake/":
        return True  # 由 build_snow_street.ps1 在烘焙过程中临时创建。
    if _TEST_WRITE_CALL_RE.search(prefix):
        return True
    if _TEST_FILE_WRITE_RE.search(suffix):
        return True
    match = _TEST_ASSIGN_RE.search(prefix)
    return bool(match and match.group(1).lower() in _TEST_OUTPUT_VAR_NAMES)


def _strip_ps1_comments(text: str) -> str:
    """将 PowerShell 注释替换为空格，保留字符串、here-string 和换行。"""
    out = list(text)
    length = len(text)

    def mask(start: int, end: int) -> None:
        for pos in range(start, end):
            if out[pos] not in "\r\n":
                out[pos] = " "

    index = 0
    while index < length:
        ch = text[index]
        if ch == "@" and index + 1 < length and text[index + 1] in "\"'":
            quote = text[index + 1]
            probe = index + 2
            while probe < length and text[probe] in " \t":
                probe += 1
            if probe < length and text[probe] in "\r\n":
                probe += 2 if text.startswith("\r\n", probe) else 1
                delim = quote + "@"
                while probe < length:
                    if text.startswith(delim, probe):
                        probe += 2
                        break
                    newline = text.find("\n", probe)
                    if newline < 0:
                        probe = length
                        break
                    probe = newline + 1
                index = probe
                continue
        if ch == "<" and index + 1 < length and text[index + 1] == "#":
            end = text.find("#>", index + 2)
            end = length if end < 0 else end + 2
            mask(index, end)
            index = end
            continue
        if ch == "#":
            end = index
            while end < length and text[end] not in "\r\n":
                end += 1
            mask(index, end)
            index = end
            continue
        if ch in "\"'":
            index = _ps1_string_end(text, index)
            continue
        index += 1
    return "".join(out)


def _ps1_string_end(text: str, start: int) -> int:
    quote = text[start]
    index = start + 1
    length = len(text)
    while index < length:
        ch = text[index]
        if quote == "'":
            if ch == "'":
                if index + 1 < length and text[index + 1] == "'":
                    index += 2
                    continue
                return index + 1
        else:
            if ch == "`":
                index += 2
                continue
            if ch == '"':
                if index + 1 < length and text[index + 1] == '"':
                    index += 2
                    continue
                return index + 1
        index += 1
    return length


def _ps1_here_string_span(text: str, start: int):
    if start + 1 >= len(text) or text[start] != "@" or text[start + 1] not in "\"'":
        return None
    quote = text[start + 1]
    index = start + 2
    length = len(text)
    while index < length and text[index] in " \t":
        index += 1
    if index >= length or text[index] not in "\r\n":
        return None
    index += 2 if text.startswith("\r\n", index) else 1
    content_start = index
    delim = quote + "@"
    while index < length:
        if text.startswith(delim, index):
            return content_start, index, index + 2, quote
        newline = text.find("\n", index)
        if newline < 0:
            break
        index = newline + 1
    return content_start, length, length, quote


def _ps1_dynamic_after(text: str, end: int) -> bool:
    line_end = text.find("\n", end)
    if line_end < 0:
        line_end = len(text)
    rest = text[end:line_end].lstrip()
    return bool(_PS1_DYNAMIC_SUFFIX_RE.match(rest))


def _ps1_value_ok(value: str) -> bool:
    value = value.strip()
    if not value.startswith("res://") or _is_dynamic(value):
        return False
    return True


def _ps1_here_string_refs(content: str):
    for line in content.splitlines():
        stripped = line.lstrip(" \t")
        if stripped.startswith(("#", ";")):
            continue
        for match in _PS1_VALUE_RE.finditer(line):
            value = match.group("dq") if match.group("dq") is not None else match.group("sq")
            if not _ps1_value_ok(value):
                continue
            rest = line[match.end():].lstrip()
            if _PS1_DYNAMIC_SUFFIX_RE.match(rest):
                continue
            yield value.strip()


def _ps1_refs(text: str):
    """提取 PowerShell 脚本中静态赋值的 res:// 字面量，跳过动态值、注释与拼接。"""
    clean = _strip_ps1_comments(text)
    length = len(clean)
    index = 0
    pending = False
    while index < length:
        if clean[index] == "@":
            span = _ps1_here_string_span(clean, index)
            if span is not None:
                content_start, close_start, after, _quote = span
                yield from _ps1_here_string_refs(clean[content_start:close_start])
                index = after
                pending = False
                continue
        ch = clean[index]
        if ch in "\"'":
            end = _ps1_string_end(clean, index)
            if pending:
                body = clean[index + 1:end - 1] if end > index + 1 and clean[end - 1] == ch else clean[index + 1:end]
                if ch == "'":
                    body = body.replace("''", "'")
                value = body.strip()
                if _ps1_value_ok(value) and not _ps1_dynamic_after(clean, end):
                    yield value
            index = end
            pending = False
            continue
        if ch in " \t":
            index += 1
            continue
        if ch == "=":
            before = clean[index - 1] if index > 0 else ""
            after = clean[index + 1] if index + 1 < length else ""
            pending = before not in "=!<>+-*/%&|^" and after != "="
            index += 1
            continue
        pending = False
        index += 1


def _strip_markdown_code(text: str) -> str:
    lines = text.splitlines(keepends=True)
    out = []
    fence = None
    for line in lines:
        match = _FENCE_RE.match(line)
        if fence is not None:
            if match and match.group(1)[0] == fence[0] and len(match.group(1)) >= len(fence):
                fence = None
            out.append("".join("\n" if ch == "\n" else "\r" if ch == "\r" else " " for ch in line))
            continue
        if match:
            fence = match.group(1)
            out.append("".join("\n" if ch == "\n" else "\r" if ch == "\r" else " " for ch in line))
            continue
        out.append(line)
    text = "".join(out)
    text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    text = re.sub(r"(`+)(.*?)\1", "", text, flags=re.S)
    return text


def _inline_destinations(text: str):
    for match in _INLINE_LINK_RE.finditer(text):
        index = match.end()
        length = len(text)
        while index < length and text[index] in " \t":
            index += 1
        if index >= length:
            continue
        if text[index] == "<":
            end = text.find(">", index + 1)
            if end < 0:
                continue
            yield text[index + 1:end]
            continue
        start = index
        depth = 0
        while index < length:
            ch = text[index]
            if ch == "\\" and index + 1 < length:
                index += 2
                continue
            if ch == "(":
                depth += 1
            elif ch == ")":
                if depth == 0:
                    break
                depth -= 1
            elif ch in " \t\r\n" and depth == 0:
                break
            index += 1
        if index > start:
            yield text[start:index]


def _markdown_destinations(text: str):
    clean = _strip_markdown_code(text)
    yield from _inline_destinations(clean)
    for match in _REF_DEF_RE.finditer(clean):
        yield match.group(1) or match.group(2)
    for match in _HTML_ATTR_RE.finditer(clean):
        yield match.group(2)


def _clean_markdown_dest(dest: str) -> str:
    value = dest.strip()
    if value.startswith("<") and ">" in value:
        value = value[1:value.index(">")].strip()
    elif any(ch.isspace() for ch in value):
        value = value.split()[0]
    if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
        value = value[1:-1]
    value = value.split("#", 1)[0].split("?", 1)[0].strip()
    return value


def _is_external_dest(value: str) -> bool:
    if not value:
        return True
    if value.startswith(("#", "?", "//", "/", "\\", "~")):
        return True
    if _DRIVE_RE.match(value):
        return True
    return bool(_SCHEME_RE.match(value))


def _read_text(path: Path, rel: str, warnings: list[str]) -> str | None:
    try:
        if path.stat().st_size > _MAX_TEXT_BYTES:
            warnings.append(f"文本过大，跳过引用检查: {rel}")
            return None
        data = path.read_bytes()
    except OSError as exc:
        warnings.append(f"无法读取文本: {rel} ({exc})")
        return None
    try:
        return data.decode("utf-8-sig")
    except UnicodeDecodeError:
        warnings.append(f"文本解码含替换字符: {rel}")
        return data.decode("utf-8-sig", errors="replace")


def _project_root(path: Path, root: Path, cache: dict[Path, Path | None]) -> Path | None:
    directory = path.parent
    while True:
        if directory in cache:
            return cache[directory]
        if (directory / "project.godot").is_file():
            cache[directory] = directory
            return directory
        if directory == root or directory.parent == directory:
            cache[directory] = None
            return None
        directory = directory.parent


def _case_exact_exists(root: Path, rel: str, warnings: list[str], cache: dict[Path, set[str] | None]) -> bool | None:
    if any(part.startswith(".") for part in rel.split("/")[:-1]):
        return None
    current = root
    for part in (item for item in rel.split("/") if item and item != "."):
        if current in cache:
            names = cache[current]
            if names is None:
                return None
        else:
            try:
                names = set(os.listdir(current))
            except OSError as exc:
                warnings.append(f"无法读取目录: {_rel(root, current)} ({exc})")
                cache[current] = None
                return None
            cache[current] = names
        if part not in names:
            return False
        candidate = current / part
        try:
            if _is_reparse_stat(os.lstat(candidate)):
                warnings.append(f"引用路径含重解析点，未跟进: {_rel(root, candidate)}")
                return None
        except OSError as exc:
            warnings.append(f"无法读取引用路径: {_rel(root, candidate)} ({exc})")
            return None
        current = candidate
    return True


def _check_godot_ref(root: Path, project: Path, source: str, ref: str, warnings: list[str], cache: dict[Path, set[str] | None]):
    raw = ref[len("res://"):].strip()
    if not raw or raw.startswith("/") or "\\" in raw or ".." in raw.split("/"):
        return None
    if raw.startswith((".godot/", ".asset-local/", ".import/")):
        return None
    variants = [raw]
    stripped = _strip_godot_annotation(raw)
    if stripped and stripped != raw and stripped not in variants:
        variants.append(stripped)
    candidates = []
    for variant in variants:
        if variant not in candidates:
            candidates.append(variant)
        if "%" in variant:
            decoded = unquote(variant)
            if decoded != variant:
                if (not decoded or "\x00" in decoded or "\\" in decoded
                        or decoded.startswith("/") or _DRIVE_RE.match(decoded)
                        or ".." in decoded.split("/")):
                    warnings.append(f"Godot 引用解码越界或非法，未校验: {source} -> {ref}")
                    return None
                if _is_dynamic(decoded):
                    continue
                if decoded not in candidates:
                    candidates.append(decoded)
    last = None
    for candidate in candidates:
        target = project / candidate
        try:
            rel_target = target.relative_to(root).as_posix()
        except ValueError:
            continue
        last = rel_target
        exists = _case_exact_exists(root, rel_target, warnings, cache)
        if exists is None:
            return None
        if exists:
            return rel_target, True
    if last is None:
        return None
    return last, False


def _markdown_target_rel(root: Path, base: Path, candidate: str) -> str | None:
    if not candidate or "\x00" in candidate or "\\" in candidate:
        return None
    target = Path(os.path.abspath(os.path.join(base, candidate)))
    try:
        return target.relative_to(root).as_posix()
    except ValueError:
        return None


def _check_markdown_ref(root: Path, source: str, dest: str, warnings: list[str], cache: dict[Path, set[str] | None]):
    value = _clean_markdown_dest(dest)
    if _is_external_dest(value) or _is_dynamic(value) or "\\" in value:
        return None
    base = (root / source).parent
    decoded = unquote(value) if "%" in value else value
    if decoded != value:
        if "\x00" in decoded or "\\" in decoded:
            warnings.append(f"Markdown 链接解码越界或非法，未校验: {source} -> {dest}")
            return None
        if _is_external_dest(decoded) or _is_dynamic(decoded):
            return None
    primary_rel = _markdown_target_rel(root, base, decoded)
    if primary_rel is None:
        if decoded != value:
            warnings.append(f"Markdown 链接解码越界或非法，未校验: {source} -> {dest}")
        else:
            warnings.append(f"Markdown 链接指向仓库外，未校验: {source} -> {dest}")
        return None
    candidates = [decoded]
    if value != decoded:
        candidates.append(value)
    for index, candidate in enumerate(candidates):
        rel_target = _markdown_target_rel(root, base, candidate)
        if rel_target is None:
            if index == 0:
                return None
            continue
        exists = _case_exact_exists(root, rel_target, warnings, cache)
        if exists is None:
            return None
        if exists:
            return rel_target, True
    return primary_rel, False


def _record_reference(ref_map: dict[str, set[str]], source: str, target: str) -> None:
    if source.endswith(".import") and target == source[:-len(".import")]:
        return
    ref_map.setdefault(target, set()).add(source)


def _is_ref_text(rel: str) -> bool:
    if rel.startswith("game/builds/"):
        return False
    suffix = _suffix(rel)
    return suffix in _GODOT_TEXT_EXTS or suffix in _MD_EXTS or suffix == ".ps1"


def scan(root: Path) -> dict:
    """盘点 `root` 下的文件并校验静态本地引用；只读，不写盘。"""
    root = Path(root)
    if not root.exists():
        raise FileNotFoundError(f"扫描目录不存在: {root}")
    if not root.is_dir():
        raise NotADirectoryError(f"扫描目标不是目录: {root}")
    root = root.resolve()

    warnings: list[str] = []
    tracked, prefix = _tracked_info(root, warnings)
    files: list[dict] = []
    text_rels: list[str] = []
    for path, st in _walk(root, warnings):
        rel = _rel(root, path)
        try:
            if _is_reparse_stat(os.lstat(path)):
                warnings.append(f"跳过链接或重解析点: {rel}")
                continue
            digest, total = _sha256_file(path)
        except OSError as exc:
            warnings.append(f"无法读取文件: {rel} ({exc})")
            continue
        if total != st.st_size:
            warnings.append(f"扫描期间文件大小变化: {rel}")
        key = f"{prefix}/{rel}" if prefix else rel
        files.append({
            "path": rel,
            "size": total,
            "sha256": digest,
            "category": _category(rel),
            "tracked": key in tracked,
        })
        if _is_ref_text(rel):
            text_rels.append(rel)

    files.sort(key=lambda item: item["path"])

    missing_set: set[tuple[str, str]] = set()
    ref_map: dict[str, set[str]] = {}
    dir_cache: dict[Path, set[str] | None] = {}
    project_cache: dict[Path, Path | None] = {}
    for rel in sorted(text_rels):
        path = root / rel
        text = _read_text(path, rel, warnings)
        if text is None:
            continue
        if rel in _ARCHIVED_WINTER_CAPTURES:
            continue
        suffix = _suffix(rel)
        if suffix in _MD_EXTS:
            for dest in _markdown_destinations(text):
                result = _check_markdown_ref(root, rel, dest, warnings, dir_cache)
                if not result:
                    continue
                if result[1]:
                    _record_reference(ref_map, rel, result[0])
                else:
                    missing_set.add((rel, result[0]))
            continue
        project = _project_root(path, root, project_cache)
        if project is None and rel.startswith("tools/") and (root / "game/project.godot").is_file():
            project = root / "game"
        if project is None:
            if "res://" in text:
                warnings.append(f"未找到 project.godot，跳过 res:// 校验: {rel}")
            continue
        if suffix == ".ps1":
            for ref in _ps1_refs(text):
                if ref in _STAGE_OUTPUTS.get(rel, ()):
                    continue
                result = _check_godot_ref(root, project, rel, ref, warnings, dir_cache)
                if not result:
                    continue
                if result[1]:
                    _record_reference(ref_map, rel, result[0])
                else:
                    missing_set.add((rel, result[0]))
            continue
        for ref, start, end, clean in _godot_refs(text, suffix):
            if ref in _STAGE_OUTPUTS.get(rel, ()) or _is_test_output_ref(rel, clean, start, end, ref):
                continue
            result = _check_godot_ref(root, project, rel, ref, warnings, dir_cache)
            if not result:
                continue
            if result[1]:
                _record_reference(ref_map, rel, result[0])
            else:
                missing_set.add((rel, result[0]))

    missing = [{"source": source, "target": target} for source, target in sorted(missing_set)]
    references = {target: sorted(sources) for target, sources in sorted(ref_map.items())}
    return {
        "files": files,
        "missing": missing,
        "references": references,
        "warnings": sorted(set(warnings)),
    }
