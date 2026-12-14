extends RefCounted

## 正面日常动作。只依赖角色和当前帧，拖动时间轴时不会保留上一帧的姿势。
const Art = preload("res://actor/art.gd")
const CLIPS := {
	"nod": {"title": "点头", "frames": 32, "cels": [
		[0.0,"smile","抬头"], [0.16,"blink","点一下"], [0.33,"smile","抬眼"],
		[0.5,"beam","再点一下"], [0.76,"smile","站好"]]},
	"shake": {"title": "摇头", "frames": 36, "cels": [
		[0.0,"smile","准备"], [0.1,"doubt","向左"], [0.29,"brace","向右"],
		[0.49,"brace","再向左"], [0.69,"doubt","回正"], [0.88,"smile","放松"]]},
	"wonder": {"title": "疑惑", "frames": 48, "cels": [
		[0.0,"smile","听见动静"], [0.11,"blink","眨眼"], [0.2,"puzzled","歪头"],
		[0.39,"puzzled","托腮"], [0.77,"blink","想一想"], [0.86,"smile","放手"]]},
	"clap": {"title": "鼓掌", "frames": 40, "cels": [
		[0.0,"smile","准备"], [0.1,"beam","张开"], [0.2,"laugh","第一拍"],
		[0.3,"beam","张开"], [0.4,"laugh","第二拍"], [0.5,"beam","张开"],
		[0.6,"laugh","第三拍"], [0.7,"beam","张开"], [0.8,"laugh","第四拍"],
		[0.9,"smile","收手"]]},
	"heart": {"title": "比心", "frames": 48, "cels": [
		[0.0,"smile","准备"], [0.13,"blink","合爪"], [0.28,"beam","捧起爱心"],
		[0.52,"laugh","送给你"], [0.73,"beam","目送"], [0.88,"smile","放手"]]},
	"yawn": {"title": "打哈欠", "frames": 56, "cels": [
		[0.0,"smile","准备"], [0.09,"sleep","犯困"], [0.23,"inhale","抬爪"],
		[0.38,"yawn","打哈欠"], [0.64,"inhale","呼气"], [0.75,"sleep","抿嘴"],
		[0.91,"smile","睁眼"]]},
	"doze": {"title": "打盹", "frames": 72, "cels": [
		[0.0,"smile","准备"], [0.08,"blink","垂眼"], [0.17,"sleep","枕着爪子"],
		[0.37,"sleep","呼吸"], [0.68,"sleep","脑袋一沉"], [0.79,"wow","惊醒"],
		[0.87,"blink","缓一缓"], [0.94,"smile","站好"]]},
	"eat": {"title": "吃东西", "frames": 72, "cels": [
		[0.0,"smile","准备"], [0.07,"smile","拿起饼干"], [0.2,"bite","张嘴"],
		[0.25,"chew","咬一口"], [0.34,"munch","嚼一嚼"], [0.46,"chew","再嚼嚼"],
		[0.56,"bite","张嘴"], [0.625,"chew","最后一口"], [0.72,"munch","鼓起脸"],
		[0.81,"blink","咽下"], [0.86,"beam","好吃"], [0.97,"smile","放手"]]},
	"nap": {"title": "趴睡", "frames": 96, "cels": [
		[0.0,"smile","准备"], [0.05,"blink","犯困"], [0.14,"sleep","闭眼"],
		[0.24,"sleep","入睡"], [0.34,"sleep","呼吸"], [0.75,"blink","睡醒"],
		[0.81,"smile","抬头"], [0.9,"beam","起身"], [0.96,"smile","站好"]]}
}
const EMPHASIS := {"Nobi": 1.0, "Bobo": 0.82, "Bibi": 0.89, "Banban": 0.93, "Yesbi": 1.12}
const APRICOT := Color("f8ad36")
const BLUE := Color("5889bb")
var rest := 0.0
var squash := 0.0
var cheeks := 0.0
var height := 1.0
var tilt := 0.0
var offset := Vector2.ZERO
var _clip := ""
var _time := 0.0
var _small := false
var _pose := 0.0
var _accent := 0.0


func _hold(start: float, up: float, down: float, end: float) -> float:
	return smoothstep(start, up, _time) * (1.0 - smoothstep(down, end, _time))


func sample(clip: String, hero: String, t: float) -> void:
	_clip = clip
	_time = t
	_small = hero == "Yesbi"
	var k: float = EMPHASIS[hero]
	offset = Vector2.ZERO
	tilt = 0
	height = 1
	_accent = 0
	cheeks = 0
	rest = 0
	squash = 0
	match clip:
		"nod":
			_pose = _hold(0.02, 0.2, 0.69, 0.94)
			_accent = _hold(0.09, 0.23, 0.25, 0.41) + 0.83 * _hold(0.44, 0.59, 0.63, 0.83)
			height += k * (0.03 * _pose - (0.16 if _small else 0.10) * _accent)
			offset.y = (12 * _accent - 3 * _pose) * k
			tilt = 2.5 * _accent * k
		"shake":
			_pose = _hold(0.01, 0.17, 0.66, 0.93)
			_accent = -sin(5 * PI * (t - 0.09)) * _pose
			offset.x = 10 * _accent * k
			tilt = (4 if _small else 6) * _accent * k
		"wonder":
			_pose = _hold(0.1, 0.34, 0.73, 0.95)
			_accent = _hold(0.24, 0.39, 0.73, 0.84)
			tilt = (18 * _pose - 4 * _hold(0, 0.1, 0.11, 0.21)) * k
			# 绕下巴附近转动，抬高的一侧也始终盖住肩线。
			var pivot := Vector2(0, 35)
			offset = pivot - pivot.rotated(deg_to_rad(tilt)) + Vector2(0, 5 * _pose)
			height += 0.02 * _pose
		"clap":
			_pose = _hold(0, 0.1, 0.86, 0.975)
			# 每八帧合掌一次，四个拍点前后各四帧张开、回收。
			if t >= 0.1 and t <= 0.9:
				_accent = smoothstep(0.08, 0.99, 0.5 + 0.5 * cos(TAU * t * 5))
			height += (0.024 * _pose - 0.053 * _accent) * k
			tilt = 4.2 * sin(3 * PI * t) * _pose * k
		"heart":
			_pose = _hold(0.02, 0.25, 0.73, 0.97)
			_accent = _hold(0.43, 0.62, 0.71, 0.95)
			tilt = (-12 * _pose + 18 * _accent) * k
			height += (0.09 * _hold(0.38, 0.55, 0.59, 0.77) - 0.078 * _hold(0.03, 0.21, 0.3, 0.48)) * k
		"yawn":
			_pose = _hold(0.07, 0.35, 0.65, 0.9)
			_accent = _hold(0.23, 0.45, 0.57, 0.76)
			height += k * (0.116 * _accent - 0.055 * _pose)
			tilt = -10 * _pose * k
			offset.y = -5 * _accent
		"eat":
			_pose = _hold(0, 0.14, 0.71, 0.92)
			_accent = _hold(0.14, 0.24, 0.26, 0.34) + _hold(0.52, 0.62, 0.65, 0.74)
			var chewing := _hold(0.25, 0.31, 0.49, 0.55) + _hold(0.63, 0.68, 0.78, 0.84)
			var bob := chewing * sin(16 * PI * t)
			cheeks = chewing * (0.84 + 0.16 * cos(16 * PI * t))
			height += k * (0.008 * (chewing + bob) - 0.05 * _accent + 0.04 * _hold(0.8, 0.87, 0.89, 0.97))
			offset.y = 4 * _accent - 2 * bob
			tilt = k * (4 * sin(TAU * t) * _pose + 2 * bob - 7 * _hold(0.79, 0.88, 0.9, 0.98))
		"doze":
			_pose = _hold(0.035, 0.25, 0.74, 0.85)
			_accent = _hold(0.65, 0.74, 0.75, 0.81)
			var wake := _hold(0.76, 0.82, 0.83, 0.94)
			var breath := cos(TAU * 3 * (t - 0.32))
			height += (0.016 * breath - 0.091) * _pose - 0.047 * _accent + wake * 0.058
			tilt = ((15 + 2 * breath) * _pose + 8 * _accent - 6 * wake) * k
			offset = Vector2(7, 5) * _pose
		"nap":
			# 前爪先触地，再把下巴放上去。起身时先抬头再收爪。
			_pose = _hold(0.03, 0.19, 0.81, 0.96)
			rest = _hold(0.05, 0.25, 0.76, 0.94)
			var breath := sin(TAU * (t - 0.27) * 4.0) * _hold(0.26, 0.32, 0.71, 0.77)
			var settle := _hold(0.16, 0.244, 0.25, 0.31)
			if _small:
				# 先在脚尖上晃一下，失去平衡后加速倒下。着地时短暂压缩，再松开。
				var fall := clampf((t - 0.085) / 0.155, 0, 1)
				rest = fall * fall * (1 - smoothstep(0.765, 0.94, t))
				var rock := 8 * _hold(0.0, 0.06, 0.065, 0.14) + 5 * _hold(0.89, 0.94, 0.946, 0.982)
				var impact := _hold(0.216, 0.248, 0.255, 0.305)
				var bounce := _hold(0.255, 0.3, 0.305, 0.355)
				tilt = rock - 86 * rest - 4 * impact + 4 * bounce + 0.65 * breath
				squash = 0.08 * rest + 0.11 * impact - 0.028 * bounce - 0.014 * breath
				offset.x = (73 * (1 - rest) + 5) * sin(deg_to_rad(tilt))
			else:
				tilt = (-3.3 * k + 0.65 * breath) * rest
				offset = Vector2(-22 * rest, 50 * rest + 3 * settle - 1.6 * breath)
			return
	if _small:
		# 胡萝卜的脸也是身体，绕下端旋转，脚掌留在原地。
		tilt *= 0.78
		var a := deg_to_rad(tilt)
		offset = Vector2(94 * sin(a), 94 * (1.0 - cos(a)) + 8 * absf(sin(a)))


func carrot_foot(side: float) -> Vector2:
	return Vector2((29 - 9 * rest) * side, 98 - 4 * rest)


func pose_hand(bone: Bone2D, side: float, head: Transform2D) -> void:
	if _pose <= 0.0:
		return
	var right := side > 0
	var target: Vector2
	var angle := -32.0
	match _clip:
		"nod":
			target = Vector2(side * (33 if _small else 39), 60 - _accent * 5)
		"shake":
			# 爪子自然下垂，不跟着头左右甩。
			return
		"nap":
			if _small:
				# 收起双爪贴着肚子，倒下时跟着身体一起转。
				var palm := Vector2(58 * side, 40).lerp(Vector2(-8 + side * 13, 49 + side * 3), _pose)
				bone.position = head * palm
				bone.rotation = head.get_rotation()
				return
			var center := Vector2(-22 + side * 45, 32)
			bone.rotation_degrees = side * lerpf(18, -6, _pose)
			if _pose > 0.12:
				bone.get_node("Paw").set_layer(7)
				center -= Vector2(7 * side, 1).rotated(bone.rotation)
			bone.position = bone.position.lerp(center, _pose)
			return
		"wonder":
			if not right:
				return
			target = Vector2(32, 37) if _small else Vector2(51, 39)
			angle = -58
		"clap":
			var separation := lerpf(44 if _small else 56, 10 if _small else 14, _accent)
			target = Vector2(side * separation, (68 if _small else 62) - 3 * _accent)
			angle = -66
		"heart":
			var spread := lerpf(27 if _small else 35, 55 if _small else 71, _accent)
			target = Vector2(side * spread, (70 if _small else 65) - 36 * _accent)
			angle = -34 - 39 * _accent
		"yawn":
			if not right:
				return
			target = Vector2(12, 44) if _small else Vector2(14, 41)
			angle = -65
		"eat":
			target = _cookie_center() + Vector2(side * (19 if _small else 23), 7)
			if _time > 0.625:
				target = target.lerp(Vector2(side * (36 if _small else 51), 40), smoothstep(0.625, 0.73, _time))
			angle = -55
		"doze":
			target = Vector2(33 if _small else 49, 42 if right else 63)
			angle = -74 if right else -30
	# 普通爪子的中心与骨骼原点相差 (±7, 1)。按爪心对齐，拍手时两边才会相接。
	bone.rotation_degrees = side * lerpf(18, angle, _pose)
	if _pose > 0.15:
		bone.get_node("Paw").set_layer(7)
		if not _small:
			target -= Vector2(side * 7, 1).rotated(bone.rotation - head.get_rotation())
	bone.position = bone.position.lerp(head * target, _pose)


func draw(fx: Node2D, face: Transform2D) -> void:
	var t := _time
	match _clip:
		"nod":
			if _accent > 0.15:
				for i in 2:
					var p := Vector2(-99 - i*9, -161 + 11 * _accent + 4 * i)
					_line(fx, PackedVector2Array([p, p + Vector2(2, 13) * _accent]), APRICOT, 4.4)
		"shake":
			if absf(_accent) > 0.12:
				var side := signf(_accent)
				var p := Vector2(side * (82 if _small else 112), -112)
				for j in 2:
					var mid := p + Vector2(9 * side * j, 0)
					var radius := (18 - 5 * j) * absf(_accent)
					var curve := Art._curve([0,-radius, side*5,-radius*0.55, side*5,radius*0.55, 0,radius], mid)
					_line(fx, curve, BLUE, 3.4)
		"wonder":
			if _accent > 0.02:
				var p := Vector2(-110, -179 - _accent * 5 + sin(t * TAU * 2) * 3)
				fx.draw_set_transform(p, -0.22, Vector2.ONE * _accent)
				var hook := Art._curve([-13,-8, -14,-28, 17,-28, 14,-9, 12,1, 0,0, 0,9])
				_line(fx, hook, Color("995932"), 11)
				_line(fx, hook, Art.GOLD, 5.6)
				fx.draw_circle(Vector2(0,21), 6, Color("995932"), true, -1, true)
				fx.draw_circle(Vector2(0,21), 3.5, Art.GOLD, true, -1, true)
				fx.draw_set_transform(Vector2.ZERO)
		"clap":
			if _accent > 0.15:
				for side in [-1,1]:
					_marks(fx, face * Vector2(side * 33, 66), side, _accent, APRICOT)
		"heart":
			var scale := _hold(0.16, 0.31, 0.77, 0.91)
			if scale > 0.02:
				var u := smoothstep(0.46, 0.87, t)
				var p := face * Vector2(0, 66 if _small else 61)
				p += Vector2(121 * sin(u * PI * 0.54), -153 * pow(u, 2.8))
				var pop := 0.13 * _hold(0.22, 0.31, 0.315, 0.39)
				var size := (1.13 + pop + 0.4 * u) * (0.88 if _small else 1.0)
				fx.draw_set_transform(p, -0.17 * u, Vector2.ONE * scale * size)
				var shape := Art._curve([0,-10, -15,-33, -44,-12, -21,9, -14,17, -5,22, 0,26,
					8,19, 32,5, 28,-10, 26,-23, 9,-24, 0,-10])
				fx.draw_colored_polygon(shape, Color("fc7481"))
				_line(fx, shape, Color("8f3847"), 3.0)
				_line(fx, Art._curve([-18,-6, -18,-10, -15,-12, -12,-12]), Color("fff6ee"), 4.0)
				fx.draw_set_transform(Vector2.ZERO)
		"yawn":
			var u := smoothstep(0.58, 0.88, t)
			var puff := sin(u * PI)
			if puff > 0.01:
				var p := Vector2(82 + 47 * u, -91 - 37 * u)
				for d in [Vector2.ZERO, Vector2(12,-6), Vector2(11,7)]:
					fx.draw_circle(p + d * puff, 10 * puff, Color("fffef5"), true, -1, true)
		"eat":
			for bite: float in [0.25, 0.625]:
				var u := (t - bite) / 0.14
				if u > 0 and u < 1:
					for i in 3:
						var q := Vector2((-1 if i == 0 else 1) * (10 + u * (17 + 8 * i)), 29 + 37 * u * u - 8 * sin(PI * u))
						fx.draw_circle(face * q, 3 * (1 - u), Color("c07832"), true, -1, true)
		"doze", "nap":
			var prone := _clip == "nap"
			for i in 3:
				var u := (t - (0.25 if prone else 0.16) - 0.11 * i) / (0.31 if prone else 0.42)
				if u <= 0 or u >= 1:
					continue
				var p := Vector2(-90 - 30 * u, -137 - 89 * u)
				if prone:
					p = Vector2(84 + 28 * u, -139 - 61 * u)
					if _small:
						p = Vector2(-40 - 34 * u, -148 - 56 * u)
				fx.draw_set_transform(p, -0.2 + 0.18 * sin(u * TAU), Vector2.ONE * (0.46 + u * 0.9))
				var z := PackedVector2Array([Vector2(-8,-9),Vector2(8,-9),Vector2(-8,9),Vector2(8,9)])
				var alpha := minf(1, sin(PI * u) * 3.0)
				_line(fx, z, Color(Color.WHITE, alpha), 8.5)
				_line(fx, z, Color(BLUE, alpha), 4.7)
				fx.draw_set_transform(Vector2.ZERO)


func _cookie_center() -> Vector2:
	var y := 69.0 if _small else 63.0
	return Vector2(0, lerpf(y, 46 if _small else 42, _accent))


func draw_cookie(prop: Node2D, face: Transform2D) -> void:
	# 道具夹在嘴和前爪之间。缺口直接改变外轮廓，露出后面的真实衣物。
	var size := _hold(0.025, 0.14, 0.59, 0.625) * (0.88 if _small else 1.0)
	if size < 0.02:
		return
	var center := _cookie_center()
	center.y += 10 * (1 - _pose)
	var local := Transform2D(0.11, center).scaled_local(Vector2.ONE * size)
	prop.draw_set_transform_matrix(face * local)
	var bitten := _time >= 0.25
	var path := PackedVector2Array()
	var start := -PI / 4 if bitten else -PI / 2
	var finish := PI * 1.25 if bitten else start + TAU
	for j in 41:
		path.append(Vector2.from_angle(lerpf(start, finish, j / 40.0)) * 21)
	if bitten:
		path.append_array(Art._curve([-14.85,-14.85, -14,-9, -9,-5, -6,-7,
			-5,0, 5,0, 6,-7, 11,-5, 15,-10, 14.85,-14.85]).slice(1))
	path.resize(path.size() - 1)
	prop.draw_colored_polygon(path, Color("ffc86b"))
	path.append(path[0])
	_line(prop, path, Color("783f24"), 3.3)
	prop.draw_arc(Vector2.ZERO, 17, 0.16, 2.95, 22, Color("e49846"), 3.0, true)
	for d in [Vector2(-12,1), Vector2(3,10), Vector2(11,0), Vector2(-5,-11), Vector2(6,-8)]:
		if not bitten or d.y >= 0:
			prop.draw_circle(d, 3.25, Color("8c492f"), true, -1, true)
	prop.draw_set_transform(Vector2.ZERO)


func _marks(fx: Node2D, p: Vector2, side: float, weight: float, color: Color) -> void:
	if weight < 0.1:
		return
	for i in [-1,1]:
		var d := Vector2(side, 0.5 * i)
		_line(fx, PackedVector2Array([p + d * 4, p + d * (4 + 9 * weight)]), color, 4.2)


func _line(fx: Node2D, path: PackedVector2Array, tint: Color, width: float) -> void:
	fx.draw_polyline(path, tint, width, true)
	fx.draw_circle(path[0], width / 2, tint, true, -1, true)
	fx.draw_circle(path[-1], width / 2, tint, true, -1, true)
