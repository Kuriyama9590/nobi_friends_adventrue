extends SceneTree
## Bibi 垂耳碰脸回归（无头、不渲染、不读写存档或文件）。
## 读取 friends.gd 的真实头部网格，在 CPU 复现 ear_motion.gdshaderinc 的 bend_ear()
## （耳根呼吸、ear_motion 摆动、贴贴 cheek_plane 压脸、18 版 round_bibi 压平），
## 沿 y 截面在 x 方向取样，测量耳背最低面与脸面前半球最高面沿 z 的间隙。
## 默认切 18 版，--v17 切回 17 版。判据单位为角色本地像素（头宽约 187）。
## 运行：Godot --headless --audio-driver Dummy --path game --script res://tests/bibi_clearance.gd -- [--v17] [--full]
## --full 按 friends_view.gd 的双兔成片顺序检查全部 960 帧，并加测两个走路周期。

const TARGET := "res://nobi_study/friends.gd"
const BIBI := 2
# nobi.animate(): beat = TAU*clock/(.4 walk / 3.2 idle)，wobble=sin(beat-.65)。
# 以下相位含 wobble=0、+1、-1，覆盖耳摆与呼吸缩放的两个极值。
const STATIC_IDLE := [0.331, 1.131, 2.731]
const STATIC_WALK := [0.0, 0.0707, 0.1414, 0.211, 0.271, 0.3414, 0.38]
const PAIR_NAMES := ["贴贴", "拥抱", "举高高", "叠高高"]
const PAIR_PHASES := [0.0, 1.27, 2.38, 3.06, 4.35]
# 判据：抱紧耳瓣受挤允许 ±0.05 的数值误差，不允许明显穿入；
# 上限覆盖走路耳摆最大值与 18 版拥抱 turn_ear 外让后的间隙。
const MIN_GAP := -0.05
const CENTRAL_MAX := 16.0
const TIP_MAX := 24.0
const UPPER_MAX := 18.0
const JUMP_MAX := 14.0
const MIN_RUN := 5

var checks := 0
var failed := 0
var errors: Array = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		errors.append(message)

## 真实网格耳/脸间隙探针。可单独复用：EarFaceProbe.new(actor).measure()。
class EarFaceProbe extends RefCounted:
	const EAR_U := 0.5
	const LOBE_V_MIN := 0.02
	const X_STEP := 1.25
	# 自由耳垂（UV.x>=.5 且 UV.y>0）在纵向上的相对取样位置：0..3 耳尖、4..11 中央接触带、12..14 耳根上方。
	const SLICE_FRACTIONS := [0.06, 0.12, 0.18, 0.24, 0.30, 0.36, 0.42, 0.48, 0.54, 0.60, 0.66, 0.72, 0.78, 0.84, 0.90]
	const CONTACT_FIRST := 4
	const CONTACT_LAST := 11
	const UPPER_FIRST := 12

	var ready := false
	var problem := ""
	var actor: Node3D
	var head_joint: Node3D
	var head_mi: MeshInstance3D
	var mesh: Mesh
	var rest := PackedVector3Array()
	var uvs := PackedVector2Array()
	var ids := PackedInt32Array()
	var ear_tris := PackedInt32Array()
	var face_tris := PackedInt32Array()
	var lobe_verts := PackedInt32Array()
	var ear_vert_count := 0
	var face_vert_count := 0
	var mixed_tris := 0

	func _init(p_actor: Node3D = null) -> void:
		actor = p_actor
		if actor != null:
			_setup(actor)

	func _fail(message: String) -> void:
		problem = message
		ready = false

	func _setup(p_actor: Node3D) -> void:
		ready = false
		problem = ""
		ear_tris.clear()
		face_tris.clear()
		lobe_verts.clear()
		ear_vert_count = 0
		face_vert_count = 0
		mixed_tris = 0
		var parts_v: Variant = p_actor.get("parts")
		if not (parts_v is Dictionary):
			_fail("Bibi 缺少 parts 字典")
			return
		head_joint = (parts_v as Dictionary).get("head") as Node3D
		if head_joint == null or head_joint.get_child_count() < 1:
			_fail("Bibi 缺少 parts.head 或首个子节点")
			return
		head_mi = head_joint.get_child(0) as MeshInstance3D
		if head_mi == null or head_mi.mesh == null:
			_fail("parts.head.get_child(0) 不是带网格的 MeshInstance3D")
			return
		mesh = head_mi.mesh
		if not (mesh is ArrayMesh) or mesh.get_surface_count() != 1:
			_fail("Bibi 头部应为单表面 ArrayMesh，实际 %s 表面=%d" % [mesh.get_class(), mesh.get_surface_count()])
			return
		var arrays: Array = mesh.surface_get_arrays(0)
		if arrays.is_empty():
			_fail("Bibi 头部表面 0 无法读取数组")
			return
		var rv: Variant = arrays[Mesh.ARRAY_VERTEX]
		var uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
		if not (rv is PackedVector3Array) or not (uv is PackedVector2Array):
			_fail("Bibi 头部缺少顶点或 UV 数组")
			return
		rest = rv
		uvs = uv
		if rest.is_empty() or rest.size() != uvs.size():
			_fail("Bibi 头部顶点/UV 数量无效：%d / %d" % [rest.size(), uvs.size()])
			return
		var iv: Variant = arrays[Mesh.ARRAY_INDEX]
		if iv is PackedInt32Array and not (iv as PackedInt32Array).is_empty():
			ids = iv
		else:
			ids = PackedInt32Array()
			ids.resize(rest.size())
			for i in rest.size():
				ids[i] = i
		if ids.size() % 3 != 0:
			_fail("Bibi 头部索引数 %d 不是 3 的倍数" % ids.size())
			return
		for i in rest.size():
			if not _finite3(rest[i]) or not _finite2(uvs[i]):
				_fail("Bibi 头部顶点或 UV 含非有限值（顶点 %d）" % i)
				return
			if uvs[i].x >= EAR_U:
				ear_vert_count += 1
				if uvs[i].y > LOBE_V_MIN:
					lobe_verts.append(i)
			else:
				face_vert_count += 1
		if ear_vert_count == 0 or face_vert_count == 0 or lobe_verts.is_empty():
			_fail("头部 UV 语义不完整：耳顶点=%d 脸顶点=%d 自由耳垂顶点=%d" % [ear_vert_count, face_vert_count, lobe_verts.size()])
			return
		for t in range(0, ids.size(), 3):
			var a := ids[t]
			var b := ids[t + 1]
			var c := ids[t + 2]
			if a < 0 or b < 0 or c < 0 or a >= rest.size() or b >= rest.size() or c >= rest.size():
				_fail("头部索引越界（三角 %d）" % (t / 3))
				return
			var n_ear := int(uvs[a].x >= EAR_U) + int(uvs[b].x >= EAR_U) + int(uvs[c].x >= EAR_U)
			if n_ear == 3:
				ear_tris.append(t)
			elif n_ear == 0:
				# 只保留前半球脸面：后脑与耳背之间隔着被耳根替换的头顶，不能当作“耳背贴脸”。
				if rest[a].z + rest[b].z + rest[c].z > 0.0:
					face_tris.append(t)
			else:
				mixed_tris += 1
		if ear_tris.is_empty() or face_tris.is_empty():
			_fail("头部缺少可测的耳瓣或前半球脸面三角（耳 %d 脸 %d 混合 %d）" % [ear_tris.size(), face_tris.size(), mixed_tris])
			return
		ready = true

	func _finite3(v: Vector3) -> bool:
		return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

	func _finite2(v: Vector2) -> bool:
		return is_finite(v.x) and is_finite(v.y)

	## 与 fur.gdshader / edge.gdshader 共用的 bend_ear() 逐行等价（顶点位置部分）。
	func _pose_vertices(flick: float, breath: float, ear_motion: Transform3D, cheek_plane: Vector4, round_bibi: bool) -> PackedVector3Array:
		var posed := PackedVector3Array()
		posed.resize(rest.size())
		var has_plane := cheek_plane.w < 0.0
		var axis := Vector3(cheek_plane.x, cheek_plane.y, cheek_plane.z)
		var denom := maxf(axis.length_squared(), 0.001)
		for i in rest.size():
			var p := rest[i]
			var w := uvs[i].y
			var tip := smoothstep(41.0, 96.0, p.y)
			var root := p + tip * Vector3(1.8 * breath, 0.0, flick + 0.038 * p.x * breath)
			if w > 0.0:
				p = root.lerp(ear_motion * p, w)
			else:
				p = root
			if has_plane:
				var crown := smoothstep(16.0, 108.0, p.y)
				var radius := 9.0 + 26.0 * crown
				var d := axis.dot(p) + cheek_plane.w + 16.0 * crown * crown
				var blend := clampf(0.5 + 0.5 * d / radius, 0.0, 1.0)
				var push := radius * blend * blend + maxf(d - radius, 0.0)
				# 18 版长垂耳夹在两颊间时保留厚度，压缩量在接触点与原曲线相切。
				if round_bibi and d > 0.0:
					push = d + 0.25 * radius * radius / (radius + 2.0 * d)
				p -= axis * (push / denom)
			posed[i] = p
		return posed

	## 固定 y 平面与一组三角求交，返回 [ax, az, bx, bz, ...] 截面线段。
	func _slice_segments(posed: PackedVector3Array, tri_starts: PackedInt32Array, y: float) -> PackedFloat32Array:
		var segs := PackedFloat32Array()
		for s in tri_starts:
			var pa := posed[ids[s]]
			var pb := posed[ids[s + 1]]
			var pc := posed[ids[s + 2]]
			var cnt := 0
			var x0 := 0.0
			var z0 := 0.0
			var x1 := 0.0
			var z1 := 0.0
			if (pa.y <= y) != (pb.y <= y):
				var k := (y - pa.y) / (pb.y - pa.y)
				x0 = lerpf(pa.x, pb.x, k)
				z0 = lerpf(pa.z, pb.z, k)
				cnt = 1
			if (pb.y <= y) != (pc.y <= y):
				var k := (y - pb.y) / (pc.y - pb.y)
				var x := lerpf(pb.x, pc.x, k)
				var z := lerpf(pb.z, pc.z, k)
				if cnt == 0:
					x0 = x
					z0 = z
					cnt = 1
				else:
					x1 = x
					z1 = z
					cnt = 2
			if (pc.y <= y) != (pa.y <= y):
				var k := (y - pc.y) / (pa.y - pc.y)
				var x := lerpf(pc.x, pa.x, k)
				var z := lerpf(pc.z, pa.z, k)
				if cnt == 0:
					x0 = x
					z0 = z
					cnt = 1
				elif cnt == 1:
					x1 = x
					z1 = z
					cnt = 2
			if cnt == 2:
				segs.append(x0)
				segs.append(z0)
				segs.append(x1)
				segs.append(z1)
		return segs

	## 在固定 y 截面内沿 x 取样，沿 z 方向求“耳背 z 最小面 - 脸面 z 最大面”。
	func _measure_slice(posed: PackedVector3Array, y: float, z_scale: float) -> Dictionary:
		var ear := _slice_segments(posed, ear_tris, y)
		var face := _slice_segments(posed, face_tris, y)
		var out := {"valid": 0, "longest_run": 0, "min_gap": INF, "min_x": 0.0, "max_jump": 0.0}
		if ear.size() < 8 or face.size() < 4:
			return out
		var ex0 := INF
		var ex1 := -INF
		for k in range(0, ear.size(), 4):
			ex0 = minf(ex0, ear[k])
			ex1 = maxf(ex1, ear[k + 2])
		var fx0 := INF
		var fx1 := -INF
		for k in range(0, face.size(), 4):
			fx0 = minf(fx0, face[k])
			fx1 = maxf(fx1, face[k + 2])
		var x_lo := maxf(ex0, fx0)
		var x_hi := minf(ex1, fx1)
		if x_hi - x_lo < 0.75:
			return out
		var n := maxi(1, int(floor((x_hi - x_lo) / X_STEP)))
		var valid_i := PackedInt32Array()
		var valid_x := PackedFloat32Array()
		var valid_gap := PackedFloat32Array()
		for i in n:
			var x := x_lo + (x_hi - x_lo) * (float(i) + 0.5) / float(n)
			# 耳截面须真正穿过耳瓣内部（偶数次进出，至少两次），排除擦边只命中耳前面的列。
			var ec := 0
			var e_min := INF
			for k in range(0, ear.size(), 4):
				var ax := ear[k]
				var bx := ear[k + 2]
				if (ax <= x and x < bx) or (bx <= x and x < ax):
					var t := (x - ax) / (bx - ax)
					e_min = minf(e_min, lerpf(ear[k + 1], ear[k + 3], t))
					ec += 1
			if ec < 2 or ec % 2 != 0:
				continue
			var f_max := -INF
			for k in range(0, face.size(), 4):
				var ax := face[k]
				var bx := face[k + 2]
				if (ax <= x and x < bx) or (bx <= x and x < ax):
					var t := (x - ax) / (bx - ax)
					f_max = maxf(f_max, lerpf(face[k + 1], face[k + 3], t))
			if f_max == -INF:
				continue
			valid_i.append(i)
			valid_x.append(x)
			valid_gap.append((e_min - f_max) * z_scale)
		var m := valid_gap.size()
		if m == 0:
			return out
		var min_g := INF
		var min_x := 0.0
		for k in m:
			if valid_gap[k] < min_g:
				min_g = valid_gap[k]
				min_x = valid_x[k]
		var longest := 1
		var run := 1
		var max_jump := 0.0
		for k in range(1, m):
			if valid_i[k] == valid_i[k - 1] + 1:
				max_jump = maxf(max_jump, absf(valid_gap[k] - valid_gap[k - 1]))
				run += 1
				longest = maxi(longest, run)
			else:
				run = 1
		out["valid"] = m
		out["longest_run"] = longest
		out["min_gap"] = min_g
		out["min_x"] = min_x
		out["max_jump"] = max_jump
		return out

	## 读取当前帧的真实网格姿势并测量。结果使用角色本地像素单位（头宽约 187）。
	func measure(p_actor: Node3D = null) -> Dictionary:
		if p_actor != null and p_actor != actor:
			actor = p_actor
			_setup(actor)
		var result := {"ok": false, "problem": problem}
		if not ready:
			return result
		var mat: ShaderMaterial = null
		if "surface" in actor:
			mat = actor.get("surface") as ShaderMaterial
		var flick := 0.0
		var breath := 0.0
		var cheek_plane := Vector4.ZERO
		var round_bibi := false
		if mat != null:
			var fv: Variant = mat.get_shader_parameter("flick")
			var bv: Variant = mat.get_shader_parameter("breath")
			var cv: Variant = mat.get_shader_parameter("cheek_plane")
			var rv: Variant = mat.get_shader_parameter("round_bibi")
			if fv is float or fv is int:
				flick = float(fv)
			if bv is float or bv is int:
				breath = float(bv)
			if cv is Vector4:
				cheek_plane = cv
			if rv is bool:
				round_bibi = rv
		# 毛色与描边共用同一套耳部姿势参数；描边若不同步会露出错位的边线。
		var outline: ShaderMaterial = null
		if "outline" in actor:
			outline = actor.get("outline") as ShaderMaterial
		if outline != null:
			var ocv: Variant = outline.get_shader_parameter("cheek_plane")
			var orv: Variant = outline.get_shader_parameter("round_bibi")
			if ocv is Vector4 and ocv != cheek_plane:
				result["problem"] = "描边 cheek_plane 与毛色不同步"
				return result
			if orv is bool and orv != round_bibi:
				result["problem"] = "描边 round_bibi 与毛色不同步"
				return result
		var em_v: Variant = actor.get("ear_motion")
		var ear_motion: Transform3D = em_v if em_v is Transform3D else Transform3D.IDENTITY
		if not _finite3(ear_motion.origin) or not _finite3(ear_motion.basis.x) or not _finite3(ear_motion.basis.y) or not _finite3(ear_motion.basis.z):
			result["problem"] = "ear_motion 含非有限值"
			return result
		if not is_finite(flick) or not is_finite(breath) or not _finite4(cheek_plane):
			result["problem"] = "着色器姿势参数含非有限值"
			return result
		var posed := _pose_vertices(flick, breath, ear_motion, cheek_plane, round_bibi)
		var z_scale := (head_joint.transform.basis * Vector3(0.0, 0.0, 1.0)).length()
		if not is_finite(z_scale) or z_scale <= 0.0:
			result["problem"] = "头部 z 缩放无效：%s" % str(z_scale)
			return result
		var ly0 := INF
		var ly1 := -INF
		for i in lobe_verts:
			ly0 = minf(ly0, posed[i].y)
			ly1 = maxf(ly1, posed[i].y)
		var lobe_height := ly1 - ly0
		if not is_finite(lobe_height) or lobe_height <= 1.0:
			result["problem"] = "自由耳垂纵向范围无效：%.3f" % lobe_height
			return result
		var slices: Array = []
		var min_gap := INF
		var min_y := 0.0
		var min_x := 0.0
		var max_jump := 0.0
		for idx in SLICE_FRACTIONS.size():
			var y := ly0 + lobe_height * float(SLICE_FRACTIONS[idx]) + 0.0117
			var sl := _measure_slice(posed, y, z_scale)
			slices.append(sl)
			if int(sl["valid"]) > 0:
				if float(sl["min_gap"]) < min_gap:
					min_gap = float(sl["min_gap"])
					min_y = y
					min_x = float(sl["min_x"])
				max_jump = maxf(max_jump, float(sl["max_jump"]))
		var central_max_min := -INF
		var central_missing := 0
		var central_min_run := 1 << 30
		for idx in range(CONTACT_FIRST, CONTACT_LAST + 1):
			var sl: Dictionary = slices[idx]
			if int(sl["valid"]) == 0:
				central_missing += 1
				central_min_run = 0
			else:
				central_max_min = maxf(central_max_min, float(sl["min_gap"]))
				central_min_run = mini(central_min_run, int(sl["longest_run"]))
		var tip_max_min := -INF
		var tip_missing := 0
		for idx in range(0, CONTACT_FIRST):
			var sl: Dictionary = slices[idx]
			if int(sl["valid"]) == 0:
				tip_missing += 1
			else:
				tip_max_min = maxf(tip_max_min, float(sl["min_gap"]))
		var upper_max_min := -INF
		for idx in range(UPPER_FIRST, slices.size()):
			var sl: Dictionary = slices[idx]
			if int(sl["valid"]) > 0:
				upper_max_min = maxf(upper_max_min, float(sl["min_gap"]))
		var with_overlap := 0
		for sl in slices:
			if int(sl["valid"]) > 0:
				with_overlap += 1
		result = {
			"ok": true, "problem": "", "slices": slices, "slices_with_overlap": with_overlap,
			"slice_count": slices.size(), "lobe_y0": ly0, "lobe_y1": ly1, "z_scale": z_scale,
			"min_gap": min_gap, "min_y": min_y, "min_x": min_x, "max_jump": max_jump,
			"central_max_min": central_max_min, "central_missing": central_missing,
			"central_min_run": central_min_run, "tip_max_min": tip_max_min, "tip_missing": tip_missing,
			"upper_max_min": upper_max_min, "flick": flick, "breath": breath, "plane_w": cheek_plane.w,
			"ear_motion": ear_motion, "cheek_plane": cheek_plane, "round_bibi": round_bibi,
		}
		return result

	func _finite4(v: Vector4) -> bool:
		return is_finite(v.x) and is_finite(v.y) and is_finite(v.z) and is_finite(v.w)

func new_tally(label: String) -> Dictionary:
	return {"label": label, "fail0": failed, "frames": 0, "min": INF, "min_where": "", "min_x": 0.0, "min_y": 0.0,
		"central": -INF, "tip": -INF, "upper": -INF, "jump": 0.0, "run": 1 << 30,
		"flick": 0.0, "plane": 0.0, "motion": 0.0}

## 逐帧断言并汇入分组摘要。
func verdict(expected_round: bool, label: String, r: Dictionary, t: Dictionary) -> void:
	if not bool(r.get("ok", false)):
		check(false, "%s: 探针失败 %s" % [label, str(r.get("problem", ""))])
		return
	check(bool(r["round_bibi"]) == expected_round, "%s: round_bibi=%s 与所选 %s 版不符" % [label, str(r["round_bibi"]), "18" if expected_round else "17"])
	check(float(r["min_gap"]) >= MIN_GAP, "%s: 耳背穿入脸面 min=%.3f@(x%.1f,y%.1f) < %.2f" % [label, float(r["min_gap"]), float(r["min_x"]), float(r["min_y"]), MIN_GAP])
	check(int(r["slices_with_overlap"]) == int(r["slice_count"]) and int(r["central_missing"]) == 0 and int(r["tip_missing"]) == 0, "%s: 耳脸截面缺失（%d/%d，centralMiss=%d tipMiss=%d）" % [label, int(r["slices_with_overlap"]), int(r["slice_count"]), int(r["central_missing"]), int(r["tip_missing"])])
	check(int(r["central_min_run"]) >= MIN_RUN, "%s: 中央接触带断裂 minRun=%d < %d" % [label, int(r["central_min_run"]), MIN_RUN])
	check(float(r["central_max_min"]) <= CENTRAL_MAX, "%s: 中央垂耳间隙异常大 central=%.2f > %.2f" % [label, float(r["central_max_min"]), CENTRAL_MAX])
	check(float(r["tip_max_min"]) <= TIP_MAX, "%s: 耳尖间隙异常大 tip=%.2f > %.2f" % [label, float(r["tip_max_min"]), TIP_MAX])
	check(float(r["upper_max_min"]) <= UPPER_MAX, "%s: 耳根上方间隙异常大 upper=%.2f > %.2f" % [label, float(r["upper_max_min"]), UPPER_MAX])
	check(float(r["max_jump"]) <= JUMP_MAX, "%s: 相邻断面间隙跳变 %.2f > %.2f" % [label, float(r["max_jump"]), JUMP_MAX])
	t["frames"] = int(t["frames"]) + 1
	if float(r["min_gap"]) < float(t["min"]):
		t["min"] = float(r["min_gap"])
		t["min_where"] = label
		t["min_x"] = float(r["min_x"])
		t["min_y"] = float(r["min_y"])
	t["central"] = maxf(float(t["central"]), float(r["central_max_min"]))
	t["tip"] = maxf(float(t["tip"]), float(r["tip_max_min"]))
	t["upper"] = maxf(float(t["upper"]), float(r["upper_max_min"]))
	t["jump"] = maxf(float(t["jump"]), float(r["max_jump"]))
	t["run"] = mini(int(t["run"]), int(r["central_min_run"]))
	t["flick"] = maxf(float(t["flick"]), absf(float(r["flick"])))
	t["plane"] = minf(float(t["plane"]), float(r["plane_w"]))
	var em: Transform3D = r["ear_motion"]
	t["motion"] = maxf(float(t["motion"]), em.origin.length())

func report(t: Dictionary) -> void:
	var status := "通过" if failed == int(t["fail0"]) else "失败 %d 项" % (failed - int(t["fail0"]))
	print("  %s: %d 帧 %s | min=%.2f@(%.1f,%.1f) [%s] | central≤%.2f tip≤%.2f upper≤%.2f jump≤%.2f minRun=%d | |flick|≤%.2f plane≥%.1f earMove≤%.1f" % [
		t["label"], int(t["frames"]), status, float(t["min"]), float(t["min_x"]), float(t["min_y"]), t["min_where"],
		float(t["central"]), float(t["tip"]), float(t["upper"]), float(t["jump"]), int(t["run"]),
		float(t["flick"]), float(t["plane"]), float(t["motion"])])

func run() -> void:
	var want_v17 := "--v17" in OS.get_cmdline_user_args()
	var full := "--full" in OS.get_cmdline_user_args()
	var pair_times: Array = PAIR_PHASES
	if full:
		pair_times = range(120).map(func(i): return i/24.0)
	var expected_round := not want_v17
	if not ResourceLoader.exists(TARGET, "Script"):
		printerr("主实现 %s 不存在，无法回归" % TARGET)
		quit(1)
		return
	var script := load(TARGET) as GDScript
	if script == null or not script.can_instantiate():
		printerr("主实现 %s 无法实例化" % TARGET)
		quit(1)
		return
	var group := script.new() as Node3D
	if group == null:
		printerr("主实现应为 Node3D")
		quit(1)
		return
	root.add_child(group)
	group.set_process(false)
	await process_frame
	var models_v: Variant = group.get("models")
	if not (models_v is Array) or (models_v as Array).size() != 5 or not ((models_v as Array)[BIBI] is Node3D):
		printerr("friends.gd 的 models 应为五只 Node3D")
		group.free()
		quit(1)
		return
	var models: Array = models_v
	var actor := models[BIBI] as Node3D
	check(actor.get("hero") == "Bibi", "models[2] 应为 Bibi，实际 %s" % str(actor.get("hero")))
	# 版本契约
	var head0 := actor.parts.head as Node3D
	var mi0 := head0.get_child(0) as MeshInstance3D
	var old_mesh := preload("res://nobi_study/bibi_head.res")
	check(group.bibi_new and mi0.mesh != old_mesh, "五小只应默认显示 18 版")
	if group.has_method("set_bibi_new"):
		if want_v17:
			group.call("set_bibi_new", false)
			check(not bool(group.get("bibi_new")), "--v17 后 bibi_new 应为 false")
			check(mi0.mesh == old_mesh, "--v17 应使用原 bibi_head.res 网格")
		else:
			var old_ids := PackedInt32Array()
			var old_uvs := PackedVector2Array()
			if old_mesh is ArrayMesh:
				old_ids = (old_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
				old_uvs = (old_mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] as PackedVector2Array).duplicate()
			if "--soft" in OS.get_cmdline_user_args():
				group.set_bibi_soft(true)
				check(group.bibi_soft, "未切到圆颊试样")
			else:group.call("set_bibi_new", true)
			check(bool(group.get("bibi_new")), "set_bibi_new(true) 后 bibi_new 应为 true")
			check(models[BIBI] == actor, "set_bibi_new(true) 后 group.models[2] 应仍是原有 Bibi")
			check(actor.parts.head == head0, "set_bibi_new(true) 不应更换 parts.head 关节")
			var mi1 := head0.get_child(0) as MeshInstance3D
			check(mi1.mesh != null and mi1.mesh != old_mesh, "set_bibi_new(true) 应更换 parts.head.get_child(0).mesh")
			if mi1.mesh is ArrayMesh and old_mesh is ArrayMesh:
				var arr1: Array = mi1.mesh.surface_get_arrays(0)
				check((arr1[Mesh.ARRAY_INDEX] as PackedInt32Array) == old_ids, "18 版头部应保留 bibi_head.res 拓扑（索引逐项相同）")
				check((arr1[Mesh.ARRAY_TEX_UV] as PackedVector2Array) == old_uvs, "18 版头部应保留耳 UV 权重（UV 逐项相同）")
				check((arr1[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == old_uvs.size(), "18 版头部顶点数应与原网格一致")
			var surf := actor.get("surface") as ShaderMaterial
			var outl := actor.get("outline") as ShaderMaterial
			check(bool(surf.get_shader_parameter("round_bibi")) and bool(outl.get_shader_parameter("round_bibi")), "18 版毛色与描边应同时开启 round_bibi")
	else:
		check(want_v17, "friends.gd 缺少 set_bibi_new(true)，无法切到 18 版；当前仅可用 --v17 自测")
	if failed > 0 and not want_v17 and not group.has_method("set_bibi_new"):
		finish(group)
		return
	var probe := EarFaceProbe.new(actor)
	check(probe.ready, "头部探针不可用：%s" % probe.problem)
	if not probe.ready:
		finish(group)
		return
	print("Bibi clearance: %s 版 | 顶点=%d 三角=%d 耳=%d 脸=%d 混合=%d 自由耳垂=%d | bibi_new=%s round_bibi=%s" % [
		"18" if expected_round else "17", probe.rest.size(), probe.ids.size() / 3, probe.ear_vert_count, probe.face_vert_count,
		probe.mixed_tris, probe.lobe_verts.size(), str(group.get("bibi_new")), str(expected_round)])

	print("Bibi clearance: 单人")
	group.call("select_hero", BIBI)
	for motion in ["idle", "walk"]:
		var tally := new_tally("单人 " + motion)
		var phases: Array = STATIC_IDLE if motion == "idle" else STATIC_WALK
		if full and motion == "walk":
			phases = STATIC_WALK + range(48).map(func(i): return i/60.0)
		for t in phases:
			group.set("motion", motion)
			group.set("clock", float(t))
			group.call("present")
			verdict(expected_round, "单人 %s t=%.3f" % [motion, float(t)], probe.measure(actor), tally)
		if motion == "walk":
			check(float(tally["flick"]) >= 3.6, "walk 应覆盖耳摆 ±3.7 极值，实际 max|flick|=%.2f" % float(tally["flick"]))
		else:
			check(absf(float(tally["flick"]) - 1.0) < 0.02, "idle 应覆盖耳摆 ±1.0 极值，实际 max|flick|=%.2f" % float(tally["flick"]))
		report(tally)

	print("Bibi clearance: 双人")
	group.call("select_hero", -1)
	for slot in 2:
		if int(group.get("pair_index")) >= 0:
			group.call("leave_pair")
		# slot 0: Bibi 是动作中的 a；slot 1: Bibi 是 b。
		for action in 4:
			var partner := action % 2 if full else 0
			group.set("pair_a", BIBI if slot == 0 else partner)
			group.set("pair_b", partner if slot == 0 else BIBI)
			var tally := new_tally("双人 %s Bibi=%s" % [PAIR_NAMES[action], "a" if slot == 0 else "b"])
			group.call("pair_action", action)
			for t in pair_times:
				group.set("clock", float(t))
				group.call("present")
				check(int(group.get("pair_index")) == action and actor.visible, "%s t=%.2f 未进入预期双人动作或 Bibi 不可见" % [tally["label"], float(t)])
				verdict(expected_round, "%s t=%.2f" % [tally["label"], float(t)], probe.measure(actor), tally)
			if action < 2:
				check(float(tally["plane"]) <= -40.0, "%s 未收到贴脸压平（min cheek_plane.w=%.1f）" % [tally["label"], float(tally["plane"])])
				if expected_round and action == 1 and slot == 1:
					check(float(tally["motion"]) >= 10.0, "18 版拥抱 Bibi=b 未触发 turn_ear（max ear_motion 位移=%.1f）" % float(tally["motion"]))
			else:
				check(float(tally["plane"]) == 0.0, "%s 不应有贴脸压平（cheek_plane.w=%.2f）" % [tally["label"], float(tally["plane"])])
			report(tally)
			group.call("leave_pair")

	finish(group)

func finish(group: Node3D) -> void:
	for msg in errors:
		print("  FAIL " + str(msg))
	print("Bibi clearance: %d checks，%d failed" % [checks, failed])
	group.free()
	quit(1 if failed else 0)
