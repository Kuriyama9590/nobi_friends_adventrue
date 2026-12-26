extends Node3D
## 翡翠绿金丝带礼盒与水晶雪景球（圣诞老人的第二份礼物）。
## 球内景观：冬日松林里五小只一起堆雪人。雪人戴绒帽和围巾。
## 五只穿自己的毛衫依偎在一起，雪橇从松树后面飞过来。
## 坐标：节点原点在盒底中心，+Z 为正面；闭合外廓约宽深 .55、含蝴蝶结高约 .61。
## globe 根的原点在雪景球木雕底座底面中心；玻璃球心位于 globe 局部 (0, .285, 0)，球径 .46。
## bow 为盒盖顶结中心的锚点；开盒后盒盖向后滑落平放在盒底外后方地面，不再立起挡背景。
## show_gift 与 display_only 均只由参数决定姿态，不读取上一帧、不使用 TIME，也不新建网格。

const Cast = preload("res://nobi_study/friend_models.gd")
const Wardrobe = preload("res://nobi_study/wardrobe.gd")
const Shop = preload("res://snow_street/fitting_room.gd")

# 外观翡翠、松石与金
const EMERALD := "0e5f50"
const EMERALD_DEEP := "0a493f"
const TURQUOISE := "17887c"
const GOLD := "f0b43c"
const GOLD_BRIGHT := "ffd978"
const GOLD_PALE := "ffeeb6"
const GOLD_DARK := "c48324"
const VELVET := "176e60"
const LINING := "1e7f72"

# 盒体几何关键尺寸
const WALL_HINGE_Y := .036
const WALL_H := .395
const WALL_OFF := .2655
const HINGE_LID := Vector3(0, .4325, -.275)
const LID_CHILD_POS := Vector3(0, .023, .275)
const BOW_LID_Y := .056
# 打开后盒盖平放中心（外顶面朝上，蝴蝶结朝上不钻地），盒盖前沿远离外翻的后壁。
const LID_FLAT_CENTER := Vector3(0, .025, -1.10)
const GLOBE_Y_OPEN := .115
const GROUND_Y := .124

# 球内微缩布局
const SNOWMAN_BASE := Vector3(0, GROUND_Y, -.045)
const MINI_HEIGHT := .087
# 正式模型顺序。中间微微垫高，靠外两只向里歪头，猫和小胡萝卜依在前排。
const HUDDLE := [
	Vector3(-.005, .020, .046), Vector3(-.079, .001, .053), Vector3(.069, .001, .051),
	Vector3(.021, .001, .097), Vector3(-.018, .001, .102)
]

const SPHERE_C := Vector3(0, .285, 0)
const SPHERE_R := .23
const ORBIT_R := .163
const Y_PARK := .282
const THETA0 := -1.035
const THETA_PHOTO := -.98
const RIG_SCALE := .79
const SNOW_COUNT := 120
const TRAIL_COUNT := 30

const TOP_BASIS := Basis(Vector3.RIGHT, -PI * .5)

const GLASS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = pow(1.0 - nv, 3.2);
	float l1 = exp(-pow(abs(n.x + 0.67 - n.y * 0.22) * 14.0, 2.0))
		* smoothstep(0.05, 0.45, n.y) * (1.0 - smoothstep(0.58, 0.86, n.y)) * smoothstep(0.15, 0.65, n.z);
	float l2 = exp(-pow(abs(n.x - 0.78 + n.y * 0.12) * 27.0, 2.0))
		* smoothstep(0.0, 0.30, n.y) * (1.0 - smoothstep(0.35, 0.65, n.y)) * smoothstep(0.10, 0.60, n.z);
	float crown = smoothstep(0.88, 0.985, dot(n, normalize(vec3(0.18, 0.86, 0.47))));
	float window = smoothstep(0.984, 0.995, dot(n, normalize(vec3(-0.42, 0.65, 0.61))));
	float sheen = l1 * 0.65 + l2 * 0.43 + crown * 0.17 + window * 0.50;
	vec3 col = mix(vec3(0.46, 0.76, 0.80), vec3(0.88, 0.95, 0.97), clamp(sheen + fres * 0.5, 0.0, 1.0));
	ALBEDO = min(col, vec3(0.90));
	ALPHA = clamp(0.020 + fres * 0.46 + sheen * 0.47, 0.0, 0.56);
}
"""

# 后半球上的夜蓝镀层。让桌面和壁炉的亮线在球缘隐去，前半球仍是透明玻璃。
const LINER_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
varying vec3 sphere;
void vertex() {
	sphere = NORMAL;
}
void fragment() {
	vec3 d = normalize(sphere);
	float horizon = 1.0 - smoothstep(-0.5, 0.8, d.y);
	float glow = smoothstep(0.45, 1.0, dot(d, normalize(vec3(-0.65,0.2,-0.73))));
	vec3 ink = mix(vec3(0.014,0.029,0.120), vec3(0.052,0.245,0.356), horizon);
	ALBEDO = ink + vec3(0.025,0.14,0.115) * glow;
	ALPHA = smoothstep(0.0, 0.30, -d.z);
}
"""

const SNOW_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
void fragment() {
	vec3 n = normalize(NORMAL);
	float k = 0.80 + 0.20 * max(0.0, dot(n, normalize(vec3(-0.3, 0.8, 0.5))));
	ALBEDO = vec3(0.92, 0.94, 0.98) * k;
}
"""

const TRAIL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
void fragment() {
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.0)) * vec3(1.0, 0.95, 0.78);
}
"""

var bow: Node3D
var globe: Node3D
var mats: Dictionary = {}
var cache: Dictionary = {}

var _packaging: Node3D
var _lid_hinge: Node3D
var _lid: Node3D
var _walls: Array[Node3D] = []
var _lift: Node3D
var _globe_body: Node3D
var _at_rest := false
var _sleigh: Node3D
var _reveal_fx: Node3D
var _reveal_stars: Array[Node3D] = []

var _snow_mm: MultiMesh
var _trail_mm: MultiMesh

# 雪花固定参数（只在 build 生成一次）
var _f_rest := PackedVector3Array()
var _f_peak := PackedFloat32Array()
var _f_delay := PackedFloat32Array()
var _f_land := PackedFloat32Array()
var _f_local_r := PackedFloat32Array()
var _f_size := PackedFloat32Array()
var _f_phase := PackedFloat32Array()
var _f_still_f := PackedFloat32Array()

# 雪落点避障圆（x, z, 半径），在 build 内写入
var _obstacles_xz: Array[Vector3] = []


static func at(parent: Node3D, label: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = label
	parent.add_child(n)
	n.position = pos
	return n


func build(custom: Dictionary = {}, wrapped_only := false) -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	_walls.clear()
	_reveal_stars.clear()
	_obstacles_xz.clear()
	cache.clear()
	_f_rest.clear()
	_f_peak.clear()
	_f_delay.clear()
	_f_land.clear()
	_f_local_r.clear()
	_f_size.clear()
	_f_phase.clear()
	_f_still_f.clear()

	mats = custom if not custom.is_empty() else Shop._make_mats(.95)

	# 包装全部放在 _packaging 下，供 display_only 一键隐藏；雪景球独立挂在本节点下。
	_packaging = at(self, "Packaging")
	_build_base()
	_build_lid_and_bow()
	_build_walls()
	_build_lift()
	_build_reveal_fx()

	globe = at(self, "SnowGlobe")
	# 屋顶镜头只见包装，不再为闭合的盒子生成第二组角色和五块表情画布。
	if wrapped_only:
		_sleigh = null
		show_gift(0.0, -1.0, true)
		return
	_globe_body = at(globe, "GlobeBody")
	_build_globe_interior()
	_build_forest_and_drifts()
	_build_snowman()
	_build_friends()
	_build_glass()

	_sleigh = at(_globe_body, "SleighOrbit")
	_build_sleigh(_sleigh)
	_sleigh.scale = Vector3.ONE * RIG_SCALE

	_build_snow_mm()
	_build_trail_mm()
	_seed_flakes()
	show_gift(0.0, -1.0, true)


# ---------------------------------------------------------------------------
# 包装：盒底、盒盖与蝴蝶结、四壁、升降绒托柱（外观与首版一致）
# ---------------------------------------------------------------------------

func _build_base() -> void:
	var root := at(_packaging, "BoxBase")
	var b = Shop.Builder.new(cache)
	b.box(Vector3(0, .007, 0), Vector3(.55, .014, .55), GOLD_DARK)
	b.box(Vector3(0, .006, 0), Vector3(.548, .008, .548), GOLD)
	b.box(Vector3(0, .020, 0), Vector3(.542, .014, .542), EMERALD_DEEP)
	b.box(Vector3(0, .029, 0), Vector3(.55, .007, .55), GOLD)
	b.box(Vector3(0, .0335, 0), Vector3(.542, .003, .542), EMERALD)
	b.box(Vector3(0, .038, 0), Vector3(.514, .010, .514), VELVET)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * .252, .041, 0), Vector3(.005, .006, .506), GOLD)
		b.box(Vector3(0, .041, s * .252), Vector3(.506, .006, .005), GOLD)
	for i in 17:
		var x := (i - 8) * .030
		b.ball(Vector3(x, .020, .271), Vector3.ONE * .0045, GOLD_BRIGHT, "solid", true)
		b.ball(Vector3(x, .020, -.271), Vector3.ONE * .0045, GOLD_BRIGHT, "solid", true)
		b.ball(Vector3(.271, .020, x), Vector3.ONE * .0045, GOLD_BRIGHT, "solid", true)
		b.ball(Vector3(-.271, .020, x), Vector3.ONE * .0045, GOLD_BRIGHT, "solid", true)
	b.finish(root, mats, [])


func _build_lid_and_bow() -> void:
	_lid_hinge = at(_packaging, "LidHinge", HINGE_LID)
	_lid = at(_lid_hinge, "Lid", LID_CHILD_POS)
	var b = Shop.Builder.new(cache)
	b.box(Vector3.ZERO, Vector3(.55, .046, .55), EMERALD)
	b.box(Vector3(0, .0234, 0), Vector3(.486, .0018, .486), TURQUOISE)
	b.box(Vector3(0, -.016, 0), Vector3(.551, .006, .551), GOLD)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * .240, .0248, 0), Vector3(.0045, .0014, .484), GOLD_BRIGHT)
		b.box(Vector3(0, .0248, s * .240), Vector3(.484, .0014, .0045), GOLD_BRIGHT)
	b.box(Vector3(0, .0254, 0), Vector3(.55, .0026, .058), GOLD)
	b.box(Vector3(0, .0257, 0), Vector3(.058, .0028, .55), GOLD)
	b.box(Vector3(0, .027, 0), Vector3(.55, .0012, .020), GOLD_BRIGHT)
	b.box(Vector3(0, .0272, 0), Vector3(.020, .0012, .55), GOLD_BRIGHT)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * .2748, 0, 0), Vector3(.0018, .040, .058), GOLD)
		b.box(Vector3(0, 0, s * .2748), Vector3(.058, .040, .0018), GOLD)
		b.box(Vector3(s * .2754, 0, 0), Vector3(.0012, .036, .020), GOLD_BRIGHT)
		b.box(Vector3(0, 0, s * .2754), Vector3(.020, .036, .0012), GOLD_BRIGHT)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := Vector3(sx * .162, .0256, sz * .162)
			if sx * sz > 0.0:
				_snowflake_flat(b, p, TOP_BASIS, .025, GOLD_PALE)
			else:
				_star3d(b, p, TOP_BASIS, .021, GOLD_BRIGHT)
			b.ball(p + Vector3(sx * .034, .0008, -sz * .034), Vector3.ONE * .005, GOLD, "solid", true)
	b.finish(_lid, mats, [])

	bow = at(_lid, "GoldBowAnchor", Vector3(0, BOW_LID_Y, 0))
	b = Shop.Builder.new(cache)
	for side: float in [-1.0, 1.0]:
		_ribbon_tail(b, side)
	_ribbon_loop(b, -1.0)
	_ribbon_loop(b, 1.0)
	b.ball(Vector3(0, .002, 0), Vector3(.076, .058, .070), GOLD, "solid", false)
	b.ball(Vector3(-.008, .016, .026), Vector3(.042, .020, .018), GOLD_BRIGHT, "solid", true, Basis(Vector3.BACK, -.22))
	b.torus(Vector3(0, .004, 0), .064, .008, GOLD_DARK, Basis(Vector3.RIGHT, PI * .5))
	_star3d(b, Vector3(0, .010, .036), Basis.IDENTITY, .016, GOLD_PALE)
	b.finish(bow, mats, [])


func _build_walls() -> void:
	var specs := [
		[Vector3(0, WALL_HINGE_Y, WALL_OFF), "front", .55],
		[Vector3(0, WALL_HINGE_Y, -WALL_OFF), "back", .55],
		[Vector3(-WALL_OFF, WALL_HINGE_Y, 0), "left", .515],
		[Vector3(WALL_OFF, WALL_HINGE_Y, 0), "right", .515],
	]
	for item: Array in specs:
		var hinge := at(_packaging, "Wall_" + str(item[1]), item[0])
		var panel := at(hinge, "Panel")
		match str(item[1]):
			"front":
				panel.basis = Basis.IDENTITY
			"back":
				panel.basis = Basis(Vector3.UP, PI)
			"left":
				panel.basis = Basis(Vector3.UP, -PI * .5)
			"right":
				panel.basis = Basis(Vector3.UP, PI * .5)
		var b = Shop.Builder.new(cache)
		_wall_art(b, float(item[2]))
		b.finish(panel, mats, [])
		_walls.append(hinge)


func _wall_art(b, w: float) -> void:
	var hy := WALL_H * .5
	b.box(Vector3(0, hy, 0), Vector3(w, WALL_H, .016), EMERALD)
	b.box(Vector3(0, hy, .0086), Vector3(w - .048, WALL_H - .048, .0016), TURQUOISE)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * (w * .5 - .024), hy, .0096), Vector3(.0042, WALL_H - .048, .0012), GOLD)
		b.box(Vector3(0, hy + s * (WALL_H * .5 - .024), .0096), Vector3(w - .048, .0042, .0012), GOLD)
		b.box(Vector3(s * (w * .5 - .034), hy, .0098), Vector3(.0022, WALL_H - .068, .001), GOLD_PALE)
		b.box(Vector3(0, hy + s * (WALL_H * .5 - .034), .0098), Vector3(w - .068, .0022, .001), GOLD_PALE)
	b.box(Vector3(0, hy, .0102), Vector3(.058, WALL_H, .0024), GOLD)
	b.box(Vector3(0, hy, .0115), Vector3(.020, WALL_H, .001), GOLD_BRIGHT)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * .0245, hy, .0114), Vector3(.0024, WALL_H, .001), GOLD_DARK)
	for j in 5:
		var yy := .055 + j * .071
		_snowflake_flat(b, Vector3(0, yy, .0119), Basis.IDENTITY, .011, GOLD_PALE)
	for sx: float in [-1.0, 1.0]:
		for q: float in [.24, .76]:
			var px := sx * (w * .5 - .068)
			var py := WALL_H * q
			if (sx > 0.0) == (q < .5):
				_snowflake_flat(b, Vector3(px, py, .0104), Basis.IDENTITY, .025, GOLD_PALE)
			else:
				_star3d(b, Vector3(px, py, .0106), Basis.IDENTITY, .022, GOLD_BRIGHT)
			b.ball(Vector3(px - sx * .034, py + .028, .0106), Vector3.ONE * .0055, GOLD_BRIGHT, "solid", true)
			b.ball(Vector3(px + sx * .034, py - .028, .0106), Vector3.ONE * .0055, GOLD_BRIGHT, "solid", true)
	b.box(Vector3(0, WALL_H - .003, 0), Vector3(w, .006, .017), GOLD)
	b.box(Vector3(0, WALL_H - .003, .009), Vector3(w - .01, .0022, .001), GOLD_BRIGHT)
	b.box(Vector3(0, .004, 0), Vector3(w, .008, .017), GOLD_DARK)
	for sx: float in [-1.0, 1.0]:
		for yy: float in [.018, WALL_H - .018]:
			b.box(Vector3(sx * (w * .5 - .014), yy, .0094), Vector3(.022, .005, .0018), GOLD)
			b.box(Vector3(sx * (w * .5 - .005), yy + (-.006 if yy < .1 else .006), .0094), Vector3(.005, .017, .0018), GOLD)
			b.ball(Vector3(sx * (w * .5 - .014), yy, .011), Vector3.ONE * .0045, GOLD_BRIGHT, "solid", true)
	b.box(Vector3(0, hy, -.0084), Vector3(w - .012, WALL_H - .012, .001), LINING)
	for ix in 5:
		for iy in 6:
			var lx := (ix - 2) * (w - .10) / 4.0
			var ly := .042 + iy * (WALL_H - .084) / 5.0
			if absf(lx) < .038:
				continue
			b.box(Vector3(lx, ly, -.0091), Vector3(.0075, .0075, .001), GOLD, Basis(Vector3.BACK, PI * .25))
	_star3d(b, Vector3(0, hy, -.0095), Basis(Vector3.UP, PI), .032, GOLD_BRIGHT)
	b.box(Vector3(0, WALL_H - .016, -.009), Vector3(w - .02, .003, .001), GOLD)


func _build_lift() -> void:
	_lift = at(_packaging, "VelvetLift")
	var b = Shop.Builder.new(cache)
	b.cyl(Vector3(0, .5, 0), Vector3(.144, 1.0, .144), VELVET, .96, Basis.IDENTITY, "solid", 32)
	for i in 12:
		var a := TAU * i / 12.0
		var p0 := Vector3(cos(a) * .0705, 0, sin(a) * .0705)
		var p1 := Vector3(cos(a) * .0705, 1.0, sin(a) * .0705)
		b.rod(p0, p1, .0055, GOLD if i % 2 == 0 else GOLD_BRIGHT)
	b.finish(_lift, mats, [])


# ---------------------------------------------------------------------------
# 雪景球底座与玻璃（保留首版车削木雕与细金边）
# ---------------------------------------------------------------------------

func _build_globe_interior() -> void:
	var b = Shop.Builder.new(cache)
	_lathe(b, [
		Vector2(0.0, 0.0), Vector2(.116, 0.0), Vector2(.134, .003), Vector2(.142, .010),
		Vector2(.142, .020), Vector2(.136, .026), Vector2(0.0, .026),
	], "4e2619")
	_lathe(b, [
		Vector2(0.0, .025), Vector2(.130, .026), Vector2(.121, .042), Vector2(.121, .064),
		Vector2(.127, .082), Vector2(.142, .100), Vector2(.158, .113), Vector2(.162, .119), Vector2(0.0, .119),
	], "7c4027")
	for i in 16:
		var a := TAU * i / 16.0
		var ca := cos(a)
		var sa := sin(a)
		b.rod(Vector3(ca * .124, .036, sa * .124), Vector3(ca * .123, .060, sa * .123), .0075, "935330")
		b.rod(Vector3(ca * .123, .060, sa * .123), Vector3(ca * .136, .092, sa * .136), .0075, "935330")
	b.torus(Vector3(0, .011, 0), .288, .0065, GOLD)
	b.torus(Vector3(0, .028, 0), .268, .005, GOLD_BRIGHT)
	b.torus(Vector3(0, .118, 0), .326, .009, GOLD)
	b.torus(Vector3(0, .1235, 0), .314, .004, GOLD_BRIGHT)
	for i in 28:
		var a := TAU * i / 28.0
		b.ball(Vector3(cos(a) * .1225, .058, sin(a) * .1225), Vector3.ONE * .0075, GOLD, "solid", true)
	for i in 12:
		var a := TAU * i / 12.0 + PI / 12.0
		var n := Vector3(cos(a), .16, sin(a)).normalized()
		var rgt := Vector3.UP.cross(n).normalized()
		var up := n.cross(rgt).normalized()
		_star3d(b, Vector3(cos(a) * .139, .104, sin(a) * .139), Basis(rgt, up, n), .011, GOLD_BRIGHT)
	# 底座下方绒垫（-0.02..0）与雪地台（顶面 y=.124）。
	b.cyl(Vector3(0, -.010, 0), Vector3(.322, .020, .322), EMERALD_DEEP, .97, Basis.IDENTITY, "solid", 40)
	b.torus(Vector3(0, -.006, 0), .324, .006, GOLD)
	b.cyl(Vector3(0, .1185, 0), Vector3(.308, .011, .308), "f2f6ff", .99, Basis.IDENTITY, "solid", 48)
	b.finish(_globe_body, mats, [])


func _build_glass() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "CrystalShell"
	var sm := SphereMesh.new()
	sm.radius = SPHERE_R
	sm.height = SPHERE_R * 2.0
	sm.radial_segments = 64
	sm.rings = 32
	mi.mesh = sm
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GLASS_SHADER
	mat.shader = sh
	mat.render_priority = 6
	mi.material_override = mat
	mi.position = SPHERE_C
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_globe_body.add_child(mi)
	var liner := MeshInstance3D.new()
	liner.name = "NightSky"
	liner.mesh = sm
	var blue := ShaderMaterial.new()
	var sky := Shader.new()
	sky.code = LINER_SHADER
	blue.shader = sky
	blue.render_priority = 4
	liner.material_override = blue
	liner.position = SPHERE_C
	liner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_globe_body.add_child(liner)


# ---------------------------------------------------------------------------
# 冬日松林：积雪杉树、金星、雪丘与避障圆登记
# ---------------------------------------------------------------------------

# 树参数：[x, z, 总高(含顶星), 底层半径, 层数]
static func _tree_specs() -> Array:
	return [
		[-.086, -.082, .152, .022, 5],
		[-.126, -.038, .133, .025, 4],
		[-.044, -.108, .078, .015, 4],
		[.086, -.084, .148, .023, 5],
		[.126, -.034, .142, .026, 5],
		[.042, -.110, .074, .015, 4],
	]


static func friend_ground_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: Vector3 in HUDDLE:
		out.append(p + Vector3.UP * GROUND_Y)
	return out


func _register_obstacles() -> void:
	_obstacles_xz.clear()
	_obstacles_xz.append(Vector3(SNOWMAN_BASE.x, SNOWMAN_BASE.z, .079))
	for i in 5:
		var p: Vector3 = HUDDLE[i]
		_obstacles_xz.append(Vector3(p.x, p.z, .043 * Cast.RATIO[i]))
	for t: Array in _tree_specs():
		_obstacles_xz.append(Vector3(float(t[0]), float(t[1]), float(t[3]) + .004))


func _build_forest_and_drifts() -> void:
	_register_obstacles()
	var b = Shop.Builder.new(cache)
	for idx in _tree_specs().size():
		var t: Array = _tree_specs()[idx]
		_fir_tree(b, Vector3(float(t[0]), GROUND_Y, float(t[1])), float(t[2]), float(t[3]), int(t[4]), idx)
	# 后方沿玻璃内壁起伏的雪丘（避开小树与外围五只的脚底）。
	var drift_spots := [
		[Vector3(-.122, .124, -.082), Vector3(.040, .022, .034)],
		[Vector3(-.092, .124, -.114), Vector3(.044, .024, .030)],
		[Vector3(-.012, .124, -.136), Vector3(.056, .024, .032)],
		[Vector3(.092, .124, -.112), Vector3(.044, .024, .030)],
		[Vector3(.124, .124, -.078), Vector3(.038, .020, .032)],
		[Vector3(-.148, .124, -.020), Vector3(.026, .016, .034)],
		[Vector3(.148, .124, -.020), Vector3(.026, .016, .034)],
	]
	for ds: Array in drift_spots:
		b.ball(ds[0] + Vector3(0, .002, 0), ds[1], "f7faff", "solid", false)
		b.ball(ds[0] + Vector3(.006, -.001, .004), ds[1] * Vector3(.72, .72, .72), "e6effd", "solid", true)
	# 雪人底部周围一圈松软积雪（贴在雪人身下外圈，不压朋友）。
	for i in 10:
		var a := TAU * i / 10.0
		var rr := .050
		b.ball(SNOWMAN_BASE + Vector3(cos(a) * rr, .002, sin(a) * rr * .92), Vector3(.032, .017, .028), "f9fcff" if i % 2 == 0 else "eaf2fd", "solid", true)
	# 脚下是一整片新雪，中间稍稍隆起。
	b.ball(Vector3(-.005, GROUND_Y, .046), Vector3(.108, .044, .076), "f0f6ff")
	for i in 5:
		var drop:float = .048 * Cast.RATIO[i]
		b.ball(HUDDLE[i]+Vector3.UP*GROUND_Y,Vector3(drop,.0035,drop*.65),"cedee7","solid",true)
	b.finish(_globe_body, mats, [])


func _fir_tree(b, base: Vector3, total_h: float, base_r: float, tiers: int, seed_k: int) -> void:
	# 棕色小树干露出雪地。
	var foliage_top := total_h - .012
	b.cyl(base + Vector3(0, .010, 0), Vector3(base_r * .42, .022, base_r * .42), "6b422b", .85, Basis.IDENTITY, "solid", 12)
	var greens := ["1b5d4b", "236e58", "2b7d63", "1f674f"]
	var tier_span := (foliage_top - .014) / float(tiers)
	for k in tiers:
		var y0 := .010 + float(k) * tier_span * .86
		var frac := 1.0 - float(k) / float(tiers) * .76
		var r_bot := base_r * frac
		var h_cone := tier_span * 1.24
		# 松针深绿锥层（ratio .06 收出尖顶）。
		b.cyl(base + Vector3(0, y0 + h_cone * .5, 0), Vector3(r_bot * 2.0, h_cone, r_bot * 2.0), greens[(k + seed_k) % greens.size()], .05, Basis.IDENTITY, "solid", 20)
		# 厚雪被盖在松针锥上半部并盖住大半绿锥，只在下沿露一圈松针。
		var snow_h := h_cone * .76
		var snow_base_r := r_bot * .80
		b.cyl(base + Vector3(0, y0 + h_cone - snow_h * .5 + .002, 0), Vector3(snow_base_r * 2.0, snow_h, snow_base_r * 2.0), "f6faff" if k % 2 == 0 else "e8f1fd", .05, Basis.IDENTITY, "solid", 20)
		# 雪被下沿圆润雪舌包住绿色针叶边，像厚雪自然垂落。
		var drops := 10 if r_bot > .017 else 8
		for j in drops:
			var a := TAU * (float(j) + .35 * seed_k) / float(drops)
			var rr := snow_base_r * (.88 + .08 * sin(j * 2.7 + k))
			var yy := y0 + h_cone - snow_h + .002 + .0025 * sin(j * 3.1 + seed_k)
			b.ball(base + Vector3(cos(a) * rr, yy, sin(a) * rr), Vector3(r_bot * .52, h_cone * .34, r_bot * .50), "f8fcff", "solid", true)
	# 顶端一颗立体金星（十字双片朝向，远近都立体可见）与小暖金挂珠。
	var star_c := base + Vector3(0, foliage_top + .006, 0)
	_star3d(b, star_c, Basis.IDENTITY, .0125, GOLD_BRIGHT)
	_star3d(b, star_c, Basis(Vector3.UP, PI * .5), .011, GOLD)
	for j in 5:
		var a := TAU * j / 5.0 + seed_k * .7
		var yy := .030 + (j % 3) * tier_span * .9
		var rr := base_r * (.72 - (j % 3) * .14)
		b.ball(base + Vector3(cos(a) * rr, yy, sin(a) * rr), Vector3.ONE * .0042, "ffe394", "glow", true)


# ---------------------------------------------------------------------------
# 两团软雪，大脑袋轻轻偏向举起的手。五官都跟着球面走。
# ---------------------------------------------------------------------------

func _build_snowman() -> void:
	var root := at(_globe_body, "Snowman", SNOWMAN_BASE)
	var b = Shop.Builder.new(cache)
	var wool := "fff2ce"
	var red := "d93646"
	var ink := "533136"
	var rose := "ff9995"
	b.ball(Vector3(0, .054, 0), Vector3(.147, .131, .134), "f2f8ff")
	for y: float in [.045, .069]:
		b.ball(Vector3(0, y, .066), Vector3(.012, .012, .007), "783337")
		b.ball(Vector3(-.0017, y+.002, .069), Vector3(.004, .003, .002), GOLD_PALE, "solid", true)

	# 小红手套拢在脑袋两边，和下面五只的姿势呼应。
	for s: float in [-1., 1.]:
		var p := Vector3(.076*s, .087-.012*s, .020)
		var dir := Basis(Vector3.BACK, -.81*s)
		b.ball(p, Vector3(.043, .068, .043), "f7fbff", "solid", false, dir)
		p += dir * Vector3.UP * .028
		b.ball(p, Vector3(.041, .048, .038), red, "solid", false, dir)
		b.ball(p+Vector3(-s*.014,.002,.010), Vector3(.020,.023,.018), "f7565a")
		b.torus(p-dir*Vector3.UP*.015,.047,.008,wool,dir)
		_star3d(b, p+Vector3(0,.003,.019), dir, .0084, GOLD_BRIGHT)

	b.finish(root,mats,[])
	scarf = at(root, "Scarf")
	scarf_index = -1
	scarf_color(0)

	var face := at(root, "Smile", Vector3(0,.157,.005))
	face.rotation = Vector3(-.111,.081,.117)
	b = Shop.Builder.new(cache)
	b.ball(Vector3.ZERO,Vector3(.170,.146,.148),"fffdf6")
	for s: float in [-1.,1.]:
		# 弯起的眼睛和腮红，眼尾落在脸颊的上沿。
		var side := Basis(Vector3.UP, s*.49)
		var blush := Vector3(s*.044,-.014,.061)
		b.ball(blush,Vector3(.030,.016,.005),rose,"solid",false,side)
		for j in 2:
			b.ball(blush+side*Vector3(.005*j-.004,0,.0023),Vector3(.0028,.006,.0027),"ffd6bd","solid",true,Basis(Vector3.BACK,-.31))
		var prev := Vector3.ZERO
		for j in 11:
			var u := (j-5)*.2
			var x := s*.028+u*.0082
			var y := .0042-.007*u*u
			var p := Vector3(x,y,.074*sqrt(1.-pow(x/.085,2.)-pow(y/.073,2.)))
			if j: b.rod(prev,p,.0049,ink)
			b.ball(p,Vector3.ONE*.005,ink,"solid",true)
			prev=p
	# 笑起来的小嘴和上翘的圆头萝卜。
	for j in 17:
		var u := (j-8)*.125
		var y := -.026+.0068*u*u
		var x := .013*u
		var p := Vector3(x,y,.074*sqrt(1.-pow(x/.085,2.)-pow(y/.073,2.)))
		b.ball(p,Vector3.ONE*.0037,ink,"solid",true)
	var nose := Vector3(.010,.002,.024)
	var turn := Basis(Quaternion(Vector3.UP,nose.normalized()))
	var base := Vector3(0,-.009,.072)
	b.cyl(base+nose*.5,Vector3(.021,nose.length(),.021),"f58135",.38,turn,"solid",28)
	b.ball(base+nose,Vector3.ONE*.0081,"ff9840")
	b.ball(base+Vector3(-.003,.007,.004),Vector3(.008,.004,.006),"ffb259")
	# 羊毛帽往一边垂，顶上是松软的白绒球。
	var brim := Basis(Vector3.BACK,-.16)
	var top := Vector3(.002,.042,0)
	b.ball(top+Vector3(.006,.009,0),Vector3(.150,.101,.136),red)
	b.ball(top+Vector3(.033,.035,-.004),Vector3(.092,.054,.079),red)
	for j in 32:
		var a := TAU*j/32.
		var point := top+brim*Vector3(cos(a)*.073,0,sin(a)*.063)
		b.ball(point,Vector3(.026,.026,.022),wool if j%2 else "fff8df","solid",false,brim*Basis(Vector3.UP,-a))
	var pom := top+Vector3(.070,.048,.005)
	b.ball(pom,Vector3.ONE*.052,"fff9ee")
	for j in 12:
		var a := TAU*j/12.
		b.ball(pom+Vector3(cos(a),sin(a),0)*.019,Vector3.ONE*.018,"ffefd9","solid",true)
	_star3d(b,top+Vector3(-.026,.027,.061),Basis(Vector3.BACK,-.36),.012,GOLD_BRIGHT)
	b.finish(face,mats,[])


# 只换围巾。手套和帽子也用红色，共用顶点色时不能把它们一起染掉。
var scarf_index := -1
var scarf: Node3D
func scarf_color(index: int) -> void:
	var choice := index if index in range(4) else 0
	if not is_instance_valid(scarf) or scarf_index == choice: return
	for node in scarf.get_children():
		scarf.remove_child(node)
		node.free()
	scarf_index = choice
	var b = Shop.Builder.new(cache)
	var wool := "fff2ce"
	var yarn: String = preload("res://snow_street/snow_friend.gd").SCARF_COLS[choice]
	var deep: String = ["ac2638","105247","305997","763575"][choice]
	# 围巾绕两圈，一截围巾从右边落下来，另一头藏在下巴后。
	var fold := Basis(Vector3.BACK, .064)
	b.torus(Vector3(0,.093,.003),.145,.025,deep,fold)
	b.torus(Vector3(0,.102,.005),.148,.024,yarn,fold)
	b.torus(Vector3(0,.096,.004),.149,.005,wool,fold)
	var tail := Basis(Vector3.BACK,.27)*Basis(Vector3.RIGHT,-.14)
	for j in 14:
		b.ball(Vector3(.037,.093,.051)+tail*Vector3.DOWN*(.004*j),Vector3(.035,.010,.019),wool if j in [8,9,11] else yarn,"solid",false,tail)
	for i in 5:
		b.ball(Vector3(.051+(i-2)*.006,.035,.060),Vector3(.005,.014,.006),wool,"solid",true,tail)
	b.finish(scarf,mats,[])

func _build_friends() -> void:
	# 与生活场景同一个实例化入口、身高比和初始毛衣。这里只给合影姿势，不碰玩家队伍。
	var group := at(_globe_body, "Friends")
	var clothes := Wardrobe.new()
	var poses := friend_ground_positions()
	for i in 5:
		var actor := Cast.make(i)
		group.add_child(actor)
		actor.position = poses[i]
		actor.rotation.y = [-.062, .22, -.22, -.16, .17][i]
		actor.scale = Vector3.ONE * (MINI_HEIGHT/211.) * Cast.RATIO[i]
		for slot in range(1,6):
			clothes.change(actor,slot,22)
		var pose := {}
		var lean:float = [.150,-.185,.207,.176,-.155][i]
		var roll := Basis(Vector3.BACK,lean)
		pose["head"] = Transform3D(Basis(Vector3.RIGHT,-.113)*roll,Vector3(-lean*20.,0.,0.))
		# 后排从两边搂住前排，前排往中间靠。
		for s: float in [-1.,1.]:
			var inner:bool = (s>0.) == (actor.position.x<0.)
			var open := i<3 and (inner or i==0)
			var offset := Vector3(-s*5.,17.,32.) if open else Vector3(-s*10.,9.,22.)
			pose["left_hand" if s<0. else "right_hand"] = Transform3D(Basis(Vector3.BACK,s*.33),offset)
		actor.animate(pose,["beam","beam","smile","wink","beam"][i],.23*i,false)


# ---------------------------------------------------------------------------
# 雪橇与驯鹿（与首版一致，保留有拖尾的环绕飞行）
# ---------------------------------------------------------------------------

func _build_sleigh(root: Node3D) -> void:
	var b = Shop.Builder.new(cache)
	b.box(Vector3(0, .005, -.016), Vector3(.026, .008, .044), "a91d2c")
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s * .0125, .014, -.016), Vector3(.004, .020, .046), "d62e3d", Basis(Vector3.BACK, s * -.10))
		b.rod(Vector3(s * .0145, .024, -.038), Vector3(s * .0145, .022, .006), .003, GOLD)
		b.rod(Vector3(s * .011, -.007, -.040), Vector3(s * .011, -.007, .012), .0032, GOLD)
		b.rod(Vector3(s * .011, -.007, .012), Vector3(s * .011, .006, .021), .0032, GOLD_BRIGHT)
		b.rod(Vector3(s * .011, -.004, -.036), Vector3(s * .011, -.004, .004), .0024, GOLD_DARK)
		b.rod(Vector3(s * .011, -.007, -.030), Vector3(s * .010, .004, -.030), .0026, GOLD)
		b.rod(Vector3(s * .011, -.007, -.004), Vector3(s * .010, .004, -.004), .0026, GOLD)
	b.box(Vector3(0, .019, -.038), Vector3(.027, .024, .005), "c42635", Basis(Vector3.RIGHT, -.24))
	b.rod(Vector3(-.014, .031, -.041), Vector3(.014, .031, -.041), .0035, GOLD_BRIGHT)
	b.rod(Vector3(-.013, .012, .007), Vector3(-.010, .026, .014), .0035, GOLD)
	b.rod(Vector3(.013, .012, .007), Vector3(.010, .026, .014), .0035, GOLD)
	b.rod(Vector3(-.010, .026, .014), Vector3(.010, .026, .014), .003, GOLD_BRIGHT)
	b.ball(Vector3(0, .021, -.004), Vector3(.023, .009, .010), "fff3da", "solid", true)
	b.box(Vector3(-.006, .033, -.031), Vector3(.012, .012, .012), TURQUOISE, Basis(Vector3.BACK, .15))
	b.box(Vector3(-.006, .033, -.031), Vector3(.003, .0125, .0125), GOLD, Basis(Vector3.BACK, .15))
	b.box(Vector3(.007, .034, -.030), Vector3(.011, .011, .011), "f0a83a", Basis(Vector3.BACK, -.18))
	b.ball(Vector3(0, .030, -.020), Vector3(.021, .024, .020), "d92d3b")
	b.box(Vector3(0, .028, -.020), Vector3(.0215, .004, .0205), "35212b")
	b.box(Vector3(0, .028, -.0094), Vector3(.0055, .0055, .002), GOLD_BRIGHT)
	b.ball(Vector3(0, .046, -.019), Vector3(.0145, .0145, .0135), "ffc39b")
	b.ball(Vector3(0, .0415, -.0135), Vector3(.0155, .012, .010), "fff6e8", "solid", true)
	for s: float in [-1.0, 1.0]:
		b.ball(Vector3(s * .0034, .0475, -.0126), Vector3.ONE * .0024, "2b1d26", "solid", true)
		b.rod(Vector3(s * .009, .034, -.018), Vector3(s * .008, .029, -.004), .0055, "d92d3b")
	b.torus(Vector3(0, .052, -.019), .017, .0045, "fff6e8", Basis(Vector3.RIGHT, -.22))
	b.cyl(Vector3(0, .060, -.0215), Vector3(.0145, .018, .0145), "d92d3b", .12, Basis(Vector3.RIGHT, -.28), "solid", 16)
	b.ball(Vector3(0, .0685, -.0245), Vector3.ONE * .0058, "fff8ec", "solid", true)
	b.ball(Vector3(0, .018, .044), Vector3(.016, .016, .032), "b87445")
	b.ball(Vector3(0, .019, .055), Vector3(.015, .016, .015), "c27d4b")
	b.rod(Vector3(0, .021, .053), Vector3(0, .036, .063), .0105, "c27d4b")
	b.ball(Vector3(0, .039, .069), Vector3(.0125, .013, .018), "c98553")
	b.ball(Vector3(0, .035, .0785), Vector3(.009, .0085, .011), "dfa26e")
	b.ball(Vector3(0, .036, .0845), Vector3.ONE * .0048, "ef3b42", "glow", true)
	for s: float in [-1.0, 1.0]:
		b.ball(Vector3(s * .0065, .044, .066), Vector3(.005, .008, .004), "b87445", "solid", true, Basis(Vector3.BACK, -s * .45))
		b.ball(Vector3(s * .0042, .040, .0755), Vector3.ONE * .0022, "2b1d26", "solid", true)
		b.rod(Vector3(s * .0035, .0445, .066), Vector3(s * .011, .063, .062), .0024, "efd0a2")
		b.rod(Vector3(s * .007, .054, .064), Vector3(s * .0125, .059, .069), .0019, "efd0a2")
		b.rod(Vector3(s * .009, .058, .063), Vector3(s * .015, .065, .061), .0017, "efd0a2")
	b.rod(Vector3(-.0055, .014, .055), Vector3(-.006, .001, .065), .0038, "a8663b")
	b.rod(Vector3(.0055, .014, .055), Vector3(.006, .002, .048), .0038, "a8663b")
	b.rod(Vector3(-.0055, .014, .033), Vector3(-.006, .002, .024), .0038, "9c5c35")
	b.rod(Vector3(.0055, .014, .033), Vector3(.006, -.001, .039), .0038, "9c5c35")
	b.ball(Vector3(0, .021, .028), Vector3(.006, .006, .009), "f5ead6", "solid", true)
	b.torus(Vector3(0, .028, .056), .0125, .0028, "d62e3d", Basis(Vector3.RIGHT, -.65))
	b.ball(Vector3(0, .0205, .0615), Vector3.ONE * .0045, GOLD_BRIGHT)
	for s: float in [-1.0, 1.0]:
		b.rod(Vector3(s * .0085, .021, .054), Vector3(s * .0105, .015, .034), .0015, GOLD_BRIGHT)
		b.rod(Vector3(s * .0105, .015, .034), Vector3(s * .010, .021, -.002), .0015, GOLD)
	b.finish(root, mats, [])


# ---------------------------------------------------------------------------
# MultiMesh 雪与星尘（一次性建网格）
# ---------------------------------------------------------------------------

func _build_snow_mm() -> void:
	var sm := SphereMesh.new()
	sm.radius = .5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	_snow_mm = MultiMesh.new()
	_snow_mm.transform_format = MultiMesh.TRANSFORM_3D
	_snow_mm.use_colors = false
	_snow_mm.mesh = sm
	_snow_mm.instance_count = SNOW_COUNT
	_snow_mm.custom_aabb = AABB(Vector3(-.24, .06, -.24), Vector3(.48, .44, .48))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SnowFlakes"
	mmi.multimesh = _snow_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SNOW_SHADER
	mat.shader = sh
	mmi.material_override = mat
	_globe_body.add_child(mmi)


func _build_trail_mm() -> void:
	_trail_mm = MultiMesh.new()
	_trail_mm.transform_format = MultiMesh.TRANSFORM_3D
	_trail_mm.use_colors = false
	_trail_mm.mesh = _star_mesh()
	_trail_mm.instance_count = TRAIL_COUNT
	_trail_mm.custom_aabb = AABB(Vector3(-.24, .10, -.24), Vector3(.48, .40, .48))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GoldStarTrail"
	mmi.multimesh = _trail_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = TRAIL_SHADER
	mat.shader = sh
	mmi.material_override = mat
	_globe_body.add_child(mmi)


func _build_reveal_fx() -> void:
	_reveal_fx = at(_packaging, "RevealStars")
	for k in 12:
		var n := at(_reveal_fx, "Burst%d" % k)
		var b = Shop.Builder.new(cache)
		_star3d(b, Vector3.ZERO, Basis.IDENTITY, .016 if k % 3 == 0 else .011, GOLD_PALE if k % 2 == 0 else "d8fbf3", "glow")
		b.finish(n, mats, [])
		_reveal_stars.append(n)


# ---------------------------------------------------------------------------
# 接口：开盒演出与壁炉架纯球复玩
# ---------------------------------------------------------------------------

func show_gift(opened: float, seconds: float, still: bool = false) -> void:
	if _lid_hinge == null or globe == null or _packaging == null:
		return
	var o := clampf(opened, 0.0, 1.0)

	# 若上一帧调用过 display_only，这里完整恢复包装。
	_packaging.visible = true

	# 盒盖：先抬起脱离盒沿，铰链向后滑落并将整盖平放到盒底外后方（外顶面朝上，最终 rotation 精确归零水平）。
	var s_slide := smoothstep(.03, .90, o)
	var zc := lerpf(0.0, LID_FLAT_CENTER.z, s_slide)
	var yc := lerpf(HINGE_LID.y + LID_CHILD_POS.y, LID_FLAT_CENTER.y, smoothstep(.32, .92, o)) + .12 * sin(PI * smoothstep(0.0, .92, o))
	var rx := -.38 * sin(PI * smoothstep(0.0, .90, o))
	var r_lid := Basis(Vector3.RIGHT, rx)
	_lid_hinge.rotation = Vector3(rx, 0, 0)
	_lid_hinge.position = Vector3(0, yc, zc) - r_lid * LID_CHILD_POS

	bow.position = Vector3(0, BOW_LID_Y, 0)
	var b_env := sin(PI * smoothstep(0.0, .30, o))
	bow.rotation = Vector3(-.08 * b_env, 0, .06 * sin(o * 20.0) * b_env)

	# 四壁向外翻成花瓣状，露出台面与低位雪景球。
	var phi := 1.535 * smoothstep(.18, .62, o)
	_walls[0].rotation = Vector3(phi, 0, 0)
	_walls[1].rotation = Vector3(-phi, 0, 0)
	_walls[2].rotation = Vector3(0, 0, phi)
	_walls[3].rotation = Vector3(0, 0, -phi)

	# 雪景球低位落座：打开完成时木底座底面 Y 精确为 GLOBE_Y_OPEN（.115），升降托柱只有约 .053 高。
	globe.visible = o >= .28
	var g := lerpf(.14, 1.0, smoothstep(.34, .86, o)) if o >= .28 else .14
	var gy := lerpf(.058, GLOBE_Y_OPEN, smoothstep(.28, .88, o)) if o >= .28 else .058
	globe.position = Vector3(0, gy, 0)
	globe.rotation = Vector3.ZERO
	globe.scale = Vector3.ONE * g

	var cushion_bottom := gy - .020 * g
	var h_col := maxf(.006, cushion_bottom - .042)
	_lift.position = Vector3(0, .042, 0)
	_lift.scale = Vector3(1.0, h_col, 1.0)
	_lift.visible = o > .015

	_show_reveal(o)
	_show_interior(o, seconds, still)


func display_only(seconds: float, still: bool = false) -> void:
	if globe == null or _packaging == null:
		return
	_packaging.visible = false
	globe.visible = true
	globe.position = Vector3.ZERO
	globe.rotation = Vector3.ZERO
	globe.scale = Vector3.ONE
	_show_interior(1.0, seconds, still)


func _show_reveal(o: float) -> void:
	var on := o > .22 and o < .62
	_reveal_fx.visible = on
	for k in _reveal_stars.size():
		var n: Node3D = _reveal_stars[k]
		var p := clampf((o - .24 - .010 * k) / .32, 0.0, 1.0)
		if p <= 0.0 or p >= 1.0:
			n.scale = Vector3.ZERO
			continue
		var a := TAU * k / float(_reveal_stars.size()) + .35
		var rad := .24 + .12 * p
		n.position = Vector3(sin(a) * rad, .34 + .22 * p + .04 * sin(PI * p), cos(a) * rad)
		n.rotation = Vector3(0, a * .3, p * 3.2 + k)
		n.scale = Vector3.ONE * maxf(.001, sin(PI * p))


func _show_interior(opened: float, seconds: float, still: bool) -> void:
	if _sleigh == null or not globe.visible:
		return
	var t := maxf(seconds, 0.0)
	var resting := seconds < 0.0 or seconds >= 10.0
	# 壁炉架上静置的雪花和星轨始终是同一帧。摇动结束时只复位一次。
	if resting and _at_rest:
		return
	_at_rest = resting
	# 爪子轻轻带一下，底座回正以后只有雪花和雪橇在动。
	var tip := 0.0
	if not still and not resting and t < .91:
		var push := smoothstep(.0,.18,t) * (1. - smoothstep(.18,.39,t))
		var back := smoothstep(.32,.52,t) * (1. - smoothstep(.52,.91,t))
		tip = (push - .53 * back) * smoothstep(.45,.85,opened)
	_globe_body.rotation = Vector3(.004 * tip, .009 * tip, .010 * tip)
	_globe_body.position = Vector3(.0024 * tip, .0017 * absf(tip), 0.)

	var theta: float
	var y_orb: float
	var bank: float
	var photo_still := still and not resting
	var trail_t := t
	if photo_still:
		theta = THETA_PHOTO
		y_orb = .282
		bank = -.16
	elif resting:
		theta = THETA0
		y_orb = Y_PARK
		bank = 0.0
		trail_t = 0.0
	else:
		theta = _lap_theta(t)
		y_orb = _orbit_y(theta, t)
		bank = -.20 * _fly_env(t)

	var p := _point_at(theta, y_orb)
	var p_next := _point_at(theta + .012, y_orb)
	var fwd := (p_next - p).normalized()
	var rgt := Vector3.UP.cross(fwd).normalized()
	var up := fwd.cross(rgt).normalized()
	var sb := Basis(rgt * RIG_SCALE, up * RIG_SCALE, fwd * RIG_SCALE)
	sb = sb * Basis(Vector3(0, 0, 1), bank)
	_sleigh.transform = Transform3D(sb, p)

	_update_trail(photo_still, trail_t, still or resting)
	_update_snow(t, resting, still)


func _update_trail(photo_still: bool, t: float, frozen: bool) -> void:
	var span := lerpf(.14, .80, maxf(.12, _fly_env(t)))
	for j in TRAIL_COUNT:
		var u := float(j) / float(TRAIL_COUNT - 1)
		var pos: Vector3
		var sz: float
		if photo_still:
			var th_p := THETA_PHOTO - 1.38 * u
			pos = _point_at(th_p, .282 + .020 * sin(PI * u))
			sz = lerpf(.011, .003, u)
		else:
			var tp := t - u * span
			var th: float
			var yy: float
			if tp >= 0.0:
				th = _lap_theta(tp)
				yy = _orbit_y(th, tp)
			else:
				th = THETA0 + tp * 1.45
				yy = Y_PARK
			pos = _point_at(th, yy)
			sz = lerpf(.0105, .0030, u) * maxf(.18, _fly_env(t))

		pos += Vector3(sin(j * 12.9898) * .0045 * (.3 + u), cos(j * 7.233) * .0040 * (.3 + u), sin(j * 5.137) * .0045 * (.3 + u))
		if not frozen:
			sz *= .80 + .20 * sin(t * 9.0 - j * 1.7)
		var rot := Basis(Vector3(.6, .8, .2).normalized(), j * .5 + (0.0 if frozen else t * 2.4))
		_trail_mm.set_instance_transform(j, Transform3D(rot.scaled(Vector3.ONE * maxf(.0001, sz)), pos))


func _update_snow(t: float, resting: bool, still: bool) -> void:
	for i in SNOW_COUNT:
		var rpos := _f_rest[i]
		var sz := _f_size[i]
		var f := 0.0
		if resting:
			f = 0.0
		elif still:
			f = _f_still_f[i]
		else:
			var delay := _f_delay[i]
			f = clampf((t - delay) / maxf(.5, _f_land[i] - delay), 0.0, 1.0)

		var pos := Vector3(rpos.x, GROUND_Y + sz * .34, rpos.z)
		if f > 0.0 and f < 1.0:
			# 摇动的一瞬间向上卷，之后花更长时间落到松树和围巾旁。
			var peak := .13 + .08 * sin(_f_phase[i])
			var s2 := smoothstep(0., peak, f) * (1. - smoothstep(peak, 1., f))
			# 每片雪只在自己的小涡旋圈内起落（半径 <=.0095），严格落在播种时预留的避障净空内。
			var ang := _f_phase[i] + TAU * (1.0 if i % 3 != 0 else -1.0) * f
			var lr := _f_local_r[i] * s2
			pos.x = rpos.x + cos(ang) * lr
			pos.z = rpos.z + sin(ang) * lr
			pos.y += _f_peak[i] * s2
		_snow_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sz), pos))


func _seed_flakes() -> void:
	# 在雪地半径 .144 内拒绝采样，避开雪人、五只与树根外至少 .020 净空，保证小涡旋也不碰摆件。
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	var guard := 0
	while _f_rest.size() < SNOW_COUNT and guard < 40000:
		guard += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * .144
		var x := cos(a) * r
		var z := sin(a) * r
		var ok := true
		for ob: Vector3 in _obstacles_xz:
			var dx := x - ob.x
			var dz := z - ob.y
			if dx * dx + dz * dz < (ob.z + .020) * (ob.z + .020):
				ok = false
				break
		if not ok:
			continue
		_f_rest.append(Vector3(x, 0, z))
		_f_peak.append(.059 + .244 * pow(rng.randf(), .76))
		var delay := rng.randf() * .45
		_f_delay.append(delay)
		_f_land.append(maxf(delay + 2.8, 4.8 + 4.9 * pow(rng.randf(), 0.85)))
		_f_local_r.append(.004 + rng.randf() * .0055)
		_f_size.append(.0023 + rng.randf() * .0037)
		_f_phase.append(rng.randf() * TAU)
		_f_still_f.append(.18 + rng.randf() * .64)


static func _lap_theta(t_raw: float) -> float:
	var t := maxf(t_raw, 0.0)
	var u1 := clampf(t / 3.0, 0.0, 1.0)
	var lap1 := u1 * u1 * (3.0 - 2.0 * u1)
	var u2 := clampf((t - 6.0) / 3.6, 0.0, 1.0)
	var lap2 := u2 * u2 * (3.0 - 2.0 * u2)
	return THETA0 + TAU * (lap1 + lap2)


static func _fly_env(t: float) -> float:
	var f1 := smoothstep(0.0, .45, t) * (1.0 - smoothstep(2.65, 3.1, t))
	var f2 := smoothstep(6.0, 6.45, t) * (1.0 - smoothstep(9.25, 9.7, t))
	return clampf(f1 + f2, 0.0, 1.0)


static func _orbit_y(theta: float, t: float) -> float:
	var fly := _fly_env(t)
	var hover := smoothstep(2.8, 3.4, t) * (1.0 - smoothstep(5.7, 6.3, t))
	# 绕到正面时从帽子上方越过，把雪人和小伙伴的脸留给玩家。
	var arch := smoothstep(.30, .93, cos(theta))
	return Y_PARK + .014 * fly + .010 * hover + .102 * arch * fly


static func _point_at(theta: float, y: float) -> Vector3:
	var radius := ORBIT_R - .048 * smoothstep(.312, .397, y)
	return Vector3(radius * sin(theta), y, radius * cos(theta))


# ---------------------------------------------------------------------------
# 造型工具（保留首版车削、缎带、雪花与星形网格工具）
# ---------------------------------------------------------------------------

static func _lathe(b, profile: Array, col: String, segs: int = 44) -> void:
	var m := profile.size()
	var norms2: Array[Vector2] = []
	for i in m:
		var p_prev: Vector2 = profile[maxi(0, i - 1)]
		var p_next: Vector2 = profile[mini(m - 1, i + 1)]
		var tg := p_next - p_prev
		var n2 := Vector2(tg.y, -tg.x)
		if n2.length_squared() < .000001:
			n2 = Vector2(0, -1)
		norms2.append(n2.normalized())
	var col_obj := Color(col)
	for i in m - 1:
		var a: Vector2 = profile[i]
		var c: Vector2 = profile[i + 1]
		var na := norms2[i]
		var nc := norms2[i + 1]
		for j in segs:
			var a0 := TAU * j / segs
			var a1 := TAU * (j + 1) / segs
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var p00 := Vector3(d0.x * a.x, a.y, d0.z * a.x)
			var p10 := Vector3(d1.x * a.x, a.y, d1.z * a.x)
			var p11 := Vector3(d1.x * c.x, c.y, d1.z * c.x)
			var p01 := Vector3(d0.x * c.x, c.y, d0.z * c.x)
			var n00 := (d0 * na.x + Vector3.UP * na.y).normalized()
			var n10 := (d1 * na.x + Vector3.UP * na.y).normalized()
			var n11 := (d1 * nc.x + Vector3.UP * nc.y).normalized()
			var n01 := (d0 * nc.x + Vector3.UP * nc.y).normalized()
			b.tri_auto(p00, p10, p11, n00, n10, n11, col_obj)
			if a.x > .0001:
				b.tri_auto(p00, p11, p01, n00, n11, n01, col_obj)


static func _ribbon_loop(b, side: float) -> void:
	var cy := .030
	var by := .039
	var w := .050
	var t := .009
	var bev := .0025
	var c := Vector3(side * .074, cy, -.004)
	var va := Vector3(-side * .074, -cy, .004)
	var vb := Vector3(-side * .016, by, .030)
	var n_plane := va.cross(vb).normalized()
	var hw := w * .5
	var ht := t * .5
	var cs: Array[Vector2] = [
		Vector2(hw - bev, ht), Vector2(hw, ht - bev),
		Vector2(hw, -ht + bev), Vector2(hw - bev, -ht),
		Vector2(-hw + bev, -ht), Vector2(-hw, -ht + bev),
		Vector2(-hw, ht - bev), Vector2(-hw + bev, ht),
	]
	const FACE_N2: Array[Vector2] = [
		Vector2(.70710678, .70710678), Vector2(1, 0), Vector2(.70710678, -.70710678), Vector2(0, -1),
		Vector2(-.70710678, -.70710678), Vector2(-1, 0), Vector2(-.70710678, .70710678), Vector2(0, 1),
	]
	const N := 36
	var rings: Array = []
	var u_dirs: Array[Vector3] = []
	for i in N:
		var a := TAU * i / float(N)
		var p := c + va * cos(a) + vb * sin(a)
		var pa := c + va * cos(a - TAU / N) + vb * sin(a - TAU / N)
		var pb := c + va * cos(a + TAU / N) + vb * sin(a + TAU / N)
		var tg := (pb - pa).normalized()
		var u := tg.cross(n_plane).normalized()
		var v := u.cross(tg).normalized()
		u_dirs.append(u)
		var row: Array[Vector3] = []
		for uv: Vector2 in cs:
			row.append(p + u * uv.x + v * uv.y)
		rings.append(row)
	for i in N:
		var r0: Array = rings[i]
		var r1: Array = rings[(i + 1) % N]
		for k in 8:
			var k1 := (k + 1) % 8
			var n_out := (u_dirs[i] * FACE_N2[k].x + n_plane * FACE_N2[k].y).normalized()
			var col := GOLD_BRIGHT if k % 2 == 0 else GOLD
			b.quad(r0[k], r1[k], r1[k1], r0[k1], n_out, col)


static func _ribbon_tail(b, side: float) -> void:
	var path := [
		Vector3(side * .016, -.018, .018),
		Vector3(side * .036, -.025, .052),
		Vector3(side * .062, -.028, .090),
		Vector3(side * .086, -.029, .126),
		Vector3(side * .104, -.029, .152),
	]
	var half_w := .020
	var thick := .0045
	var u_dir := Vector3(side * .90, 0, -.42).normalized()
	var v_dir := Vector3(0, 1, 0)
	for i in path.size() - 1:
		var p0: Vector3 = path[i]
		var p1: Vector3 = path[i + 1]
		b.quad(p0 - u_dir * half_w + v_dir * thick * .5, p0 + u_dir * half_w + v_dir * thick * .5,
			p1 + u_dir * half_w + v_dir * thick * .5, p1 - u_dir * half_w + v_dir * thick * .5, v_dir, GOLD)
		b.quad(p0 - u_dir * half_w - v_dir * thick * .5, p0 + u_dir * half_w - v_dir * thick * .5,
			p1 + u_dir * half_w - v_dir * thick * .5, p1 - u_dir * half_w - v_dir * thick * .5, -v_dir, GOLD_DARK)
		for s: float in [-1.0, 1.0]:
			b.quad(p0 + u_dir * s * half_w - v_dir * thick * .5, p1 + u_dir * s * half_w - v_dir * thick * .5,
				p1 + u_dir * s * half_w + v_dir * thick * .5, p0 + u_dir * s * half_w + v_dir * thick * .5,
				u_dir * s, GOLD_BRIGHT)
	var d_end: Vector3 = (path[-1] - path[-2]).normalized()
	var tip: Vector3 = path[-1]
	var a0 := tip - d_end * .020 - u_dir * half_w
	var a1 := tip - u_dir * half_w
	var a2 := tip - d_end * .016
	var a3 := tip - d_end * .020
	var b0 := tip - d_end * .020 + u_dir * half_w
	var b1 := tip + u_dir * half_w
	b.quad(a0, a1, a2, a3, v_dir, GOLD)
	b.quad(a3, a2, b1, b0, v_dir, GOLD)


static func _star3d(b, center: Vector3, basis: Basis, r: float, col: String, kind: String = "solid") -> void:
	var pts := PackedVector3Array()
	for i in 10:
		var a := i * PI / 5.0
		var rr := r * (1.0 if i % 2 == 0 else .46)
		pts.append(center + basis * Vector3(sin(a), cos(a), 0.0) * rr)
	var front := center + basis * Vector3(0, 0, r * .30)
	var back := center + basis * Vector3(0, 0, -r * .22)
	var c := Color(col)
	for i in 10:
		var p0 := pts[i]
		var p1 := pts[(i + 1) % 10]
		var na := (basis.z + (p0 - center).normalized() * .42).normalized()
		var nb := (basis.z + (p1 - center).normalized() * .42).normalized()
		b.tri_auto(p0, p1, front, na, nb, basis.z, c, kind)
		b.tri_auto(p1, p0, back, -basis.z, -basis.z, -basis.z, c, kind)


static func _flat_bar(b, p0: Vector3, p1: Vector3, width: float, normal: Vector3, col: String) -> void:
	var d := p1 - p0
	if d.length_squared() < .0000001:
		return
	var side := normal.cross(d).normalized() * (width * .5)
	b.quad(p0 - side, p0 + side, p1 + side, p1 - side, normal, col)


static func _snowflake_flat(b, center: Vector3, basis: Basis, r: float, col: String) -> void:
	for k in 3:
		var a := k * PI / 3.0
		var dir := basis * Vector3(cos(a), sin(a), 0.0)
		_flat_bar(b, center - dir * r, center + dir * r, r * .13, basis.z, col)
	for k in 6:
		var a := k * PI / 3.0
		var dir := basis * Vector3(cos(a), sin(a), 0.0)
		var tip := center + dir * (r * .68)
		for s: float in [-1.0, 1.0]:
			var ba := a + PI + s * .68
			var bdir := basis * Vector3(cos(ba), sin(ba), 0.0)
			_flat_bar(b, tip, tip + bdir * (r * .30), r * .10, basis.z, col)


static func _star_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := PackedVector3Array()
	for i in 10:
		var a := i * PI / 5.0
		var r := .5 if i % 2 == 0 else .23
		ring.append(Vector3(sin(a), cos(a), 0.0) * r)
	var col := Color("ffd166")
	for i in 10:
		var p0 := ring[i]
		var p1 := ring[(i + 1) % 10]
		var p0f := Vector3(p0.x, p0.y, .12)
		var p1f := Vector3(p1.x, p1.y, .12)
		var p0b := Vector3(p0.x, p0.y, -.12)
		var p1b := Vector3(p1.x, p1.y, -.12)
		_star_tri(st, p0f, p1f, Vector3(0, 0, .12), Vector3.BACK, col)
		_star_tri(st, p1b, p0b, Vector3(0, 0, -.12), Vector3.FORWARD, col)
		var n_out := (p0 + p1) * .5
		n_out.z = 0
		n_out = n_out.normalized()
		_star_tri(st, p0b, p1b, p1f, n_out, col)
		_star_tri(st, p0b, p1f, p0f, n_out, col)
	return st.commit()


static func _star_tri(st: SurfaceTool, a: Vector3, b_pt: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var nn := n.normalized()
	st.set_color(col)
	if (b_pt - a).cross(c - a).dot(nn) > 0.0:
		st.set_normal(nn)
		st.add_vertex(a)
		st.set_normal(nn)
		st.add_vertex(b_pt)
		st.set_normal(nn)
		st.add_vertex(c)
	else:
		st.set_normal(nn)
		st.add_vertex(a)
		st.set_normal(nn)
		st.add_vertex(c)
		st.set_normal(nn)
		st.add_vertex(b_pt)
