extends RefCounted
## D 农舍鸡、街坊小猫与犬的程序化造型。只造外形，姿态、行为和场景接入由主会话负责。
## 坐标：原点双脚地面，前方 +X，上 +Y，左侧 -Z。长度以米计，颜色为 sRGB。
## 结构：根下直接子节点 Body、Head、Tail、LegL、LegR，Head 下另有 Eyes。
## 关节：Body 原点在躯干中心，Head 在颈根，Tail 在尾根，LegL/LegR 在同侧髋部（同侧前后腿连为一组），
## Eyes 原点在双眼中点，眨眼只需缩放 Eyes.scale.y。
## 身高（到最高点）：cat 0.84、dog 0.95、hen 0.67（含鸡冠）、chick 0.34。
## 造型取向：圆润毛绒娃娃，圆脑袋、短口鼻、亮眼高光、淡腮红，色块少而暖，不加细碎点纹。
## 材质：自带一份羊毛着色（沿用 mill_hills/fleece.gdshader），毛绒顶点色第四通道取 0.25 走柔和明暗，
## 眼、鼻、喙、腿等硬质小件取 1.0 保持干净色块。不改公共 Kit。
const Kit := preload("res://mill_3d/kit.gd")
const UP := Vector3.UP
## 躯干下缘的轻微压暗，让大色块有圆滚滚的体积。
const SHADE := .07
const FUR := .25
const EYE := Color("2b1d26")
const SHINE := Color("ffffff")
const BLUSH := Color("ff9d98")
const PINK := Color("f08f8f")
const MOUTH := Color("5b3b38")
const BEAK := Color("f5a623")
const COMB := Color("e04a3f")
const CAT_ORANGE := Color("f3a55c")
const CAT_WHITE := Color("fff5e8")
const DOG_CREAM := Color("f8e3c0")
const DOG_MILK := Color("fff3df")
const DOG_COFFEE := Color("b07f58")
const HEN_WHITE := Color("fffaf0")
const HEN_SHADE := Color("efe6d8")
const CHICK_YELLOW := Color("ffe37d")
const CHICK_SHADE := Color("f8cf5a")

static var _felt: ShaderMaterial


## 独立预览与山镇共用同一份毛绒着色器。
static func material() -> ShaderMaterial:
	if not _felt:
		_felt = ShaderMaterial.new()
		_felt.shader = preload("res://mill_hills/fleece.gdshader")
	return _felt


## 返回未挂入树的根节点。kind 为 cat / dog / hen / chick。
static func make(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize()
	match kind:
		"cat":
			_cat(root)
		"dog":
			_dog(root)
		"hen":
			_hen(root)
		"chick":
			_chick(root)
		_:
			push_error("neighbors.gd：未知 kind「%s」，暂按 chick 造型返回" % kind)
			_chick(root)
	return root


static func _fur(ink: Color) -> Color:
	return Color(ink, FUR)


# 椭球零件：法线按椭球梯度重算，得到连续的柔光。pinch 让 +Y 一端收尖，用于耳朵和喙。
# reach 把上下半球沿本地 Y 分别推开一段，得到上下等粗的胶囊腿；腿因此能整段插进脚掌和躯干，不留断缝。
static func _blob(k, c: Vector3, r: Vector3, ink: Color, n := 12, turn := Basis.IDENTITY, pinch := 0., reach := Vector2.ZERO) -> void:
	var start: int = k._vertices.size()
	k.ball(Vector3.ZERO, r, ink, n)
	for i in range(start, k._vertices.size()):
		var u: Vector3 = k._vertices[i] / r
		var shape := u
		var lift := 1.
		if pinch > 0.:
			var t := (u.y + 1.) * .5
			var narrow := 1. - pinch * pow(t, 1.6)
			shape = Vector3(u.x * narrow, u.y, u.z * narrow)
			lift = 1. + pinch * .6 * t
		var offset: Vector3 = shape * r
		if u.y >= 0.:
			offset.y += reach.x
		else:
			offset.y -= reach.y
		var normal: Vector3 = Vector3(u.x / r.x, u.y / r.y * lift, u.z / r.z).normalized()
		k._vertices[i] = c + turn * offset
		k._normals[i] = turn * normal
		k._inks[i] = ink.darkened(SHADE * (1. - normal.y))


# 沿方向取椭球表面点。
static func _surface(c: Vector3, r: Vector3, dir: Vector3) -> Vector3:
	var d := dir.normalized()
	return c + d / sqrt((d.x / r.x) ** 2 + (d.y / r.y) ** 2 + (d.z / r.z) ** 2)


# 表面处的局部坐标架：x 为外法线，y 贴近世界上方。
static func _frame(c: Vector3, r: Vector3, p: Vector3) -> Basis:
	var n := ((p - c) / (r * r)).normalized()
	var up := (UP - n * n.dot(UP)).normalized()
	return Basis(n, up, n.cross(up))


# 一对深色眼睛加白亮点，返回双眼中点。
static func _eyes(head: Node3D, head_at: Vector3, k, c: Vector3, r: Vector3, look: Vector3, size: Vector3) -> Vector3:
	var lids := Kit.new()
	var mid := Vector3.ZERO
	for s: float in [-1., 1.]:
		var p := _surface(c, r, Vector3(look.x, look.y, look.z * s))
		var frame := _frame(c, r, p)
		_blob(k, p - frame.x * size.x * .3, size, EYE, 12, frame)
		_blob(k, p + frame.x * size.x * .5 + frame.y * size.y * .36 + frame.z * size.z * .26,
			Vector3.ONE * size.y * .3, SHINE, 8)
		# 弯弯的闭眼线贴脸铺成窄带，末端收尖。
		var top := Vector3.ZERO
		var bottom := Vector3.ZERO
		for j in 7:
			var f := j / 3. - 1.
			var q := p + frame.z * f * size.z + frame.y * (.32 * f * f - .14) * size.y
			var edge := _surface(c, r, q - c) + frame.x * .003
			var half := frame.y * size.y * (.18 - .13 * f * f)
			if j > 0:
				lids.quad(top, edge + half, edge - half, bottom, EYE)
			top = edge + half
			bottom = edge - half
		mid += p * .5
	_part(head, head_at, lids, "Dozing", mid).visible = false
	return mid


static func _blush(k, c: Vector3, r: Vector3, look: Vector3, size: Vector3) -> void:
	for s: float in [-1., 1.]:
		var p := _surface(c, r, Vector3(look.x, look.y, look.z * s))
		var frame := _frame(c, r, p)
		_blob(k, p + frame.x * size.x * .2, size, BLUSH, 10, frame)


# 贴在口鼻椭球表面上的一小段微笑弧线：细管沿表面走，中线抬出表面约 3/4 管径，
# 两端收圆，正面和侧面都看得清，不再埋进口鼻。
static func _smile(k, c: Vector3, r: Vector3, width: float, sag: float, rise: float, thick := .009) -> void:
	var steps := 12
	var last := Vector3.ZERO
	for i in steps + 1:
		var a := -1. + 2. * i / steps
		var bend: float = pow(2. * absf(a) - 1., 2.) if r.x < .11 else a * a
		var p := _surface(c, r, Vector3(1., -sag + rise * bend, width * a))
		p += ((p - c) / (r * r)).normalized() * thick * .75
		if i > 0:
			k.cylinder(last, p, thick, MOUTH, 6)
		if i == 0 or i == steps:
			_blob(k, p, Vector3.ONE * thick, MOUTH, 6)
		last = p


static func _ear(k, c: Vector3, r: Vector3, ink: Color, n: int, lean: float, pinch: float) -> void:
	_blob(k, c, r, ink, n, Basis(Vector3.RIGHT, lean), pinch)


# 零件几何按根坐标书写，节点原点放在关节上，网格再平移回去。
static func _part(parent: Node3D, parent_at: Vector3, k, tag: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = tag
	node.position = at - parent_at
	parent.add_child(node)
	var mesh: MeshInstance3D = k.bake(node)
	mesh.name = "Mesh"
	mesh.position = -at
	mesh.material_override = material()
	return node


# 橘白小猫：竖耳、长尾上翘、白口鼻和白爪。
static func _cat(root: Node3D) -> void:
	var body_at := Vector3(0., .335, 0.)
	var head_at := Vector3(.14, .43, 0.)
	var head_c := Vector3(.21, .575, 0.)
	var head_r := Vector3(.205, .185, .215)
	var k := Kit.new()
	_blob(k, body_at, Vector3(.235, .185, .19), _fur(CAT_ORANGE), 20)
	_blob(k, Vector3(.115, .295, 0.), Vector3(.15, .14, .15), _fur(CAT_WHITE), 16)
	_part(root, Vector3.ZERO, k, "Body", body_at)
	k = Kit.new()
	_blob(k, head_c, head_r, _fur(CAT_ORANGE), 28)
	_blob(k, Vector3(.352, .525, 0.), Vector3(.105, .075, .1), _fur(CAT_WHITE), 16)
	for s: float in [-1., 1.]:
		_ear(k, Vector3(.19, .725, s * .128), Vector3(.049, .116, .09), _fur(CAT_ORANGE), 12, s * .32, .72)
		_ear(k, Vector3(.217, .728, s * .127), Vector3(.027, .078, .053), PINK, 8, s * .32, .7)
	_blob(k, Vector3(.452, .548, 0.), Vector3(.02, .016, .028), PINK, 10)
	_smile(k, Vector3(.352, .525, 0.), Vector3(.105, .075, .1), .52, .27, .205, .0068)
	_blush(k, head_c, head_r, Vector3(.72, -.16, .62), Vector3(.008, .024, .036))
	var head := _part(root, Vector3.ZERO, k, "Head", head_at)
	k = Kit.new()
	var eyes_at := _eyes(head, head_at, k, head_c, head_r, Vector3(.82, .1, .56), Vector3(.02, .045, .036))
	_part(head, head_at, k, "Eyes", eyes_at)
	k = Kit.new()
	_blob(k, Vector3(-.253, .424, 0.), Vector3(.1, .05, .05), _fur(CAT_ORANGE), 12, Basis(Vector3.BACK, -.49))
	_blob(k, Vector3(-.323, .484, 0.), Vector3(.092, .051, .051), _fur(CAT_ORANGE), 12, Basis(Vector3.BACK, -.96))
	_blob(k, Vector3(-.36, .557, 0.), Vector3(.05, .096, .05), _fur(CAT_ORANGE), 12, Basis(Vector3.BACK, .21))
	_blob(k, Vector3(-.36, .635, 0.), Vector3.ONE * .05, _fur(CAT_WHITE), 10)
	_part(root, Vector3.ZERO, k, "Tail", Vector3(-.225, .4, 0.))
	for s: float in [-1., 1.]:
		k = Kit.new()
		for x: float in [.13, -.14]:
			# 胶囊腿从脚掌内部一直插到躯干里，两端都留足重叠，摆动时不露断缝。
			_blob(k, Vector3(x, .185, s * .105), Vector3(.058, .07, .058), _fur(CAT_ORANGE), 10, Basis.IDENTITY, 0., Vector2(.075, .075))
			_blob(k, Vector3(x + .014, .05, s * .105), Vector3(.07, .05, .066), _fur(CAT_WHITE), 10)
		_part(root, Vector3.ZERO, k, "LegL" if s < 0. else "LegR", Vector3(0., .24, s * .105))


# 奶油咖啡小狗：垂耳、短口鼻、背上咖啡色鞍斑、短尾上翘。
static func _dog(root: Node3D) -> void:
	var body_at := Vector3(0., .43, 0.)
	var head_at := Vector3(.18, .55, 0.)
	var head_c := Vector3(.27, .745, 0.)
	var head_r := Vector3(.225, .205, .235)
	var k := Kit.new()
	_blob(k, body_at, Vector3(.3, .23, .225), _fur(DOG_CREAM), 20)
	_blob(k, Vector3(-.06, .475, 0.), Vector3(.2, .165, .19), _fur(DOG_COFFEE), 16)
	_blob(k, Vector3(.19, .56, 0.), Vector3(.15, .13, .16), _fur(DOG_CREAM), 12)
	_part(root, Vector3.ZERO, k, "Body", body_at)
	k = Kit.new()
	_blob(k, head_c, head_r, _fur(DOG_CREAM), 28)
	_blob(k, Vector3(.445, .69, 0.), Vector3(.125, .1, .135), _fur(DOG_MILK), 16)
	_blob(k, Vector3(.562, .716, 0.), Vector3(.03, .024, .042), EYE, 10)
	_smile(k, Vector3(.445, .69, 0.), Vector3(.125, .1, .135), .44, .245, .175, .0075)
	for s: float in [-1., 1.]:
		_ear(k, Vector3(.225, .715, s * .245), Vector3(.085, .175, .05), _fur(DOG_COFFEE), 14, -s * .25, .35)
	_blush(k, head_c, head_r, Vector3(.72, -.16, .62), Vector3(.008, .026, .038))
	var head := _part(root, Vector3.ZERO, k, "Head", head_at)
	k = Kit.new()
	var eyes_at := _eyes(head, head_at, k, head_c, head_r, Vector3(.82, .03, .52), Vector3(.02, .047, .037))
	_part(head, head_at, k, "Eyes", eyes_at)
	k = Kit.new()
	_blob(k, Vector3(-.305, .566, 0.), Vector3(.14, .057, .057), _fur(DOG_CREAM), 12, Basis(Vector3.BACK, -.77))
	_blob(k, Vector3(-.378, .676, 0.), Vector3(.056, .11, .056), _fur(DOG_CREAM), 12, Basis(Vector3.BACK, .29))
	_blob(k, Vector3(-.39, .762, 0.), Vector3.ONE * .052, _fur(DOG_COFFEE), 10)
	_part(root, Vector3.ZERO, k, "Tail", Vector3(-.285, .52, 0.))
	for s: float in [-1., 1.]:
		k = Kit.new()
		for x: float in [.16, -.17]:
			# 胶囊腿从脚掌内部一直插到躯干里，两端都留足重叠，摆动时不露断缝。
			_blob(k, Vector3(x, .205, s * .12), Vector3(.066, .08, .066), _fur(DOG_CREAM), 10, Basis.IDENTITY, 0., Vector2(.085, .085))
			_blob(k, Vector3(x + .016, .058, s * .12), Vector3(.08, .058, .076), _fur(DOG_MILK), 10)
		_part(root, Vector3.ZERO, k, "LegL" if s < 0. else "LegR", Vector3(0., .28, s * .12))


# 白母鸡：红冠红肉垂、橙喙橙脚、翘尾三片。
static func _hen(root: Node3D) -> void:
	var body_at := Vector3(0., .33, 0.)
	var head_at := Vector3(.13, .4, 0.)
	var head_c := Vector3(.19, .47, 0.)
	var head_r := Vector3(.15, .14, .15)
	var k := Kit.new()
	_blob(k, body_at, Vector3(.235, .205, .205), _fur(HEN_WHITE), 24)
	for s: float in [-1., 1.]:
		_blob(k, Vector3(-.03, .335, s * .175), Vector3(.15, .115, .062), _fur(HEN_SHADE), 14)
	_part(root, Vector3.ZERO, k, "Body", body_at)
	k = Kit.new()
	_blob(k, head_c, head_r, _fur(HEN_WHITE), 24)
	_blob(k, Vector3(.145, .598, 0.), Vector3(.034, .044, .028), COMB, 10)
	_blob(k, Vector3(.19, .615, 0.), Vector3(.04, .05, .03), COMB, 10)
	_blob(k, Vector3(.236, .596, 0.), Vector3(.032, .04, .026), COMB, 10)
	_blob(k, Vector3(.345, .452, 0.), Vector3(.032, .062, .042), BEAK, 10, Basis(Vector3.BACK, -PI * .5), .75)
	_blob(k, Vector3(.322, .395, 0.), Vector3(.022, .04, .028), COMB, 10)
	_blush(k, head_c, head_r, Vector3(.7, -.2, .62), Vector3(.006, .02, .03))
	var head := _part(root, Vector3.ZERO, k, "Head", head_at)
	k = Kit.new()
	var eyes_at := _eyes(head, head_at, k, head_c, head_r, Vector3(.8, .1, .55), Vector3(.016, .036, .03))
	_part(head, head_at, k, "Eyes", eyes_at)
	k = Kit.new()
	_blob(k, Vector3(-.245, .46, 0.), Vector3(.06, .09, .07), _fur(HEN_WHITE), 12)
	_blob(k, Vector3(-.285, .545, 0.), Vector3(.05, .085, .055), _fur(HEN_SHADE), 12)
	for s: float in [-1., 1.]:
		_blob(k, Vector3(-.262, .495, s * .062), Vector3(.05, .08, .045), _fur(HEN_WHITE), 12)
	_part(root, Vector3.ZERO, k, "Tail", Vector3(-.2, .42, 0.))
	for s: float in [-1., 1.]:
		k = Kit.new()
		_blob(k, Vector3(0., .165, s * .085), Vector3(.06, .06, .055), _fur(HEN_WHITE), 10)
		_blob(k, Vector3(.005, .085, s * .085), Vector3(.022, .085, .022), BEAK, 10)
		_blob(k, Vector3(.035, .018, s * .085), Vector3(.06, .018, .05), BEAK, 10)
		_part(root, Vector3.ZERO, k, "LegL" if s < 0. else "LegR", Vector3(0., .2, s * .085))


# 嫩黄小鸡：圆滚滚的身子和小翘尾。
static func _chick(root: Node3D) -> void:
	var body_at := Vector3(0., .145, 0.)
	var head_at := Vector3(.05, .17, 0.)
	var head_c := Vector3(.085, .235, 0.)
	var head_r := Vector3(.105, .1, .105)
	var k := Kit.new()
	_blob(k, body_at, Vector3(.135, .125, .13), _fur(CHICK_YELLOW), 28)
	for s: float in [-1., 1.]:
		_blob(k, Vector3(-.015, .15, s * .115), Vector3(.07, .05, .032), _fur(CHICK_SHADE), 12)
	_part(root, Vector3.ZERO, k, "Body", body_at)
	k = Kit.new()
	_blob(k, head_c, head_r, _fur(CHICK_YELLOW), 28)
	_blob(k, Vector3(.196, .226, 0.), Vector3(.018, .036, .028), BEAK, 10, Basis(Vector3.BACK, -PI * .5), .75)
	_blush(k, head_c, head_r, Vector3(.7, -.2, .62), Vector3(.005, .016, .024))
	var head := _part(root, Vector3.ZERO, k, "Head", head_at)
	k = Kit.new()
	var eyes_at := _eyes(head, head_at, k, head_c, head_r, Vector3(.8, .08, .55), Vector3(.013, .03, .025))
	_part(head, head_at, k, "Eyes", eyes_at)
	k = Kit.new()
	_blob(k, Vector3(-.145, .215, 0.), Vector3(.035, .045, .035), _fur(CHICK_YELLOW), 12)
	_blob(k, Vector3(-.168, .258, 0.), Vector3(.028, .035, .028), _fur(CHICK_SHADE), 12)
	_part(root, Vector3.ZERO, k, "Tail", Vector3(-.12, .19, 0.))
	for s: float in [-1., 1.]:
		k = Kit.new()
		_blob(k, Vector3(0., .045, s * .05), Vector3(.014, .045, .014), BEAK, 10)
		_blob(k, Vector3(.022, .011, s * .05), Vector3(.036, .011, .03), BEAK, 10)
		_part(root, Vector3.ZERO, k, "LegL" if s < 0. else "LegR", Vector3(0., .09, s * .05))
