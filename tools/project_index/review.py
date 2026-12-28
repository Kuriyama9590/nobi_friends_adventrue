"""读工单和反馈，追加工作或按编号跟进。只操作当前电脑的工作簿。"""
import argparse
from datetime import date
import hashlib
import json
import os
import posixpath
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
from xml.etree import ElementTree as ET
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
BOOK = "工作记录与审查.xlsx"
SCRIPT = Path(__file__).with_suffix(".mjs")


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else None


def windows_replace(target, output, original, backups):
    """普通替换被拒时，先确认文件可独占，再用 Windows 自带的备份替换。"""
    import ctypes
    from ctypes import wintypes
    api = ctypes.WinDLL("kernel32", use_last_error=True)
    api.CreateFileW.restype = wintypes.HANDLE
    # GENERIC_READ | GENERIC_WRITE | DELETE，禁止共享，只打开已存在的文件。
    handle = api.CreateFileW(str(target), 0xC0010000, 0, None, 3, 0, None)
    if handle == wintypes.HANDLE(-1).value:
        return False
    api.CloseHandle(wintypes.HANDLE(handle))
    if sha(target) != original or target.with_name("~$" + target.name).exists():
        return False
    backup = backups / f"替换前-{time.time_ns()}.xlsx"
    if not api.ReplaceFileW(str(target), str(output), str(backup), 0, None, None):
        if not target.exists() and backup.exists():
            backup.rename(target)
        return False
    if sha(backup) != original:
        raise ValueError(f"替换期间有其他改动，请核对另存的版本 {backup}")
    return True


def embedded_photos(z):
    """读取 Excel 的单元格图片映射。仅处理有完整图片关系的错误占位。"""
    files = {name.lower(): name for name in z.namelist()}
    if "xl/richdata/rdrichvalue.xml" not in files:
        return {}

    def xml(name):
        return ET.fromstring(z.read(files[name.lower()]))

    metadata = xml("xl/metadata.xml")
    values = metadata.findall("{*}valueMetadata/{*}bk/{*}rc")
    future = metadata.findall("{*}futureMetadata[@name='XLRICHVALUE']/{*}bk")
    rich = xml("xl/richData/rdrichvalue.xml").findall("{*}rv")
    pointers = list(xml("xl/richData/richValueRel.xml"))
    rels = {e.get("Id"): e.get("Target") for e in xml("xl/richData/_rels/richValueRel.xml.rels")
            if e.get("Type", "").endswith("/image") and e.get("TargetMode") != "External"}
    photos = {}
    for n in (2, 3):
        sheet = f"xl/worksheets/sheet{n}.xml"
        if sheet not in files:
            continue
        for cell in xml(sheet).findall(".//{*}c[@vm]"):
            address = cell.get("r")
            if not re.fullmatch(("D" if n == 2 else "C") + r"\d+", address):
                continue
            entry = values[int(cell.get("vm")) - 1]
            index = future[int(entry.get("v"))].find(".//{*}rvb").get("i")
            pointer = pointers[int(rich[int(index)].find("{*}v").text)]
            rel = next(v for k, v in pointer.attrib.items() if k.endswith("}id"))
            path = posixpath.normpath(posixpath.join("xl/richData", rels[rel])).lstrip("/")
            if not re.fullmatch(r"xl/(?:richdata/)?media/[^/]+\.(?:png|jpe?g)", path.lower()):
                raise ValueError("未识别的单元格图片，保留原表")
            photos[n, address] = files[path.lower()]
    return photos


def extract_photos(path, work):
    photos = []
    with ZipFile(path) as z:
        for (sheet, cell), name in embedded_photos(z).items():
            data = z.read(name)
            file = "附件-" + hashlib.sha256(data).hexdigest()[:16] + Path(name).suffix.lower()
            (work / file).write_bytes(data)
            photos.append(dict(sheet=sheet, cell=cell, file=file))
    return photos


def inspect_book(path):
    with ZipFile(path) as z:
        photos = embedded_photos(z)
        sheet = ET.fromstring(z.read("xl/worksheets/sheet1.xml"))
        if (sheet.find(".//{*}c[@t='e']") is not None or
                len(sheet.findall(".//{*}pane")) != 1 or
                sheet.find(".//{*}dataValidation") is None):
            raise ValueError("工作簿检查失败，请核对公式、冻结行和下拉选项")
        for n in (2, 3):
            name = f"xl/worksheets/sheet{n}.xml"
            if name not in z.namelist():
                continue
            tickets = ET.fromstring(z.read(name))
            if (any((n, c.get("r")) not in photos for c in tickets.findall(".//{*}c[@t='e']")) or
                    len(tickets.findall(".//{*}pane")) != 1 or
                    tickets.find(".//{*}dataValidation") is None):
                raise ValueError("工单页检查失败，请核对冻结行和下拉选项")
        return sorted(hashlib.sha256(z.read(p)).hexdigest() for p in z.namelist()
                      if "/media/" in p and not p.endswith("/"))


def run(root, action, records=(), preview=False):
    target = root / BOOK
    if target.resolve() != target:
        raise ValueError("请使用本机原表")
    original = sha(target)
    if not original and action != "append":
        print("本机没有审查表")
        return
    lock = root / ("~$" + BOOK)
    if action != "read" and lock.exists():
        raise ValueError("Excel 正在编辑，暂不写入")
    cache = root / ".project-index"
    cache.mkdir(exist_ok=True)
    runtime = Path.home() / ".cache/codex-runtimes/codex-primary-runtime/dependencies/node"
    node = runtime / "bin" / ("node.exe" if os.name == "nt" else "node")
    with tempfile.TemporaryDirectory(dir=cache) as folder:
        work = Path(folder)
        if original:
            shutil.copyfile(target, work / "input.xlsx")
        photos = extract_photos(work / "input.xlsx", work) if original else []
        new_images = {}
        for item in records:
            if not re.fullmatch(r"[A-Za-z0-9_-]{1,32}", item["id"]):
                raise ValueError("记录编号只能使用字母、数字、连字符或下划线")
            if action == "append" and item.get("image"):
                path = (root / item["image"]).resolve(strict=True)
                if not path.is_relative_to(root) or path.suffix.lower() != ".png":
                    raise ValueError("截图应为仓库内的 PNG 文件")
                dest = root / "审查截图" / (item["id"] + ".png")
                if dest.resolve() != dest or (dest.exists() and sha(dest) != sha(path)):
                    raise ValueError("已保留同名截图，请换用新的记录编号")
                copy = work / dest.name
                shutil.copyfile(path, copy)
                new_images[dest] = copy
        (work / "job.json").write_text(json.dumps(dict(action=action, records=records,
            existing=bool(original), preview=preview, photos=photos), ensure_ascii=False), encoding="utf-8")
        shutil.copyfile(SCRIPT, work / SCRIPT.name)
        subprocess.run([node, "-e", "require('fs').symlinkSync(process.argv[1],'node_modules','junction')",
                        runtime / "node_modules"], cwd=work, check=True)
        subprocess.run([node, SCRIPT.name], cwd=work, check=True)
        if action == "read" or (action == "sync-feedback" and (work / "unchanged").exists()):
            return
        out = work / "out.xlsx"
        expected = inspect_book(target) if original else []
        if inspect_book(out) != sorted(expected + [sha(p) for p in new_images.values()]):
            raise ValueError("截图内容发生变化，保留原表")
        for photo in photos:
            dest = root / "审查截图" / photo["file"]
            copy = work / photo["file"]
            if dest.resolve() != dest or (dest.exists() and sha(dest) != sha(copy)):
                raise ValueError("原图存放位置有冲突，未替换工作簿")
            new_images[dest] = copy
        if sha(target) != original or lock.exists():
            raise ValueError("有人正在修改，保留原表，请稍后重新读取")
        if original:
            backups = root / "审查截图" / "历史表"
            backups.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(work / "input.xlsx", backups / (original + ".xlsx"))
        for dest, copy in new_images.items():
            dest.parent.mkdir(exist_ok=True)
            if not dest.exists():
                with dest.open("xb") as f:
                    f.write(copy.read_bytes())
        for delay in (0, .3, 1, 2):
            time.sleep(delay)
            if sha(target) != original or lock.exists():
                raise ValueError("表格已变化，保留原件")
            try:
                os.replace(out, target)
                break
            except PermissionError:
                if (os.name == "nt" and original and delay == 2 and
                        windows_replace(target, out, original, backups)):
                    break
                continue
        else:
            pending = cache / ("待写回-" + sha(out)[:12] + ".xlsx")
            shutil.copyfile(out, pending)
            raise ValueError(f"原表被占用或不可写，保留原件。待写回副本在 {pending}")
        print(target)


def feedback_records(source):
    """只接收可见区的三列文本，不从外部输入读取动作、路径或处理决定。"""
    rows = json.loads(source.read_text(encoding="utf-8-sig"))
    if not isinstance(rows, list) or len(rows) > 30:
        raise ValueError("需要最多 30 行的反馈列表")
    records = {}
    for row in rows:
        if not isinstance(row, list) or len(row) != 3 or not all(isinstance(v, str) for v in row):
            raise ValueError("每行必须为反馈号、原话、补充三个字符串")
        code, quote, extra = row
        if not re.fullmatch(r"P0(?:0[1-9]|[12][0-9]|30)", code) or code in records:
            raise ValueError("反馈号重复或不在公开区")
        if any(len(v.encode("utf-16-le")) > 65534 or re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", v) for v in row):
            raise ValueError("反馈文本过长或包含控制字符")
        records[code] = dict(id=code, quote=quote, extra=extra)
    return list(records.values())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("read")
    sync = sub.add_parser("sync-feedback", help="按 P 编号合并公开的原话和补充，只填空白")
    sync.add_argument("source", type=Path)
    sub.add_parser("process", help="只处理玩家反馈页中明确选定的转工单或合并")
    draft = sub.add_parser("draft", help="整理一条玩家反馈，保留玩家原话")
    draft.add_argument("id")
    draft.add_argument("summary")
    sub.add_parser("setup", help="给已有审查表补上工单页")
    ticket = sub.add_parser("ticket", help="按工单编号更新进度并追加回复")
    ticket.add_argument("id")
    ticket.add_argument("status", choices=["已收到", "处理中", "等你确认", "已完成", "先搁置"])
    ticket.add_argument("reply")
    ticket.add_argument("--date", default=date.today().isoformat())
    add = sub.add_parser("append")
    add.add_argument("id")
    add.add_argument("work")
    add.add_argument("--image")
    add.add_argument("--date", default=date.today().isoformat(), type=lambda s: date.fromisoformat(s).isoformat())
    reply = sub.add_parser("reply")
    reply.add_argument("id")
    reply.add_argument("reply")
    reply.add_argument("--date", default=date.today().isoformat())
    args = parser.parse_args()
    if args.action == "sync-feedback":
        run(ROOT, args.action, feedback_records(args.source))
    else:
        run(ROOT, args.action, [] if args.action in ("read", "setup", "process") else [vars(args)],
            preview=args.action == "setup")
