extends Node3D
## 翡翠绿金丝带礼盒与水晶雪景球（圣诞老人的第二份礼物）。
## 球里的雪人戴着平安夜留下的围巾，表情和帽子也和那晚一样。
## 五只穿自己的毛衫依偎在一起，雪橇从松树后面飞过来。
## 坐标：节点原点在盒底中心，+Z 为正面；闭合外廓约宽深 .55、含蝴蝶结高约 .61。
## globe 根的原点在雪景球木雕底座底面中心；玻璃球心位于 globe 局部 (0, .285, 0)，球径 .46。
## bow 为盒盖顶结中心的锚点；开盒后盒盖向后滑落平放在盒底外后方地面，不再立起挡背景。
## show_gift 与 display_only 均只由参数决定姿态，不读取上一帧、不使用 TIME，也不新建网格。

const Cast = preload("res://nobi_study/friend_models.gd")
const Wardrobe = preload("res://nobi_study/wardrobe.gd")
const Shop = preload("res://snow_street/fitting_room.gd")
const SnowFriend = preload("res://snow_street/snow_friend.gd")
const Library = preload("res://snow_street/winter_library.gd")
const Assets = preload("res://snow_street/library/hearth_globe.res")

# 盒盖开合的初始枢轴与落地位置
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


const GLASS_SHADER := preload("res://snow_street/globe.gdshader")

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
	_snowman = null
	scarf_index = -1
	for c in get_children():
		remove_child(c)
		c.free()
	_walls.clear()
	_reveal_stars.clear()
	_obstacles_xz.clear()
	_at_rest = false
	_globe_body = null
	_sleigh = null
	_snow_mm = null
	_trail_mm = null
	_f_rest.clear()
	_f_peak.clear()
	_f_delay.clear()
	_f_land.clear()
	_f_local_r.clear()
	_f_size.clear()
	_f_phase.clear()
	_f_still_f.clear()

	# 在当前演员使用的灯光下装配 Blender 原件。包装和可摇动的内容分开使用。
	mats = custom.duplicate() if not custom.is_empty() else Shop._make_mats(.95)
	_packaging = Library.make(Assets, "翡翠礼盒", mats)
	add_child(_packaging)
	_lid_hinge = _packaging.get_node("LidHinge")
	_lid = _lid_hinge.get_node("Lid")
	bow = _lid.get_node("GoldBowAnchor")
	_lift = _packaging.get_node("VelvetLift")
	for side in ["front", "back", "left", "right"]:
		_walls.append(_packaging.get_node("Wall_" + side))
	_reveal_fx = _packaging.get_node("RevealStars")
	for i in 12:
		_reveal_stars.append(_reveal_fx.get_node("Burst%d" % i))

	globe = at(self, "SnowGlobe")
	# 屋顶镜头只见包装，不为闭合的盒子再生成五只角色和表情画布。
	if wrapped_only:
		show_gift(0.0, -1.0, true)
		return
	var crystal := ShaderMaterial.new()
	crystal.shader = GLASS_SHADER
	crystal.render_priority = 6
	mats["crystal"] = crystal
	mats["sky"] = _shader_material(LINER_SHADER, 4)
	_globe_body = Library.make(Assets, "松林雪景球", mats)
	globe.add_child(_globe_body)
	_register_obstacles()
	_build_snowman()
	_build_friends()
	_sleigh = Library.make(Assets, "飞行雪橇", mats)
	_globe_body.add_child(_sleigh)
	_sleigh.scale = Vector3.ONE * RIG_SCALE
	_snow_mm = _particles("扬雪", SNOW_SHADER, SNOW_COUNT, AABB(Vector3(-.24, .06, -.24), Vector3(.48, .44, .48)))
	_trail_mm = _particles("星星尾迹", TRAIL_SHADER, TRAIL_COUNT, AABB(Vector3(-.24, .10, -.24), Vector3(.48, .40, .48)))
	_seed_flakes()
	show_gift(0.0, -1.0, true)


static func _shader_material(code: String, priority := 0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = code
	material.shader = shader
	material.render_priority = priority
	return material


func _particles(model: String, code: String, count: int, bounds: AABB) -> MultiMesh:
	# 共享一粒雪或一颗星的外形，每只雪景球单独保留自己的动画位置。
	var piece := Library.make(Assets, model) as MeshInstance3D
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = piece.mesh
	batch.instance_count = count
	batch.custom_aabb = bounds
	var group := MultiMeshInstance3D.new()
	group.name = piece.name
	group.cast_shadow = piece.cast_shadow
	group.material_override = _shader_material(code)
	group.multimesh = batch
	_globe_body.add_child(group)
	piece.free()
	return batch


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
	# 原件中六棵树的平面占位，仅用于给飘落的雪粒避障。
	_obstacles_xz.append_array([
		Vector3(-.086, -.082, .026), Vector3(-.126, -.038, .029), Vector3(-.044, -.108, .019),
		Vector3(.086, -.084, .027), Vector3(.126, -.034, .030), Vector3(.042, -.110, .019),
	])


# ---------------------------------------------------------------------------
# 缩小前院作品，脚底对齐松林的积雪，给前排伙伴和上方的雪橇留出空间。
# ---------------------------------------------------------------------------

var scarf_index := -1
var _snowman: SnowFriend

func _build_snowman() -> void:
	_snowman = SnowFriend.new()
	_snowman.name = "Snowman"
	_snowman.position = SNOWMAN_BASE
	_snowman.scale = Vector3.ONE * .106
	_globe_body.add_child(_snowman)
	remember_snowman([0, 0, 0])

# 只切换玻璃球内独立实例的部件。衣饰和树枝都沿用前院的 Blender 库。
func remember_snowman(look: Array) -> void:
	if not is_instance_valid(_snowman): return
	scarf_index = look[0]
	_snowman.dress(scarf_index, look[1], look[2])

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
