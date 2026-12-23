"""从正式分场取出人物对白，按原来的先后次序生成游戏字幕。"""
from pathlib import Path
import argparse
import json
import re

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "docs/圣诞小屋/等我敲完呀.md"
GAME = ROOT / "game/snow_street"
CAST = ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi", "五个朋友"]
CASES = {"赢": 1, "没赢": 0, "跳过": -1}


def parse():
    chapters = {}
    condition = None
    title = key = ""
    for n, text in enumerate(SCRIPT.read_text(encoding="utf-8").splitlines(), 1):
        if text.startswith("### "):
            title = text[4:].strip()
        if m := re.fullmatch(r"<!-- 段 (\w+) -->", text):
            key = m[1]
            if key in chapters or not title:
                raise ValueError(f"{n} 行场次重名或缺标题")
            chapters[key] = {"title": title, "lines": []}
            title = ""
        elif m := re.fullmatch(r"<!-- (赢|没赢|跳过) -->", text):
            if key not in {"bear", "bench"}:
                raise ValueError(f"{n} 行没有机台结果")
            condition = CASES[m[1]]
        elif text.startswith("> "):
            m = re.fullmatch(r"> (.+?)：“(.+)”", text)
            if not m or m[1] not in CAST or not key:
                raise ValueError(f"{n} 行检查说话人和引号")
            row = [CAST.index(m[1]), m[2]]
            if condition is not None:
                row.append(condition)
                condition = None
            chapters[key]["lines"].append(row)
    order = next(s for s in (GAME / "tale_state.gd").read_text(encoding="utf-8").splitlines()
                 if s.startswith("const ORDER:="))
    if list(chapters) + ["end"] != json.loads(order.split(":=", 1)[1]):
        raise ValueError("正式分场与存档节点不一致")
    return chapters


def render(chapters):
    data = ["extends RefCounted", "## 编辑《等我敲完呀》后用 python -X utf8 tools/snow_tale_lines.py 同步。",
            "## 每句依次是说话人的编号、对白，以及需要时对应的抓取或球赛结果。", "const PAGES:={"]
    for name, block in chapters.items():
        data.append('\t"%s":{"title":"%s","lines":[' % (name, block["title"]))
        for row in block["lines"]:
            data.append("\t\t" + json.dumps(row, ensure_ascii=False, separators=(",", ":")) + ",")
        data.append("\t]},")
    return "\n".join(data) + "\n}\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    target = GAME / "tale_lines.gd"
    book = parse()
    content = render(book)
    if parser.parse_args().check:
        if target.read_text(encoding="utf-8") != content:
            raise SystemExit("字幕没有跟随剧本更新")
    else:
        target.write_text(content, encoding="utf-8", newline="\n")
    print(f"{len(book)} 场，含分支共 {sum(len(b['lines']) for b in book.values())} 句")
