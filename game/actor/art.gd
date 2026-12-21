extends Node2D

## 用本地坐标保存独立的矢量部件。换表情、换帽子时才重绘相应图层。
const INK := Color("110f11")
const MOUTH := Color("ac3938")
const FUR := {
	"Nobi": Color("e5e4e5"), "Bobo": Color("cdaf98"),
	"Bibi": Color("f8d7b5"), "Banban": Color("c4c4c3"), "Yesbi": Color("ffaf08")
}
const GOLD := Color("ffda54")
const CREAM := Color("fff8df")

@export var part := ""
var hero := "Nobi"
var cel := "smile"
var _view := Vector2.DOWN
var _moving := false
var _flop := 0.0
var _puff := 0.0
var _rim: Node2D
var _left_toe := Vector2(-47, 33)
var _right_toe := Vector2(47, 33)


func _ready() -> void:
	# 白边压在所有墨线后面，手、帽子、围巾交界处不留白缝。
	if part == "face":
		return
	if part == "leaves" and z_index == 5:
		# 头饰压住垂耳上沿，缩略图仍沿用界面层级。
		z_index = 6
	_rim = Node2D.new()
	_rim.name = "StickerEdge"
	_rim.z_index = -z_index
	_rim.show_behind_parent = true
	_rim.draw.connect(_draw_rim)
	add_child(_rim)


func set_hero(value: String) -> void:
	if value == hero or not FUR.has(value):
		return
	hero = value
	queue_redraw()
	if _rim:
		_rim.queue_redraw()


func set_view(direction: Vector2, moving: bool) -> void:
	if _view == direction and _moving == moving:
		return
	_view = direction
	_moving = moving
	queue_redraw()
	if _rim:
		_rim.queue_redraw()


func set_flop(degrees: float) -> void:
	_flop = deg_to_rad(degrees)
	queue_redraw()


func set_cel(value: String) -> void:
	if cel == value:
		return
	cel = value
	queue_redraw()
	if _rim:
		_rim.queue_redraw()


func set_layer(value: int) -> void:
	if z_index == value:
		return
	z_index = value
	_rim.z_index = -value
	queue_redraw()
	_rim.queue_redraw()


func update_feet() -> void:
	var left: Vector2 = get_parent().get_node("LeftFoot").position
	var right: Vector2 = get_parent().get_node("RightFoot").position
	if left == _left_toe and right == _right_toe:
		return
	_left_toe = left
	_right_toe = right
	queue_redraw()
	_rim.queue_redraw()


func _draw_rim() -> void:
	if part == "fruit" and _view.x != 0 and _view.y == 0:
		return
	var path := _silhouette()
	if path.is_empty():
		return
	if not path[0].is_equal_approx(path[-1]):
		path.append(path[0])
	_rim.draw_polyline(path, Color("ffffff88"), 7.2, true)


func _draw() -> void:
	if part in ["fruit", "face"] and _view.x != 0:
		if _view.y == 0:
			_profile()
		elif hero == "Yesbi":
			_quarter_carrot()
		elif part == "fruit":
			_quarter_fur()
		else:
			_quarter_face()
		return
	match part:
		"fruit":
			_head()
		"face":
			_face()
		"leaves":
			if cel == "hat":
				_beret()
			elif hero == "Yesbi":
				_leaves()
		"scarf":
			_scarf()
		"tail":
			_paint(_silhouette(), FUR[hero] if hero == "Banban" else Color.WHITE, 4.1)
		"belly":
			if hero != "Yesbi":
				if _moving or _view.x != 0:
					_paint(_silhouette(), Color.WHITE, 4.1)
				else:
					_body_and_feet()
		"paw":
			if hero == "Yesbi":
				_paint(_silhouette(), Color("644737"), 4.1)
			else:
				_paint(_silhouette(), FUR[hero], 4.0)
		"foot":
			if hero == "Yesbi":
				_paint(_silhouette(), Color("644737"), 4.1)
			elif _moving or _view.x != 0:
				_paint(_silhouette(), FUR[hero] if cel == "near" else FUR[hero].darkened(0.055), 4.0)


func _body_and_feet() -> void:
	var shape := _silhouette()
	_paint(shape, Color.WHITE, 0.0)
	for toe in [_left_toe, _right_toe]:
		var s := signf(toe.x)
		var color_patch := _curve([10,-10, 16,-6, 18,8, 5,10,
			-1,11, -9,8, -16,7, -14,-5, 0,-11, 10,-10])
		for i in color_patch.size():
			color_patch[i] = Vector2(color_patch[i].x * s, color_patch[i].y) + toe
		_paint(color_patch, FUR[hero], 0)
	shape.append(shape[0])
	draw_polyline(shape, INK, 4.2, true)


func set_cheeks(amount: float) -> void:
	if is_equal_approx(amount, _puff):
		return
	_puff = amount
	queue_redraw()
	_rim.queue_redraw()


func _round_cheeks(path: PackedVector2Array) -> PackedVector2Array:
	# 咀嚼只鼓起两侧腮红下方的轮廓，耳根、眼睛和下巴中间都留在原位。
	if _puff == 0.0:
		return path
	var carrot := hero == "Yesbi"
	for i in path.size():
		var p := path[i]
		var side := smoothstep(8, 50 if carrot else 66, absf(p.x))
		var u := clampf(p.y / (77.0 if carrot else 53.0), 0, 1)
		var out := (2.5 if carrot else 1.4) * sin(PI * u) * signf(p.x)
		var down := (3.75 if carrot else 6.75) * smoothstep(0, 1, u)
		path[i] += Vector2(out, down) * side * _puff
	return path


func bottom_edge(basis: Transform2D) -> float:
	# 按轮廓计算侧倒时的最低点，同时适用于胡萝卜和头饰。
	var y := -INF
	for point in _silhouette():
		y = maxf(y, basis.basis_xform(point).y)
	return y


func _head_shape() -> PackedVector2Array:
	if _view.x != 0 and _view.y != 0:
		if hero == "Yesbi":
			if _view.y < 0:
				return _curve([-66,6, -70,-66,44,-83,64,-11, 75,37,39,95,-2,97, -35,98,-64,57,-66,6])
			return _curve([-65,11, -73,-72,44,-85,64,-7, 76,43,43,97,9,98, -27,99,-61,55,-65,11])
		var parts := _quarter_head()
		return _curve(parts[0]+parts[1].slice(2)+parts[2].slice(2))
	if _view.x != 0 and hero == "Yesbi":
		return _curve([-61,8, -68,-73, 48,-80, 61,-11,
			71,40, 43,96, 6,98, -32,100, -59,56, -61,8])
	match hero:
		"Nobi":
			return _curve([-85,0, -99,-56, -57,-111, -13,-95,
				2,-91, 8,-85, 11,-74, 48,-104, 113,-62, 85,4,
				100,25, 92,47, 66,51, 39,56, -18,54, -64,49,
				-95,46, -98,23, -85,0])
		"Bobo":
			return _curve([-84,0, -98,-56, -54,-106, -15,-92,
				-3,-89, 3,-83, 8,-74, 47,-107, 104,-61, 83,4,
				99,25, 90,47, 64,51, 30,56, -27,55, -63,50,
				-96,46, -96,18, -84,0])
		"Bibi":
			return _curve([-84,1, -98,-52, -53,-111, -8,-92,
				4,-88, 9,-83, 13,-73, 50,-100, 103,-58, 86,5,
				101,25, 90,46, 65,50, 37,55, -35,55, -62,50,
				-94,46, -98,19, -84,1])
		"Banban":
			return _curve([-80,0, -79,-34, -75,-71, -57,-87,
				-51,-94, -20,-81, 5,-61, 21,-77, 46,-99, 57,-90,
				77,-69, 85,-39, 83,2, 101,26, 89,47, 63,51,
				24,55, -23,54, -65,49, -96,45, -98,19, -80,0])
		"Yesbi":
			return _curve([-67,13, -71,-65, 46,-87, 65,-9, 78,42, 44,97, 4,98,
				-35,99, -66,61, -67,13])
	return PackedVector2Array()


func _silhouette() -> PackedVector2Array:
	var quarter := _view.x != 0 and _view.y != 0
	match part:
		"fruit":
			return _round_cheeks(_head_shape())
		"leaves":
			if cel == "hat":
				return _curve([-73,19, -91,8, -84,-21, -60,-32, -48,-39, -32,-42, -20,-43,
					-24,-54, -5,-58, -5,-44, 35,-46, 75,-30, 68,-5,
					65,6, 53,8, 47,11, 16,-1, -39,2, -73,19])
			if hero == "Yesbi":
				return _curve([-25,9, -49,27, -80,17, -70,-5, -67,-11, -60,-14, -53,-14,
					-76,-38, -41,-64, -15,-37, -14,-61, 34,-56, 24,-11,
					24,-7, 23,-3, 22,3, 10,-3, -11,0, -25,9])
		"scarf":
			if quarter and _view.y < 0:
				return _curve([-49,-8, -21,-2,14,-2,43,-12, 49,-13,55,1,45,8,
					21,19,-23,19,-45,11, -53,8,-55,-8,-49,-8])
			return _curve([-44,-9, -19,-1, 20,0, 43,-9, 51,-10, 53,5, 45,10,
				25,20, 1,21, -24,18, -32,29, -49,34, -61,29, -58,20, -56,13, -45,9,
				-53,4, -52,-11, -44,-9])
		"tail":
			if hero == "Banban":
				return _curve([0,-14, 16,-18, 39,-10, 50,-36, 57,-27, 57,-15, 52,-8,
					58,-7, 61,-9, 66,-11, 63,8, 39,19, 4,11, -8,9, -9,-9, 0,-14])
			return _curve([1,-12, 6,-19, 19,-16, 19,-9, 28,-6, 26,6, 20,7,
				18,16, 7,17, 3,12, -10,18, -16,3, -10,-3, -12,-11, -5,-16, 1,-12])
		"paw":
			if quarter:
				if hero == "Yesbi":
					return _curve([-11,0, -11,-13,11,-13,11,0, 11,13,-11,13,-11,0])
				# 提灯钩与爪心共用锚点，曲线关于原点对称，摆臂时仍居中。
				return _curve([-16,-3, -15,-17,9,-18,16,-5, 18,-2,18,1,16,3,
					15,17,-9,18,-16,5, -18,2,-18,-1,-16,-3])
			if hero == "Yesbi":
				return _oval(0, 0, 10.5, 9.7)
			if _moving or _view.x != 0:
				return _oval(0, 0, 16.5, 13.5)
			if z_index == 7:
				return _oval(7, 1, 15, 13.5)
			return _curve([-6,-9, -2,-17, 11,-16, 15,-7,
				22,6, 16,17, 6,16, -4,16, -9,0, -6,-9])
		"belly":
			if hero != "Yesbi":
				if quarter:
					if _view.y < 0:
						return _curve([-50,-31, -61,-8,-56,21,-43,27, -21,37,31,36,45,26,
							61,15,56,-16,49,-33, 23,-40,-24,-39,-50,-31])
					return _curve([-48,-32, -56,-13,-61,15,-43,25, -24,37,24,38,44,28,
						62,19,55,-15,48,-30, 25,-39,-23,-41,-48,-32])
				if _view.x != 0:
					return _curve([-43,-30, -49,-14, -61,10, -40,26, -24,38, 28,37, 42,24,
						56,10, 51,-16, 46,-30, 25,-39, -19,-41, -43,-30])
				if _moving:
					return _curve([-56,-32, -62,-2, -65,22, -46,29, -26,37, 26,37, 46,29,
						65,22, 62,-2, 56,-32, 22,-40, -22,-40, -56,-32])
				var lx := _left_toe.x
				var ly := _left_toe.y
				var rx := _right_toe.x
				var ry := _right_toe.y
				# 趴睡时后足向右舒展，后背随之拱起，和前爪一起贴地。
				var reach := maxf(0.0, rx - 47.0)
				return _curve([-58,-31, -61,-8, -56,ly-21, lx-10,ly-10,
					lx-16,ly-6, lx-18,ly+8, lx-5,ly+10,
					lx+1,ly+11, lx+9,ly+8, lx+16,ly+7,
					-14,39, 14,39, rx-16,ry+7,
					rx-9,ry+8, rx-1,ry+11, rx+5,ry+10,
					rx+18,ry+8, rx+16,ry-6, rx+10,ry-10,
					56 + reach,ry-21, 61 + reach,-8, 58 + reach * 0.6,-31,
					19 + reach,-38 - reach * 0.5, -29,-36, -58,-31])
		"foot":
			if quarter:
				if hero == "Yesbi":
					return _curve([-11,1,-12,-12,10,-13,11,1, 12,11,-10,13,-11,1])
				return _curve([-17,2,-18,-8,-8,-12,2,-11, 14,-10,22,2,15,8,
					8,13,-16,13,-17,2])
			if hero == "Yesbi":
				return _oval(0, 0, 11.5, 9.6)
			if _moving or _view.x != 0:
				return _oval(0, 0, 18, 11.5)
	return PackedVector2Array()


# 斜向骨架朝局部右方。转身后近侧耳从左换到右，花色始终跟随角色本身。
# 每个角度分别画左耳、右耳和下颌，共用接缝给外轮廓、色块及贴纸白边。
func _quarter_head() -> Array:
	if hero == "Banban":
		if _view.y < 0:
			return [
				[-80,-5, -82,-39,-76,-72,-61,-86, -54,-92,-32,-78,-19,-65],
				[-19,-65, 3,-81,38,-100,49,-93, 72,-78,84,-32,85,0],
				[85,0, 99,20,89,40,67,46, 39,54,-21,56,-56,49, -84,43,-93,19,-80,-5]]
		return [
			[-82,0, -83,-36,-75,-70,-54,-91, -45,-100,-7,-82,19,-62],
			[19,-62, 34,-78,53,-88,59,-82, 73,-65,79,-33,79,-3],
			[79,-3, 101,22,88,47,68,51, 41,57,-11,55,-55,50, -83,47,-97,24,-82,0]]
	if _view.y < 0:
		var far_ear := [-79,-5, -88,-49,-61,-90,-35,-90, -23,-90,-16,-83,-11,-76]
		var near_ear := [-11,-76, 2,-97,40,-106,65,-80, 84,-60,91,-25,84,1]
		if hero == "Bibi":
			if _view.x < 0:
				near_ear = [-11,-76, 3,-99,41,-97,65,-75, 86,-55,96,-16,84,1]
			else:
				far_ear = [-79,-5, -89,-38,-69,-83,-43,-87, -29,-90,-18,-85,-11,-76]
		return [
			far_ear,near_ear,
			[84,1, 99,24,90,46,65,50, 37,55,-28,54,-62,49, -91,44,-92,20,-79,-5]]
	var near_ear := [-84,0, -96,-50,-58,-112,-13,-96, 0,-92,11,-84,15,-72]
	var far_ear := [15,-72, 23,-85,35,-91,47,-86, 69,-78,91,-43,82,2]
	if hero == "Bibi":
		if _view.x < 0:
			near_ear = [-84,0, -101,-41,-73,-99,-26,-94, -7,-93,9,-85,15,-72]
		else:
			far_ear = [15,-72, 29,-101,66,-97,81,-52, 87,-34,89,-9,82,2]
	return [
		near_ear,far_ear,
		[82,2, 97,23,89,46,64,50, 33,55,-26,54,-63,50, -93,46,-98,21,-84,0]]


func _quarter_fur() -> void:
	var back := _view.y < 0
	var left := _view.x < 0
	var parts := _quarter_head()
	var a: Array = parts[0]
	var b: Array = parts[1]
	var chin: Array = parts[2]
	var crown := a+b.slice(2)
	var outline: PackedVector2Array
	var tint: Color = FUR[hero]
	if hero == "Bibi":
		# 白色的头只画到垂耳的两个接点。活动耳这一侧没有第二片白耳。
		outline = _curve(b+chin.slice(2) if left != back else chin+a.slice(2))
		var base := outline.duplicate()
		base.append(Vector2(-54 if left != back else 54,-35))
		_paint(base,Color.WHITE,0)
	else:
		outline = _curve(crown+chin.slice(2))
		_paint(outline,Color.WHITE,0)
	match hero:
		"Nobi":
			if back:
				_paint(_curve(crown+[56,14,31,14,15,10, -11,18,-57,17,-79,-5]),tint,0)
				_stroke(_curve([-11,-76,-14,-70,-16,-62,-16,-56]),INK,4.0)
			else:
				_paint(_curve(crown+[63,7,37,5,20,-13, 0,4,-54,8,-84,0]),tint,0)
				_stroke(_curve([21,-59,20,-53,21,-42,22,-37]),INK,4.2)
		"Bobo":
			var brown_left := left != back
			if back:
				var edge := a+[-10,-24,-41,10,-79,-5] if brown_left else b+[37,19,-9,-24,-11,-76]
				_paint(_curve(edge),tint,0)
				_stroke(_curve([-11,-76,-14,-67,-15,-61,-14,-54]),INK,4.0)
			else:
				var edge := a+[17,-11,-34,19,-84,0] if brown_left else b+[53,13,22,-9,15,-72]
				_paint(_curve(edge),tint,0)
				_paint(_oval(50,5,16,18) if left else _oval(-17,5,19,19),tint,0)
				_stroke(_curve([15,-72,10,-64,10,-55,11,-43]),INK,4.0)
		"Bibi":
			if not back:
				_paint(_curve([-2,-9,8,-22,27,-19,36,-8, 43,2,33,20,23,21, 8,22,-12,16,-2,-9]),tint,0)
		"Banban":
			if back:
				if left:
					_paint(_curve(a+[-26,-15,-29,26,-30,52, -39,52,-49,51,-56,49, -84,43,-93,19,-80,-5]),tint,0)
				else:
					_paint(_curve(b+chin.slice(2,8)+[47,52,0,54,-30,52, -29,26,-26,-15,-19,-65]),tint,0)
				# 眼罩在白色半脸一侧，后脑的带子从戴眼罩一侧的下缘斜向灰耳。
				var strap := [-80,-19,-23,-13,52,3,90,17] if left else [-84,7,-34,-9,39,-21,83,-22]
				_stroke(_curve(strap),INK,4.2)
			elif left:
				_paint(_curve(b+chin.slice(2,8)+[60,53,44,54,32,54, 32,29,28,-27,19,-62]),tint,0)
			else:
				_paint(_curve(a+[28,-27,32,29,32,54, 8,55,-28,54,-55,50, -83,47,-97,24,-82,0]),tint,0)
	if hero == "Banban":
		if back:
			_quarter_cheek(78,14,9)
		else:
			_quarter_cheek(-54,25,17)
			_quarter_cheek(76,24,11)
	elif not back:
		# 两侧腮红贴着脸颊的鼓点。远侧只压窄宽度，保留和近侧相同的高度。
		_quarter_cheek(-69,23,16)
		draw_set_transform(Vector2(76,24),0,Vector2(0.66,1))
		_quarter_cheek(0,0,16)
		draw_set_transform(Vector2.ZERO)
	if hero != "Bibi": outline.append(outline[0])
	draw_polyline(outline,INK,4.5,true)


func _quarter_cheek(x: int,y: int,r: int) -> void:
	_blush(x,y,Color("ff878f"),r)
	for d in [-1,1]:
		var p := Vector2(x+d*r*0.29,y)
		var tip := Vector2(0.7,-r*0.45)
		_stroke(PackedVector2Array([p-tip,p+tip]),Color("ff979aa0"),2.8)


func _quarter_face() -> void:
	var left := _view.x < 0
	if _view.y < 0:
		if hero == "Bibi": _quarter_ear()
		return
	if hero == "Banban":
		if left:
			_stroke(_curve([-83,23,-25,5,16,-22,52,-44]),INK,4.2)
			_heart(Vector2(-8,1))
		else:
			_stroke(_curve([-12,-36,23,-21,60,1,89,21]),INK,4.2)
			_eye(Vector2(-6,9),-1)
		draw_set_transform(Vector2(58,9),0,Vector2(0.77,0.94))
		if left:
			_eye(Vector2.ZERO,1)
		else:
			_heart(Vector2(-1,-6))
		draw_set_transform(Vector2(27,4),0,Vector2(0.9,1))
	else:
		_eye(Vector2(-17,6),-1)
		draw_set_transform(Vector2(50,6),0,Vector2(0.84,0.97))
		_eye(Vector2.ZERO,1)
		draw_set_transform(Vector2(19,0),0,Vector2(0.95,1))
	_mouth()
	draw_set_transform(Vector2.ZERO)
	if hero == "Bibi": _quarter_ear()


func _quarter_ear() -> void:
	# 耳根随头，耳尖沿用步态里延后的摆幅。每格独立采样，倒放也会回到同一笔。
	var back := _view.y < 0
	var near := _view.x < 0
	var sag := _flop*(72.0 if cel == "go" else 43.0)
	var drift := (3.0 if cel == "go" else 0.8 if _moving else 0.0) + sag*0.35
	var top: Array = _quarter_head()[0 if near != back else 1]
	var edge: PackedVector2Array
	var inside: Array
	if back:
		# 从背后只见耳根和绕到脸侧的折边。远侧由后脑挡住大半。
		if near:
			var tip := -14+sag*0.62
			edge = _curve(top.slice(0,8)+[86,-55,98+drift,-32,95,tip,
				94,tip+9,89,0,84,1, 78,2,72,-1,67,-5])
			inside = [67,-5, 36,-7,1,-36,-11,-76]
		else:
			top[2] -= drift*0.6
			top[5] += sag*0.35
			edge = _curve(top)
			edge.reverse()
			inside = [-79,-5, -51,-9+sag*0.2,-17,-34,-11,-76]
	else:
		# 近侧垂到眼角，远侧因透视缩窄。耳尖与眉眼分层，保留原画耳内的留白。
		if near:
			edge = _curve(top)
			edge.reverse()
			edge = _curve([19,-44,19,-54,18,-67,15,-72])+edge.slice(1)
			edge.append_array(_curve([-84,0, -69-drift,21+sag,-35-drift,21+sag,-19-drift,-7+sag*0.3]).slice(1))
			inside = [-19-drift,-7+sag*0.3, -4,-13,17,-23,19,-44]
		else:
			var corner := 49-drift*0.22
			edge = _curve([8,-44,9,-55,11,-66,15,-72]+top.slice(2)+[
				75-drift*0.35,18+sag,58-drift*0.45,22+sag,corner,-7+sag*0.3])
			inside = [corner,-7+sag*0.3, 29,-14,10,-25,8,-44]
	_paint(edge+_curve(inside).slice(1),FUR[hero],0)
	_stroke(edge,INK,4.3)
	if back:
		_stroke(_curve(inside).slice(9),INK,4.1)


func _quarter_carrot() -> void:
	var back := _view.y < 0
	if part == "fruit":
		var outline := _silhouette()
		_paint(outline,FUR[hero],0)
		if back:
			_stroke(_curve([-41,14,-27,18,-18,18,-12,17]),Color("ed8c15"),4)
			_stroke(_curve([9,55,21,56,31,52,34,50]),Color("ed8c15"),4)
			_blush(53,24,Color("ff7020"),9)
		else:
			_paint(_oval(13,8,46,48),Color("ffbf12"),0)
			_blush(-21,33,Color("ff7020"),14)
			_blush(52,31,Color("ff7020"),10)
		outline.append(outline[0])
		draw_polyline(outline,INK,4.6,true)
	elif not back:
		_eye(Vector2(-2,16),-1)
		draw_set_transform(Vector2(43,16),0,Vector2(0.8,1))
		_eye(Vector2.ZERO,1)
		draw_set_transform(Vector2(22,4),0,Vector2(0.87,1))
		_mouth()


# 定稿的轻微转头。轮廓保留两颊宽度，通过眉眼位置和耳缝表现方向。
func _profile() -> void:
	if hero == "Bibi":
		_profile_bibi()
		return
	if hero == "Yesbi":
		if part == "fruit":
			_paint(_silhouette(), FUR[hero])
			for side in [-1, 1]:
				_blush(42 * side, 32, Color("ff7020"), 13)
		else:
			_eye(Vector2(-15, 12), -1)
			_eye(Vector2(37, 12), 1)
			draw_set_transform(Vector2(11, 0), 0, Vector2(0.9, 1))
			_mouth()
		return
	var near := _view == Vector2.LEFT
	var notch := 4.0 if hero in ["Nobi", "Bobo"] else 19.0
	if part == "fruit":
		_profile_fur(near, 12.0, notch, -24.0, 47.0)
	else:
		_profile_eyes(near, 12.0, -24.0, 47.0)


func _profile_bibi() -> void:
	# 只绘一只白耳。脸的上边界在垂耳根部结束，完全没有藏着的白耳轮廓。
	var sign_x := -1.0 if _view == Vector2.LEFT else 1.0
	var offset := 9.0 * sign_x
	var root_x := 8.0 + offset
	var tint: Color = FUR["Bibi"]
	var eye_x := 39.0 + offset
	draw_set_transform(Vector2.ZERO,0,Vector2(sign_x,1))
	if part=="fruit":
		var head := _curve([82,0,98,22,89,46,63,50,29,55,-29,55,-63,50,
			-89,46,-98,22,-82,0,-97,-57,-53,-109,root_x-21,-92,
			root_x-9,-88,root_x-4,-82,root_x,-73])
		var base := head.duplicate()
		base.append(Vector2(60,-36))
		_paint(base,Color.WHITE,0)
		_paint(_curve([-23,-10,-9,-24,8,-18,24,-6,33,5,20,22,7,22,-12,24,-34,18,-23,-10],Vector2(offset,0)),tint,0)
		for side in [-1,1]:
			_blush(side*71,23,Color("ff878f"),16)
			for k in [-5,5]:
				var p := Vector2(side*71+k,23)
				_stroke(PackedVector2Array([p+Vector2(0.7,-9),p+Vector2(-0.7,9)]),Color("ff979aa0"),3.0)
		_stroke(head,INK,4.5)
		return
	# 将正面整组眉眼原样平移，不能随朝向翻转或压窄。
	draw_set_transform(Vector2(offset*sign_x,0),0,Vector2(sign_x,1))
	_eye(Vector2(-39,7),-1)
	_eye(Vector2(39,7),1)
	_mouth()
	draw_set_transform(Vector2.ZERO,0,Vector2(sign_x,1))
	var tip_y := 23.0 + _flop*22.0
	var edge := _curve([root_x-7,-44,root_x-6,-54,root_x-4,-66,root_x,-73,
		root_x+12,-96,69,-103,84,-48,90,-27,88,-9,82,0,
		75,17,eye_x+6,tip_y,eye_x-4,-9])
	var fill := edge.duplicate()
	fill.append_array(_curve([eye_x-4,-9, eye_x-23,-17,root_x-5,-28,root_x-7,-44]).slice(1))
	_paint(fill,tint,0)
	_stroke(edge,INK,4.3)


func _profile_fur(near: bool,dx: float,n: float,l: float,r: float) -> void:
	var first := [-82,0,-95,-53,-56,-108,-16,-94,-6,-91,n-5,-84,n,-73]
	var second := [n,-73,n+5,-83,14,-88,23,-89,61,-97,94,-51,82,0]
	if hero == "Banban":
		first = [-82,0, -82,-34, -73,-73, -55,-89, -45,-97, n-17,-79, n,-62]
		second = [n,-62, n+12,-75, 47,-97, 57,-88, 76,-68, 82,-38, 82,0]
	var chin := [82,0, 98,22, 89,46, 63,50, 29,55, -29,55, -63,50, -89,46, -98,22, -82,0]
	var path := _curve(first+second.slice(2)+chin.slice(2))
	_paint(path,Color.WHITE,0)
	match hero:
		"Nobi":
			_paint(_curve(first+second.slice(2)+[66,5,dx+18,4,dx,-13,dx-19,2,-53,8,-82,0]),FUR[hero],0)
			_stroke(_curve([n+8,-60,n+3,-53,n+3,-44,n+2,-36]),INK,4.2)
		"Bobo":
			if near:
				_paint(_curve(first+[n+2,-16,-36,23,-82,0]),FUR[hero],0)
				_paint(_oval(r,5,16,18),FUR[hero],0)
			else:
				_paint(_curve(second+[54,16,dx-4,-14,n,-73]),FUR[hero],0)
				_paint(_oval(l,6,19,19),FUR[hero],0)
			_stroke(_curve([n,-73,n-4,-66,n-6,-55,n-5,-44]),INK,4)
		"Banban":
			if near:
				_paint(_curve(second+[98,22,89,46,63,50,52,52,dx+18,53,dx+3,53,dx+3,13,n+5,-32,n,-62]),FUR[hero],0)
			else:
				_paint(_curve(first+[n+5,-32,dx+3,13,dx+3,53,-8,54,-45,53,-63,50,-89,46,-98,22,-82,0]),FUR[hero],0)
	for side in [-1,1]:
		_blush(side*71,23,Color("ff878f"),16)
		for k in [-5,5]:
			var p := Vector2(side * 71+k,23)
			_stroke(PackedVector2Array([p+Vector2(0.7,-9), p+Vector2(-0.7,9)]),Color("ff979aa0"),3.0)
	path.append(path[0])
	draw_polyline(path,INK,4.5,true)


func _profile_eyes(near: bool,dx: float,l: float,r: float) -> void:
	if hero == "Banban":
		if near:
			_stroke(_curve([-79,22,-42,8,7,-14,50,-43]),INK,4.2)
			_heart(Vector2(l+3,0))
		else:
			_stroke(_curve([-27,-43,13,-24,50,2,82,23]),INK,4.2)
			_eye(Vector2(l,6),-1)
	else:
		_eye(Vector2(l,6),-1)
	draw_set_transform(Vector2(r,5),0,Vector2(0.91,0.96))
	if hero == "Banban" and not near:
		_heart(Vector2(-2,0))
	else:
		_eye(Vector2.ZERO,1)
	draw_set_transform(Vector2.ZERO)
	draw_set_transform(Vector2(dx,0),0,Vector2(0.95,1))
	_mouth()


func _back(shape: PackedVector2Array) -> void:
	if hero == "Yesbi":
		_paint(shape, FUR[hero])
		_stroke(_curve([-31,28, -22,29, -13,31, -7,29]), Color("ed8c15"), 4)
		_stroke(_curve([20,55, 15,57, 9,57, 5,57]), Color("ed8c15"), 4)
		return
	_paint(shape, Color.WHITE, 0)
	match hero:
		"Nobi":
			_paint(_curve([-85,0, -99,-56, -57,-111, -13,-95, 2,-91, 8,-85, 11,-74,
				48,-104, 113,-62, 85,4, 59,17, 32,12, 8,4, -17,16, -55,18, -85,0]), FUR[hero], 0)
		"Bobo":
			_paint(_curve([-84,0, -98,-56, -54,-106, -15,-92, -3,-89, 3,-83, 8,-74,
				13,-25, -34,21, -84,0]), FUR[hero], 0)
		"Bibi":
			# 垂耳朝前折，背后只能看见画面左边的耳根和弧形外缘。
			_paint(_curve([-84,1, -98,-52, -53,-111, -8,-92,
				4,-88, 9,-83, 13,-73, 4,-26, -42,-6, -84,1]), FUR[hero], 0)
		"Banban":
			_paint(_curve([5,-61, 21,-77, 46,-99, 57,-90, 77,-69, 85,-39, 83,2,
				101,26, 89,47, 63,51, 43,54, 24,54, 0,53, 4,0, 3,-39, 5,-61]), FUR[hero], 0)
			_stroke(_curve([-85,7, -32,1, 38,-12, 81,-27]), INK, 4.2)
	shape.append(shape[0])
	draw_polyline(shape, INK, 4.5, true)


func _heart(p: Vector2) -> void:
	_paint(_curve([0,-6, -12,-21, -33,-12, -26,5,
		-22,15, -9,24, 0,28, 10,23, 27,12, 26,-2, 25,-17, 7,-17, 0,-6], p), INK, 2.7)


func _ear(p: Vector2) -> void:
	draw_set_transform(p, _flop)
	var ear := _curve([-24,14, -17,-42, 51,-46, 63,10,
		78,74, 16,96, 2,49, -11,45, -22,32, -24,14])
	_paint(ear, FUR[hero], 0)
	ear.resize(25)
	_stroke(ear, INK, 4.2)
	draw_set_transform(Vector2.ZERO)


func _head() -> void:
	var shape := _silhouette()
	if _view == Vector2.UP:
		_back(shape)
		return
	if hero == "Yesbi":
		_paint(shape, FUR[hero])
		_paint(_oval(-5, 0, 57, 50), Color("ffbf12"), 0.0)
		for side in [-1, 1]:
			_blush(side * 43, 32, Color("ff7020"), 14)
		return
	_paint(shape, Color.WHITE, 0.0)
	match hero:
		"Nobi":
			_paint(_curve([-85,0, -99,-56, -57,-111, -13,-95, 2,-91, 8,-85, 11,-74,
				48,-104, 113,-62, 85,4, 67,8, 32,11, 0,-14, -18,2, -53,6, -85,0]), FUR[hero], 0)
			_stroke(_curve([6,-60, 2,-52, 2,-46, 1,-36]), INK, 4.4)
		"Bobo":
			_paint(_curve([8,-74, 47,-107, 104,-61, 83,4,
				58,16, 17,10, -2,-26, -6,-38, -3,-60, 8,-74]), FUR[hero], 0)
			_stroke(_curve([8,-74, 1,-66, -4,-58, -4,-42]), INK, 4.0)
			_paint(_oval(-39, 4, 19, 19), FUR[hero], 0)
		"Bibi":
			_paint(_curve([-23,-10, -9,-24, 8,-18, 24,-6,
				33,5, 20,22, 7,22, -12,24, -34,18, -23,-10]), FUR[hero], 0)
		"Banban":
			_paint(_round_cheeks(_curve([-80,0, -79,-34, -75,-71, -57,-87,
				-51,-94, -20,-81, 5,-61, 11,-32, 13,12, 13,53,
				-11,54, -40,52, -65,49, -96,45, -98,19, -80,0])), FUR[hero], 0)
	for side in [-1, 1]:
		_blush(side * 73, 23, Color("ff878f"), 17)
		for k in [-5, 5]:
			var p := Vector2(side * 73 + k, 23)
			_stroke(PackedVector2Array([p + Vector2(0.7,-9), p + Vector2(-0.7,9)]),
				Color("ff979aa0"), 3.0)
	shape.append(shape[0])
	draw_polyline(shape, INK, 4.5, true)


func _blush(x: int, y: int, colour: Color, radius: int) -> void:
	for i in 6:
		var tint := Color(colour, 0.075)
		draw_circle(Vector2(x, y), radius - i * 1.4, tint)


func _leaves() -> void:
	_paint(_silhouette(), Color("9be20c"), 5.3)
	_stroke(_curve([-36,-28, -27,-26, -20,-20, -13,-9]), Color("5fa50b"), 6.5)


func _beret() -> void:
	_paint(_silhouette(), Color("5266ae"))
	_stroke(_curve([-67,6, -46,-5, 11,-15, 51,0]), Color("303f79"), 6.0)
	_stroke(_curve([-66,-11, -62,-18, -54,-22, -43,-25]), Color("8598df"), 5.0)
	_stroke(_curve([-19,-41, -17,-39, -12,-39, -7,-40]), INK, 3.0)
	_paint(star(Vector2(36,-19), 16, 5, 0.55), GOLD, 3.2)
	draw_circle(Vector2(32,-23), 2.0, CREAM)


func _scarf() -> void:
	if _view.x != 0 and _view.y < 0:
		_paint(_silhouette(),Color("ef4938"))
		_stroke(_curve([-37,2,-20,7,8,6,25,0]),Color("ff8460"),3.5)
		return
	if _view == Vector2.UP:
		_paint(_curve([-45,-10, -22,-5, 16,-5, 45,-10, 51,-9, 53,4, 44,8,
			24,16, -19,16, -45,8, -52,4, -53,-9, -45,-10]), Color("ef4938"))
		_stroke(_curve([-32,2, -20,7, 3,7, 13,4]), Color("ff8460"), 3.4)
		return
	_paint(_silhouette(), Color("ef4938"))
	_stroke(_curve([-46,8, -38,7, -26,9, -24,16]), INK, 3.0)
	_stroke(_curve([-50,15, -44,15, -42,21, -40,26]), Color("ffc079"), 3.6)
	_stroke(_curve([-14,6, 0,9, 15,7, 22,5]), Color("ff8460"), 3.8)
	_paint(_oval(31, 4, 7, 7), GOLD, 2.6)


func _face() -> void:
	if _view == Vector2.UP:
		return
	for side in [-1, 1]:
		if hero == "Banban" and side == 1:
			continue
		var pos := Vector2(side * 39, 7)
		if hero == "Nobi":
			pos.y = 5 + side * 1.6
		elif hero == "Yesbi":
			pos = Vector2(side * 29, 12)
		elif hero == "Banban":
			pos.x = -32
		_eye(pos, side)
	if hero == "Banban":
		_stroke(_curve([-38,-43, -1,-20, 36,0, 72,25]), INK, 4.3)
		_heart(Vector2(34,0))
	if hero == "Bibi":
		_ear(Vector2(30,-58))
	if hero == "Nobi" and cel == "joy":
		_stroke(_curve([-18,-25, -16,-22, -13,-19, -10,-18]), INK, 3.5)
		_stroke(_curve([10,-18, 14,-20, 16,-22, 18,-25]), INK, 3.5)
	_mouth()


func _eye(pos: Vector2, side: int) -> void:
	match cel:
		"sleep", "inhale", "yawn":
			_stroke(_curve([-13,0, -8,7, 7,7, 13,0], pos), INK, 4.3)
		"blink", "brace":
			_stroke(_curve([-10,2, -4,4, 4,4, 10,2], pos), INK, 4.1)
		"laugh", "beam", "chew", "kiss":
			_stroke(_curve([-12,2, -10,-11, 7,-12, 12,2], pos), INK, 5.2)
		"squeeze", "ouch":
			_stroke(PackedVector2Array([pos + Vector2(side * 11,-10),
				pos - Vector2(side * 12,0), pos + Vector2(side * 11,9)]), INK, 4.0)
			if cel == "ouch":
				_stroke(PackedVector2Array([pos + Vector2(side * 13,-23),
					pos - Vector2(side * 7,16)]), INK, 3.8)
		"wow":
			_paint(_oval(pos.x,pos.y,10,12), INK, 0.0)
			draw_circle(pos + Vector2(-2,-4), 3.0, Color.WHITE)
		_:
			_open_eye(pos)


func _open_eye(pos: Vector2) -> void:
	if hero in ["Bobo", "Yesbi"]:
		draw_circle(pos, 8.5 if hero == "Yesbi" else 6.0, INK)
		return
	var colors := {"Nobi": Color("ffe39b"), "Bibi": Color("ff9b9d"), "Banban": Color("b4d96d")}
	if hero == "Nobi":
		_stroke(_curve([0,-18, 0,-23, 0,-27, 0,-31], pos), INK, 4.1)
	if hero == "Bibi":
		_paint(_curve([-21,-10, 2,-12, 12,-16, 16,-16, 31,2, 14,21, 0,21,
			-15,21, -27,7, -21,-10], pos), INK, 1.6)
		_paint(_curve([-17,-6, -9,-7, 4,-9, 13,-12, 24,1, 6,1, -2,1,
			-8,1, -17,1, -17,-6], pos), Color.WHITE, 0)
		_stroke(_curve([-13,-22, -7,-23, 0,-25, 5,-26], pos), INK, 3.3)
	else:
		_paint(_oval(pos.x, pos.y, 23.7, 22.3), INK, 0)
		_paint(_curve([-18,-3, -18,-12, -8,-18, 0,-18, 10,-18, 18,-11, 18,-3,
			18,2, -18,1, -18,-3], pos), Color.WHITE, 0)
	_paint(_oval(pos.x, pos.y + 10, 11.7, 7.1), colors[hero], 0)


func _mouth() -> void:
	var p := Vector2(0, 24)
	if hero == "Yesbi":
		p.y = 29
	var color := Color("c60c0e") if hero == "Yesbi" else MOUTH
	match cel:
		"puzzled", "inhale":
			_paint(_oval(p.x, p.y + 4, 5.0, 6.5), color, 0.0)
		"yawn", "bite":
			var radius := 13.0 if cel == "yawn" else 8.0
			_paint(_oval(p.x, p.y + 7, 11, radius), color, 0.0)
			_paint(_oval(p.x, p.y + 7 + radius * 0.57, 6, radius * 0.26), Color("ff8581"), 0.0)
		"chew", "munch", "kiss":
			_stroke(_curve([-5,0, 1,-2, 7,3, 0,4, 6,6, 0,11, -5,8], p), color, 3.2)
		"sleep":
			_stroke(_curve([-7,3, -2,6, 2,6, 7,3], p), color, 3.5)
		"wow":
			_paint(_oval(p.x, p.y + 3, 6, 8), color, 0.0)
		"brace", "squeeze", "doubt":
			_stroke(_curve([-8,5, -4,1, 4,1, 8,5], p), color, 4.0)
		"ouch":
			_stroke(_curve([-14,7, -9,1, -6,1, 0,6, 5,1, 8,1, 14,7], p), color, 4.1)
		_:
			if cel in ["laugh", "joy", "go"]:
				var length := 43 if hero == "Yesbi" else (23 if cel == "go" else 27)
				_paint(_curve([-9,3, -2,1, 4,2, 10,3,
					9,length, -9,length, -9,3], p), color, 0.0)
			_stroke(_curve([-13,0, -12,5, -4,6, 0,1, 3,6, 11,6, 13,0], p), color, 4.6)


# 坐标表以起点开头，每六个数字是下一段三次贝塞尔曲线的控制点和终点。
static func _curve(coords: Array, origin := Vector2.ZERO) -> PackedVector2Array:
	var start := Vector2(coords[0], coords[1]) + origin
	var result := PackedVector2Array([start])
	for i in range(2, coords.size(), 6):
		var a := Vector2(coords[i], coords[i+1]) + origin
		var b := Vector2(coords[i+2], coords[i+3]) + origin
		var end := Vector2(coords[i+4], coords[i+5]) + origin
		for k in range(1, 13):
			result.append(start.bezier_interpolate(a, b, end, k / 12.0))
		start = end
	return result


static func _oval(x: float, y: float, rx: float, ry: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in 40:
		result.append(Vector2(x, y) + Vector2.from_angle(TAU * i / 40.0) * Vector2(rx, ry))
	return result


static func star(center: Vector2, radius: float, tips: int, inner: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in 2 * tips:
		var direction := Vector2.from_angle(PI * i / tips - PI * 0.5)
		result.append(center + direction * radius * (inner if i % 2 else 1.0))
	return result


func _paint(path: PackedVector2Array, fill: Color, width := 4.6) -> void:
	if path[0].is_equal_approx(path[-1]):
		path.remove_at(path.size() - 1)
	draw_colored_polygon(path, fill)
	if width > 0:
		path.append(path[0])
		draw_polyline(path, INK, width, true)


func _stroke(path: PackedVector2Array, shade: Color, width: float) -> void:
	draw_polyline(path, shade, width, true)
	draw_circle(path[0], width * 0.5, shade)
	draw_circle(path[-1], width * 0.5, shade)
