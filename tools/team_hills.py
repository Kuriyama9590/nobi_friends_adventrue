# -*- coding: utf-8 -*-
"""山镇逐栋实走与边界专项报告判定（只读，不修改地图、基线或成员任务）。

依据 docs/多Agent协作改造计划.md「先让验收工具证明自己」、game/tests/hills_field.gd、
game/tests/hills_edges.gd 与 docs/磨坊镇/逐栋实走.md。运行器负责执行测试并传入原始输出；
本模块只解析报告并给出 PASS / FAIL / BLOCKED / REVIEW 判定，供主会话验收使用。

接口：
    evaluate(rows_path, field_log, field_code, edge_log, edge_code) -> dict
      rows_path  连续实走逐条记录 walk.jsonl（hills_field.gd 输出）
      field_log  连续实走控制台输出（文本，或日志文件路径）
      field_code 连续实走进程退出码
      edge_log   边界专项控制台输出（hills_edges.gd，文本，或日志文件路径）
      edge_code  边界专项进程退出码
    返回 {"status", "verdict", "counts", "details"}。

判定口径（与计划反例一一对应）：
- 记录身份 (id, point) 须完整 755 条；重复与缺失逐点上报，仅打乱顺序不影响判定。
- 19 处受限起点与基线（docs/磨坊镇/逐栋实走.md 表，tools/hills_baseline.json）核对
  身份与坐标；新增阻塞判 FAIL，仅有恢复转人工复核清单，基线不自动改写。
- 边界专项「起点受阻仅能实走到边界」只证明路线未穿墙，原方向保持未测，不计入
  原点通过数；实走穿墙/越障或「仍未验证」判 FAIL，接口类故障判 BLOCKED。
- 错误总数以逐条记录为准（控制台只打印前 14 条明细），退出码、结束汇总、逐条记录
  两两矛盾时转 REVIEW。
- 报告为空、截断、脚本报错、缺结束行、记录文件缺失 → BLOCKED，先查执行器和测试，
  不派给玩法作者。
- 逐条记录早于测试脚本或基线 → 标过期转 REVIEW，重测受影响项。
- 图形项（截图/遮挡图册）在无头或不可见桌面失败时单列为未测，不阻止仅脚本范围 PASS。

只报告不修改：不写地图、不改基线、不决定返修。
"""
from __future__ import annotations

import json
import re
from collections import Counter
from pathlib import Path

PASS = "PASS"
FAIL = "FAIL"
BLOCKED = "BLOCKED"
REVIEW = "REVIEW"

# 与 game/tests/hills_edges.gd 的三类结论一致。
ORI = "原方向可验证"
EDGE_REACHED = "起点受阻仅能实走到边界"
NEVER = "仍未验证"
EDGE_KINDS = (ORI, EDGE_REACHED, NEVER)

# docs/磨坊镇/逐栋实走.md：81 处正门、337 个外墙段和 337 个角共 755 条记录；19 处受限。
EXPECTED_HOUSES = 81
EXPECTED_DOORS = 81
EXPECTED_WALLS = 337
EXPECTED_CORNERS = 337
EXPECTED_RECORDS = 755
EXPECTED_RESTRICTED = 19
ORIGIN_TOLERANCE = 0.005 + 1e-9  # 文档坐标保留两位小数

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parent
BASELINE_PATH = HERE / "hills_baseline.json"
# 过期核验的参照：输入早于测试脚本或基线的修改时间即标过期（测试可覆盖本列表）。
STALENESS_REFS = [
    REPO_ROOT / "game" / "tests" / "hills_field.gd",
    REPO_ROOT / "game" / "tests" / "hills_edges.gd",
    BASELINE_PATH,
]

# docs/磨坊镇/逐栋实走.md「19 处受限位置」：沿用旧探针零起始编号，坐标为东、南（米）。
DOC_RESTRICTED = (
    ("01", "水磨坊", "角", 0, 58.50, 47.50, "水域"),
    ("01", "水磨坊", "角", 1, 58.50, 60.50, "水域"),
    ("01", "水磨坊", "墙", 0, 58.55, 54.00, "水域"),
    ("04", "失物接待处", "墙", 3, 53.90, 88.05, "接待处工地"),
    ("L01", "甜品店", "角", 2, 109.50, 86.50, "L02 玩具店"),
    ("L01", "甜品店", "角", 6, 118.46, 95.42, "果酱筐"),
    ("L01", "甜品店", "墙", 2, 109.45, 90.50, "L02 玩具店"),
    ("L01", "甜品店", "墙", 5, 117.25, 95.37, "果酱筐"),
    ("L02", "玩具店", "角", 0, 110.50, 93.50, "L01 甜品店"),
    ("L02", "玩具店", "墙", 0, 110.55, 89.50, "L01 甜品店"),
    ("L02", "玩具店", "墙", 3, 101.15, 93.55, "本栋 0.4 米净距"),
    ("N02", "染坊", "角", 7, 41.10, 74.60, "N03 麦粉铺"),
    ("N02", "染坊", "墙", 3, 50.25, 73.80, "本栋 0.4 米净距"),
    ("N02", "染坊", "墙", 5, 45.55, 73.77, "本栋 0.4 米净距"),
    ("N02", "染坊", "墙", 7, 41.05, 71.33, "N03 麦粉铺"),
    ("N03", "麦粉铺", "墙", 1, 42.15, 71.88, "N02 染坊"),
    ("N06", "花店", "角", 0, 173.08, 43.59, "水域"),
    ("N11", "马具铺", "角", 3, 0.22, 133.44, "地图边界"),
    ("N35", "守桥人家", "角", 2, 201.30, 75.30, "水域"),
)

_DOC_TOTALS = {"houses": EXPECTED_HOUSES, "doors": EXPECTED_DOORS, "walls": EXPECTED_WALLS,
               "corners": EXPECTED_CORNERS, "records": EXPECTED_RECORDS,
               "restricted": EXPECTED_RESTRICTED}


def baseline_document() -> dict:
    """内置基线：81 栋 755 条记录的总量与 19 处受限位置（源自逐栋实走文档）。"""
    items = [{"id": i[0], "name": i[1], "kind": i[2], "index": i[3],
              "tag": f"{i[0]} {i[2]}{i[3]}", "origin": [i[4], i[5]], "blocker": i[6]}
             for i in DOC_RESTRICTED]
    return {"source": "docs/磨坊镇/逐栋实走.md · 19 处受限位置（2026-12-19）",
            "purpose": "多Agent协作改造计划 阶段2 只读验收试点基线；只读使用，禁止自动改写",
            "totals": dict(_DOC_TOTALS),
            "restricted_walls": sum(1 for i in DOC_RESTRICTED if i[2] == "墙"),
            "restricted_corners": sum(1 for i in DOC_RESTRICTED if i[2] == "角"),
            "items": items}


def load_baseline() -> dict:
    """优先读 tools/hills_baseline.json；缺失或损坏时回退内置文档表并在 warning 注明。"""
    doc = baseline_document()
    try:
        raw = json.loads(BASELINE_PATH.read_text(encoding="utf-8"))
        items = raw.get("items")
        if isinstance(items, list) and len(items) == EXPECTED_RESTRICTED:
            normalized = []
            for it in items:
                origin = it["origin"]
                if not isinstance(origin, (list, tuple)) or len(origin) != 2:
                    raise ValueError(f"origin 字段异常: {it.get('tag')}")
                index = int(it["index"])
                normalized.append({"id": str(it["id"]), "name": str(it.get("name", "")),
                                   "kind": str(it["kind"]), "index": index,
                                   "tag": f"{it['id']} {it['kind']}{index}",
                                   "origin": [float(origin[0]), float(origin[1])],
                                   "blocker": str(it.get("blocker", ""))})
            doc["items"] = normalized
            doc["source"] = str(raw.get("source", doc["source"]))
            return doc
        doc["warning"] = f"基线文件 {BASELINE_PATH.name} 的 items 不是 {EXPECTED_RESTRICTED} 项，回退内置文档表"
    except FileNotFoundError:
        doc["warning"] = f"基线文件 {BASELINE_PATH.name} 不存在，回退内置文档表"
    except (OSError, KeyError, TypeError, ValueError, json.JSONDecodeError) as exc:
        doc["warning"] = f"基线文件不可用（{exc}），回退内置文档表"
    return doc


_NUM = r"-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?"
_VEC_RE = re.compile(rf"^({_NUM})\s*,\s*({_NUM})$")
_POINT_RE = re.compile(r"^门$|^墙(\d+)$|^角(\d+)$")
FIELD_END_RE = re.compile(
    r"FIELD END\s+count=(\d+)\s+old=(\d+)\s+errors=(\d+)\s+frames=(\d+)\s+meters=(-?[\d.]+)")
FIELD_FAIL_RE = re.compile(r"^FAIL\s+(\S+)\s+(\S+)\s+\(([^)]*)\)\s+(.+)$")
FIELD_PROGRESS_RE = re.compile(r"^FIELD\s+left=(\d+)\s+(\S+)\s+rows=(\d+)\s+errors=(\d+)")
SCRIPT_ERROR_RE = re.compile(r"^(SCRIPT ERROR|USER ERROR|ERROR:|Parse Error|Cannot open file|Failed loading)")
EDGE_HEAD_RE = re.compile(
    r"^#(\d+)\s+(.+?)\s+(墙|角)(\d+)\s*\|\s*(.+?)\s*\|\s*"
    r"原点\((" + _NUM + r"),\s*(" + _NUM + r")\)\s*实际侧=(内|外)\s*\|\s*阻挡:\s*(.*)$")
EDGE_CONCLUSION_RE = re.compile(r"^\s*(" + "|".join(EDGE_KINDS) + r"):\s*(.*)$")
EDGE_HEADER_RE = re.compile(r"===\s*hills_edges\s*\|\s*复刻旧测试\s*untested=(\d+)\s*\|\s*构成\s*(.*?)\s*===")
EDGE_SUMMARY_RE = re.compile(
    r"SUMMARY\s*\|\s*原方向可验证\s+(\d+)\s*\|\s*起点受阻仅能实走到边界\s+(\d+)\s*\|\s*仍未验证\s+(\d+)\s*\|\s*合计\s+(\d+)")
EDGE_RESULT_RE = re.compile(r"RESULT:\s*(PASS|FAIL)\s*\(fails=(\d+),\s*原方向已验证\s+(\d+)/(\d+)")
EDGE_SECTION_RE = re.compile(r"^(FAIL|UNTESTED|OK)\s*\|\s*(.+?):\s*(\d+)\s*$")
EDGE_LIST_ITEM_RE = re.compile(r"^\s*-\s+(.*)$")


def parse_point(value):
    """解析二维点：Godot 序列化的 "(x, y)" 字符串、[x, y]、{"x": .., "y": ..}。"""
    if isinstance(value, dict):
        try:
            return (float(value["x"]), float(value["y"]))
        except (KeyError, TypeError, ValueError):
            return None
    if isinstance(value, (list, tuple)):
        if len(value) == 2:
            try:
                return (float(value[0]), float(value[1]))
            except (TypeError, ValueError):
                return None
        return None
    if isinstance(value, str):
        raw = value.strip()
        if raw.startswith("(") and raw.endswith(")"):
            raw = raw[1:-1].strip()
        m = _VEC_RE.fullmatch(raw)
        if m:
            return (float(m.group(1)), float(m.group(2)))
    return None


def _point_kind(point: str):
    """返回 (门|墙|角, 序号)；无法识别返回 (None, None)。"""
    m = _POINT_RE.match(point)
    if not m:
        return None, None
    if point == "门":
        return "门", None
    if point.startswith("墙"):
        return "墙", int(m.group(1))
    return "角", int(m.group(2))


def load_rows(rows_path):
    """读取 walk.jsonl。返回 (rows, problems, path)；末行解析失败记为截断。"""
    problems = []
    if rows_path is None:
        return [], [{"kind": "缺失", "detail": "未提供逐条记录文件"}], None
    path = Path(rows_path)
    if not path.is_file():
        return [], [{"kind": "缺失", "detail": f"逐条记录文件不存在: {path}"}], None
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError as exc:
        return [], [{"kind": "缺失", "detail": f"逐条记录文件不可读: {exc}"}], None
    if not text.strip():
        return [], [{"kind": "为空", "detail": f"逐条记录文件为空: {path}"}], path
    lines = text.splitlines()
    nonblank = [i for i, ln in enumerate(lines, 1) if ln.strip()]
    rows = []
    for i in nonblank:
        try:
            row = json.loads(lines[i - 1])
        except json.JSONDecodeError as exc:
            kind = "截断" if i == nonblank[-1] else "损坏"
            problems.append({"kind": kind, "line": i,
                             "detail": f"第 {i} 行不是完整 JSON（{exc.msg}）",
                             "text": lines[i - 1].strip()[:120]})
            continue
        if not isinstance(row, dict):
            problems.append({"kind": "损坏", "line": i, "detail": f"第 {i} 行不是 JSON 对象",
                             "text": lines[i - 1].strip()[:120]})
            continue
        rows.append(row)
    return rows, problems, path


def analyze_rows(rows):
    """统计记录身份 (id, point)，找出重复、缺失、结构异常与受限（legacy）记录。

    缺失判定：门前记录缺失直接具名；墙/角按每栋零起始连续编号找中断点具名
    （几何退化也可能造成编号中断，理由里注明需人工复核）；墙与角数量不等且
    无编号中断时（可能缺末尾记录或几何退化）转人工复核。
    """
    counters = {"records": len(rows), "houses": 0, "doors": 0, "walls": 0, "corners": 0}
    houses = {}
    identity = Counter()
    legacy = []
    issue_rows = []
    images = obstruction = 0
    malformed = []
    for pos, row in enumerate(rows, 1):
        rid = row.get("id")
        point = row.get("point")
        origin = parse_point(row.get("p"))
        if rid is None or point is None or origin is None:
            malformed.append({"line": pos,
                              "detail": f"缺少 id/point/p（id={rid!r} point={point!r}）"})
            continue
        rid, point = str(rid), str(point)
        kind, index = _point_kind(point)
        if kind is None:
            malformed.append({"line": pos, "detail": f"point 无法识别：{point!r}（应为 门/墙N/角N）"})
            continue
        tag = f"{rid} {point}"
        identity[tag] += 1
        slot = houses.setdefault(rid, {"door": 0, "walls": set(), "corners": set()})
        if kind == "门":
            slot["door"] += 1
            counters["doors"] += 1
        elif kind == "墙":
            slot["walls"].add(index)
            counters["walls"] += 1
        else:
            slot["corners"].add(index)
            counters["corners"] += 1
        if row.get("legacy"):
            legacy.append({"tag": tag, "id": rid, "point": point, "origin": origin,
                           "reason": row.get("reason")})
        issues = row.get("issues") or []
        if issues:
            issue_rows.append({"tag": tag, "issues": [str(i) for i in issues]})
        if row.get("image"):
            images += 1
        if row.get("obstruction"):
            obstruction += 1
    counters["houses"] = len(houses)
    duplicates = [{"tag": tag, "count": n} for tag, n in sorted(identity.items()) if n > 1]
    missing = []
    structural = []
    for rid in sorted(houses):
        slot = houses[rid]
        if slot["door"] == 0:
            missing.append({"tag": f"{rid} 门", "why": "缺门前记录"})
        walls, corners = slot["walls"], slot["corners"]
        wall_gaps = [i for i in range(max(walls) + 1) if i not in walls] if walls else []
        corner_gaps = [i for i in range(max(corners) + 1) if i not in corners] if corners else []
        for i in wall_gaps:
            missing.append({"tag": f"{rid} 墙{i}",
                            "why": f"墙编号 0..{max(walls)} 中断，疑似缺失（若属零长边退化需人工复核）"})
        for i in corner_gaps:
            missing.append({"tag": f"{rid} 角{i}",
                            "why": f"角编号 0..{max(corners)} 中断，疑似缺失（若属共线退化需人工复核）"})
        if bool(walls) != bool(corners):
            missing.append({"tag": rid, "why": "只有墙记录或只有角记录（轮廓至少三边三角，疑似整组丢失）"})
        elif not walls:
            missing.append({"tag": rid, "why": "整栋只有门前记录"})
        elif len(walls) != len(corners) and not wall_gaps and not corner_gaps:
            structural.append({"id": rid, "walls": len(walls), "corners": len(corners),
                               "why": "墙记录数与角记录数不一致且无编号中断（可能缺末尾记录或几何退化）"})
    return {"counters": counters, "identity_count": len(identity),
            "duplicates": duplicates, "missing": missing, "structural": structural,
            "legacy": legacy, "issue_rows": issue_rows,
            "images": images, "obstruction": obstruction, "malformed": malformed}


def parse_field_log(text):
    """解析 hills_field.gd 控制台输出：FIELD END 汇总、FAIL 明细、进度与脚本报错。"""
    out = {"end": None, "end_present": False, "end_line": None,
           "fail_lines": [], "progress": 0, "script_errors": [], "banner": False}
    for raw in str(text or "").splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("Godot Engine"):
            out["banner"] = True
        if SCRIPT_ERROR_RE.match(line):
            out["script_errors"].append(line)
        m = FIELD_END_RE.search(line)
        if m:
            out["end_present"] = True
            out["end_line"] = line
            out["end"] = {"count": int(m.group(1)), "old": int(m.group(2)),
                          "errors": int(m.group(3)), "frames": int(m.group(4)),
                          "meters": float(m.group(5))}
            continue
        m = FIELD_FAIL_RE.match(line)
        if m:
            out["fail_lines"].append({"id": m.group(1), "point": m.group(2),
                                      "at": m.group(3), "reason": m.group(4)})
            continue
        if FIELD_PROGRESS_RE.match(line):
            out["progress"] += 1
    return out


def parse_edge_log(text):
    """解析 hills_edges.gd 控制台输出：表头、19 条逐项、SUMMARY、RESULT 与明细。"""
    out = {"header": None, "items": [], "summary": None, "result": None, "end_present": False,
           "sections": {}, "script_errors": [], "banner": False}
    current_section = None
    for raw in str(text or "").splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("Godot Engine"):
            out["banner"] = True
        if SCRIPT_ERROR_RE.match(line):
            out["script_errors"].append(line)
        m = EDGE_HEADER_RE.search(line)
        if m:
            out["header"] = {"untested": int(m.group(1)), "composition": m.group(2)}
            current_section = None
            continue
        m = EDGE_HEAD_RE.match(line)
        if m:
            out["items"].append({"no": int(m.group(1)), "id": m.group(2), "kind": m.group(3),
                                 "index": int(m.group(4)),
                                 "tag": f"{m.group(2)} {m.group(3)}{m.group(4)}",
                                 "why": m.group(5),
                                 "origin": [float(m.group(6)), float(m.group(7))],
                                 "side": m.group(8), "blocker": m.group(9),
                                 "conclusion": None, "detail": ""})
            continue
        m = EDGE_CONCLUSION_RE.match(line)
        if m and out["items"]:
            out["items"][-1]["conclusion"] = m.group(1)
            out["items"][-1]["detail"] = m.group(2)
            continue
        m = EDGE_SUMMARY_RE.search(line)
        if m:
            out["summary"] = {"ori": int(m.group(1)), "edge_reached": int(m.group(2)),
                              "never": int(m.group(3)), "total": int(m.group(4))}
            continue
        m = EDGE_SECTION_RE.match(line)
        if m:
            current_section = {"kind": m.group(1), "title": m.group(2).strip(),
                               "count": int(m.group(3)), "items": []}
            out["sections"].setdefault(m.group(1), []).append(current_section)
            continue
        m = EDGE_LIST_ITEM_RE.match(line)
        if m and current_section is not None:
            current_section["items"].append(m.group(1))
            continue
        m = EDGE_RESULT_RE.search(line)
        if m:
            out["end_present"] = True
            out["result"] = {"status": m.group(1), "fails": int(m.group(2)),
                             "ori": int(m.group(3)), "denom": int(m.group(4))}
    kinds = {k: 0 for k in EDGE_KINDS}
    for it in out["items"]:
        if it["conclusion"] in kinds:
            kinds[it["conclusion"]] += 1
    out["kinds"] = kinds
    out["fail_items"] = [t for sec in out["sections"].get("FAIL", []) for t in sec["items"]]
    out["untested_items"] = [t for sec in out["sections"].get("UNTESTED", []) for t in sec["items"]]
    return out


def classify_edge_fail(item: str) -> str:
    """区分边界专项 FAIL 明细：接口故障 / 清单变化 / 仍未到达 / 实走穿墙越障 / 其他。"""
    if "旧起点基线应为" in item:
        return "checklist"
    if ("缺少" in item and "()" in item) or "实例化为空" in item or "非 Array" in item \
            or "含非 Dictionary" in item:
        return "interface"
    if "仍有未到达的边界" in item:
        return "unreachable"
    if "实走穿墙" in item or "越障" in item:
        return "pierce"
    return "other"


def compare_restricted(field_legacy, edge_items, baseline_items):
    """把两份专项的受限清单与基线核对身份与坐标，分列新增与恢复。"""
    base = {it["tag"]: it for it in baseline_items}
    field_map = {r["tag"]: r for r in field_legacy}
    edge_map = {it["tag"]: it for it in edge_items}
    new_blocks = sorted((set(field_map) - set(base)) | (set(edge_map) - set(base)))
    recovered = sorted((set(base) - set(field_map)) | (set(base) - set(edge_map)))
    mismatches = []
    for tag in sorted(base):
        expect = base[tag]["origin"]
        if tag in edge_map:
            actual = edge_map[tag]["origin"]
            if abs(actual[0] - expect[0]) > ORIGIN_TOLERANCE or abs(actual[1] - expect[1]) > ORIGIN_TOLERANCE:
                mismatches.append({"tag": tag, "source": "边界专项",
                                   "expect": list(expect), "actual": list(actual)})
        if tag in field_map:
            actual = list(field_map[tag]["origin"])
            if abs(actual[0] - expect[0]) > ORIGIN_TOLERANCE or abs(actual[1] - expect[1]) > ORIGIN_TOLERANCE:
                mismatches.append({"tag": tag, "source": "连续实走",
                                   "expect": list(expect), "actual": actual})
    only_field = sorted(set(field_map) - set(edge_map))
    only_edge = sorted(set(edge_map) - set(field_map))
    return {"field_tags": sorted(field_map), "edge_tags": sorted(edge_map),
            "new_blocks": new_blocks, "recovered": recovered,
            "coordinate_mismatches": mismatches,
            "disagreement": bool(only_field or only_edge),
            "only_in_field": only_field, "only_in_edge": only_edge}


def check_staleness(*paths) -> dict:
    """按修改时间核对输入是否早于测试脚本或基线（换用上次输出 → 标过期）。"""
    refs = [Path(p) for p in STALENESS_REFS if p and Path(p).is_file()]
    out = {"refs": [str(p) for p in refs], "checked": bool(refs), "stale": [], "note": ""}
    if not refs:
        out["note"] = "未找到测试脚本或基线时间戳，跳过过期核验"
        return out
    newest = max(refs, key=lambda p: p.stat().st_mtime)
    for p in paths:
        if not p:
            continue
        p = Path(p)
        if p.is_file() and p.stat().st_mtime < newest.stat().st_mtime - 1e-6:
            out["stale"].append(f"{p.name} 的修改时间早于 {newest.name}：标为过期，重测受影响项")
    return out


def _resolve_log(value):
    """允许直接传控制台文本或日志文件路径；返回 (文本, 来源文件 Path 或 None)。"""
    if value is None:
        return "", None
    text = str(value)
    if "\n" in text or len(text) > 4096:
        return text, None
    candidate = Path(text)
    try:
        if candidate.is_file():
            return candidate.read_text(encoding="utf-8", errors="replace"), candidate
    except OSError:
        pass
    return text, None


def evaluate(rows_path: Path, field_log: str, field_code: int, edge_log: str, edge_code: int) -> dict:
    """解析两份报告并给出判定；只读，不修改任何文件。"""
    blocked = []
    review = []
    fail = []
    notes = []

    def add(bucket, kind, detail):
        bucket.append({"kind": kind, "detail": detail})

    rows_path = Path(rows_path) if rows_path is not None else None
    rows, row_problems, rows_file = load_rows(rows_path)
    analysis = analyze_rows(rows)
    counters = analysis["counters"]
    row_issues_total = sum(len(r["issues"]) for r in analysis["issue_rows"])

    field_text, field_file = _resolve_log(field_log)
    flog = parse_field_log(field_text)
    edge_text, edge_file = _resolve_log(edge_log)
    elog = parse_edge_log(edge_text)
    base = load_baseline()

    # 记录文件不完整或含坏行时，身份与总量结论不可靠，只判 BLOCKED。
    reliable = not row_problems and not analysis["malformed"]
    end = flog["end"]
    kinds = elog["kinds"]
    fail_items = [{"text": t, "kind": classify_edge_fail(t)} for t in elog["fail_items"]]
    untested_origins = sorted(it["tag"] for it in elog["items"]
                              if it["conclusion"] in (EDGE_REACHED, NEVER))

    # ── 输入可用性：空报告、截断、脚本报错、缺结束行 → BLOCKED ──────────
    for p in row_problems:
        add(blocked, "输入-" + p["kind"], p["detail"])
    for mrow in analysis["malformed"]:
        add(blocked, "记录损坏", f"第 {mrow['line']} 行：{mrow['detail']}")
    if not field_text.strip():
        add(blocked, "报告为空", "连续实走控制台报告为空")
    if not edge_text.strip():
        add(blocked, "报告为空", "边界专项控制台报告为空")
    for line in flog["script_errors"]:
        add(blocked, "脚本报错", line)
    for line in elog["script_errors"]:
        add(blocked, "脚本报错", line)
    if not flog["end_present"]:
        add(blocked, "结束行缺失", "连续实走报告缺 FIELD END 结束行（可能截断或未跑完）")
    elif end is None:
        add(review, "结束行不可解析", str(flog["end_line"]))
    if not elog["end_present"]:
        add(blocked, "结束行缺失", "边界专项报告缺 RESULT 结束行（可能截断或未跑完）")
    elif elog["result"] is None:
        add(review, "结束行不可解析", "边界专项 RESULT 行无法解析")

    # ── 边界专项内容 ────────────────────────────────────────────────
    for item in fail_items:
        if item["kind"] == "interface":
            add(blocked, "边界接口故障", item["text"])
        elif item["kind"] == "checklist":
            add(review, "边界清单变化", item["text"])
        else:
            add(fail, "边界专项失败", item["text"])
    if kinds[NEVER] > 0:
        add(fail, "边界仍未验证",
            f"{kinds[NEVER]} 处仍未验证：{', '.join(untested_origins)}")
    if elog["header"] is None:
        add(review, "边界表头缺失", "未找到 === hills_edges 表头行")
    elif elog["items"] and elog["header"]["untested"] != len(elog["items"]):
        add(review, "边界表头矛盾",
            f"表头 untested={elog['header']['untested']} 但逐条 {len(elog['items'])} 条")
    elif elog["header"] and elog["header"]["untested"] > 0 and not elog["items"]:
        add(review, "边界逐条缺失",
            f"表头称 untested={elog['header']['untested']} 但未解析到逐条记录")
    if elog["summary"] is not None and elog["items"]:
        expect = {"ori": kinds[ORI], "edge_reached": kinds[EDGE_REACHED],
                  "never": kinds[NEVER], "total": len(elog["items"])}
        if elog["summary"] != expect:
            add(review, "边界汇总矛盾",
                f"SUMMARY {elog['summary']} 与逐条结论 {expect} 不一致")
    if elog["result"] is not None:
        res = elog["result"]
        if res["fails"] != len(elog["fail_items"]):
            add(review, "边界明细矛盾",
                f"RESULT fails={res['fails']} 但明细 {len(elog['fail_items'])} 条")
        if res["ori"] != kinds[ORI] or res["denom"] != len(elog["items"]):
            add(review, "边界原方向计数矛盾",
                f"RESULT 原方向已验证 {res['ori']}/{res['denom']} 与逐条 {kinds[ORI]}/{len(elog['items'])} 不一致")
        if res["status"] == "PASS" and (res["fails"] > 0 or elog["fail_items"]):
            add(review, "边界结果矛盾", "RESULT 为 PASS 但存在 FAIL 明细")
        if res["status"] == "FAIL" and res["fails"] == 0 and not elog["fail_items"]:
            add(review, "边界结果矛盾", "RESULT 为 FAIL 但 fails=0 且无明细")
        if edge_code is not None:
            if edge_code == 0 and res["status"] != "PASS":
                add(review, "退出码矛盾", f"边界专项退出码 0，但 RESULT 为 {res['status']}")
            if edge_code != 0 and res["status"] == "PASS":
                add(review, "退出码矛盾", f"边界专项退出码 {edge_code}，但 RESULT 为 PASS")
    if edge_code is None:
        add(review, "退出码缺失", "边界专项未提供退出码")

    # ── 连续实走：记录身份、总量与三方互核 ────────────────────────────
    if reliable:
        if counters["records"] != EXPECTED_RECORDS:
            add(fail, "记录总数", f"逐条记录 {counters['records']} 条 ≠ {EXPECTED_RECORDS}")
        if counters["houses"] != EXPECTED_HOUSES:
            add(fail, "建筑数", f"出现 {counters['houses']} 栋建筑 ≠ {EXPECTED_HOUSES}")
        if counters["doors"] != EXPECTED_DOORS:
            add(fail, "门前记录", f"门前记录 {counters['doors']} 条 ≠ {EXPECTED_DOORS}")
        if counters["walls"] != EXPECTED_WALLS:
            add(fail, "墙记录", f"墙记录 {counters['walls']} 条 ≠ {EXPECTED_WALLS}")
        if counters["corners"] != EXPECTED_CORNERS:
            add(fail, "角记录", f"角记录 {counters['corners']} 条 ≠ {EXPECTED_CORNERS}")
        for d in analysis["duplicates"]:
            add(fail, "记录重复", f"{d['tag']} 出现 {d['count']} 次")
        for m in analysis["missing"]:
            add(fail, "记录缺失", f"{m['tag']}：{m['why']}")
        for s in analysis["structural"]:
            add(review, "记录结构待复核",
                f"{s['id']}：墙 {s['walls']} 条、角 {s['corners']} 条——{s['why']}")

        if end is not None:
            if end["count"] != counters["records"]:
                add(review, "结束汇总与记录矛盾",
                    f"FIELD END count={end['count']} 但逐条记录 {counters['records']} 条")
            if end["errors"] != row_issues_total:
                add(review, "结束汇总与记录矛盾",
                    f"FIELD END errors={end['errors']} 但逐条记录共 {row_issues_total} 条 issue")
            if end["old"] != len(analysis["legacy"]):
                add(review, "结束汇总与记录矛盾",
                    f"FIELD END old={end['old']} 但 legacy 记录 {len(analysis['legacy'])} 条")
            clean_summary = (end["errors"] == 0 and end["count"] == EXPECTED_RECORDS
                             and end["old"] == EXPECTED_RESTRICTED)
            if field_code is None:
                add(review, "退出码缺失", "连续实走未提供退出码")
            elif field_code == 0 and not clean_summary:
                add(review, "退出码矛盾",
                    f"连续实走退出码 0，但结束汇总 count={end['count']} old={end['old']} errors={end['errors']}")
            elif field_code != 0 and clean_summary:
                add(review, "退出码矛盾",
                    f"连续实走退出码 {field_code}，但结束汇总 count/old/errors 全部达标")
            if end["errors"] > 0:
                add(fail, "实走错误",
                    f"连续实走记录 {end['errors']} 条错误"
                    f"（控制台明细 {len(flog['fail_lines'])} 条，逐条记录已全部保留）")
        if field_code is None:
            add(review, "退出码缺失", "连续实走未提供退出码")

    # ── 19 处受限起点：身份、坐标、新增与恢复 ────────────────────────
    cmp = compare_restricted(analysis["legacy"], elog["items"], base["items"])
    if base.get("warning"):
        notes.append(base["warning"])
    if reliable:
        if cmp["new_blocks"]:
            add(fail, "新增阻塞", "基线外的受限点：" + "、".join(cmp["new_blocks"]))
        if cmp["recovered"]:
            add(review, "恢复待复核",
                "基线中的受限点本轮未再出现：" + "、".join(cmp["recovered"])
                + "（需人工复核清单，基线不自动改写）")
        for m in cmp["coordinate_mismatches"]:
            add(fail, "原点坐标不符",
                f"{m['tag']}（{m['source']}）原点 {m['actual']} 与基线 {m['expect']} 不符")
        if cmp["disagreement"]:
            add(review, "两专项受限清单不一致",
                f"仅连续实走有：{', '.join(cmp['only_in_field']) or '无'}；"
                f"仅边界专项有：{', '.join(cmp['only_in_edge']) or '无'}")

    # ── 图形项：无头或不可见桌面失败时单列未测 ────────────────────────
    graphics = {"captured": analysis["images"], "obstruction": analysis["obstruction"],
                "untested": False, "note": ""}
    if any("截图失败" in i for r in analysis["issue_rows"] for i in r["issues"]):
        add(fail, "截图失败", "逐条记录存在「截图失败」issue")
    if analysis["images"] == 0 and analysis["obstruction"] == 0:
        graphics["untested"] = True
        graphics["note"] = ("记录中无截图字段：图形项（遮挡与门前图册）未测——"
                            "可能为无头运行或不可见桌面建立失败；继续无头静音判定，不阻止仅脚本范围结论")

    # ── 过期核验 ───────────────────────────────────────────────────
    stale = check_staleness(rows_file, field_file, edge_file)
    for s in stale["stale"]:
        add(review, "输入过期", s)

    if not flog["banner"] or not elog["banner"]:
        notes.append("控制台报告未见 Godot 版本横幅：引擎版本与运行参数由运行器核对")
    notes.append("本工具只读判定：不改地图、不改基线、不决定返修；"
                 "测试中途改文件与未提交状态由运行器控制，过期核验仅按时间戳。")

    # ── 结论 ───────────────────────────────────────────────────────
    hard_review = [r for r in review if r["kind"] != "恢复待复核"]
    soft_review = [r for r in review if r["kind"] == "恢复待复核"]
    if blocked:
        status = BLOCKED
        verdict = f"执行受阻（{len(blocked)} 项）：先查运行器与测试脚本，不派给玩法作者"
    elif hard_review:
        status = REVIEW
        verdict = f"需人工复核（{len(hard_review)} 项）：{hard_review[0]['kind']}——{hard_review[0]['detail']}"
    elif fail:
        status = FAIL
        verdict = f"判 FAIL（{len(fail)} 项不符合判据）：{fail[0]['kind']}——{fail[0]['detail']}"
    elif soft_review:
        status = REVIEW
        verdict = "受限清单出现恢复项：需人工复核清单；基线未改写"
    else:
        status = PASS
        verdict = (f"仅脚本范围通过：{counters['records']} 条记录身份完整，"
                   "19 处受限与基线一致，退出码与结束行一致")
        if kinds[EDGE_REACHED]:
            verdict += f"；原方向未测 {kinds[EDGE_REACHED]} 处已单列"
        if graphics["untested"]:
            verdict += "；图形项未测已注明"

    details = {
        "field": {
            "rows_path": str(rows_path) if rows_path else None,
            "records": counters["records"],
            "reliable": reliable,
            "problems": row_problems,
            "totals": dict(counters),
            "expected": {"records": EXPECTED_RECORDS, "houses": EXPECTED_HOUSES,
                         "doors": EXPECTED_DOORS, "walls": EXPECTED_WALLS,
                         "corners": EXPECTED_CORNERS},
            "identity": {"duplicates": analysis["duplicates"], "missing": analysis["missing"],
                         "structural": analysis["structural"], "malformed": analysis["malformed"]},
            "end_line": flog["end_line"],
            "end": end,
            "console_fail_lines": flog["fail_lines"],
            "console_fail_count": len(flog["fail_lines"]),
            "progress_lines": flog["progress"],
            "script_errors": flog["script_errors"],
            "issues": analysis["issue_rows"],
            "issue_total": row_issues_total,
            "legacy_tags": sorted(r["tag"] for r in analysis["legacy"]),
        },
        "edges": {
            "header": elog["header"],
            "items": elog["items"],
            "kinds": dict(kinds),
            "summary": elog["summary"],
            "result": elog["result"],
            "fail_items": fail_items,
            "untested_items": elog["untested_items"],
            "script_errors": elog["script_errors"],
            "end_present": elog["end_present"],
        },
        "restricted": {
            "baseline_source": base["source"],
            "baseline_warning": base.get("warning"),
            "baseline_tags": sorted(it["tag"] for it in base["items"]),
            "field_tags": cmp["field_tags"],
            "edge_tags": cmp["edge_tags"],
            "new_blocks": cmp["new_blocks"],
            "recovered": cmp["recovered"],
            "only_in_field": cmp["only_in_field"],
            "only_in_edge": cmp["only_in_edge"],
            "coordinate_mismatches": cmp["coordinate_mismatches"],
            "edge_kinds": dict(kinds),
            "untested_origins": untested_origins,
        },
        "graphics": graphics,
        "staleness": stale,
        "notes": notes,
        "reasons": {"blocked": blocked, "fail": fail, "review": review},
    }
    counts = {
        "records": counters["records"],
        "records_unique": analysis["identity_count"],
        "duplicates": len(analysis["duplicates"]),
        "missing": len(analysis["missing"]),
        "houses": counters["houses"],
        "doors": counters["doors"],
        "walls": counters["walls"],
        "corners": counters["corners"],
        "field_exit": field_code,
        "field_end_present": flog["end_present"],
        "field_count": end["count"] if end else None,
        "field_old": end["old"] if end else None,
        "field_errors_recorded": end["errors"] if end else None,
        "field_errors_from_rows": row_issues_total,
        "field_errors_printed": len(flog["fail_lines"]),
        "restricted_baseline": len(base["items"]),
        "restricted_field": len(analysis["legacy"]),
        "restricted_edge": len(elog["items"]),
        "edge_exit": edge_code,
        "edge_result": elog["result"]["status"] if elog["result"] else None,
        "edge_untested_header": elog["header"]["untested"] if elog["header"] else None,
        "edge_items": len(elog["items"]),
        "edge_ori_verified": kinds[ORI],
        "edge_ori_reached_not_verified": kinds[EDGE_REACHED],
        "edge_ori_unverified": kinds[NEVER],
        "edge_fails": len(elog["fail_items"]),
        "new_blocks": len(cmp["new_blocks"]),
        "recovered": len(cmp["recovered"]),
        "coordinate_mismatches": len(cmp["coordinate_mismatches"]),
        "graphics_captured": analysis["images"],
        "graphics_untested": graphics["untested"],
        "stale_inputs": len(stale["stale"]),
    }
    return {"status": status, "verdict": verdict, "counts": counts, "details": details}
