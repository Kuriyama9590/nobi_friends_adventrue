extends RefCounted
## 雪灯桥受力细部与两侧近岸毛石驳岸（纯模型，只用 winter_joinery 的标准构件接口）。
## 坐标来源：docs/圣诞小屋/街区外景/邻里庭院.js 第 3-12、313-386、816-890 行。
## b.frame 由接入方保持单位阵，本文件一律使用世界坐标与显式 Basis，不改 frame，不调 use/begin/finish。
## 通行净宽：桥面内侧可行走区 z∈[21.78,31.82]；本文件桥上新增零件均在 z≤21.56 / z≥32.04 或 y≤-0.89，
## 不遮桥名牌、桥头灯座花环、栏杆外灯串与宫灯、拱肋吊杆灯和 bridge_lights 雪灯链（z=21.385）。
## 色码只用六位 RRGGBB 或 w/p/f/g/m/s/+ 前缀加六位，不带 #。零件总数静态上限 2080（预算 3000）。

const SNOW: String = "sf3f8ff"
const SNOW_SOFT: String = "se7f1fd"
const IRON: String = "m323b44"
const IRON_LIGHT: String = "m3d4650"
const IRON_DEEP: String = "m2b333d"
const COPPER: String = "mc58a50"
const COPPER_WARM: String = "mbf7a52"
const BRASS: String = "mc89a4e"
const BRASS_LIGHT: String = "md4a45c"


static func build(b) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	_bridge(b, rng)
	_revetment(b, rng)


static func _peak(t: float) -> float:
	return 0.29 + 3.14 * (1.0 - t * t)


# 拱肋局部基：X 沿拱肋切线（+X 行进方向），Y 沿径向朝上（雪面朝外），Z 沿世界 +Z。
# 对应 JS b(...,w,h,L,col,Math.PI/2,tilt) 的实际朝向（tilt=-atan2(dy,0.5)）。
static func _arch_basis(x: float) -> Basis:
	var t: float = (x - 83.5) / 9.0
	var ang: float = atan(-6.28 * t / 9.0)
	var tangent := Vector3(cos(ang), sin(ang), 0.0)
	var normal := Vector3(-sin(ang), cos(ang), 0.0)
	return Basis(tangent, normal, Vector3.BACK)


static func _river_curve(z: float) -> Vector2:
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
	return Vector2(cx, hw)


# 圆头铆钉/螺帽：surface_pos 在母材外表面上，outward 为外法线；底部嵌入 0.14d，不共面不悬空。
static func _rivet(b, surface_pos: Vector3, outward: Vector3, d: float, col: String) -> void:
	var up: Vector3 = outward.normalized()
	var rot := Basis(Quaternion(Vector3.UP, up))
	b.ball(surface_pos + up * (d * 0.14), Vector3(d, d * 0.56, d), col, rot)


static func _bridge(b, rng: RandomNumberGenerator) -> void:
	var cyl_z := Basis(Vector3.RIGHT, PI * 0.5)
	var granite: Array[String] = ["6f7887", "7e8796", "8993a2", "646e7d", "7a7772", "858078"]
	var wet_stone: Array[String] = ["4b5663", "535e6b", "46515d"]
	var moss_cols: Array[String] = ["4f6642", "5f784a", "425938"]

	# ---------- 一、四座桥墩：干砌块石护面、湿水线、苔色与铆接铁箍承托 ----------
	for px: float in [75.7, 91.3]:
		for pz: float in [21.15, 32.45]:
			var out_z: float = -1.0 if pz < 26.8 else 1.0
			# 三个外露自由面：±X 侧面（伸出横向承台 0.082m）与外侧 Z 面（在横向承台 z 端面之外）。
			# 内侧 Z 面与横向承台（半宽 0.365、顶面 y=-0.77）相交，不加护面以免穿插。
			var normals: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3(0.0, 0.0, out_z)]
			var moss_hosts: Array[Dictionary] = []
			for n: Vector3 in normals:
				var is_x: bool = absf(n.x) > 0.5
				var h_face: float = 0.447 if is_x else 0.51
				var fw: float = 1.02 if is_x else 0.894
				for r: int in range(6):
					var y_c: float = -2.86 + (float(r) + 0.5) * 0.31
					var nb: int = 2 if r % 2 == 0 else 3
					var pitch: float = fw / float(nb)
					var bw: float = pitch - 0.028
					for j: int in range(nb):
						var t_off: float = -fw * 0.5 + (float(j) + 0.5) * pitch
						var pos: Vector3 = Vector3(px, y_c, pz) + n * (h_face + 0.024)
						if is_x:
							pos.z += t_off
						else:
							pos.x += t_off
						var size := Vector3(0.06, 0.282, bw) if is_x else Vector3(bw, 0.282, 0.06)
						var col: String = wet_stone[(r + j) % 3] if r == 0 else (wet_stone[(j + 1) % 3] if r == 1 and j == 0 else granite[(r * 3 + j + int(px)) % granite.size()])
						b.soft(pos, size, col)
						if r < 2 and n.z * out_z > 0.5 or r == 0:
							moss_hosts.append({"pos": pos, "n": n, "h_face": h_face, "bw": bw, "is_x": is_x})
				# 墩顶石压顶带（顶面 y=-0.96 正好抵住边梁底面），各带错开范围不重叠。
				var belt_c: Vector3 = Vector3(px, -0.987, pz) + n * (h_face + 0.03)
				var belt_s := Vector3(0.084, 0.054, 0.86) if is_x else Vector3(0.86, 0.054, 0.084)
				b.box(belt_c, belt_s, "818a97")
				# 铆接铁箍（承托梁底砌体）：贴在石护面外（外表面 h_face+0.075）。
				var bar_c: Vector3 = Vector3(px, -1.32, pz) + n * (h_face + 0.062)
				var bar_s := Vector3(0.026, 0.11, fw - 0.04) if is_x else Vector3(fw - 0.04, 0.11, 0.026)
				b.box(bar_c, bar_s, IRON)
				var bar_face_d: float = h_face + 0.075
				for toff: float in [-0.36, -0.12, 0.12, 0.36]:
					var rp: Vector3 = Vector3(px, -1.32, pz) + n * bar_face_d
					if is_x:
						rp.z += toff * fw
					else:
						rp.x += toff * fw
					_rivet(b, rp, n, 0.03, COPPER)

			# 水线与苔色：只在湿砌块外表面上长苔斑和下垂苔痕，不越过砌块边缘、不铺到水面。
			for k: int in range(8):
				var host: Dictionary = moss_hosts[(k * 7 + int(px * 3.0)) % moss_hosts.size()]
				var hp: Vector3 = host["pos"]
				var n: Vector3 = host["n"]
				var h_face: float = float(host["h_face"])
				var is_x: bool = bool(host["is_x"])
				var mw: float = minf(float(host["bw"]) * 0.62, 0.27)
				var mh: float = rng.randf_range(0.11, 0.20)
				var mp: Vector3 = Vector3(hp.x, hp.y - 0.05 + mh * 0.25, hp.z) + n * (h_face + 0.058)
				var ms := Vector3(0.016, mh, mw) if is_x else Vector3(mw, mh, 0.016)
				b.soft(mp, ms, moss_cols[k % 3])
				# 苔痕下沿细流痕（贴在砌块面上）。
				var drip_p: Vector3 = mp + Vector3(0.0, -mh * 0.5 - 0.045, 0.0)
				if is_x:
					drip_p.z += mw * 0.18
					b.box(drip_p, Vector3(0.012, 0.10, 0.036), moss_cols[(k + 1) % 3])
				else:
					drip_p.x += mw * 0.18
					b.box(drip_p, Vector3(0.036, 0.10, 0.012), moss_cols[(k + 1) % 3])

	# ---------- 二、朱红拱肋：节点夹具、销轴、锻铜铆钉、拼接鱼尾板与吊杆翼缘 ----------
	for side: float in [-1.0, 1.0]:
		var z_rail: float = 26.8 + 5.65 * side
		var inward: float = -side
		var z_arch: float = z_rail + side * 0.325
		var out_dir := Vector3(0.0, 0.0, inward)
		var z_gusset: float = z_arch + inward * 0.172
		var z_gusset_face: float = z_arch + inward * 0.189

		# 11 根吊杆（与 JS i=-15,-12,...,15 对应，x=76+1.5k，避开 i=-18 的端点）。
		for k: int in range(11):
			var x: float = 76.0 + float(k) * 1.5
			var y: float = _peak((x - 83.5) / 9.0)
			var rb: Basis = _arch_basis(x)
			var n_vec: Vector3 = rb.y
			# 拱肋内侧节点夹具板（收在雪条下缘 v=0.1585 以下，避免压雪）。
			var gusset_c: Vector3 = Vector3(x, y, z_gusset) + n_vec * (-0.055)
			b.box(gusset_c, Vector3(0.50, 0.33, 0.034), IRON, rb)
			# 贯穿拱肋的销轴与内侧黄铜垫圈、螺帽（内端收在栏杆横杆外侧 z≤21.03 / ≥32.57，不碰栏杆与灯）。
			var pin_c: Vector3 = Vector3(x, y, z_arch) + n_vec * (-0.05)
			b.cyl(pin_c, Vector3(0.068, 0.40, 0.068), IRON_LIGHT, cyl_z)
			var washer_c: Vector3 = pin_c + Vector3(0.0, 0.0, inward * 0.200)
			b.cyl(washer_c, Vector3(0.105, 0.022, 0.105), BRASS, cyl_z)
			_rivet(b, pin_c + Vector3(0.0, 0.0, inward * 0.211), out_dir, 0.044, COPPER_WARM)
			# 夹具板锻铜铆钉两列六颗，避开中心销轴垫圈。
			for u: float in [-0.175, 0.175]:
				for vr: float in [-0.105, 0.0, 0.105]:
					var rp: Vector3 = Vector3(x, y, z_gusset_face) + rb.x * u + n_vec * (vr - 0.055)
					_rivet(b, rp, out_dir, 0.032, COPPER)

			# 吊杆两侧加劲翼缘（组成工字形截面，沿 X 外扩，不朝灯串方向伸出）与底脚铆接套箍。
			var yb: float = 0.29
			var yt: float = y - 0.17
			var fh: float = maxf(yt - yb, 0.1)
			for sx: float in [-1.0, 1.0]:
				b.box(Vector3(x + sx * 0.054, yb + fh * 0.5, z_arch), Vector3(0.018, fh, 0.116), IRON)
			b.box(Vector3(x, 0.245, z_arch), Vector3(0.132, 0.082, 0.15), IRON_DEEP)
			for bx: float in [-0.03, 0.03]:
				_rivet(b, Vector3(x + bx, 0.245, z_arch + inward * 0.075), out_dir, 0.026, COPPER_WARM)

		# 相邻吊杆中点的拱肋拼接鱼尾板（不在节点处重复堆叠）。
		var z_splice: float = z_arch + inward * 0.168
		var z_splice_face: float = z_arch + inward * 0.181
		for k: int in range(10):
			var xm: float = 76.75 + float(k) * 1.5
			var ym: float = _peak((xm - 83.5) / 9.0)
			var rb_s: Basis = _arch_basis(xm)
			var ns: Vector3 = rb_s.y
			b.box(Vector3(xm, ym, z_splice) + ns * (-0.045), Vector3(0.36, 0.25, 0.026), IRON_DEEP, rb_s)
			for u: float in [-0.11, 0.11]:
				for vr: float in [-0.065, 0.065]:
					_rivet(b, Vector3(xm, ym, z_splice_face) + rb_s.x * u + ns * (vr - 0.045), out_dir, 0.028, COPPER)

		# ---------- 三、立柱与梁承托：栏杆内侧立柱连接角码、边梁腹板加劲肋与下翼缘铆钉线 ----------
		# 只做 5 根桥内主柱（77.5..89.5），避开两端 74.24/92.76 灯座与 73.89 桥名牌。
		for x_post: float in [77.5, 80.5, 83.5, 86.5, 89.5]:
			for yr: float in [0.265, 0.926]:
				for sx: float in [-1.0, 1.0]:
					# 横杆内侧表面在 z_rail - side*0.078；角码贴在横杆内侧，收在立柱与首根栏杆竖条之间。
					var zc: float = z_rail - side * 0.089
					b.box(Vector3(x_post + sx * 0.201, yr, zc), Vector3(0.148, 0.062, 0.022), IRON)
					for xr: float in [0.155, 0.248]:
						_rivet(b, Vector3(x_post + sx * xr, yr, z_rail - side * 0.100), out_dir, 0.024, BRASS)

		# 边梁外侧腹板加劲板（在 y -0.89..-0.11 的裸露梁腹上，低于拱脚、高于墩顶护面）。
		var z_girder_out: float = z_rail + side * 0.215
		var girder_out_dir := Vector3(0.0, 0.0, side)
		for xg: float in [76.8, 78.2, 79.6, 81.0, 82.4, 84.6, 86.0, 87.4, 88.8, 90.2]:
			b.box(Vector3(xg, -0.50, z_girder_out + side * 0.012), Vector3(0.15, 0.78, 0.028), IRON_DEEP)
			for dx: float in [-0.042, 0.042]:
				for yy: float in [-0.79, -0.21]:
					_rivet(b, Vector3(xg + dx, yy, z_girder_out + side * 0.026), girder_out_dir, 0.028, COPPER)
		# 下翼缘通长角钢与一排铆钉（避开横向承台 x 区间）。
		b.box(Vector3(83.5, -0.925, z_girder_out + side * 0.014), Vector3(14.2, 0.05, 0.028), IRON)
		for j: int in range(26):
			var xr: float = 76.8 + float(j) * (13.4 / 25.0)
			_rivet(b, Vector3(xr, -0.925, z_girder_out + side * 0.028), girder_out_dir, 0.026, COPPER_WARM)

	# ---------- 四、桥头石灯座：压条、角隅石、嵌板线脚（绕开花环）与小窗棂 ----------
	var ped_stone: String = "606370"
	var ped_light: String = "6b6e7b"
	for x_l: float in [74.24, 92.76]:
		for z_l: float in [21.15, 32.45]:
			# 基座两层压条（顶面分别 y=0.14、0.19 精确对接）与铁帽下颈圈压条（顶面 y=1.6995 接铁帽底）。
			b.box(Vector3(x_l, 0.07, z_l), Vector3(0.734, 0.14, 0.728), "4f535f")
			b.box(Vector3(x_l, 0.165, z_l), Vector3(0.712, 0.05, 0.708), "707380")
			b.box(Vector3(x_l, 1.6755, z_l), Vector3(0.716, 0.048, 0.712), "707380")
			# 四角隅石分花环下（y 0.21..1.04）与花环上（y 1.25..1.63）两段，完全不碰 y 1.07..1.21 花环球。
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					for yq: float in [0.335, 0.625, 0.915]:
						b.soft(Vector3(x_l + sx * 0.312, yq, z_l + sz * 0.310), Vector3(0.076, 0.25, 0.074), ped_stone)
					for yq2: float in [1.34, 1.54]:
						b.soft(Vector3(x_l + sx * 0.312, yq2, z_l + sz * 0.310), Vector3(0.076, 0.18, 0.074), ped_stone)
			# 四面嵌板线脚框（竖条与横条在 y=0.258、0.952 精确对缝，不互相穿插）。
			for s: float in [-1.0, 1.0]:
				var fx: float = x_l + s * 0.343
				b.box(Vector3(fx, 0.245, z_l), Vector3(0.014, 0.026, 0.38), ped_light)
				b.box(Vector3(fx, 0.965, z_l), Vector3(0.014, 0.026, 0.38), ped_light)
				b.box(Vector3(fx, 0.605, z_l - 0.177), Vector3(0.014, 0.694, 0.024), ped_light)
				b.box(Vector3(fx, 0.605, z_l + 0.177), Vector3(0.014, 0.694, 0.024), ped_light)
				var fz: float = z_l + s * 0.3415
				b.box(Vector3(x_l, 0.245, fz), Vector3(0.38, 0.026, 0.014), ped_light)
				b.box(Vector3(x_l, 0.965, fz), Vector3(0.38, 0.026, 0.014), ped_light)
				b.box(Vector3(x_l - 0.177, 0.605, fz), Vector3(0.024, 0.694, 0.014), ped_light)
				b.box(Vector3(x_l + 0.177, 0.605, fz), Vector3(0.024, 0.694, 0.014), ped_light)

			# 灯罩小窗棂：发光玻璃（半宽 x .2595 / z .2585，y 1.846..2.756）四面各做 2×3 真窗格。
			# 上下外框贴在玻璃外表面，竖棂收在两框之间，横棂略外叠 1.1cm 形成搭接（不共面不闪面）。
			for s: float in [-1.0, 1.0]:
				var px_face: float = x_l + s * 0.2665
				b.box(Vector3(px_face, 1.875, z_l), Vector3(0.03, 0.036, 0.50), IRON_DEEP)
				b.box(Vector3(px_face, 2.675, z_l), Vector3(0.03, 0.036, 0.50), IRON_DEEP)
				b.box(Vector3(px_face, 2.275, z_l), Vector3(0.018, 0.764, 0.022), IRON)
				for yt: float in [2.148, 2.402]:
					b.box(Vector3(px_face + s * 0.011, yt, z_l), Vector3(0.016, 0.024, 0.45), IRON_DEEP)
				var pz_face: float = z_l + s * 0.2655
				b.box(Vector3(x_l, 1.875, pz_face), Vector3(0.50, 0.036, 0.03), IRON_DEEP)
				b.box(Vector3(x_l, 2.675, pz_face), Vector3(0.50, 0.036, 0.03), IRON_DEEP)
				b.box(Vector3(x_l, 2.275, pz_face), Vector3(0.022, 0.764, 0.018), IRON)
				for yt: float in [2.148, 2.402]:
					b.box(Vector3(x_l, yt, pz_face + s * 0.011), Vector3(0.45, 0.024, 0.016), IRON_DEEP)


static func _revetment(b, rng: RandomNumberGenerator) -> void:
	# 9 段（在要求的 6..9 段内）：避开桥墩与横向承台（z 21.09..32.51 外再留 ≥2.5m）、两岸住宅立面/平台与轨道弯道。
	# 每段内按真实 riverCurve06 局部坡面逐块精算嵌入深度与顶面出露，不在整块雪坡上连成堤墙。
	var segments: Array[Dictionary] = [
		{"side": -1.0, "z0": -28.2, "z1": -25.5, "target": 22},
		{"side": -1.0, "z0": -17.4, "z1": -11.2, "target": 44},
		{"side": -1.0, "z0": -6.8, "z1": 2.4, "target": 64},
		{"side": -1.0, "z0": 9.0, "z1": 18.0, "target": 60},
		{"side": -1.0, "z0": 35.6, "z1": 41.8, "target": 44},
		{"side": 1.0, "z0": -29.8, "z1": -27.1, "target": 22},
		{"side": 1.0, "z0": -18.6, "z1": -9.8, "target": 58},
		{"side": 1.0, "z0": 7.6, "z1": 18.0, "target": 66},
		{"side": 1.0, "z0": 35.6, "z1": 39.8, "target": 32},
	]
	var stone_cols: Array[String] = ["6f7887", "7e8796", "8993a2", "646e7d", "75716c", "858078", "5d6775", "8f959e"]
	var damp_cols: Array[String] = ["55616e", "5e6975", "626b73"]
	var moss_cols: Array[String] = ["4f6642", "5f7749", "425938"]
	var tan_a: float = 2.658 / 2.62
	var l_slope: float = sqrt(2.62 * 2.62 + 2.658 * 2.658)
	var cos_a: float = 2.62 / l_slope
	var sin_a: float = 2.658 / l_slope

	for spec: Dictionary in segments:
		var side: float = float(spec["side"])
		var z0: float = float(spec["z0"])
		var z1: float = float(spec["z1"])
		var target_n: int = int(spec["target"])

		# 先生成带大小分级的候选池，按面积近似降序放置，大石定骨架、小石填缝，避免穿插。
		var pool: Array[Dictionary] = []
		for i: int in range(340):
			var ls: float
			var lz: float
			var hn: float
			if i < 60:
				ls = rng.randf_range(0.85, 1.32)
				lz = rng.randf_range(0.72, 1.18)
				hn = rng.randf_range(0.52, 0.76)
			elif i < 190:
				ls = rng.randf_range(0.55, 0.94)
				lz = rng.randf_range(0.44, 0.82)
				hn = rng.randf_range(0.38, 0.60)
			else:
				ls = rng.randf_range(0.28, 0.58)
				lz = rng.randf_range(0.24, 0.48)
				hn = rng.randf_range(0.26, 0.42)
			pool.append({"ls": ls, "lz": lz, "hn": hn, "key": ls * lz * rng.randf_range(0.72, 1.35)})
		pool.sort_custom(func(pa: Dictionary, pb: Dictionary) -> bool: return float(pa["key"]) > float(pb["key"]))

		var placed: Array[Vector4] = []
		var count: int = 0
		for cand: Dictionary in pool:
			if count >= target_n:
				break
			var ls: float = float(cand["ls"])
			var lz: float = float(cand["lz"])
			var hn: float = float(cand["hn"])
			# 两端 0.8m 内概率递减，使补丁边界参差自然。
			var z_c: float = rng.randf_range(z0, z1)
			var edge_d: float = minf(z_c - z0, z1 - z_c)
			if edge_d < 0.8 and rng.randf() > (0.25 + 0.75 * edge_d / 0.8):
				continue
			var u_c: float = rng.randf_range(0.46, 1.98)
			# 中上坡略稀、中下段稍密，形成有前后高差的自然毛石堆。
			if u_c > 1.45 and rng.randf() < 0.30:
				continue
			var yaw: float = rng.randf_range(-0.24, 0.24)
			var embed: float = clampf(hn * 0.36 + rng.randf_range(-0.02, 0.03), 0.10, 0.25)

			# 在 z_c 处按真实河道内缘线求水平岸切向与垂直岸坡上方向。
			var cv: Vector2 = _river_curve(z_c)
			var ex_p: float = _river_curve(z_c + 0.1).x + side * (_river_curve(z_c + 0.1).y - 0.16)
			var ex_n: float = _river_curve(z_c - 0.1).x + side * (_river_curve(z_c - 0.1).y - 0.16)
			var t_tan := Vector3(ex_p - ex_n, 0.0, 0.2).normalized()
			var out_x := Vector3(side, 0.0, 0.0)
			var up_h: Vector3 = (out_x - t_tan * out_x.dot(t_tan)).normalized()
			var t_up: Vector3 = (up_h * cos_a + Vector3.UP * sin_a).normalized()
			var n_up: Vector3 = (Vector3.UP * cos_a - up_h * sin_a).normalized()
			var e3: Vector3 = t_up.cross(n_up).normalized()
			var rot0 := Basis(t_up, n_up, e3)
			var rot: Basis = Basis(n_up, yaw) * rot0
			var v_c: float = hn * 0.5 - embed
			var base: Vector3 = Vector3(cv.x + side * (cv.y - 0.16), -2.80, z_c) + up_h * u_c + Vector3.UP * (u_c * tan_a)
			var center: Vector3 = base + n_up * v_c

			# 八个角点（j 的 bit2=sx、bit1=sy、bit0=sz，sy=-1 对应 j∈{0,1,4,5}），对照精确坡面方程。
			var corners: Array[Vector3] = []
			var is_bot: Array[bool] = []
			var bot_dy_max: float = -100.0
			for j: int in range(8):
				var sx: float = -1.0 if (j & 4) == 0 else 1.0
				var sy: float = -1.0 if (j & 2) == 0 else 1.0
				var sz: float = -1.0 if (j & 1) == 0 else 1.0
				var wp: Vector3 = center + rot * Vector3(sx * ls * 0.5, sy * hn * 0.5, sz * lz * 0.5)
				corners.append(wp)
				is_bot.append(sy < 0.0)
				if sy < 0.0:
					var cp: Vector2 = _river_curve(wp.z)
					var u_pt: float = (wp.x - cp.x) * side - (cp.y - 0.16)
					var ys: float = -2.8 + u_pt * tan_a
					bot_dy_max = maxf(bot_dy_max, wp.y - ys)

			# 整体竖向微调：最高底角恰好嵌入坡面 embed 米，再复核全部角点不悬空、不穿坡底、不碰水、不出露不足。
			var shift_y: float = -embed - bot_dy_max
			center.y += shift_y
			var fit_ok: bool = true
			var min_u: float = 100.0
			var max_u: float = -100.0
			for j: int in range(8):
				var wp: Vector3 = corners[j] + Vector3(0.0, shift_y, 0.0)
				corners[j] = wp
				var cp: Vector2 = _river_curve(wp.z)
				var u_pt: float = (wp.x - cp.x) * side - (cp.y - 0.16)
				min_u = minf(min_u, u_pt)
				max_u = maxf(max_u, u_pt)
				var ys: float = -2.8 + u_pt * tan_a
				if bool(is_bot[j]):
					if (wp.y - ys) > 0.02 or (wp.y - ys) < -0.45 or wp.y < -2.70:
						fit_ok = false
				elif (wp.y - ys) < 0.05:
					fit_ok = false
			if not fit_ok or min_u < 0.04 or max_u > 2.18:
				continue

			# 世界 XZ 投影 AABB 不重叠（留 2.5~5.5cm 石缝），保证任意朝向长方体在三维中不相交。
			var hx: float = 0.5 * (absf(rot.x.x) * ls + absf(rot.z.x) * lz)
			var hz: float = 0.5 * (absf(rot.x.z) * ls + absf(rot.z.z) * lz)
			var gap: float = rng.randf_range(0.025, 0.055)
			for q: Vector4 in placed:
				if absf(center.x - q.x) < (hx + q.z + gap) and absf(center.z - q.y) < (hz + q.w + gap):
					fit_ok = false
					break
			if not fit_ok:
				continue

			placed.append(Vector4(center.x, center.z, hx, hz))
			count += 1
			var col: String = damp_cols[count % 3] if u_c < 0.72 and count % 2 == 0 else stone_cols[count % stone_cols.size()]
			if rng.randf() < 0.62:
				b.soft(center, Vector3(ls, hn, lz), col, rot)
			else:
				b.box(center, Vector3(ls, hn, lz), col, rot)

			# 顶面雪帽与苔藓都只放在本石轮廓内：与同石同 Basis、向心内缩，绝不碰邻石。
			var v_top: float = hn - embed
			if rng.randf() < 0.78:
				var sh: float = rng.randf_range(0.045, 0.105)
				var snow_c: Vector3 = center + n_up * (v_top + sh * 0.5 - 0.014)
				b.soft(snow_c, Vector3(ls * 0.86, sh, lz * 0.82), SNOW if count % 3 != 0 else SNOW_SOFT, rot)
			elif rng.randf() < 0.58:
				var moss_c: Vector3 = center + n_up * (v_top + 0.014) + rot.x * (ls * 0.20)
				b.ball(moss_c, Vector3(ls * 0.34, 0.055, lz * 0.32), moss_cols[count % 3], rot)
