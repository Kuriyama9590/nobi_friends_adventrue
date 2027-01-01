"""按内容刷新 Excel，保留手动修改过的工作簿。"""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
from xml.etree import ElementTree as ET
from zipfile import ZipFile

from catalog import DAILY_TASKS, module
from memory import tasks

BUILDER = Path(__file__).with_name("workbook.mjs")
OUT = Path("outputs/nobi-index-01a2ba5d/项目记忆.xlsx")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else None


def check_book(path, lengths):
    with ZipFile(path) as z:
        for i, count in enumerate(lengths, 1):
            sheet = ET.fromstring(z.read(f"xl/worksheets/sheet{i}.xml"))
            table = ET.fromstring(z.read(f"xl/tables/table{i}.xml"))
            if (len(sheet.findall(".//{*}row")) != count + 1
                    or sheet.find(".//{*}c[@t='e']") is not None
                    or table.find("{*}autoFilter") is None
                    or not table.attrib["ref"].endswith(f"{count + 1}")
                    or len(sheet.findall(".//{*}pane")) > 1):
                raise ValueError(f"工作表 {i} 行数、筛选或单元格检查失败")


def checklist(db):
    rows = [[r["area"], r["state"], r["note"], r["path"], r["line"]] for r in tasks(db)]
    rows.sort(key=lambda r: (r[1] in ("已勾选", "已验收"), r[3] != DAILY_TASKS and
                             Path(r[3]).name != "项目总览.md", r[3], r[4]))
    return rows


def spreadsheet(folder, db, records, verify=False):
    target = folder / OUT
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.resolve() != target:
        raise ValueError("工作簿路径不可使用链接")
    files = [[module(p), Path(p).suffix or "无扩展名", p, s, n] for p, s, n in db.execute(
        "SELECT path,size,(SELECT count(*) FROM refs r WHERE r.path=f.path) FROM files f ORDER BY path")]
    entries = [[r["id"], r["area"], "待复核" if r["issue"] else r["state"],
                r["note"], r["path"], r["line"] or None, r["issue"] or r["quote"]]
               for r in records]
    data = [entries, checklist(db), files]
    payload = json.dumps(data, ensure_ascii=False).encode()
    stamp = hashlib.sha256(BUILDER.read_bytes() + payload).hexdigest()
    cache = folder / "excel.json"
    old = json.loads(cache.read_text("utf-8")) if cache.exists() else {}
    original = digest(target)
    if original and original != old.get("output"):
        raise ValueError(f"检测到手动保存的工作簿，已保留。请先移出生成位置，再刷新。{target}")
    if original and old.get("input") == stamp and not verify:
        return target
    runtime = Path.home() / ".cache/codex-runtimes/codex-primary-runtime/dependencies/node"
    node = runtime / "bin" / ("node.exe" if os.name == "nt" else "node")
    if not node.is_file():
        raise ValueError("缺少 Codex 自带 Node 运行环境。文件查询和记忆原表仍可用。")
    with tempfile.TemporaryDirectory(dir=folder) as work:
        temp = Path(work)
        (temp / "data.json").write_bytes(payload)
        (temp / "workbook.mjs").write_bytes(BUILDER.read_bytes())
        # 临时链接运行时，不安装包，不修改用户的 node_modules。
        subprocess.run([node, "-e", "require('fs').symlinkSync(process.argv[1],'node_modules','junction')",
                        runtime / "node_modules"], cwd=temp, check=True)
        subprocess.run([node, "workbook.mjs", "check" if verify else "build"], cwd=temp, check=True)
        output = temp / "book.xlsx"
        check_book(output, list(map(len, data)))
        if digest(target) != original:
            raise ValueError("生成时工作簿发生变化，已保留原文件")
        result = digest(output)
        try:
            os.replace(output, target)
        except PermissionError:
            raise ValueError("工作簿正在使用或不可写，请关闭后重新刷新") from None
        cache.write_text(json.dumps(dict(input=stamp, output=result)), encoding="utf-8")
    return target
