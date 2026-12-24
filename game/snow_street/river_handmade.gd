extends RefCounted
## 沿河两岸 10 栋住宅的立体生活细部（纯模型，只往调用方选好的街景层节点合批）。
## 坐标来源（docs/圣诞小屋/街区外景/邻里庭院.js）：
##   - riverCurve06(z)：第 3-11 行，河道中心 cx 与半宽 hw 公式原样复算。
##   - RIVER_HOUSES06：第 252-255 行，10 户 (z, side, wallCol, roofCol)，前 5 户西岸、后 5 户东岸。
##   - riverHouse06：第 256-311 行，hx = cx + side*(hw+3.8) + side*2.6，w=6.2、d=5.2、eave=3.6、gh=1.9。
## 局部坐标：b.place(hx, z, -side*PI*0.5)，+Z 朝河（同 JS 的 +v），u 同 JS 的 u。
##   - 前墙外表面 v=2.60；三扇暖窗中心 u=-1.75/0/1.75、y=1.62（原侧框到 u_c±0.61、窗台到 ±0.62，既有窗台雪 y 0.87..0.93 到 ±0.66，
##     本文件加深侧线收在 u_c±[0.635,0.675]、y 0.94..2.30，檐帽 y 2.335..2.445 在窗楣 2.31 以上）；
##     窗间自由窄壁净宽 u∈[0.675,1.075]（或负侧对称）；阁楼小窗 u∈[-0.55,0.55]、y∈[3.44,4.40]；门廊灯在 (0, 2.14, 3.16)。
##   - 临河木平台顶面 y=0.31，范围 u∈[-2.95,2.95]、v∈[2.605,3.555]；立柱 u=±2.65、v=3.42，
##     扶手在 u=±2.65、y 0.78..0.89。落地物全部落在 y=0.31 且收在平台内，不碰扶手、立柱与窗面。
## 雪件统一用 s 前缀（TAG 27），木 w、漆木 p、织 f、金属 m、釉 g；全部尺寸为正、无 # 色值。


static func build(b) -> void:
	var I: Basis = Basis.IDENTITY
	var W_DARK: String = "w5c4036"
	var W_WALNUT: String = "w4c3632"
	var W_CEDAR: String = "w7b5238"
	var W_PINE: String = "wa87150"
	var W_HONEY: String = "wc8944a"
	var W_ROPE: String = "wcbb28c"
	var IRON: String = "m3a4048"
	var BRASS: String = "mc89a4e"
	var COPPER: String = "mbf7a52"
	var ZINC: String = "m788898"
	var SNOW: String = "sf3f8ff"
	var SNOW_SOFT: String = "se7f1fd"
	var PINE_GREEN: String = "p2d5b48"
	var PINE_DEEP: String = "p1f4a3c"
	var BERRY: String = "fb83b4a"
	var CREAM: String = "ff4ebd0"
	var TERRA: String = "gc46f38"

	# 5-9 段圆棒弧线。plane：0 为 XY 平面，1 为 YZ 平面，2 为 XZ 平面。
	var arc := func(center: Vector3, rx: float, ry: float, a0: float, a1: float, segs: int, radius: float, col: String, plane: int) -> void:
		var pts: Array[Vector3] = []
		for k: int in segs + 1:
			var t: float = a0 + (a1 - a0) * float(k) / float(segs)
			var c: float = cos(t)
			var s: float = sin(t)
			if plane == 0:
				pts.append(center + Vector3(c * rx, s * ry, 0.0))
			elif plane == 1:
				pts.append(center + Vector3(0.0, s * ry, c * rx))
			else:
				pts.append(center + Vector3(c * rx, 0.0, s * ry))
		for k: int in segs:
			b.rod(pts[k], pts[k + 1], radius, col)

	# 竖直圆环（雪鞋框、马蹄铁外圈、线圈等），可给绕 Z 的整体倾角。
	var ring_yz := func(center: Vector3, r: float, yaw: float, tilt_z: float, segs: int, radius: float, col: String) -> void:
		var rot: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt_z)
		var prev: Vector3 = center + rot * Vector3(0.0, r, 0.0)
		for k: int in segs:
			var a: float = TAU * float(k + 1) / float(segs)
			var nxt: Vector3 = center + rot * Vector3(cos(a) * r, sin(a) * r, 0.0)
			b.rod(prev, nxt, radius, col)
			prev = nxt

	# 百叶窗（贴墙折起的一片）：背板、4 道斜百叶、2 条铁合页、顶沿薄雪，共 8 件。
	var shutter_leaf := func(u: float, y: float, col: String) -> void:
		b.box(Vector3(u, y, 2.62), Vector3(0.36, 1.08, 0.04), col)
		var slat_rot: Basis = Basis(Vector3.RIGHT, 0.42)
		for k: int in 4:
			b.box(Vector3(u, y - 0.33 + float(k) * 0.22, 2.655), Vector3(0.30, 0.022, 0.052), col, slat_rot)
		for d: float in [-0.36, 0.36]:
			b.box(Vector3(u, y + d, 2.666), Vector3(0.28, 0.035, 0.018), IRON)
		b.soft(Vector3(u, y + 0.555, 2.635), Vector3(0.35, 0.035, 0.055), SNOW)

	# 窗台下的冬青种植箱：全部收在 y<=0.80，低于既有窗台雪下缘 0.82，不遮玻璃。
	var flower_box := func(u: float, pot_paint: String) -> void:
		b.box(Vector3(u, 0.67, 2.735), Vector3(1.12, 0.19, 0.23), W_CEDAR)
		b.box(Vector3(u, 0.765, 2.735), Vector3(1.16, 0.03, 0.25), W_DARK)
		for dx: float in [-0.36, 0.36]:
			b.box(Vector3(u + dx, 0.545, 2.645), Vector3(0.05, 0.09, 0.09), IRON)
		for k: int in 3:
			var gx: float = u - 0.34 + float(k) * 0.34
			b.ball(Vector3(gx, 0.795, 2.75), Vector3(0.32, 0.12, 0.20), PINE_GREEN if k != 1 else PINE_DEEP)
		b.soft(Vector3(u - 0.22, 0.838, 2.75), Vector3(0.34, 0.035, 0.15), SNOW_SOFT)
		for dx: float in [-0.44, -0.12, 0.18, 0.42]:
			b.ball(Vector3(u + dx, 0.795, 2.845), Vector3(0.04, 0.04, 0.04), BERRY)
		b.box(Vector3(u, 0.675, 2.855), Vector3(0.24, 0.05, 0.012), pot_paint)

	# 木桶：桶身、上下铁箍、桶盖与盖顶薄雪（5 件），pos 为桶底中心。
	var barrel := func(pos: Vector3, r: float, h: float, wood: String) -> void:
		b.cyl(pos + Vector3(0.0, h * 0.5, 0.0), Vector3(r * 2.0, h, r * 2.0), wood)
		for t: float in [0.2, 0.8]:
			b.cyl(pos + Vector3(0.0, h * t, 0.0), Vector3(r * 2.08, h * 0.11, r * 2.08), IRON)
		b.cyl(pos + Vector3(0.0, h + 0.012, 0.0), Vector3(r * 1.84, 0.024, r * 1.84), W_HONEY)
		b.soft(pos + Vector3(0.02, h + 0.033, 0.01), Vector3(r * 1.4, 0.028, r * 1.35), SNOW)

	# 带绳鱼篓：上下收口椭圆篓身、3 道篾箍、篓盖、5 段拱形提绳与盖顶薄雪（11 件），pos 为篓底中心。
	var creel := func(pos: Vector3, yaw: float, w: float, h: float, weave: String) -> void:
		var rot: Basis = Basis(Vector3.UP, yaw)
		b.cyl(pos + Vector3(0.0, h * 0.45, 0.0), Vector3(w, h * 0.86, w * 0.78), weave, rot)
		for t: float in [0.14, 0.46, 0.78]:
			b.cyl(pos + Vector3(0.0, h * t, 0.0), Vector3(w * 1.04, 0.022, w * 0.82), W_DARK, rot)
		b.cyl(pos + Vector3(0.0, h * 0.91, 0.0), Vector3(w * 0.92, 0.045, w * 0.72), W_HONEY, rot)
		# 提绳在篓身正上方拱起。
		var c: Vector3 = pos + Vector3(0.0, h * 0.94, 0.0)
		var p0: Vector3 = c + rot * Vector3(-w * 0.42, 0.0, 0.0)
		var p1: Vector3 = c + rot * Vector3(-w * 0.24, h * 0.42, 0.0)
		var p2: Vector3 = c + rot * Vector3(w * 0.24, h * 0.42, 0.0)
		var p3: Vector3 = c + rot * Vector3(w * 0.42, 0.0, 0.0)
		b.rod(p0, p1, 0.012, W_ROPE)
		b.rod(p1, c + Vector3(0.0, h * 0.52, 0.0), 0.012, W_ROPE)
		b.rod(c + Vector3(0.0, h * 0.52, 0.0), p2, 0.012, W_ROPE)
		b.rod(p2, p3, 0.012, W_ROPE)
		b.soft(pos + Vector3(-w * 0.08, h * 0.955, 0.0), Vector3(w * 0.5, 0.028, w * 0.42), SNOW)

	# 藤篮（含边框与拱把），pos 为篮底中心；篮身 4 面薄壁 + 底 + 上下沿共 7 件加拱把 5 段。
	var basket := func(pos: Vector3, w: float, h: float, d: float, yaw: float, weave: String) -> void:
		var rot: Basis = Basis(Vector3.UP, yaw)
		b.box(pos + Vector3(0.0, h * 0.5, d * 0.44), Vector3(w, h, d * 0.12), weave, rot)
		b.box(pos + Vector3(0.0, h * 0.5, -d * 0.44), Vector3(w, h, d * 0.12), weave, rot)
		b.box(pos + Vector3(w * 0.46, h * 0.5, 0.0), Vector3(w * 0.08, h, d * 0.8), weave, rot)
		b.box(pos + Vector3(-w * 0.46, h * 0.5, 0.0), Vector3(w * 0.08, h, d * 0.8), weave, rot)
		b.box(pos + Vector3(0.0, h * 0.06, 0.0), Vector3(w * 0.92, h * 0.12, d * 0.88), W_DARK, rot)
		b.box(pos + Vector3(0.0, h, 0.0), Vector3(w * 1.04, 0.035, d * 1.04), W_CEDAR, rot)
		b.box(pos + Vector3(0.0, h * 0.72, d * 0.505), Vector3(w * 0.94, 0.022, 0.012), W_DARK, rot)
		var c: Vector3 = pos + Vector3(0.0, h, 0.0)
		var p_l: Vector3 = c + rot * Vector3(-w * 0.44, 0.0, 0.0)
		var p_r: Vector3 = c + rot * Vector3(w * 0.44, 0.0, 0.0)
		var arch_c: Vector3 = c + Vector3(0.0, h * 0.78, 0.0)
		b.rod(p_l, c + rot * Vector3(-w * 0.32, h * 0.6, 0.0), 0.013, W_ROPE)
		b.rod(c + rot * Vector3(-w * 0.32, h * 0.6, 0.0), arch_c, 0.013, W_ROPE)
		b.rod(arch_c, c + rot * Vector3(w * 0.32, h * 0.6, 0.0), 0.013, W_ROPE)
		b.rod(c + rot * Vector3(w * 0.32, h * 0.6, 0.0), p_r, 0.013, W_ROPE)
		b.rod(c + rot * Vector3(-w * 0.05, h * 0.78, 0.0), c + rot * Vector3(w * 0.05, h * 0.78, 0.0), 0.016, W_ROPE)

	# 陶罐：罐腹、罐颈、盖（或布盖）与扎绳圈，pos 为罐底中心。
	var pot := func(pos: Vector3, r: float, h: float, glaze: String, lid: String, cloth: bool) -> void:
		b.ball(pos + Vector3(0.0, h * 0.44, 0.0), Vector3(r * 2.0, h * 0.88, r * 2.0), glaze)
		b.cyl(pos + Vector3(0.0, h * 0.84, 0.0), Vector3(r * 1.18, h * 0.20, r * 1.18), glaze)
		if cloth:
			b.soft(pos + Vector3(0.0, h * 0.95, 0.0), Vector3(r * 1.55, 0.04, r * 1.55), lid)
			b.cyl(pos + Vector3(0.0, h * 0.90, 0.0), Vector3(r * 1.32, 0.022, r * 1.32), W_ROPE)
		else:
			b.cyl(pos + Vector3(0.0, h * 0.96, 0.0), Vector3(r * 1.30, 0.036, r * 1.30), lid)
			b.ball(pos + Vector3(0.0, h * 1.02, 0.0), Vector3(0.05, 0.04, 0.05), lid)

	# 包装礼盒：盒身 + 十字缎带 + 顶结，center 为中心。
	var gift := func(center: Vector3, size: Vector3, wrap: String, ribbon: String, yaw: float) -> void:
		var rot: Basis = Basis(Vector3.UP, yaw)
		b.soft(center, size, wrap, rot)
		b.box(center + Vector3(0.0, 0.0, 0.0), Vector3(size.x * 1.03, size.y * 1.03, 0.024), ribbon, rot)
		b.box(center, Vector3(0.024, size.y * 1.03, size.z * 1.03), ribbon, rot)
		b.ball(center + Vector3(0.0, size.y * 0.54, 0.0), Vector3(0.07, 0.04, 0.05), ribbon, rot)

	# 小木凳（坐板 + 4 腿，5 件），返回坐板顶面高度供摆放物件。
	var stool := func(pos: Vector3, w: float, h: float, d: float) -> float:
		b.box(pos + Vector3(0.0, h - 0.02, 0.0), Vector3(w, 0.04, d), W_CEDAR)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				b.box(pos + Vector3(sx * (w * 0.38), (h - 0.04) * 0.5, sz * (d * 0.36)), Vector3(0.04, h - 0.04, 0.04), W_DARK)
		return pos.y + h

	# 包裹绳箍（绕 X 轴一圈 8 段，捆柴束用）。
	var bundle_tie := func(center: Vector3, ry: float, rz: float, col: String) -> void:
		arc.call(center, rz, ry, 0.0, TAU, 8, 0.011, col, 1)

	# 10 户参数（z, side, 百叶布局 0左/1右/2中, 主题编号, 墙色, 顶色, 百叶漆色）：
	# z 与 side 逐行取自邻里庭院.js 第 252-255 行 RIVER_HOUSES06（墙顶色留给主会话核对，本文件不改墙顶）。
	var houses: Array[Dictionary] = [
		{"z": -64.0, "side": -1.0, "layout": 1, "theme": 0, "shut": "p5b7d6c"},
		{"z": -32.0, "side": -1.0, "layout": 0, "theme": 1, "shut": "pc89345"},
		{"z": -21.5, "side": -1.0, "layout": 2, "theme": 2, "shut": "p4a6b8c"},
		{"z": 46.0, "side": -1.0, "layout": 1, "theme": 3, "shut": "pa84539"},
		{"z": 58.0, "side": -1.0, "layout": 0, "theme": 4, "shut": "p3c7264"},
		{"z": -61.0, "side": 1.0, "layout": 2, "theme": 5, "shut": "p6c8ba8"},
		{"z": -34.0, "side": 1.0, "layout": 1, "theme": 6, "shut": "p7c4d68"},
		{"z": -23.0, "side": 1.0, "layout": 0, "theme": 7, "shut": "p8e3f44"},
		{"z": 44.0, "side": 1.0, "layout": 2, "theme": 8, "shut": "p446b58"},
		{"z": 56.0, "side": 1.0, "layout": 1, "theme": 9, "shut": "pc06a4c"},
	]

	for idx: int in houses.size():
		var spec: Dictionary = houses[idx]
		var z: float = spec["z"]
		var side: float = spec["side"]
		var layout: int = spec["layout"]
		var theme: int = spec["theme"]
		var shut_col: String = spec["shut"]
		# 邻里庭院.js 第 3-11 行 riverCurve06(z) 与第 257 行 hx=facadeX+side*2.6 的精确复算。
		var u1: float = (z - 26.8) / 11.5
		var u2: float = (z + 4.0) / 10.0
		var free_v: float = 1.0 - maxf(exp(-u1 * u1), exp(-u2 * u2))
		var cx: float = 83.2 + free_v * (4.4 * sin(z * 0.049 + 0.6) + 2.2 * sin(z * 0.108 - 1.1) + 1.2 * sin(z * 0.019))
		var hw: float = 7.8
		if z < -4.0:
			var t1: float = clampf((-4.0 - z) / 112.0, 0.0, 1.0)
			hw = 7.8 - 4.6 * (t1 * t1 * (3.0 - 2.0 * t1)) + free_v * 0.4 * sin(z * 0.11)
		elif z > 26.8:
			var t2: float = clampf((z - 26.8) / 108.0, 0.0, 1.0)
			hw = 7.8 - 3.8 * (t2 * t2 * (3.0 - 2.0 * t2)) + free_v * 0.4 * sin(z * 0.11 + 2.0)
		var hx: float = cx + side * (hw + 3.8 + 2.6)
		b.place(hx, z, -side * PI * 0.5)

		# ---- 一、窗框深度与窗台冬青（全部窗面保持通透） ----
		var win_u: Array[float] = [-1.75, 0.0, 1.75]
		for u: float in win_u:
			# 外挑檐帽与薄雪（在既有窗楣 y<=2.31 上方），两侧外压线凸出墙面（u_c±0.635，避开原框 0.61）。
			b.box(Vector3(u, 2.37, 2.71), Vector3(1.50, 0.07, 0.22), W_DARK)
			b.soft(Vector3(u, 2.425, 2.71), Vector3(1.46, 0.04, 0.19), SNOW)
			for s: float in [-1.0, 1.0]:
				b.box(Vector3(u + s * 0.655, 1.62, 2.622), Vector3(0.04, 1.36, 0.044), W_DARK)
		# 两扇窗台花箱：错开中间窗与两侧窗，给各户墙前留不同节奏。
		if idx % 2 == 0:
			flower_box.call(-1.75, shut_col)
			flower_box.call(1.75, shut_col)
		else:
			flower_box.call(0.0, shut_col)
			flower_box.call(1.75 if layout == 0 else -1.75, shut_col)

		# 百叶位置：0 左窗（-2.66 与 -0.875），1 右窗（0.875 与 2.66），2 中窗（±0.875）。
		var s_l: float = -2.66 if layout == 0 else (-0.875 if layout == 2 else 0.875)
		var s_r: float = -0.875 if layout == 0 else (0.875 if layout == 2 else 2.66)
		shutter_leaf.call(s_l, 1.62, shut_col)
		shutter_leaf.call(s_r, 1.62, shut_col)
		# 空闲窗间壁与外侧壁中心（供壁挂生计小物使用，绝不压窗框）。
		var free_inner: float = 0.875 if layout == 0 else (-0.875 if layout == 1 else -10.0)
		var free_outer_l: float = -2.63 if layout != 0 else -10.0
		var free_outer_r: float = 2.63 if layout != 1 else -10.0

		# ---- 二、斜檐承托（4 根主檐椽头避开阁楼窗套线 + 斜撑 + 门廊柱斜托） ----
		var pitch: Basis = Basis(Vector3.RIGHT, atan(1.9 / 2.6))
		for u: float in [-2.42, -1.21, 1.21, 2.42]:
			b.box(Vector3(u, 3.36, 2.80), Vector3(0.085, 0.105, 0.62), W_CEDAR, pitch)
			b.rod(Vector3(u, 3.06, 2.62), Vector3(u, 3.25, 2.90), 0.028, W_DARK)
		# 门廊两侧柱脚、柱头榫肩（收在门廊顶底 y≈2.55 以下）、木榫销与双斜托。
		for s: float in [-1.0, 1.0]:
			var px: float = s * 2.65
			b.box(Vector3(px, 0.37, 3.42), Vector3(0.148, 0.12, 0.148), W_DARK)
			b.box(Vector3(px, 2.49, 3.42), Vector3(0.16, 0.08, 0.16), W_DARK)
			b.box(Vector3(px, 0.86, 3.42), Vector3(0.138, 0.12, 0.138), W_CEDAR)
			b.box(Vector3(px, 2.40, 3.42), Vector3(0.175, 0.032, 0.032), W_HONEY)
			b.box(Vector3(px, 0.82, 3.42), Vector3(0.032, 0.032, 0.175), W_HONEY)
			b.rod(Vector3(px, 2.18, 3.42), Vector3(px - s * 0.34, 2.44, 3.42), 0.03, W_CEDAR)
			b.rod(Vector3(px, 2.18, 3.42), Vector3(px, 2.45, 3.22), 0.028, W_CEDAR)
			# 柱脚外沿一小撮薄雪（收在柱身以外的平台面上，不碰栏杆端头）。
			b.soft(Vector3(px + s * 0.11, 0.315, 3.46), Vector3(0.07, 0.025, 0.09), SNOW_SOFT)

		# ---- 三、阁楼与山墙木屋架（不动阁楼小窗；三角山墙面在局部 u=±3.10） ----
		for s: float in [-1.0, 1.0]:
			# 屋脊交叉木角（在屋脊盖板范围内 u=±3.40，避开屋脊雪面以上不悬空）。
			b.box(Vector3(s * 3.40, 5.96, 0.0), Vector3(0.07, 0.60, 0.11), W_DARK, Basis(Vector3.BACK, 0.36))
			b.box(Vector3(s * 3.40, 5.96, 0.0), Vector3(0.07, 0.60, 0.11), W_DARK, Basis(Vector3.BACK, -0.36))
			# 封檐板贴在屋面瓦侧面外口（顶面低于既有屋面积雪下缘，不压雪）。
			b.box(Vector3(s * 3.53, 4.39, 1.51), Vector3(0.08, 0.14, 3.74), W_DARK, pitch)
			b.box(Vector3(s * 3.53, 4.39, -1.51), Vector3(0.08, 0.14, 3.74), W_DARK, Basis(Vector3.RIGHT, -atan(1.9 / 2.6)))
			# 封檐板上的薄雪棱（贴在封檐板上沿外侧，略低于屋面雪顶 4.56）。
			b.box(Vector3(s * 3.56, 4.49, 1.51), Vector3(0.055, 0.04, 3.50), SNOW_SOFT, pitch)
			b.box(Vector3(s * 3.56, 4.49, -1.51), Vector3(0.055, 0.04, 3.50), SNOW_SOFT, Basis(Vector3.RIGHT, -atan(1.9 / 2.6)))
			# 山墙三角内的中柱、系梁与八字撑（位于 y 3.66..5.22，远高于背侧门顶 y=2.3）。
			b.box(Vector3(s * 3.125, 4.44, 0.0), Vector3(0.055, 1.52, 0.095), W_DARK)
			b.box(Vector3(s * 3.125, 4.38, 0.0), Vector3(0.06, 0.095, 2.68), W_DARK)
			b.rod(Vector3(s * 3.13, 4.40, 1.12), Vector3(s * 3.13, 5.02, 0.0), 0.028, W_CEDAR)
			b.rod(Vector3(s * 3.13, 4.40, -1.12), Vector3(s * 3.13, 5.02, 0.0), 0.028, W_CEDAR)
		# 一侧山墙高位小百叶气窗（y=4.86，远离背侧门与阁楼窗）。
		b.box(Vector3(-3.13, 4.84, 0.0), Vector3(0.05, 0.30, 0.36), W_DARK)
		for k: int in 3:
			b.box(Vector3(-3.165, 4.75 + float(k) * 0.085, 0.0), Vector3(0.03, 0.022, 0.30), shut_col, Basis(Vector3.BACK, 0.42))


		# ---- 四、玄关檐下十户生计小物（全部落地物在 y=0.31 平台面，窗下物顶面 ≤0.80） ----
		match theme:
			0:
				# 西岸渔家：补网、带绳鱼篓、盘绳、鱼箱与挂桨。
				creel.call(Vector3(-1.95, 0.31, 3.06), 0.18, 0.40, 0.44, W_PINE)
				creel.call(Vector3(-1.44, 0.31, 2.94), -0.22, 0.34, 0.37, W_CEDAR)
				# 盘在平台上的粗绳（XZ 平面两圈）。
				arc.call(Vector3(-0.95, 0.335, 3.24), 0.17, 0.15, 0.0, TAU, 9, 0.022, W_ROPE, 2)
				arc.call(Vector3(-0.95, 0.36, 3.24), 0.12, 0.11, 0.0, TAU, 9, 0.02, W_ROPE, 2)
				# 鱼箱与三条银鱼。
				b.box(Vector3(0.18, 0.45, 3.06), Vector3(0.72, 0.28, 0.44), W_CEDAR)
				b.box(Vector3(0.18, 0.60, 3.06), Vector3(0.76, 0.03, 0.48), W_DARK)
				for k: int in 3:
					var fx: float = -0.04 + float(k) * 0.22
					b.ball(Vector3(fx, 0.63, 3.06), Vector3(0.19, 0.07, 0.08), ZINC)
					b.cone(Vector3(fx - 0.11, 0.63, 3.06), Vector3(0.07, 0.06, 0.02), ZINC, Basis(Vector3.BACK, PI * 0.5))
				b.soft(Vector3(0.32, 0.635, 2.90), Vector3(0.36, 0.03, 0.12), SNOW_SOFT)
				# 壁挂渔网（外左壁柱 u=-2.63，y 1.15..2.12，高于扶手雪面 0.89）。
				var nu: float = free_outer_l
				b.box(Vector3(nu, 2.15, 2.64), Vector3(0.34, 0.04, 0.08), W_DARK)
				for k: int in 4:
					var x0: float = nu - 0.15 + float(k) * 0.10
					b.rod(Vector3(x0, 2.13, 2.70), Vector3(x0 + 0.03, 1.20, 2.72), 0.006, W_ROPE)
				for k: int in 4:
					b.rod(Vector3(nu - 0.16, 2.00 - float(k) * 0.24, 2.72), Vector3(nu + 0.16, 2.00 - float(k) * 0.24, 2.72), 0.006, W_ROPE)
				for k: int in 4:
					b.ball(Vector3(nu - 0.12 + float(k) * 0.08, 2.13, 2.73), Vector3(0.038, 0.045, 0.038), W_HONEY)
				# 内右壁柱斜靠的木桨（u=+0.875 或外右壁柱，按 layout 选自由侧）。
				var ou: float = free_inner if free_inner > 0.0 else free_outer_r
				if ou == -10.0:
					ou = 2.63 if layout != 1 else -2.63
				b.rod(Vector3(ou, 1.06, 2.92), Vector3(ou + 0.04, 2.16, 2.72), 0.018, W_PINE)
				b.box(Vector3(ou - 0.01, 1.20, 2.88), Vector3(0.11, 0.32, 0.025), W_HONEY, Basis(Vector3.BACK, -0.12))

			1:
				# 西岸柴夫：两摞捆绳劈柴（圆面朝河）、墩子柴斧、铁箍水桶与挂锯。
				var log_rot: Basis = Basis(Vector3.RIGHT, PI * 0.5)
				for row: int in 3:
					for col: int in 3:
						var lx: float = -2.10 + float(col) * 0.155
						var ly: float = 0.39 + float(row) * 0.145
						b.cyl(Vector3(lx, ly, 3.02), Vector3(0.148, 0.42, 0.148), W_CEDAR if (row + col) % 2 == 0 else W_PINE, log_rot)
				bundle_tie.call(Vector3(-1.95, 0.53, 3.02), 0.23, 0.26, W_ROPE)
				bundle_tie.call(Vector3(-1.74, 0.53, 3.02), 0.23, 0.26, W_ROPE)
				b.soft(Vector3(-1.95, 0.775, 3.02), Vector3(0.46, 0.045, 0.40), SNOW)
				for row: int in 2:
					for col: int in 2:
						b.cyl(Vector3(-0.14 + float(col) * 0.15, 0.39 + float(row) * 0.145, 3.10), Vector3(0.14, 0.36, 0.14), W_CEDAR, log_rot)
				bundle_tie.call(Vector3(-0.065, 0.46, 3.10), 0.15, 0.20, W_ROPE)
				# 劈柴墩 + 柴斧 + 木柄小锤。
				b.cyl(Vector3(1.62, 0.47, 3.06), Vector3(0.34, 0.32, 0.34), W_DARK)
				b.cyl(Vector3(1.62, 0.635, 3.06), Vector3(0.30, 0.012, 0.30), W_HONEY)
				b.rod(Vector3(1.62, 0.68, 3.06), Vector3(1.78, 0.96, 3.14), 0.016, W_PINE)
				b.box(Vector3(1.61, 0.70, 3.05), Vector3(0.05, 0.13, 0.09), IRON, Basis(Vector3.BACK, -0.3))
				b.soft(Vector3(1.53, 0.645, 2.96), Vector3(0.13, 0.025, 0.14), SNOW)
				# 内右壁柱的高水桶与铁手锯（或外右壁柱）。
				var bu: float = free_inner if free_inner > 0.0 else free_outer_r
				barrel.call(Vector3(bu - 0.04, 0.31, 2.96), 0.13, 0.44, W_PINE)
				b.rod(Vector3(bu - 0.165, 0.68, 2.96), Vector3(bu + 0.085, 0.68, 2.96), 0.01, IRON)
				var su: float = free_outer_r if free_outer_r > 0.0 else -2.63
				b.box(Vector3(su, 1.78, 2.655), Vector3(0.05, 0.46, 0.012), ZINC, Basis(Vector3.BACK, 0.35))
				b.box(Vector3(su - 0.09, 1.96, 2.665), Vector3(0.07, 0.12, 0.03), W_DARK, Basis(Vector3.BACK, 0.35))

			2:
				# 西岸陶户：釉陶罐群、腌菜布盖坛、矮木架碗碟与大蒜串。
				pot.call(Vector3(-2.02, 0.31, 3.04), 0.18, 0.42, TERRA, W_DARK, false)
				pot.call(Vector3(-1.56, 0.31, 2.96), 0.15, 0.36, "g3d6b8e", "gf4e8d4", true)
				pot.call(Vector3(1.46, 0.31, 3.06), 0.19, 0.40, "g9bc4a8", W_CEDAR, false)
				pot.call(Vector3(1.96, 0.31, 2.98), 0.14, 0.33, "gd88a3c", "ff4ebd0", true)
				pot.call(Vector3(0.12, 0.31, 3.18), 0.15, 0.39, "gb63d52", W_DARK, false)
				barrel.call(Vector3(-0.62, 0.31, 3.04), 0.17, 0.44, W_CEDAR)
				# 矮陶凳上的两只粗陶碗（全部低于窗台雪）。
				var top_y: float = stool.call(Vector3(0.72, 0.31, 3.12), 0.44, 0.28, 0.34)
				b.cyl(Vector3(0.63, top_y + 0.045, 3.12), Vector3(0.15, 0.09, 0.15), "g9bc4a8")
				b.cyl(Vector3(0.63, top_y + 0.092, 3.12), Vector3(0.12, 0.008, 0.12), "gf4e8d4")
				b.cyl(Vector3(0.82, top_y + 0.04, 3.12), Vector3(0.13, 0.08, 0.13), TERRA)
				# 两串编辫大蒜挂在两侧自由外壁柱。
				for gu: float in [free_outer_l, free_outer_r]:
					if gu < -9.0:
						continue
					b.rod(Vector3(gu, 2.20, 2.67), Vector3(gu, 1.38, 2.70), 0.009, W_ROPE)
					for k: int in 5:
						var gx: float = gu + (-0.032 if k % 2 == 0 else 0.032)
						b.ball(Vector3(gx, 2.04 - float(k) * 0.135, 2.72), Vector3(0.075, 0.085, 0.07), "ff2ecd0")
					b.soft(Vector3(gu, 2.21, 2.66), Vector3(0.12, 0.03, 0.06), SNOW_SOFT)

			3:
				# 西岸雪猎户：雪鞋一对、雪橇、卷皮货、铁套圈与松枝花环。
				var su: float = free_inner if free_inner > 0.0 else -0.875
				# 若 inner 为 -10（本主题 layout=1 时 su 已有效），双保险：
				if su == -10.0:
					su = 0.875
				for d: float in [-0.042, 0.042]:
					ring_yz.call(Vector3(su + d, 1.62 + d, 2.72), 0.15, 0.0, d * 1.6, 8, 0.01, W_CEDAR)
					b.rod(Vector3(su + d - 0.12, 1.62 + d, 2.72), Vector3(su + d + 0.12, 1.62 + d, 2.72), 0.005, W_ROPE)
					b.rod(Vector3(su + d, 1.49 + d, 2.72), Vector3(su + d, 1.75 + d, 2.72), 0.005, W_ROPE)
				# 低雪橇（底架离地略高于平台，全部承重脚落在 y=0.31）。
				for dx: float in [-0.20, 0.20]:
					b.box(Vector3(-1.88 + dx, 0.34, 3.08), Vector3(0.035, 0.06, 0.64), W_DARK)
					b.rod(Vector3(-1.88 + dx, 0.37, 3.38), Vector3(-1.88 + dx, 0.49, 3.48), 0.018, W_DARK)
				for k: int in 4:
					b.box(Vector3(-1.88, 0.395, 2.86 + float(k) * 0.15), Vector3(0.50, 0.03, 0.11), W_CEDAR)
				# 卷好的皮货与皮带捆扎（软包，顶面 <0.80）。
				b.cyl(Vector3(0.05, 0.50, 3.06), Vector3(0.34, 0.74, 0.34), "fa46b32", Basis(Vector3.BACK, PI * 0.5))
				for dx: float in [-0.22, 0.22]:
					b.cyl(Vector3(0.05 + dx, 0.50, 3.06), Vector3(0.35, 0.045, 0.35), W_DARK, Basis(Vector3.BACK, PI * 0.5))
				b.soft(Vector3(0.05, 0.675, 3.06), Vector3(0.46, 0.03, 0.22), SNOW_SOFT)
				# 外左/外右自由壁柱挂铁套圈与小捕笼框。
				var tu: float = free_outer_l if free_outer_l > -9.0 else free_outer_r
				if tu == -10.0:
					tu = -2.63
				b.box(Vector3(tu, 2.12, 2.64), Vector3(0.28, 0.045, 0.08), W_DARK)
				ring_yz.call(Vector3(tu - 0.06, 1.82, 2.70), 0.11, 0.0, 0.0, 7, 0.009, IRON)
				ring_yz.call(Vector3(tu + 0.06, 1.64, 2.71), 0.11, 0.0, 0.0, 7, 0.009, IRON)
				b.rod(Vector3(tu - 0.06, 2.10, 2.68), Vector3(tu - 0.06, 1.93, 2.70), 0.008, IRON)
				# 檐下松枝花环（v=3.56 悬在门廊前部下方，顶面 ≤2.492 低于门廊顶底 2.52，前于灯笼 v≤3.29）。
				arc.call(Vector3(0.0, 2.44, 3.56), 2.25, 0.14, PI, TAU, 9, 0.042, PINE_GREEN, 0)
				for k: int in 7:
					var gx: float = -1.95 + float(k) * 0.65
					b.ball(Vector3(gx, 2.34 - (0.05 if k % 2 == 1 else 0.0), 3.57), Vector3(0.034, 0.034, 0.034), BERRY)

			4:
				# 西岸面包坊：布垫面包篮、果酱木格箱、铜平底锅与扫帚。
				basket.call(Vector3(-1.88, 0.31, 3.06), 0.58, 0.24, 0.38, 0.1, W_PINE)
				b.box(Vector3(-1.88, 0.56, 3.06), Vector3(0.54, 0.02, 0.35), BERRY, Basis(Vector3.UP, 0.1))
				for k: int in 3:
					b.ball(Vector3(-2.04 + float(k) * 0.16, 0.61, 3.06), Vector3(0.15, 0.10, 0.24), W_HONEY)
					b.box(Vector3(-2.04 + float(k) * 0.16, 0.658, 3.06), Vector3(0.09, 0.012, 0.018), CREAM)
				basket.call(Vector3(0.16, 0.31, 3.10), 0.50, 0.22, 0.34, -0.16, W_CEDAR)
				for k: int in 2:
					b.ball(Vector3(0.06 + float(k) * 0.19, 0.56, 3.10), Vector3(0.16, 0.12, 0.16), W_HONEY)
				# 果酱格箱（内右自由壁柱前，不挡窗玻璃）。
				var ju: float = free_inner if free_inner > 0.0 else 0.875
				b.box(Vector3(ju, 0.49, 3.02), Vector3(0.36, 0.36, 0.32), W_CEDAR)
				b.box(Vector3(ju, 0.685, 3.02), Vector3(0.38, 0.03, 0.34), W_DARK)
				for k: int in 4:
					var jx: float = ju - 0.09 + float(k % 2) * 0.18
					var jz: float = 2.94 + float(k / 2) * 0.16
					b.cyl(Vector3(jx, 0.77, jz), Vector3(0.11, 0.14, 0.11), "gc23b48")
					b.cyl(Vector3(jx, 0.85, jz), Vector3(0.12, 0.025, 0.12), CREAM)
				b.soft(Vector3(ju, 0.875, 3.02), Vector3(0.32, 0.03, 0.26), SNOW_SOFT)
				# 外右自由壁柱挂两只亮铜平底锅与木柄扫帚。
				var pu: float = free_outer_r if free_outer_r > 0.0 else -2.63
				var face_rot: Basis = Basis(Vector3.RIGHT, PI * 0.5)
				for k: int in 2:
					var py: float = 1.56 + float(k) * 0.42
					b.cyl(Vector3(pu + float(k) * 0.05, py, 2.675), Vector3(0.26 - float(k) * 0.04, 0.04, 0.26 - float(k) * 0.04), COPPER, face_rot)
					b.rod(Vector3(pu + float(k) * 0.05, py + 0.12, 2.67), Vector3(pu + float(k) * 0.05, py + 0.28, 2.65), 0.012, W_DARK)
				var bru: float = free_inner if free_inner > 0.0 else 0.875
				b.rod(Vector3(bru - 0.13, 0.58, 3.24), Vector3(bru - 0.17, 1.45, 2.72), 0.014, W_PINE)
				b.cone(Vector3(bru - 0.13, 0.50, 3.25), Vector3(0.15, 0.22, 0.11), "fddcb8e", Basis(Vector3.BACK, PI))

			5:
				# 东岸冰钓人：竖肋鱼篓、冰钓竿与线轮、薄荷绿冰水桶、鱼具包与木凳。
				creel.call(Vector3(-1.96, 0.31, 3.08), -0.2, 0.36, 0.40, W_CEDAR)
				creel.call(Vector3(-1.50, 0.31, 2.98), 0.26, 0.32, 0.34, W_PINE)
				for d: float in [-0.18, -0.09, 0.0, 0.09, 0.18]:
					b.box(Vector3(-1.96 + d, 0.49, 3.24), Vector3(0.018, 0.30, 0.015), W_DARK, Basis(Vector3.UP, -0.2))
				# 两只冰水桶（带浅蓝冰面与弯提梁）。
				for bx: float in [-0.28, 0.22]:
					b.cyl(Vector3(bx, 0.47, 3.08), Vector3(0.27, 0.32, 0.27), ZINC)
					b.cyl(Vector3(bx, 0.63, 3.08), Vector3(0.23, 0.012, 0.23), "g9ec8f2")
					arc.call(Vector3(bx, 0.62, 3.08), 0.13, 0.15, 0.0, PI, 5, 0.008, IRON, 0)
				# 矮凳上的帆布鱼具包（包身、翻盖、皮带与铜扣）。
				var top5: float = stool.call(Vector3(1.56, 0.31, 3.10), 0.46, 0.26, 0.36)
				b.soft(Vector3(1.56, top5 + 0.11, 3.10), Vector3(0.38, 0.22, 0.24), "f768a52")
				b.box(Vector3(1.56, top5 + 0.18, 3.23), Vector3(0.39, 0.13, 0.02), "f627c48")
				b.box(Vector3(1.56, top5 + 0.15, 3.245), Vector3(0.045, 0.05, 0.015), BRASS)
				# 外壁柱靠放的冰钓竿（竿稍向上、绕线轮与鱼漂）。
				for gu: float in [free_outer_l, free_outer_r]:
					if gu < -9.0:
						continue
					b.rod(Vector3(gu - 0.05, 1.04, 2.98), Vector3(gu + 0.07, 2.20, 2.68), 0.009, W_HONEY)
					b.cyl(Vector3(gu - 0.03, 1.26, 2.95), Vector3(0.07, 0.04, 0.07), IRON, Basis(Vector3.BACK, PI * 0.5))
					b.ball(Vector3(gu + 0.02, 1.64, 2.84), Vector3(0.03, 0.07, 0.03), BERRY)

			6:
				# 东岸铁匠：门廊铁砧、挂马蹄铁木架、炭桶与铁锤火钳。
				# 铁砧落在内左自由壁柱处（u=-0.875 在 layout=1 时自由）。
				var au: float = free_inner if free_inner > -5.0 else -0.875
				b.box(Vector3(au, 0.37, 2.98), Vector3(0.34, 0.12, 0.28), W_DARK)
				b.box(Vector3(au, 0.48, 2.98), Vector3(0.20, 0.11, 0.18), IRON)
				b.box(Vector3(au, 0.58, 2.98), Vector3(0.38, 0.10, 0.20), IRON)
				b.cone(Vector3(au + 0.235, 0.59, 2.98), Vector3(0.15, 0.13, 0.15), IRON, Basis(Vector3.BACK, -PI * 0.5))
				b.soft(Vector3(au - 0.06, 0.64, 2.94), Vector3(0.20, 0.022, 0.12), SNOW_SOFT)
				# 马蹄铁挂架（外左自由壁柱上方 y 1.35..2.18）。
				var hu: float = free_outer_l if free_outer_l > -9.0 else -2.63
				b.box(Vector3(hu, 2.16, 2.635), Vector3(0.34, 0.06, 0.07), W_CEDAR)
				for k: int in 3:
					var hx2: float = hu - 0.10 + float(k) * 0.10
					var hy2: float = 1.98 - float(k % 2) * 0.30
					b.rod(Vector3(hx2 - 0.045, hy2 + 0.06, 2.69), Vector3(hx2 - 0.045, hy2 - 0.05, 2.69), 0.01, IRON)
					b.rod(Vector3(hx2 - 0.045, hy2 - 0.05, 2.69), Vector3(hx2 + 0.045, hy2 - 0.05, 2.69), 0.01, IRON)
					b.rod(Vector3(hx2 + 0.045, hy2 - 0.05, 2.69), Vector3(hx2 + 0.045, hy2 + 0.06, 2.69), 0.01, IRON)
				# 炭桶与炭块 + 挂锤与火钳。
				b.cyl(Vector3(1.66, 0.48, 3.10), Vector3(0.32, 0.34, 0.32), IRON)
				b.cyl(Vector3(1.66, 0.655, 3.10), Vector3(0.34, 0.022, 0.34), COPPER)
				for k: int in 4:
					var a: float = float(k) * 1.57
					b.ball(Vector3(1.66 + cos(a) * 0.07, 0.67, 3.10 + sin(a) * 0.07), Vector3(0.10, 0.07, 0.10), "m262b33")
				arc.call(Vector3(1.66, 0.64, 3.10), 0.15, 0.16, 0.0, PI, 5, 0.009, IRON, 0)
				b.rod(Vector3(hu + 0.11, 2.12, 2.68), Vector3(hu + 0.13, 1.56, 2.70), 0.012, W_PINE)
				b.box(Vector3(hu + 0.11, 2.08, 2.69), Vector3(0.10, 0.05, 0.05), IRON)

			7:
				# 东岸染线针织户：檐下晾毛线（收在 u∈[0.30,2.42] 避开 u=0 门廊灯，线在 y≈2.50 贴门廊顶下，线团在 v=3.30 远离玻璃与窗框）、毛线篮与棒针、拼布被摞。
				var y0: float = 2.50
				var x_prev: Vector3 = Vector3(0.30, y0, 3.30)
				for k: int in 4:
					var tk: float = float(k + 1) / 4.0
					var x_next: Vector3 = Vector3(0.30 + 2.12 * tk, y0 - sin(tk * PI) * 0.08, 3.30)
					b.rod(x_prev, x_next, 0.009, W_ROPE)
					x_prev = x_next
				var wool_cols: Array[String] = ["fe58b9c", "f3b8b8a", "fe0b248", "fa98fd0"]
				for k: int in 4:
					var t1w: float = (float(k) + 1.0) / 5.0
					var wx: float = 0.30 + 2.12 * t1w
					var wy: float = y0 - sin(t1w * PI) * 0.08
					b.ball(Vector3(wx, wy - 0.12, 3.30), Vector3(0.13, 0.20, 0.10), wool_cols[k])
					b.box(Vector3(wx, wy - 0.12, 3.352), Vector3(0.14, 0.022, 0.012), CREAM)
					b.box(Vector3(wx, wy + 0.003, 3.30), Vector3(0.025, 0.035, 0.03), W_HONEY)
				# 毛线篮（内装四色线球与两根棒针），顶面低于窗台雪。
				basket.call(Vector3(-1.88, 0.31, 3.08), 0.54, 0.25, 0.38, -0.12, W_CEDAR)
				for k: int in 4:
					b.ball(Vector3(-2.03 + float(k) * 0.10, 0.57 + float(k % 2) * 0.035, 3.08 + (float(k % 2) - 0.5) * 0.10), Vector3(0.12, 0.12, 0.12), wool_cols[k])
				b.rod(Vector3(-1.96, 0.58, 3.08), Vector3(-1.76, 0.79, 3.02), 0.006, W_HONEY)
				b.rod(Vector3(-1.88, 0.58, 3.14), Vector3(-1.68, 0.77, 3.08), 0.006, W_HONEY)
				# 矮木箱上的三床折好的针织毯（在内右自由壁柱）。
				var ku: float = free_inner if free_inner > 0.0 else 0.875
				b.box(Vector3(ku, 0.49, 3.04), Vector3(0.40, 0.36, 0.36), W_CEDAR)
				var quilt_cols: Array[String] = ["ff4ebd0", "fb83b4a", "f9bc4a8"]
				for k: int in 3:
					b.soft(Vector3(ku, 0.71 + float(k) * 0.09, 3.04), Vector3(0.37 - float(k) * 0.02, 0.085, 0.34), quilt_cols[k])
					b.box(Vector3(ku, 0.71 + float(k) * 0.09, 3.215), Vector3(0.34, 0.02, 0.012), W_DARK if k != 0 else BERRY)
				b.soft(Vector3(ku - 0.05, 0.935, 3.00), Vector3(0.26, 0.03, 0.24), SNOW_SOFT)

			8:
				# 东岸冬园艺人：陶盆冬青、雪盖浇水壶、靠壁铁锹与草耙（高于扶手）。
				for k: int in 4:
					var px: float = -2.12 + float(k) * 0.48
					var pr: float = 0.15 if k % 2 == 0 else 0.13
					b.cyl(Vector3(px, 0.31 + 0.15, 3.08 + float(k % 2) * 0.10), Vector3(pr * 2.0, 0.30, pr * 2.0), TERRA)
					b.cyl(Vector3(px, 0.59, 3.08 + float(k % 2) * 0.10), Vector3(pr * 2.18, 0.045, pr * 2.18), TERRA)
					b.ball(Vector3(px, 0.68, 3.08 + float(k % 2) * 0.10), Vector3(pr * 2.3, 0.20, pr * 2.3), PINE_GREEN if k != 2 else PINE_DEEP)
					b.ball(Vector3(px - 0.05, 0.70, 3.20 + float(k % 2) * 0.10), Vector3(0.038, 0.038, 0.038), BERRY)
					b.soft(Vector3(px + 0.03, 0.775, 3.08 + float(k % 2) * 0.10), Vector3(pr * 1.5, 0.03, pr * 1.4), SNOW)
				# 浇水壶（壶身、壶嘴、提把）放在第 1、2 盆之间的平台上。
				b.cyl(Vector3(-0.22, 0.46, 3.26), Vector3(0.24, 0.30, 0.24), ZINC)
				b.rod(Vector3(-0.10, 0.40, 3.26), Vector3(0.08, 0.60, 3.26), 0.022, ZINC)
				b.cyl(Vector3(0.09, 0.61, 3.26), Vector3(0.075, 0.03, 0.075), ZINC, Basis(Vector3.BACK, 0.8))
				arc.call(Vector3(-0.22, 0.60, 3.26), 0.12, 0.11, 0.0, PI, 5, 0.01, IRON, 0)
				# 两侧自由外壁柱挂雪锹与园艺草耙。
				for gu: float in [free_outer_l, free_outer_r]:
					if gu < -9.0:
						continue
					b.rod(Vector3(gu - 0.07, 1.18, 2.72), Vector3(gu - 0.07, 2.18, 2.68), 0.016, W_PINE)
					b.box(Vector3(gu - 0.07, 2.22, 2.68), Vector3(0.12, 0.05, 0.025), W_CEDAR)
					b.soft(Vector3(gu - 0.07, 1.07, 2.72), Vector3(0.17, 0.20, 0.025), ZINC)
					b.rod(Vector3(gu + 0.08, 1.16, 2.73), Vector3(gu + 0.08, 2.16, 2.68), 0.014, W_CEDAR)
					b.box(Vector3(gu + 0.08, 1.15, 2.73), Vector3(0.20, 0.035, 0.03), IRON)
					for t: int in 4:
						b.box(Vector3(gu + 0.01 + float(t) * 0.046, 1.10, 2.73), Vector3(0.014, 0.08, 0.02), IRON)

			9:
				# 东岸玩具木匠：红橇玩具雪橇、礼物盒、木积木箱、挂小鸟屋与刨子曲尺。
				for dx: float in [-0.18, 0.18]:
					b.box(Vector3(-1.90 + dx, 0.34, 3.08), Vector3(0.032, 0.055, 0.62), BERRY)
					b.rod(Vector3(-1.90 + dx, 0.365, 3.36), Vector3(-1.90 + dx, 0.48, 3.45), 0.016, BERRY)
				for k: int in 4:
					b.box(Vector3(-1.90, 0.39, 2.88 + float(k) * 0.14), Vector3(0.44, 0.028, 0.10), W_HONEY)
				gift.call(Vector3(-1.90, 0.50, 3.02), Vector3(0.26, 0.18, 0.22), "p3c8d56", "fc33b44", 0.15)
				gift.call(Vector3(1.52, 0.43, 3.08), Vector3(0.28, 0.24, 0.26), "pb83b4a", CREAM, -0.12)
				gift.call(Vector3(1.84, 0.40, 2.98), Vector3(0.22, 0.18, 0.22), "p2e6f68", "fe0b248", 0.25)
				gift.call(Vector3(1.52, 0.62, 3.08), Vector3(0.20, 0.14, 0.20), "fe58b9c", W_HONEY, 0.3)
				# 木积木箱（外右自由壁柱 u=+2.63 前；本户 layout=2 两侧内窄壁均为百叶窗位）。
				var bu: float = free_outer_r
				b.box(Vector3(bu, 0.47, 3.06), Vector3(0.36, 0.32, 0.32), W_CEDAR)
				b.box(Vector3(bu, 0.64, 3.06), Vector3(0.38, 0.025, 0.34), W_DARK)
				var block_cols: Array[String] = ["pc33b44", "p2e6f68", "fe0b248", "p6ea8c8"]
				for k: int in 4:
					b.box(Vector3(bu - 0.085 + float(k % 2) * 0.17, 0.70 + float(k / 2) * 0.12, 3.06 + float(k % 2) * 0.03), Vector3(0.10, 0.10, 0.10), block_cols[k], Basis(Vector3.UP, float(k) * 0.2))
				# 小鸟屋挂在同侧外柱前上方（挂绳自门廊顶底垂下，屋体 y 1.62..1.90，远离门廊柱 z=3.42）。
				var hu: float = bu
				b.rod(Vector3(hu, 2.53, 2.92), Vector3(hu, 1.96, 2.92), 0.007, W_ROPE)
				b.box(Vector3(hu, 1.76, 2.92), Vector3(0.22, 0.28, 0.20), W_HONEY)
				b.box(Vector3(hu - 0.065, 1.96, 2.92), Vector3(0.16, 0.035, 0.25), W_DARK, Basis(Vector3.BACK, 0.55))
				b.box(Vector3(hu + 0.065, 1.96, 2.92), Vector3(0.16, 0.035, 0.25), W_DARK, Basis(Vector3.BACK, -0.55))
				b.cyl(Vector3(hu, 1.80, 3.022), Vector3(0.055, 0.012, 0.055), W_WALNUT, Basis(Vector3.RIGHT, PI * 0.5))
				b.rod(Vector3(hu, 1.69, 3.02), Vector3(hu, 1.69, 3.09), 0.009, W_CEDAR)
				b.soft(Vector3(hu - 0.04, 2.00, 2.92), Vector3(0.14, 0.035, 0.24), SNOW, Basis(Vector3.BACK, 0.55))
				# 外左自由壁柱挂木刨与曲尺。
				var tu: float = free_outer_l if free_outer_l > -9.0 else -2.63
				b.box(Vector3(tu - 0.06, 1.86, 2.68), Vector3(0.22, 0.09, 0.09), W_DARK)
				b.box(Vector3(tu - 0.06, 1.92, 2.68), Vector3(0.06, 0.05, 0.05), W_CEDAR)
				b.box(Vector3(tu + 0.03, 1.62, 2.66), Vector3(0.025, 0.34, 0.02), W_HONEY)
				b.box(Vector3(tu + 0.10, 1.47, 2.66), Vector3(0.16, 0.025, 0.02), W_HONEY)
