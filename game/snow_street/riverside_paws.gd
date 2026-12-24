extends RefCounted
## 河边街坊精细肢体建模（仅 9 企鹅、10 水獭）。
## 用连续 16 点环带放样表现关节与受力侧廓，手爪为一整块曲面而非小球堆叠。
## coat/shade 为主毛色/暗毛色，sleeve/cuff 为衣料/辅助色，均为无前缀六位色码。

const N := 16


static func arm(b, species: int, side: int, coat: String, shade: String, sleeve: String, cuff: String) -> void:
	if species == 9:
		_penguin_arm(b, side, coat, sleeve, cuff)
	elif species == 10:
		_otter_arm(b, side, coat, shade, sleeve, cuff)


static func foot(b, species: int, side: int, coat: String, shade: String) -> void:
	if species == 9:
		_penguin_foot(b, side, coat)
	elif species == 10:
		_otter_foot(b, side, coat, shade)


# 沿局部 Y 由下至上传入一圈圈中心与半径，逐圈按 x=sin(a)*rx、z=cos(a)*rz 生成封闭剖面。
# a 取顺时针负角，使 _skin 的侧面与首尾封盖法线均朝外；网格键只含模块名、种类和侧别，不含颜色。
static func _loft_part(b, key: String, centers: Array, rads: Array, paint: String, mode: int = 0) -> void:
	assert(centers.size() == rads.size() and centers.size() >= 2)
	var pts := PackedVector3Array()
	for i in centers.size():
		var c: Vector3 = centers[i]
		var r: Vector2 = rads[i]
		for j in N:
			var a := -TAU * float(j) / float(N)
			var p := absf(wrapf(a, -PI, PI))
			var f := 1.0
			if mode == 1:
				# 企鹅连蹼掌：前趾弧两道浅凹口分出三瓣圆趾，外侧向踵部柔和收圆。
				f = 1.0 - 0.13 * exp(-pow((p - 0.40) / 0.13, 2.0)) - 0.05 * exp(-pow((p - 1.18) / 0.24, 2.0))
			elif mode == 2:
				# 水獭短圆趾：三道浅缝分开四只短圆趾，无蹼，趾端圆弧相连。
				f = 1.0 - 0.09 * exp(-pow(p / 0.14, 2.0)) - 0.11 * exp(-pow((p - 0.785) / 0.14, 2.0))
			elif mode == 3:
				# 袖口四道柔和织棱，随 16 点截面平顺过渡。
				f = 1.0 + 0.018 * cos(4.0 * a)
			pts.append(Vector3(c.x + sin(a) * r.x * f, c.y, c.z + cos(a) * r.y * f))
	var mesh: Mesh = b.loft(key, pts, N)
	b.part(mesh, Vector3.ZERO, paint)


# ---------------------------------------------------------------------------
# 9 企鹅：圆润水滴弧线翅膀（外深内浅）、短衣袖、深杏色厚连蹼掌（前弧两道浅凹口）
# ---------------------------------------------------------------------------

static func _penguin_arm(b, side: int, coat: String, sleeve: String, cuff: String) -> void:
	var s := float(side)
	var tag := "riverside_paws_9_arm_%d_" % side

	# 短衣袖：肩点 (s*0.456, 0.462, 0.067) 包入上衣，前端收在翅膀后上方。
	_loft_part(b, tag + "sleeve", [
		Vector3(s * 0.556, 0.405, 0.136), Vector3(s * 0.548, 0.420, 0.126),
		Vector3(s * 0.522, 0.440, 0.105), Vector3(s * 0.490, 0.458, 0.084),
		Vector3(s * 0.448, 0.470, 0.064), Vector3(s * 0.432, 0.478, 0.056),
	], [
		Vector2(0.076, 0.090), Vector2(0.082, 0.096), Vector2(0.095, 0.108),
		Vector2(0.108, 0.120), Vector2(0.120, 0.130), Vector2(0.095, 0.104),
	], "f" + sleeve)

	# 袖口织边：微凸织棱并包住袖根。
	_loft_part(b, tag + "cuff", [
		Vector3(s * 0.558, 0.395, 0.138), Vector3(s * 0.554, 0.405, 0.133),
		Vector3(s * 0.549, 0.416, 0.127), Vector3(s * 0.544, 0.425, 0.121),
	], [
		Vector2(0.078, 0.092), Vector2(0.087, 0.101),
		Vector2(0.088, 0.102), Vector2(0.080, 0.094),
	], "f" + cuff, 3)

	# 袖口上方一圈细缝线滚边。
	_loft_part(b, tag + "seam", [
		Vector3(s * 0.531, 0.433, 0.112), Vector3(s * 0.524, 0.438, 0.108), Vector3(s * 0.519, 0.443, 0.103),
	], [
		Vector2(0.095, 0.109), Vector2(0.100, 0.114), Vector2(0.101, 0.115),
	], "f" + cuff)

	# 外侧翅膀：朝下前方弯的圆润水滴桨形，最宽弦面在掌心 (s*0.593, 0.355, 0.180)。
	# 水平剖面 x 向为翼厚、z 向为翼弦，薄而圆润，不成球棒也不散成羽片。
	_loft_part(b, tag + "wing", [
		Vector3(s * 0.642, 0.206, 0.147), Vector3(s * 0.647, 0.212, 0.145),
		Vector3(s * 0.648, 0.228, 0.149), Vector3(s * 0.642, 0.252, 0.153),
		Vector3(s * 0.632, 0.284, 0.166), Vector3(s * 0.624, 0.315, 0.175),
		Vector3(s * 0.603, 0.355, 0.180), Vector3(s * 0.584, 0.384, 0.164),
		Vector3(s * 0.566, 0.412, 0.140), Vector3(s * 0.548, 0.436, 0.123),
		Vector3(s * 0.525, 0.456, 0.108),
	], [
		Vector2(0.01, 0.014), Vector2(0.026, 0.034), Vector2(0.042, 0.063),
		Vector2(0.052, 0.084), Vector2(0.063, 0.108), Vector2(0.072, 0.119),
		Vector2(0.078, 0.121), Vector2(0.075, 0.109), Vector2(0.068, 0.091),
		Vector2(0.055, 0.073), Vector2(0.043, 0.059),
	], "j" + coat)

	# 内翼与袖口相接，前缘只露一道奶白色。
	_loft_part(b, tag + "inner_wing", [
		Vector3(s * 0.610, 0.234, 0.172), Vector3(s * 0.595, 0.253, 0.182),
		Vector3(s * 0.578, 0.304, 0.205), Vector3(s * 0.553, 0.342, 0.211),
		Vector3(s * 0.537, 0.378, 0.185), Vector3(s * 0.533, 0.403, 0.151),
	], [
		Vector2(0.014, 0.028), Vector2(0.023, 0.047), Vector2(0.027, 0.064),
		Vector2(0.032, 0.071), Vector2(0.031, 0.072), Vector2(0.022, 0.060),
	], "jF4F0E6")

static func _penguin_foot(b, side: int, coat: String) -> void:
	var s := float(side)
	var tag := "riverside_paws_9_foot_%d_" % side

	# 短腿自 y=0.268 伸入上衣内部，经踝点 (s*0.372, 0.177, 约0.04) 插入脚背穹顶。
	_loft_part(b, tag + "leg", [
		Vector3(s * 0.372, 0.052, 0.110), Vector3(s * 0.372, 0.095, 0.080),
		Vector3(s * 0.372, 0.150, 0.052), Vector3(s * 0.372, 0.205, 0.038),
		Vector3(s * 0.372, 0.252, 0.036), Vector3(s * 0.372, 0.268, 0.036),
	], [
		Vector2(0.064, 0.074), Vector2(0.054, 0.058), Vector2(0.048, 0.052),
		Vector2(0.050, 0.054), Vector2(0.054, 0.058), Vector2(0.044, 0.048),
	], "j" + coat)

	# 深杏色连蹼掌鞋底沿：底面 y=0 平贴地面，包出清晰底缘厚度。
	_loft_part(b, tag + "sole", [
		Vector3(s * 0.372, 0.000, 0.125), Vector3(s * 0.372, 0.006, 0.125),
		Vector3(s * 0.372, 0.014, 0.125), Vector3(s * 0.372, 0.020, 0.125),
	], [
		Vector2(0.128, 0.184), Vector2(0.133, 0.191), Vector2(0.133, 0.191), Vector2(0.128, 0.184),
	], "jB86B2D", 1)

	# 连蹼掌主体：宽约 0.27、脚尖约 z=0.32，前弧浅两凹口形成圆润三趾连蹼，不做鸭脚长蹼。
	_loft_part(b, tag + "web", [
		Vector3(s * 0.372, 0.004, 0.125), Vector3(s * 0.372, 0.015, 0.125),
		Vector3(s * 0.372, 0.038, 0.125), Vector3(s * 0.372, 0.060, 0.125),
		Vector3(s * 0.372, 0.077, 0.125), Vector3(s * 0.372, 0.086, 0.125),
	], [
		Vector2(0.126, 0.181), Vector2(0.135, 0.194), Vector2(0.135, 0.194),
		Vector2(0.124, 0.180), Vector2(0.097, 0.146), Vector2(0.057, 0.085),
	], "jD68B3C", 1)

	# 脚背柔光。
	b.oval(Vector3(s * 0.372, 0.085, 0.140), Vector3(0.072, 0.012, 0.10), "jE9A55A")


# ---------------------------------------------------------------------------
# 10 水獭：自然顺毛小臂、轻收棕色小爪、深色短圆趾脚（区别于企鹅蹼掌）
# ---------------------------------------------------------------------------

static func _otter_arm(b, side: int, coat: String, shade: String, sleeve: String, cuff: String) -> void:
	var s := float(side)
	var tag := "riverside_paws_10_arm_%d_" % side

	# 顺毛圆袖：由肩部平顺弯向前爪后上方，肩顶埋入身体。
	_loft_part(b, tag + "sleeve", [
		Vector3(s * 0.556, 0.388, 0.138), Vector3(s * 0.548, 0.402, 0.128),
		Vector3(s * 0.522, 0.426, 0.106), Vector3(s * 0.486, 0.450, 0.082),
		Vector3(s * 0.448, 0.468, 0.062), Vector3(s * 0.434, 0.476, 0.054),
	], [
		Vector2(0.068, 0.074), Vector2(0.074, 0.080), Vector2(0.088, 0.094),
		Vector2(0.102, 0.108), Vector2(0.114, 0.120), Vector2(0.092, 0.098),
	], "f" + sleeve)

	# 袖口织边。
	_loft_part(b, tag + "cuff", [
		Vector3(s * 0.560, 0.380, 0.142), Vector3(s * 0.557, 0.388, 0.139),
		Vector3(s * 0.553, 0.396, 0.135), Vector3(s * 0.549, 0.404, 0.130),
	], [
		Vector2(0.066, 0.072), Vector2(0.073, 0.079),
		Vector2(0.074, 0.080), Vector2(0.068, 0.074),
	], "f" + cuff, 3)

	# 袖身细缝滚边。
	_loft_part(b, tag + "seam", [
		Vector3(s * 0.536, 0.413, 0.118), Vector3(s * 0.531, 0.418, 0.113), Vector3(s * 0.525, 0.423, 0.109),
	], [
		Vector2(0.083, 0.089), Vector2(0.088, 0.094), Vector2(0.088, 0.095),
	], "f" + cuff)

	# 自然顺毛小臂与轻收小爪一体放样：从袖口内顺出，掌心到 (s*0.593, 0.355, 0.180)，爪尖轻向内下收拢。
	_loft_part(b, tag + "paw", [
		Vector3(s * 0.600, 0.314, 0.194), Vector3(s * 0.602, 0.322, 0.196),
		Vector3(s * 0.598, 0.335, 0.192), Vector3(s * 0.593, 0.355, 0.180),
		Vector3(s * 0.578, 0.375, 0.162), Vector3(s * 0.560, 0.392, 0.141),
		Vector3(s * 0.550, 0.405, 0.128),
	], [
		Vector2(0.036, 0.034), Vector2(0.058, 0.056), Vector2(0.076, 0.074),
		Vector2(0.092, 0.090), Vector2(0.072, 0.070), Vector2(0.058, 0.058),
		Vector2(0.052, 0.052),
	], "j" + coat)

	# 掌心内侧软肉垫：半埋于掌心内侧面，朝向身体内侧，不妨碍手中持物。
	b.oval(Vector3(s * 0.514, 0.346, 0.184), Vector3(0.024, 0.082, 0.088), "j" + shade, Basis(Vector3.UP, s * 0.12))

	# 爪背一小块柔光。
	b.oval(Vector3(s * 0.674, 0.360, 0.176), Vector3(0.014, 0.046, 0.030), "jC89E78")


static func _otter_foot(b, side: int, coat: String, shade: String) -> void:
	var s := float(side)
	var tag := "riverside_paws_10_foot_%d_" % side

	# 短腿伸入上衣 y=0.268，踝点对准 (s*0.372, 0.177, 0.04)。
	_loft_part(b, tag + "leg", [
		Vector3(s * 0.372, 0.052, 0.108), Vector3(s * 0.372, 0.095, 0.078),
		Vector3(s * 0.372, 0.150, 0.052), Vector3(s * 0.372, 0.205, 0.038),
		Vector3(s * 0.372, 0.252, 0.036), Vector3(s * 0.372, 0.268, 0.036),
	], [
		Vector2(0.066, 0.076), Vector2(0.056, 0.060), Vector2(0.050, 0.054),
		Vector2(0.052, 0.056), Vector2(0.056, 0.060), Vector2(0.046, 0.050),
	], "j" + coat)

	# 深棕脚底垫沿：y=0 踏实接地，给脚底一圈清晰底缘细节。
	_loft_part(b, tag + "sole", [
		Vector3(s * 0.372, 0.000, 0.122), Vector3(s * 0.372, 0.006, 0.122),
		Vector3(s * 0.372, 0.014, 0.122), Vector3(s * 0.372, 0.020, 0.122),
	], [
		Vector2(0.125, 0.195), Vector2(0.131, 0.203), Vector2(0.131, 0.203), Vector2(0.126, 0.195),
	], "j5B3A2A", 2)

	# 深色短圆趾脚主体：四只短圆趾由浅缝相连，饱满厚实但绝不散成球粒。
	_loft_part(b, tag + "foot", [
		Vector3(s * 0.372, 0.004, 0.122), Vector3(s * 0.372, 0.015, 0.122),
		Vector3(s * 0.372, 0.040, 0.122), Vector3(s * 0.372, 0.064, 0.122),
		Vector3(s * 0.372, 0.080, 0.122), Vector3(s * 0.372, 0.088, 0.122),
	], [
		Vector2(0.123, 0.191), Vector2(0.132, 0.205), Vector2(0.132, 0.205),
		Vector2(0.121, 0.188), Vector2(0.095, 0.148), Vector2(0.058, 0.090),
	], "j" + shade, 2)

	# 脚背顺毛柔光，与腿部毛色呼应。
	b.oval(Vector3(s * 0.372, 0.087, 0.136), Vector3(0.070, 0.012, 0.10), "j" + coat)
