"""沿第四版图纸的道路中心线估算水平距离。游戏内通行需另行实测。

在本目录使用与镇图.py 相同的 Python 环境（Shapely 2）。自测仅需标准库。
  py -3 -B 路程.py 03 05
  py -3 -B 路程.py 08 05
  py -3 -B 路程.py --self-test
"""
import heapq
import sys
from math import floor, hypot

EPS = 1e-6


class _Road:
    """一条道路的折线中心线，带累计水平里程与分段线性标高。"""

    def __init__(self, name, points):
        self.name = name
        self.points = []
        for p in points:
            z = float(p[2]) if len(p) > 2 else 0.0
            self.points.append((float(p[0]), float(p[1]), z))
        self.parts = []
        s = 0.0
        for a, b in zip(self.points, self.points[1:]):
            dx, dy = b[0] - a[0], b[1] - a[1]
            d = hypot(dx, dy)
            if d <= EPS:
                continue
            self.parts.append((s, s + d, a, b, dx, dy, d))
            s += d
        self.length = s

    def nearest(self, x, y):
        """返回 (里程s, 投影x, 投影y, 投影z, 水平偏离距离)。"""
        best = None
        for s0, _s1, a, b, dx, dy, d in self.parts:
            t = ((x - a[0]) * dx + (y - a[1]) * dy) / (d * d)
            t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
            px, py = a[0] + dx * t, a[1] + dy * t
            d2 = (x - px) ** 2 + (y - py) ** 2
            if best is None or d2 < best[0]:
                z = a[2] + (b[2] - a[2]) * t
                best = (d2, s0 + t * d, px, py, z)
        if best is None:
            return None
        return best[1], best[2], best[3], best[4], best[0] ** 0.5

    def splits_near(self, x, y, tol):
        """点落在折线 tol 内时，返回所有可拆边的累计里程。"""
        result = []
        for s0, _s1, a, _b, dx, dy, d in self.parts:
            t = ((x - a[0]) * dx + (y - a[1]) * dy) / (d * d)
            t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
            px, py = a[0] + dx * t, a[1] + dy * t
            if hypot(x - px, y - py) <= tol:
                result.append(s0 + t * d)
        return result

    def at(self, s):
        if not self.parts:
            return None
        if s <= 0.0:
            return self.parts[0][2]
        if s >= self.length:
            return self.parts[-1][3]
        for s0, s1, a, b, dx, dy, d in self.parts:
            if s <= s1 + 1e-12:
                t = (s - s0) / d
                t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
                return (a[0] + dx * t, a[1] + dy * t, a[2] + (b[2] - a[2]) * t)
        return self.parts[-1][3]


class _Nodes:
    """按坐标容差合并同一接点，避免浮点误差把路口拆成两个点。"""

    def __init__(self, tol):
        self.tol = tol
        self.coords = []
        self.grid = {}

    def _cell(self, x, y):
        return floor(x / self.tol), floor(y / self.tol)

    def find(self, x, y):
        cx, cy = self._cell(x, y)
        for ix in (cx - 1, cx, cx + 1):
            for iy in (cy - 1, cy, cy + 1):
                for nid in self.grid.get((ix, iy), ()):
                    ox, oy = self.coords[nid]
                    if (x - ox) ** 2 + (y - oy) ** 2 <= self.tol ** 2:
                        return nid
        return None

    def add(self, x, y):
        nid = self.find(x, y)
        if nid is not None:
            return nid
        nid = len(self.coords)
        self.coords.append((x, y))
        self.grid.setdefault(self._cell(x, y), []).append(nid)
        return nid


def _block_road(block):
    if isinstance(block, dict):
        return block.get("road")
    if isinstance(block, (tuple, list)) and len(block) > 5:
        return block[5]
    return None


def _block_name(block, fallback):
    if isinstance(block, dict):
        return str(block.get("name", fallback))
    if isinstance(block, (tuple, list)) and block:
        return str(block[0])
    return str(fallback)


def _entry_points(raw):
    coords = getattr(raw, "coords", raw)
    return [(float(c[0]), float(c[1])) for c in coords]


def _crossing_points(road_map):
    """不同街的二维中心线在线段内部实际相交时，返回平交换路点；不跨缺口。"""
    crossed = []
    items = list(road_map.values())
    for i, road_a in enumerate(items):
        for road_b in items[i + 1:]:
            for _s0, _s1, a, _b, dx, dy, _d in road_a.parts:
                for _t0, _t1, c, _dpt, ex, ey, _e in road_b.parts:
                    denom = dx * ey - dy * ex
                    if abs(denom) <= 1e-12:
                        continue
                    qx, qy = c[0] - a[0], c[1] - a[1]
                    t = (qx * ey - qy * ex) / denom
                    u = (qx * dy - qy * dx) / denom
                    if -1e-9 <= t <= 1.0 + 1e-9 and -1e-9 <= u <= 1.0 + 1e-9:
                        t = min(1.0, max(0.0, t))
                        crossed.append((a[0] + dx * t, a[1] + dy * t))
    return crossed


def build_network(roads, blocks, entries):
    """由纯数据构建路网。

    roads: {街名: [(x, y, z), ...]}（也兼容镇图.roads 的 (宽, LineString, 点列)）
    blocks: {编号: 序列，索引 5 为接入街名；或 {"name", "road"}}
    entries: {编号: [(x, y), ...] 或带 .coords 的折线}
    """
    road_map = {}
    for name, raw in roads.items():
        pts = raw
        if (isinstance(raw, (tuple, list)) and len(raw) == 3
                and isinstance(raw[0], (int, float))):
            pts = raw[2]
        if hasattr(pts, "coords"):
            pts = list(pts.coords)
        road = _Road(name, pts)
        if road.parts:
            road_map[name] = road

    entry_codes = set(entries.keys())
    place_errors = {}
    attachments = {}
    for code in entries:
        block = blocks.get(code)
        if block is None:
            place_errors[code] = "缺少 blocks 记录"
            continue
        road_name = _block_road(block)
        if road_name not in road_map:
            place_errors[code] = f"指定接入道路「{road_name}」不存在或没有有效中心线"
            continue
        try:
            pts = _entry_points(entries[code])
        except (TypeError, ValueError, IndexError):
            place_errors[code] = "entries 坐标无效"
            continue
        if not pts:
            place_errors[code] = "entries 没有坐标点"
            continue
        road = road_map[road_name]
        proj = road.nearest(pts[-1][0], pts[-1][1])
        entry_len = sum(hypot(b[0] - a[0], b[1] - a[1])
                        for a, b in zip(pts, pts[1:]))
        gap = proj[4] if proj[4] > EPS else 0.0
        attachments[code] = {
            "code": code,
            "name": _block_name(block, code),
            "road": road_name,
            "entry_points": pts,
            "entry_segments": max(0, len(pts) - 1),
            "entry_length": entry_len,
            "gap": gap,
            "branch_length": entry_len + gap,
            "attach_s": proj[0],
            "attach_xyz": (proj[1], proj[2], proj[3]),
            "attach_node": None,
        }

    # 拆边候选点：道路顶点 + 出入口投影点 + 中心线实际交点。
    candidates = [
        (x, y)
        for road in road_map.values()
        for x, y, _z in road.points
    ]
    candidates.extend(
        (att["attach_xyz"][0], att["attach_xyz"][1])
        for att in attachments.values()
    )
    candidates.extend(_crossing_points(road_map))

    nodes = _Nodes(EPS)
    adj = []

    def node_at(x, y):
        nid = nodes.add(x, y)
        while len(adj) <= nid:
            adj.append([])
        return nid

    for road_name, road in road_map.items():
        splits = [0.0, road.length]
        for x, y in candidates:
            splits.extend(road.splits_near(x, y, EPS))
        splits.sort()
        merged = []
        for s in splits:
            s = 0.0 if s < 0.0 else (road.length if s > road.length else s)
            if not merged or s - merged[-1] > EPS:
                merged.append(s)
            elif s >= road.length:
                merged[-1] = road.length
        for s0, s1 in zip(merged, merged[1:]):
            if s1 - s0 <= EPS:
                continue
            p0, p1 = road.at(s0), road.at(s1)
            if p0 is None or p1 is None:
                continue
            u, v = node_at(p0[0], p0[1]), node_at(p1[0], p1[1])
            if u == v:
                continue
            length = s1 - s0
            dz = p1[2] - p0[2]
            adj[u].append((v, length, dz, road_name))
            adj[v].append((u, length, -dz, road_name))

    for att in attachments.values():
        px, py, _pz = att["attach_xyz"]
        nid = nodes.find(px, py)
        if nid is None:
            nid = node_at(px, py)
        att["attach_node"] = nid

    return {
        "roads": road_map,
        "adj": adj,
        "attachments": attachments,
        "place_errors": place_errors,
        "entry_codes": entry_codes,
    }


def _shortest_path(adj, start, goal):
    """按水平边权做 Dijkstra；返回 (水平距离, [(街名, 米, 沿行进方向的dz), ...])。"""
    if start == goal:
        return 0.0, []
    dist = [float("inf")] * len(adj)
    prev = [None] * len(adj)
    dist[start] = 0.0
    heap = [(0.0, start)]
    while heap:
        d, u = heapq.heappop(heap)
        if d > dist[u]:
            continue
        if u == goal:
            break
        for v, length, dz, road in adj[u]:
            nd = d + length
            if nd < dist[v]:
                dist[v] = nd
                prev[v] = (u, length, dz, road)
                heapq.heappush(heap, (nd, v))
    if dist[goal] == float("inf"):
        return None, None
    edges = []
    cur = goal
    while cur != start:
        item = prev[cur]
        if item is None:
            return None, None
        parent, length, dz, road = item
        edges.append((road, length, dz))
        cur = parent
    edges.reverse()
    return dist[goal], edges


def _branch_summary(att):
    return {
        "code": att["code"],
        "name": att["name"],
        "entry_length": att["entry_length"],
        "gap": att["gap"],
        "branch_length": att["branch_length"],
        "entry_segments": att["entry_segments"],
    }


def find_route(network, start_code, end_code):
    """返回路线结果字典；失败时 ok=False 且带中文 error。"""
    for role, code in (("起点", start_code), ("终点", end_code)):
        if code not in network["entry_codes"]:
            return {"ok": False, "error": f"{role}编号「{code}」无效：图纸 entries 中没有该编号。"}
        if code not in network["attachments"]:
            reason = network["place_errors"].get(code, "无法接入路网")
            return {"ok": False, "error": f"{role}地点「{code}」{reason}，不能自动改接其他道路。"}

    a = network["attachments"][start_code]
    b = network["attachments"][end_code]
    start = {"code": start_code, "name": a["name"]}
    finish = {"code": end_code, "name": b["name"]}
    if start_code == end_code:
        return {
            "ok": True, "same_place": True, "start": start, "finish": finish,
            "start_branch": _branch_summary(a), "finish_branch": _branch_summary(b),
            "sections": [], "main_distance": 0.0, "branch_total": 0.0,
            "total_distance": 0.0, "climb": 0.0, "descent": 0.0, "edges": [],
        }

    main_distance, edges = _shortest_path(
        network["adj"], a["attach_node"], b["attach_node"])
    if edges is None:
        return {
            "ok": False,
            "error": (f"地点「{start_code} {a['name']}」与「{end_code} {b['name']}」"
                      "在图纸路网中不连通（不自动跨越断路）。"),
        }

    sections = []
    for road, length, _dz in edges:
        if sections and sections[-1][0] == road:
            sections[-1] = (road, sections[-1][1] + length)
        else:
            sections.append((road, length))
    climb = sum(dz for _road, _length, dz in edges if dz > 0.0)
    descent = sum(-dz for _road, _length, dz in edges if dz < 0.0)
    branch_total = a["branch_length"] + b["branch_length"]
    return {
        "ok": True, "same_place": False, "start": start, "finish": finish,
        "start_branch": _branch_summary(a), "finish_branch": _branch_summary(b),
        "sections": sections, "main_distance": main_distance,
        "branch_total": branch_total,
        "total_distance": branch_total + main_distance,
        "climb": climb, "descent": descent, "edges": edges,
    }


def _format_branch(role, branch):
    segs = branch["entry_segments"]
    tag = "门前支路" + (f"（{segs} 段）" if segs > 1 else "")
    text = (f"  {role} {branch['code']} {branch['name']}："
            f"{tag} {branch['entry_length']:.2f} 米")
    if branch["gap"] > 0.0:
        text += (f" + 端点接驳 {branch['gap']:.2f} 米（端点偏离中心线）"
                 f" = {branch['branch_length']:.2f} 米")
    return text


def format_route(result):
    """把 find_route 的结果排成中文纯文本。"""
    if not result.get("ok"):
        return "无法计算路线：" + str(result.get("error", "未知错误"))
    a, b = result["start"], result["finish"]
    lines = [f"路线：{a['code']} {a['name']} → {b['code']} {b['name']}"]
    if result.get("same_place"):
        lines.extend([
            "",
            "起点与终点相同，无需移动。",
            "总水平路程：0.00 米",
            "主路累计爬升：0.00 米",
            "主路累计下降：0.00 米",
            "",
            "说明：仅按图纸中心线水平估算；交叉视为平交，不同街之间的标高差不计入主路爬升/下降，实际需另核；不代表游戏内实际通行。",
        ])
        return "\n".join(lines)

    lines.extend([
        "",
        "接户支路（图纸无标高，不计入主路爬升/下降）：",
        _format_branch("起点", result["start_branch"]),
        _format_branch("终点", result["finish_branch"]),
        "",
        "主路（按图纸中心线，水平距离）：",
    ])
    if result["sections"]:
        for i, (road, dist) in enumerate(result["sections"], 1):
            lines.append(f"  {i}. {road}：{dist:.2f} 米")
        lines.append(f"  主路水平合计：{result['main_distance']:.2f} 米")
    else:
        lines.append("  无需经过主路（两处接户支路接入同一中心线接驳点）")
        lines.append("  主路水平合计：0.00 米")
    lines.extend([
        "",
        (f"总水平路程：{result['total_distance']:.2f} 米"
         f"（主路 {result['main_distance']:.2f} 米 + 接户支路 {result['branch_total']:.2f} 米）"),
        f"主路累计爬升：{result['climb']:.2f} 米",
        f"主路累计下降：{result['descent']:.2f} 米",
        "",
        "说明：仅按图纸中心线水平估算；接户支路无标高，未计入爬升/下降；交叉视为平交，不同街之间的标高差不计入主路爬升/下降，实际需另核；不代表游戏内实际通行。",
    ])
    return "\n".join(lines)


def _synth_block(name, road):
    return (name, 0, 0, 0, 0, road, 1, "门")


def _require(condition, message):
    if not condition:
        raise AssertionError(message)


def _close(actual, expected, tol=1e-6):
    return abs(actual - expected) <= tol


def _require_close(actual, expected, message, tol=1e-6):
    if not _close(actual, expected, tol):
        raise AssertionError(f"{message}：期望 {expected:.6f}，实际 {actual:.6f}")


def _require_sections(actual, expected):
    _require(len(actual) == len(expected),
             f"街段数量不符：期望 {expected}，实际 {actual}")
    for (ar, ad), (er, ed) in zip(actual, expected):
        _require(ar == er, f"街名不符：期望 {er}，实际 {ar}")
        _require_close(ad, ed, f"{er} 水平米数")


def _test_mid_segment_and_slopes():
    roads = {
        "横街": [(0, 0, 0), (10, 0, 10)],
        "竖街": [(4, 0, 4), (4, 3, 7), (4, 6, 5)],  # 起点落在横街线段中间
    }
    blocks = {"01": _synth_block("甲院", "横街"), "02": _synth_block("乙院", "竖街")}
    entries = {"01": [(1, 1), (1, 0)], "02": [(5, 6), (4, 6)]}
    net = build_network(roads, blocks, entries)

    out = find_route(net, "01", "02")
    _require(out["ok"], f"中途接入应可达：{out}")
    _require_close(out["main_distance"], 9.0, "去程主路")
    _require_close(out["climb"], 6.0, "去程爬升")
    _require_close(out["descent"], 2.0, "去程下降")
    _require_close(out["total_distance"], 11.0, "去程总路程")
    _require_sections(out["sections"], [("横街", 3.0), ("竖街", 6.0)])

    back = find_route(net, "02", "01")
    _require(back["ok"], "反向应可达")
    _require_close(back["main_distance"], 9.0, "回程主路")
    _require_close(back["climb"], 2.0, "回程爬升")
    _require_close(back["descent"], 6.0, "回程下降")
    _require_close(back["total_distance"], 11.0, "回程总路程")
    _require_sections(back["sections"], [("竖街", 6.0), ("横街", 3.0)])


def _test_same_segment_offset_and_output():
    roads = {"直街": [(0, 0, 0), (10, 0, 5)]}
    blocks = {
        "A1": _synth_block("上铺", "直街"),
        "B2": _synth_block("下铺", "直街"),
        "C3": _synth_block("邻铺", "直街"),
    }
    entries = {
        "A1": [(2, 1), (2, 0)],
        "B2": [(7, -2), (7, -0.5)],  # 末端离中心线 0.5 米
        "C3": [(2, 2), (2, 0)],      # 与 A1 落在同一接驳点
    }
    net = build_network(roads, blocks, entries)

    out = find_route(net, "A1", "B2")
    _require(out["ok"], "同路段两投影应可达")
    _require_close(out["main_distance"], 5.0, "同路段主路")
    _require_close(out["start_branch"]["branch_length"], 1.0, "起点支路")
    _require_close(out["finish_branch"]["entry_length"], 1.5, "终点门前支路")
    _require_close(out["finish_branch"]["gap"], 0.5, "终点接驳距离")
    _require_close(out["finish_branch"]["branch_length"], 2.0, "终点支路合计")
    _require_close(out["climb"], 2.5, "去程爬升")
    _require_close(out["descent"], 0.0, "去程下降")
    _require_close(out["total_distance"], 8.0, "去程总路程")
    _require_sections(out["sections"], [("直街", 5.0)])

    back = find_route(net, "B2", "A1")
    _require_close(back["climb"], 0.0, "回程爬升")
    _require_close(back["descent"], 2.5, "回程下降")
    _require_close(back["total_distance"], 8.0, "回程总路程")
    _require_sections(back["sections"], [("直街", 5.0)])

    same_attach = find_route(net, "A1", "C3")
    _require(same_attach["ok"], "同接驳点应可达")
    _require_close(same_attach["main_distance"], 0.0, "同接驳点主路")
    _require_close(same_attach["total_distance"], 3.0, "同接驳点总路程")
    _require(same_attach["sections"] == [], "同接驳点不应经过主路")
    _require("无需经过主路" in format_route(same_attach), "同接驳点输出说明缺失")

    same_place = find_route(net, "A1", "A1")
    _require(same_place["ok"] and same_place["same_place"], "同编号应返回零路程")
    _require_close(same_place["total_distance"], 0.0, "同编号总路程")
    _require("起点与终点相同" in format_route(same_place), "同编号输出说明缺失")

    text = format_route(out)
    for needle in (
        "路线：A1 上铺 → B2 下铺",
        "接户支路（图纸无标高，不计入主路爬升/下降）",
        "端点接驳 0.50 米（端点偏离中心线）",
        "直街：5.00 米",
        "总水平路程：8.00 米",
        "主路累计爬升：2.50 米",
        "主路累计下降：0.00 米",
        "不代表游戏内实际通行",
    ):
        _require(needle in text, f"输出缺少「{needle}」")
    back_text = format_route(back)
    _require("主路累计爬升：0.00 米" in back_text, "反向输出爬升不符")
    _require("主路累计下降：2.50 米" in back_text, "反向输出下降不符")


def _test_multi_segment_branch():
    roads = {"主街": [(0, 0, 0), (10, 0, 0)]}
    blocks = {"甲": _synth_block("甲宅", "主街"), "乙": _synth_block("乙宅", "主街")}
    entries = {
        "甲": [(1, 5), (1, 3), (4, 3), (4, 0)],  # 三段折线，长 8 米
        "乙": [(8, 2), (8, 0)],
    }
    net = build_network(roads, blocks, entries)
    out = find_route(net, "甲", "乙")
    _require(out["ok"], "多段支路应可达")
    _require(out["start_branch"]["entry_segments"] == 3, "多段支路折线段数")
    _require_close(out["start_branch"]["entry_length"], 8.0, "多段支路应按折线累加")
    _require_close(out["main_distance"], 4.0, "多段支路主路")
    _require_close(out["total_distance"], 14.0, "多段支路总路程")
    _require_close(out["climb"], 0.0, "多段支路爬升")
    _require_close(out["descent"], 0.0, "多段支路下降")
    _require("门前支路（3 段） 8.00 米" in format_route(out), "多段支路输出不符")


def _test_loop_and_closure():
    roads = {
        "环街": [(0, 0, 0), (3, 0, 1), (3, 6, 3), (0, 6, 2), (0, 0, 0)],
    }
    blocks = {"A": _synth_block("环口", "环街"), "B": _synth_block("环腰", "环街")}
    entries = {"A": [(1, 2), (0, 2)], "B": [(4, 2), (3, 2)]}
    net = build_network(roads, blocks, entries)

    out = find_route(net, "A", "B")
    _require(out["ok"], "环路应可达")
    _require_close(out["main_distance"], 7.0, "环路应走闭合点短路")
    _require_close(out["climb"], 1.0 + 2.0 / 3.0, "环路去程爬升")
    _require_close(out["descent"], 2.0 / 3.0, "环路去程下降")
    _require_close(out["total_distance"], 9.0, "环路总路程")
    _require_sections(out["sections"], [("环街", 7.0)])

    back = find_route(net, "B", "A")
    _require(back["ok"], "环路反向应可达")
    _require_close(back["main_distance"], 7.0, "环路反向主路")
    _require_close(back["climb"], 2.0 / 3.0, "环路回程爬升")
    _require_close(back["descent"], 1.0 + 2.0 / 3.0, "环路回程下降")
    _require_close(back["total_distance"], 9.0, "环路反向总路程")


def _test_crossing_without_vertices():
    roads = {
        "横街": [(0, 0, 0), (10, 0, 10)],      # 无中间顶点，交点处 z=4
        "竖街": [(4, -5, 0), (4, 5, 10)],      # 无中间顶点，交点处 z=5
    }
    blocks = {"甲": _synth_block("横铺", "横街"), "乙": _synth_block("竖铺", "竖街")}
    entries = {"甲": [(1, 1), (1, 0)], "乙": [(5, 3), (4, 3)]}
    net = build_network(roads, blocks, entries)

    out = find_route(net, "甲", "乙")
    _require(out["ok"], "两线段中间十字相交应可换路")
    _require_close(out["main_distance"], 6.0, "十字相交主路")
    _require_close(out["climb"], 6.0, "跨街交点高差不计入爬升")
    _require_close(out["descent"], 0.0, "十字相交去程下降")
    _require_close(out["total_distance"], 8.0, "十字相交总路程")
    _require_sections(out["sections"], [("横街", 3.0), ("竖街", 3.0)])

    back = find_route(net, "乙", "甲")
    _require(back["ok"], "十字相交反向应可达")
    _require_close(back["climb"], 0.0, "十字相交回程爬升")
    _require_close(back["descent"], 6.0, "跨街交点高差不计入下降")
    _require_close(back["total_distance"], 8.0, "十字相交回程总路程")
    _require_sections(back["sections"], [("竖街", 3.0), ("横街", 3.0)])

    text = format_route(out)
    _require("交叉视为平交" in text and "实际需另核" in text, "平交与高差说明缺失")


def _test_disconnected_and_invalid():
    roads = {
        "东街": [(0, 0, 0), (5, 0, 0)],
        "西街": [(6, 0, 0), (10, 0, 0)],  # 与东街相差 1 米，不得自动接通
    }
    blocks = {
        "01": _synth_block("东铺", "东街"),
        "02": _synth_block("西铺", "西街"),
        "03": _synth_block("错路铺", "不存在路"),
        "04": _synth_block("无支路铺", "东街"),
    }
    entries = {
        "01": [(1, 1), (1, 0)],
        "02": [(8, 1), (8, 0)],
        "03": [(4, 1), (4, 0)],  # 即使靠近东街，也只能接指定道路
    }
    net = build_network(roads, blocks, entries)

    out = find_route(net, "01", "02")
    _require(not out["ok"], "断路不应连通")
    _require("不连通" in format_route(out), "断路输出缺少不连通说明")

    bad_road = find_route(net, "01", "03")
    _require(not bad_road["ok"], "指定道路不存在时不应改接近邻路")
    _require("不存在路" in format_route(bad_road), "错误道路说明缺失")

    missing_entry = find_route(net, "01", "04")
    _require(not missing_entry["ok"], "没有 entries 的编号应报错")
    _require("无效" in format_route(missing_entry), "无 entries 编号应提示无效")

    fuzzy = find_route(net, "1", "02")
    _require(not fuzzy["ok"], "编号应精确匹配，不得把 1 当作 01")
    _require(find_route(net, "01", "99")["ok"] is False, "未知编号应报错")


def self_test():
    """仅用标准库合成数据自测，不加载镇图或 Shapely。"""
    tests = [
        ("路段中途接入与双向坡度", _test_mid_segment_and_slopes),
        ("同路段投影、端点接驳、输出与双向", _test_same_segment_offset_and_output),
        ("多段门前支路", _test_multi_segment_branch),
        ("环路闭合与同街连续段", _test_loop_and_closure),
        ("无中间顶点的十字相交与跨街高差", _test_crossing_without_vertices),
        ("断路、错误道路与无效编号", _test_disconnected_and_invalid),
    ]
    failed = 0
    for name, test in tests:
        try:
            test()
        except Exception as exc:  # 把断言失败汇总为一项失败
            failed += 1
            print(f"[失败] {name}：{exc}")
        else:
            print(f"[通过] {name}")
    total = len(tests)
    if failed:
        print(f"自测结果：{total - failed}/{total} 通过，{failed} 项失败。")
    else:
        print(f"自测结果：{total}/{total} 全部通过（仅用标准库合成数据，不依赖镇图/Shapely）。")
    return 1 if failed else 0


def load_plan_data():
    """真正查询图纸时才懒加载同目录镇图（由镇图使用已有 Shapely）。"""
    import importlib
    from pathlib import Path

    here = str(Path(__file__).resolve().parent)
    if here not in sys.path:
        sys.path.insert(0, here)
    module = importlib.import_module("镇图")
    return module.roads, module.blocks, module.entries


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    if args == ["--self-test"]:
        return self_test()
    if args in (["-h"], ["--help"]):
        print("用法：py -3 -B 路程.py <起点编号> <终点编号>")
        print("      py -3 -B 路程.py --self-test")
        return 0
    if len(args) != 2:
        print("用法：py -3 -B 路程.py <起点编号> <终点编号>", file=sys.stderr)
        print("      py -3 -B 路程.py --self-test", file=sys.stderr)
        return 2

    try:
        roads, blocks, entries = load_plan_data()
    except ModuleNotFoundError as exc:
        if exc.name != "shapely":
            raise
        print("请使用安装了 Shapely 2 的制图环境读取镇图。独立自测可用 --self-test。", file=sys.stderr)
        return 2
    network = build_network(roads, blocks, entries)
    result = find_route(network, args[0], args[1])
    print(format_route(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
