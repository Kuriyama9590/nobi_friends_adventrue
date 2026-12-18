extends Node3D

## 喷泉水流。原点在半径 3.53 米圆池的水面中心。入树后调用一次 build()，之后每帧调用 advance(dt)；
## 暂停时不调用即静止，不依赖 TIME。五个喷头沿抛物线落到半径 2.70 米处，末端打散成水花、水珠和扩散环。
## 只建两个 MultiMeshInstance3D；网格和材质在 build() 各建一次，advance() 只改实例矩阵与颜色。
const JETS: int = 5
const BEADS: int = 24
const DROPS: int = 12
const RINGS: int = 2
const DROP_AT: int = JETS * BEADS
const MOUND_AT: int = DROP_AT + JETS * DROPS
const NOZZLE_RADIUS: float = 0.46
const NOZZLE_HEIGHT: float = 1.20
const LAND_RADIUS: float = 2.70
const GRAVITY: float = 9.8
const LAUNCH_DEG: float = 65.0
const JET_RADIUS: float = 0.045
const DROP_CYCLE: float = 0.7
const RING_CYCLE: float = 0.9
const LIFT: float = 0.015
const WATER: Color = Color(0.3, 0.72, 1.0)
const FOAM: Color = Color(1.0, 1.0, 1.0)
const SHADER_CODE: String = """shader_type spatial; render_mode blend_mix, depth_prepass_alpha, unshaded;
void fragment() {
	float rim = sqrt(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0));
	ALBEDO = mix(COLOR.rgb, vec3(1.0), rim * 0.6);
	ALPHA = COLOR.a * (0.55 + 0.45 * rim);
}
"""

var elapsed: float = 0.0
var _flight: float = 1.0
var _dir: Array[Vector3] = []
var _land: Array[Vector3] = []
var _drop_vel: PackedVector3Array = PackedVector3Array()
var _drop_info: PackedVector3Array = PackedVector3Array()
var _blobs: MultiMesh
var _rings: MultiMesh


func build() -> void:
	if _blobs != null:
		return
	var launch: float = deg_to_rad(LAUNCH_DEG)
	var reach: float = LAND_RADIUS - NOZZLE_RADIUS
	# 喷嘴到落点的基准飞行时间。
	_flight = sqrt(2.0 * (NOZZLE_HEIGHT + reach * tan(launch)) / GRAVITY)
	var shader: Shader = Shader.new()
	shader.code = SHADER_CODE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 20
	torus.ring_segments = 4
	_blobs = _mount("Stream", sphere, MOUND_AT + JETS, mat)
	_rings = _mount("Rings", torus, JETS * RINGS, mat)
	for j in JETS:
		var dir: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * float(j) / float(JETS))
		_dir.append(dir)
		_land.append(dir * LAND_RADIUS)
		for k in DROPS:
			var n: int = j * DROPS + k
			var life: float = 0.22 + 0.3 * _rand(n, 1.0)
			var out: Vector3 = dir.rotated(Vector3.UP, (_rand(n, 2.0) - 0.5) * 1.8)
			_drop_vel.append(Vector3.UP * (GRAVITY * life * 0.5) + out * (0.35 + 0.6 * _rand(n, 3.0)))
			_drop_info.append(Vector3(life, 0.02 + 0.02 * _rand(n, 4.0), _rand(n, 5.0)))
	advance(0.0)


func _mount(node_name: String, mesh: Mesh, count: int, mat: Material) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-3.5, -0.2, -3.5), Vector3(7.0, 2.8, 7.0))
	var obj: MultiMeshInstance3D = MultiMeshInstance3D.new()
	obj.name = node_name
	obj.multimesh = mm
	obj.material_override = mat
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(obj)
	return mm


func advance(dt: float) -> void:
	if _blobs == null:
		return
	elapsed += dt
	var cycle:=_flight*1.086
	var step:=cycle/BEADS
	for j in JETS:
		var dir: Vector3 = _dir[j]
		var side: Vector3 = Vector3.UP.cross(dir)
		var land: Vector3 = _land[j]
		var start: Vector3 = dir * NOZZLE_RADIUS + Vector3.UP * NOZZLE_HEIGHT
		for i in BEADS:
			# 每滴水按离嘴时的水压确定初速，依然落到同一个池内半径。
			var t:=fposmod(elapsed+i*step+j*.071,cycle)
			var flight:=_flight*(1.+.084*sin((elapsed-t)*2.87+j*1.26))
			var u:=minf(1.,t/flight)
			t=minf(t,flight)
			var horizontal:=(LAND_RADIUS-NOZZLE_RADIUS)/flight
			var rise:=GRAVITY*flight*.5-NOZZLE_HEIGHT/flight
			var vel:=dir*horizontal+Vector3.UP*(rise-GRAVITY*t)
			var brk: float = smoothstep(0.6, 1.0, u)
			var wob: float = float(i * 7 + j * 3) * 1.9 + elapsed * 14.0
			var pos: Vector3 = start + dir * (horizontal * t) + Vector3.UP * (rise * t - 0.5 * GRAVITY * t * t)
			pos += (side * sin(wob) + Vector3.UP * cos(wob * 1.37)) * brk * 0.12
			var radius: float = JET_RADIUS * (1.0 + 0.3 * u) * (1.0 - 0.6 * brk)
			var half_len: float = vel.length() * step * lerpf(1.05, 0.4, brk)
			var fade: float = 1.0 - smoothstep(0.86, 1.0, u)
			_blob(j * BEADS + i, vel, radius, half_len, pos, Color(WATER.lerp(FOAM, brk), 0.75 * fade))
		for k in DROPS:
			var n: int = j * DROPS + k
			var info: Vector3 = _drop_info[n]
			var age: float = fposmod(elapsed + info.z * DROP_CYCLE, DROP_CYCLE)
			var u: float = minf(age / info.x, 1.0)
			var size: float = info.y * minf(u * 6.0, 1.0) * (1.0 - u)
			var drop: Vector3 = _drop_vel[n] - Vector3.UP * (GRAVITY * age)
			_blob(DROP_AT + n, drop, size, size * 1.6, land + drop * age + Vector3.UP * (0.5 * GRAVITY * age * age), Color(FOAM, 0.9 * (1.0 - 0.5 * u)))
		var pulse: float = 0.24 * (1.0 + 0.12 * sin(elapsed * 9.0 + float(j) * 1.3))
		_blob(MOUND_AT + j, Vector3.UP, pulse, 0.075, land + Vector3.UP * 0.02, Color(FOAM, 0.7))
		for r in RINGS:
			var tau: float = fposmod(elapsed / RING_CYCLE + float(r) / float(RINGS) + float(j) * 0.1, 1.0)
			var spread: float = 0.22 + 0.5 * tau
			_rings.set_instance_transform(j * RINGS + r, Transform3D(Basis.from_scale(Vector3(spread, spread * 0.3, spread)), land + Vector3.UP * LIFT))
			_rings.set_instance_color(j * RINGS + r, Color(FOAM, 0.85 * minf(tau * 6.0, 1.0) * (1.0 - tau) * (1.0 - tau)))


func _blob(idx: int, vel: Vector3, radius: float, half_len: float, pos: Vector3, tint: Color) -> void:
	radius = maxf(.0001, radius)
	half_len = maxf(.0001, half_len)
	var f: Vector3 = vel.normalized()
	var guide: Vector3 = Vector3.UP if absf(f.y) < 0.98 else Vector3.RIGHT
	var s: Vector3 = guide.cross(f).normalized()
	_blobs.set_instance_transform(idx, Transform3D(Basis(s * radius, f.cross(s) * radius, f * half_len), pos))
	_blobs.set_instance_color(idx, tint)


static func _rand(n: int, salt: float) -> float:
	return fposmod(sin(float(n) * 12.9898 + salt * 78.233) * 43758.5453, 1.0)
