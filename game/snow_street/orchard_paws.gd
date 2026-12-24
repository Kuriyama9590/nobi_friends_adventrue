extends RefCounted
## 小羊（7）与梅花鹿（11）的前蹄臂与后肢建模。
## 仅使用 loft 连续曲面与 part 组合，几何只随物种与左右侧变化，颜色通过 paint 传入。

const SEGMENTS := 16
const DEER_HOOF := "4E3528"
const DEER_CREAM := "F3E8D4"
const SHEEP_HOOF := "AE8460"


static func arm(b, species: int, side: int, coat: String, shade: String, sleeve: String, cuff: String) -> void:
	if species == 7:
		_sheep_arm(b, side, coat, shade, sleeve, cuff)
	elif species == 11:
		_deer_arm(b, side, coat, shade, sleeve, cuff)


static func foot(b, species: int, side: int, coat: String, shade: String) -> void:
	if species == 7:
		_sheep_foot(b, side, coat, shade)
	elif species == 11:
		_deer_foot(b, side, coat, shade)


static func _mix(a: String, b: String, t: float) -> String:
	return Color(a).lerp(Color(b), t).to_html(false)


static func _sec(p: Vector3, rx: float, rz: float, cf: float = 0.0, cr: float = 0.0, cs: float = 0.0, hp: float = 0.0, fw: float = 0.0, wy: float = 0.0) -> Dictionary:
	return {"p": p, "rx": rx, "rz": rz, "cf": cf, "cr": cr, "cs": cs, "hp": hp, "fw": fw, "wy": wy}


static func _cr_vec(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


static func _cr_f(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


static func _sample(sections: Array, key: String, index: int, last: int) -> float:
	return sections[clampi(index, 0, last)][key] as float


static func _sample_v(sections: Array, index: int, last: int) -> Vector3:
	return sections[clampi(index, 0, last)]["p"] as Vector3


static func _loft_points(sections: Array, sub: int, flat_bottom: bool, side: int) -> PackedVector3Array:
	var centers: Array[Vector3] = []
	var rxs: Array[float] = []
	var rzs: Array[float] = []
	var cfs: Array[float] = []
	var crs: Array[float] = []
	var css: Array[float] = []
	var hps: Array[float] = []
	var fws: Array[float] = []
	var wys: Array[float] = []
	var n := sections.size()
	for i in n - 1:
		for k in sub:
			var t := float(k) / float(sub)
			centers.append(_cr_vec(_sample_v(sections, i - 1, n - 1), _sample_v(sections, i, n - 1), _sample_v(sections, i + 1, n - 1), _sample_v(sections, i + 2, n - 1), t))
			rxs.append(maxf(.012, _cr_f(_sample(sections, "rx", i - 1, n - 1), _sample(sections, "rx", i, n - 1), _sample(sections, "rx", i + 1, n - 1), _sample(sections, "rx", i + 2, n - 1), t)))
			rzs.append(maxf(.012, _cr_f(_sample(sections, "rz", i - 1, n - 1), _sample(sections, "rz", i, n - 1), _sample(sections, "rz", i + 1, n - 1), _sample(sections, "rz", i + 2, n - 1), t)))
			cfs.append(maxf(0.0, _cr_f(_sample(sections, "cf", i - 1, n - 1), _sample(sections, "cf", i, n - 1), _sample(sections, "cf", i + 1, n - 1), _sample(sections, "cf", i + 2, n - 1), t)))
			crs.append(maxf(0.0, _cr_f(_sample(sections, "cr", i - 1, n - 1), _sample(sections, "cr", i, n - 1), _sample(sections, "cr", i + 1, n - 1), _sample(sections, "cr", i + 2, n - 1), t)))
			css.append(maxf(0.0, _cr_f(_sample(sections, "cs", i - 1, n - 1), _sample(sections, "cs", i, n - 1), _sample(sections, "cs", i + 1, n - 1), _sample(sections, "cs", i + 2, n - 1), t)))
			hps.append(_cr_f(_sample(sections, "hp", i - 1, n - 1), _sample(sections, "hp", i, n - 1), _sample(sections, "hp", i + 1, n - 1), _sample(sections, "hp", i + 2, n - 1), t))
			fws.append(_cr_f(_sample(sections, "fw", i - 1, n - 1), _sample(sections, "fw", i, n - 1), _sample(sections, "fw", i + 1, n - 1), _sample(sections, "fw", i + 2, n - 1), t))
			wys.append(_cr_f(_sample(sections, "wy", i - 1, n - 1), _sample(sections, "wy", i, n - 1), _sample(sections, "wy", i + 1, n - 1), _sample(sections, "wy", i + 2, n - 1), t))
	var last_r := n - 1
	centers.append(_sample_v(sections, last_r, last_r))
	rxs.append(_sample(sections, "rx", last_r, last_r))
	rzs.append(_sample(sections, "rz", last_r, last_r))
	cfs.append(maxf(0.0, _sample(sections, "cf", last_r, last_r)))
	crs.append(maxf(0.0, _sample(sections, "cr", last_r, last_r)))
	css.append(maxf(0.0, _sample(sections, "cs", last_r, last_r)))
	hps.append(_sample(sections, "hp", last_r, last_r))
	fws.append(_sample(sections, "fw", last_r, last_r))
	wys.append(_sample(sections, "wy", last_r, last_r))

	var total := centers.size()
	var out := PackedVector3Array()
	out.resize(total * SEGMENTS)
	for r in total:
		var tangent := centers[mini(r + 1, total - 1)] - centers[maxi(r - 1, 0)]
		if tangent.length_squared() < 0.000001:
			tangent = Vector3.UP
		# 蹄尖向前伸得比踝关节远。截面若沿中心连线旋转，后跟会从地面下翻出来。
		# 足部保持水平切片，弯曲由各层中心和半径表示。
		var up := Vector3.UP if centers[r].y<.228 else tangent.normalized()
		var z_axis := Vector3(0.0, 0.0, 1.0) - up * up.z
		if z_axis.length_squared() < 0.000001:
			z_axis = Vector3(0.0, 1.0, 0.0)
		z_axis = z_axis.normalized()
		var x_axis := up.cross(z_axis)
		var rx := rxs[r]
		var rz := rzs[r]
		var cf := minf(cfs[r], rz * 0.75)
		var cr := minf(crs[r], rz * 0.5)
		var cs := css[r]
		var hp := hps[r]
		var fw := fws[r]
		var wy := wys[r]
		var ring: Array[Vector3] = []
		ring.resize(SEGMENTS)
		for j in SEGMENTS:
			var a := TAU * float(j) / float(SEGMENTS)
			var sa := sin(a)
			var ca := cos(a)
			var lx := sa * rx * (1.0 + fw * ca)
			var lz := ca * rz
			if ca < 0.0:
				lz -= hp * pow(-ca, 1.5)
			var d0 := wrapf(a, -PI, PI)
			lz -= cf * exp(-(d0 * d0) / 0.08)
			var dp := wrapf(a - PI, -PI, PI)
			lz += cr * exp(-(dp * dp) / 0.08)
			var s1 := wrapf(a - PI * 0.5, -PI, PI)
			var s2 := wrapf(a + PI * 0.5, -PI, PI)
			lx -= signf(sa) * cs * (exp(-(s1 * s1) / 0.0968) + exp(-(s2 * s2) / 0.0968))
			var pt: Vector3 = centers[r] + x_axis * lx + z_axis * lz + Vector3(0.0, wy * ca, 0.0)
			if r == 0 and flat_bottom:
				pt.y = 0.0
			ring[j] = pt
		for j in SEGMENTS:
			var src := ring[j] if side >= 0 else ring[(SEGMENTS - j) % SEGMENTS]
			if side >= 0:
				out[r * SEGMENTS + j] = src
			else:
				out[r * SEGMENTS + j] = Vector3(-src.x, src.y, src.z)
	return out


static func _put(b, key: String, sections: Array, paint: String, sub: int = 3, flat_bottom: bool = false, side: int = 1) -> void:
	var mesh: Mesh = b.loft(key, _loft_points(sections, sub, flat_bottom, side), SEGMENTS)
	b.part(mesh, Vector3.ZERO, paint)


static func _deer_arm(b, side: int, coat: String, shade: String, sleeve: String, cuff: String) -> void:
	# 手心精确落在 (side*.593, .355, .18)，双瓣深咖圆钝前蹄，手掌宽约 .204。
	_put(b, "orchard_a11_hoof_%d" % side, [
		_sec(Vector3(0.598, 0.300, 0.195), 0.028, 0.026, 0.004),
		_sec(Vector3(0.597, 0.309, 0.192), 0.072, 0.058, 0.016),
		_sec(Vector3(0.595, 0.324, 0.187), 0.098, 0.080, 0.030, 0.0, 0.007),
		_sec(Vector3(0.593, 0.355, 0.180), 0.102, 0.083, 0.034, 0.0, 0.008, 0.0, 0.05),
		_sec(Vector3(0.589, 0.374, 0.170), 0.091, 0.075, 0.026, 0.0, 0.006),
		_sec(Vector3(0.585, 0.388, 0.162), 0.072, 0.060, 0.016),
	], "j" + DEER_HOOF, 3, false, side)

	# 暖白短袜桥接蹄冠与袖口，两端收小藏进相邻曲面。
	_put(b, "orchard_a11_sock_%d" % side, [
		_sec(Vector3(0.592, 0.354, 0.178), 0.076, 0.062),
		_sec(Vector3(0.589, 0.366, 0.170), 0.087, 0.073),
		_sec(Vector3(0.585, 0.384, 0.160), 0.088, 0.074),
		_sec(Vector3(0.579, 0.402, 0.150), 0.080, 0.068),
	], "j" + _mix(DEER_CREAM, shade, 0.08), 3, false, side)

	# 针织袖口收在前蹄后上方，下唇包住腕袜、上口藏入衣袖。
	_put(b, "orchard_a11_cuff_%d" % side, [
		_sec(Vector3(0.587, 0.367, 0.165), 0.080, 0.080),
		_sec(Vector3(0.584, 0.375, 0.161), 0.100, 0.100),
		_sec(Vector3(0.578, 0.388, 0.152), 0.103, 0.103),
		_sec(Vector3(0.571, 0.399, 0.143), 0.099, 0.100),
		_sec(Vector3(0.567, 0.405, 0.139), 0.091, 0.092),
	], "f" + cuff, 3, false, side)

	# 袖口织边凸线，端面全部埋入袖口内部。
	_put(b, "orchard_a11_welt_%d" % side, [
		_sec(Vector3(0.585, 0.372, 0.163), 0.095, 0.095),
		_sec(Vector3(0.583, 0.376, 0.160), 0.105, 0.105),
		_sec(Vector3(0.581, 0.380, 0.158), 0.105, 0.105),
		_sec(Vector3(0.579, 0.384, 0.156), 0.096, 0.096),
	], "f" + _mix(cuff, "3B2B22", 0.12), 2, false, side)

	# 衣袖从袖口内连续过渡到肩点 (side*.456, .462, .067) 并伸入躯干内部。
	_put(b, "orchard_a11_sleeve_%d" % side, [
		_sec(Vector3(0.570, 0.392, 0.146), 0.088, 0.089),
		_sec(Vector3(0.566, 0.404, 0.141), 0.098, 0.099),
		_sec(Vector3(0.552, 0.416, 0.126), 0.105, 0.106),
		_sec(Vector3(0.520, 0.435, 0.102), 0.108, 0.110),
		_sec(Vector3(0.476, 0.456, 0.077), 0.113, 0.115),
		_sec(Vector3(0.432, 0.480, 0.050), 0.090, 0.092),
	], "f" + sleeve, 3, false, side)


static func _sheep_arm(b, side: int, coat: String, shade: String, sleeve: String, cuff: String) -> void:
	# 小羊手掌略肉乎（宽约 .216），温润浅咖小蹄与柔和小分趾缝。
	_put(b, "orchard_a7_hoof_%d" % side, [
		_sec(Vector3(0.598, 0.296, 0.196), 0.032, 0.030, 0.004),
		_sec(Vector3(0.597, 0.307, 0.193), 0.080, 0.064, 0.014),
		_sec(Vector3(0.595, 0.324, 0.188), 0.107, 0.087, 0.024, 0.0, 0.005),
		_sec(Vector3(0.593, 0.355, 0.180), 0.108, 0.090, 0.028, 0.0, 0.006, 0.0, 0.05),
		_sec(Vector3(0.589, 0.376, 0.170), 0.098, 0.083, 0.020),
		_sec(Vector3(0.585, 0.390, 0.162), 0.076, 0.064),
	], "j" + SHEEP_HOOF, 3, false, side)

	# 腕部羊绒绒毛包住蹄冠，接口藏入袖口。
	_put(b, "orchard_a7_wrist_%d" % side, [
		_sec(Vector3(0.592, 0.358, 0.177), 0.090, 0.074),
		_sec(Vector3(0.590, 0.370, 0.172), 0.100, 0.083),
		_sec(Vector3(0.586, 0.386, 0.161), 0.101, 0.084),
		_sec(Vector3(0.580, 0.400, 0.150), 0.088, 0.076),
	], "j" + coat, 3, false, side)

	# 软羊绒袖口：厚枕形圆滚轮廓，上下端分别收进绒毛与衣袖。
	_put(b, "orchard_a7_cuff_%d" % side, [
		_sec(Vector3(0.587, 0.372, 0.166), 0.094, 0.094),
		_sec(Vector3(0.584, 0.380, 0.161), 0.114, 0.114),
		_sec(Vector3(0.579, 0.390, 0.154), 0.120, 0.120),
		_sec(Vector3(0.573, 0.401, 0.146), 0.114, 0.114),
		_sec(Vector3(0.569, 0.409, 0.141), 0.094, 0.095),
	], "f" + cuff, 3, false, side)

	# 双道细腻羊绒罗纹，波谷藏进袖口本体形成织边与缝线层次。
	_put(b, "orchard_a7_rib_%d" % side, [
		_sec(Vector3(0.585, 0.377, 0.163), 0.106, 0.106),
		_sec(Vector3(0.583, 0.381, 0.160), 0.118, 0.118),
		_sec(Vector3(0.581, 0.385, 0.158), 0.110, 0.110),
		_sec(Vector3(0.578, 0.389, 0.155), 0.121, 0.121),
		_sec(Vector3(0.576, 0.393, 0.152), 0.108, 0.108),
	], "f" + _mix(cuff, "5A4638", 0.08), 2, false, side)

	# 略蓬松的冬装衣袖，肩根伸入躯干。
	_put(b, "orchard_a7_sleeve_%d" % side, [
		_sec(Vector3(0.569, 0.398, 0.142), 0.096, 0.097),
		_sec(Vector3(0.564, 0.408, 0.136), 0.112, 0.113),
		_sec(Vector3(0.548, 0.422, 0.122), 0.120, 0.121),
		_sec(Vector3(0.516, 0.440, 0.098), 0.121, 0.123),
		_sec(Vector3(0.474, 0.458, 0.075), 0.124, 0.126),
		_sec(Vector3(0.430, 0.482, 0.048), 0.098, 0.100),
	], "f" + sleeve, 3, false, side)


static func _deer_foot(b, side: int, coat: String, shade: String) -> void:
	# 纤巧后肢主毛干：踝心精确在 (side*.372, .177, .04)，腿根伸到 y=.296 上衣内。
	_put(b, "orchard_f11_leg_%d" % side, [
		_sec(Vector3(0.372, 0.138, 0.046), 0.082, 0.084),
		_sec(Vector3(0.372, 0.177, 0.040), 0.094, 0.098, 0.0, 0.0, 0.0, 0.004),
		_sec(Vector3(0.370, 0.215, 0.034), 0.099, 0.104, 0.0, 0.0, 0.0, 0.004),
		_sec(Vector3(0.368, 0.255, 0.030), 0.108, 0.112, 0.0, 0.0, 0.0, 0.003),
		_sec(Vector3(0.366, 0.296, 0.028), 0.102, 0.106),
	], "j" + coat, 3, false, side)

	# 暖棕白袜：袜口前高后低带波浪弧度过渡，上口翻边藏入腿毛内。
	_put(b, "orchard_f11_sock_%d" % side, [
		_sec(Vector3(0.372, 0.100, 0.064), 0.080, 0.080),
		_sec(Vector3(0.372, 0.118, 0.055), 0.100, 0.096),
		_sec(Vector3(0.372, 0.155, 0.044), 0.102, 0.099, 0.0, 0.0, 0.0, 0.008),
		_sec(Vector3(0.372, 0.182, 0.040), 0.102, 0.099, 0.0, 0.0, 0.0, 0.010),
		_sec(Vector3(0.372, 0.202, 0.036), 0.103, 0.100, 0.0, 0.0, 0.0, 0.010, 0.0, 0.012),
		_sec(Vector3(0.371, 0.210, 0.034), 0.090, 0.088, 0.0, 0.0, 0.0, 0.0, 0.0, 0.012),
	], "j" + DEER_CREAM, 3, false, side)

	# 蹄冠到白袜的柔和过渡色带，下端藏进蹄壁、上端藏进白袜。
	_put(b, "orchard_f11_pastern_%d" % side, [
		_sec(Vector3(0.372, 0.046, 0.128), 0.124, 0.172),
		_sec(Vector3(0.372, 0.062, 0.112), 0.124, 0.158, 0.020),
		_sec(Vector3(0.372, 0.084, 0.092), 0.112, 0.126, 0.012),
		_sec(Vector3(0.372, 0.106, 0.072), 0.105, 0.108, 0.008),
		_sec(Vector3(0.372, 0.124, 0.056), 0.093, 0.096),
	], "j" + _mix(_mix(DEER_CREAM, shade, 0.25), DEER_HOOF, 0.28), 3, false, side)

	# 袜口外一圈暗毛过渡绒边，呼应踝后毛色过渡（前高后低的暖棕过渡）。
	_put(b, "orchard_f11_hem_%d" % side, [
		_sec(Vector3(0.371, 0.192, 0.036), 0.099, 0.096, 0.0, 0.0, 0.0, 0.008, 0.0, 0.012),
		_sec(Vector3(0.371, 0.198, 0.036), 0.1055, 0.1025, 0.0, 0.0, 0.0, 0.010, 0.0, 0.012),
		_sec(Vector3(0.370, 0.204, 0.035), 0.105, 0.102, 0.0, 0.0, 0.0, 0.010, 0.0, 0.012),
		_sec(Vector3(0.370, 0.211, 0.034), 0.092, 0.089, 0.0, 0.0, 0.0, 0.0, 0.0, 0.012),
	], "j" + _mix(coat, DEER_CREAM, 0.45), 2, false, side)

	# 双瓣前脚蹄：平底 y=0 踏实接地，长 .389、宽 .27、脚尖 z≈.32，
	# 正面中缝清晰、两侧一点点分趾凹缝，蹄尖深咖圆钝不用黑色。
	_put(b, "orchard_f11_hoof_%d" % side, [
		_sec(Vector3(0.372, 0.000, 0.138), 0.136, 0.202, 0.052, 0.006, 0.005, 0.0, 0.10),
		_sec(Vector3(0.372, 0.014, 0.138), 0.144, 0.211, 0.060, 0.008, 0.007, 0.0, 0.10),
		_sec(Vector3(0.372, 0.034, 0.135), 0.142, 0.205, 0.060, 0.008, 0.008, 0.0, 0.10),
		_sec(Vector3(0.372, 0.050, 0.126), 0.132, 0.184, 0.048, 0.007, 0.006, 0.0, 0.10),
		_sec(Vector3(0.372, 0.064, 0.110), 0.114, 0.150, 0.032, 0.004, 0.004, 0.0, 0.08),
		_sec(Vector3(0.372, 0.078, 0.096), 0.094, 0.114, 0.016),
	], "j" + DEER_HOOF, 3, true, side)


static func _sheep_foot(b, side: int, coat: String, shade: String) -> void:
	# 小羊肉乎乎的绒腿：踝心 (side*.372, .177, .04)，腿根伸入上衣 y=.302。
	_put(b, "orchard_f7_leg_%d" % side, [
		_sec(Vector3(0.372, 0.104, 0.056), 0.105, 0.108),
		_sec(Vector3(0.372, 0.126, 0.050), 0.118, 0.120),
		_sec(Vector3(0.372, 0.155, 0.042), 0.120, 0.122, 0.0, 0.0, 0.0, 0.004),
		_sec(Vector3(0.372, 0.177, 0.040), 0.119, 0.122, 0.0, 0.0, 0.0, 0.005),
		_sec(Vector3(0.370, 0.220, 0.034), 0.122, 0.126),
		_sec(Vector3(0.368, 0.265, 0.030), 0.128, 0.130),
		_sec(Vector3(0.366, 0.302, 0.028), 0.116, 0.118),
	], "j" + coat, 3, false, side)

	# 踝部一圈柔软羊绒绒卷，连续环带贴合腿干而非堆球。
	_put(b, "orchard_f7_roll_%d" % side, [
		_sec(Vector3(0.372, 0.176, 0.041), 0.114, 0.115),
		_sec(Vector3(0.372, 0.184, 0.040), 0.128, 0.129, 0.0, 0.0, 0.0, 0.004),
		_sec(Vector3(0.372, 0.194, 0.039), 0.130, 0.131, 0.0, 0.0, 0.0, 0.006),
		_sec(Vector3(0.371, 0.204, 0.037), 0.126, 0.127),
		_sec(Vector3(0.371, 0.212, 0.035), 0.113, 0.114),
	], "j" + _mix(coat, shade, 0.12), 3, false, side)

	# 蹄上短绒过渡，把浅咖小蹄柔和接进奶白羊毛。
	_put(b, "orchard_f7_pastern_%d" % side, [
		_sec(Vector3(0.372, 0.042, 0.130), 0.126, 0.176),
		_sec(Vector3(0.372, 0.058, 0.112), 0.134, 0.162, 0.016),
		_sec(Vector3(0.372, 0.078, 0.090), 0.118, 0.132, 0.010),
		_sec(Vector3(0.372, 0.100, 0.072), 0.112, 0.116),
		_sec(Vector3(0.372, 0.120, 0.056), 0.095, 0.100),
	], "j" + _mix(coat, SHEEP_HOOF, 0.42), 3, false, side)

	# 温润浅咖小蹄：略宽于鹿蹄、分趾更柔和，圆钝深一度浅咖不压抑。
	_put(b, "orchard_f7_hoof_%d" % side, [
		_sec(Vector3(0.372, 0.000, 0.138), 0.138, 0.202, 0.036, 0.005, 0.004, 0.0, 0.10),
		_sec(Vector3(0.372, 0.014, 0.138), 0.147, 0.211, 0.044, 0.006, 0.005, 0.0, 0.10),
		_sec(Vector3(0.372, 0.032, 0.134), 0.146, 0.206, 0.046, 0.006, 0.006, 0.0, 0.10),
		_sec(Vector3(0.372, 0.048, 0.124), 0.136, 0.188, 0.038, 0.005, 0.005, 0.0, 0.10),
		_sec(Vector3(0.372, 0.062, 0.108), 0.118, 0.150, 0.024, 0.004, 0.004),
		_sec(Vector3(0.372, 0.076, 0.094), 0.098, 0.118, 0.012),
	], "j" + _mix(SHEEP_HOOF, shade, 0.05), 3, true, side)
