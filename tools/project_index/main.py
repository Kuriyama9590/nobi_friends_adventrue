"""离线项目索引入口。所有查询都先增量更新。"""
import argparse
import os
from pathlib import Path
import sqlite3
import subprocess
import sys

from catalog import connect, git, update
from export import spreadsheet
from memory import memories, tasks, signature, TABLE

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def words(query):
    return list(dict.fromkeys(query.casefold().split()))


def search(db, query, records, only_memory=False):
    terms = words(query)
    if not terms:
        raise ValueError("请输入关键词")
    results = []
    for r in records:
        body = f"{r['id']} {r['area']} {r['state']} {r['note']}"
        if all(w in body.casefold() for w in terms):
            alert = f"【{r['issue']}，勿直接采用】" if r["issue"] else ""
            results.append((0, r["path"], r["line"], alert + body))
    if only_memory:
        return results
    for p, in db.execute("SELECT path FROM files"):
        if all(w in p.casefold() for w in terms):
            results.append((1, p, 1, "文件"))
    # SQLite 先筛段落，精确行号和多词交集在原行确认。
    sql = "SELECT path,kind,line,body FROM parts WHERE " + " AND ".join(
        "(instr(lower(body),?) OR instr(lower(path),?))" for _ in terms)
    for p, kind, n, body in db.execute(sql, [v for w in terms for v in (w, w)]):
        if p == TABLE or (p == "docs/项目索引/README.md" and body.startswith("python -X utf8")):
            continue
        if all(w in p.casefold() for w in terms):
            continue
        for i, line in enumerate(body.splitlines(), n):
            if not all(w in line.casefold() or w in p.casefold() for w in terms):
                continue
            pos = min((line.casefold().find(w) for w in terms if w in line.casefold()), default=0)
            excerpt = line[max(0, pos - 55):pos + 125]
            score = {"标题": 2, "符号": 2, "节点": 2, "待办": 3}.get(kind, 4)
            results.append((score, p, i, f"{kind}  {excerpt}"))
    return sorted(results)


def related(db, cmd, path):
    path = path.replace("\\", "/").removeprefix("./").replace("res://", "game/", 1)
    if not db.execute("SELECT 1 FROM files WHERE path=?", (path,)).fetchone():
        raise ValueError("文件未收录，请核对路径和大小写")
    if cmd == "symbols":
        for n, text in db.execute("SELECT line,body FROM parts WHERE path=? AND kind IN "
                                  "('标题','符号','节点') ORDER BY line", (path,)):
            yield f"{path}:{n}  {text[:180]}"
    elif cmd == "deps":
        for target, n, exists in db.execute("SELECT target,line,f.path FROM refs r LEFT JOIN files f "
                                            "ON f.path=r.target WHERE r.path=? ORDER BY line", (path,)):
            yield f"{path}:{n} → {target}" + ("" if exists else "（未收录）")
    else:
        for p, n in db.execute("SELECT path,line FROM refs WHERE target=? ORDER BY path", (path,)):
            yield f"{p}:{n} → {path}"


def bounded(lines, limit, budget):
    count = used = 0
    for line in lines:
        if count >= limit or used >= budget:
            break
        line = line[:budget-used-1]
        print(line)
        count += 1
        used += len(line) + 1
    if not count:
        print("无匹配结果")


def main(root=ROOT):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["update", "overview", "verify", "search", "context",
                                            "memory", "symbols", "deps", "impact"])
    parser.add_argument("query", nargs="?", default="")
    parser.add_argument("--limit", type=int, default=15)
    parser.add_argument("--open", action="store_true", help="用户主动查看时打开更新后的 Excel")
    parser.add_argument("--budget", type=int, default=3500, help="最多输出字符数")
    args = parser.parse_args()
    cmd, q = args.command, args.query
    if args.limit <= 0 or args.budget < 40:
        parser.error("limit 至少为 1，budget 至少为 40")
    folder = root / ".project-index"
    db = connect(folder)
    try:
        changed, removed = update(root, db, full=cmd == "verify")
        records = memories(root, db)
        rev = git(root, "rev-parse", "--short", "HEAD")
        issues = [r for r in records if r["issue"]]
        if cmd in ("overview", "update", "verify"):
            total = db.execute("SELECT count(*) FROM files").fetchone()[0]
            print(f"基线 {rev} + 工作区 · {total} 文件（新增或重解析 {changed}，移除 {removed}）"
                  f" · 记忆 {len(records)} · 待复核 {len(issues)} · 文档勾选项 {sum(1 for _ in tasks(db))}")
            if cmd in ("update", "verify"):
                workbook = spreadsheet(folder, db, records, verify=cmd == "verify")
                print(workbook)
                if args.open:
                    os.startfile(workbook)
            if cmd == "overview":
                for p, n, body in db.execute("SELECT path,line,body FROM parts WHERE path='项目总览.md' "
                                             "AND kind='正文' AND body LIKE '**%' ORDER BY line LIMIT 1"):
                    print(f"{p}:{n}  {body[:340]}")
            for r in issues:
                stamp = signature(r["evidence"]) if r["line"] and r["path"] != TABLE else ""
                print(r["id"], r["issue"], r["path"], r["line"], stamp)
            if cmd == "verify":
                if db.execute("PRAGMA quick_check").fetchone()[0] != "ok" or db.execute(
                        "PRAGMA foreign_key_check").fetchone():
                    raise ValueError("索引数据库一致性检查未通过")
                return int(bool(issues))
        else:
            if cmd in ("symbols", "deps", "impact"):
                lines = related(db, cmd, q)
            else:
                hits = search(db, q, records, cmd == "memory")
                if cmd == "context":
                    # 同一文件最多列两条，给实现、文档和测试各留空间。
                    seen = {}
                    selected = []
                    for hit in hits:
                        p = hit[1]
                        if seen.get(p, 0) >= 2:
                            continue
                        selected.append(hit)
                        seen[p] = seen.get(p, 0) + 1
                    hits = selected
                lines = (f"{p}:{n}  {body}" for _, p, n, body in hits)
            bounded(lines, args.limit, args.budget)
    finally:
        db.close()
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, sqlite3.Error, subprocess.CalledProcessError) as e:
        sys.exit(f"项目索引未更新，请检查原文和本机缓存。{e}")
