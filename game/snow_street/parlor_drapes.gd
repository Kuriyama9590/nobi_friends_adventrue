extends Node3D
## 客厅北墙 Wall1N 落地窗内层冬日亚麻帘（纯模型与材质，无碰撞、不改房屋结构与游戏逻辑）。
## 挂接：作为 Wall1N 的子节点且自身变换保持恒等（Wall1N 本地坐标与世界坐标一致）。
## 玻璃中心 (6, 1.79, .056)，宽 6、高 2.68；落地地面 y=.52。
## 本层帘身位于玻璃/窗梃（前缘约 z=.075）与酒红绑带外帘（后缘约 z=.24）之间，z 约在 .11~.19 内。
## 不重复酒红外帘、金色绑带、上沿圣诞灯与花环，也不另加挂杆；帘顶布袢带收在木楣下沿（y≈3.05）之下。
## 接口：
##   setup()                生成左右两幅内帘网格与材质（幂等，重复调用不叠建）。
##   set_open(amount:float) 0=只留中央约 0.4m 窄缝；1=全开并收成两侧帘堆（收在酒红外帘后方两侧）。
##   set_dusk(value:float)  可选：同步场景 dusk（0 白天，1 夜晚），调节暖透光与室内灯照，夜晚保持柔和。
##                         未调用时默认 dusk=0.5 的均衡暖奶油亮度。

const WINDOW_CENTER_X: float = 6.0
const TOP_Y: float = 3.038
const BOTTOM_Y: float = 0.536
const CLOTH_H: float = TOP_Y - BOTTOM_Y # 2.502m
const CLOSED_HALF_SPAN: float = 3.12 # 帘外缘 |x-6|=3.12，即左 x=2.88、右 x=9.12（微压外框并藏入红外帘后）
const CLOSED_INNER_R: float = 0.20 # 0 时内缘距中线 0.20m，两内缘合成约 0.40m 窄缝
const OPEN_INNER_R: float = 2.58 # 1 时内缘在 |x-6|=2.58（左 3.42、右 8.58），帘堆收进红外帘背后两侧
const REST_SPAN: float = CLOSED_HALF_SPAN - CLOSED_INNER_R # 2.92m 单幅闭合料幅宽（图案随布收拢）

var _open: float = 0.0
var _dusk: float = 0.5
var _built: bool = false
var _materials: Array[ShaderMaterial] = []


func setup(small_window := false) -> void:
	if _built:
		return
	_built = true
	var shader := Shader.new()
	shader.code = SHADER_CODE
	var cols := 64 if small_window else 140
	var rows := 12 if small_window else 40
	_left_right_build("InnerSheerL", -1.0, shader, cols, rows)
	_left_right_build("InnerSheerR", 1.0, shader, cols, rows)
	set_open(_open)
	set_dusk(_dusk)


# 同开度的小窗共用网格和材质，不为每面墙重复生成顶点。
func another_pair() -> Node3D:
	var pair := Node3D.new()
	for panel: MeshInstance3D in get_children():
		var copy := MeshInstance3D.new()
		copy.name = panel.name
		copy.mesh = panel.mesh
		copy.material_override = panel.material_override
		copy.cast_shadow = panel.cast_shadow
		copy.custom_aabb = panel.custom_aabb
		pair.add_child(copy)
	return pair

func set_open(amount: float) -> void:
	if is_nan(amount):
		return
	if is_equal_approx(_open, amount):return
	_open = clampf(amount, 0.0, 1.0)
	for m in _materials:
		m.set_shader_parameter("open_amount", _open)


func set_dusk(value: float) -> void:
	if is_nan(value):
		return
	if is_equal_approx(_dusk, value):return
	_dusk = clampf(value, 0.0, 1.0)
	for m in _materials:
		m.set_shader_parameter("dusk", _dusk)


func _left_right_build(node_name: String, side_sign: float, shader: Shader, cols: int, rows: int) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	var stride: int = cols + 1
	verts.resize(stride * (rows + 1))
	normals.resize(stride * (rows + 1))
	uvs.resize(stride * (rows + 1))
	uv2s.resize(stride * (rows + 1))
	indices.resize(cols * rows * 6)
	for j in range(rows + 1):
		var v: float = float(j) / float(rows)
		for i in range(cols + 1):
			var u: float = float(i) / float(cols)
			var k: int = j * stride + i
			# 静态顶点仅占位，真实位置与法线由 vertex shader 按 UV2=(u,v) 参数计算。
			verts[k] = Vector3(u, v, 0.0)
			normals[k] = Vector3(0.0, 0.0, 1.0)
			uvs[k] = Vector2(u * REST_SPAN, v * CLOTH_H)
			uv2s[k] = Vector2(u, v)
	var t: int = 0
	for j in range(rows):
		for i in range(cols):
			var a: int = j * stride + i
			var b: int = a + 1
			var c: int = a + stride
			var d: int = c + 1
			# cull_disabled 双面可见，法线显式朝 +Z；此处采用常规四边形索引。
			indices[t] = a
			indices[t + 1] = b
			indices[t + 2] = c
			indices[t + 3] = b
			indices[t + 4] = d
			indices[t + 5] = c
			t += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("side_sign", side_sign)
	mat.set_shader_parameter("pleats", 8.0 if cols < 100 else 14.0)
	mat.set_shader_parameter("open_amount", _open)
	mat.set_shader_parameter("dusk", _dusk)
	var part := MeshInstance3D.new()
	part.name = node_name
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 顶点在 GPU 端移动，使用覆盖两种开度与褶深的固定包围盒。
	part.custom_aabb = AABB(Vector3(2.72, 0.50, 0.095), Vector3(6.56, 2.56, 0.10))
	add_child(part)
	_materials.append(mat)


const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform float open_amount : hint_range(0.0, 1.0) = 0.0;
uniform float dusk : hint_range(0.0, 1.0) = 0.5;
uniform float side_sign = -1.0; // -1 左幅，+1 右幅
uniform vec4 cream_color = vec4(0.950, 0.902, 0.812, 1.0);
uniform vec4 gold_color = vec4(0.760, 0.635, 0.425, 1.0);
uniform vec4 star_color = vec4(0.845, 0.755, 0.575, 1.0);

const float TAU_C = 6.28318530718;
const float CLOTH_H_C = 2.502;
const float TOP_Y_C = 3.038;
const float REST_W_C = 2.92;
uniform float pleats = 14.0;

varying vec3 world_nrm;
varying vec3 world_pos;
varying float fold_cavity;

// st = (u, v)：u=0 外缘、u=1 内侧开缝缘；v=0 帘顶、v=1 下摆。返回 (x, y, z, 褶脊透光度)。
vec4 drape_sample(vec2 st) {
	float u = st.x;
	float v = st.y;
	float o = clamp(open_amount, 0.0, 1.0);
	float inner_r = mix(0.20, 2.58, o);
	float r_abs = mix(3.12, inner_r, u);
	// 内缘极轻微的布面呼吸起伏（开缝约 0.40m，非机械直线切口）。
	float edge_bow = (u * u) * 0.0055 * sin(v * 4.2 + 0.8);
	float x = 6.0 + side_sign * (r_abs + edge_bow);

	float span = 3.12 - inner_r;
	float gather_k = min(pow(2.92 / max(span, 0.35), 0.22), 1.46);
	float phase = TAU_C * pleats * u;
	float wave = (cos(phase) + 0.18 * cos(2.0 * phase)) / 1.18;
	float env_var = 1.0 + 0.08 * sin(u * TAU_C * 3.0 + 0.7) + 0.045 * cos(u * TAU_C * 5.0 + 2.1);
	// 顶部抽褶布袢带压住褶深，向下释放成柔和垂坠长褶。
	float amp_env = mix(0.46, 1.0, smoothstep(0.0, 0.13, v));
	float amp = 0.020 * gather_k * amp_env * env_var;
	float micro = 0.0018 * sin(phase * 3.0 + v * 2.6) * smoothstep(0.035, 0.20, v);
	// z 基准 .146，全行程控制在约 .115~.185：避开玻璃窗梃（.075）与红外帘（.24）。
	float z = 0.146 + amp * wave + micro + 0.004 * v * v;

	float y = TOP_Y_C - v * CLOTH_H_C + 0.0035 * cos(phase) * pow(max(v, 0.0), 6.0);
	return vec4(x, y, z, clamp(0.5 + 0.5 * wave, 0.0, 1.0));
}

void vertex() {
	vec4 s0 = drape_sample(UV2);
	vec3 pu = drape_sample(UV2 + vec2(0.0015, 0.0)).xyz - s0.xyz;
	vec3 pv = drape_sample(UV2 + vec2(0.0, 0.0015)).xyz - s0.xyz;
	vec3 n = normalize(cross(pv, pu)) * (-side_sign);
	VERTEX = s0.xyz;
	NORMAL = n;
	world_nrm = normalize(mat3(MODEL_MATRIX) * n);
	world_pos = (MODEL_MATRIX * vec4(s0.xyz, 1.0)).xyz;
	fold_cavity = s0.w;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float band_aa(float x, float center, float half_w, float aa) {
	float e = max(aa, 0.0002);
	return 1.0 - smoothstep(half_w - e, half_w + e, abs(x - center));
}

// 五角小绣星：p.y 向上为正，radius 外接圆半径。
float star5(vec2 p, float radius, float aa) {
	float a = atan(p.x, p.y);
	float tri = 1.0 - abs(fract(a / TAU_C * 5.0 + 0.5) - 0.5) * 2.0;
	float rb = mix(radius * 0.40, radius, tri);
	float e = max(aa, 0.0002);
	return 1.0 - smoothstep(rb - e, rb + e, length(p));
}

void fragment() {
	// UV 以米为单位固定在布料上：UV.x 距外缘（0~2.92），UV.y 距帘顶（0~2.502）。
	vec2 uv_m = UV;
	float from_bottom = CLOTH_H_C - uv_m.y;
	float inner_edge_d = REST_W_C - uv_m.x;
	float fw = max(length(fwidth(uv_m)), 0.00025);
	float fine_aa = 1.0 - smoothstep(0.0011, 0.0040, fw);

	vec3 c = cream_color.rgb;

	// 亚麻纱支粗细不匀与经纬织纹（远景按像素足迹平滑淡出，不闪点）。
	float slub_a = vnoise(vec2(uv_m.x * 34.0, uv_m.y * 155.0));
	float slub_b = vnoise(vec2(uv_m.x * 150.0, uv_m.y * 29.0 + 11.7));
	float slub = (slub_a - 0.5) * 0.7 + (slub_b - 0.5) * 0.5;
	c *= 0.978 + 0.044 * slub + 0.022;
	float warp = sin(uv_m.x * 2480.0);
	float weft = sin(uv_m.y * 2360.0);
	c *= 1.0 + fine_aa * (0.020 * warp * weft + 0.012 * warp + 0.010 * weft);

	// 低对比暗纹提花：小四叶菱花环与细菱格连线，只比底布深约 3%，掠光时略带织面光差。
	vec2 cell = vec2(0.235, 0.275);
	vec2 q = (fract(uv_m / cell + vec2(0.5)) - 0.5) * cell;
	float body_mask = smoothstep(0.135, 0.185, uv_m.y) * smoothstep(0.145, 0.195, from_bottom);
	float petal_r = 0.034 + 0.0085 * cos(4.0 * atan(q.y, q.x));
	float ring_d = abs(length(q * vec2(1.0, 1.12)) - petal_r);
	float ring = (1.0 - smoothstep(0.0032, 0.0068 + fw, ring_d));
	float lat_d = abs(abs(q.x) * 1.12 + abs(q.y) - 0.116);
	float lattice = (1.0 - smoothstep(0.0015, 0.0035 + fw, lat_d)) * 0.42;
	float motif = clamp(max(ring, lattice) * body_mask, 0.0, 1.0);

	// 顶部抽褶布袢带与缝线（只是帘身织造分区，无额外杆件或上沿装饰）。
	float tape = 1.0 - smoothstep(0.103, 0.106, uv_m.y);
	float tape_stitch = max(band_aa(uv_m.y, 0.020, 0.0008, fw), band_aa(uv_m.y, 0.094, 0.0008, fw));
	c *= 1.0 - tape * 0.016 - tape_stitch * 0.045;

	// 下摆双层折边、内缘细折边的极轻压线与针脚。
	float hem_fold = band_aa(from_bottom, 0.133, 0.0010, fw);
	float hem_stitch = band_aa(from_bottom, 0.012, 0.0007, fw);
	float side_fold = (1.0 - smoothstep(0.025, 0.027, inner_edge_d));
	float side_stitch = band_aa(inner_edge_d, 0.021, 0.0007, fw);
	c *= 1.0 - hem_fold * 0.028 - hem_stitch * 0.032 - side_fold * 0.014 - side_stitch * 0.026;

	// 极克制的细金线与同色小绣星：织/绣进布里，不加贴片几何。
	float gold_line = max(
		band_aa(from_bottom, 0.116, 0.0015, fw),
		max(band_aa(from_bottom, 0.022, 0.0010, fw), band_aa(inner_edge_d, 0.013, 0.0009, fw) * 0.8)
	);
	float gold_mask = gold_line * 0.58;
	c = mix(c, gold_color.rgb, gold_mask);
	// 暗纹保留极轻色差，不在金线上叠暗纹。
	c = mix(c, c * vec3(0.958, 0.950, 0.934), motif * (1.0 - gold_mask) * 0.78);

	// 下摆边带内一排稀疏小绣星（半径约 1.05cm，香槟米金绣线，低饱和）。
	float sx = (fract(uv_m.x / 0.34 + 0.5) - 0.5) * 0.34;
	float sy = from_bottom - 0.070;
	vec2 star_p = vec2(sx, sy);
	float star = star5(star_p, 0.0105, fw * 0.85) * (1.0 - gold_line);
	// 绣线针脚方向细纹与边缘微凸感。
	float stitch_tex = 0.92 + 0.08 * sin((star_p.x * 0.8 + star_p.y * 0.6) * 2600.0) * fine_aa;
	vec3 embroidered = star_color.rgb * stitch_tex;
	c = mix(c, embroidered, star * 0.72);

	// 柔和布料光影：褶脊受光、褶谷微暗；后窗暖透光只作颜色模拟，布面本身不透明、看不穿街景。
	vec3 n = normalize(world_nrm);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	if (dot(n, view_dir) < 0.0) {
		n = -n;
	}
	float day = 1.0 - clamp(dusk, 0.0, 1.0);
	vec3 l1 = normalize(vec3(-0.48, 0.30, 0.82));
	vec3 l2 = normalize(vec3(0.56, 0.14, 0.81));
	float diff = max(dot(n, l1), 0.0) * 0.30 + max(dot(n, l2), 0.0) * 0.20;
	float ao = mix(0.86, 1.04, fold_cavity);
	float shade = (0.45 + diff) * ao;

	vec3 room_tint = mix(vec3(0.90, 0.83, 0.75), vec3(1.02, 1.0, 0.96), day);
	vec3 col = c * room_tint * shade;

	// 略暖透光：褶脊布薄透暖多一点、褶谷叠布透暖少一点；夜晚降到柔和的暖灯余光级。
	float thin_cloth = mix(0.36, 1.0, smoothstep(0.08, 0.96, fold_cavity));
	float trans_strength = mix(0.052, 0.165, day) * thin_cloth;
	col += c * vec3(1.0, 0.81, 0.53) * trans_strength;

	// 亚麻绒感掠射柔光与细金线极轻丝线光泽。
	float rim = pow(1.0 - clamp(abs(dot(n, view_dir)), 0.0, 1.0), 3.0);
	col += vec3(0.034, 0.029, 0.023) * rim * mix(0.75, 1.0, day);
	float glint = pow(max(dot(reflect(-view_dir, n), l1), 0.0), 14.0);
	col += gold_mask * vec3(0.05, 0.04, 0.02) * glint;

	ALBEDO = pow(clamp(col, vec3(0.0), vec3(1.0)), vec3(2.2));
}
"""
