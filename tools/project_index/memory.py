"""从记忆表、日常待办总表和 Markdown 勾选项生成可追溯记录。"""
import hashlib
import posixpath
import re
from urllib.parse import unquote

from catalog import DAILY_TASKS, daily_row, module

TABLE = "docs/项目索引/记忆表.md"
STATES = {"已定案", "已接入", "已复测", "待验证", "提案", "暂停", "已废弃", "待核实"}
SOURCE = re.compile(r"\[([^]]+)\]\(([^)]+)\)(?:\s*<!--([a-f0-9]{12})-->)?")


def signature(line):
    return hashlib.sha256(line.strip().encode()).hexdigest()[:12]


def memories(root, db):
    names = {p for p, in db.execute("SELECT path FROM files WHERE path LIKE '%.md'")}
    source_lines = {}
    seen, rows = set(), []
    for n, raw in enumerate((root / TABLE).read_text(encoding="utf-8-sig").splitlines(), 1):
        if not raw.startswith("|") or raw.startswith(("| 编号", "| ---")):
            continue
        fields = [s.strip() for s in raw.strip("|").split("|")]
        if len(fields) != 5 or not all(fields):
            raise ValueError(f"{TABLE}:{n} 需要五列")
        code, area, state, note, citation = fields
        match = SOURCE.fullmatch(citation)
        if not match or code in seen or state not in STATES:
            raise ValueError(f"{TABLE}:{n} 请检查引文、编号或状态")
        seen.add(code)
        quote, link, pin = match.groups()
        path = posixpath.normpath(posixpath.join(posixpath.dirname(TABLE), unquote(link)))
        if path not in names:
            rows.append(dict(id=code, area=area, state=state, note=note, path=TABLE,
                             line=n, issue=f"未找到 {path}", evidence=quote, quote=quote))
            continue
        if path not in source_lines:
            source_lines[path] = (root / path).read_text(encoding="utf-8-sig").splitlines()
        hits = [(i, s) for i, s in enumerate(source_lines[path], 1) if quote in s]
        if len(hits) == 1:
            line, evidence = hits[0]
            issue = "" if pin == signature(evidence) else "请复核原文"
        else:
            line, evidence = 0, quote
            issue = "引文重复" if hits else "引文已变化"
        rows.append(dict(id=code, area=area, state=state, note=note, path=path, line=line,
                         issue=issue, evidence=evidence, quote=quote))
    if not rows:
        raise ValueError(f"{TABLE} 没有记忆条目")
    return rows


def tasks(db):
    for p, kind, n, text in db.execute(
            "SELECT path,kind,line,body FROM parts WHERE kind IN ('待办','勾选') ORDER BY path,line"):
        code, body = "", text[6:]
        status = "未勾选" if kind == "待办" else "已勾选"
        if p == DAILY_TASKS and (row := daily_row(text)):
            batch, code, subject, status, progress, check = row
            # Excel 的原文列已链接总表，省去格末单独的出处标签。
            progress = re.sub(r"(?: *\[(?:养成记录|试玩记录|升级记录|分镜记录|原条件|记录|环境样件)\]\([^)]+\))+$", "", progress)
            check = re.sub(r"\[细则\]\([^)]+\)$", "", check)
            body = f"{code} · {subject}（{batch}） → {check}　进度 {progress}"
        note = re.sub(r"\[([^]]+)\]\([^)]+\)", r"\1", body).replace("**", "")
        yield dict(id=code, area=module(p), state=status,
                   note=note, path=p, line=n, evidence=text, issue="")
