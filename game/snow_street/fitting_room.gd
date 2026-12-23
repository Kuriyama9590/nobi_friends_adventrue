extends RefCounted
## 圣诞小屋街面「口袋裁缝铺」、卧室贴墙试衣角与近景试衣演出背景。
## 纯环境建模：不创建相机、灯光、环境、碰撞或交互；所有材质不依赖实时灯光。
## 合批：每个容器按 实体 / 发光 / 镜面 / 暖晕 最多 4 个 MeshInstance3D，加必要的 Label3D 门牌。

const SIGN_TEXT := "口袋裁缝铺"
const Display=preload("res://snow_street/tailor_display.gd")
const STREET_NODE_NAME := "TailorStreetShop"
const INTERIOR_NODE_NAME := "TailorShopInterior"
const BEDROOM_NODE_NAME := "BedroomFittingCorner"
const BACKDROP_NODE_NAME := "FittingBackdrop"

static var _mesh_cache: Dictionary = {}
static var _font_cache: Font = null

const SHADER_SOLID := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
uniform vec4 lamps[4];
uniform float warm_strength = 1.0;
varying vec3 lpos;
varying vec3 lnrm;
void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
}
void fragment() {
	vec3 n = normalize(lnrm);
	vec3 key_dir = normalize(vec3(-0.42, 0.83, 0.35));
	float key = max(0.0, dot(n, key_dir));
	float up = 0.5 + 0.5 * n.y;
	vec3 c = COLOR.rgb;
	float shade = 0.67 + 0.28 * key + 0.05 * up;
	c *= shade;
	vec3 warm = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		float rad = lamps[i].w;
		if (rad > 0.01) {
			vec3 d = lpos - lamps[i].xyz;
			float r2 = rad * rad;
			float fall = exp(-dot(d, d) / max(r2 * 0.55, 0.01));
			float wrap = clamp((dot(n, -d / max(length(d), 0.001)) + 0.55) / 1.55, 0.0, 1.0);
			warm += vec3(0.33, 0.19, 0.07) * fall * (0.35 + 0.65 * wrap);
		}
	}
	c += warm * (0.35 + 0.85 * c) * warm_strength;
	ALBEDO = pow(clamp(c, vec3(0.0), vec3(1.2)), vec3(2.2));
}
"""

const SHADER_GLOW := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float energy = 1.38;
void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * energy;
	ALBEDO = min(c, vec3(2.4));
}
"""

const SHADER_MIRROR := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform bool live = false;
uniform sampler2D reflection : filter_linear, repeat_disable;
void fragment() {
	vec2 uv = UV;
	float h = clamp(uv.y, 0.0, 1.0);
	vec3 top_c = vec3(0.69, 0.79, 0.88);
	vec3 mid_c = vec3(0.82, 0.88, 0.92);
	vec3 bot_c = vec3(0.91, 0.86, 0.78);
	vec3 c = mix(bot_c, mid_c, smoothstep(0.0, 0.45, h));
	c = mix(c, top_c, smoothstep(0.45, 1.0, h));
	float t = (uv.x * 1.25 + h * 0.42) - 0.80;
	float band = exp(-t * t * 24.0);
	c = mix(c, vec3(1.0, 0.95, 0.84), band * 0.40);
	float d1 = abs(uv.x * 0.85 - h * 0.55 - 0.30);
	float d2 = abs(uv.x * 0.85 - h * 0.55 - 0.40);
	float sheen1 = 1.0 - smoothstep(0.0, 0.042, d1);
	float sheen2 = 1.0 - smoothstep(0.0, 0.020, d2);
	c += vec3(0.15, 0.15, 0.14) * (sheen1 * 0.7 + sheen2 * 0.5);
	if (live) {
		vec4 r = texture(reflection, vec2(1.0-uv.x, 1.0-uv.y));
		vec3 reflected = pow(max(r.rgb, vec3(0.0)), vec3(1.0/2.2));
		c = mix(c, reflected * vec3(0.98, 1.0, 1.02), r.a * (0.95 - 0.08*sheen1 - 0.06*sheen2));
	}
	float edge = min(min(uv.x, 1.0 - uv.x) * 2.2, min(h, 1.0 - h) * 3.0);
	c *= mix(0.86, 1.0, clamp(edge, 0.0, 1.0));
	ALBEDO = pow(clamp(c, vec3(0.0), vec3(1.0)), vec3(2.2));
}
"""

const SHADER_HALO := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float fade = max(0.0, 1.0 - r);
	fade = fade * fade;
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * 0.62;
	ALPHA = fade * COLOR.a;
}
"""


const SHADER_GLASS := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;
void fragment() {
	vec2 uv = UV;
	float edge_d = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float edge = 1.0 - smoothstep(0.0, 0.12, edge_d);
	float d1 = abs(uv.x * 0.8 - uv.y * 0.6 - 0.30);
	float d2 = abs(uv.x * 0.8 - uv.y * 0.6 - 0.38);
	float s1 = 1.0 - smoothstep(0.0, 0.032, d1);
	float s2 = 1.0 - smoothstep(0.0, 0.016, d2);
	float sheen = s1 * 0.55 + s2 * 0.32;
	vec3 c = mix(vec3(0.72, 0.86, 0.92), vec3(1.0, 0.98, 0.92), clamp(sheen, 0.0, 1.0));
	ALBEDO = pow(c, vec3(2.2));
	ALPHA = clamp(0.11 + edge * 0.15 + sheen * 0.18, 0.08, 0.42);
}
"""


static func install(street: Node3D = null, bedroom: Node3D = null) -> Dictionary:
	## 在 street 下创建独立裁缝店外景（局部朝 +Z、根节点零位姿，主程序自行摆到世界 (-64.1,0,42.92)、yaw +PI/2），
	## 在 bedroom 下创建卧室贴墙试衣角。兼容空参数或 null；返回 {"street":..., "bedroom":...}，重复调用替换旧实例。
	var out := {"street": null, "bedroom": null}
	if street != null and is_instance_valid(street):
		var s_root := _fresh_child(street, STREET_NODE_NAME)
		_build_street_shop(s_root)
		out["street"] = s_root
	if bedroom != null and is_instance_valid(bedroom):
		var b_root := _fresh_child(bedroom, BEDROOM_NODE_NAME)
		_build_bedroom(b_root)
		out["bedroom"] = b_root
	return out


static func shop_interior(parent: Node3D) -> Node3D:
	## 生成可走动的裁缝店室内环境（局部 x[0,6.60] z[0,4.68]，地板上表面 y=0.06），返回容器 Node3D。
	## 父节点保持零位移旋转；对同一 parent 重复调用会替换旧实例。
	var node := _fresh_child(parent, INTERIOR_NODE_NAME)
	if node != null:
		_build_shop_interior(node)
	return node


static func backdrop(root: Node3D, shop: bool) -> Node3D:
	## 在 root 的局部原点生成近景试衣背景（shop=true 店内试衣台，false 家中试衣间）。
	## 人物位于局部 (0,0,0) 朝 +Z，高约 1.9；相机 (0,1.4,4.8) 看 (0,1.15,0) fov36。
	## 返回创建的背景容器 Node3D；对同一 root 重复调用会替换旧背景。
	var node := _fresh_child(root, BACKDROP_NODE_NAME)
	if node != null:
		_build_backdrop(node, shop)
	return node


static func _fresh_child(parent: Node3D, node_name: String) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	if parent.has_node(node_name):
		var old := parent.get_node(node_name)
		parent.remove_child(old)
		old.queue_free()
	var node := Node3D.new()
	node.name = node_name
	node.position = Vector3.ZERO
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE
	parent.add_child(node)
	return node


static func _make_mat(code: String, priority: int = 0) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = priority
	return mat


static func _make_mats(warm_strength: float) -> Dictionary:
	var ms := _make_mat(SHADER_SOLID)
	var lamp_arr := PackedVector4Array()
	# lamps 由调用方稍后 set；这里先给空槽
	for i in 4:
		lamp_arr.append(Vector4(0.0, -100.0, 0.0, 0.0))
	ms.set_shader_parameter("lamps", lamp_arr)
	ms.set_shader_parameter("warm_strength", warm_strength)
	return {
		"solid": ms,
		"glow": _make_mat(SHADER_GLOW),
		"mirror": _make_mat(SHADER_MIRROR),
		"glass": _make_mat(SHADER_GLASS, 2),
		"halo": _make_mat(SHADER_HALO, 4),
	}


static func _get_font() -> Font:
	if _font_cache == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"])
		f.font_weight = 700
		_font_cache = f
	return _font_cache


static func _add_sign(parent: Node3D, text: String, pos: Vector3, rot_y: float, max_w: float, max_h: float, ink_hex: String, outline_hex: String, pt: int = 76) -> Label3D:
	var label := Label3D.new()
	label.name = "PlaqueLabel"
	label.font = _get_font()
	label.text = text
	label.font_size = pt
	var f: Font = label.font
	var measured: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt)
	label.pixel_size = minf(max_w / maxf(measured.x, 1.0), max_h / maxf(measured.y, 1.0))
	label.modulate = Color(ink_hex)
	label.outline_modulate = Color(outline_hex)
	label.outline_size = maxi(5, int(round(pt * 0.12)))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.shaded = false
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.double_sided = false
	label.no_depth_test = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = pos
	label.rotation = Vector3(0.0, rot_y, 0.0)
	parent.add_child(label)
	return label


# ---------------------------------------------------------------------------
# 几何合批器
# ---------------------------------------------------------------------------

class LocalFrame:
	## 以正面法线 n 与水平向右 u 构成的右手局部坐标架（u × UP = n）。
	var o: Vector3
	var n: Vector3
	var u: Vector3

	func _init(origin: Vector3, normal: Vector3) -> void:
		o = origin
		var flat := Vector3(normal.x, 0.0, normal.z)
		n = flat.normalized() if flat.length_squared() > 0.000001 else Vector3(0.0, 0.0, 1.0)
		u = Vector3.UP.cross(n).normalized()

	func p(x: float, y: float, z: float) -> Vector3:
		return o + u * x + Vector3.UP * y + n * z

	func v(x: float, y: float, z: float) -> Vector3:
		return u * x + Vector3.UP * y + n * z


class Builder:
	extends RefCounted

	var st := {}
	var cache: Dictionary
	var lamps: Array = []
	var wind_pos := true

	func _init(shared_cache: Dictionary) -> void:
		cache = shared_cache
		for key in ["solid", "glow", "mirror", "glass", "halo"]:
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			st[key] = s
		wind_pos = _calc_wind_pos()

	func _calc_wind_pos() -> bool:
		if not cache.has("box"):
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE
			cache["box"] = bm.get_mesh_arrays()
		var arr: Array = cache["box"]
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx = arr[Mesh.ARRAY_INDEX]
		var i0: int = idx[0] if (idx is PackedInt32Array and idx.size() >= 3) else 0
		var i1: int = idx[1] if (idx is PackedInt32Array and idx.size() >= 3) else 1
		var i2: int = idx[2] if (idx is PackedInt32Array and idx.size() >= 3) else 2
		var cr: Vector3 = (v[i1] - v[i0]).cross(v[i2] - v[i0])
		return cr.dot(n[i0]) >= 0.0

	func _arrays(key: String, maker: Callable) -> Array:
		if not cache.has(key):
			cache[key] = maker.call()
		return cache[key]

	func _emit_primitive(kind: String, arr: Array, pos: Vector3, size: Vector3, col: Color, rot: Basis = Basis.IDENTITY) -> void:
		var sx := maxf(absf(size.x), 0.0004)
		var sy := maxf(absf(size.y), 0.0004)
		var sz := maxf(absf(size.z), 0.0004)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var indices = arr[Mesh.ARRAY_INDEX]
		var target: SurfaceTool = st[kind]
		if indices != null and indices is PackedInt32Array and indices.size() > 0:
			for i in indices.size():
				var k: int = indices[i]
				target.set_color(col)
				target.set_uv(Vector2(verts[k].x + 0.5, verts[k].y + 0.5))
				target.set_normal((rot * Vector3(normals[k].x / sx, normals[k].y / sy, normals[k].z / sz)).normalized())
				target.add_vertex(pos + rot * Vector3(verts[k].x * sx, verts[k].y * sy, verts[k].z * sz))
		else:
			for k in verts.size():
				target.set_color(col)
				target.set_uv(Vector2(verts[k].x + 0.5, verts[k].y + 0.5))
				target.set_normal((rot * Vector3(normals[k].x / sx, normals[k].y / sy, normals[k].z / sz)).normalized())
				target.add_vertex(pos + rot * Vector3(verts[k].x * sx, verts[k].y * sy, verts[k].z * sz))

	func box(pos: Vector3, size: Vector3, hex: String, rot: Basis = Basis.IDENTITY, kind: String = "solid") -> void:
		_emit_primitive(kind, _arrays("box", func():
			var m := BoxMesh.new()
			m.size = Vector3.ONE
			return m.get_mesh_arrays()), pos, size, Color(hex), rot)

	func ball(pos: Vector3, size: Vector3, hex: String, kind: String = "solid", low: bool = false, rot: Basis = Basis.IDENTITY) -> void:
		var key := "bead" if low else "ball"
		_emit_primitive(kind, _arrays(key, func():
			var m := SphereMesh.new()
			m.radius = 0.5
			m.height = 1.0
			m.radial_segments = 8 if low else 16
			m.rings = 5 if low else 8
			return m.get_mesh_arrays()), pos, size, Color(hex), rot)

	func cyl(pos: Vector3, size: Vector3, hex: String, ratio: float = 1.0, rot: Basis = Basis.IDENTITY, kind: String = "solid", segs: int = 16) -> void:
		var r := clampf(ratio, 0.0, 1.5)
		var key := "cyl_%.3f_%d" % [r, segs]
		_emit_primitive(kind, _arrays(key, func():
			var m := CylinderMesh.new()
			m.top_radius = 0.5 * r
			m.bottom_radius = 0.5
			m.height = 1.0
			m.radial_segments = segs
			m.rings = 1
			return m.get_mesh_arrays()), pos, size, Color(hex), rot)

	func torus(pos: Vector3, outer_d: float, tube: float, hex: String, rot: Basis = Basis.IDENTITY, kind: String = "solid") -> void:
		var t_rel := clampf(tube / maxf(outer_d, 0.001), 0.02, 0.45)
		var key := "torus_%.3f" % t_rel
		_emit_primitive(kind, _arrays(key, func():
			var m := TorusMesh.new()
			m.outer_radius = 0.5
			m.inner_radius = 0.5 - t_rel
			m.rings = 20
			m.ring_segments = 7
			return m.get_mesh_arrays()), pos, Vector3.ONE * outer_d, Color(hex), rot)

	func rod(a: Vector3, b: Vector3, thick: float, hex: String, kind: String = "solid") -> void:
		var d := b - a
		var length := d.length()
		if length < 0.001:
			return
		var rot := Basis(Quaternion(Vector3.UP, d / length))
		cyl((a + b) * 0.5, Vector3(thick, length, thick), hex, 1.0, rot, kind)

	func push_v(kind: String, p: Vector3, n: Vector3, col: Color, uv: Vector2) -> void:
		var target: SurfaceTool = st[kind]
		target.set_color(col)
		target.set_normal(n)
		target.set_uv(uv)
		target.add_vertex(p)

	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, hex: String, kind: String = "solid") -> void:
		var n := normal.normalized()
		var col := Color(hex)
		if ((p1 - p0).cross(p2 - p0).dot(n) > 0.0) == wind_pos:
			push_v(kind, p0, n, col, Vector2.ZERO)
			push_v(kind, p1, n, col, Vector2.ZERO)
			push_v(kind, p2, n, col, Vector2.ZERO)
			push_v(kind, p0, n, col, Vector2.ZERO)
			push_v(kind, p2, n, col, Vector2.ZERO)
			push_v(kind, p3, n, col, Vector2.ZERO)
		else:
			push_v(kind, p0, n, col, Vector2.ZERO)
			push_v(kind, p3, n, col, Vector2.ZERO)
			push_v(kind, p2, n, col, Vector2.ZERO)
			push_v(kind, p0, n, col, Vector2.ZERO)
			push_v(kind, p2, n, col, Vector2.ZERO)
			push_v(kind, p1, n, col, Vector2.ZERO)

	func quad_uv(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, col: Color, uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2, kind: String) -> void:
		var n := normal.normalized()
		if ((p1 - p0).cross(p2 - p0).dot(n) > 0.0) == wind_pos:
			push_v(kind, p0, n, col, uv0)
			push_v(kind, p1, n, col, uv1)
			push_v(kind, p2, n, col, uv2)
			push_v(kind, p0, n, col, uv0)
			push_v(kind, p2, n, col, uv2)
			push_v(kind, p3, n, col, uv3)
		else:
			push_v(kind, p0, n, col, uv0)
			push_v(kind, p3, n, col, uv3)
			push_v(kind, p2, n, col, uv2)
			push_v(kind, p0, n, col, uv0)
			push_v(kind, p2, n, col, uv2)
			push_v(kind, p1, n, col, uv1)

	func tri_auto(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color, kind: String = "solid") -> void:
		var n_avg := (na + nb + nc).normalized()
		if ((b - a).cross(c - a).dot(n_avg) > 0.0) != wind_pos:
			push_v(kind, a, na, col, Vector2.ZERO)
			push_v(kind, c, nc, col, Vector2.ZERO)
			push_v(kind, b, nb, col, Vector2.ZERO)
		else:
			push_v(kind, a, na, col, Vector2.ZERO)
			push_v(kind, b, nb, col, Vector2.ZERO)
			push_v(kind, c, nc, col, Vector2.ZERO)

	func halo(center: Vector3, normal: Vector3, half_w: float, half_h: float, hex: String, alpha: float) -> void:
		var n := Vector3(normal.x, 0.0, normal.z).normalized()
		var u := Vector3.UP.cross(n).normalized()
		var r := u * half_w
		var h := Vector3.UP * half_h
		# 光晕采样径向衰减，需要四个不同的 UV。普通木板的 UV 全为零。
		quad_uv(center-r-h, center+r-h, center+r+h, center-r+h, n, Color(Color(hex),alpha),
			Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, "halo")

	func arch_glass(f: LocalFrame, y0: float, ys: float, w: float, col_hex: String, kind: String = "mirror", segs: int = 20) -> void:
		## 局部 z=0 平面上的拱顶面板，UV.y=0 底、1 拱顶。
		var r := w * 0.5
		var height := maxf(ys + r - y0, 0.01)
		var col := Color(col_hex)
		quad_uv(f.p(-r, y0, 0.0), f.p(r, y0, 0.0), f.p(r, ys, 0.0), f.p(-r, ys, 0.0), f.n, col,
			Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, (ys - y0) / height), Vector2(0.0, (ys - y0) / height), kind)
		var center := f.p(0.0, ys, 0.0)
		var cuv := Vector2(0.5, (ys - y0) / height)
		for k in segs:
			var a0 := PI - float(k) * PI / float(segs)
			var a1 := PI - float(k + 1) * PI / float(segs)
			var x0 := r * cos(a0)
			var ya0 := ys + r * sin(a0)
			var x1 := r * cos(a1)
			var ya1 := ys + r * sin(a1)
			var p0 := f.p(x0, ya0, 0.0)
			var p1 := f.p(x1, ya1, 0.0)
			var uv0 := Vector2(x0 / w + 0.5, (ya0 - y0) / height)
			var uv1 := Vector2(x1 / w + 0.5, (ya1 - y0) / height)
			if ((p0 - center).cross(p1 - center).dot(f.n) > 0.0) != wind_pos:
				push_v(kind, center, f.n, col, cuv)
				push_v(kind, p1, f.n, col, uv1)
				push_v(kind, p0, f.n, col, uv0)
			else:
				push_v(kind, center, f.n, col, cuv)
				push_v(kind, p0, f.n, col, uv0)
				push_v(kind, p1, f.n, col, uv1)

	func arch_frame(f: LocalFrame, y0: float, y_in: float, ys: float, w_out: float, w_in: float, depth: float, z_front: float, col_hex: String, side_hex: String) -> void:
		## 拱顶厚框：前环面在 z_front，背面与内外倒角向局部 -Z 延伸 depth（朝墙内）。
		var n_side := 5
		var n_arc := 20
		var outer: Array = []
		var inner: Array = []
		var r_out := w_out * 0.5
		var r_in := w_in * 0.5
		outer.append(Vector2(-r_out, y0))
		inner.append(Vector2(-r_in, y_in))
		for i in range(1, n_side + 1):
			var t := float(i) / float(n_side)
			outer.append(Vector2(-r_out, lerpf(y0, ys, t)))
			inner.append(Vector2(-r_in, lerpf(y_in, ys, t)))
		for j in range(1, n_arc):
			var a := PI - float(j) * PI / float(n_arc)
			outer.append(Vector2(r_out * cos(a), ys + r_out * sin(a)))
			inner.append(Vector2(r_in * cos(a), ys + r_in * sin(a)))
		outer.append(Vector2(r_out, ys))
		inner.append(Vector2(r_in, ys))
		for i in range(n_side - 1, 0, -1):
			var t := float(i) / float(n_side)
			outer.append(Vector2(r_out, lerpf(y0, ys, t)))
			inner.append(Vector2(r_in, lerpf(y_in, ys, t)))
		outer.append(Vector2(r_out, y0))
		inner.append(Vector2(r_in, y_in))
		var zb := z_front - depth
		for k in outer.size() - 1:
			var o0: Vector2 = outer[k]
			var o1: Vector2 = outer[k + 1]
			var i0: Vector2 = inner[k]
			var i1: Vector2 = inner[k + 1]
			quad(f.p(o0.x, o0.y, z_front), f.p(o1.x, o1.y, z_front), f.p(i1.x, i1.y, z_front), f.p(i0.x, i0.y, z_front), f.n, col_hex)
			quad(f.p(o0.x, o0.y, zb), f.p(i0.x, i0.y, zb), f.p(i1.x, i1.y, zb), f.p(o1.x, o1.y, zb), -f.n, side_hex)
			var d := (o1 - o0).normalized()
			var n_out := f.v(-d.y, d.x, 0.0).normalized()
			quad(f.p(o0.x, o0.y, z_front), f.p(o0.x, o0.y, zb), f.p(o1.x, o1.y, zb), f.p(o1.x, o1.y, z_front), n_out, side_hex)
			var di := (i1 - i0).normalized()
			var n_in := f.v(di.y, -di.x, 0.0).normalized()
			quad(f.p(i0.x, i0.y, z_front), f.p(i1.x, i1.y, z_front), f.p(i1.x, i1.y, zb), f.p(i0.x, i0.y, zb), n_in, side_hex)

	func curved_strip(r: float, y0: float, y1: float, a0_deg: float, a1_deg: float, segs: int, hex: String) -> void:
		## 圆心 (0, 0.8) 的内弧墙面带，法线平滑朝圆心。
		var zc := 0.8
		var col := Color(hex)
		for i in segs:
			var a0 := deg_to_rad(lerpf(a0_deg, a1_deg, float(i) / float(segs)))
			var a1 := deg_to_rad(lerpf(a0_deg, a1_deg, float(i + 1) / float(segs)))
			var p00 := Vector3(r * sin(a0), y0, zc - r * cos(a0))
			var p10 := Vector3(r * sin(a1), y0, zc - r * cos(a1))
			var p11 := Vector3(r * sin(a1), y1, zc - r * cos(a1))
			var p01 := Vector3(r * sin(a0), y1, zc - r * cos(a0))
			var n0 := Vector3(-sin(a0), 0.0, cos(a0))
			var n1 := Vector3(-sin(a1), 0.0, cos(a1))
			tri_auto(p00, p10, p11, n0, n1, n1, col)
			tri_auto(p00, p11, p01, n0, n1, n0, col)

	func plush_rug(center: Vector3, rx: float, rz: float, rings: Array, edge_hex: String) -> void:
		## 同心椭圆软毯：内场 y=0 与人物脚底平齐，外圈略高且远离人物脚位。
		var segs := 64
		for ring in rings:
			var r_in: float = ring[0]
			var r_out: float = ring[1]
			var col := Color(ring[2])
			var y: float = ring[3]
			for i in segs:
				var a0 := TAU * float(i) / float(segs)
				var a1 := TAU * float(i + 1) / float(segs)
				if r_in <= 0.0001:
					var pc := Vector3(center.x, y, center.z)
					var p0 := Vector3(center.x + rx * r_out * cos(a0), y, center.z + rz * r_out * sin(a0))
					var p1 := Vector3(center.x + rx * r_out * cos(a1), y, center.z + rz * r_out * sin(a1))
					tri_auto(pc, p0, p1, Vector3.UP, Vector3.UP, Vector3.UP, col)
				else:
					var q00 := Vector3(center.x + rx * r_in * cos(a0), y, center.z + rz * r_in * sin(a0))
					var q10 := Vector3(center.x + rx * r_out * cos(a0), y, center.z + rz * r_out * sin(a0))
					var q11 := Vector3(center.x + rx * r_out * cos(a1), y, center.z + rz * r_out * sin(a1))
					var q01 := Vector3(center.x + rx * r_in * cos(a1), y, center.z + rz * r_in * sin(a1))
					tri_auto(q00, q10, q11, Vector3.UP, Vector3.UP, Vector3.UP, col)
					tri_auto(q00, q11, q01, Vector3.UP, Vector3.UP, Vector3.UP, col)
		var outer_f: float = rings[rings.size() - 1][1]
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var p0 := Vector3(center.x + rx * outer_f * cos(a0), -0.01, center.z + rz * outer_f * sin(a0))
			var p1 := Vector3(center.x + rx * outer_f * cos(a1), -0.01, center.z + rz * outer_f * sin(a1))
			var p2 := Vector3(p1.x, 0.006, p1.z)
			var p3 := Vector3(p0.x, 0.006, p0.z)
			var n_out := Vector3(cos(a0), 0.0, sin(a0)).normalized()
			quad(p0, p1, p2, p3, n_out, edge_hex)

	func finish(parent: Node3D, mats: Dictionary, lamps_list: Array) -> void:
		var lamp_arr := PackedVector4Array()
		for i in 4:
			lamp_arr.append(lamps_list[i] if i < lamps_list.size() else Vector4(0.0, -100.0, 0.0, 0.0))
		(mats["solid"] as ShaderMaterial).set_shader_parameter("lamps", lamp_arr)
		for key in ["solid", "glow", "mirror", "glass", "halo"]:
			var s: SurfaceTool = st[key]
			var mesh := s.commit()
			if mesh == null or mesh.get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "Batch_" + key
			mi.mesh = mesh
			mi.material_override = mats[key]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3.ZERO
			parent.add_child(mi)


# ---------------------------------------------------------------------------
# 静态小部件造型
# ---------------------------------------------------------------------------

static func _spool(b: Builder, pos: Vector3, k: float, thread_hex: String) -> void:
	## 小木线轴：上下木法兰 + 彩色线芯 + 轴孔，pos 为底面中心。
	b.cyl(pos + Vector3(0.0, 0.006 * k, 0.0), Vector3(0.064, 0.012, 0.064) * k, "cfa26e")
	b.cyl(pos + Vector3(0.0, 0.034 * k, 0.0), Vector3(0.048, 0.046, 0.048) * k, thread_hex)
	b.cyl(pos + Vector3(0.0, 0.062 * k, 0.0), Vector3(0.064, 0.012, 0.064) * k, "e0bc86")
	b.cyl(pos + Vector3(0.0, 0.069 * k, 0.0), Vector3(0.016, 0.006, 0.016) * k, "6e4328")


static func _hanger(b: Builder, f: LocalFrame, x: float, bar_y: float, z: float, span: float, wood_hex: String = "b8824f") -> void:
	b.rod(f.p(x, bar_y - 0.01, z), f.p(x, bar_y - 0.085, z), 0.009, "d9ad58")
	b.rod(f.p(x - span * 0.5, bar_y - 0.17, z), f.p(x, bar_y - 0.085, z), 0.016, wood_hex)
	b.rod(f.p(x, bar_y - 0.085, z), f.p(x + span * 0.5, bar_y - 0.17, z), 0.016, wood_hex)
	b.rod(f.p(x - span * 0.5, bar_y - 0.17, z), f.p(x + span * 0.5, bar_y - 0.17, z), 0.010, wood_hex)


static func _coat(b: Builder, f: LocalFrame, x: float, bar_y: float, z: float, style: int) -> void:
	## 挂在衣杆上的冬衣（面向 f.n 正面）。style 0 莓红羊毛、1 松绿牛角扣、2 蜜黄披风式。
	_hanger(b, f, x, bar_y, z, 0.24)
	var top_y := bar_y - 0.16
	var len_y := 0.78 if style != 2 else 0.74
	var body_col: String = ["b53545", "286652", "d19133"][style]
	var trim_col: String = ["8d2332", "1b4a3b", "ad6d21"][style]
	b.cyl(f.p(x, top_y - len_y * 0.5, z), Vector3(0.27, len_y, 0.155), body_col, 0.85)
	var sh_l := f.p(x - 0.11, top_y - 0.02, z)
	var sh_r := f.p(x + 0.11, top_y - 0.02, z)
	var cf_l := f.p(x - 0.165, top_y - 0.50, z + 0.01)
	var cf_r := f.p(x + 0.165, top_y - 0.50, z + 0.01)
	b.rod(sh_l, cf_l, 0.072, body_col)
	b.rod(sh_r, cf_r, 0.072, body_col)
	var dir_l := (cf_l - sh_l).normalized()
	var dir_r := (cf_r - sh_r).normalized()
	b.rod(cf_l - dir_l * 0.045, cf_l + dir_l * 0.018, 0.080, "f5ecdc")
	b.rod(cf_r - dir_r * 0.045, cf_r + dir_r * 0.018, 0.080, "f5ecdc")
	b.torus(f.p(x, top_y + 0.005, z), 0.155, 0.034, "f5ecdc")
	if style == 0:
		b.box(f.p(x, top_y - 0.39, z + 0.076), Vector3(0.028, 0.68, 0.014), trim_col)
		for k in 4:
			b.ball(f.p(x + 0.022, top_y - 0.17 - k * 0.135, z + 0.082), Vector3(0.02, 0.02, 0.012), "ecc06a", "solid", true)
		for s: float in [-1.0, 1.0]:
			b.box(f.p(x + s * 0.068, top_y - 0.53, z + 0.074), Vector3(0.068, 0.072, 0.012), trim_col)
	elif style == 1:
		b.ball(f.p(x, top_y + 0.035, z - 0.04), Vector3(0.18, 0.14, 0.11), trim_col)
		for k in 3:
			var yy := top_y - 0.19 - k * 0.155
			b.rod(f.p(x - 0.035, yy, z + 0.08), f.p(x + 0.035, yy, z + 0.08), 0.016, "cfa06a")
			b.box(f.p(x - 0.046, yy, z + 0.078), Vector3(0.022, 0.03, 0.01), "5f3b24")
	else:
		b.cyl(f.p(x, top_y - 0.11, z), Vector3(0.29, 0.22, 0.168), "e2a848", 0.66)
		b.cyl(f.p(x, top_y - len_y + 0.02, z), Vector3(0.272, 0.032, 0.156), "b53545", 0.98)
		b.torus(f.p(x, top_y + 0.012, z), 0.145, 0.032, "b53545")
		b.box(f.p(x - 0.032, top_y - 0.20, z + 0.086), Vector3(0.052, 0.30, 0.02), "b53545")
		for k in 3:
			b.box(f.p(x - 0.032, top_y - 0.11 - k * 0.08, z + 0.098), Vector3(0.052, 0.016, 0.005), "f6e8cc")


static func _home_top(b: Builder, f: LocalFrame, x: float, bar_y: float, z: float, body_hex: String, trim_hex: String) -> void:
	_hanger(b, f, x, bar_y, z, 0.25, "b8824f")
	var top_y := bar_y - 0.16
	b.cyl(f.p(x, top_y - 0.36, z), Vector3(0.26, 0.72, 0.145), body_hex, 0.88)
	b.rod(f.p(x - 0.11, top_y - 0.02, z), f.p(x - 0.15, top_y - 0.48, z), 0.068, body_hex)
	b.rod(f.p(x + 0.11, top_y - 0.02, z), f.p(x + 0.15, top_y - 0.48, z), 0.068, body_hex)
	b.rod(f.p(x - 0.145, top_y - 0.44, z), f.p(x - 0.153, top_y - 0.50, z), 0.073, trim_hex)
	b.rod(f.p(x + 0.145, top_y - 0.44, z), f.p(x + 0.153, top_y - 0.50, z), 0.073, trim_hex)
	b.torus(f.p(x, top_y, z), 0.14, 0.032, trim_hex)
	b.cyl(f.p(x, top_y - 0.70, z), Vector3(0.255, 0.04, 0.142), trim_hex, 0.98)
	for dx: float in [-0.045, 0.0, 0.045]:
		b.ball(f.p(x + dx, top_y - 0.24, z + 0.072), Vector3(0.022, 0.022, 0.01), trim_hex, "solid", true)


static func _santa_hat(b: Builder, p: Vector3) -> void:
	b.cyl(p + Vector3(0, 0.03, 0), Vector3(0.15, 0.06, 0.15), "ffebc8")
	b.cyl(p + Vector3(0.02, 0.12, 0), Vector3(0.13, 0.16, 0.13), "bb2c3c", 0.15)
	b.ball(p + Vector3(0.035, 0.20, 0), Vector3.ONE * 0.05, "ffebc8", "solid", true)


static func _bow(b: Builder, center: Vector3, size_k: float, col_hex: String = "ba3743", rot: Basis = Basis.IDENTITY) -> void:
	for s: float in [-1.0, 1.0]:
		b.ball(center + rot * Vector3(s * 0.065 * size_k, 0.02 * size_k, 0.0), Vector3(0.105, 0.068, 0.045) * size_k, col_hex, "solid", false, rot * Basis(Vector3(0, 0, 1), s * 0.38))
		b.box(center + rot * Vector3(s * 0.038 * size_k, -0.085 * size_k, -0.006 * size_k), Vector3(0.036, 0.12, 0.018) * size_k, col_hex, rot * Basis(Vector3(0, 0, 1), s * 0.28))
	b.ball(center, Vector3(0.048, 0.048, 0.048) * size_k, "e7a24b", "solid", true)


static func _holly(b: Builder, center: Vector3, size_k: float, rot: Basis = Basis.IDENTITY) -> void:
	for s: float in [-1.0, 1.0]:
		b.ball(center + rot * Vector3(s * 0.038 * size_k, -0.01 * size_k, 0.0), Vector3(0.085, 0.038, 0.02) * size_k, "26705a", "solid", false, rot * Basis(Vector3(0, 0, 1), s * -0.48))
	for k in 3:
		b.ball(center + rot * Vector3((k - 1) * 0.024 * size_k, (0.012 if k == 1 else -0.006) * size_k, 0.018 * size_k), Vector3.ONE * 0.028 * size_k, "d63746", "solid", true)


static func _garland_flat(b: Builder, cx: float, x0: float, x1: float, y_top: float, sag: float, z: float) -> void:
	var steps := 18
	var prev := Vector3(cx + x0, y_top, z)
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var x := lerpf(x0, x1, t)
		var y := y_top - sag * sin(t * PI)
		var cur := Vector3(cx + x, y, z)
		b.rod(prev, cur, 0.032, "1f5c49" if i % 2 == 0 else "2d735c")
		if i % 2 == 1:
			b.ball(Vector3(cx + x, y - 0.026, z + 0.02), Vector3.ONE * 0.038, "c83343" if (i % 4 == 1) else "e7b557", "solid", true)
		else:
			b.ball(Vector3(cx + x, y - 0.018, z + 0.028), Vector3.ONE * 0.026, "ffd984" if i % 4 == 0 else "fff1c4", "glow", true)
		prev = cur


static func _cheval_mirror(b: Builder, origin: Vector3, n_dir: Vector3, wood_hex: String, trim_hex: String, w_out: float, w_in: float, ys: float, crest_bow: bool) -> void:
	var f := LocalFrame.new(origin, n_dir)
	# 前后顺序：框前面 z_local=0 -> 镜面 z_local=-0.014 -> 背板 z_local=-0.052
	for s: float in [-1.0, 1.0]:
		b.rod(f.p(s * (w_out * 0.5 + 0.06), 0.04, -0.28), f.p(s * (w_out * 0.5 + 0.06), 0.04, 0.28), 0.055, wood_hex)
		b.ball(f.p(s * (w_out * 0.5 + 0.06), 0.035, 0.28), Vector3(0.07, 0.06, 0.07), trim_hex, "solid", true)
		b.rod(f.p(s * (w_out * 0.5 + 0.06), 0.05, 0.0), f.p(s * (w_out * 0.5 + 0.06), 1.34, 0.0), 0.046, wood_hex)
		b.ball(f.p(s * (w_out * 0.5 + 0.06), 1.34, 0.035), Vector3(0.065, 0.065, 0.065), "e7b657", "solid", true)
	b.rod(f.p(-w_out * 0.5 - 0.05, 0.24, 0.0), f.p(w_out * 0.5 + 0.05, 0.24, 0.0), 0.032, wood_hex)
	b.arch_glass(LocalFrame.new(origin - f.n * 0.052, f.n), 0.13, ys, w_out - 0.01, wood_hex, "solid")
	b.arch_frame(f, 0.14, 0.24, ys, w_out, w_in, 0.05, 0.0, wood_hex, "4a2a20")
	b.arch_glass(LocalFrame.new(origin - f.n * 0.014, f.n), 0.238, ys, w_in + 0.008, "ffffff", "mirror")
	var apex := ys + w_out * 0.5
	if crest_bow:
		_bow(b, f.p(0.0, apex + 0.015, 0.025), 0.85, "b83244")
	else:
		_holly(b, f.p(0.0, apex - 0.01, 0.03), 0.95)


# ---------------------------------------------------------------------------
# 1. 街面独立裁缝店外景（街铺根节点保持零位姿，局部朝 +Z，主程序摆放世界位置）
#    局部包络：x[-3.34,3.34] y[-0.13,5.76] z[-2.37,2.37]，铺装地面 y=0.05。
#    门洞在正面 x=0.62，净宽 1.50（x[-0.13,1.37]）净高 2.25（y[0.05,2.30]），门扇挂根下 "Door"。
# ---------------------------------------------------------------------------

static func _stitch_border(b: Builder, cx: float, cy: float, w: float, h: float, z: float, hex: String) -> void:
	## 缝线图案边框：一圈等距短线脚（3D 小线脚块贴在牌面上）。
	var x0 := cx - w * 0.5
	var x1 := cx + w * 0.5
	var y0 := cy - h * 0.5
	var y1 := cy + h * 0.5
	var nx := maxi(8, int(floor(w / 0.13)))
	for i in range(nx + 1):
		var t := float(i) / float(nx)
		var xx := lerpf(x0, x1, t)
		b.box(Vector3(xx, y0, z), Vector3(0.068, 0.018, 0.008), hex)
		b.box(Vector3(xx, y1, z), Vector3(0.068, 0.018, 0.008), hex)
	var ny := maxi(3, int(floor(h / 0.12)))
	for j in range(1, ny):
		var yy := lerpf(y0, y1, float(j) / float(ny))
		b.box(Vector3(x0, yy, z), Vector3(0.018, 0.06, 0.008), hex)
		b.box(Vector3(x1, yy, z), Vector3(0.018, 0.06, 0.008), hex)


static func _measuring_tape(b: Builder, pts: Array, width: float) -> void:
	## 软皮尺：沿折线段的黄皮尺带 + 厘米刻度纹。
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var c: Vector3 = pts[i + 1]
		var d := c - a
		var l := d.length()
		if l < 0.004:
			continue
		var rot := Basis(Quaternion(Vector3.UP, d / l))
		var mid := (a + c) * 0.5
		b.box(mid, Vector3(width, l + 0.004, 0.007), "f0c957", rot)
		var tick_off := rot * Vector3(0.0, 0.0, 0.005)
		b.box(mid + tick_off, Vector3(width * 0.72, 0.006, 0.003), "4b3524", rot)
		if i % 2 == 0:
			b.box(mid + d * 0.22 + tick_off, Vector3(width * 0.45, 0.005, 0.003), "4b3524", rot)


static func _brass_scissors(b: Builder, center: Vector3, k: float, rot: Basis = Basis.IDENTITY, open_deg: float = 36.0) -> void:
	## 立体黄铜剪刀：交叉刀身（前后微错开真实叠压）、枢轴铜铆钉、圆柄环与柄杆。
	var half_a := deg_to_rad(open_deg * 0.5)
	for side: float in [-1.0, 1.0]:
		var ang := side * half_a
		# 刀尖方向：向上张开 angle；手柄方向：向下张开到对应指环
		var blade_dir := rot * Vector3(sin(ang), cos(ang), 0.0)
		var handle_dir := rot * Vector3(-sin(ang) * 1.15, -cos(ang) * 1.15, 0.0)
		var z_layer := side * 0.012 * k
		var b_off := rot * Vector3(0.0, 0.0, z_layer)
		# 刀刃（上段细长微锥）
		var b_start := center + blade_dir * (0.02 * k) + b_off
		var b_tip := center + blade_dir * (0.62 * k) + b_off
		var b_mid := (b_start + b_tip) * 0.5
		var axis_rot := Basis(Quaternion(Vector3.UP, (b_tip - b_start).normalized()))
		b.cyl(b_mid, Vector3(0.036 * k, b_tip.distance_to(b_start), 0.016 * k), "f0c869", 0.38, axis_rot)
		# 柄杆
		var h_end := center + handle_dir * (0.36 * k) + b_off
		b.rod(center + b_off, h_end, 0.03 * k, "c89234")
		# 指环（环面垂直于 Z）
		var ring_c := center + handle_dir * (0.45 * k) + b_off
		# TorusMesh 默认在 XZ 平面（绕 Y），绕 X 转 PI/2 后位于 XY 平面（法线 Z）
		var ring_basis := rot * Basis(Vector3(1, 0, 0), PI * 0.5)
		b.torus(ring_c, 0.17 * k, 0.03 * k, "e8b954", ring_basis)
		b.torus(ring_c, 0.125 * k, 0.012 * k, "c89234", ring_basis)
	# 枢轴螺丝
	b.ball(center + rot * Vector3(0, 0, 0.026 * k), Vector3(0.075 * k, 0.075 * k, 0.05 * k), "ffe08a", "solid", true, rot)
	b.ball(center - rot * Vector3(0, 0, 0.026 * k), Vector3(0.075 * k, 0.075 * k, 0.05 * k), "d8a442", "solid", true, rot)


static func _sloped_slab(b: Builder, p_ridge: Vector3, p_eave: Vector3, width: float, thick: float, roof_hex: String, snow_hex: String, snow_thick: float) -> void:
	## 斜坡屋面板与上覆暖雪层：x_ax 沿世界 X，y_ax 沿坡面，z_ax 为面法线（右手系）。
	var d := p_eave - p_ridge
	var l := d.length()
	var dir := d / l
	var x_ax := Vector3.RIGHT
	var z_ax := x_ax.cross(dir).normalized()
	var out_n := z_ax if z_ax.y > 0.0 else -z_ax
	var bas := Basis(x_ax, dir, z_ax)
	var mid := (p_ridge + p_eave) * 0.5
	b.box(mid, Vector3(width, l, thick), roof_hex, bas)
	var snow_off := thick * 0.5 + snow_thick * 0.5 - 0.018
	b.box(mid + out_n * snow_off, Vector3(width - 0.03, l, snow_thick), snow_hex, bas)
	# 檐口蓬松雪枕
	for k in range(-6, 7):
		var p := p_eave + out_n * (thick * 0.5 + 0.045) + Vector3(k * (width / 13.0), 0.0, 0.0)
		b.ball(p, Vector3(width / 12.2, 0.10, 0.22), snow_hex, "solid", false)


static func _gable_end(b: Builder, x_center: float, sign_x: float, thick_x: float, wall_hex: String, wood_hex: String) -> void:
	## 左右山墙三角封口（闭合三棱柱：内外三角面 + 三个侧边矩形）。
	var y0 := 3.84
	var zp := 2.03
	var y_peak := 5.33
	var p0 := Vector3(x_center, y0, -zp)
	var p1 := Vector3(x_center, y_peak, 0.0)
	var p2 := Vector3(x_center, y0, zp)
	var n_out := Vector3(sign_x, 0.0, 0.0)
	var off := -n_out * thick_x
	b.tri_auto(p0, p1, p2, n_out, n_out, n_out, Color(wall_hex))
	b.tri_auto(p0 + off, p1 + off, p2 + off, -n_out, -n_out, -n_out, Color(wall_hex))
	b.quad(p0, p1, p1 + off, p0 + off, Vector3(0, -0.8, -0.6), wood_hex)
	b.quad(p1, p2, p2 + off, p1 + off, Vector3(0, -0.8, 0.6), wood_hex)
	b.quad(p2, p0, p0 + off, p2 + off, Vector3(0, -1, 0), wall_hex)
	b.rod(p0 + n_out * 0.01, p1 + n_out * 0.01, 0.06, wood_hex)
	b.rod(p1 + n_out * 0.01, p2 + n_out * 0.01, 0.06, wood_hex)


static func _small_sconce(b: Builder, mount_p: Vector3, n_out: Vector3, warm_hex: String = "ffd88a") -> void:
	## 小壁灯（局部朝 n_out 方向出挑，配暖光晕）。
	b.box(mount_p + n_out * 0.012, Vector3(0.09, 0.15, 0.024), "b48335", Basis(Vector3.UP, atan2(n_out.x, n_out.z)))
	var arm_end := mount_p + n_out * 0.11 + Vector3(0, 0.03, 0)
	b.rod(mount_p + Vector3(0, -0.02, 0), arm_end, 0.016, "e7b657")
	b.cyl(arm_end + Vector3(0, 0.045, 0), Vector3(0.11, 0.08, 0.11), warm_hex, 1.25, Basis.IDENTITY, "glow")
	b.cyl(arm_end + Vector3(0, 0.095, 0), Vector3(0.125, 0.022, 0.125), "b48335", 1.0)
	b.cyl(arm_end + Vector3(0, -0.005, 0), Vector3(0.10, 0.018, 0.10), "b48335", 1.0)
	b.halo(mount_p + n_out * 0.15 + Vector3(0, 0.045, 0), n_out, 0.20, 0.20, "ffc76b", 0.42)


static func _shop_window_front(b: Builder, x0: float, x1: float, y0: float, y1: float, z_inner: float, z_outer: float, mullion_mid: bool) -> void:
	## 前墙窗洞：木窗套（贴在洞口外侧墙面）、窗台与薄雪、透明玻璃与上横档。
	var cx := (x0 + x1) * 0.5
	var w := x1 - x0
	var wood := "5b3226"
	var oak := "b87a49"
	# 洞侧窗框梃（在洞口内侧边缘，宽 0.05）
	for sx in [x0 + 0.025, x1 - 0.025]:
		b.box(Vector3(sx, (y0 + y1) * 0.5, (z_inner + z_outer) * 0.5), Vector3(0.05, y1 - y0, z_outer - z_inner), wood)
	b.box(Vector3(cx, y1 - 0.025, (z_inner + z_outer) * 0.5), Vector3(w, 0.05, z_outer - z_inner), wood)
	# 外侧木套线与上楣
	b.box(Vector3(cx, y1 + 0.055, z_outer + 0.02), Vector3(w + 0.24, 0.11, 0.05), oak)
	b.box(Vector3(x0 - 0.06, (y0 + y1) * 0.5, z_outer + 0.018), Vector3(0.09, y1 - y0, 0.045), oak)
	b.box(Vector3(x1 + 0.06, (y0 + y1) * 0.5, z_outer + 0.018), Vector3(0.09, y1 - y0, 0.045), oak)
	# 窗台板 + 外侧一线雪
	b.box(Vector3(cx, y0 - 0.02, (z_inner + z_outer) * 0.5 + 0.05), Vector3(w + 0.26, 0.06, z_outer - z_inner + 0.12), oak)
	b.box(Vector3(cx, y0 + 0.018, z_outer + 0.055), Vector3(w + 0.20, 0.022, 0.075), "f6faff")
	# 玻璃（带 UV 的通透玻璃 shader）
	var gx0 := x0 + 0.05
	var gx1 := x1 - 0.05
	var gy0 := y0 + 0.01
	var gy1 := y1 - 0.05
	var gz := (z_inner + z_outer) * 0.5
	b.quad_uv(Vector3(gx0, gy0, gz), Vector3(gx1, gy0, gz), Vector3(gx1, gy1, gz), Vector3(gx0, gy1, gz), Vector3(0, 0, 1), Color.WHITE,
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), "glass")
	# 上横档
	var ty := lerpf(y0, y1, 0.80)
	b.box(Vector3(cx, ty, gz), Vector3(gx1 - gx0, 0.032, 0.04), wood)
	if mullion_mid:
		# 细竖梃偏在一边，保持橱窗大衣展示面通透
		b.box(Vector3(cx - w * 0.26, (gy0 + ty) * 0.5, gz), Vector3(0.028, ty - gy0, 0.035), wood)


static func _build_street_shop(root: Node3D) -> void:
	var b := Builder.new(_mesh_cache)
	var wood := "5b3226"
	var timber := "6a3a29"
	var cedar := "a35c39"
	var oak := "c48852"
	var plaster := "f3dfc0"
	var wainscot := "995835"
	var pine := "1e5849"
	var berry := "ba2f40"
	var gold := "e4b558"
	var snow := "f5f9ff"
	var warm_snow := "fff8ec"

	# ---- 地面与基础：最底 -0.13，铺装地面顶精确 0.05 ----
	b.box(Vector3(0.0, -0.045, 0.0), Vector3(6.56, 0.17, 4.02), wood) # y[-0.13, 0.04]
	for k in 21:
		var zz := -1.90 + k * 0.19
		b.box(Vector3(0.0, 0.045, zz), Vector3(6.54, 0.01, 0.18), "b8794b" if k % 2 == 0 else "ab6e43") # 顶 y=0.05
	# 四周底座装饰线脚（低于地面 0.05）
	for sx: float in [-1.0, 1.0]:
		b.box(Vector3(sx * 3.27, -0.03, 0.0), Vector3(0.04, 0.12, 4.02), "7a4930")
	for sz: float in [-1.0, 1.0]:
		b.box(Vector3(0.0, -0.03, sz * 1.99), Vector3(6.56, 0.12, 0.04), "7a4930")

	# ---- 前墙分段（真实门洞与两窗洞；门净宽 x[-0.13,1.37]=1.50，净高 y[0.05,2.30]=2.25）----
	var fw_in := 1.88
	var fw_out := 1.98
	var fw_mid := (fw_in + fw_out) * 0.5
	var fw_d := fw_out - fw_in
	# 左角墩 [-3.26,-2.82]
	b.box(Vector3(-3.04, 1.975, fw_mid), Vector3(0.44, 3.85, fw_d), plaster)
	# 左窗下墙/上墙（左窗洞 x[-2.82,-0.52], y[0.62,2.42]）
	b.box(Vector3(-1.67, 0.335, fw_mid), Vector3(2.30, 0.57, fw_d), wainscot)
	b.box(Vector3(-1.67, 3.16, fw_mid), Vector3(2.30, 1.48, fw_d), plaster)
	# 左门间墩 [-0.52,-0.13]
	b.box(Vector3(-0.325, 1.975, fw_mid), Vector3(0.39, 3.85, fw_d), plaster)
	# 门上方墙 y[2.30,3.90]（门洞 x[-0.13,1.37] 完全留空）
	b.box(Vector3(0.62, 3.10, fw_mid), Vector3(1.50, 1.60, fw_d), plaster)
	# 右门间墩 [1.37,1.76]
	b.box(Vector3(1.565, 1.975, fw_mid), Vector3(0.39, 3.85, fw_d), plaster)
	# 右窗下墙/上墙（右窗洞 x[1.76,2.90], y[0.62,2.42]）
	b.box(Vector3(2.33, 0.335, fw_mid), Vector3(1.14, 0.57, fw_d), wainscot)
	b.box(Vector3(2.33, 3.16, fw_mid), Vector3(1.14, 1.48, fw_d), plaster)
	# 右角墩 [2.90,3.26]
	b.box(Vector3(3.08, 1.975, fw_mid), Vector3(0.36, 3.85, fw_d), plaster)

	# 门套线（贴在门洞两侧墙面外，不侵入 1.50×2.25 净洞；门槛与地面 0.05 平齐）
	b.box(Vector3(-0.175, 1.175, fw_out + 0.02), Vector3(0.09, 2.25, 0.045), wood)
	b.box(Vector3(1.415, 1.175, fw_out + 0.02), Vector3(0.09, 2.25, 0.045), wood)
	b.box(Vector3(0.62, 2.355, fw_out + 0.025), Vector3(1.76, 0.11, 0.055), wood)
	# 门套内侧木线（房间一侧，亦不侵入净洞）
	b.box(Vector3(-0.17, 1.175, fw_in - 0.015), Vector3(0.08, 2.25, 0.03), cedar)
	b.box(Vector3(1.41, 1.175, fw_in - 0.015), Vector3(0.08, 2.25, 0.03), cedar)
	b.box(Vector3(0.62, 2.33, fw_in - 0.015), Vector3(1.62, 0.06, 0.03), cedar)

	# 前墙两窗（洞口对应室内 Front 窗 x_in = x_ex + 3.30）
	_shop_window_front(b, -2.82, -0.52, 0.62, 2.42, fw_in, fw_out, false)
	_shop_window_front(b, 1.76, 2.90, 0.62, 2.42, fw_in, fw_out, true)

	# 左橱窗展台与冬衣 + 围巾（红色开襟小棉袄 + 松绿大毛领冬衣）
	b.box(Vector3(-1.67, 0.64, 1.58), Vector3(2.24, 0.08, 0.58), oak) # 台面顶 y=0.68
	b.box(Vector3(-1.67, 1.56, 1.26), Vector3(2.24, 1.80, 0.05), "f6e8cf")
	b.box(Vector3(-1.67, 2.36, 1.29), Vector3(2.24, 0.08, 0.06), pine)
	# 台面侧帮（与门洞保持间距）
	b.box(Vector3(-0.57, 1.10, 1.57), Vector3(0.04, 0.86, 0.58), cedar)

	# A. 红色开襟小棉袄（在人台架上，开襟露出奶白内衬，盘扣+绗缝+毛领毛袖）
	var jx := -2.22
	var jz := 1.56
	b.cyl(Vector3(jx, 0.70, jz), Vector3(0.26, 0.04, 0.26), wood, 1.0)
	b.rod(Vector3(jx, 0.72, jz), Vector3(jx, 1.24, jz), 0.03, "c98d45")
	# 奶白内衬背心（从开襟处可见）
	b.cyl(Vector3(jx, 1.37, jz), Vector3(0.33, 0.62, 0.21), "f8ecd6", 0.88)
	b.torus(Vector3(jx, 1.68, jz), 0.14, 0.03, gold)
	# 左右开襟红袄片（中间留 0.08 开襟缝）
	for s: float in [-1.0, 1.0]:
		var px := jx + s * 0.115
		b.box(Vector3(px, 1.36, jz + 0.01), Vector3(0.15, 0.64, 0.24), "c42b3b")
		# 横向绗缝压线高光条
		for q in 3:
			b.box(Vector3(px, 1.19 + q * 0.15, jz + 0.132), Vector3(0.135, 0.014, 0.008), "de4353")
		# 下摆
		b.box(Vector3(px, 1.045, jz + 0.01), Vector3(0.15, 0.045, 0.245), "9f1f2e")
		# 盘扣（一字扣+小球）沿开襟内侧排布
		for q in 4:
			var by := 1.58 - q * 0.14
			b.rod(Vector3(jx + s * 0.045, by, jz + 0.136), Vector3(jx + s * 0.11, by, jz + 0.136), 0.012, "f3d48a")
			b.ball(Vector3(jx + s * 0.04, by, jz + 0.138), Vector3.ONE * 0.022, "f6dc96", "solid", true)
	# 毛领（大绒环+胸前绒球）与毛袖口
	b.torus(Vector3(jx, 1.70, jz + 0.01), 0.30, 0.082, "fbf3e3")
	for s: float in [-1.0, 1.0]:
		b.ball(Vector3(jx + s * 0.085, 1.64, jz + 0.14), Vector3(0.08, 0.11, 0.07), "fbf3e3")
		b.rod(Vector3(jx + s * 0.18, 1.62, jz), Vector3(jx + s * 0.26, 1.22, jz + 0.02), 0.10, "c42b3b")
		b.rod(Vector3(jx + s * 0.255, 1.26, jz + 0.018), Vector3(jx + s * 0.272, 1.18, jz + 0.024), 0.118, "fbf3e3")

	# 橱窗围巾架 + 条纹长围巾（带流苏）
	var sx_s := -1.60
	b.cyl(Vector3(sx_s, 0.695, 1.62), Vector3(0.16, 0.03, 0.16), gold)
	b.rod(Vector3(sx_s, 0.71, 1.62), Vector3(sx_s, 1.78, 1.62), 0.022, gold)
	b.rod(Vector3(sx_s - 0.18, 1.78, 1.62), Vector3(sx_s + 0.18, 1.78, 1.62), 0.02, gold)
	# 围巾搭在横杆上的两段（前长后短），条纹与流苏
	b.torus(Vector3(sx_s, 1.785, 1.62), 0.07, 0.035, "b83344", Basis(Vector3(0, 0, 1), PI * 0.5))
	b.box(Vector3(sx_s - 0.035, 1.48, 1.665), Vector3(0.085, 0.58, 0.03), "b83344")
	b.box(Vector3(sx_s + 0.035, 1.54, 1.575), Vector3(0.085, 0.46, 0.03), "c94452")
	for k in 4:
		b.box(Vector3(sx_s - 0.035, 1.30 + k * 0.11, 1.682), Vector3(0.086, 0.028, 0.006), "f6e8cb" if k % 2 == 0 else "e4b558")
		b.box(Vector3(sx_s + 0.035, 1.38 + k * 0.10, 1.558), Vector3(0.086, 0.024, 0.006), "f6e8cb")
	for k in 5:
		b.rod(Vector3(sx_s - 0.068 + k * 0.017, 1.19, 1.665), Vector3(sx_s - 0.068 + k * 0.017, 1.14, 1.665), 0.01, "f6e8cb")
		b.rod(Vector3(sx_s + 0.002 + k * 0.017, 1.31, 1.575), Vector3(sx_s + 0.002 + k * 0.017, 1.26, 1.575), 0.01, "f6e8cb")

	# B. 带大毛领的松绿冬衣（台架立装）
	var cx2 := -0.96
	var cz2 := 1.56
	b.cyl(Vector3(cx2, 0.70, cz2), Vector3(0.26, 0.04, 0.26), wood)
	b.rod(Vector3(cx2, 0.72, cz2), Vector3(cx2, 1.22, cz2), 0.03, gold)
	b.cyl(Vector3(cx2, 1.30, cz2), Vector3(0.37, 0.86, 0.23), "256550", 0.84)
	b.cyl(Vector3(cx2, 0.88, cz2), Vector3(0.38, 0.07, 0.24), "fbf3e3", 1.0) # 毛下摆
	b.box(Vector3(cx2, 1.31, cz2 + 0.118), Vector3(0.055, 0.78, 0.022), "fbf3e3") # 前襟毛条
	for k in 4:
		b.ball(Vector3(cx2 + 0.05, 1.58 - k * 0.16, cz2 + 0.12), Vector3.ONE * 0.028, gold, "solid", true)
	b.torus(Vector3(cx2, 1.73, cz2), 0.33, 0.095, "fbf3e3") # 大毛领
	for s: float in [-1.0, 1.0]:
		b.rod(Vector3(cx2 + s * 0.17, 1.66, cz2), Vector3(cx2 + s * 0.25, 1.25, cz2 + 0.02), 0.105, "256550")
		b.rod(Vector3(cx2 + s * 0.24, 1.29, cz2 + 0.018), Vector3(cx2 + s * 0.26, 1.20, cz2 + 0.024), 0.122, "fbf3e3")
	# 小帽子
	b.ball(Vector3(cx2, 1.82, cz2 - 0.02), Vector3(0.17, 0.13, 0.16), "256550")

	# 右橱窗：皮尺大 U 环 + 线轴布卷与折叠毛衣（门洞右侧不挡道）
	b.box(Vector3(2.33, 0.64, 1.58), Vector3(1.10, 0.08, 0.58), oak)
	b.box(Vector3(2.33, 1.56, 1.26), Vector3(1.10, 1.80, 0.05), "f6e8cf")
	# 铜挂钩 + 悬垂量尺 U 弧
	b.rod(Vector3(2.04, 2.36, 1.30), Vector3(2.04, 2.30, 1.46), 0.014, gold)
	b.rod(Vector3(2.66, 2.36, 1.30), Vector3(2.66, 2.30, 1.46), 0.014, gold)
	var tape_pts := []
	for k in range(19):
		var t := float(k) / 18.0
		var xx := lerpf(2.04, 2.66, t)
		var yy := 2.30 - 1.12 * sin(t * PI)
		tape_pts.append(Vector3(xx, yy, 1.47))
	_measuring_tape(b, tape_pts, 0.062)
	# 右窗台布卷与小线轴组
	b.rod(Vector3(1.92, 0.75, 1.70), Vector3(2.46, 0.75, 1.70), 0.12, "b84548")
	b.rod(Vector3(1.92, 0.75, 1.52), Vector3(2.46, 0.75, 1.52), 0.12, "6f9678")
	b.rod(Vector3(2.04, 0.85, 1.61), Vector3(2.58, 0.85, 1.61), 0.11, "e8d3ae")
	for k in 4:
		_spool(b, Vector3(2.56 + (k % 2) * 0.10, 0.68, 1.44 + int(k * 0.5) * 0.12), 1.05, ["c83243", "236b56", "e4ac45", "4f7ca0"][k])
	b.box(Vector3(1.98, 0.70, 1.39), Vector3(0.20, 0.04, 0.16), "c94452")
	b.box(Vector3(1.98, 0.742, 1.39), Vector3(0.18, 0.04, 0.15), "f6e8cb")

	# ---- 入口室内门厅（透过 Door 玻璃可见真实店内细节；门内摆扇区 x[-0.12,1.38] z[0.40,1.92] 完全留空）----
	# 薄迎宾毯（顶面 y≤0.058，低于门底 0.062 不擦门）
	b.box(Vector3(0.62, 0.0535, 1.15), Vector3(1.30, 0.007, 1.36), berry)
	b.box(Vector3(0.62, 0.055, 1.15), Vector3(1.14, 0.006, 1.20), "f2e4c8")
	# 门厅后内隔墙（正面 z=0.30，后延至 -0.2）与内吊顶 y=3.40
	b.box(Vector3(0.60, 1.725, 0.16), Vector3(2.60, 3.35, 0.28), "f2dfc2")
	b.box(Vector3(0.0, 3.44, 0.0), Vector3(6.32, 0.08, 3.76), "f2e3ca") # 内吊顶底 y=3.40
	# 内隔墙木护墙与三层小搁板（线轴与布卷清晰可见；搁板最前 z≤0.38 < 门尖 0.44）
	b.box(Vector3(0.60, 0.55, 0.31), Vector3(2.56, 1.0, 0.025), cedar)
	for sy in [1.12, 1.48, 1.84]:
		b.box(Vector3(0.62, sy, 0.335), Vector3(1.86, 0.03, 0.075), wood) # 前缘 z=0.3725 < 0.38
		var palette := ["c83243", "236b56", "e4ac45", "f0dec0", "4f7ca0", "c76685"]
		for k in 11:
			_spool(b, Vector3(-0.20 + k * 0.165, sy + 0.015, 0.335), 0.92, palette[(k + int(sy * 10)) % 6])
	# 门厅内隔墙上方暖灯壁饰与松枝花环
	_small_sconce(b, Vector3(-0.38, 2.35, 0.30), Vector3(0, 0, 1), "ffe0a0")
	_small_sconce(b, Vector3(1.62, 2.35, 0.30), Vector3(0, 0, 1), "ffe0a0")
	_garland_flat(b, 0.62, -0.80, 0.80, 2.62, 0.14, 0.34)
	# 门厅左侧独立小裁衣边柜（x 最右 ≤ -0.78，远在门摆扇区外）
	b.box(Vector3(-1.55, 0.46, 0.78), Vector3(1.10, 0.82, 0.56), cedar)
	b.box(Vector3(-1.55, 0.89, 0.78), Vector3(1.16, 0.05, 0.62), oak)
	for k in 3:
		b.box(Vector3(-1.85 + k * 0.28, 0.92 + (k % 2) * 0.04, 0.78), Vector3(0.24, 0.04, 0.34), ["b83244", "f2e4c8", "2c6c58"][k])
	for k in 3:
		_spool(b, Vector3(-1.92 + k * 0.12, 0.915, 0.62), 1.0, ["e4ac45", "c83243", "236b56"][k])
	# 内顶暖吊灯一盏（在入口内上方，底部 y≥2.50）
	b.rod(Vector3(0.62, 3.40, 1.05), Vector3(0.62, 2.88, 1.05), 0.012, "8a5a32")
	b.cyl(Vector3(0.62, 2.80, 1.05), Vector3(0.36, 0.16, 0.36), gold, 0.55)
	b.cyl(Vector3(0.62, 2.725, 1.05), Vector3(0.32, 0.018, 0.32), "ffe2a2", 1.0, Basis.IDENTITY, "glow")

	# ---- 门扇：根下独立 Node3D "Door"，原点即门铰链轴 (-0.125, 0.05, 1.90) ----
	# 局部 lz∈[0,0.056] 保证正向绕 +Y 开（向内）0..90° 不碰左门套；净宽内每侧留 9mm 缝。
	var door_node := Node3D.new()
	door_node.name = "Door"
	door_node.position = Vector3(-0.125, 0.05, 1.90)
	root.add_child(door_node)
	var db := Builder.new(_mesh_cache)
	# 左右门梃（Door-local x 从 0.004 到 1.486，世界 x[-0.121,1.361] 在 1.50 净洞每侧留 9mm）
	db.box(Vector3(0.052, 1.125, 0.028), Vector3(0.096, 2.226, 0.056), wood)
	db.box(Vector3(1.438, 1.125, 0.028), Vector3(0.096, 2.226, 0.056), wood)
	# 底横档（local y[0.012,0.14]）、中横档（local y[0.68,0.82]）、顶横档（local y[2.142,2.238]，世界顶 2.288<2.30）
	db.box(Vector3(0.745, 0.076, 0.028), Vector3(1.482, 0.128, 0.056), wood)
	db.box(Vector3(0.745, 0.75, 0.028), Vector3(1.482, 0.14, 0.056), cedar)
	db.box(Vector3(0.745, 2.19, 0.028), Vector3(1.482, 0.096, 0.056), wood)
	# 下部实木镶板（lz 从 0 起不越铰链平面）
	db.box(Vector3(0.745, 0.41, 0.03), Vector3(1.29, 0.54, 0.06), cedar)
	db.box(Vector3(0.745, 0.41, 0.064), Vector3(1.12, 0.40, 0.01), "b87043")
	# 玻璃（大面通透，局部 lz=0.028 在铰链平面 +Z 侧）
	db.quad_uv(Vector3(0.096, 0.815, 0.028), Vector3(1.394, 0.815, 0.028), Vector3(1.394, 2.142, 0.028), Vector3(0.096, 2.142, 0.028), Vector3(0, 0, 1), Color.WHITE,
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), "glass")
	# 门腰细铜压条与花结（门上玻璃下角不遮视线的小装饰）
	db.box(Vector3(0.745, 0.822, 0.059), Vector3(1.28, 0.012, 0.006), gold)
	# 外侧黄铜执手（自由端 local x≈1.31，lz 向 +Z 外伸）
	db.box(Vector3(1.31, 1.02, 0.062), Vector3(0.05, 0.22, 0.014), gold)
	db.rod(Vector3(1.31, 1.06, 0.068), Vector3(1.31, 1.06, 0.14), 0.022, gold)
	db.rod(Vector3(1.31, 1.06, 0.14), Vector3(1.23, 1.06, 0.14), 0.024, gold)
	# 内侧短执手（local lz 负值极靠近自由端 lx=1.31，开门 0..90° 也远在房间内侧 z 不会碰门框）
	db.rod(Vector3(1.31, 1.06, 0.0), Vector3(1.31, 1.06, -0.06), 0.02, gold)
	db.rod(Vector3(1.31, 1.06, -0.06), Vector3(1.24, 1.06, -0.06), 0.022, gold)
	# 铰链轴上的三只铜合页筒（局部 lz=0.012，半径 0.009 -> lz≥0.003）
	for hy in [0.32, 1.12, 2.02]:
		db.cyl(Vector3(0.004, hy, 0.014), Vector3(0.018, 0.09, 0.018), gold, 1.0)
	db.finish(door_node, _make_mats(1.0), [
		Vector4(-0.33, 2.08, 2.10, 1.1),
		Vector4(1.59, 2.08, 2.10, 1.1),
		Vector4(0.62, 2.75, 1.05, 1.6),
		Vector4(0.0, 3.6, 2.2, 1.6),
	])

	# ---- 门两侧壁灯 ----
	_small_sconce(b, Vector3(-0.325, 2.02, fw_out), Vector3(0, 0, 1), "ffd88a")
	_small_sconce(b, Vector3(1.565, 2.02, fw_out), Vector3(0, 0, 1), "ffd88a")
	# 橱窗两侧冬青与门楣小冬青
	_holly(b, Vector3(-0.325, 2.38, fw_out + 0.03), 0.8)
	_holly(b, Vector3(1.565, 2.38, fw_out + 0.03), 0.8)

	# ---- 松绿缝线招牌（中轴 x=0，y 2.57..3.29）----
	b.box(Vector3(0.0, 2.93, 2.0), Vector3(3.90, 0.80, 0.07), wood) # z 至 2.035
	b.box(Vector3(0.0, 2.93, 2.038), Vector3(3.78, 0.70, 0.016), gold)
	b.box(Vector3(0.0, 2.93, 2.048), Vector3(3.68, 0.62, 0.016), pine) # 绿牌前面 z=2.056
	_stitch_border(b, 0.0, 2.93, 3.46, 0.47, 2.058, "f5dfa8")
	# 牌上两端小铜剪与冬青点饰（不碰文字区 x[-0.85,0.85]）
	_brass_scissors(b, Vector3(-1.30, 2.92, 2.066), 0.38, Basis.IDENTITY, 38.0)
	_brass_scissors(b, Vector3(1.30, 2.92, 2.066), 0.38, Basis.IDENTITY, 38.0)
	# 招牌顶一线薄暖雪
	b.box(Vector3(0.0, 3.34, 2.0), Vector3(3.84, 0.03, 0.08), warm_snow)
	_add_sign(root, SIGN_TEXT, Vector3(0.0, 2.93, 2.066), 0.0, 2.10, 0.40, "ffeab4", "26170f", 84)

	# ---- 左侧墙（x 外 -3.26、内 -3.16）：含墙板、窗、松绿百叶、山墙 ----
	b.box(Vector3(-3.21, 1.975, 0.0), Vector3(0.10, 3.85, 3.76), plaster)
	b.box(Vector3(-3.27, 0.42, 0.0), Vector3(0.03, 0.74, 3.74), wainscot) # x 最外 -3.285
	# 左侧窗（外墙面贴暖亮窗，x 外挑不超过 3.32）
	_side_window(b, -3.26, -1.0, 0.0, 1.85, true)

	# ---- 右侧墙（x 外 3.26、内 3.16）----
	b.box(Vector3(3.21, 1.975, 0.0), Vector3(0.10, 3.85, 3.76), plaster)
	b.box(Vector3(3.27, 0.42, 0.0), Vector3(0.03, 0.74, 3.74), wainscot)
	_side_window(b, 3.26, 1.0, 0.0, 1.85, true)

	# 四个角柱与顶部檐梁
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.box(Vector3(sx * 3.24, 1.975, sz * 1.95), Vector3(0.13, 3.85, 0.13), wood) # x 最外 3.305
	b.box(Vector3(0.0, 3.86, 1.93), Vector3(6.64, 0.10, 0.12), wood)
	b.box(Vector3(0.0, 3.86, -1.93), Vector3(6.64, 0.10, 0.12), wood)

	# ---- 背面墙（z 外 -1.98、内 -1.88）：完整木作墙身 + 两扇暖窗 + 松绿百叶 + 花环壁灯 ----
	b.box(Vector3(0.0, 1.975, -1.93), Vector3(6.32, 3.85, 0.10), plaster)
	b.box(Vector3(0.0, 0.42, -1.995), Vector3(6.32, 0.74, 0.03), wainscot)
	for wx in [-1.62, 1.62]:
		b.box(Vector3(wx, 1.88, -2.02), Vector3(1.18, 1.22, 0.05), wood)
		b.box(Vector3(wx, 1.88, -2.05), Vector3(1.04, 1.08, 0.02), "ffd98e", Basis.IDENTITY, "glow")
		b.box(Vector3(wx, 1.88, -2.065), Vector3(0.04, 1.10, 0.02), wood)
		b.box(Vector3(wx, 1.88, -2.065), Vector3(1.06, 0.04, 0.02), wood)
		# 松绿百叶窗板（贴在两侧）
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(wx + s * 0.70, 1.88, -2.03), Vector3(0.24, 1.20, 0.035), "24634f")
			b.box(Vector3(wx + s * 0.70, 1.88, -2.05), Vector3(0.18, 0.03, 0.01), "1b4f3e")
		# 窗台与薄雪
		b.box(Vector3(wx, 1.25, -2.05), Vector3(1.36, 0.07, 0.12), oak)
		b.box(Vector3(wx, 1.30, -2.065), Vector3(1.30, 0.03, 0.08), snow)
	# 背墙中央圣诞花环与两盏小暖壁灯
	b.torus(Vector3(0.0, 2.05, -2.03), 0.46, 0.075, "1e5a44", _torus_face_z())
	b.torus(Vector3(0.0, 2.05, -2.045), 0.44, 0.04, "2d7858", _torus_face_z())
	for k in 8:
		var a := TAU * float(k) / 8.0
		b.ball(Vector3(0.20 * cos(a), 2.05 + 0.20 * sin(a), -2.07), Vector3.ONE * 0.04, berry if k % 2 == 0 else gold, "solid", true)
	_bow(b, Vector3(0.0, 1.84, -2.07), 0.85, berry)
	_small_sconce(b, Vector3(-0.62, 2.12, -1.98), Vector3(0, 0, -1), "ffd88a")
	_small_sconce(b, Vector3(0.62, 2.12, -1.98), Vector3(0, 0, -1), "ffd88a")

	# ---- 双坡屋顶、屋脊暖雪帽、山墙封口、飞檐松枝小灯 ----
	# 左右山墙三角封口（在屋顶下方封口）
	_gable_end(b, -3.22, -1.0, 0.08, plaster, wood)
	_gable_end(b, 3.22, 1.0, 0.08, plaster, wood)
	# 前后坡屋面板（局部 x ±3.32，z 外挑在 ±2.22 内）
	_sloped_slab(b, Vector3(0.0, 5.40, 0.0), Vector3(0.0, 3.72, 2.16), 6.64, 0.12, "303a52", snow, 0.11)
	_sloped_slab(b, Vector3(0.0, 5.40, 0.0), Vector3(0.0, 3.72, -2.16), 6.64, 0.12, "303a52", snow, 0.11)
	# 屋脊梁与屋脊暖雪帽圆滚（最高控制在 5.70 内）
	b.box(Vector3(0.0, 5.42, 0.0), Vector3(6.64, 0.12, 0.18), wood)
	b.cyl(Vector3(0.0, 5.55, 0.0), Vector3(0.20, 6.62, 0.20), warm_snow, 1.0, Basis(Quaternion(Vector3.UP, Vector3.RIGHT)))
	# 山墙外侧封檐木（x 最外 ±3.325，不超 3.34）
	for sx: float in [-1.0, 1.0]:
		var xf := sx * 3.285
		b.rod(Vector3(xf, 5.43, 0.0), Vector3(xf, 3.70, 2.24), 0.065, wood)
		b.rod(Vector3(xf, 5.43, 0.0), Vector3(xf, 3.70, -2.24), 0.065, wood)
	# 前后檐口封檐板（z 最外 ±2.30）
	b.box(Vector3(0.0, 3.66, 2.24), Vector3(6.64, 0.12, 0.10), wood) # z 至 2.29
	b.box(Vector3(0.0, 3.66, -2.24), Vector3(6.64, 0.12, 0.10), wood) # z 至 -2.29
	# 松枝小灯：前三段松枝花环垂挂在招牌上方檐下（y 3.45..3.62，不挡招牌 y≤3.35）
	_garland_flat(b, 0.0, -3.08, -1.06, 3.60, 0.11, 2.305)
	_garland_flat(b, 0.0, -1.02, 1.02, 3.60, 0.13, 2.305)
	_garland_flat(b, 0.0, 1.06, 3.08, 3.60, 0.11, 2.305)
	# 背檐一条松枝花环（z=-2.305，最外点 z > -2.36）
	_garland_flat(b, 0.0, -2.8, 0.0, 3.60, 0.11, -2.305)
	_garland_flat(b, 0.0, 0.0, 2.8, 3.60, 0.11, -2.305)

	# 屋脊中央金色小星顶饰（最高 y≤5.73）
	var star_c := Vector3(0.0, 5.60, 0.0)
	for k in 5:
		var a := TAU * float(k) / 5.0
		b.ball(star_c + Vector3(sin(a) * 0.055, cos(a) * 0.055, 0.0), Vector3(0.055, 0.13, 0.04), gold, "solid", false, Basis(Vector3(0, 0, 1), -a))
	b.ball(star_c, Vector3.ONE * 0.08, "ffe08a", "glow", true)

	# 门前台阶（下到地面，z 最外 2.35 < 2.37；台阶中 x 与门 0.62 对齐）
	# 平台顶 0.05 与铺装地面平齐（由基础板延伸出墙前）
	b.box(Vector3(0.62, -0.04, 2.06), Vector3(2.56, 0.18, 0.28), wood) # y[-0.13,0.05], z[1.92,2.20]
	b.box(Vector3(0.62, 0.04, 2.07), Vector3(2.54, 0.02, 0.24), oak) # 顶 0.05
	# 第一级踏步 y 顶 0.0，z[2.20,2.28]
	b.box(Vector3(0.62, -0.065, 2.24), Vector3(2.56, 0.13, 0.08), cedar)
	# 第二级踏步 y 顶 -0.06，z[2.28,2.35]
	b.box(Vector3(0.62, -0.095, 2.315), Vector3(2.56, 0.07, 0.07), wood) # z 最外 2.35
	# 台阶两侧小灯笼立柱（矮石/木墩 + 暖小灯，z 最外 ≤ 2.33）
	for sx: float in [-1.0, 1.0]:
		var lx := 0.62 + sx * 1.34
		b.box(Vector3(lx, 0.16, 2.10), Vector3(0.20, 0.42, 0.20), wood) # y 至 0.37，z 至 2.20
		b.cyl(Vector3(lx, 0.44, 2.10), Vector3(0.14, 0.12, 0.14), "ffd88a", 1.0, Basis.IDENTITY, "glow")
		b.cyl(Vector3(lx, 0.52, 2.10), Vector3(0.17, 0.03, 0.17), gold)

	b.finish(root, _make_mats(0.95), [
		Vector4(-0.325, 2.05, 2.15, 1.35),
		Vector4(1.565, 2.05, 2.15, 1.35),
		Vector4(0.62, 2.72, 1.05, 1.7),
		Vector4(0.0, 3.5, 2.2, 1.9),
	])


static func _torus_face_z() -> Basis:
	return Basis(Vector3(1, 0, 0), PI * 0.5)


static func _side_window(b: Builder, x_face: float, side: float, z_c: float, y_c: float, shutters: bool) -> void:
	## 侧墙外贴暖亮木窗（向 x 外挑很小，确保侧墙外表面 x 不超过 ±3.32）。
	var w_box_x := x_face + side * 0.018
	b.box(Vector3(w_box_x, y_c, z_c), Vector3(0.036, 1.10, 1.30), "5b3226")
	b.box(Vector3(x_face + side * 0.032, y_c, z_c), Vector3(0.02, 0.96, 1.16), "ffd98e", Basis.IDENTITY, "glow")
	b.box(Vector3(x_face + side * 0.044, y_c, z_c), Vector3(0.012, 0.98, 0.04), "5b3226")
	b.box(Vector3(x_face + side * 0.044, y_c, z_c), Vector3(0.012, 0.04, 1.18), "5b3226")
	b.box(Vector3(x_face + side * 0.03, y_c - 0.60, z_c), Vector3(0.06, 0.06, 1.46), "b87a49")
	b.box(Vector3(x_face + side * 0.035, y_c - 0.56, z_c), Vector3(0.045, 0.025, 1.40), "f5f9ff")
	if shutters:
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(x_face + side * 0.026, y_c, z_c + s * 0.80), Vector3(0.036, 1.10, 0.26), "24634f")
	# 阁楼圆窗（山墙上部暖圆窗）
	b.torus(Vector3(x_face + side * 0.022, 4.42, 0.0), 0.48, 0.06, "5b3226", Basis(Vector3(0, 0, 1), PI * 0.5))
	b.cyl(Vector3(x_face + side * 0.02, 4.42, 0.0), Vector3(0.38, 0.025, 0.38), "ffd98e", 1.0, Basis(Quaternion(Vector3.UP, Vector3(side, 0, 0))), "glow")
	b.box(Vector3(x_face + side * 0.036, 4.42, 0.0), Vector3(0.012, 0.38, 0.028), "5b3226")
	b.box(Vector3(x_face + side * 0.036, 4.42, 0.0), Vector3(0.012, 0.028, 0.38), "5b3226")


# ---------------------------------------------------------------------------
# 2. 可走动的裁缝店室内 shop_interior
#    局部 x[0,6.60] z[0,4.68]，地板上表面 y=0.06；墙内表面在 x=0 / 6.60、z=0 / 4.68。
#    门中 x=3.92（对应外景 x=0.62 + 3.30），前墙门窗与外景同位（x_in = x_ex + 3.30）。
# ---------------------------------------------------------------------------




static func _build_shop_interior(root: Node3D) -> void:
	# 四个内墙面基准节点（直接挂在室内根下，含各方向墙件/护墙/窗框/腰线）
	var wall_names := ["Back", "Front", "West", "East", "Roof"]
	var nodes := {}
	for wn in wall_names:
		var n := Node3D.new()
		n.name = wn
		root.add_child(n)
		nodes[wn] = n

	var floor_node := Node3D.new()
	floor_node.name = "Floor"
	root.add_child(floor_node)
	var rug_node := Node3D.new()
	rug_node.name = "Rug"
	root.add_child(rug_node)
	var rack_node := Node3D.new()
	rack_node.name = "ClothesRack"
	root.add_child(rack_node)
	var mirror_node := Node3D.new()
	mirror_node.name = "Mirrors"
	root.add_child(mirror_node)
	var table_node := Node3D.new()
	table_node.name = "WorkTable"
	root.add_child(table_node)
	var curtain_node := Node3D.new()
	curtain_node.name = "FittingCurtain"
	root.add_child(curtain_node)

	var wood := "593137"
	var cedar := "a35c39"
	var oak := "c48852"
	var plaster := "f5dfc0"
	var wainscot := "b87a49"
	var gold := "e7a24b"
	var berry := "bb2c3c"
	var pine := "296c67"

	# 室内暖灯池位置（全部室内分组共用同一组局部灯位，跨合批光照连续）
	var lamps := [
		Vector4(2.1, 2.54, 2.55, 2.45),
		Vector4(4.5, 2.54, 2.55, 2.45),
		Vector4(3.3, 2.54, 2.55, 2.4),
		Vector4(0.5, 1.6, 2.6, 1.5),
	]
	var warm_s := 1.15

	# ---------- 地面 Floor：木板地面上表面精确 y=0.06 ----------
	var fb := Builder.new(_mesh_cache)
	fb.box(Vector3(3.30, 0.015, 2.34), Vector3(6.60, 0.06, 4.68), wood) # 基板顶 y=0.045
	# 沿 Z 向铺木板条（顶面 y=0.06 精确，留 0.008 板缝见深色基板）
	var n_planks := 26
	var pw := 4.68 / float(n_planks)
	for i in n_planks:
		var zz := (float(i) + 0.5) * pw
		var col := "c48a58" if i % 3 == 0 else ("b97e4f" if i % 3 == 1 else "ce9563")
		fb.box(Vector3(3.30, 0.0525, zz), Vector3(6.60, 0.015, pw - 0.008), col) # y[0.045,0.06]
	fb.finish(floor_node, _make_mats(warm_s), lamps)

	# ---------- 地毯 Rug：顶面不超过 0.079（设计最高 0.073）----------
	var rb := Builder.new(_mesh_cache)
	rb.box(Vector3(3.45, 0.065, 2.65), Vector3(4.20, 0.010, 2.60), berry) # y[0.06,0.07]
	rb.box(Vector3(3.45, 0.066, 2.65), Vector3(3.94, 0.012, 2.34), "f6e8cc") # y 至 0.072
	for s: float in [-1.0, 1.0]:
		rb.box(Vector3(3.45 + s * 1.80, 0.0725, 2.65), Vector3(0.045, 0.001, 2.20), pine) # 顶 0.073
		rb.box(Vector3(3.45, 0.0725, 2.65 + s * 0.99), Vector3(3.60, 0.001, 0.045), pine)
	Display.rug(rb)
	rb.finish(rug_node, _make_mats(warm_s), lamps)

	# ---------- Back：后墙 z=0（墙厚向 -Z 延至 -0.10）----------
	var bb := Builder.new(_mesh_cache)
	bb.box(Vector3(3.30, 1.78, -0.05), Vector3(6.80, 3.44, 0.10), plaster) # y[0.06,3.50]，内面 z=0
	bb.box(Vector3(3.30, 0.56, 0.0125), Vector3(6.60, 1.00, 0.025), wainscot) # 护墙板厚 0.025 不碰 z≥0.05 衣架
	bb.box(Vector3(3.30, 1.07, 0.016), Vector3(6.60, 0.04, 0.032), oak)
	# 后墙竖向墙筋与顶角线
	for x_k in 13:
		bb.box(Vector3(0.25 + x_k * 0.51, 0.56, 0.028), Vector3(0.024, 0.94, 0.01), wood)
	bb.box(Vector3(3.30, 3.42, 0.02), Vector3(6.60, 0.10, 0.04), wood)
	Display.back(bb)
	# 后墙暖灯壁饰两盏（远离衣架与镜子上方中心）
	_wall_sconce_local(bb, Vector3(3.30, 2.55, 0.0), Vector3(0, 0, 1), "ffe0a0")
	bb.box(Vector3(3.30, 0.12, 0.025), Vector3(6.60, 0.12, 0.05), "6a3b2c")
	bb.finish(nodes["Back"], _make_mats(warm_s), lamps)

	# ---------- West：左墙 x=0（墙厚向 -X 延至 -0.10）----------
	var wb := Builder.new(_mesh_cache)
	wb.box(Vector3(-0.05, 1.78, 2.34), Vector3(0.10, 3.44, 4.68), plaster) # 内面 x=0
	wb.box(Vector3(0.0125, 0.56, 2.34), Vector3(0.025, 1.00, 4.68), wainscot)
	wb.box(Vector3(0.016, 1.07, 2.34), Vector3(0.032, 0.04, 4.68), oak)
	wb.box(Vector3(0.02, 3.42, 2.34), Vector3(0.04, 0.10, 4.68), wood)
	Display.west(wb)
	_wall_sconce_local(wb, Vector3(0.0, 2.78, 1.35), Vector3(1, 0, 0), "ffe0a0")
	_wall_sconce_local(wb, Vector3(0.0, 2.78, 3.55), Vector3(1, 0, 0), "ffe0a0")
	wb.box(Vector3(0.025, 0.12, 2.34), Vector3(0.05, 0.12, 4.68), "6a3b2c")
	wb.finish(nodes["West"], _make_mats(warm_s), lamps)

	# ---------- East：右墙 x=6.60（墙厚向 +X 延至 6.70）----------
	var eb := Builder.new(_mesh_cache)
	eb.box(Vector3(6.65, 1.78, 2.34), Vector3(0.10, 3.44, 4.68), plaster) # 内面 x=6.60
	eb.box(Vector3(6.5875, 0.56, 2.34), Vector3(0.025, 1.00, 4.68), wainscot)
	eb.box(Vector3(6.584, 1.07, 2.34), Vector3(0.032, 0.04, 4.68), oak)
	eb.box(Vector3(6.58, 3.42, 2.34), Vector3(0.04, 0.10, 4.68), wood)
	Display.east(eb)
	_wall_sconce_local(eb, Vector3(6.60, 2.86, 2.25), Vector3(-1, 0, 0), "ffe0a0")
	eb.box(Vector3(6.575, 0.12, 2.34), Vector3(0.05, 0.12, 4.68), "6a3b2c")
	eb.finish(nodes["East"], _make_mats(warm_s), lamps)

	# ---------- Front：前墙 z=4.68（墙厚向 +Z 延至 4.78），门中 x=3.92，门窗对应外观 ----------
	var fr := Builder.new(_mesh_cache)
	var fz_in := 4.68
	var fz_out := 4.78
	var fz_m := (fz_in + fz_out) * 0.5
	# 左角墩 x[0,0.48]（与外景 x[-3.30,-2.82] 对应）
	fr.box(Vector3(0.24, 1.78, fz_m), Vector3(0.48, 3.44, 0.10), plaster)
	# 左窗洞 x[0.48,2.78]（对应外景 [-2.82,-0.52]），y[0.63,2.43]（对应外景 y+0.01）
	fr.box(Vector3(1.63, 0.345, fz_m), Vector3(2.30, 0.57, 0.10), wainscot)
	fr.box(Vector3(1.63, 2.965, fz_m), Vector3(2.30, 1.07, 0.10), plaster)
	# 左门间墩 x[2.78,3.17]
	fr.box(Vector3(2.975, 1.78, fz_m), Vector3(0.39, 3.44, 0.10), plaster)
	# 门洞上方墙 y[2.31,3.50]（门洞净宽 1.50：x[3.17,4.67]；净高 2.25：y[0.06,2.31]）
	fr.box(Vector3(3.92, 2.905, fz_m), Vector3(1.50, 1.19, 0.10), plaster)
	# 右门间墩 x[4.67,5.06]
	fr.box(Vector3(4.865, 1.78, fz_m), Vector3(0.39, 3.44, 0.10), plaster)
	# 右窗洞 x[5.06,6.20]（对应外景 [1.76,2.90]）
	fr.box(Vector3(5.63, 0.345, fz_m), Vector3(1.14, 0.57, 0.10), wainscot)
	fr.box(Vector3(5.63, 2.965, fz_m), Vector3(1.14, 1.07, 0.10), plaster)
	# 右角墩 x[6.20,6.60]
	fr.box(Vector3(6.40, 1.78, fz_m), Vector3(0.40, 3.44, 0.10), plaster)
	# 门框线（贴在室内墙面上、位于净洞两侧与上方，不侵占净宽净高）
	fr.box(Vector3(3.11, 1.185, fz_in - 0.015), Vector3(0.12, 2.25, 0.03), wood)
	fr.box(Vector3(4.73, 1.185, fz_in - 0.015), Vector3(0.12, 2.25, 0.03), wood)
	fr.box(Vector3(3.92, 2.365, fz_in - 0.015), Vector3(1.74, 0.11, 0.03), wood)
	# 室内侧前墙窗框与窗台（窗台内沿 z=4.57，低于 0.63 不挡走道）
	_front_inner_window(fr, 0.48, 2.78, 0.63, 2.43, fz_in, fz_out)
	_front_inner_window(fr, 5.06, 6.20, 0.63, 2.43, fz_in, fz_out)
	# 前墙内护墙板顶线与纸样小饰（在门侧墩上）
	fr.box(Vector3(1.63, 1.07, fz_in - 0.012), Vector3(2.30, 0.04, 0.024), oak)
	fr.box(Vector3(5.63, 1.07, fz_in - 0.012), Vector3(1.14, 0.04, 0.024), oak)
	Display.front(fr)
	_front_wreath(fr)
	fr.box(Vector3(1.585, 0.12, 4.655), Vector3(3.17, 0.12, 0.05), "6a3b2c")
	fr.box(Vector3(5.635, 0.12, 4.655), Vector3(1.93, 0.12, 0.05), "6a3b2c")
	fr.finish(nodes["Front"], _make_mats(warm_s), lamps)

	# ---------- Roof：天花板、横梁与吊灯（Roof 下全部构件 y≥2.45，吊灯独立挂 PendantLights）----------
	var roof_b := Builder.new(_mesh_cache)
	roof_b.box(Vector3(3.30, 3.45, 2.34), Vector3(6.80, 0.10, 4.88), "f3e4c9") # 天花板底 y=3.40
	for zz in [0.80, 2.00, 3.20]:
		roof_b.box(Vector3(3.30, 3.26, zz), Vector3(6.60, 0.28, 0.14), wood) # 梁底 y=3.12
	roof_b.box(Vector3(3.30, 3.45, 2.34), Vector3(6.80, 0.10, 4.88), "f3e4c9") # 天花板底 y=3.40
	for zz in [0.80, 2.00, 3.20]:
		roof_b.box(Vector3(3.30, 3.26, zz), Vector3(6.60, 0.28, 0.14), wood) # 梁底 y=3.12
	# 吊灯归 Roof（全部构件 y≥2.50 > 2.45），直接合入 Roof 批次减少 draw call
	for px in [2.1, 3.3, 4.5]:
		var p := Vector3(px, 0.0, 2.55)
		roof_b.cyl(p + Vector3(0, 3.38, 0), Vector3(0.14, 0.04, 0.14), "b48335")
		roof_b.rod(p + Vector3(0, 3.36, 0), p + Vector3(0, 2.74, 0), 0.012, wood)
		roof_b.ball(p + Vector3(0, 2.76, 0), Vector3.ONE * 0.06, gold, "solid", true)
		roof_b.cyl(p + Vector3(0, 2.62, 0), Vector3(0.46, 0.20, 0.46), "c98d42", 0.54) # 罩底 y=2.52
		roof_b.torus(p + Vector3(0, 2.525, 0), 0.46, 0.02, gold) # 底沿最低 2.515
		roof_b.cyl(p + Vector3(0, 2.535, 0), Vector3(0.40, 0.016, 0.40), "ffe3a3", 1.0, Basis.IDENTITY, "glow")
		roof_b.ball(p + Vector3(0, 2.56, 0), Vector3.ONE * 0.09, "ffe7ad", "glow")
		roof_b.halo(p + Vector3(0, 2.62, 0.02), Vector3(0, 0, 1), 0.56, 0.43, "ffc76b", 0.48) # 暖晕底 2.50
	roof_b.finish(nodes["Roof"], _make_mats(warm_s), lamps)

	# ---------- ClothesRack：后墙靠左冬衣架 x[0.25,2.77] z[0.05,0.91]，挂 6 件不同小衣服 ----------
	var rb2 := Builder.new(_mesh_cache)
	var bar_y := 2.04
	var rz := 0.48
	for px in [0.30, 2.70]:
		rb2.rod(Vector3(px, 0.07, rz), Vector3(px, bar_y, rz), 0.042, wood)
		rb2.rod(Vector3(px, 0.085, 0.08), Vector3(px, 0.085, 0.88), 0.04, cedar) # z[0.065,0.90] 在 [0.05,0.91] 内
		rb2.ball(Vector3(px, bar_y + 0.02, rz), Vector3.ONE * 0.05, gold, "solid", true)
	rb2.rod(Vector3(0.28, bar_y, rz), Vector3(2.72, bar_y, rz), 0.03, gold)
	rb2.rod(Vector3(0.30, 0.24, rz), Vector3(2.70, 0.24, rz), 0.022, wood)
	# 底部横杆放两双小鞋盒/叠布（z 在 [0.30,0.66] 内）
	for k in 3:
		rb2.box(Vector3(0.62 + k * 0.76, 0.27, rz), Vector3(0.44, 0.05, 0.30), ["f2e4c8", "b83244", "2c6c58"][k])
	var rf := LocalFrame.new(Vector3(0, 0, 0), Vector3(0, 0, 1))
	# 6 件小衣服：冬衣3 + 针织毛衣/开衫3（位置均在杆中段，衣架/袖子不出 x[0.25,2.77] 与 z[0.05,0.91]）
	_coat(rb2, rf, 0.60, bar_y, rz, 0)
	_coat(rb2, rf, 0.99, bar_y, rz + 0.015, 1)
	_coat(rb2, rf, 1.38, bar_y, rz, 2)
	_home_top(rb2, rf, 1.78, bar_y, rz + 0.012, "efe1c4", "bb2c3c")
	_home_top(rb2, rf, 2.15, bar_y, rz - 0.01, "c53b47", "ffebc8")
	_home_top(rb2, rf, 2.48, bar_y, rz + 0.01, "2b6e60", "e7a24b")
	# 杆端小红围巾搭在横杆内侧（x≥0.35 不出界）
	rb2.torus(Vector3(0.40, bar_y, rz), 0.065, 0.03, berry)
	rb2.box(Vector3(0.40, bar_y - 0.17, rz + 0.04), Vector3(0.07, 0.28, 0.025), berry)
	rb2.finish(rack_node, _make_mats(warm_s), lamps)

	# ---------- Mirrors：拱镜试衣角镜面 x[3.87,6.40] z[0.05,0.91]，镜面朝 +Z，中心 x=5.08 ----------
	var mb := Builder.new(_mesh_cache)
	# 镜座（z[0.12,0.32]）与框（前框面 z=0.26，玻璃 z=0.242，背板 z=0.20）
	mb.box(Vector3(5.08, 0.10, 0.22), Vector3(1.30, 0.08, 0.22), wood) # y[0.06,0.14]
	var mo := Vector3(5.08, 0.0, 0.26)
	mb.arch_glass(LocalFrame.new(Vector3(5.08, 0.0, 0.205), Vector3(0, 0, 1)), 0.13, 1.94, 1.20, wood, "solid")
	mb.arch_frame(LocalFrame.new(mo, Vector3(0, 0, 1)), 0.14, 0.23, 1.94, 1.24, 1.06, 0.055, 0.0, oak, wood)
	mb.arch_frame(LocalFrame.new(mo + Vector3(0, 0, 0.004), Vector3(0, 0, 1)), 0.226, 0.232, 1.94, 1.072, 1.062, 0.012, 0.0, gold, gold)
	mb.arch_glass(LocalFrame.new(mo + Vector3(0, 0, -0.018), Vector3(0, 0, 1)), 0.232, 1.94, 1.062, "ffffff", "mirror")
	_holly(mb, Vector3(5.08, 2.57, 0.258), 0.85)
	# 镜旁小壁灯镜前灯（不占额外地面）：在镜框上方 z=0.32
	mb.rod(Vector3(4.70, 2.66, 0.052), Vector3(4.70, 2.66, 0.26), 0.014, gold)
	mb.rod(Vector3(5.46, 2.66, 0.052), Vector3(5.46, 2.66, 0.26), 0.014, gold)
	mb.rod(Vector3(4.66, 2.66, 0.26), Vector3(5.50, 2.66, 0.26), 0.022, gold)
	for bx in [4.82, 5.08, 5.34]:
		mb.ball(Vector3(bx, 2.63, 0.28), Vector3(0.06, 0.06, 0.06), "ffe4a8", "glow")
	mb.finish(mirror_node, _make_mats(warm_s), lamps)

	# ---------- FittingCurtain：试衣帘（在 x[3.87,6.40] z[0.05,0.91] 内、拱镜左侧）+ 试衣小圆凳 ----------
	var cb := Builder.new(_mesh_cache)
	cb.rod(Vector3(3.92, 2.64, 0.56), Vector3(4.42, 2.64, 0.56), 0.02, gold)
	cb.ball(Vector3(3.905, 2.64, 0.56), Vector3.ONE * 0.034, gold, "solid", true) # x 最左 3.888 > 3.87
	cb.ball(Vector3(4.435, 2.64, 0.56), Vector3.ONE * 0.034, gold, "solid", true) # x 最右 4.452 不遮镜（镜内玻璃 x≥4.55）
	for bx in [3.96, 4.38]:
		cb.rod(Vector3(bx, 2.64, 0.56), Vector3(bx, 2.64, 0.06), 0.016, "b48335")
	# 褶皱上窄下垂，布带处收腰。每条褶从吊环一直垂到下摆。
	var folds := [Vector3(2.618, .448, 0.0), Vector3(2.55, .454, 0.0),
		Vector3(2.18, .432, .006), Vector3(1.67, .322, .016), Vector3(1.45, .231, .019),
		Vector3(1.34, .182, .020), Vector3(1.22, .269, .015), Vector3(.74, .422, .006),
		Vector3(.228, .487, 0.), Vector3(.19, .487, 0.)]
	for k in 6:
		cb.torus(Vector3(3.975 + k * .074, 2.637, .56), .078, .012, gold, Basis(Vector3.UP, PI * .5))
	for i in folds.size() - 1:
		for k in 36:
			var vs := PackedVector3Array()
			for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var edge: Vector3 = folds[i + corner.y]
				var u := float(k + corner.x) / 36.
				var w := sin(u * TAU * 6. - .52)
				var drop := .012 * w * maxf(0., 1. - edge.x)
				vs.append(Vector3(4.155 + (u - .5) * edge.y + edge.z, edge.x + drop, .56 + w * .058 * edge.y))
			var n := (vs[3] - vs[0]).cross(vs[1] - vs[0]).normalized()
			var tint: String = "d7b672" if i == 8 else ("296c67" if k % 6 < 3 else "225852")
			cb.quad(vs[0], vs[1], vs[2], vs[3], n, tint)
	cb.cyl(Vector3(4.175, 1.34, .56), Vector3(.24, .073, .119), berry)
	_bow(cb, Vector3(4.16, 1.34, 0.64), 0.55, berry)
	# 试衣小圆凳（中心 x=5.08? 放在帘与镜之间偏右 x=5.95 z=0.66，z 半径 0.17 -> [0.49,0.83] 在 z[0.05,0.91] 内）
	var st_p := Vector3(5.98, 0.06, 0.66)
	for k in 4:
		var a := TAU * float(k) / 4.0 + 0.5
		var lx := st_p.x + 0.12 * cos(a)
		var lz := st_p.z + 0.12 * sin(a)
		cb.rod(Vector3(lx, 0.06, lz), Vector3(lx, 0.31, lz), 0.03, wood)
	cb.cyl(st_p + Vector3(0, 0.35, 0), Vector3(0.34, 0.10, 0.34), berry, 0.95) # x[5.81,6.15], z[0.49,0.83] 全在区内
	cb.torus(st_p + Vector3(0, 0.30, 0), 0.34, 0.02, gold)
	cb.finish(curtain_node, _make_mats(warm_s), lamps)

	# ---------- WorkTable：左墙裁缝工作台 x[0.05,0.79] z[1.6,3.80]（布卷、线轴、剪刀、纸样与梳妆镜）----------
	var tb := Builder.new(_mesh_cache)
	# 桌腿（内缩远离左踢脚线 x≤0.05）
	for px in [0.11, 0.68]:
		for pz in [1.68, 2.68, 3.70]:
			tb.box(Vector3(px, 0.46, pz), Vector3(0.05, 0.80, 0.05), wood) # y[0.06,0.86]
	# 桌裙与抽屉（朝 +X 房间面，拉手 x≤0.775）
	tb.box(Vector3(0.40, 0.80, 2.68), Vector3(0.66, 0.13, 2.08), cedar) # x[0.07,0.73]
	for pz in [2.12, 3.20]:
		tb.box(Vector3(0.735, 0.80, pz), Vector3(0.016, 0.095, 0.80), oak)
		tb.ball(Vector3(0.75, 0.80, pz), Vector3(0.024, 0.024, 0.024), gold, "solid", true) # x 最右 0.762
	# 桌面 x[0.06,0.78] z[1.61,3.79]，顶 y=0.90
	tb.box(Vector3(0.42, 0.88, 2.70), Vector3(0.72, 0.04, 2.18), oak)
	# 下层置物板与叠布
	tb.box(Vector3(0.40, 0.24, 2.68), Vector3(0.58, 0.025, 1.96), wood)
	for k in 4:
		tb.box(Vector3(0.40, 0.275 + (k % 2) * 0.036, 1.95 + int(k * 0.5) * 1.30), Vector3(0.42, 0.034, 0.42), ["b83244", "efe1c4", "2c6c58", "e4ac45"][k])
	preload("res://snow_street/sewing_table.gd").arrange(tb)
	tb.finish(table_node, _make_mats(warm_s), lamps)


static func _front_wreath(fr: Builder) -> void:
	# 前墙室内侧左门间墩花环（挂在墩面 z=4.68 向内，不占门洞不碰墙）
	var wc := Vector3(2.975, 2.05, 4.645)
	fr.torus(wc, 0.30, 0.055, "1e5a44", _torus_face_z())
	for k in 6:
		var a := TAU * float(k) / 6.0
		fr.ball(wc + Vector3(0.13 * cos(a), 0.13 * sin(a), -0.02), Vector3.ONE * 0.032, "bb2c3c" if k % 2 == 0 else "e7a24b", "solid", true)
	_bow(fr, wc + Vector3(0, -0.13, -0.03), 0.55, "bb2c3c")


static func _wall_sconce_local(b: Builder, wall_p: Vector3, n_in: Vector3, warm_hex: String) -> void:
	## 室内墙面小壁灯（凸出墙面约 0.16m，挂在高处 y≥2.4 不占走道）。
	var bas := Basis(Vector3.UP, atan2(n_in.x, n_in.z))
	b.box(wall_p + n_in * 0.012, Vector3(0.08, 0.16, 0.024), "b48335", bas)
	var p := wall_p + n_in * 0.11
	b.rod(wall_p + Vector3(0, -0.04, 0), p + Vector3(0, -0.03, 0), 0.016, "e7a24b")
	b.cyl(p + Vector3(0, 0.03, 0), Vector3(0.12, 0.09, 0.12), warm_hex, 1.2, Basis.IDENTITY, "glow")
	b.cyl(p + Vector3(0, 0.085, 0), Vector3(0.13, 0.02, 0.13), "b48335")
	b.halo(wall_p + n_in * 0.15 + Vector3(0, 0.03, 0), n_in, 0.64, 0.58, "ffca72", 0.62)


static func _front_inner_window(b: Builder, x0: float, x1: float, y0: float, y1: float, z_in: float, z_out: float) -> void:
	## 室内侧前墙窗框（含通透玻璃与内窗台；窗玻璃在玻璃批次，随 Front 一起隐藏）。
	var cx := (x0 + x1) * 0.5
	var w := x1 - x0
	var zm := (z_in + z_out) * 0.5
	for sx in [x0 + 0.025, x1 - 0.025]:
		b.box(Vector3(sx, (y0 + y1) * 0.5, zm), Vector3(0.05, y1 - y0, z_out - z_in), "5b3226")
	b.box(Vector3(cx, y1 - 0.025, zm), Vector3(w, 0.05, z_out - z_in), "5b3226")
	b.box(Vector3(cx, lerpf(y0, y1, 0.80), zm), Vector3(w - 0.08, 0.03, 0.04), "5b3226")
	# 内窗台（凸出内墙面 0.11m，y 0.58..0.63）
	b.box(Vector3(cx, y0 - 0.02, z_in - 0.045), Vector3(w + 0.12, 0.05, 0.11), "c48852")
	# 玻璃
	b.quad_uv(Vector3(x0 + 0.05, y0, zm), Vector3(x1 - 0.05, y0, zm), Vector3(x1 - 0.05, y1 - 0.05, zm), Vector3(x0 + 0.05, y1 - 0.05, zm), Vector3(0, 0, -1), Color.WHITE,
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), "glass")


# ---------------------------------------------------------------------------
# 2. 卧室贴墙试衣角。镜框和挂杆留在 x[9.61,9.91]，薄地毯贴在镜前原有的地面上。
# ---------------------------------------------------------------------------

static func _build_bedroom(root: Node3D) -> void:
	var b := Builder.new(_mesh_cache)
	var zc := 6.26
	var n_dir := Vector3(-1.0, 0.0, 0.0)
	var wood := "593137"
	var cedar := "a35c39"
	var gold := "e7b657"
	var pine_cloth := "2f736a"
	var pine_cloth_alt := "28665e"
	var berry := "bb2c3c"

	# 在床脚与镜子中间铺一块椭圆毯。内圈的菱形和边上的浅色短线都是织进去的。
	var rug := Vector3(8.46, 4.095, 6.38)
	var edge := Vector2(.938, 1.24)
	for band in [[1., "803638"], [.977, "c9634d"], [.954,"843437"], [.887,"eed08d"], [.858,"24655c"], [.821,"eace98"], [.784,"e1b983"]]:
		var span := edge * float(band[0]) * 2.
		b.cyl(rug, Vector3(span.x,.006,span.y),band[1],1.,Basis.IDENTITY,"solid",84)
		rug.y+=.00084
	for j in 64:
		var a := TAU*j/64.
		var pt := Vector3(edge.x*cos(a),0.,edge.y*sin(a))
		var ax := Basis(Vector3.UP,atan2(-pt.z,pt.x))
		b.box(rug+pt*.922,Vector3(.028,.003,.022),"f5db94",ax*Basis(Vector3.UP,.785))
	for j in 12:
		var a := TAU*j/12.
		var ax := Basis(Vector3.UP,-a)
		var pt := Vector3(edge.x*cos(a),0.,edge.y*sin(a))
		for k in 4:
			b.box(rug+pt*.715+ax*Vector3(0.,0.,.036).rotated(Vector3.UP,PI*.5*k),Vector3(.024,.003,.042),"f5dcac",ax*Basis(Vector3.UP,PI*.5*k))
		b.box(rug+pt*.715,Vector3(.026,.003,.026),"a8493a",ax*Basis(Vector3.UP,.785))

	# 贴地窄织毯（x[9.62,9.80]，不碰镜座）
	b.box(Vector3(9.71, 4.108, zc), Vector3(0.18, 0.016, 1.72), berry)
	b.box(Vector3(9.71, 4.117, zc), Vector3(0.13, 0.004, 1.64), "f2e3c8")
	for k in 5:
		b.box(Vector3(9.71, 4.12, zc - 0.64 + k * 0.32), Vector3(0.11, 0.002, 0.03), "296c67")

	# 薄拱顶全身镜：外框宽 1.12（z 5.70..6.82，中心 z=6.26），前框 x=9.880、镜面 x=9.894、背板 x=9.905
	b.box(Vector3(9.864, 4.121, zc), Vector3(0.080, 0.042, 1.14), wood)
	b.box(Vector3(9.822, 4.12, zc), Vector3(0.008, 0.022, 1.10), gold)
	b.arch_glass(LocalFrame.new(Vector3(9.905, 0.0, zc), n_dir), 4.13, 5.68, 1.11, wood, "solid")
	var mf := LocalFrame.new(Vector3(9.880, 0.0, zc), n_dir)
	b.arch_frame(mf, 4.14, 4.22, 5.68, 1.12, 0.98, 0.026, 0.0, cedar, wood)
	b.arch_frame(LocalFrame.new(Vector3(9.877, 0.0, zc), n_dir), 4.215, 4.224, 5.68, 0.99, 0.982, 0.012, 0.0, gold, gold)
	b.arch_glass(LocalFrame.new(Vector3(9.894, 0.0, zc), n_dir), 4.222, 5.68, 0.984, "ffffff", "mirror")
	_bow(b, Vector3(9.868, 6.235, zc), 0.62, berry, Basis(Vector3(0, 1, 0), -PI * 0.5))

	# 框上沿暖珠小灯串
	for k in 9:
		var a := PI - float(k) * PI / 8.0
		var r := 0.535
		b.ball(Vector3(9.868, 5.68 + r * sin(a), zc + r * cos(a)), Vector3.ONE * 0.022, "ffe19a" if k % 2 == 0 else "fff3d2", "glow", true)

	# 三头暖光梳妆灯（y<6.48，x>=9.75）
	b.box(Vector3(9.892, 6.40, zc), Vector3(0.024, 0.10, 0.52), "b48335")
	b.rod(Vector3(9.882, 6.40, zc - 0.28), Vector3(9.882, 6.40, zc + 0.28), 0.022, gold)
	for dz: float in [-0.20, 0.0, 0.20]:
		var zz := zc + dz
		b.rod(Vector3(9.882, 6.40, zz), Vector3(9.835, 6.40, zz), 0.014, gold)
		b.ball(Vector3(9.815, 6.385, zz), Vector3(0.068, 0.068, 0.068), "ffe4a8", "glow")
		b.halo(Vector3(9.768, 6.385, zz), n_dir, 0.43, 0.39, "ffcf7a", 0.57)

	# ---- 右侧：帘（z 6.96..7.39 内）----
	b.rod(Vector3(9.83, 6.42, 6.88), Vector3(9.83, 6.42, 7.35), 0.018, gold)
	b.ball(Vector3(9.83, 6.42, 7.366), Vector3.ONE * 0.036, gold, "solid", true)
	b.rod(Vector3(9.83, 6.42, 7.33), Vector3(9.905, 6.42, 7.33), 0.014, "b48335")
	b.rod(Vector3(9.83, 6.42, 6.92), Vector3(9.905, 6.42, 6.92), 0.014, "b48335")
	for k in 6:
		b.torus(Vector3(9.83, 6.42, 7.01 + k * 0.062), 0.05, 0.008, gold, Basis(Vector3(1, 0, 0), PI * 0.5))
	for k in 7:
		var t := float(k) / 6.0
		var col := pine_cloth if k % 2 == 0 else pine_cloth_alt
		b.ball(Vector3(9.80 + (0.022 if k % 2 else -0.012), 5.735, lerpf(7.00, 7.335, t)), Vector3(0.074, 1.32, 0.066), col)
		b.ball(Vector3(9.815, 5.03, lerpf(7.10, 7.325, t)), Vector3(0.072, 0.24, 0.056), col)
		b.ball(Vector3(9.80 + (0.02 if k % 2 else -0.01), 4.55, lerpf(7.03, 7.325, t)), Vector3(0.074, 0.86, 0.065), col)
	b.cyl(Vector3(9.81, 5.03, 7.212), Vector3(0.116, 0.062, 0.26), berry)
	b.ball(Vector3(9.748, 5.03, 7.212), Vector3(0.028, 0.036, 0.036), gold, "solid", true)
	b.box(Vector3(9.752, 4.93, 7.20), Vector3(0.016, 0.14, 0.032), berry, Basis(Vector3(0, 0, 1), 0.1))
	b.box(Vector3(9.752, 4.935, 7.228), Vector3(0.016, 0.13, 0.03), "9f2433", Basis(Vector3(0, 0, 1), -0.08))

	# ---- 左侧：挂衣杆 + 衣架开衫 + 贝雷帽 ----
	b.rod(Vector3(9.86, 5.98, 5.14), Vector3(9.86, 5.98, 5.58), 0.018, gold)
	for zz: float in [5.15, 5.57]:
		b.rod(Vector3(9.86, 5.98, zz), Vector3(9.905, 5.98, zz), 0.014, "b48335")
	b.torus(Vector3(9.86, 5.985, 5.36), 0.048, 0.008, gold, Basis(Vector3(0, 0, 1), PI * 0.5))
	b.rod(Vector3(9.86, 5.94, 5.36), Vector3(9.86, 5.86, 5.18), 0.016, "c48852")
	b.rod(Vector3(9.86, 5.94, 5.36), Vector3(9.86, 5.86, 5.54), 0.016, "c48852")
	b.rod(Vector3(9.86, 5.86, 5.18), Vector3(9.86, 5.86, 5.54), 0.012, "c48852")
	b.cyl(Vector3(9.845, 5.47, 5.36), Vector3(0.11, 0.70, 0.38), "e6cfa6", 0.88)
	b.torus(Vector3(9.845, 5.82, 5.36), 0.12, 0.028, "d9be93")
	b.rod(Vector3(9.845, 5.78, 5.20), Vector3(9.84, 5.21, 5.18), 0.068, "e6cfa6")
	b.rod(Vector3(9.845, 5.78, 5.52), Vector3(9.84, 5.21, 5.535), 0.068, "e6cfa6")
	b.rod(Vector3(9.84, 5.245, 5.183), Vector3(9.84, 5.195, 5.18), 0.073, berry)
	b.rod(Vector3(9.84, 5.245, 5.532), Vector3(9.84, 5.195, 5.535), 0.073, berry)
	b.box(Vector3(9.789, 5.47, 5.36), Vector3(0.012, 0.62, 0.024), berry)
	for k in 4:
		b.ball(Vector3(9.78, 5.70 - k * 0.14, 5.36), Vector3(0.012, 0.018, 0.018), gold, "solid", true)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(9.788, 5.30, 5.36 + s * 0.08), Vector3(0.012, 0.07, 0.058), "d9be93")
		b.box(Vector3(9.783, 5.335, 5.36 + s * 0.08), Vector3(0.012, 0.018, 0.06), berry)
	b.rod(Vector3(9.90, 6.24, 5.34), Vector3(9.855, 6.24, 5.34), 0.012, gold)
	b.ball(Vector3(9.86, 6.17, 5.34), Vector3(0.065, 0.14, 0.17), berry)
	b.ball(Vector3(9.86, 6.25, 5.34), Vector3(0.02, 0.028, 0.02), wood, "solid", true)

	b.finish(root, _make_mats(0.85), [
		Vector4(9.815, 6.385, zc, 1.05),
		Vector4(9.80, 5.60, zc, 1.40),
		Vector4(9.86, 5.98, 5.36, 0.70),
		Vector4(9.85, 5.10, 7.20, 0.75),
	])


# ---------------------------------------------------------------------------
# 3. 近景演出背景 backdrop
# ---------------------------------------------------------------------------

static func _wall_z(x: float) -> float:
	## 半圈墙（圆心 (0,0.8)，半径 5.2）在给定 x 处的墙内表面 z。
	return 0.8 - sqrt(maxf(0.1, 5.2 * 5.2 - x * x))


static func _arch_window(b: Builder, a_deg: float, warm_pane: bool, with_home_drapes: bool, small_high := false) -> void:
	var r := 5.2
	var a := deg_to_rad(a_deg)
	var pw := Vector3(r * sin(a), 0.0, 0.8 - r * cos(a))
	var n_in := Vector3(-sin(a), 0.0, cos(a))
	var y_base := 1.36 if not small_high else 2.66
	var ys := 2.40 if not small_high else 3.14
	var w_out := 0.98 if not small_high else 0.82
	var w_in := w_out - 0.18
	var f := LocalFrame.new(pw + n_in * 0.06, n_in)
	b.arch_frame(f, y_base, y_base + 0.08, ys, w_out, w_in, 0.05, 0.0, "6a3b28", "4a2a20")
	var pf := LocalFrame.new(pw + n_in * 0.042, n_in)
	b.arch_glass(pf, y_base + 0.08, ys, w_in + 0.005, "ffd894" if warm_pane else "d7e9f8", "glow")
	var mid_y := (y_base + 0.08 + ys) * 0.5
	b.box(f.p(0.0, mid_y, 0.012), Vector3(0.028, ys - y_base - 0.06, 0.024), "5b3226")
	b.box(f.p(0.0, lerpf(y_base, ys, 0.42), 0.012), Vector3(w_in, 0.028, 0.024), "5b3226")
	b.box(f.p(0.0, lerpf(y_base, ys, 0.76), 0.012), Vector3(w_in * 0.86, 0.024, 0.024), "5b3226")
	# 窗台（沿局部 z 外挑，靠墙内表面曲率均在墙面内侧）
	b.box(f.p(0.0, y_base - 0.02, 0.04), Vector3(w_out + 0.14, 0.055, 0.15), "8a5034")
	if warm_pane:
		b.box(f.p(0.0, y_base + 0.018, 0.05), Vector3(w_out + 0.10, 0.024, 0.12), "f4f8ff")
	else:
		b.ball(f.p(-w_out * 0.3, y_base + 0.08, 0.06), Vector3(0.11, 0.13, 0.11), "23664f")
		b.cyl(f.p(-w_out * 0.3, y_base + 0.03, 0.06), Vector3(0.09, 0.07, 0.09), "bc6245", 0.78)
		if small_high:
			b.box(f.p(0.0, y_base + 0.028, 0.05), Vector3(w_out + 0.08, 0.02, 0.12), "f4f8ff")
	if with_home_drapes:
		# 松绿窗帘配红束带（对称挂杆沿弧墙切线，端头用杆端圆头贴合弧墙内侧）
		b.rod(f.p(-0.62, 3.64 if small_high else 3.12, 0.08), f.p(0.62, 3.64 if small_high else 3.12, 0.08), 0.022, "e7a24b")
		var rod_y := 3.64 if small_high else 3.12
		var drape_top := rod_y - 0.03
		var drape_bot := y_base - 0.06
		var drape_h := drape_top - drape_bot
		for side: float in [-1.0, 1.0]:
			for k in 3:
				var xx := side * (w_out * 0.5 + 0.03 + k * 0.056)
				b.ball(f.p(xx, (drape_top + drape_bot) * 0.5, 0.08), Vector3(0.07, drape_h, 0.07), "296c67" if k % 2 == 0 else "235d58")
			b.cyl(f.p(side * (w_out * 0.5 + 0.09), drape_bot + drape_h * 0.38, 0.08), Vector3(0.22, 0.045, 0.09), "bb2c3c", 1.0, Basis(Quaternion(Vector3.UP, f.u)))
		b.box(f.p(0.0, rod_y - 0.05, 0.07), Vector3(1.26, 0.11, 0.08), "296c67")
		b.box(f.p(0.0, rod_y - 0.105, 0.075), Vector3(1.24, 0.018, 0.085), "e7a24b")
		# 杆端支架连回墙面（沿 -n_in 回到墙内表面）
		for s: float in [-1.0, 1.0]:
			b.rod(f.p(s * 0.58, rod_y, 0.0), f.p(s * 0.58, rod_y, 0.08), 0.014, "b48335")


static func _wall_sconce(b: Builder, a_deg: float, y_c: float, shade_hex: String) -> Vector4:
	var r := 5.2
	var a := deg_to_rad(a_deg)
	var pw := Vector3(r * sin(a), 0.0, 0.8 - r * cos(a))
	var n_in := Vector3(-sin(a), 0.0, cos(a))
	var f := LocalFrame.new(pw, n_in)
	b.cyl(f.p(0.0, y_c, 0.025), Vector3(0.13, 0.025, 0.13), "b48335", 1.0, Basis(Quaternion(Vector3.UP, n_in)))
	b.rod(f.p(0.0, y_c - 0.03, 0.03), f.p(0.0, y_c - 0.08, 0.17), 0.02, "e7a24b")
	b.cyl(f.p(0.0, y_c - 0.06, 0.18), Vector3(0.14, 0.05, 0.14), "e7a24b", 0.62)
	b.cyl(f.p(0.0, y_c - 0.01, 0.18), Vector3(0.16, 0.07, 0.16), shade_hex, 0.72, Basis.IDENTITY, "glow")
	b.ball(f.p(0.0, y_c + 0.06, 0.18), Vector3.ONE * 0.08, "ffe7ad", "glow")
	b.halo(f.p(0.0, y_c + 0.02, 0.25), n_in, 0.30, 0.30, "ffc46b", 0.46)
	var lv := f.p(0.0, y_c + 0.03, 0.24)
	return Vector4(lv.x, lv.y, lv.z, 2.5)


static func _floor_lamp(b: Builder, pos: Vector3, shop: bool) -> Vector4:
	b.cyl(pos + Vector3(0, 0.025, 0), Vector3(0.34, 0.05, 0.34), "593127", 0.88)
	b.cyl(pos + Vector3(0, 0.065, 0), Vector3(0.20, 0.04, 0.20), "e7a24b", 0.75)
	b.rod(pos + Vector3(0, 0.07, 0), pos + Vector3(0, 1.42, 0), 0.028, "d9a44e")
	b.ball(pos + Vector3(0, 1.42, 0), Vector3.ONE * 0.055, "e7b657", "solid", true)
	if shop:
		b.cyl(pos + Vector3(0, 1.49, 0), Vector3(0.44, 0.22, 0.44), "1e5a48", 0.56)
		b.torus(pos + Vector3(0, 1.385, 0), 0.44, 0.022, "e7a24b")
		b.cyl(pos + Vector3(0, 1.395, 0), Vector3(0.38, 0.02, 0.38), "ffe09c", 1.0, Basis.IDENTITY, "glow")
		b.halo(pos + Vector3(0, 1.36, 0.03), Vector3(0, 0, 1), 0.36, 0.30, "ffc76b", 0.40)
		var lp := pos + Vector3(0, 1.35, 0.05)
		return Vector4(lp.x, lp.y, lp.z, 2.35)
	b.cyl(pos + Vector3(0, 1.52, 0), Vector3(0.48, 0.32, 0.48), "f8e7c6", 0.64, Basis.IDENTITY, "glow")
	b.torus(pos + Vector3(0, 1.365, 0), 0.48, 0.018, "d9a44e")
	b.torus(pos + Vector3(0, 1.68, 0), 0.31, 0.016, "d9a44e")
	b.halo(pos + Vector3(0, 1.46, 0.04), Vector3(0, 0, 1), 0.42, 0.36, "ffd07a", 0.45)
	var lp2 := pos + Vector3(0, 1.36, 0.06)
	return Vector4(lp2.x, lp2.y, lp2.z, 2.4)


static func _build_backdrop(root: Node3D, shop: bool) -> void:
	var b := Builder.new(_mesh_cache)
	var wall_hex := "f1dec2" if shop else "f5dab1"
	var wainscot_hex := "9d5c39" if shop else "ad6d45"
	var wood := "5b3226" if shop else "593137"
	var gold := "e7b657" if shop else "e7a24b"
	var berry := "b83244" if shop else "bb2c3c"

	# 1) 木地板（全部低于 y=0，人物脚底 y=0 不穿插）
	b.box(Vector3(0.0, -0.035, 0.4), Vector3(15.0, 0.05, 15.0), "5a3b2c")
	for k in 44:
		var zz := -6.6 + k * 0.32
		var col := ("b98558" if k % 2 == 0 else "ad7a50") if shop else ("cf9c6b" if k % 2 == 0 else "c49061")
		b.box(Vector3(0.0, -0.005, zz), Vector3(14.8, 0.008, 0.305), col)

	# 2) 半圈内景（圆心 (0,0.8)，半径 5.2，弧跨 -116..116 度）+ 顶盖封盘，镜头内绝无穿帮
	b.curved_strip(5.2, -0.02, 5.25, -116.0, 116.0, 64, wall_hex)
	for i in 64:
		var a0 := TAU * float(i) / 64.0
		var a1 := TAU * float(i + 1) / 64.0
		var pc := Vector3(0.0, 5.24, 0.8)
		var p0 := Vector3(5.8 * cos(a0), 5.24, 0.8 + 5.8 * sin(a0))
		var p1 := Vector3(5.8 * cos(a1), 5.24, 0.8 + 5.8 * sin(a1))
		b.tri_auto(pc, p0, p1, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Color("e8d5b7" if shop else "efd9b6"))
	b.curved_strip(5.175, 0.0, 1.22, -116.0, 116.0, 64, wainscot_hex)
	b.curved_strip(5.15, 0.0, 0.14, -116.0, 116.0, 64, wood)
	b.curved_strip(5.13, 1.21, 1.28, -116.0, 116.0, 64, "d9a45c" if shop else "c98b52")
	b.curved_strip(5.18, 3.90, 3.95, -116.0, 116.0, 64, "d9b98c")
	for k in range(33):
		var a := deg_to_rad(-96.0 + k * 5.6)
		if absf(a) < deg_to_rad(9.0):
			continue
		b.box(Vector3(5.15 * sin(a), 0.66, 0.8 - 5.15 * cos(a)), Vector3(0.042, 1.04, 0.03), wood, Basis(Vector3.UP, a))

	# 3) 软毯
	if shop:
		b.plush_rug(Vector3(-0.10, 0.0, -0.50), 2.35, 2.42, [
			[0.0, 1.00, "efe2c6", 0.0],
			[1.00, 1.06, "b83244", 0.0015],
			[1.06, 1.11, "f7ecd6", 0.0025],
			[1.11, 1.18, "22604f", 0.0035],
			[1.18, 1.23, "e4b558", 0.0045],
		], "b83244")
	else:
		b.plush_rug(Vector3(-0.08, 0.0, -0.52), 2.28, 2.36, [
			[0.0, 1.00, "f5e6cb", 0.0],
			[1.00, 1.07, "bb2c3c", 0.0015],
			[1.07, 1.12, "ffebc8", 0.0025],
			[1.12, 1.19, "296c67", 0.0035],
			[1.19, 1.24, "e7a24b", 0.0045],
		], "bb2c3c")

	# 4) 两款各自的墙面主景（全部高过或让开人物头部投影，且避开右侧 25% UI）
	var lamp0: Vector4
	var lamp1: Vector4
	if shop:
		# 一扇暖光橱窗挂在衣架后上方（s_left 约 9%..23%），镜面背后留干净奶油墙
		_arch_window(b, -34.0, true, false)
		lamp0 = _wall_sconce(b, -26.5, 3.22, "ffd994")
		lamp1 = _wall_sconce(b, 15.0, 3.12, "ffd994")
		# 高位店招：板宽贴合 5 字中文，z 前 -4.155、背 -4.225，端头以木垫块贴到弧墙精确位置
		var pz_back := -4.225
		for bx: float in [-0.68, 0.0, 0.68]:
			var wz := _wall_z(bx)
			b.box(Vector3(bx, 3.18, (pz_back + wz) * 0.5), Vector3(0.10, 0.20, maxf(wz - pz_back, 0.02)), wood)
		b.box(Vector3(0.0, 3.18, -4.19), Vector3(1.62, 0.48, 0.07), wood)
		b.box(Vector3(0.0, 3.18, -4.152), Vector3(1.54, 0.40, 0.012), gold)
		b.box(Vector3(0.0, 3.18, -4.144), Vector3(1.44, 0.32, 0.012), "1e5547")
		_add_sign(root, SIGN_TEXT, Vector3(0.0, 3.18, -4.134), 0.0, 1.26, 0.27, "ffe9b0", "2c1a12", 68)
		_holly(b, Vector3(-0.80, 3.41, -4.15), 0.90)
		_holly(b, Vector3(0.80, 3.41, -4.15), 0.90)
	else:
		# 家中：后墙高拱窗（窗台下沿 y=2.66，人物耳尖上方留足空隙）配松绿窗帘，两侧高位铜壁灯
		_arch_window(b, 0.0, false, true, true)
		lamp0 = _wall_sconce(b, -17.5, 3.22, "ffe4ad")
		lamp1 = _wall_sconce(b, 17.5, 3.22, "ffe4ad")
		for aa: float in [-17.5, 17.5]:
			var a := deg_to_rad(aa)
			var p := Vector3(5.10 * sin(a), 3.50, 0.8 - 5.10 * cos(a))
			_holly(b, p, 0.85, Basis(Vector3.UP, a))

	# 5) 右侧落地灯（s_left 约 67%..73%，完全避开最右 25% UI）
	var lamp2 := _floor_lamp(b, Vector3(1.85, 0.0, -3.65), shop)

	# 6) 左侧衣架与衣物
	if shop:
		var rf := LocalFrame.new(Vector3(-2.66, 0.0, -2.48), Vector3(0.12, 0.0, 0.99))
		b.rod(rf.p(-0.64, 0.04, -0.22), rf.p(-0.64, 0.04, 0.22), 0.036, wood)
		b.rod(rf.p(0.64, 0.04, -0.22), rf.p(0.64, 0.04, 0.22), 0.036, wood)
		b.rod(rf.p(-0.64, 0.05, 0.0), rf.p(-0.64, 2.12, 0.0), 0.036, gold)
		b.rod(rf.p(0.64, 0.05, 0.0), rf.p(0.64, 2.12, 0.0), 0.036, gold)
		b.rod(rf.p(-0.69, 2.12, 0.0), rf.p(0.69, 2.12, 0.0), 0.03, gold)
		b.ball(rf.p(-0.70, 2.12, 0.0), Vector3.ONE * 0.05, gold, "solid", true)
		b.ball(rf.p(0.70, 2.12, 0.0), Vector3.ONE * 0.05, gold, "solid", true)
		b.rod(rf.p(-0.64, 0.16, 0.0), rf.p(0.64, 0.16, 0.0), 0.024, wood)
		_coat(b, rf, -0.33, 2.12, -0.01, 0)
		_coat(b, rf, 0.02, 2.12, 0.012, 1)
		_coat(b, rf, 0.37, 2.12, -0.005, 2)
		# 衣杆两端挂松枝小彩球（节庆细节，不占杆中央）
		b.ball(rf.p(-0.58, 2.10, 0.02), Vector3.ONE * 0.045, berry, "solid", true)
		b.ball(rf.p(0.58, 2.10, 0.02), Vector3.ONE * 0.045, gold, "solid", true)
	else:
		var rf2 := LocalFrame.new(Vector3(-2.62, 0.0, -2.28), Vector3(0.14, 0.0, 0.99))
		for sx: float in [-0.55, 0.55]:
			b.rod(rf2.p(sx - 0.07, 0.0, -0.20), rf2.p(sx, 1.98, 0.0), 0.04, "a35c39")
			b.rod(rf2.p(sx + 0.07, 0.0, 0.20), rf2.p(sx, 1.98, 0.0), 0.04, "a35c39")
		b.rod(rf2.p(-0.62, 1.98, 0.0), rf2.p(0.62, 1.98, 0.0), 0.034, "c48852")
		b.rod(rf2.p(-0.56, 0.22, -0.13), rf2.p(0.56, 0.22, -0.13), 0.024, "a35c39")
		_home_top(b, rf2, -0.28, 1.98, -0.005, "efe1c4", "bb2c3c")
		_home_top(b, rf2, 0.02, 1.98, 0.015, "c53b47", "ffebc8")
		_home_top(b, rf2, 0.31, 1.98, -0.008, "2b6e60", "e7a24b")
		_santa_hat(b, rf2.p(0.58, 2.0, 0.04))
		# 杆上绕一串小暖灯（节庆暖光）
		for k in 9:
			var xx := -0.52 + k * 0.13
			b.ball(rf2.p(xx, 1.955 - 0.025 * sin(k * 1.2), 0.035), Vector3.ONE * 0.028, "ffd984" if k % 2 == 0 else "ff8b6b", "glow", true)

	# 7) 试衣立镜
	if shop:
		_cheval_mirror(b, Vector3(-1.28, 0.0, -1.72), Vector3(0.28, 0.0, 0.96), wood, gold, 0.96, 0.82, 1.86, true)
	else:
		_cheval_mirror(b, Vector3(-1.28, 0.0, -1.62), Vector3(0.25, 0.0, 0.97), "a35c39", "ffebc8", 0.94, 0.80, 1.82, false)

	# 8) 低圆脚凳（位于镜右缘与人物左腿间空档，高于底部 UI）
	var stool_p := Vector3(-0.74, 0.0, -3.08)
	for k in 4:
		var a := TAU * float(k) / 4.0 + 0.78
		b.rod(stool_p + Vector3(0.13 * cos(a), 0.37, 0.13 * sin(a)), stool_p + Vector3(0.19 * cos(a), 0.0, 0.19 * sin(a)), 0.034, wood)
	b.cyl(stool_p + Vector3(0, 0.42, 0), Vector3(0.42, 0.11, 0.42), berry, 0.94)
	b.torus(stool_p + Vector3(0, 0.37, 0), 0.42, 0.022, gold)
	b.ball(stool_p + Vector3(0, 0.478, 0), Vector3(0.035, 0.012, 0.035), gold, "solid", true)
	if shop:
		b.box(stool_p + Vector3(0.12, 0.478, 0.06), Vector3(0.12, 0.006, 0.032), "f2cc62", Basis(Vector3.UP, 0.3))
		b.box(stool_p + Vector3(0.19, 0.41, 0.075), Vector3(0.006, 0.13, 0.032), "f2cc62")

	b.finish(root, _make_mats(1.0), [lamp0, lamp1, lamp2, Vector4(0.0, 3.1, -4.0, 2.2)])
