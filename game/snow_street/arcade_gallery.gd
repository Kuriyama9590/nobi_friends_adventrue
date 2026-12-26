extends RefCounted
## 雪灯电玩城二楼「雪夜小型音乐会候场区」纯模型装饰（第二轮建模）。
## 调用约定：调用方已完成 j.begin(game.district, game.surface, true) 与 j.use("Music")，
## 且不再调用 j.finish() 之前的空档调用本模块；本文件不调用 use/begin/finish/place，不改 j.frame。
## 坐标：全部为世界米制坐标（Music 父节点及调用方 frame 均为单位位姿，与 arcade.gd / snow_arcade.js 对齐）。
## 标高：二楼地板顶面 y=5.06；长椅坐垫顶 y=5.739，靠背顶约 y=6.33（本文件椅面小物均低于靠背顶，不挡窗景）。
## 分区落点原则：所有落地支架与小柜全部落在 home_plan.BLOCKS[5] 既有阻挡矩形内（练习鼓带、选曲台带、两侧鼓台翼板外条带），
## 不侵占登台、走位、楼梯（x∈[-38.8,-34]）与电梯（x∈[-37.84,-34]）净空；不在地板上铺新增贴纸，避免共面闪烁。
## 仅使用 winter_joinery 合批接口，不建碰撞、灯光、文字节点或外部资源依赖；灯串使用 "+" 前缀材质，随场景自带节拍脉动。

const FLOOR_Y := 5.06
const SEAT_Y := 5.739

# 暖木、漆木与金属（与 snow_arcade.js 的 navy / oak / brass / ruby / teal 同色系）
const OAK := "w9d6334"
const MAPLE := "wcb8746"
const WALNUT := "w7a4a2f"
const WOOD_DARK := "w5a3527"
const RED_LAC := "pb52b34"
const TEAL_LAC := "p1f7d80"
const NAVY_LAC := "p223a4e"
const CREAM_LAC := "pfef0d2"
const BRASS := "mc89a4e"
const BRASS_DARK := "mc091f5"
const STEEL := "m8e9ca8"
const IRON := "m28303c"
const CORD := "262d38"

# 织物（f 前缀，使用场景羊毛织物细节）
const FAB_CREAM := "ff5f0d8"
const FAB_BERRY := "fc25e63"
const FAB_TEAL := "f388a86"
const FAB_MUSTARD := "fe4b538"
const FAB_NAVY := "f354c78"
const FAB_LILAC := "fb389d4"

# 纸品与发光灯泡
const PAPER := "f8f1dc"
const PAPER_ALT := "efe2c6"
const INK_SOFT := "7b6a58"
const GLOW_GOLD := "+ffd98a"
const GLOW_CREAM := "+fff1cf"
const GLOW_CORAL := "+ff9d84"
const GLOW_MINT := "+78edda"


static func build(j) -> void:
	_benches(j)
	_selector(j)
	_practice(j)
	_stage(j)
	_wall_lights(j)


# ---------- 通用造型辅助 ----------

# 星形挂饰：snow=false 为圆润五角星（5 只锥角 + 圆珠角尖 + 铜芯圆片），snow=true 为雪花星。
# basis 的局部 +Z 为星面外法线，局部 +Y 为正立方向。
static func _star(j, center: Vector3, r: float, col: String, basis: Basis, snow: bool = false) -> void:
	if snow:
		for i in 6:
			var a: float = i * PI / 3.0
			var d: Vector3 = basis * Vector3(sin(a), cos(a), 0.0)
			j.rod(center, center + d * r, r * 0.052, col)
			var mid: Vector3 = center + d * (r * 0.60)
			for q in [-1.0, 1.0]:
				var tw: Vector3 = Vector3(sin(a + q * 0.72), cos(a + q * 0.72), 0.0)
				j.rod(mid, mid + (basis * tw) * (r * 0.32), r * 0.042, col)
		j.ball(center, Vector3.ONE * (r * 0.24), col)
		return
	var disc_rot: Basis = basis * Basis(Vector3.RIGHT, PI * 0.5)
	j.cyl(center, Vector3(r * 0.56, r * 0.24, r * 0.56), col, disc_rot)
	for i in 5:
		var a: float = i * TAU / 5.0
		var dir_local := Vector3(sin(a), cos(a), 0.0)
		var dir: Vector3 = basis * dir_local
		var cone_rot: Basis = basis * Basis(Quaternion(Vector3.UP, dir_local))
		j.cone(center + dir * (r * 0.50), Vector3(r * 0.48, r * 0.84, r * 0.48), col, cone_rot)
		j.ball(center + dir * (r * 0.92), Vector3.ONE * (r * 0.19), col)


#  festoon 灯串：两端为黄铜挂钩支点，电线用连续细杆相连（不悬空），灯泡带灯头套。
# 每 4 盏一组节拍重音：第 1 拍稍大暖金，第 2、3 拍奶白/暖金，第 4 拍珊瑚色（呼应原鼓顶灯带色）。
static func _swag(j, a: Vector3, b: Vector3, sag: float, bulb_count: int) -> void:
	var curve := func(t: float) -> Vector3:
		return a.lerp(b, t) + Vector3.DOWN * (sag * 4.0 * t * (1.0 - t))
	var segs: int = 14
	var prev: Vector3 = curve.call(0.0)
	for i in range(1, segs + 1):
		var p: Vector3 = curve.call(float(i) / segs)
		j.rod(prev, p, 0.0055, CORD)
		prev = p
	for i in range(bulb_count):
		var t: float = lerpf(0.07, 0.93, float(i) / maxf(1.0, float(bulb_count - 1)))
		var wp: Vector3 = curve.call(t)
		j.cyl(wp + Vector3(0.0, -0.016, 0.0), Vector3(0.024, 0.034, 0.024), BRASS_DARK)
		var col: String = GLOW_GOLD
		if i % 4 == 1:
			col = GLOW_CREAM
		elif i % 4 == 2:
			col = GLOW_GOLD
		elif i % 4 == 3:
			col = GLOW_CORAL if i % 8 != 7 else GLOW_MINT
		var s: float = 1.24 if i % 4 == 0 else 1.0
		j.ball(wp + Vector3(0.0, -0.047, 0.0), Vector3(0.046, 0.054, 0.046) * s, col)


# 墙面局部基：局部 +Z 为墙面外法线，局部 +X 沿墙面水平方向。
static func _wall_basis(normal: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(normal.x, normal.z))


# 靠枕：+Z 朝向靠背，lean>0 时靠枕上沿向后倾贴靠背。seat_point 为枕心正下方坐垫顶面点。
static func _pillow(j, seat_point: Vector3, size: Vector3, col: String, yaw: float, lean: float, accent: String) -> void:
	var rot: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean)
	var half_y: float = size.y * 0.5 * cos(lean) + size.z * 0.5 * sin(absf(lean))
	var c: Vector3 = seat_point + Vector3(0.0, half_y - 0.005, 0.0)
	j.soft(c, size, col, rot)
	# 正面撞色织带与中央扣（织带背面嵌入枕面 2mm，正面凸出 6mm，不共面）
	var fz: float = -size.z * 0.5
	j.box(c + rot * Vector3(0.0, 0.012, fz - 0.002), Vector3(size.x * 0.76, 0.032, 0.008), accent, rot)
	j.ball(c + rot * Vector3(0.0, 0.012, fz - 0.007), Vector3(0.030, 0.030, 0.016), accent, rot)


# 叠围巾：三层软折织物，底面精确叠放；顶面条纹与末端流苏贴在顶面上。
static func _folded_scarf(j, base: Vector3, yaw: float, c1: String, c2: String) -> void:
	var r: Basis = Basis(Vector3.UP, yaw)
	j.soft(base + r * Vector3(0.0, 0.021, 0.0), Vector3(0.36, 0.042, 0.24), c1, r * Basis(Vector3.UP, -0.03))
	j.soft(base + r * Vector3(0.004, 0.062, 0.0), Vector3(0.34, 0.040, 0.23), c2, r * Basis(Vector3.UP, 0.05))
	var top_rot: Basis = r * Basis(Vector3.UP, -0.04)
	j.soft(base + top_rot * Vector3(-0.003, 0.101, 0.002), Vector3(0.32, 0.038, 0.22), c1, top_rot)
	for zoff in [-0.062, 0.062]:
		j.box(base + top_rot * Vector3(0.0, 0.1214, zoff), Vector3(0.28, 0.0028, 0.015), c2, top_rot)
	for k in range(6):
		var zo: float = -0.085 + k * 0.034
		var p0: Vector3 = base + top_rot * Vector3(0.142, 0.122, zo)
		var p1: Vector3 = base + top_rot * Vector3(0.194, 0.122, zo)
		j.rod(p0, p1, 0.0042, c2)


# 叠毛衣：主体折块 + 交叉叠放的袖子、罗纹袖口与领口。
static func _folded_sweater(j, base: Vector3, yaw: float, body: String, trim: String) -> void:
	var r: Basis = Basis(Vector3.UP, yaw)
	j.soft(base + Vector3(0.0, 0.035, 0.0), Vector3(0.42, 0.070, 0.31), body, r)
	var r1: Basis = r * Basis(Vector3.UP, 0.04)
	j.soft(base + r1 * Vector3(0.006, 0.0975, 0.0), Vector3(0.38, 0.055, 0.28), body, r1)
	var sl1: Basis = r1 * Basis(Vector3.UP, 0.38)
	var sl2: Basis = r1 * Basis(Vector3.UP, -0.34)
	j.soft(base + sl1 * Vector3(-0.042, 0.143, 0.018), Vector3(0.24, 0.036, 0.076), trim, sl1)
	j.soft(base + sl2 * Vector3(0.044, 0.143, -0.012), Vector3(0.23, 0.036, 0.076), body, sl2)
	j.box(base + sl1 * Vector3(-0.155, 0.143, 0.018), Vector3(0.022, 0.038, 0.078), body, sl1)
	j.box(base + sl2 * Vector3(0.152, 0.143, -0.012), Vector3(0.022, 0.038, 0.078), trim, sl2)
	j.soft(base + r1 * Vector3(0.0, 0.139, -0.108), Vector3(0.19, 0.028, 0.044), trim, r1)


# 节目单：三张微错位折页叠放（上下表面高度差 4.5mm，无共面），封面为几何音符与横线色块（不生成文字节点）。
static func _program_stack(j, base: Vector3, yaw: float, accent: String) -> void:
	var r0: Basis = Basis(Vector3.UP, yaw)
	var r1: Basis = Basis(Vector3.UP, yaw + 0.07)
	var r2: Basis = Basis(Vector3.UP, yaw - 0.06)
	j.box(base + Vector3(0.0, 0.00225, 0.0), Vector3(0.155, 0.0045, 0.215), PAPER_ALT, r0)
	j.box(base + r1 * Vector3(0.004, 0.00675, -0.002), Vector3(0.155, 0.0045, 0.215), PAPER, r1)
	j.box(base + r2 * Vector3(-0.003, 0.01125, 0.003), Vector3(0.155, 0.0045, 0.215), PAPER, r2)
	j.box(base + r2 * Vector3(0.0, 0.0144, -0.062), Vector3(0.128, 0.0018, 0.032), accent, r2)
	j.ball(base + r2 * Vector3(-0.026, 0.0147, 0.008), Vector3(0.022, 0.0024, 0.017), accent, r2)
	j.box(base + r2 * Vector3(-0.016, 0.0144, -0.012), Vector3(0.0036, 0.0018, 0.044), accent, r2)
	for k in 3:
		j.box(base + r2 * Vector3(0.0, 0.01425, 0.044 + k * 0.014), Vector3(0.086 - k * 0.012, 0.0015, 0.0042), INK_SOFT, r2)


# 小手提包：黄铜底钉落在承托面，包身由底钉承托；提手折线杆两端与包顶相接。
static func _handbag(j, base: Vector3, yaw: float, body: String, accent: String) -> void:
	var r: Basis = Basis(Vector3.UP, yaw)
	for fx in [-0.108, 0.108]:
		for fz in [-0.042, 0.042]:
			j.cyl(base + r * Vector3(fx, 0.006, fz), Vector3(0.018, 0.012, 0.018), BRASS_DARK, r)
	j.soft(base + r * Vector3(0.0, 0.112, 0.0), Vector3(0.29, 0.20, 0.125), body, r)
	j.soft(base + r * Vector3(0.0, 0.154, 0.066), Vector3(0.25, 0.098, 0.016), accent, r)
	j.box(base + r * Vector3(0.0, 0.114, 0.076), Vector3(0.042, 0.032, 0.012), BRASS, r)
	var prev: Vector3 = base + r * Vector3(-0.09, 0.210, 0.0)
	for k in range(1, 8):
		var a: float = PI - float(k) * PI / 7.0
		var p: Vector3 = base + r * Vector3(cos(a) * 0.09, 0.210 + sin(a) * 0.086, 0.0)
		j.rod(prev, p, 0.0105, body)
		prev = p
	for sx in [-0.09, 0.09]:
		j.ball(base + r * Vector3(sx, 0.214, 0.0), Vector3(0.028, 0.026, 0.028), BRASS, r)
	j.box(base + r * Vector3(0.106, 0.178, 0.012), Vector3(0.032, 0.050, 0.006), accent, r * Basis(Vector3.FORWARD, 0.16))


# 鼓槌一对或成束：给定两端世界坐标，圆棒身 + 棒珠头 + 彩色识别环，底端精确落在承托点。
static func _stick(j, bottom: Vector3, top: Vector3, band: String) -> void:
	j.rod(bottom, top, 0.0068, MAPLE)
	var dir: Vector3 = (top - bottom).normalized()
	j.ball(top, Vector3.ONE * 0.021, PAPER)
	j.rod(top - dir * 0.042, top - dir * 0.018, 0.0076, band)


# ---------- 一、休息区：两组长椅的簇状候场物件与暖木铜饰条 ----------

static func _benches(j) -> void:
	# 长椅底座朝房间面（-Z）的胡桃木腰线与黄铜嵌条，完全贴在原底座表面（原座基 z=-53.58 / -52.327）。
	_bench_front_trim(j, -59.42, 7.14, -53.58, 5)
	_bench_front_trim(j, -46.60, 11.46, -52.327, 8)

	# A 组长椅（靠西，5 座，中心 z=-53.0，靠背前沿 z≈-52.667）：三簇，空出 3 号座作呼吸。
	# 座 0：叠毛衣
	_folded_sweater(j, Vector3(-62.306, SEAT_Y, -53.16), 0.10, FAB_TEAL, FAB_CREAM)
	# 座 1-2 接缝附近：成对靠枕 + 前方叠围巾成一景
	_pillow(j, Vector3(-60.39, SEAT_Y, -52.79), Vector3(0.40, 0.33, 0.13), FAB_BERRY, -0.11, 0.24, FAB_CREAM)
	_pillow(j, Vector3(-59.87, SEAT_Y, -52.79), Vector3(0.40, 0.33, 0.13), FAB_MUSTARD, 0.13, 0.24, FAB_BERRY)
	_folded_scarf(j, Vector3(-60.12, SEAT_Y, -53.19), -0.10, FAB_BERRY, FAB_CREAM)
	# 座 4：小包与两张节目单（中间座 3 留空）
	_handbag(j, Vector3(-56.69, SEAT_Y, -53.12), -0.22, "pa4653d", FAB_CREAM)
	_program_stack(j, Vector3(-56.22, SEAT_Y, -53.22), 0.28, RED_LAC)

	# B 组观景主窗长椅（8 座，中心 z=-51.747，靠背前沿 z≈-51.414）：
	# 只在左右两端成簇，正中 x∈[-48.8,-44.4] 全部留空，保证观景窗合影人物剪影与窗外雪灯商店街拱门的视野。
	# 左端座 0-1：奶白与莓红成对靠枕 + 前方蜜金围巾（靠枕顶 y≈6.08 < 靠背顶 6.33，不遮窗）
	_pillow(j, Vector3(-50.95, SEAT_Y, -51.52), Vector3(0.41, 0.33, 0.13), FAB_CREAM, 0.13, 0.24, FAB_TEAL)
	_pillow(j, Vector3(-50.45, SEAT_Y, -51.52), Vector3(0.40, 0.33, 0.13), FAB_BERRY, -0.10, 0.24, FAB_CREAM)
	_folded_scarf(j, Vector3(-50.70, SEAT_Y, -52.01), 0.14, FAB_MUSTARD, FAB_BERRY)
	# 右端座 6-7：叠毛衣 + 座 7 后靠枕/前包与节目单的前后层次
	_folded_sweater(j, Vector3(-43.04, SEAT_Y, -51.94), -0.09, FAB_LILAC, FAB_CREAM)
	_pillow(j, Vector3(-41.50, SEAT_Y, -51.52), Vector3(0.38, 0.32, 0.13), FAB_TEAL, -0.15, 0.24, FAB_CREAM)
	_handbag(j, Vector3(-41.74, SEAT_Y, -51.95), 0.24, "p9b523b", CREAM_LAC)
	_program_stack(j, Vector3(-41.24, SEAT_Y, -51.90), -0.30, TEAL_LAC)


static func _bench_front_trim(j, cx: float, length: float, face_z: float, seat_count: int) -> void:
	# 木条背面精确抵住座基前立面（face_z），凸出 1.2cm。
	j.box(Vector3(cx, 5.315, face_z - 0.006), Vector3(length, 0.072, 0.012), WALNUT)
	j.box(Vector3(cx, 5.342, face_z - 0.013), Vector3(length - 0.04, 0.010, 0.006), BRASS)
	for i in seat_count:
		var step: float = 1.443
		var sx: float = cx + (float(i) - float(seat_count - 1) * 0.5) * step
		j.ball(Vector3(sx, 5.308, face_z - 0.012), Vector3(0.022, 0.022, 0.010), BRASS)


# ---------- 二、选曲台：侧板/隔板饰条、耳机挂板与查看挂件 ----------

static func _selector(j) -> void:
	# 三台选曲台中心 x=-62.342/-60.433/-58.524，机身 z∈[-61.0,-59.0]，机身半宽 .9055。
	var centers: Array[float] = [-62.342, -60.433, -58.524]
	# 三台各自正面的胡桃木下裙板与铜压线（贴原机身正面 z=-59.0，底部落在 y=5.06 上方）。
	for cx in centers:
		j.box(Vector3(cx, 5.135, -58.989), Vector3(1.74, 0.15, 0.022), WALNUT)
		j.box(Vector3(cx, 5.202, -58.975), Vector3(1.68, 0.012, 0.008), BRASS)
		for sx in [-0.81, 0.81]:
			j.ball(Vector3(cx + sx, 5.135, -58.976), Vector3(0.018, 0.018, 0.008), BRASS_DARK)
	# 两端外侧暖木护板（贴机身外侧 ±.9055，内面精确贴合，不碰斜面灯板与屏幕）。
	_side_cheek(j, -62.342 - 0.9055 - 0.012, -1.0)
	_side_cheek(j, -58.524 + 0.9055 + 0.012, 1.0)
	# 两道机间黄铜嵌线隔片：宽 .024，位于 .098m 机间缝隙正中，与两侧机身各留约 .037m 间隙。
	for mx in [-61.3875, -59.4785]:
		j.box(Vector3(mx, FLOOR_Y + 0.70, -59.98), Vector3(0.024, 1.40, 2.04), WALNUT)
		j.box(Vector3(mx, FLOOR_Y + 1.406, -59.98), Vector3(0.028, 0.012, 2.02), BRASS)
		j.box(Vector3(mx, 5.78, -58.953), Vector3(0.010, 0.96, 0.008), BRASS)

	# 西墙选曲耳机挂板：x 贴西墙面 -63.7535，底高 6.26（高于 y=6.114 橡木腰线顶 6.182），顶 7.42（低于壁灯底 7.584）。
	_headphone_board(j, Vector3(-63.755, 6.84, -60.00), _wall_basis(Vector3.RIGHT))


static func _side_cheek(j, x: float, outward: float) -> void:
	j.box(Vector3(x, 5.74, -60.0), Vector3(0.024, 1.36, 1.96), OAK)
	j.box(Vector3(x, 6.428, -60.0), Vector3(0.028, 0.018, 1.92), BRASS)
	var face_x: float = x + outward * 0.012
	for py in [5.22, 6.26]:
		for pz in [-60.86, -59.14]:
			j.cyl(Vector3(face_x, py, pz), Vector3(0.020, 0.008, 0.020), BRASS_DARK, Basis(Vector3.FORWARD, PI * 0.5))


static func _headphone_board(j, origin: Vector3, wb: Basis) -> void:
	# origin 为背板背面中心所在墙面点（背板厚 .032，背面嵌入墙面 1.5mm）。
	var put := func(lp: Vector3, sz: Vector3, col: String, lr: Basis = Basis.IDENTITY) -> void:
		j.box(origin + wb * lp, sz, col, wb * lr)
	put.call(Vector3(0.0, 0.0, 0.015), Vector3(1.72, 1.16, 0.030), WALNUT)
	put.call(Vector3(0.0, 0.56, 0.031), Vector3(1.70, 0.034, 0.012), BRASS)
	put.call(Vector3(0.0, -0.56, 0.031), Vector3(1.70, 0.030, 0.012), OAK)
	for px in [-0.81, 0.81]:
		put.call(Vector3(px, 0.0, 0.031), Vector3(0.026, 1.10, 0.012), OAK)
	# 顶部一枚小雪花星铭饰
	_star(j, origin + wb * Vector3(0.0, 0.40, 0.036), 0.095, BRASS, wb, true)
	# 三副耳机挂在黄铜钩上（钩顶托住头梁内侧），底端距下腰线仍有净距。
	var shells: Array[String] = [RED_LAC, TEAL_LAC, NAVY_LAC]
	var pads: Array[String] = [FAB_CREAM, FAB_MUSTARD, FAB_BERRY]
	for i in 3:
		var lx: float = (float(i) - 1.0) * 0.50
		_headphone(j, origin, wb, lx, shells[i], pads[i])


static func _headphone(j, origin: Vector3, wb: Basis, lx: float, body_col: String, pad_col: String) -> void:
	# 头梁圆心 local (lx, .005, .095)，半径 .078；耳罩轴线沿局部 X， cushion 相对。
	var arc_c := Vector3(lx, 0.005, 0.095)
	var radius: float = 0.078
	# 黄铜挂钩（贴墙板正面 local z=.030 伸出，钩顶接触头梁内侧顶部）
	var peg_y: float = arc_c.y + radius - 0.012
	j.rod(origin + wb * Vector3(lx, peg_y, 0.028), origin + wb * Vector3(lx, peg_y, 0.104), 0.0085, BRASS)
	j.ball(origin + wb * Vector3(lx, peg_y, 0.104), Vector3.ONE * 0.020, BRASS)
	var prev: Vector3 = origin + wb * (arc_c + Vector3(-radius, 0.0, 0.0))
	for k in range(1, 11):
		var a: float = PI - float(k) * PI / 10.0
		var p: Vector3 = origin + wb * (arc_c + Vector3(cos(a) * radius, sin(a) * radius, 0.0))
		j.rod(prev, p, 0.010, IRON)
		prev = p
	var axis: Vector3 = wb * Vector3(1.0, 0.0, 0.0)
	var rot: Basis = Basis(Quaternion(Vector3.UP, axis))
	for side in [-1.0, 1.0]:
		var top_p: Vector3 = origin + wb * Vector3(lx + side * radius, arc_c.y, 0.095)
		var cup_c: Vector3 = origin + wb * Vector3(lx + side * (radius + 0.012), arc_c.y - 0.050, 0.095)
		j.rod(top_p, cup_c + Vector3(0.0, 0.020, 0.0), 0.007, BRASS)
		j.cyl(cup_c, Vector3(0.078, 0.034, 0.078), body_col, rot)
		# 内侧耳垫朝另一耳罩方向凸出（内侧面距中心 .036，不与外壳顶面共面）
		var inward: Vector3 = -axis * side
		j.oval(cup_c + inward * 0.023, Vector3(0.066, 0.026, 0.066), pad_col, rot)


# ---------- 三、练习区：鼓槌收纳柜、鼓垫鼓凳、唱片层板与耳机 ----------

static func _practice(j) -> void:
	# 1. 练习鼓 1 与 2 之间的鼓槌/打击件收纳柜：
	# 柜心世界 (-63.20, 5.06, -69.92)，局部 +Z 朝东（房内），落在 Block 4 与两只鼓雪橇脚之间的空档。
	_percussion_rack(j, Vector3(-63.20, FLOOR_Y, -69.92), PI * 0.5)

	# 2. 练习鼓 3 南侧圆凳 + 叠围巾与备用鼓槌（全部在 Block 4 内，离鼓 3 雪橇脚前沿 z=-65.55 还有 .44m 以上）。
	var stool_c := Vector3(-61.85, FLOOR_Y, -64.85)
	_stool(j, stool_c)
	_folded_scarf(j, Vector3(stool_c.x - 0.02, FLOOR_Y + 0.3975, stool_c.z - 0.02), 0.22, FAB_NAVY, FAB_CREAM)
	var top_y: float = FLOOR_Y + 0.3975 + 0.120 + 0.0068
	var sr: Basis = Basis(Vector3.UP, 0.32)
	for off in [-0.022, 0.022]:
		var c: Vector3 = Vector3(stool_c.x, top_y, stool_c.z - 0.02) + sr * Vector3(0.0, 0.0, off)
		_stick(j, c - sr * Vector3(0.15, 0.0, 0.0), c + sr * Vector3(0.15, 0.0, 0.0), RED_LAC)

	# 3. 西墙练习区黑胶展示层板（位于收纳柜正上方 y≈6.44，远低于练习区招牌 y=8.125）。
	_vinyl_ledge(j, Vector3(-63.755, 6.44, -69.92), _wall_basis(Vector3.RIGHT))


static func _stool(j, base: Vector3) -> void:
	for sx in [-0.14, 0.14]:
		for sz in [-0.14, 0.14]:
			j.cyl(base + Vector3(sx, 0.159, sz), Vector3(0.042, 0.322, 0.042), WALNUT)
	j.cyl(base + Vector3(0.0, 0.30, 0.0), Vector3(0.44, 0.06, 0.44), OAK)
	j.cyl(base + Vector3(0.0, 0.345, 0.0), Vector3(0.50, 0.03, 0.50), WALNUT)
	j.cyl(base + Vector3(0.0, 0.3975, 0.0), Vector3(0.46, 0.075, 0.46), "f479fb4")
	# 凳面中心软包扣
	j.ball(base + Vector3(0.0, 0.3975 + 0.036, 0.0), Vector3(0.035, 0.012, 0.035), "f479fb4")


static func _percussion_rack(j, base: Vector3, yaw: float) -> void:
	var r: Basis = Basis(Vector3.UP, yaw)
	var p := func(lx: float, ly: float, lz: float) -> Vector3:
		return base + r * Vector3(lx, ly, lz)
	# 四脚 + 底框（脚底落地面 5.06，向下嵌 2mm 防底面共面）
	for lx in [-0.25, 0.25]:
		for lz in [-0.19, 0.19]:
			j.box(p.call(lx, 0.04, lz), Vector3(0.05, 0.084, 0.05), WALNUT, r)
	j.soft(p.call(0.0, 0.105, 0.0), Vector3(0.62, 0.05, 0.50), WALNUT, r)
	# 柜身（y∈[.13,.55]）与顶板（顶面 y=.5925）
	j.box(p.call(0.0, 0.34, 0.0), Vector3(0.58, 0.42, 0.44), OAK, r)
	for gx in [-0.18, 0.0, 0.18]:
		j.box(p.call(gx, 0.34, 0.221), Vector3(0.010, 0.34, 0.004), WOOD_DARK, r)
	for sx in [-0.285, 0.285]:
		j.box(p.call(sx, 0.34, 0.222), Vector3(0.018, 0.40, 0.008), BRASS_DARK, r)
	# 正面黄铜铭牌与星徽（无文字）
	j.box(p.call(0.0, 0.40, 0.225), Vector3(0.22, 0.085, 0.008), BRASS, r)
	_star(j, p.call(0.0, 0.40, 0.231), 0.032, BRASS_DARK, r, false)
	j.soft(p.call(0.0, 0.57, 0.0), Vector3(0.64, 0.045, 0.54), WALNUT, r)
	var top_y: float = 0.5925

	# 左侧双格鼓槌盒（四壁 + 中央隔板 + 内衬绒底，无盖），左右两格各插 4 支鼓槌；右侧放节拍器，互不重叠。
	var caddy_cols: Array[String] = [RED_LAC, TEAL_LAC]
	var cx: float = -0.145
	var cw: float = 0.24
	var cd: float = 0.28
	var ch: float = 0.15
	var wall_t: float = 0.016
	j.box(p.call(cx, top_y + 0.010, 0.0), Vector3(cw, 0.020, cd), WALNUT, r)
	j.box(p.call(cx, top_y + 0.022, 0.0), Vector3(cw - wall_t * 2.0, 0.008, cd - wall_t * 2.0), FAB_NAVY, r)
	for sx in [-1.0, 1.0]:
		j.box(p.call(cx + sx * (cw * 0.5 - wall_t * 0.5), top_y + ch * 0.5, 0.0), Vector3(wall_t, ch, cd), caddy_cols[0], r)
		j.box(p.call(cx, top_y + ch * 0.5, sx * (cd * 0.5 - wall_t * 0.5)), Vector3(cw - wall_t * 2.0, ch, wall_t), caddy_cols[1], r)
	j.box(p.call(cx, top_y + ch * 0.5, 0.0), Vector3(cw - wall_t * 2.0, ch, 0.012), OAK, r)
	# 盒心沿局部 Z=0 分前后两格（中隔板沿局部 X 贯通）：前后格心 local z=±.062，各排 4 支鼓槌。
	for slot in 2:
		var slot_z: float = -0.062 if slot == 0 else 0.062
		for k in 4:
			var ix: float = -0.066 + k * 0.044
			var bot: Vector3 = p.call(cx + ix, top_y + 0.024, slot_z + (0.010 if k % 2 == 0 else -0.010))
			var tip: Vector3 = p.call(cx + ix * 1.12, top_y + ch + 0.20, slot_z * 1.15)
			_stick(j, bot, tip, caddy_cols[slot])

	# 柜面右侧节拍器：四层退台木身 + 黑色面板 + 铜摆杆（与鼓槌盒净距约 .115m）。
	_metronome(j, p.call(0.165, top_y, -0.02), r)

	# 侧面黄铜挂钩挂一只铃鼓（铃鼓挂在挂钩杆上，内侧顶缘贴着钩顶）。
	var side_x: float = 0.29
	j.rod(p.call(side_x - 0.01, 0.418, 0.0), p.call(side_x + 0.12, 0.418, 0.0), 0.0085, BRASS)
	j.ball(p.call(side_x + 0.12, 0.418, 0.0), Vector3.ONE * 0.020, BRASS)
	var ring_c_local := Vector3(0.372, 0.337, 0.0)
	var rr: float = 0.104
	for i in 16:
		var a: float = i * TAU / 16.0
		var seg_local: Vector3 = ring_c_local + Vector3(0.0, cos(a) * rr, sin(a) * rr)
		var seg_rot: Basis = r * Basis(Vector3.RIGHT, a)
		j.box(base + r * seg_local, Vector3(0.024, 0.028, 0.046), MAPLE, seg_rot)
		if i % 2 == 0:
			var jingle_local: Vector3 = ring_c_local + Vector3(-0.015, cos(a) * rr, sin(a) * rr)
			j.cyl(base + r * jingle_local, Vector3(0.034, 0.005, 0.034), BRASS, Basis(Quaternion(Vector3.UP, r * Vector3.RIGHT)))


static func _metronome(j, base: Vector3, r: Basis) -> void:
	# 底面 local y=0 精确落在柜顶，阶梯木身向上收窄。
	var widths: Array[float] = [0.15, 0.13, 0.11, 0.09]
	for i in 4:
		var h: float = 0.062
		var w: float = widths[i]
		var d: float = 0.125 - i * 0.012
		j.box(base + r * Vector3(0.0, h * (i + 0.5), 0.0), Vector3(w, h, d), WALNUT, r)
		j.box(base + r * Vector3(0.0, h * (i + 0.5), d * 0.5 + 0.002), Vector3(w * 0.74, h * 0.92, 0.004), IRON, r)
	# 摆轴座与偏向一侧的铜摆杆、摆锤
	j.cyl(base + r * Vector3(0.0, 0.035, 0.068), Vector3(0.020, 0.012, 0.020), BRASS, r * Basis(Vector3.RIGHT, PI * 0.5))
	var p0: Vector3 = base + r * Vector3(0.0, 0.035, 0.074)
	var p1: Vector3 = base + r * Vector3(0.055, 0.225, 0.050)
	j.rod(p0, p1, 0.0038, BRASS)
	j.box(base + r * Vector3(0.033, 0.135, 0.061), Vector3(0.024, 0.024, 0.012), BRASS_DARK, r * Basis(Vector3.FORWARD, -0.28))
	j.box(base + r * Vector3(0.0, 0.248, -0.006), Vector3(0.088, 0.012, 0.078), BRASS, r)


static func _vinyl_ledge(j, origin: Vector3, wb: Basis) -> void:
	# 层板宽 1.36（沿墙），深 .28，厚 .045；中心 local y=0，顶面 local y=.0225。
	j.box(origin + wb * Vector3(0.0, 0.0, 0.14), Vector3(1.36, 0.045, 0.28), OAK, wb)
	# 后挡条（贴墙侧）承托唱片背：背面 local z=.055
	j.box(origin + wb * Vector3(0.0, 0.0225 + 0.06, 0.064), Vector3(1.28, 0.12, 0.018), WALNUT, wb)
	# 前缘细铜挡边
	j.box(origin + wb * Vector3(0.0, 0.0225 + 0.007, 0.274), Vector3(1.30, 0.014, 0.010), BRASS, wb)
	for bx in [-0.48, 0.48]:
		j.box(origin + wb * Vector3(bx, -0.07, 0.008), Vector3(0.036, 0.11, 0.012), BRASS_DARK, wb)
		j.rod(origin + wb * Vector3(bx, -0.115, 0.012), origin + wb * Vector3(bx, -0.018, 0.21), 0.0075, BRASS)
	# 四张竖立 LP 唱片封套，背面贴着后挡条（后挡条前表面 local z=.073），底面坐在板顶 y=.0225。
	var cols: Array[String] = [RED_LAC, CREAM_LAC, TEAL_LAC, NAVY_LAC]
	var arts: Array[String] = [FAB_CREAM, RED_LAC, FAB_MUSTARD, "pe4b538"]
	for i in 4:
		var lx: float = (float(i) - 1.5) * 0.305
		var thick: float = 0.012
		var h: float = 0.285
		# 背面 local z = .073 -> 中心 z = .073 + .006
		var c: Vector3 = origin + wb * Vector3(lx, 0.0225 + h * 0.5, 0.073 + thick * 0.5)
		j.box(c, Vector3(h, h, thick), cols[i], wb)
		var art_rot: Basis = wb
		# 封面内框色块与金色小星（凸出封面前面 2mm，背面嵌入 2mm）
		j.box(c + wb * Vector3(0.0, 0.0, thick * 0.5 + 0.001), Vector3(h * 0.78, h * 0.72, 0.004), arts[i], art_rot)
		_star(j, c + wb * Vector3(0.0, 0.01, thick * 0.5 + 0.004), 0.058, BRASS if i != 0 else CREAM_LAC, wb, i % 2 == 1)


# ---------- 四、上台区：舞台两侧乐器支架、鼓槌收纳、铜饰条与台口灯饰 ----------

static func _stage(j) -> void:
	# 左鼓外侧条带 x∈[-53.1,-52.605]（Block 9 内，避开雪橇脚 x≥-52.61 与翼板 x≥-52.605）：
	# 电贝斯立式支架 + 吊镲三脚架。
	_bass_on_stand(j, Vector3(-52.88, FLOOR_Y, -66.45), 0.34)
	_cymbal_stand(j, Vector3(-52.87, FLOOR_Y, -67.95), 1.50, 0.215)

	# 右鼓外侧条带 x∈[-45.395,-44.9]（Block 10 内）：军鼓三脚架（上搁一对鼓槌）与舞台话筒架。
	_snare_on_stand(j, Vector3(-45.14, FLOOR_Y, -67.95))
	_mic_stand(j, Vector3(-45.16, FLOOR_Y, -66.45), Vector3(0.10, 0.10, 0.31), 1.24)

	# 四只大鼓雪橇脚顶面的黄铜包角铆片（雪橇顶 y=5.266，位于 Block 9/10 内）。
	for sx in [-52.0, -50.96, -47.04, -46.0]:
		for sz in [-67.45, -66.35]:
			j.box(Vector3(sx, 5.2675, sz), Vector3(0.16, 0.007, 0.09), BRASS)
			for dx in [-0.055, 0.055]:
				j.ball(Vector3(sx + dx, 5.272, sz), Vector3(0.014, 0.008, 0.014), BRASS_DARK)

	# 两座鼓台雨棚底面：前沿花灯饰带（吊在 z=-67.50，位于金侧条与雪花星前方约 5cm，不碰金条顶 7.988 与雪花星）与两端金星挂饰。
	for cx in [-51.48, -46.52]:
		var z_wire: float = -67.50
		for hx in [cx - 1.14, cx + 1.14]:
			# 雨棚底 L 形黄铜挑臂：横臂贴雨棚底 y=8.0005（z 自 -67.565 到 -67.50），竖吊杆落到灯线支点 7.955。
			j.rod(Vector3(hx, 8.002, -67.565), Vector3(hx, 8.002, z_wire), 0.0055, BRASS)
			j.rod(Vector3(hx, 8.003, z_wire), Vector3(hx, 7.952, z_wire), 0.005, BRASS)
			j.cyl(Vector3(hx, 8.002, -67.562), Vector3(0.020, 0.008, 0.020), BRASS_DARK)
		_swag(j, Vector3(cx - 1.14, 7.955, z_wire), Vector3(cx + 1.14, 7.955, z_wire), 0.045, 9)
		# 两端下垂小金星（吊杆顶端接雨棚底面，z=-67.58 在雨棚底投影内）
		for side in [-1.0, 1.0]:
			var sx: float = cx + side * 1.21
			j.rod(Vector3(sx, 8.004, -67.58), Vector3(sx, 7.83, -67.58), 0.004, BRASS)
			_star(j, Vector3(sx, 7.755, -67.58), 0.078, BRASS if side < 0.0 else GLOW_GOLD, Basis.IDENTITY, false)


static func _tripod(j, base: Vector3, hub_y: float, spread: float, phase: float = 0.0) -> void:
	for i in 3:
		var a: float = phase + i * TAU / 3.0
		var foot: Vector3 = base + Vector3(cos(a) * spread, 0.010, sin(a) * spread)
		var hub: Vector3 = base + Vector3(0.0, hub_y, 0.0)
		j.ball(foot, Vector3(0.026, 0.022, 0.026), IRON)
		j.rod(foot, hub, 0.0085, STEEL)
	j.cyl(base + Vector3(0.0, hub_y, 0.0), Vector3(0.034, 0.055, 0.034), IRON)


static func _bass_on_stand(j, base: Vector3, yaw: float) -> void:
	var r: Basis = Basis(Vector3.UP, yaw)
	var p := func(lx: float, ly: float, lz: float) -> Vector3:
		return base + r * Vector3(lx, ly, lz)
	# 支架三脚 + 立管（立管在琴身后 lz=-.055）
	_tripod(j, base, 0.26, 0.145, 0.3)
	# 后支脚额外向后的斜撑（三点外再收稳）
	j.cyl(p.call(0.0, 0.52, -0.055), Vector3(0.022, 0.54, 0.022), IRON, r)
	j.cyl(p.call(0.0, 1.08, -0.055), Vector3(0.028, 0.032, 0.028), BRASS_DARK, r)
	# 底部 U 形托叉托住琴身底缘（琴身底 y≈.112，托叉垫在 y=.108）
	for sx in [-0.075, 0.075]:
		j.rod(p.call(0.0, 0.24, -0.05), p.call(sx, 0.112, 0.035), 0.009, IRON)
		j.ball(p.call(sx, 0.112, 0.04), Vector3(0.024, 0.020, 0.030), FAB_NAVY, r)
	# 琴身：双圆上下 bout 错位琴体（电贝斯轮廓），底缘最低点落在托叉上。
	# 下 bout 椭圆高 .32 中心 y=.28 -> 底 y=.12（底弧略沉 8mm 进软托垫，接触自然）。
	j.oval(p.call(0.0, 0.285, 0.0), Vector3(0.34, 0.33, 0.11), TEAL_LAC, r)
	j.oval(p.call(0.028, 0.49, 0.0), Vector3(0.25, 0.24, 0.104), TEAL_LAC, r)
	# 奶油护板与琴桥
	j.soft(p.call(-0.012, 0.39, 0.054), Vector3(0.17, 0.23, 0.012), CREAM_LAC, r)
	j.box(p.call(0.0, 0.235, 0.064), Vector3(0.105, 0.032, 0.024), BRASS, r)
	# 枫木琴颈 + 深色指板 + 琴头（琴颈从 y=.56 到 1.12，嵌入上 bout）
	j.box(p.call(0.0, 0.84, -0.004), Vector3(0.048, 0.58, 0.030), MAPLE, r)
	j.box(p.call(0.0, 0.85, 0.013), Vector3(0.044, 0.56, 0.008), WALNUT, r)
	for k in 11:
		j.box(p.call(0.0, 0.60 + k * 0.045, 0.018), Vector3(0.042, 0.003, 0.003), BRASS, r)
	j.box(p.call(0.012, 1.18, -0.006), Vector3(0.068, 0.13, 0.026), RED_LAC, r * Basis(Vector3.FORWARD, -0.08))
	# 4 个黄铜旋钮与 4 根琴弦（弦从琴桥连到上弦枕，两端嵌入五金件）
	for k in 4:
		var sy: float = 1.14 + (k % 2) * 0.045
		var sx: float = (0.042 if k < 2 else -0.018)
		j.rod(p.call(sx, sy, -0.006), p.call(sx + (0.028 if k < 2 else -0.028), sy, -0.006), 0.004, BRASS)
		j.oval(p.call(sx + (0.032 if k < 2 else -0.032), sy, -0.006), Vector3(0.014, 0.022, 0.022), BRASS, r)
		var sx_off: float = -0.0165 + k * 0.011
		j.rod(p.call(sx_off, 0.24, 0.077), p.call(sx_off * 0.85, 1.12, 0.020), 0.0014, STEEL)


static func _cymbal_stand(j, base: Vector3, height: float, radius: float) -> void:
	_tripod(j, base, 0.42, 0.145, 0.2)
	j.cyl(base + Vector3(0.0, 0.55, 0.0), Vector3(0.022, 0.30, 0.022), BRASS)
	j.rod(base + Vector3(0.0, 0.55, 0.0), base + Vector3(0.0, height - 0.01, 0.0), 0.009, STEEL)
	var tilt: Basis = Basis(Vector3.RIGHT, 0.11) * Basis(Vector3.BACK, 0.05)
	var c: Vector3 = base + Vector3(0.0, height, 0.0)
	j.cyl(c, Vector3(radius * 2.0, 0.013, radius * 2.0), BRASS, tilt)
	# 镲帽与毛毡垫（沿镲面法线叠放）
	j.cyl(c + tilt * Vector3(0.0, 0.009, 0.0), Vector3(radius * 0.62, 0.010, radius * 0.62), BRASS_DARK, tilt)
	j.ball(c + tilt * Vector3(0.0, 0.018, 0.0), Vector3(radius * 0.26, 0.020, radius * 0.26), IRON, tilt)


static func _snare_on_stand(j, base: Vector3) -> void:
	_tripod(j, base, 0.46, 0.14, 0.5)
	j.cyl(base + Vector3(0.0, 0.58, 0.0), Vector3(0.020, 0.26, 0.020), STEEL)
	# 三爪鼓篮托住军鼓底沿
	for i in 3:
		var a: float = i * TAU / 3.0 + 0.4
		j.rod(base + Vector3(0.0, 0.65, 0.0), base + Vector3(cos(a) * 0.185, 0.715, sin(a) * 0.185), 0.0065, IRON)
	# 鼓腔与实心圆片鼓圈按高度阶梯叠放（顶面高度互不相同，无同心圆柱共面/遮挡）：
	# 腔顶 .855，上铜圈顶 .864，奶油鼓皮底贴铜圈顶、顶面 .870。
	j.cyl(base + Vector3(0.0, 0.785, 0.0), Vector3(0.38, 0.14, 0.38), RED_LAC)
	j.cyl(base + Vector3(0.0, 0.722, 0.0), Vector3(0.396, 0.024, 0.396), BRASS)
	j.cyl(base + Vector3(0.0, 0.852, 0.0), Vector3(0.396, 0.024, 0.396), BRASS)
	j.cyl(base + Vector3(0.0, 0.867, 0.0), Vector3(0.372, 0.006, 0.372), PAPER)
	# 8 颗鼓耳（位于上下鼓圈之间，不碰鼓圈）
	for i in 8:
		var a: float = i * TAU / 8.0
		var pos: Vector3 = base + Vector3(cos(a) * 0.191, 0.79, sin(a) * 0.191)
		j.box(pos, Vector3(0.020, 0.095, 0.020), BRASS_DARK, Basis(Vector3.UP, -a))
	# 鼓面上平放一对鼓槌（棒心高 = 鼓面顶 + 棒半径，底缘恰好贴鼓面）
	var head_top: float = 0.870
	for off in [-0.026, 0.026]:
		var sr: Basis = Basis(Vector3.UP, 0.24 + off * 3.0)
		var c: Vector3 = base + Vector3(0.0, head_top + 0.0068, off)
		_stick(j, c - sr * Vector3(0.115, 0.0, 0.0), c + sr * Vector3(0.115, 0.0, 0.0), TEAL_LAC)


static func _mic_stand(j, base: Vector3, boom: Vector3, pole_height: float) -> void:
	# 圆形铸铁底盘底面嵌地 2mm，铜圈装饰与立柱套筒。
	j.cyl(base + Vector3(0.0, 0.011, 0.0), Vector3(0.27, 0.026, 0.27), IRON)
	j.cyl(base + Vector3(0.0, 0.025, 0.0), Vector3(0.24, 0.006, 0.24), BRASS_DARK)
	j.cyl(base + Vector3(0.0, 0.06, 0.0), Vector3(0.05, 0.06, 0.05), BRASS)
	var top: Vector3 = base + Vector3(0.0, pole_height, 0.0)
	j.rod(base + Vector3(0.0, 0.08, 0.0), top, 0.0105, STEEL)
	j.cyl(top, Vector3(0.030, 0.036, 0.030), BRASS)
	# 横杆与平衡尾锤
	var end: Vector3 = top + boom
	var tail: Vector3 = top - boom.normalized() * 0.11
	j.rod(tail, end, 0.0075, IRON)
	j.cyl(tail, Vector3(0.032, 0.036, 0.032), IRON, Basis(Quaternion(Vector3.UP, boom.normalized())))
	# 话筒夹与话筒身、金属网头
	var mdir: Vector3 = (boom.normalized() * 0.65 + Vector3(0.0, 0.25, 0.35)).normalized()
	var mrot: Basis = Basis(Quaternion(Vector3.UP, mdir))
	j.cyl(end, Vector3(0.028, 0.035, 0.028), IRON, mrot)
	j.rod(end, end + mdir * 0.12, 0.020, NAVY_LAC)
	j.cyl(end + mdir * 0.128, Vector3(0.046, 0.048, 0.046), BRASS, mrot)


# ---------- 五、西墙有节奏的灯串（练习区至选曲区一条连续视觉动线） ----------

static func _wall_lights(j) -> void:
	# 西墙墙面 x=-63.7535；挂点选在壁灯之间，灯线与灯泡位于 x=-63.69 平面（在墙面以东、壁灯背面以西，互不穿插）。
	var zs: Array[float] = [-72.40, -69.90, -67.40, -64.90, -62.40, -59.90, -58.30]
	for z in zs:
		j.cyl(Vector3(-63.749, 7.50, z), Vector3(0.028, 0.012, 0.028), BRASS_DARK, Basis(Vector3.FORWARD, PI * 0.5))
		j.rod(Vector3(-63.755, 7.50, z), Vector3(-63.685, 7.50, z), 0.006, BRASS)
		j.ball(Vector3(-63.685, 7.50, z), Vector3.ONE * 0.016, BRASS)
	for i in range(zs.size() - 1):
		var a: Vector3 = Vector3(-63.69, 7.50, zs[i])
		var b: Vector3 = Vector3(-63.69, 7.50, zs[i + 1])
		var len_z: float = absf(b.z - a.z)
		var bulbs: int = clampi(int(round(len_z / 0.23)), 7, 11)
		_swag(j, a, b, 0.17, bulbs)
