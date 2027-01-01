"""增量目录。二进制文件只记路径和大小，文本分段用于定位。"""
import hashlib
from pathlib import Path
import posixpath
import re
import sqlite3
import subprocess
from urllib.parse import unquote

TEXT = {".md", ".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc", ".godot",
        ".py", ".ps1", ".js", ".mjs", ".cmd", ".txt", ".csv", ".json", ".import"}
SKIP = re.compile(r"(^|/)(?:\.|node_modules/|__pycache__/|local_ai/)|"
                  r"(?:credential|password|secret|token|\.nobivault|\.pem|\.key$)", re.I)
RESOURCE = re.compile(r"""["'](res://[^"'\n]+?)["']""")
SYMBOL = re.compile(r"^(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:static|async)\s+)?"
                    r"(?:class_name|class|extends|func|def|signal|const|var|enum)\s+\S+")
LINK = re.compile(r"\]\(([^)\s]+)\)")
VERSION = 3
DAILY_TASKS = "docs/圣诞小屋/待办总表.md"


def daily_row(line):
    """仅供日常总表使用。列内竖线写成 HTML 实体，防止误拆列。"""
    if not line.startswith("|"):
        return None
    cells = [s.strip() for s in line.strip("|").split("|")]
    if cells[0] == "批次" or re.fullmatch(r":?-{3,}:?", cells[0]):
        return None
    if len(cells) != 6 or not all(cells):
        raise ValueError(f"{DAILY_TASKS} 需要六个非空列：{line[:60]}")
    return cells


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root).decode("utf-8").rstrip("\n")


def module(path):
    for prefix, label in (("game/tests/", "测试验收"), ("game/snow_street/", "日常篇"),
                          ("docs/圣诞小屋/", "日常篇"), ("game/mill_", "磨坊镇"),
                          ("docs/磨坊镇/", "磨坊镇"), ("artwork/", "美术资产"),
                          ("tools/winter_workshop/", "美术资产"), ("music/", "音乐"),
                          ("docs/项目索引/", "项目协作"), ("tools/", "开发工具"),
                          ("docs/世界观", "冒险篇"), ("game/lab/", "训练场")):
        if path.startswith(prefix):
            return label
    return "其他资料" if path.startswith("docs/") else "项目共用"


def files(root):
    paths = git(root, "ls-files", "-co", "--exclude-standard", "-z").split("\0")
    for name in sorted(set(paths) - {""}):
        if SKIP.search(name) or name.startswith(("game/builds/", "参考资料/")):
            continue
        path = root / name
        try:
            info = path.lstat()
        except FileNotFoundError:
            continue
        if path.is_symlink() or not path.is_file():
            continue
        # Git 不会递归符号链接。Windows 还须防止通过目录联接读取仓库外的文件。
        if path.resolve() != path:
            continue
        yield name, path, info


def links(name, line):
    if name.endswith(".md"):
        for link in LINK.findall(line):
            target = unquote(link.split("#")[0])
            if target and ":" not in target and not target.startswith("/"):
                yield posixpath.normpath(posixpath.join(posixpath.dirname(name), target))
    elif name.endswith((".gd", ".godot", ".tscn", ".tres", ".import", ".gdshader", ".gdshaderinc")):
        if line.lstrip().startswith(("# ", "##", ";", "//")):
            return
        for path in RESOURCE.findall(line):
            if not any(c in path for c in "%*{}") and "." in posixpath.basename(path):
                yield posixpath.normpath("game/" + path[6:])


def parse(name, content):
    ext = Path(name).suffix.lower()
    parts, refs, chunk = [], {}, []
    fence = None
    task_ids = set()
    for n, raw in enumerate(content.splitlines(), 1):
        line = raw.strip()
        if ext == ".md" and line.startswith(("\x60\x60\x60", "~~~")):
            fence = None if fence == line[:3] else line[:3]
            if chunk:
                parts.append(("正文", first, "\n".join(chunk)))
                chunk = []
            continue
        if not line and not chunk:
            continue
        kind = ""
        if ext == ".md" and not fence:
            if re.match(r"^#{1,6} ", line):
                kind = "标题"
            elif re.match(r"^[-*] \[[ xX]\] ", line):
                kind = "待办" if line[3] == " " else "勾选"
            elif name == DAILY_TASKS and (row := daily_row(line)):
                code = row[1]
                if code in task_ids:
                    raise ValueError(f"{name}:{n} 重复编号 {code}")
                task_ids.add(code)
                kind = "勾选" if row[3] == "已验收" else "待办"
        elif ext in (".gd", ".py") and SYMBOL.match(line) and (
                not raw[0].isspace() or line.startswith(("func ", "def ", "class "))):
            kind = "符号"
        elif ext in (".tscn", ".tres") and line.startswith(("[node ", "[connection ", "script =")):
            kind = "节点"
        if not fence:
            for target in links(name, raw):
                if not target.startswith("../"):
                    refs.setdefault(target, n)
        if kind or len(chunk) >= 12 or not line:
            if chunk:
                parts.append(("正文", first, "\n".join(chunk)))
                chunk = []
        if kind:
            parts.append((kind, n, line))
        elif line:
            if not chunk:
                first = n
            chunk.append(raw[:2000])
    if chunk:
        parts.append(("正文", first, "\n".join(chunk)))
    return parts, refs


def connect(folder):
    folder.mkdir(exist_ok=True)
    if folder.resolve() != folder:
        raise ValueError("索引目录不能是链接")
    db = sqlite3.connect(folder / "index.sqlite", timeout=45)
    db.execute("PRAGMA foreign_keys=ON")
    db.executescript("""
        CREATE TABLE IF NOT EXISTS files(path TEXT PRIMARY KEY, size INT, mtime INT, digest TEXT);
        CREATE TABLE IF NOT EXISTS parts(path TEXT REFERENCES files ON DELETE CASCADE,
                                         kind TEXT, line INT, body TEXT);
        CREATE INDEX IF NOT EXISTS parts_path ON parts(path);
        CREATE INDEX IF NOT EXISTS parts_kind ON parts(kind);
        CREATE TABLE IF NOT EXISTS refs(path TEXT REFERENCES files ON DELETE CASCADE,
                                        target TEXT, line INT, PRIMARY KEY(path,target));
        CREATE INDEX IF NOT EXISTS refs_target ON refs(target);
    """)
    return db


def update(root, db, full=False):
    with db:
        db.execute("BEGIN IMMEDIATE")
        if db.execute("PRAGMA user_version").fetchone()[0] != VERSION:
            db.execute("DELETE FROM files")
            db.execute(f"PRAGMA user_version={VERSION}")
        old = {p: (s, t, h) for p, s, t, h in db.execute("SELECT * FROM files")}
        count = 0
        for name, path, info in files(root):
            stamp = info.st_size, info.st_mtime_ns
            prev = old.pop(name, None)
            if not full and prev and prev[:2] == stamp:
                continue
            data = b""
            if path.suffix.lower() in TEXT and stamp[0] <= 4 * 1024**2:
                data = path.read_bytes()
            digest = hashlib.sha256(data).hexdigest() if data else ""
            if prev and prev[2] == digest:
                db.execute("UPDATE files SET size=?,mtime=? WHERE path=?", (*stamp, name))
                continue
            db.execute("DELETE FROM files WHERE path=?", (name,))
            db.execute("INSERT INTO files VALUES(?,?,?,?)", (name, *stamp, digest))
            count += 1
            if data and b"\0" not in data:
                parts, refs = parse(name, data.decode("utf-8-sig", errors="replace"))
                db.executemany("INSERT INTO parts VALUES(?,?,?,?)", ((name, *p) for p in parts))
                db.executemany("INSERT INTO refs VALUES(?,?,?)", ((name, p, i) for p, i in refs.items()))
        db.executemany("DELETE FROM files WHERE path=?", ((p,) for p in old))
    return count, len(old)
