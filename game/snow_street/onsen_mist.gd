extends RefCounted
## 室外温泉水面晨雾式暖白水汽：三片极淡的软边对流雾缕，局部 X 沿镜头横向，Y 向上，+Z 朝镜头。
## 全部动画只由 paint 传入的 seconds 驱动，不用 TIME、异步节点或信号监听。

const NODE_NAME := "OnsenMist"
const QUAD_H := 0.64
# [局部位置, 面片宽, 绕 Y 微偏角, 浓度权重, 种子偏移]；中间一缕最淡，保持中心稀薄与横向通透。
const WISPS := [
	[Vector3(-0.88, 0.32, 0.04), 1.24, -0.10, 1.00, 1.7],
	[Vector3(0.24, 0.32, -0.08), 1.05, 0.06, 0.40, 5.3],
	[Vector3(0.90, 0.32, 0.02), 1.26, 0.12, 0.95, 9.1],
]

const MIST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float u_time = 0.0;
uniform float u_reduced = 0.0;
uniform float u_alpha = 0.125;
uniform float u_weight = 1.0;
uniform float u_seed = 0.0;
uniform vec3 u_tint_base : source_color = vec3(1.0, 0.91, 0.80);
uniform vec3 u_tint_top : source_color = vec3(0.96, 0.96, 0.98);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	// reduced 时冻结在干净、稀疏的一帧；正常态用两组不可通约慢速相位避免明显循环。
	float t = mix(u_time, 11.3, u_reduced);
	float y = UV.y;
	float sway = 0.075 * sin(y * 3.1 - t * 0.17 + u_seed)
		+ 0.045 * sin(y * 6.3 - t * 0.11 + u_seed * 1.7);
	float curl = 0.14 * sin(y * 4.7 - t * 0.13 + u_seed * 0.6) * (0.3 + y);
	vec2 p = vec2((UV.x - 0.5 + sway + curl) * 3.4, y * 2.3 - t * 0.071 + u_seed);
	float n = 0.64 * vnoise(p) + 0.36 * vnoise(p * 2.13 + vec2(4.2, -t * 0.023));
	// 底部窄、向上舒展的热对流柱，越往上越淡。
	float width_scale = mix(3.9, 2.0, y);
	float dx = (UV.x - 0.5 - sway - curl * 0.7) * width_scale;
	float plume = exp(-dx * dx);
	float edge = smoothstep(0.0, 0.26, UV.x) * smoothstep(1.0, 0.74, UV.x);
	float height_env = smoothstep(0.0, 0.11, y) * pow(max(1.0 - y, 0.0), 1.55);
	float filament = smoothstep(0.27, 0.86, n);
	float a = plume * edge * height_env * filament * u_alpha * u_weight;
	a *= mix(1.0, 0.60, u_reduced);
	ALBEDO = mix(u_tint_base, u_tint_top, smoothstep(0.05, 0.85, y));
	ALPHA = clamp(a, 0.0, 0.18);
}
"""

static func paint(root: Node3D, seconds: float, reduced: bool) -> void:
	if root == null or not is_instance_valid(root):
		return
	var box := root.get_node_or_null(NODE_NAME) as Node3D
	if box == null or box.get_child_count() != WISPS.size() or not _valid_children(box):
		if box != null:
			box.free()
		box = _build(root)
	var flag := 1.0 if reduced else 0.0
	for child in box.get_children():
		var mi := child as MeshInstance3D
		if mi == null:
			continue
		mi.visible = true
		var mat := mi.material_override as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("u_time", seconds)
			mat.set_shader_parameter("u_reduced", flag)

static func _valid_children(box: Node3D) -> bool:
	for child in box.get_children():
		var mi := child as MeshInstance3D
		if mi == null or not (mi.material_override is ShaderMaterial):
			return false
	return true

static func _build(root: Node3D) -> Node3D:
	var box := Node3D.new()
	box.name = NODE_NAME
	root.add_child(box)
	var shader := Shader.new()
	shader.code = MIST_SHADER
	for spec in WISPS:
		var quad := QuadMesh.new()
		quad.size = Vector2(spec[1], QUAD_H)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.position = spec[0]
		mi.rotation.y = spec[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("u_weight", spec[3])
		mat.set_shader_parameter("u_seed", spec[4])
		mi.material_override = mat
		box.add_child(mi)
	return box
