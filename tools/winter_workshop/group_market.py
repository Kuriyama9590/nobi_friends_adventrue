"""旧场景店面、市集、广场与用餐小景的保守装配索引。

只按 worker26 快照、原建模坐标与 joinery 源标签归并已经核实的部件；
商品散件、玻璃与不明构件宁可留空也不并入承托家具。纯 stdlib，不依赖 bpy。
"""
import math

_SNAPSHOT = "a57d4f3dc97a0558a44ce54296722ab227e95598fca5c92178a05a2e8a6185f3"
_KEYS = ("street_shops", "market", "square", "dining")

# winter_stalls.gd NORTH 与 snow_north.js northShops09 完全一致。
_NORTH = (
    (-25.0, -46.5, 0.0, 8.0, "栗香记"),
    (-1.0, -46.5, 0.0, 8.0, "灯下大排档"),
    (21.5, -46.5, 0.0, 7.0, "糖燕子"),
    (47.0, -46.5, 0.0, 10.0, "松风茶屋"),
    (-21.0, -19.0, math.pi * .5, 7.0, "千羽纸铺"),
    (41.0, -17.5, -math.pi * .5, 7.0, "琉璃花房"),
)
_FRONT = (
    ("Store2", -54.0, 52.5, 14.0, 4.18, "咔嗒玩具屋"),
    ("Store3", -34.0, 36.0, 14.0, 4.52, "拾光写真"),
    ("Store4", 48.0, 53.0, 12.0, 4.52, "白鲸洗衣"),
    ("Store5", 47.0, 35.6, 10.0, 4.2, "鹿角奶茶"),
)
_SEATS = ((.63, -1.03), (-.63, -1.03), (-1.2, 1.03), (1.2, 1.03), (0, 1.03))
_TERRACE = (-1.0, -43.32)
_STALL_NAMES = ("小椿花舍", "青岚茶行", "月兔堂", "七宝杂货", "麦穗巷", "半刻咖啡",
                "海鸥鲜铺", "福满家", "石磨小院", "松子仓", "田野集", "红果篮")
_STALL_COUNTER = (.78, .95, .98, .74, .86, .97, .82, .86, .84, .91, .77, .82)


def _fn(src):
    return src.rsplit("/", 1)[0] if "/" in src else src


def _local(wx, wy, wz, ax, az, yaw):
    dx, dz = wx - ax, wz - az
    c, s = math.cos(yaw), math.sin(yaw)
    return dx * c - dz * s, wy, dx * s + dz * c


def _world(u, y, v, ax, az, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    return ax + u * c + v * s, y, az - u * s + v * c


def _cedar_points(x, z, h):
    """snowCedar 的全部实例中心（frond 与 powder 同中心）。"""
    pts = [(x, h * .46, z), (x, h * .955, z)]
    for tier in range(8):
        y = h * (.34 + .084 * tier)
        radius = h * (.419 - .046 * tier)
        n = 14 - tier
        for i in range(n):
            a = i * 2 * math.pi / n + tier * 1.257
            length = radius * (.93 + .071 * math.cos(i * 2 + tier))
            py = y + math.sin(a * 3 + tier) * .029 * h
            pts.append((x, py, z))
            if (tier * 11 + i) % 6 == 0:
                pts.append((x + .84 * length * math.sin(a), py - .171 * length,
                            z + .84 * length * math.cos(a)))
    return pts


def _rabbit_points(x, y0, z, yaw, k):
    local = [(0, .025, 0), (0, .21 * k, 0), (0, .4 * k, .1 * k),
             (0, .305 * k, .04 * k), (0, .18 * k, -.195 * k), (0, .06 * k, .05 * k)]
    for q in (-1, 1):
        local.extend([(q * .068 * k, .585 * k, .075 * k), (q * .068 * k, .585 * k, .102 * k),
                      (q * .052 * k, .425 * k, .212 * k)])
    return [_world(u, y0 + yy, v, x, z, yaw) for u, yy, v in local]


def _wood_bench_points(x, z, yaw):
    """woodBench 的 17 个木作与雪帽位置，不含可取走的红书。"""
    local = [(0, .445, -.27 + i * .18) for i in range(4)]
    for u in (-.92, .92):
        for v in (-.2, .2):
            local.append((u, .23, v))
    for u in (-.98, .98):
        local.append((u, .62, -.31))
    local.extend([(0, .68, -.31), (0, .88, -.31), (0, 1.0, -.31)])
    for u in (-1.04, 1.04):
        local.extend([(u, .61, 0), (u, .52, .23)])
    return [_world(u, y, v, x, z, yaw) for u, y, v in local]


def _truss_points(tz):
    pts = [(-49 - 4.912, 2.318, tz), (-49 + 4.912, 2.318, tz), (-49, 4.586, tz)]
    for j in range(16):
        a, b = math.pi * j / 16, math.pi * (j + 1) / 16
        x0, y0 = -49 + 4.927 * math.cos(a), 4.56 + 3.131 * math.sin(a)
        x1, y1 = -49 + 4.927 * math.cos(b), 4.56 + 3.131 * math.sin(b)
        pts.append(((x0 + x1) * .5, (y0 + y1) * .5, tz))
    lights = [(-49 + j * .71, 4.247 - .455 * math.cos(j * .243), tz) for j in range(-6, 7)]
    pts.extend(lights)
    for a, b in zip(lights, lights[1:]):
        pts.append(((a[0] + b[0]) * .5, (a[1] + b[1]) * .5, tz))
    return pts


class _Plan:
    def __init__(self, layout, key):
        self.layout = layout
        self.key = key
        self.available = set(layout.records(key))
        self.result = {}
        self.used_pairs = set()
        self._pos = {}
        self._grid = None

    def pos(self, uid):
        p = self._pos.get(uid)
        if p is None:
            v = self.layout.record(uid)
            p = (v[3], v[7], v[11])
            self._pos[uid] = p
        return p

    def scale(self, uid):
        v = self.layout.record(uid)
        return tuple(math.sqrt(sum(v[i + j] ** 2 for i in (0, 4, 8))) for j in range(3))

    def row(self, uid):
        return self.layout.rows[self.layout.at[uid]]

    def tags(self, uid):
        return self.layout.tags(uid)

    def near_points(self, points, eps=.003):
        if self._grid is None:
            grid = {}
            for uid in self.available:
                x, y, z = self.pos(uid)
                cell = (int(math.floor(x / .02)), int(math.floor(y / .02)), int(math.floor(z / .02)))
                grid.setdefault(cell, []).append(uid)
            self._grid = grid
        out = set()
        r2 = eps * eps
        for px, py, pz in points:
            cx, cy, cz = (int(math.floor(px / .02)), int(math.floor(py / .02)), int(math.floor(pz / .02)))
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        for uid in self._grid.get((cx + dx, cy + dy, cz + dz), ()):
                            qx, qy, qz = self.pos(uid)
                            if (qx - px) ** 2 + (qy - py) ** 2 + (qz - pz) ** 2 <= r2:
                                out.add(uid)
        return sorted(out)

    def put(self, area, name, uids):
        if len(area) > 14 or len(name) > 14:
            raise ValueError("标签超长: %r %r" % (area, name))
        pair = (area, name)
        if pair in self.used_pairs:
            raise ValueError("同一物件对重复提交: %r" % (pair,))
        clean = sorted({u for u in uids if u in self.available and u not in self.result})
        if not clean:
            return
        self.used_pairs.add(pair)
        for uid in clean:
            self.result[uid] = pair


def _plan_square(p):
    for name, x, h in (("西端雪松 1", -64.9, 5.01), ("西端雪松 2", -66.0, 6.55),
                       ("东端雪松 1", -33.1, 5.01), ("东端雪松 2", -32.0, 6.55)):
        p.put("广场", name, p.near_points(_cedar_points(x, -49.0, h)))
    p.put("广场", "广场地面", p.near_points([(-49.0, -.074, -47.02)]))
    for side, label in ((-1, "西"), (1, "东")):
        wx = -64 + 15 + side * 3.12
        pts = [(wx, .016, -47.0)]
        pts.extend((wx + side * .31, .02, -50.43 + j) for j in range(8))
        pts.extend((-49 + side * (.45 + k * .91), .02, -50.04) for k in range(4))
        p.put("广场", "%s侧步道铺装" % label, p.near_points(pts))


def _plan_dining(p):
    supper, hotpot, rest = [], [], []
    for uid in p.available:
        parts = p.row(uid)["path"].split("/")
        if parts[1] == "StreetSupper":
            if len(parts) > 2 and parts[2] == "Hotpot":
                hotpot.append(uid)
            else:
                supper.append(uid)
        elif parts[1] == "Rest":
            rest.append(uid)

    tx, tz = _TERRACE
    for i, (dx, dz) in enumerate(_SEATS, 1):
        sx, sz = tx + dx, tz + dz
        p.put("露台餐区", "座凳 %d" % i,
              [u for u in supper if abs(p.pos(u)[0] - sx) < .29
               and abs(p.pos(u)[2] - sz) < .29 and p.pos(u)[1] < .45])
    p.put("露台餐区", "五人餐桌",
          [u for u in supper if u not in p.result and abs(p.pos(u)[1] - .795) > .004])

    for i, (dx, dz) in enumerate(_SEATS, 1):
        cx, cz = tx + dx * .941, tz + (1 if dz > 0 else -1) * .322
        p.put("露台餐区", "餐盘组 %d" % i,
              [u for u in hotpot if math.hypot(p.pos(u)[0] - cx, p.pos(u)[2] - cz) < .25])
    p.put("露台餐区", "桌面砂锅",
          [u for u in hotpot if math.hypot(p.pos(u)[0] - tx, p.pos(u)[2] - tz) < .34 and p.pos(u)[1] > .7])
    for n, q in enumerate((-1, 1), 1):
        p.put("露台餐区", "调味罐 %d" % n,
              [u for u in hotpot if math.hypot(p.pos(u)[0] - (tx + q * .58), p.pos(u)[2] - tz) < .09])

    # Rest：gardens07 世界坐标直接建模，先精确匹配独立小物与树。
    for i, (x, z, h) in enumerate(((41.85, -34.55, 4.3), (51.05, -23.35, 4.2)), 1):
        p.put("静雪花园", "花园雪松 %d" % i, p.near_points(_cedar_points(x, z, h)))
    lamps = ((42.88, .07, -28.42, .95, .86), (43.98, .07, -27.38, -.85, .8),
             (43.36, .16, -29.38, .12, .86), (42.85, .16, -26.92, 2.2, .8),
             (44.3, .16, -27.98, -1.45, .72))
    for i, (x, y0, z, yaw, k) in enumerate(lamps, 1):
        p.put("静雪花园", "兔灯 %d" % i, p.near_points(_rabbit_points(x, y0, z, yaw, k)))
    p.put("静雪花园", "花园长椅", p.near_points(_wood_bench_points(49.55, -28.6, -math.pi / 2)))
    p.put("热饮歇脚区", "歇脚长椅", p.near_points(_wood_bench_points(-21.38, -26.55, -math.pi / 2)))
    b6 = [(43.15, .46, -23.35 - .277 + i * .183) for i in range(4)]
    b6 += [(42.15, .236, -23.35), (44.15, .236, -23.35), (43.15, .91, -23.53)]
    p.put("静雪花园", "观景长椅", p.near_points(b6))

    for name, cx, cz, k, yaw in (("大雪人", -27.35, -28.55, 1.0, 1.25), ("小雪人", -26.32, -27.42, .72, 1.05)):
        ids = []
        for u in rest:
            if u in p.result:
                continue
            uu, yy, vv = _local(*p.pos(u), cx, cz, yaw)
            if math.hypot(uu, vv) < .64 * k and yy < 1.62 * k:
                ids.append(u)
        p.put("热饮歇脚区", name, ids)

    vending = []
    for u in rest:
        uu, yy, vv = _local(*p.pos(u), -27.072, -33.886, math.pi)
        if abs(uu) < .86 and -.6 < vv < .8 and .05 < yy < 2.45:
            vending.append(u)
    p.put("热饮歇脚区", "红色售货机", vending)

    table_pts = [(-27.05, .82, -31.15), (-27.05, .24, -31.15)]
    for dx in (-.88, .88):
        for dz in (-.35, .35):
            table_pts.append((-27.05 + dx, .41, -31.15 + dz))
    p.put("热饮歇脚区", "作坊工作台", p.near_points(table_pts))

    lamp_pts = []
    for x in (-28.12, -25.86):
        lamp_pts.extend([(x, .1, -29.3), (x, 1.45, -29.3)])
    lamp_pts.append((-26.99, 2.88, -29.3))
    for k in range(16):
        t = k / 15
        lamp_pts.append((-28.08 + t * 2.18, 2.82 - .16 * math.sin(t * math.pi), -29.22))
    frame_ids = set(p.near_points(lamp_pts))
    for u in rest:
        if u not in p.result:
            x, y, z = p.pos(u)
            if abs(x + 26.99) < .18 and 1.85 < y < 2.7 and abs(z + 29.3) < .18:
                frame_ids.add(u)
    p.put("热饮歇脚区", "作坊灯串架", sorted(frame_ids))

    p.put("热饮歇脚区", "灯串柴架",
          [u for u in rest if -22.55 < p.pos(u)[0] < -21.35
           and -32.6 < p.pos(u)[2] < -29.8 and p.pos(u)[1] < 2.25])
    p.put("热饮歇脚区", "暖炉与水壶",
          [u for u in rest if abs(p.pos(u)[0] + 21.55) < .36
           and abs(p.pos(u)[2] + 28.95) < .36 and p.pos(u)[1] < .9])
    p.put("静雪花园", "观景望远镜",
          [u for u in rest if abs(p.pos(u)[0] - 48.75) < .16 and abs(p.pos(u)[2] + 23.45) < .35
           and .04 < p.pos(u)[1] < 1.5])
    p.put("静雪花园", "庭院花树",
          [u for u in rest if 48.4 < p.pos(u)[0] < 51.65 and -31.6 < p.pos(u)[2] < -28.85
           and p.pos(u)[1] > .25])
    p.put("静雪花园", "花园灯拱",
          [u for u in rest if abs(p.pos(u)[2] + 33.2) < .26 and 44.55 < p.pos(u)[0] < 48.45
           and p.pos(u)[1] < 4.7])

    beds = ((43.15, -33.35, 2.3, 1.4), (43.2, -24.35, 2.3, 1.6),
            (50.05, -33.45, 2.4, 1.4), (50.0, -25.0, 2.1, 1.7))
    for i, (cx, cz, w, d) in enumerate(beds, 1):
        p.put("静雪花园", "花境花坛 %d" % i,
              [u for u in rest if abs(p.pos(u)[0] - cx) < w * .5 + .02
               and abs(p.pos(u)[2] - cz) < d * .5 + .02])

    fences = (("静雪西围栏", 41.28, -35.0, -22.3), ("静雪东围栏", 51.72, -35.0, -22.3),
              ("热饮西围栏", -28.26, -35.0, -25.1), ("热饮东围栏", -20.74, -35.0, -25.1))
    for name, fx, z0, z1 in fences:
        p.put("庭院围栏", name,
              [u for u in rest if abs(p.pos(u)[0] - fx) < .28 and z0 < p.pos(u)[2] < z1
               and p.pos(u)[1] < 1.15])
    p.put("庭院围栏", "观景平台栏杆",
          [u for u in rest if abs(p.pos(u)[2] + 22.65) < .1 and 41.3 < p.pos(u)[0] < 51.7
           and p.pos(u)[1] < 1.5])


def _stalls():
    out = []
    for i in range(12):
        side = 1 if i % 2 else -1
        row = i // 2
        px = -49 + 5 * side
        pz = -31.5 + row * 7 + (10 if row >= 3 else 0)
        out.append((px, pz, -side * math.pi * .5))
    return out


def _plan_market(p):
    benches = [u for u in p.available if not p.tags(u)[0]]
    for i, (bx, bz) in enumerate(((bx, bz) for bx in (-60, -38) for bz in (-12.7, -5.3)), 1):
        ids = []
        for u in benches:
            x, y, z = p.pos(u)
            if abs(x - bx) < 1.34 and abs(z - bz) < .52 and (abs(y - .46) < .02 or abs(y - .236) < .02):
                ids.append(u)
        p.put("市集休息区", "长椅 %d" % i, ids)

    glass = sorted((u for u in p.available if max(p.scale(u)[0], p.scale(u)[2]) > 30 and p.pos(u)[1] > 4),
                   key=lambda u: (round(p.pos(u)[0], 2), round(p.pos(u)[2], 2), u))
    for i, u in enumerate(glass, 1):
        p.put("市集廊架", "拱顶玻璃 %02d" % i, [u])

    for i, tz in enumerate((-35, -28, -21, -14, -4, 3, 10, 17), 1):
        p.put("市集廊架", "拱顶桁架 %d" % i, p.near_points(_truss_points(tz)))

    stalls = _stalls()
    members = [[] for _ in range(12)]
    for uid in sorted(p.available):
        if uid in p.result:
            continue
        src, _, _ = p.tags(uid)
        fn = _fn(src)
        x, y, z = p.pos(uid)
        if fn in ("winter_stalls/_market", "winter_stalls/_frame"):
            best = None
            for i, (px, pz, yaw) in enumerate(stalls):
                u, yy, v = _local(x, y, z, px, pz, yaw)
                if abs(u) < 3.48 and -2.3 < v < 1.5 and abs(u) < (best[1] if best else 99):
                    best = (i, abs(u))
            if best is not None:
                members[best[0]].append(uid)
        elif not src:
            for i, (px, pz, yaw) in enumerate(stalls):
                u, yy, v = _local(x, y, z, px, pz, yaw)
                if abs(u) < 3.45 and -9.15 < v < 1.42:
                    c = _STALL_COUNTER[i]
                    # 台面五组货箱与货品、右侧高架货品不并入摊位固定结构。
                    goods_counter = abs(v - .09) < .52 and y > c + .065 and abs(u) < 3.05
                    goods_shelf = 1.85 < u < 3.1 and -1.72 < v < -1.26
                    if not goods_counter and not goods_shelf:
                        members[i].append(uid)
                    break

    for i, ids in enumerate(members):
        p.put("市集摊位", "%s摊位" % _STALL_NAMES[i], ids)


def _put_wood(low, high, branch, y, uid):
    if y < 3.6:
        low.setdefault(branch, []).append(uid)
    else:
        high.setdefault(branch, []).append(uid)


def _plan_street_shops(p):
    anchors = {"Shop": (-51.0, 35.0, math.pi, 12.0, 4.087, "雪灯便利店")}
    for branch, x, z, w, h, name in _FRONT:
        anchors[branch] = (x, z, math.pi, w, h, name)
    north_idx = {}
    for i, (x, z, yaw, w, area) in enumerate(_NORTH):
        branch = "StoreNorth%d" % i
        anchors[branch] = (x, z, yaw, w, 0.0, area)
        north_idx[branch] = i

    jars = {}
    roasters = {}
    shelves = {}
    fold_stacks = {}
    detergents = {}
    photo_frames = {}
    toy_groups = {}
    window_cabs = {}
    wood_low = {}
    wood_high = {}
    diner_valance = {}
    door_trim = {}
    window_trim = {}
    konbini_trim = []
    konbini_door = []
    milk_crate = []
    pieces = {}

    for uid in sorted(p.available):
        row = p.row(uid)
        parts = row["path"].split("/")
        branch = parts[1]
        if branch not in anchors:
            continue
        ax, az, yaw, w, h, area = anchors[branch]
        x, y, z = p.pos(uid)
        u, yy, v = _local(x, y, z, ax, az, yaw)
        src, _, _ = p.tags(uid)
        fn = _fn(src) if src else ""

        if src:
            if fn == "winter_stalls/_jar":
                jars.setdefault((branch, round(u, 4)), []).append(uid)
            elif fn == "winter_stalls/_roaster":
                roasters.setdefault((branch, round(u, 4)), []).append(uid)
            elif fn == "winter_stalls/_shelf":
                shelves.setdefault((branch, 0 if y < 1.8 else 1), []).append(uid)
            elif fn == "winter_shopfronts/_fold_stack":
                for k, cu in enumerate((1.85, 3.44, -2.60, -4.30)):
                    if abs(u - cu) < .2:
                        fold_stacks.setdefault(k, []).append(uid)
                        break
            elif fn == "winter_shopfronts/_detergent":
                detergents.setdefault(round(u, 4), []).append(uid)
            elif fn == "winter_shopfronts/_photo_window":
                placed = False
                for k, fu in enumerate((1.96, 2.97, 5.02)):
                    if abs(u - fu) < .28 and y > .77:
                        photo_frames.setdefault(k, []).append(uid)
                        placed = True
                        break
                if not placed and abs(u - 3.98) < .2 and y > .77:
                    photo_frames.setdefault(3, []).append(uid)
            elif fn == "toy_shopfront/build":
                if y < 3.445:
                    toy_groups.setdefault("track", []).append(uid)
                elif y < 4.03 and -4.48 <= u <= -2.90:
                    toy_groups.setdefault("loco", []).append(uid)
                elif y < 4.03 and -5.75 <= u <= -4.62:
                    toy_groups.setdefault("coal", []).append(uid)
                elif y < 4.06 and 2.65 <= u <= 4.40:
                    toy_groups.setdefault("coach", []).append(uid)
                elif y < 4.0 and 4.60 <= u <= 5.70:
                    toy_groups.setdefault("wagon", []).append(uid)
            elif fn == "winter_stalls/_window":
                if y < .73 and v > .48:
                    window_cabs.setdefault((branch, 0 if u < 0 else 1), []).append(uid)
                else:
                    _put_wood(wood_low, wood_high, branch, y, uid)
            elif fn == "winter_stalls/_north":
                if not (.85 < y < 1.05 and .14 < v < .21):
                    _put_wood(wood_low, wood_high, branch, y, uid)
            elif fn in ("winter_stalls/_frame", "winter_stalls/_mark"):
                _put_wood(wood_low, wood_high, branch, y, uid)
            elif fn == "winter_stalls/_diner":
                diner_valance.setdefault(branch, []).append(uid)
            elif fn == "winter_shopfronts/_cyl_z":
                if branch == "Store3" and abs(u - 3.98) < .06 and abs(v - .528) < .03 and abs(y - 1.1115) < .03:
                    photo_frames.setdefault(3, []).append(uid)
            elif fn == "winter_shopfronts/_south_common":
                if abs(u) < 1.35:
                    door_trim.setdefault(branch, []).append(uid)
                else:
                    window_trim.setdefault(branch, []).append(uid)
            elif fn == "winter_shopfronts/_konbini":
                if abs(u + 2.35) < .23 and .49 < y < .8 and abs(v - .035) < .1:
                    milk_crate.append(uid)
                elif abs(u - 1.85) < .2 and .5 < y < .64 and abs(v - .03) < .1:
                    pass  # 窗台两包纸袋留作散件
                elif abs(u) < 1.3 and y < 2.7:
                    konbini_door.append(uid)
                else:
                    konbini_trim.append(uid)
            # _icicle 与未列出的装饰散件不强行归组。
            continue

        # base 批次：各店内家具与明确壳体层。
        if branch == "Shop":
            racks = ((-4.332, -1.92), (-2.266, -1.92), (2.36, -1.92), (4.47, -1.92), (0, -5.53))
            hit = False
            for k, (rx, rz) in enumerate(racks, 1):
                if abs(u - rx) < 1.02 and abs(v - rz) < .38 and .18 < y < 2.06:
                    pieces.setdefault(("rack", k), []).append(uid)
                    hit = True
                    break
            if hit:
                continue
            if abs(u - 5.193) < .78 and .65 < v < 1.78 and .38 < y < 2.4:
                pieces.setdefault(("konbini_vend", 0), []).append(uid)
                continue
            if abs(y - .096) < .004 and abs(u) < .01 and abs(v + 3.47) < .01:
                pieces.setdefault(("konbini_floor", 0), []).append(uid)
                continue
            if abs(v + 3.27) < .01 and y > 3.5:
                pieces.setdefault(("konbini_roof", 0), []).append(uid)
                continue
        elif branch in ("Store2", "Store3", "Store4", "Store5"):
            cab_x = w * .25 + .48
            cab_v = ((abs(y - .717) < .008 and abs(v - .435) < .008)
                     or (abs(y - .321) < .008 and abs(v - .302) < .008)
                     or (abs(y - .658) < .008 and abs(v - .77) < .008))
            if abs(abs(u) - cab_x) < .03 and cab_v:
                pieces.setdefault(("win_cab", branch, 0 if u < 0 else 1), []).append(uid)
                continue
            if y >= h - .02:
                pieces.setdefault(("roof", branch), []).append(uid)
                continue
            if branch == "Store4":
                hit = False
                for k in range(6):
                    uc = (-1 if k < 3 else 1) * (2.146 + 1.249 * (k % 3))
                    if abs(u - uc) < .6 and abs(y - 1.435) < .05 and abs(v - .45) < .36:
                        pieces.setdefault(("washer", k), []).append(uid)
                        hit = True
                        break
                if hit:
                    continue
            elif branch == "Store3":
                if -4.5 < u < -2.3 and .24 < v < 1.05 and .9 < y < 2.35:
                    pieces.setdefault(("camera", 0), []).append(uid)
                    continue
        elif branch.startswith("StoreNorth"):
            i = north_idx[branch]
            if len(parts) > 2 and parts[2] == "ChestnutPan":
                if y < 1.6:
                    pieces.setdefault(("chestnut_pan", 0), []).append(uid)
                continue
            if i != 1:
                counter_hit = (abs(u - 1.13) < .01 and ((abs(y - .48) < .005 and abs(v + .32) < .01)
                                                       or (abs(y - .985) < .005 and abs(v + .27) < .01)))
                edge0 = -w * .5 + 2.26 + .09
                rel = (u - edge0) / .25
                slat_hit = (abs(y - .499) < .005 and abs(v - .021) < .005
                            and rel > -.01 and u < w * .5 - .05 and abs(rel - round(rel)) < .001)
                if counter_hit or slat_hit:
                    pieces.setdefault(("counter", branch), []).append(uid)
                    continue
            else:
                tables = ((-1.38, -2.72), (1.48, -2.72), (-1.38, -4.45), (1.48, -4.45))
                hit = False
                for k, (tu, tv) in enumerate(tables, 1):
                    on_top = abs(u - tu) < .01 and ((abs(y - .70) < .005 and abs(v - tv) < .01)
                                                    or (abs(y - .63) < .005 and abs(v - tv) < .01))
                    on_leg = (abs(abs(u - tu) - .46) < .005 and abs(y - .335) < .005
                              and abs(abs(v - tv) - .26) < .005)
                    if on_top or on_leg:
                        pieces.setdefault(("diner_table", k), []).append(uid)
                        hit = True
                        break
                if hit:
                    continue

    jar_counts = {}
    for branch, ukey in sorted(jars, key=lambda k: (k[0], k[1])):
        area = anchors[branch][5]
        jar_counts[area] = jar_counts.get(area, 0) + 1
        p.put(area, "储物罐 %d" % jar_counts[area], jars[(branch, ukey)])
    for branch, ukey in sorted(roasters, key=lambda k: (k[0], k[1])):
        area = anchors[branch][5]
        jar_counts[area + "_bag"] = jar_counts.get(area + "_bag", 0) + 1
        p.put(area, "栗子纸包 %d" % jar_counts[area + "_bag"], roasters[(branch, ukey)])
    for (branch, level), ids in sorted(shelves.items()):
        area = anchors[branch][5]
        p.put(area, "下层墙搁架" if level == 0 else "上层墙搁架", ids)
    for k in sorted(fold_stacks):
        p.put("白鲸洗衣", "叠毛巾 %d" % (k + 1), fold_stacks[k])
    for i, ukey in enumerate(sorted(detergents), 1):
        p.put("白鲸洗衣", "洗涤剂瓶 %d" % i, detergents[ukey])
    for k in sorted(photo_frames):
        name = "橱窗三脚架" if k == 3 else "橱窗相框 %d" % (k + 1)
        p.put("拾光写真", name, photo_frames[k])

    for key, name in (("track", "门头高架铁轨"), ("loco", "小火车头"), ("coal", "煤水木柴车"),
                      ("coach", "绿皮客车厢"), ("wagon", "积木敞斗车")):
        if key in toy_groups:
            p.put("咔嗒玩具屋", name, toy_groups[key])

    # 橱窗柜跨 base 与 decor 合并；每店左右各一件。
    for branch, x, z, w, h, area in _FRONT:
        for side_key, label in ((0, "橱窗柜 1"), (1, "橱窗柜 2")):
            ids = pieces.get(("win_cab", branch, side_key), []) + window_cabs.get((branch, side_key), [])
            p.put(area, label, ids)

    for branch, ids in sorted(wood_low.items()):
        p.put(anchors[branch][5], "门脸木作", ids)
    for branch, ids in sorted(wood_high.items()):
        p.put(anchors[branch][5], "上层檐口木作", ids)
    for branch, ids in sorted(diner_valance.items()):
        p.put(anchors[branch][5], "门楣灯箱菜牌", ids)
    for branch, ids in sorted(door_trim.items()):
        p.put(anchors[branch][5], "门框线脚", ids)
    for branch, ids in sorted(window_trim.items()):
        p.put(anchors[branch][5], "窗框线脚", ids)
    p.put("雪灯便利店", "门框线脚", konbini_door)
    p.put("雪灯便利店", "门脸金属线脚", konbini_trim)
    p.put("雪灯便利店", "窗台牛奶箱", milk_crate)

    for k in range(1, 6):
        p.put("雪灯便利店", "冷藏货架 %d" % k, pieces.get(("rack", k), []))
    p.put("雪灯便利店", "店前售货机", pieces.get(("konbini_vend", 0), []))
    p.put("雪灯便利店", "便利店地板", pieces.get(("konbini_floor", 0), []))
    p.put("雪灯便利店", "便利店屋顶", pieces.get(("konbini_roof", 0), []))
    for branch, x, z, w, h, area in _FRONT:
        p.put(area, "屋顶层", pieces.get(("roof", branch), []))
    for k in range(6):
        p.put("白鲸洗衣", "滚筒洗衣机 %d" % (k + 1), pieces.get(("washer", k), []))
    p.put("拾光写真", "橱窗大相机", pieces.get(("camera", 0), []))
    p.put("栗香记", "炒栗铁盘", pieces.get(("chestnut_pan", 0), []))
    for i, (ax, az, yaw, w, area) in enumerate(_NORTH):
        branch = "StoreNorth%d" % i
        p.put(area, "店内柜台", pieces.get(("counter", branch), []))
    for k in range(1, 5):
        p.put("灯下大排档", "堂食餐桌 %d" % k, pieces.get(("diner_table", k), []))
    return p.result


def plan(layout, key):
    """返回四个职责键内 uid -> (区域名, 独立物件名)；其他键与非本快照返回空字典。"""
    if key not in _KEYS or key not in layout.buckets:
        return {}
    if getattr(layout, "digest", None) != _SNAPSHOT:
        return {}
    p = _Plan(layout, key)
    if key == "square":
        _plan_square(p)
    elif key == "dining":
        _plan_dining(p)
    elif key == "market":
        _plan_market(p)
    else:
        _plan_street_shops(p)
    return p.result
