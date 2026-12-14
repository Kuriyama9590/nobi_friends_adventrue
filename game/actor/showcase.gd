extends Node2D

## 双人动作与随身物的近看舞台。两只角色、接触点和道具使用同一帧时钟。
const Actor = preload("res://actor/actor.gd")
const Friend = preload("res://actor/actor.tscn")
const Yard = preload("res://world/yard.gd")
const Props = preload("res://actor/starter_props.gd")
const PAIRS := ["five","snuggle","give"]
const SOLO := ["equip","hold","gesture","pack"]
const GEAR := ["木剑和小圆盾","大木盾","树枝杖","双木刃","小布包"]
const MOVES := ["举剑出发","举盾","念咒","双刃亮相","找饼干"]
const PEAK := ["举高","护住","点杖","展开","找到啦"]
const SHIELD_MOVE := "bump"
const CLIPS := {
	"bump":{"title":"盾击","frames":32,"marks":[[0,"准备"],[0.16,"缩一缩"],[0.34,"向前一弹"],[0.5,"回弹"],[0.76,"站稳"]]},
	"five":{"title":"击掌","frames":48,"marks":[[0,"准备"],[0.14,"屈膝"],[0.27,"伸爪"],[0.4,"碰掌"],[0.53,"落地"],[0.74,"收爪"]]},
	"snuggle":{"title":"贴贴","frames":72,"marks":[[0,"看一眼"],[0.13,"靠近"],[0.34,"贴住"],[0.46,"蹭一蹭"],[0.77,"分开"]]},
	"give":{"title":"分饼干","frames":84,"marks":[[0,"拿出"],[0.2,"递过去"],[0.39,"一起捧"],[0.54,"接过来"],[0.71,"谢谢"],[0.88,"收好"]]},
	"equip":{"title":"拿出","frames":30,"marks":[[0,"准备"],[0.18,"低头"],[0.39,"拿起"],[0.74,"站好"]]},
	"hold":{"title":"待机","frames":48,"marks":[[0,"呼吸"],[0.36,"眨眼"],[0.42,"呼吸"]]},
	"gesture":{"title":"展示","frames":48,"marks":[[0,"准备"],[0.12,"蓄势"],[0.33,"动作"],[0.65,"回落"],[0.92,"站好"]]},
	"pack":{"title":"收好","frames":30,"marks":[[0,"放低"],[0.4,"收回"],[0.78,"抬头"]]}
}

var lead := Friend.instantiate()
var partner := Friend.instantiate()
var props := Props.new()
var pose_name := ""
var _t := 0.0


func _ready() -> void:
	add_child(partner)
	add_child(lead)
	props.z_index = 6
	add_child(props)


static func clips(index: int) -> Dictionary:
	var result := CLIPS.duplicate()
	if index != 1:
		result.erase(SHIELD_MOVE)
	result.gesture = CLIPS.gesture.merged({"title":MOVES[index]}, true)
	return result


func sample(key: String, phase: float, first: int, second: int, outfits: Array = [], bones := false,
		contact := 0.0) -> void:
	_t = clampf(phase, 0, 1)
	for mark in CLIPS[key].marks:
		if _t < mark[0]:
			break
		pose_name = PEAK[first] if mark[1] == "动作" else mark[1]
	props.items.clear()
	props.transform = Transform2D.IDENTITY
	partner.visible = key in PAIRS
	_reset(lead, first, outfits, bones)
	if partner.visible:
		_reset(partner, second, outfits, bones)
		lead.scale = Vector2.ONE * Yard.RATIO[first]
		partner.scale = Vector2.ONE * Yard.RATIO[second]
		match key:
			"five": _high_five()
			"snuggle": _snuggle()
			"give": _give()
	else:
		_equipment(key, first, contact)
	props.queue_redraw()


func _reset(f, index: int, outfits: Array, bones: bool) -> void:
	f.set_hero(Actor.HEROES[index])
	f.transform = Transform2D.IDENTITY
	var hat: bool = not outfits.is_empty() and outfits[index].hat
	var scarf: bool = not outfits.is_empty() and outfits[index].scarf
	f.sample("idle", 0, hat, scarf, bones)


func _pose(f, height: float, tilt: float, face: String, lift := 0.0, lean := 0.0) -> void:
	f.body.scale = Vector2(1 + (1 - height) * 0.4, height)
	f.body.position.y = -12 - 33 * height - lift
	f.head.rotation_degrees = tilt
	f.head.position.x = lean
	f.crown.rotation_degrees = -0.45 * tilt
	f.neck.rotation_degrees = 0.3 * tilt
	f.neck.position = f.head.transform * Vector2(0,69) if f.hero == "Yesbi" else Vector2(lean * 0.3,-5)
	f.head.get_node("Face").set_cel(face)
	if f.hero == "Bibi":
		f.head.get_node("Face").set_flop(-0.6 * tilt + 2 * sin(TAU * _t))
	if f.hero == "Yesbi":
		for side in [-1,1]:
			var foot: Bone2D = f.body.get_node("RightFoot" if side > 0 else "LeftFoot")
			foot.position.x = (f.head.transform * Vector2(side * 29,94)).x


func _paw(f, side: int, point: Vector2, degrees := 0.0) -> void:
	var hand: Bone2D = f.body.get_node("RightHand" if side > 0 else "LeftHand")
	hand.get_node("Paw").set_layer(7)
	hand.rotation_degrees = degrees
	var center := Vector2.ZERO if f.hero == "Yesbi" else Vector2(side * 7,1)
	hand.position = f.body.transform.affine_inverse() * point - center.rotated(hand.rotation)


func _rest(f, side: int) -> Vector2:
	if f.hero == "Yesbi":
		return f.body.transform * f.head.transform * Vector2(side * 58,40)
	return f.body.transform * Vector2(side * 61,-1)


func _hold(a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a,b,_t) * (1 - smoothstep(c,d,_t))


func _width(f) -> float:
	return 70.0 if f.hero == "Yesbi" else 92.0


func _radius(f) -> float:
	return 10.5 if f.hero == "Yesbi" else 15.0


func _place(gap: float) -> void:
	# 先对齐左右脸颊，再用两人合起来的宽度做构图，身高差不靠放大补齐。
	var a: float = _width(lead) * lead.scale.x
	var b: float = _width(partner) * partner.scale.x
	lead.position.x = -b - 0.5 * gap
	partner.position.x = a + 0.5 * gap


func _high_five() -> void:
	var touch := _hold(0.23,0.40,0.48,0.75)
	var dip := _hold(0.05,0.20,0.21,0.32) + 0.66 * _hold(0.51,0.59,0.60,0.71)
	var hop := clampf((_t - 0.25) / 0.32,0,1)
	var arc := 4 * hop * (1 - hop)
	_place(21 - 22 * touch)
	var max_scale := maxf(lead.scale.x, partner.scale.x)
	var hit := Vector2(lead.position.x + _width(lead) * lead.scale.x - 0.5, -93 * max_scale)
	for f in [lead,partner]:
		var side := 1 if f == lead else -1
		var s: float = f.scale.x
		# 个子小的一方跳得高一些，两爪共用同一个世界坐标接触点。
		var lift := (17 + 63 * (max_scale / s - 1)) * arc
		var face := "laugh" if _t >= 0.4 and _t < 0.78 else ("blink" if dip > 0.83 else "smile")
		_pose(f, 1 - 0.095 * dip + 0.03 * arc, -side * 5 * touch, face, lift)
		var goal: Vector2 = f.transform.affine_inverse() * hit - Vector2(side * _radius(f),0)
		_paw(f,side,_rest(f,side).lerp(goal,touch),-side * 42 * touch)
		_paw(f,-side,_rest(f,-side) + Vector2(-side*7,-18) * arc,side * 26 * arc)


func _snuggle() -> void:
	var approach := _hold(0.12,0.34,0.78,0.99)
	var together := _hold(0.29,0.43,0.72,0.89)
	var rub := sin(TAU * 2.2 * (_t - 0.44)) * together
	_place(22 - 29 * approach)
	for f in [lead,partner]:
		var side := 1 if f == lead else -1
		var other = partner if side == 1 else lead
		var taller: float = maxf(0,f.scale.x - other.scale.x)
		var smile := 0.45 if side == 1 else 0.33
		var face := "beam" if _t >= smile and _t < 0.81 else "smile"
		if side == 1 and _t >= 0.34 and _t < 0.41:
			face = "blink"
		_pose(f,1 - 0.18 * taller * approach + side * 0.018 * rub,
			side * (4 * together + 2 * rub),face,0,side * 1.5 * approach)
		_paw(f,side,_rest(f,side) + Vector2(-side*4,6) * together)
		_paw(f,-side,_rest(f,-side) + Vector2(-side*4,-8) * together)
	if lead.hero in ["Nobi","Bobo"] and partner.hero in ["Nobi","Bobo"]:
		props.put("heart",Vector2(lead.position.x + _width(lead)*lead.scale.x,
			-176 - 29 * together),-7 + rub * 6,together * 0.7)


func _give() -> void:
	var reach := _hold(0.18,0.39,0.54,0.74)
	var accept := _hold(0.27,0.43,0.53,0.73)
	var show := _hold(0.03,0.15,0.87,0.98)
	var thank := _hold(0.68,0.75,0.76,0.85)
	var a: float = lead.scale.x
	var b: float = partner.scale.x
	var size := 0.5 * (a + b)
	var gap := 14 * size - 21 * absf(a - b)
	_place(gap)
	_pose(lead,1 - 0.04 * reach,3 * reach,"beam" if _t >= 0.52 and _t < 0.88 else "smile")
	_pose(partner,1 - 0.08 * thank,-4 * accept,"laugh" if _t >= 0.58 and _t < 0.91 else (
		"wow" if _t >= 0.24 and _t < 0.52 else "smile"))
	var center := Vector2(lead.position.x + _width(lead)*a + gap * 0.5 + (b-a)*9,-51 * size)
	var start: Vector2 = lead.transform * (Vector2(12,-35) if lead.hero == "Yesbi" else Vector2(23,-48))
	var finish: Vector2 = partner.transform * Vector2(-8,(-34 if partner.hero == "Yesbi" else -48) + thank * 5)
	var biscuit := start.lerp(center,smoothstep(0.18,0.39,_t)).lerp(finish,smoothstep(0.54,0.73,_t))
	props.put("biscuit",biscuit,lerpf(-10,12,smoothstep(0.2,0.7,_t)),size * show)
	for f in [lead,partner]:
		var side := 1 if f == lead else -1
		var pass_over := reach if side > 0 else accept
		var own := _hold(0,0.13,0.16,0.33) if side > 0 else _hold(0.56,0.73,0.87,1)
		var carry := _hold(0,0.13,0.54,0.72) if side > 0 else _hold(0.26,0.43,0.87,1)
		var home := start if side > 0 else finish
		var point: Vector2 = f.transform.affine_inverse() * home
		var span: float = 20 * size / f.scale.x
		var goal: Vector2 = f.transform.affine_inverse() * center
		goal += Vector2(-side * (span + 4),6)
		_paw(f,side,_rest(f,side).lerp((point + Vector2(side*span,7)).lerp(goal,pass_over),carry))
		_paw(f,-side,_rest(f,-side).lerp(point + Vector2(-side*span,7),own))


func _behind_shield(side: int, point: Vector2) -> void:
	_paw(lead,side,point)
	var hand := "RightHand" if side == 1 else "LeftHand"
	lead.body.get_node(hand + "/Paw").set_layer(3)


func run_equipped(stride: float, clothes: Dictionary) -> void:
	# 复用持物姿势的爪心位置。改用跑步骨架时，手和道具随同一次躯干起伏。
	var rest: Transform2D = lead.body.transform
	var hands := [lead.body.get_node("LeftHand"),lead.body.get_node("RightHand")]
	var anchors: Array[Vector2] = []
	var layers: Array[int] = []
	for i in 2:
		var hand: Bone2D = hands[i]
		anchors.append(hand.transform * Vector2(-7 if i==0 else 7,1))
		layers.append(hand.get_node("Paw").z_index)
	lead.sample("run",fposmod(stride,1.0),clothes.hat,clothes.scarf,false,Vector2.RIGHT)
	for i in 2:
		hands[i].position = anchors[i]
		hands[i].rotation = 0
		hands[i].get_node("Paw").set_layer(layers[i])
	props.transform = lead.body.transform * rest.affine_inverse()


func _equipment(key: String, index: int, contact: float) -> void:
	var holding := key == "hold"
	var performing := key in ["gesture",SHIELD_MOVE]
	var time := 1 - _t if key == "pack" else _t
	var ready := 1.0 if holding or performing else smoothstep(0.18,0.58,time)
	var breath := sin(TAU * _t) if holding else 0.0
	var dip := _hold(0.03,0.19,0.2,0.33) if performing else 0.0
	var move := _hold(0.20,0.36,0.64,0.93) if performing else 0.0
	var bump := _hold(0.23,0.35,0.40,0.59) if key == SHIELD_MOVE else 0.0
	var bounce := sin((_t - 0.36) * 4 * TAU) * move
	var pick := 0.0 if holding or performing else smoothstep(0,0.23,time) * (1 - smoothstep(0.28,0.61,time))
	var tilt: float = [-6, 0, 6, -4, -3][index] * move + 2 * breath + pick * 6
	var face := "blink" if holding and _t >= 0.36 and _t < 0.42 else "smile"
	if pick > 0.84 or dip > 0.81:
		face = "blink"
	elif move > 0.85:
		face = ["laugh","smile","beam","go","beam"][index]
	if bump > 0.5:
		face = "beam"
	var stretch: float = [0.05,0.065,-0.02,0.035,0.035][index]
	_pose(lead,1 + breath * 0.019 - dip * 0.08 - pick * 0.08 + stretch * move,tilt,face,29 * bump)
	var sway := Vector2(0,3 * dip - 1.7 * breath + 8 * pick)
	var right := _rest(lead,1)
	var left := _rest(lead,-1)
	match index:
		0:
			right = right.lerp(Vector2(65,-44) + sway + Vector2(9,-34) * move,ready)
			left = left.lerp(Vector2(-64,-42) + sway + Vector2(-4,-13) * move,ready)
			_behind_shield(-1,left)
			_paw(lead,1,right,-20 * move)
			props.put("buckler",left,-7 - 6 * move,ready)
			var angle := 35 + 3 * breath + 15 * dip - 17 * move + 6 * bounce
			props.put("long",right,lerpf(angle,79,contact),ready)
			return
		1:
			# Bobo 两只爪子一起托住大盾，遮挡关系不随时间轴方向改变。
			var shield := Vector2(17,-51) + sway + Vector2(-17,-2) * move
			shield += Vector2(51,0) * contact + Vector2(10,-14) * bump + Vector2(0,10) * (1 - ready)
			var size := ready * (0.87 + 0.09 * move + 0.25 * bump)
			_behind_shield(1,right.lerp(shield + Vector2(24,0),ready))
			_behind_shield(-1,left.lerp(shield - Vector2(34,0),ready))
			props.put("shield",shield,-5 * (1 - move) + breath * 1.4 + 5 * bump,
				size,false,1.25 + 0.09 * move - 0.14 * bump)
			return
		2:
			right = right.lerp(Vector2(69,-46) + sway + Vector2(6,-19) * move,ready)
			left += Vector2(15,-12) * move
			props.put("bud",right,23 + breath * 2 - 10 * dip + 12 * move + 13 * bounce,ready)
		3:
			for side in [-1,1]:
				var point: Vector2 = _rest(lead,side).lerp(Vector2(side * (57+16*move),
					-38-29*move+side*5*bounce) + sway,ready)
				_paw(lead,side,point)
				var angle: float = side * (54 - 29 * move + 7 * dip) + 4 * bounce
				if side > 0:
					angle = lerpf(angle,71,contact)
				props.put("short",point,angle,ready * 0.85,side < 0)
			return
		4:
			var bag := Vector2(-12 * move,-31) + sway
			var found := _hold(0.26,0.42,0.63,0.80) if performing else 0.0
			var snack := bag.lerp(Vector2(63,-82 + bounce * 3),found)
			props.put("biscuit",snack,10 * move,0.8 * found)
			props.put("bag",bag,5 * move,ready * 0.79)
			left = left.lerp(bag + Vector2(-29,1),ready)
			right = right.lerp((bag + Vector2(31,1)).lerp(snack + Vector2(0,15),found),ready)
	_paw(lead,1,right,-20 * move)
	_paw(lead,-1,left,14 * move)
