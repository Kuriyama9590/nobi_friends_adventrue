"""外景、后院与电玩城装配映射。

仅使用 worker26 快照和原建模代码中的可复核坐标/来源；未确认的混合网格留空。
"""
import math
from collections import defaultdict

_SNAPSHOT = "a57d4f3dc97a0558a44ce54296722ab227e95598fca5c92178a05a2e8a6185f3"
_KEYS = {"facade", "garden", "arcade_floor", "arcade_music", "arcade_shell"}


def _near(a, b, eps=0.02):
    return abs(a - b) <= eps


def _dims(v):
    return tuple(math.sqrt(v[c] * v[c] + v[4 + c] * v[4 + c] + v[8 + c] * v[8 + c])
                 for c in range(3))


def _rgb(v):
    return tuple(round(v[12 + i] * 255) for i in range(3))


def plan(layout, key):
    """返回已确认的 uid -> (区域名, 可独立移动物件名)。"""
    if key not in _KEYS or key not in layout.buckets or layout.digest != _SNAPSHOT:
        return {}
    available = set(layout.records(key))
    out = {}

    def put(uid, area, name):
        assert len(area) <= 14 and len(name) <= 14
        if uid in available:
            out.setdefault(uid, (area, name))

    def row(uid):
        return layout.rows[layout.at[uid]]

    def source(uid):
        return layout.tags(uid)[0]

    if key == "garden":
        _garden(layout, available, out, put, row, source)
    elif key == "facade":
        _facade(layout, available, out, put, row, source)
    elif key == "arcade_floor":
        _arcade_floor(layout, available, out, put, row, source)
    elif key == "arcade_music":
        _arcade_music(layout, available, out, put, row, source)
    else:
        _arcade_shell(layout, available, out, put, row, source)
    return out


# ---------------------------------------------------------------------------
# 后院：来源事件明确的木凳、软装、灯串、草果与雪堆
# ---------------------------------------------------------------------------

def _clusters(points, limit):
    left = set(range(len(points)))
    groups = []
    while left:
        seed = left.pop()
        todo = [seed]
        cur = [seed]
        while todo:
            i = todo.pop()
            ax, az = points[i]
            take = [j for j in left if (points[j][0] - ax) ** 2 + (points[j][1] - az) ** 2 <= limit * limit]
            for j in take:
                left.remove(j)
                todo.append(j)
                cur.append(j)
        groups.append(cur)
    return groups


def _garden(layout, available, out, put, row, source):
    drift = []
    grass = []
    for uid in available:
        if uid in out:
            continue
        src = source(uid)
        if not src:
            continue
        helper = src.split("/")[1]
        v = layout.record(uid)
        x, y, z = v[3], v[7], v[11]
        if helper in ("_bench", "_backrest"):
            put(uid, "后院", "木长凳")
        elif helper == "_knit_cushion":
            put(uid, "后院", "针织坐垫")
        elif helper == "_scarf_and_mittens":
            if z < -8.05 and y > 0.80:
                put(uid, "后院", "晾挂手套")
            else:
                put(uid, "后院", "针织围巾")
        elif helper == "_bench_lamps_and_garland":
            put(uid, "后院", "长凳灯串架")
        elif helper == "_iron_bucket":
            put(uid, "后院", "铁提桶")
        elif helper == "_snow_drift":
            drift.append((uid, x, z))
        elif helper == "_grass_berries":
            grass.append((uid, x, z))
        # yard_stage/snowbank 是雪人活动的雪球底床，暂不并入可移动陈设。
    for n, ids in enumerate(sorted(_clusters([(x, z) for _, x, z in drift], 0.18),
                                    key=lambda g: (min(g), sum(g) / len(g))), 1):
        for k in ids:
            put(drift[k][0], "后院", "雪堆%d" % n)
    for n, ids in enumerate(sorted(_clusters([(x, z) for _, x, z in grass], 0.24),
                                    key=lambda g: sum(g) / len(g)), 1):
        for k in ids:
            put(grass[k][0], "后院", "草果丛%d" % n)


# ---------------------------------------------------------------------------
# 主宅外景：雪建筑构件、窗组/花箱、门廊、屋檐、围墙与庭院景观
# ---------------------------------------------------------------------------

def _window_kind(x, y, z):
    if z > 13.4 and y < 3.6:
        if x < 6.2:
            return "左前窗"
        if x < 12.2:
            return "右前窗"
        if x > 16.0:
            return "东前窗"
    if x < 0.7 and y < 3.2:
        return "下层西窗"
    if x > 19.2 and y < 3.2:
        return "下层东窗"
    if x < 2.8 and y >= 4.7:
        return "上层西窗"
    if x > 19.2 and y >= 4.7:
        return "上层东窗"
    if z > 10.0 and y >= 4.7:
        return "上层南窗"
    if z < 1.8 and y >= 4.7:
        return "上层北窗"
    return None


def _facade(layout, available, out, put, row, source):
    # 1. 原 snow_architecture 标签先按明确空间归属。
    for uid in available:
        src = source(uid)
        if not src:
            continue
        helper = src.split("/")[1]
        v = layout.record(uid)
        x, y, z = v[3], v[7], v[11]
        if helper == "_brick_flue":
            put(uid, "主宅外墙", "砖烟囱")
        elif helper == "_mail":
            put(uid, "前庭", "墙挂信箱")
        elif helper == "_stone":
            put(uid, "前庭", "石阶一" if x < 12 else "石阶二")
        elif helper == "_pipe":
            if x < 5:
                put(uid, "主宅外墙", "西侧雨樋")
            elif y > 3.4:
                put(uid, "主宅外墙", "东侧高雨樋")
            else:
                put(uid, "主宅外墙", "东侧低雨樋")
        elif helper == "_shutters":
            put(uid, "主宅外墙", "左前窗" if x < 6.2 else "右前窗")
        elif helper == "corbel":
            if x < 5.8:
                put(uid, "主宅外墙", "左前窗")
            elif x < 11.8:
                put(uid, "主宅外墙", "右前窗")
            else:
                put(uid, "主宅外墙", "正门")
        elif helper == "_house":
            if x < 6.1:
                put(uid, "主宅外墙", "左前窗")
            elif x < 12.1:
                put(uid, "主宅外墙", "右前窗")
            elif 12.25 <= x <= 15.75 and 0.0 <= y <= 3.55 and 13.8 <= z <= 15.0:
                put(uid, "主宅外墙", "正门")
        elif helper == "_gable":
            put(uid, "主宅外墙", "主屋屋顶")
        elif helper == "eave":
            if z > 15.05 and y < 6.0:
                put(uid, "主宅外墙", "正门雨棚")
            elif y > 6.45:
                put(uid, "主宅外墙", "山墙屋檐")
            else:
                put(uid, "主宅外墙", "前檐")

    # 2. 寻找原 pane() 产生的发光窗芯，再吸收同组窗框/窗台/百叶。
    panes = []
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        if r["phase"] == "native":
            continue
        v = layout.record(uid)
        d = _dims(v)
        rgb = _rgb(v)
        if (r["shape"] in (1, 3) and d[1] > 1.15 and max(d[0], d[2]) > 1.15
                and rgb[0] > 225 and rgb[1] > 145 and rgb[2] < 235
                and v[7] > 0.8):
            kind = _window_kind(v[3], v[7], v[11])
            if kind:
                panes.append((uid, v[3], v[7], v[11], d, kind))

    pane_by_kind = defaultdict(list)
    for p in panes:
        pane_by_kind[p[5]].append(p)
    for kind, ps in pane_by_kind.items():
        ps.sort(key=lambda p: (p[3], p[1]))
        for n, (uid, px, py, pz, pd, _) in enumerate(ps, 1):
            name = kind if kind in ("左前窗", "右前窗", "东前窗") else "%s%d" % (kind, n)
            put(uid, "主宅外墙", name)
            width = max(pd[0], pd[2])
            rx = width * 0.5 + 0.62
            rz = min(pd[0], pd[2]) * 0.5 + 0.55
            for other in available:
                if other in out or source(other):
                    continue
                rr = row(other)
                if rr["phase"] == "native":
                    continue
                ov = layout.record(other)
                od = _dims(ov)
                if max(od) > 5.2 or ov[1] > 11.0:
                    continue
                if abs(ov[3] - px) <= rx and abs(ov[11] - pz) <= rz and abs(ov[7] - py) <= 1.25:
                    # 前窗花箱单独成件，避免并入窗框。
                    if pz > 13.4 and ov[7] < 1.85 and ov[11] > 14.2 and rr["shape"] in (3, 47, 48, 53, 54, 56):
                        continue
                    put(other, "主宅外墙", name)

    # 3. 前窗花箱（原 floweringBox 的花、叶、灯珠和木槽）按左右窗分开。
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        v = layout.record(uid)
        if (r["shape"] in (1, 3, 47, 48, 53, 56) and 0.95 < v[7] < 1.90
                and 14.25 < v[11] < 14.95
                and (1.15 < v[3] < 5.05 or 7.10 < v[3] < 11.00)):
            put(uid, "主宅外墙", "左窗花箱" if v[3] < 6.2 else "右窗花箱")

    # 4. 正门、门花环与两侧壁灯。正门雨棚仍保持独立。
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        if r["phase"] == "native":
            continue
        v = layout.record(uid)
        x, y, z = v[3], v[7], v[11]
        d = _dims(v)
        if not (12.25 <= x <= 15.75 and 0.0 <= y <= 3.55 and 13.80 <= z <= 15.0):
            continue
        if abs(x - 12.51) < 0.32 or abs(x - 15.49) < 0.32:
            if 1.80 <= y <= 2.45 and z < 14.55:
                put(uid, "主宅外墙", "门灯左" if x < 14 else "门灯右")
                continue
        if (d[0] > 2.5 and d[2] > 1.2 and y > 2.8) or (y > 3.0 and z > 14.45):
            put(uid, "主宅外墙", "正门雨棚")
        elif r["path"].endswith("/Batch13") and y > 1.50:
            put(uid, "主宅外墙", "门花环")
        else:
            put(uid, "主宅外墙", "正门")

    # 5. 大件地面/雪面/草坪/石块/步道与主屋围护。
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        if r["phase"] == "native":
            continue
        v = layout.record(uid)
        d = _dims(v)
        x, y, z = v[3], v[7], v[11]
        rgb = _rgb(v)
        path = r["path"]
        # 一户建旧屋顶与屋基。
        if path.startswith("District/House/"):
            if y > 7.0 and (d[0] > 15 or d[2] > 10 or r["shape"] in (17, 18, 19, 44)):
                put(uid, "主宅外墙", "主屋屋顶")
                continue
            if _near(x, 10, 0.3) and _near(y, 0.24, 0.3) and d[0] > 18 and d[2] > 12:
                put(uid, "主宅外墙", "主屋基座")
                continue
        # 地块底板、前后雪面、侧步道、沥青路、后院草坪。
        if d[0] > 23 and d[2] > 28 and y < 0.1:
            put(uid, "主宅外景", "地块底板")
        elif d[0] > 23 and 6.0 < d[2] < 8.0 and z > 16:
            put(uid, "前庭", "前庭雪面")
        elif d[0] > 23 and 7.5 < d[2] < 10.0 and z < -3:
            put(uid, "后院", "后院雪面")
        elif d[0] > 110 and d[2] < 0.5:
            put(uid, "主宅外景", "门外道路")
        elif 1.5 < d[0] < 2.0 and d[2] > 25:
            put(uid, "主宅外景", "西侧步道" if x < 0 else "东侧步道")
        elif 9.0 < d[0] < 10.5 and 4.0 < d[2] < 5.2 and _near(z, -6.3, 0.3):
            put(uid, "后院", "后院草坪")
        elif (abs(x - 14.0) < 0.3 and 14.1 < z < 21.1 and d[0] > 1.7 and d[2] < 0.75
              and y < 0.15):
            put(uid, "前庭", "前院石板路")
        elif 3.0 < x < 4.9 and -8.55 < z < -3.0 and d[0] > 1.2 and d[2] < 0.8 and y < 0.15:
            put(uid, "后院", "入院石板路")
        elif 3.8 < x < 8.4 and _near(z, -3.31, 0.35) and d[0] > 3.8 and d[2] < 0.75 and y < 0.15:
            put(uid, "后院", "后门平台")
        # 主屋四面大墙板（只收原 walls() 的整块抹灰围护）。
        elif rgb == (245, 218, 177) and max(d) > 2.0 and y > 0.8:
            if x < 2.6 and z < 12.0:
                put(uid, "主宅外墙", "西外墙")
            elif x > 19.4:
                put(uid, "主宅外墙", "东外墙")
            elif z < 1.7:
                put(uid, "主宅外墙", "后外墙")
            elif z > 13.0 or (z > 10.0 and y > 4.5):
                put(uid, "主宅外墙", "楼上前墙" if y > 4.5 else "前外墙")
        # 主屋大屋顶/山墙/积雪（旧屋构件与雪建筑覆盖层分开收拢）。
        elif y > 6.9 and ((d[0] > 16 and d[1] < 0.8) or r["shape"] in (17, 18, 19, 44)
                          or (d[0] > 1.0 and d[1] > 0.3 and d[2] > 5.0 and rgb in
                              ((48, 55, 82), (202, 219, 241), (245, 218, 177)))):
            put(uid, "主宅外墙", "主屋屋顶")

    # 6. 围墙、门柱、花坛、石灯、雪人、盆景树、信箱、自行车。
    bed_l = (-0.86, 4.06, 14.95, 20.45)
    bed_r = (15.90, 20.96, 15.15, 20.45)
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        if r["phase"] == "native":
            continue
        v = layout.record(uid)
        x, y, z = v[3], v[7], v[11]
        d = _dims(v)
        # 南院门柱与柱灯。
        if 20.72 < z < 21.28 and (abs(x - 12.70) < 0.27 or abs(x - 15.30) < 0.27) and y < 1.55:
            put(uid, "前庭", "院门柱左" if x < 14 else "院门柱右")
            continue
        # 四边低木格栅墙。
        if y < 0.90:
            if 20.78 < z < 21.22 and -3.12 <= x <= 23.12:
                if x < 12.43:
                    put(uid, "前庭", "南围墙西段")
                elif x > 15.57:
                    put(uid, "前庭", "南围墙东段")
                continue
            if abs(x + 3.0) < 0.22 and -9.2 <= z <= 21.2:
                put(uid, "主宅外景", "西侧围墙")
                continue
            if abs(x - 23.0) < 0.22 and -9.2 <= z <= 21.2:
                put(uid, "主宅外景", "东侧围墙")
                continue
            if abs(z + 9.0) < 0.24 and -3.2 <= x <= 23.2:
                put(uid, "后院", "北侧围墙")
                continue
        # 四盏矮石灯（buildGates）。
        for n, (lx, lz) in enumerate(((12.55, 17.20), (15.45, 17.20),
                                      (12.46, 19.05), (15.54, 19.05)), 1):
            if (lx - x) ** 2 + (lz - z) ** 2 < 0.30 ** 2 and y < 0.70:
                put(uid, "前庭", "矮石灯%d" % n)
                break
        if uid in out:
            continue
        # 前庭两座雪人：按原落点和雪球尺度取景，避开邻近花境。
        r1 = (5.197 - x) ** 2 + (17.32 - z) ** 2
        r2 = (6.426 - x) ** 2 + (17.39 - z) ** 2
        if r1 < 1.05 ** 2 and r1 <= r2 and y < 2.35:
            put(uid, "前庭", "大雪人")
            continue
        if r2 < 0.78 ** 2 and y < 1.65:
            put(uid, "前庭", "小雪人")
            continue
        # 院门右侧木柱信箱与停放的自行车。
        if (x - 16.38) ** 2 + (z - 20.06) ** 2 < 0.43 ** 2 and 0.3 < y < 1.95:
            put(uid, "前庭", "庭院信箱")
            continue
        if 19.55 <= x <= 20.55 and 17.45 <= z <= 19.15 and 0.10 < y < 1.25:
            put(uid, "前庭", "自行车")
            continue
        # 前庭左右花坛（木框、土面、雪松盆景、灌木和花）。
        if bed_l[0] <= x <= bed_l[1] and bed_l[2] <= z <= bed_l[3] and y < 3.25:
            put(uid, "前庭", "左花坛")
            continue
        if bed_r[0] <= x <= bed_r[1] and bed_r[2] <= z <= bed_r[3] and y < 3.30:
            put(uid, "前庭", "右花坛")
            continue
        # 门前横向花境与后院石灯、墙边灌木、西侧雪松。
        if 4.0 <= x <= 11.8 and 19.15 <= z <= 20.45 and 0.15 < y < 1.35:
            put(uid, "前庭", "窗下花境")
            continue
        if (x + 0.55) ** 2 + (z + 5.15) ** 2 < 0.48 ** 2 and y < 1.75:
            put(uid, "后院", "石灯笼")
            continue
        if (x - 1.12) ** 2 + (z + 2.12) ** 2 < 2.15 ** 2 and y > 0.12:
            put(uid, "后院", "西侧雪松")
            continue
        if (x - 0.55) ** 2 + (z + 8.35) ** 2 < 0.72 ** 2 and y < 0.95:
            put(uid, "后院", "墙角灌木左")
            continue
        if (x - 15.15) ** 2 + (z + 8.35) ** 2 < 0.72 ** 2 and y < 0.95:
            put(uid, "后院", "墙角灌木右")


# ---------------------------------------------------------------------------
# 电玩城一楼
# ---------------------------------------------------------------------------

def _arcade_floor(layout, available, out, put, row, source):
    anchors = []
    for i in range(13):
        if i < 5:
            x, z = 1.42 - 64.0, 6.91 + i * 1.922 - 73.0
        elif i < 10:
            x, z = 6.26 - 64.0, 6.91 + (i % 5) * 1.922 - 73.0
        else:
            x, z = 19.71 + (i - 10) * 1.795 - 64.0, 20.1 - 73.0
        anchors.append((x, z))
    # 带来源子路径的抓取机构、奖品与吊片。
    for uid in available:
        parts = row(uid)["path"].split("/")
        if len(parts) >= 4 and parts[1] == "Hall":
            tag = parts[2]
            for prefix in ("Slide", "Grab", "Prize"):
                if tag.startswith(prefix) and tag[len(prefix):].isdigit():
                    n = int(tag[len(prefix):])
                    if 0 <= n < 13:
                        put(uid, "游戏厅", "抓娃娃机%d" % (n + 1))
    # 名机可动件。
    for uid in available:
        if uid in out:
            continue
        parts = row(uid)["path"].split("/")
        if len(parts) >= 3 and parts[1] == "Hall":
            if parts[2] == "Puck":
                put(uid, "游戏厅", "气垫球")
            elif parts[2] == "LeftPad":
                put(uid, "游戏厅", "气垫球左柄")
            elif parts[2] == "RightPad":
                put(uid, "游戏厅", "气垫球右柄")
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        if r["phase"] == "native":
            continue
        v = layout.record(uid)
        d = _dims(v)
        x, y, z = v[3], v[7], v[11]
        rgb = _rgb(v)
        # 13 台抓取机机身。
        assigned = None
        for i, (ax, az) in enumerate(anchors):
            if i < 5 or 5 <= i < 10:
                if abs(x - ax) < 0.83 and abs(z - az) < 0.80 and 0.08 < y < 2.72:
                    assigned = i
                    break
            elif abs(x - ax) < 0.88 and abs(z - az) < 0.75 and 0.08 < y < 2.72:
                assigned = i
                break
        if assigned is not None:
            put(uid, "游戏厅", "抓娃娃机%d" % (assigned + 1))
            continue
        # 两台气垫球桌（含球门、围栏、桌面、看台）。
        if 0.15 < y < 1.35 and 7.0 - 0.5 < z < 70.0:
            if abs(z + 69.21) < 1.32:
                if abs(x + 52.0) < 2.18:
                    put(uid, "游戏厅", "气垫球桌1")
                    continue
                if abs(x + 46.0) < 2.18:
                    put(uid, "游戏厅", "气垫球桌2")
                    continue
        # 两台大型合影机。
        for n, cx in enumerate((-61.809, -58.497), 1):
            if abs(x - cx) < 1.65 and abs(z + 53.148) < 1.65 and 0.20 < y < 3.72:
                put(uid, "游戏厅", "合影机%d" % n)
                assigned = n
                break
        if assigned is not None:
            continue
        # 中央爪印地毯（同心圆底毯、肉垫与铜钉）。
        if y < 0.28 and (x + 49.0) ** 2 + (z + 60.14) ** 2 < 5.15 ** 2:
            put(uid, "游戏厅", "爪印地毯")
            continue
        # 一楼主地板。
        if d[0] > 20 and d[2] > 18 and y < 0.25:
            put(uid, "游戏厅", "一楼地板")
            continue
        # 后墙 16 格与两侧墙板。
        if z < -72.45 and y < 5.4 and -63.7 <= x <= -34.3:
            bay = max(0, min(15, int((x + 63.36 + 0.955) / 1.91)))
            put(uid, "游戏厅", "后墙板%d" % (bay + 1))
            continue
        if x < -63.55 and y < 5.2:
            bay = max(0, min(8, int((z + 71.57 + 1.195) / 2.39)))
            put(uid, "游戏厅", "西墙板%d" % (bay + 1))
            continue
        if x > -34.45 and y < 5.2:
            bay = max(0, min(8, int((z + 71.57 + 1.195) / 2.39)))
            put(uid, "游戏厅", "东墙板%d" % (bay + 1))
            continue
        # 室内折返楼梯。
        if -38.55 < x < -34.55 and -67.4 < z < -58.5 and 0.1 < y < 5.25:
            put(uid, "游戏厅", "室内楼梯")
            continue
        # 兑奖柜台：主体结构按台面、左右奖架和圆窗区分；小奖品不硬并。
        if -63.20 < x < -55.65 and -72.2 < z < -68.0 and 0.10 < y < 4.4:
            if y > 1.35 and z < -70.10:
                if x < -60.04:
                    put(uid, "游戏厅", "兑奖柜架左")
                else:
                    put(uid, "游戏厅", "兑奖柜架右")
                continue
            if z > -69.98 and y < 1.45:
                if d[0] > 1.0 or d[2] > 0.55 or y < 0.4:
                    put(uid, "游戏厅", "兑奖柜台")
                continue
            if abs(x + 60.04) < 1.05 and z < -71.75 and 2.4 < y < 3.75:
                put(uid, "游戏厅", "兑奖圆窗")


# ---------------------------------------------------------------------------
# 电玩城二楼
# ---------------------------------------------------------------------------

def _arcade_music(layout, available, out, put, row, source):
    booth_x = (-62.342, -60.433, -58.524)
    bench_a, bench_b = (-59.42, -53.0), (-46.60, -51.747)
    stool = (-61.85, -64.85)
    item_anchors = {
        "_pillow": ((-60.39, -52.79), (-59.87, -52.79), (-50.95, -51.52),
                    (-50.45, -51.52), (-41.50, -51.52)),
        "_folded_sweater": ((-62.306, -53.16), (-43.04, -51.94)),
        "_folded_scarf": ((-60.12, -53.19), (-50.70, -52.01), (-61.87, -64.87)),
        "_handbag": ((-56.69, -53.12), (-41.74, -51.95)),
        "_program_stack": ((-56.22, -53.22), (-41.24, -51.90)),
    }
    item_names = {
        "_pillow": "靠枕", "_folded_sweater": "叠毛衣", "_folded_scarf": "叠围巾",
        "_handbag": "手提包", "_program_stack": "节目单",
    }
    west_zs = (-72.40, -69.90, -67.40, -64.90, -62.40, -59.90, -58.30)
    stage_x = (-51.48, -46.52)

    # 先处理带来源的细件。
    for uid in available:
        src = source(uid)
        if not src:
            continue
        helper = src.split("/")[1]
        v = layout.record(uid)
        x, y, z = v[3], v[7], v[11]
        if helper in ("_disc", "_front", "_fbox", "_top", "_tbox", "_note_lamp"):
            n = min(range(3), key=lambda i: abs(x - booth_x[i]))
            if abs(x - booth_x[n]) < 1.12:
                put(uid, "唱片角", "试听机%d" % (n + 1))
        elif helper == "_selector":
            n = min(range(3), key=lambda i: abs(x - booth_x[i]))
            if abs(x - booth_x[n]) < 0.90 and y < 5.35:
                put(uid, "唱片角", "试听机%d" % (n + 1))
        elif helper == "_side_cheek":
            put(uid, "唱片角", "试听机1" if x < -60 else "试听机3")
        elif helper == "_headphone_board":
            put(uid, "唱片角", "耳机挂板")
        elif helper == "_headphone":
            n = min(range(3), key=lambda i: abs(z - (-60.5 + i * 0.5)))
            put(uid, "唱片角", "试听耳机%d" % (n + 1))
        elif helper == "_percussion_rack":
            put(uid, "唱片角", "鼓槌收纳柜")
        elif helper == "_metronome":
            put(uid, "唱片角", "节拍器")
        elif helper == "_vinyl_ledge":
            put(uid, "唱片角", "黑胶层板")
        elif helper == "_stool":
            put(uid, "练习区", "练习鼓凳")
        elif helper == "_bass_on_stand":
            put(uid, "舞台区", "电贝斯")
        elif helper == "_cymbal_stand":
            put(uid, "舞台区", "吊镲架")
        elif helper == "_snare_on_stand":
            put(uid, "舞台区", "军鼓架")
        elif helper == "_mic_stand":
            put(uid, "舞台区", "话筒架")
        elif helper == "_tripod":
            refs = ((-52.88, -66.45, "电贝斯"), (-52.87, -67.95, "吊镲架"),
                    (-45.14, -67.95, "军鼓架"))
            name = min(refs, key=lambda q: (x - q[0]) ** 2 + (z - q[1]) ** 2)[2]
            put(uid, "舞台区", name)
        elif helper == "_stick":
            if x < -62.9 and z < -69.4:
                put(uid, "唱片角", "备用鼓槌")
            elif -62.2 < x < -61.45 and -65.2 < z < -64.45:
                put(uid, "练习区", "鼓凳鼓槌")
            elif x > -46.0 and -68.4 < z < -67.45:
                put(uid, "舞台区", "军鼓槌")
        elif helper == "_bench_front_trim":
            put(uid, "休息区", "西侧长椅" if x < -53.0 else "南侧长椅")
        elif helper in item_anchors:
            anchors = item_anchors[helper]
            n = min(range(len(anchors)), key=lambda i: (x - anchors[i][0]) ** 2 + (z - anchors[i][1]) ** 2)
            ax, az = anchors[n]
            if (x - ax) ** 2 + (z - az) ** 2 < 0.66 ** 2:
                area = "练习区" if helper == "_folded_scarf" and n == 2 else "休息区"
                put(uid, area, "%s%d" % (item_names[helper], n + 1))
        elif helper == "_wall_lights":
            n = min(range(7), key=lambda i: abs(z - west_zs[i]))
            put(uid, "二楼墙饰", "西墙壁灯%d" % (n + 1))
        elif helper == "_swag":
            if x < -63.35:
                mids = [(west_zs[i] + west_zs[i + 1]) * 0.5 for i in range(6)]
                n = min(range(6), key=lambda i: abs(z - mids[i]))
                put(uid, "二楼墙饰", "西墙灯串%d" % (n + 1))
            elif y > 7.25 and -68.0 < z < -67.0:
                n = 1 if abs(x - stage_x[0]) < abs(x - stage_x[1]) else 2
                put(uid, "舞台区", "鼓台灯串%d" % n)
        elif helper == "_stage":
            n = 1 if abs(x - stage_x[0]) < abs(x - stage_x[1]) else 2
            put(uid, "舞台区", "鼓台结构%d" % n)
        elif helper == "_star":
            if x < -63.35 and y > 2.0 and 7.0 < y < 7.45 and -61.2 < z < -58.8:
                put(uid, "唱片角", "耳机挂板")
            elif x < -62.9 and y < 6.15 and z < -69.0:
                put(uid, "唱片角", "鼓槌收纳柜")
            elif x < -63.3 and 6.2 < y < 6.9 and -70.6 < z < -69.2:
                put(uid, "唱片角", "黑胶层板")
            elif y > 7.3 and -68.1 < z < -67.0:
                n = 1 if abs(x - stage_x[0]) < abs(x - stage_x[1]) else 2
                put(uid, "舞台区", "鼓台星饰%d" % n)

    # 无标签的楼板、唱片地毯、长椅、音箱、练习鼓与两组舞台鼓。
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        if r["phase"] == "native":
            continue
        v = layout.record(uid)
        d = _dims(v)
        x, y, z = v[3], v[7], v[11]
        rgb = _rgb(v)
        # 长椅原木/蓝绿条块（music07 两组长椅）。
        if (rgb in ((50, 83, 93), (64, 101, 121), (88, 151, 151))
                and 5.25 < y < 6.25):
            if -63.0 < x < -55.5 and -53.9 < z < -51.6:
                put(uid, "休息区", "西侧长椅")
                continue
            if -51.5 < x < -41.0 and -52.6 < z < -50.4:
                put(uid, "休息区", "南侧长椅")
                continue
        # 唱片地毯（同心圆与铜钉）。
        if 5.02 < y < 5.32 and (x + 49.0) ** 2 + (z + 60.14) ** 2 < 5.12 ** 2:
            put(uid, "唱片廊", "唱片地毯")
            continue
        # 二楼地板。
        if d[0] > 20 and d[2] > 18 and 4.65 < y < 5.2:
            put(uid, "唱片廊", "二楼地板")
            continue
        # 两座立式音箱。
        if abs(z + 71.49) < 1.25 and 6.3 < y < 9.5:
            if abs(x + 54.05) < 0.90:
                put(uid, "舞台区", "立式音箱1")
                continue
            if abs(x + 43.95) < 0.90:
                put(uid, "舞台区", "立式音箱2")
                continue
        # 北墙三座练习鼓。
        if -63.05 < x < -60.75 and 5.15 < y < 8.35:
            for n, dz in enumerate((-71.14, -68.70, -66.26), 1):
                if abs(z - dz) < 1.10:
                    put(uid, "练习区", "练习鼓%d" % n)
                    break
            if uid in out:
                continue
        # 两座舞台鼓台与鼓组（不含已独立出来的支架和乐器）。
        if 5.10 < y < 8.55 and -68.75 < z < -65.55:
            if abs(x + 51.48) < 1.55:
                put(uid, "舞台区", "舞台鼓组1")
                continue
            if abs(x + 46.52) < 1.55:
                put(uid, "舞台区", "舞台鼓组2")
                continue
        # 内部后墙/侧墙板。
        if z < -72.45 and 5.0 < y < 9.6 and -63.65 < x < -34.35:
            bay = max(0, min(15, int((x + 63.36 + 0.955) / 1.91)))
            put(uid, "唱片廊", "后墙板%d" % (bay + 1))
            continue
        if x < -63.50 and 5.0 < y < 9.5:
            bay = max(0, min(8, int((z + 71.57 + 1.195) / 2.39)))
            put(uid, "唱片廊", "西墙板%d" % (bay + 1))
            continue
        if x > -34.50 and 5.0 < y < 9.5:
            bay = max(0, min(8, int((z + 71.57 + 1.195) / 2.39)))
            put(uid, "唱片廊", "东墙板%d" % (bay + 1))


# ---------------------------------------------------------------------------
# 电玩城外墙、玻璃、楼梯与顶板
# ---------------------------------------------------------------------------

def _arcade_shell(layout, available, out, put, row, source):
    # 顶板、环形灯、线形灯梁与楼梯。
    ring_defs = ((-57.40, -54.18, 1.595), (-52.28, -55.94, 1.23),
                 (-47.73, -54.25, 1.858), (-42.40, -55.18, 1.37))
    beam_x = tuple(1.42 + j * 3.40 - 64.0 for j in range(9))
    for uid in available:
        parts = row(uid)["path"].split("/")
        if len(parts) >= 3 and parts[2] == "Stairs":
            put(uid, "电玩城外墙", "室外楼梯")
            continue
        if len(parts) >= 3 and parts[2] in ("HallLid", "MusicLid"):
            v = layout.record(uid)
            d = _dims(v)
            x, y, z = v[3], v[7], v[11]
            level = "一楼" if parts[2] == "HallLid" else "二楼"
            if d[0] > 20 and d[2] > 15:
                put(uid, "电玩城顶棚", level + "顶板")
            elif parts[-1] == "Batch4":
                n = min(range(9), key=lambda i: abs(x - beam_x[i]))
                put(uid, "电玩城顶棚", "顶棚灯梁%d" % (n + 1))
            elif d[2] > 18 and d[0] < 0.5:
                n = min(range(9), key=lambda i: abs(x - beam_x[i]))
                put(uid, "电玩城顶棚", "顶棚灯梁%d" % (n + 1))
            else:
                n = min(range(4), key=lambda i: (x - ring_defs[i][0]) ** 2 +
                        (z - ring_defs[i][1]) ** 2)
                if (x - ring_defs[n][0]) ** 2 + (z - ring_defs[n][1]) ** 2 < (ring_defs[n][2] + 0.18) ** 2:
                    put(uid, "电玩城顶棚", "环形吊灯%d" % (n + 1))
                else:
                    put(uid, "电玩城顶棚", "环形吊灯4" if n == 3 else "环形吊灯%d" % (n + 1))

    # 前后玻璃与窗框分跨。
    spans_low = ((0.0, 10.41), (10.41, 12.93), (17.07, 19.59), (19.59, 30.0))
    for uid in available:
        if uid in out:
            continue
        r = row(uid)
        p = r["path"]
        if "/LowerFront/Glass" in p or "/UpperFront/Glass" in p:
            v = layout.record(uid)
            level = "下" if "/LowerFront/" in p else "上"
            put(uid, "电玩城外墙", "%s层玻璃%s" % (level, _glass_no(v, level)))
    for uid in available:
        if uid in out:
            continue
        r = row(uid)
        p = r["path"]
        if "/LowerFront/" in p:
            v = layout.record(uid)
            local_x = v[3] + 64.0
            n = 1
            for i, (a, b) in enumerate(spans_low, 1):
                if a - 0.2 <= local_x <= b + 0.2:
                    n = i
                    break
            put(uid, "电玩城外墙", "下层窗框%d" % n)
        elif "/UpperFront/" in p:
            put(uid, "电玩城外墙", "上层窗框")

    # 三株门前雪松与屋顶雪沿。
    tree_x = (-59.51, -58.18, -40.15)
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        v = layout.record(uid)
        x, y, z = v[3], v[7], v[11]
        if (r["shape"] in (1, 14, 15, 16) and -53.25 < z < -50.65
                and 0.35 < y < 3.1 and -61.1 < x < -37.8):
            n = min(range(3), key=lambda i: abs(x - tree_x[i]))
            if abs(x - tree_x[n]) < 1.15:
                put(uid, "电玩城门前", "雪松%d" % (n + 1))
                continue
        if y > 9.55 and ("/Roof/" in r["path"] or "Shell" in r["path"] or "/HallLid/" in r["path"]
                         or "/MusicLid/" in r["path"]):
            if "/HallLid/" not in r["path"] and "/MusicLid/" not in r["path"]:
                put(uid, "电玩城外墙", "屋顶雪沿")

    # 外墙大面与三个方向墙板；仅取壳板所在平面，以免吸走门面装饰。
    for uid in available:
        if uid in out or source(uid):
            continue
        r = row(uid)
        v = layout.record(uid)
        d = _dims(v)
        x, y, z = v[3], v[7], v[11]
        if "/Shell/" not in r["path"]:
            continue
        if x <= -63.55 and 1.05 < y < 10.4:
            bay = max(1, min(12, int((z + 72.5 + 0.9105) / 1.821)))
            put(uid, "电玩城外墙", "西外墙板%d" % bay)
            continue
        if x >= -34.45 and 1.05 < y < 10.4:
            bay = max(1, min(12, int((z + 72.5 + 0.9105) / 1.821)))
            put(uid, "电玩城外墙", "东外墙板%d" % bay)
            continue
        if z <= -72.55 and 1.05 < y < 10.4:
            bay = max(1, min(15, int((x + 64.0 + 1.0) / 2.0)))
            put(uid, "电玩城外墙", "北外墙板%d" % bay)
            continue


def _glass_no(v, level):
    # 直接按原 front07 跨段内从左到右排序：下 12 块（5+1+1+5），上 14 块。
    x = v[3] + 64.0
    if level == "上":
        return str(max(1, min(14, int(x / (30.0 / 14.0)) + 1)))
    spans = ((0.0, 10.41, 5), (10.41, 12.93, 1), (17.07, 19.59, 1), (19.59, 30.0, 5))
    base = 0
    for l, r, n in spans:
        if l - 0.05 <= x <= r + 0.05:
            return str(base + max(1, min(n, int((x - l) / ((r - l) / n)) + 1)))
        base += n
    return "1"
