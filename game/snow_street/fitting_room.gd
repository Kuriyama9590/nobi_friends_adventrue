extends RefCounted
## 圣诞小屋街面「口袋裁缝铺」、卧室贴墙试衣角与近景试衣演出背景。
## 造型来自 tailor.blend，文字、玻璃和镜中人物在游戏里绑定。
## 合批：每个容器按 实体 / 发光 / 镜面 / 暖晕 最多 4 个 MeshInstance3D，加必要的 Label3D 门牌。

const SIGN_TEXT := "口袋裁缝铺"
const Display=preload("res://snow_street/tailor_display.gd")
const STREET_NODE_NAME := "TailorStreetShop"
const INTERIOR_NODE_NAME := "TailorShopInterior"
const BEDROOM_NODE_NAME := "BedroomFittingCorner"
const BACKDROP_NODE_NAME := "FittingBackdrop"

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
		var paints := _make_mats(0.95)
		var door := _make_mats(1.0)
		Display.apply_light(door, "铺门")
		paints["door_solid"] = door["solid"]
		paints["door_glass"] = door["glass"]
		paints["base_trim"] = Display.Library.swatch({}, "7e6653")
		Display.mount(s_root, "口袋裁缝铺门面", paints)
		_add_sign(s_root, SIGN_TEXT, Vector3(0.0, 2.93, 2.066), 0.0, 2.10, 0.40, "ffeab4", "26170f", 84)
		out["street"] = s_root
	if bedroom != null and is_instance_valid(bedroom):
		var b_root := _fresh_child(bedroom, BEDROOM_NODE_NAME)
		Display.mount(b_root, "卧室试衣角", _make_mats(0.85))
		out["bedroom"] = b_root
	return out


static func shop_interior(parent: Node3D) -> Node3D:
	## 生成可走动的裁缝店室内环境（局部 x[0,6.60] z[0,4.68]，地板上表面 y=0.06），返回容器 Node3D。
	## 父节点保持零位移旋转；对同一 parent 重复调用会替换旧实例。
	var node := _fresh_child(parent, INTERIOR_NODE_NAME)
	if node != null:
		Display.mount(node, "裁缝铺室内", _make_mats(1.15))
	return node


static func backdrop(root: Node3D, shop: bool) -> Node3D:
	## 在 root 的局部原点生成近景试衣背景（shop=true 店内试衣台，false 家中试衣间）。
	## 人物位于局部 (0,0,0) 朝 +Z，高约 1.9；相机 (0,1.4,4.8) 看 (0,1.15,0) fov36。
	## 返回创建的背景容器 Node3D；对同一 root 重复调用会替换旧背景。
	var node := _fresh_child(root, BACKDROP_NODE_NAME)
	if node != null:
		Display.mount(node, "店内试衣背景" if shop else "家中试衣背景", _make_mats(1.0))
		if shop:
			_add_sign(node, SIGN_TEXT, Vector3(0.0, 3.18, -4.134), 0.0, 1.26, 0.27, "ffe9b0", "2c1a12", 68)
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
		f.fallbacks = [preload("res://snow_street/diary/ChillRoundF.res"), preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")]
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
