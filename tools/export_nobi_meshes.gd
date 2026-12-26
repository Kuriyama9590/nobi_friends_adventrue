extends SceneTree
## 将定稿的五小只素体网格按精确米制尺度与固定部件名导出到 game/builds/art-work/cast_raw/。
## 只读正式入口 friend_models.gd，不修改模型与材质源文件，不调用 animate() 污染静止姿态。
## 用法（仓库根目录，全程后台静音）：
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script ../tools/export_nobi_meshes.gd
## 可选参数：-- --out=<目录>（默认 res://builds/art-work/cast_raw）
const Cast = preload("res://nobi_study/friend_models.gd")

# friend_version.gd 中登记的双侧精修头模 SHA-256（顶点、法线、UV、索引）
const BIBI_HEAD_SHA256 := "cc69164288a681e797f73ee48cc0f215c551a1cfba7f5de89889aea95b862a56"
const RABBIT_PARTS := ["head", "body", "left_hand", "right_hand", "left_foot", "right_foot", "tail"]
const YESBI_PARTS := ["fruit", "greens_0", "greens_1", "greens_2", "left_hand", "right_hand", "left_foot", "right_foot"]

var out_dir := ""
var errors := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		printerr("只能在 headless + Dummy 音频下导出素体网格。")
		quit(2)
		return
	out_dir = ProjectSettings.globalize_path("res://builds/art-work/cast_raw").replace("\\", "/")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			var custom := arg.trim_prefix("--out=")
			out_dir = ProjectSettings.globalize_path(custom).replace("\\", "/") if custom.begins_with("res://") or custom.begins_with("user://") else custom.replace("\\", "/")
	run.call_deferred()


func geometry_hash(mesh: Mesh) -> String:
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	for surface in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
			if arrays[slot] == null:
				continue
			var bytes: PackedByteArray = arrays[slot].to_byte_array()
			sha.update(PackedInt32Array([slot, bytes.size()]).to_byte_array())
			sha.update(bytes)
	return sha.finish().hex_encode()


func srgb_to_hex(c: Color) -> String:
	return "%02x%02x%02x" % [roundi(clampf(c.r, 0.0, 1.0) * 255.0), roundi(clampf(c.g, 0.0, 1.0) * 255.0), roundi(clampf(c.b, 0.0, 1.0) * 255.0)]


func v3_json(v: Vector3, digits: int = 6) -> Array:
	return [snappedf(v.x, 0.000001), snappedf(v.y, 0.000001), snappedf(v.z, 0.000001)]


## 收集指定角色在 _ready() 静止姿态下的全部网格实例，保持原局部顶点不变，记录相对角色根的变换。
func collect_parts(actor: Node3D, hero: String, scale_m: float) -> Array:
	var specs: Array = []
	if hero == "Yesbi":
		for mi in actor.root_joint.get_children():
			if mi is MeshInstance3D:
				specs.append({"name": "fruit", "joint": "fruit", "mi": mi})
		for j in actor.blades.size():
			specs.append({"name": "greens_%d" % j, "joint": "greens", "mi": actor.blades[j]})
		for key in ["left_hand", "right_hand", "left_foot", "right_foot"]:
			var joint: Node3D = actor.parts[key]
			specs.append({"name": key, "joint": key, "mi": joint.get_child(0)})
	else:
		for key in RABBIT_PARTS:
			var joint: Node3D = actor.parts[key]
			specs.append({"name": key, "joint": key, "mi": joint.get_child(0)})

	var parts: Array = []
	var inv_root := actor.global_transform.affine_inverse()
	for spec in specs:
		var mi: MeshInstance3D = spec.mi
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			errors += 1
			printerr("非 ArrayMesh 网格：", hero, "/", spec.name)
			continue
		var rel: Transform3D = inv_root * mi.global_transform
		if rel.basis.determinant() <= 0.0:
			errors += 1
			printerr("负缩放部件：", hero, "/", spec.name)
		var mat := mi.material_override as ShaderMaterial
		var coat := Color.WHITE
		var feature := 0
		var marking := 0
		if mat:
			coat = mat.get_shader_parameter("coat")
			feature = int(mat.get_shader_parameter("feature"))
			if mat.get_shader_parameter("marking") != null:
				marking = int(mat.get_shader_parameter("marking"))
		# 导出用标准 PBR 材质表达毛色底调，避免 GLB 导出器处理自定义 unshaded 着色器。
		var std_mat := StandardMaterial3D.new()
		std_mat.resource_name = "%s_%s" % [hero, spec.name]
		std_mat.albedo_color = coat
		std_mat.roughness = 0.85
		std_mat.metallic = 0.0

		var arrays: Array = mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx_var: Variant = arrays[Mesh.ARRAY_INDEX]
		var indices := PackedInt32Array(idx_var) if idx_var != null else PackedInt32Array()
		var tris := indices.size() / 3 if indices.size() > 0 else verts.size() / 3
		var has_uv: bool = arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == verts.size()

		# 精确顶点级包围盒（米制，角色局部坐标系：脚底 y=0，正面 +Z）
		var aabb_min := Vector3(1e20, 1e20, 1e20)
		var aabb_max := Vector3(-1e20, -1e20, -1e20)
		for v in verts:
			var p: Vector3 = (rel * v) * scale_m
			aabb_min = aabb_min.min(p)
			aabb_max = aabb_max.max(p)

		# 统计 Godot 内部绕序与法线方向关系，供 OBJ 转换为 CCW 外法线绕序
		var agree_pos := 0
		var tested := 0
		for t in mini(tris, 64):
			var i0 := indices[t * 3] if indices.size() > 0 else t * 3
			var i1 := indices[t * 3 + 1] if indices.size() > 0 else t * 3 + 1
			var i2 := indices[t * 3 + 2] if indices.size() > 0 else t * 3 + 2
			if i0 >= verts.size() or i1 >= verts.size() or i2 >= verts.size():
				continue
			var nrm := norms[i0] if norms.size() == verts.size() else Vector3.UP
			if (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0]).dot(nrm) > 0.0:
				agree_pos += 1
			tested += 1
		var godot_cross_aligned := agree_pos * 2 > tested

		parts.append({
			"name": spec.name,
			"joint": spec.joint,
			"mesh": mesh,
			"std_mat": std_mat,
			"rel": rel,
			"origin_m": rel.origin * scale_m,
			"aabb_min_m": aabb_min,
			"aabb_max_m": aabb_max,
			"vertices": verts.size(),
			"triangles": tris,
			"surfaces": mesh.get_surface_count(),
			"has_uv": has_uv,
			"coat": coat,
			"feature": feature,
			"marking": marking,
			"sha256": geometry_hash(mesh),
			"godot_cross_aligned": godot_cross_aligned,
			"index_bad": count_index_bad(verts, indices),
			"degenerate": count_degenerate(verts, indices),
		})
	return parts


func count_index_bad(verts: PackedVector3Array, indices: PackedInt32Array) -> int:
	var bad := 0
	for i in indices:
		if i < 0 or i >= verts.size():
			bad += 1
	return bad


func count_degenerate(verts: PackedVector3Array, indices: PackedInt32Array) -> int:
	var deg := 0
	var n := indices.size() / 3 if indices.size() > 0 else verts.size() / 3
	for t in n:
		var a := indices[t * 3] if indices.size() > 0 else t * 3
		var b := indices[t * 3 + 1] if indices.size() > 0 else t * 3 + 1
		var c := indices[t * 3 + 2] if indices.size() > 0 else t * 3 + 2
		if a >= verts.size() or b >= verts.size() or c >= verts.size():
			continue
		if a == b or b == c or a == c or (verts[b] - verts[a]).cross(verts[c] - verts[a]).length_squared() < 1e-12:
			deg += 1
	return deg


func mtl_text(mat_name: String, coat: Color) -> String:
	return "newmtl %s\nKd %.6f %.6f %.6f\nKa 0.000 0.000 0.000\nKs 0.000 0.000 0.000\nNs 10.0\n" % [
		mat_name, coat.r, coat.g, coat.b]


## 写 OBJ 及同名 .mtl。每个部件以 o <part_name> 开头，usemtl 与 newmtl 一一对应。
## 顶点已换算为角色米制坐标，面绕序按 CCW 外法线输出，vt.v 转为 OBJ 的向上约定。
func write_obj(path: String, mtl_name: String, parts: Array, scale_m: float) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("无法写 OBJ：", path, " err=", FileAccess.get_open_error())
		errors += 1
		return false
	f.store_line("# Nobi & Friends 定稿素体；单位：米；Godot 轴向（+Y 上，+Z 正前）；CCW 外法线。")
	f.store_line("mtllib " + mtl_name)
	var v_offset := 1
	var vt_offset := 1
	var vn_offset := 1
	for part in parts:
		var rel: Transform3D = part.rel
		var norm_basis := rel.basis.inverse().transposed()
		var arrays: Array = part.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if part.has_uv else PackedVector2Array()
		var idx_var: Variant = arrays[Mesh.ARRAY_INDEX]
		var indices := PackedInt32Array(idx_var) if idx_var != null else PackedInt32Array()
		var tris := indices.size() / 3 if indices.size() > 0 else verts.size() / 3
		var use_flip: bool = not bool(part.godot_cross_aligned)

		f.store_line("o " + String(part.name))
		f.store_line("usemtl " + String(part.std_mat.resource_name))
		f.store_line("s 1")
		for v in verts:
			var p: Vector3 = (rel * v) * scale_m
			f.store_line("v %.7f %.7f %.7f" % [p.x, p.y, p.z])
		for uv in uvs:
			f.store_line("vt %.7f %.7f" % [uv.x, 1.0 - uv.y])
		for n in norms:
			var wn: Vector3 = (norm_basis * n).normalized()
			f.store_line("vn %.7f %.7f %.7f" % [wn.x, wn.y, wn.z])
		for t in tris:
			var a := indices[t * 3] if indices.size() > 0 else t * 3
			var b := indices[t * 3 + 1] if indices.size() > 0 else t * 3 + 1
			var c := indices[t * 3 + 2] if indices.size() > 0 else t * 3 + 2
			if use_flip:
				var tmp := b
				b = c
				c = tmp
			if uvs.size() == verts.size() and norms.size() == verts.size():
				f.store_line("f %d/%d/%d %d/%d/%d %d/%d/%d" % [
					a + v_offset, a + vt_offset, a + vn_offset,
					b + v_offset, b + vt_offset, b + vn_offset,
					c + v_offset, c + vt_offset, c + vn_offset])
			elif norms.size() == verts.size():
				f.store_line("f %d//%d %d//%d %d//%d" % [
					a + v_offset, a + vn_offset, b + v_offset, b + vn_offset, c + v_offset, c + vn_offset])
			else:
				f.store_line("f %d %d %d" % [a + v_offset, b + v_offset, c + v_offset])
		v_offset += verts.size()
		vt_offset += uvs.size() if uvs.size() == verts.size() else 0
		vn_offset += norms.size() if norms.size() == verts.size() else 0
	f.close()

	var mf := FileAccess.open(path.get_basename() + ".mtl", FileAccess.WRITE)
	if mf == null:
		printerr("无法写 MTL：", path.get_basename() + ".mtl")
		errors += 1
		return false
	for part in parts:
		mf.store_string(mtl_text(String(part.std_mat.resource_name), part.coat))
	mf.close()
	return true


func run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var manifest := {
		"generator": "tools/export_nobi_meshes.gd",
		"unit": "meter",
		"coordinate_system": "Godot local (+Y up, +Z front, X follows project left_hand/right_hand convention)",
		"origin": "ground center (x=0, y=feet bottom, z=0)",
		"base_unit_m_per_local_unit": Cast.HOME_UNIT,
		"studio_unit_m_per_local_unit": Cast.STUDIO_UNIT,
		"heroes": {},
	}
	var order := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
	for i in order.size():
		var hero: String = order[i]
		if Cast.HEROES[i] != hero:
			errors += 1
			printerr("角色顺序与 friend_models 不一致：", hero)
			continue
		var ratio: float = Cast.RATIO[i]
		var scale_m := Cast.HOME_UNIT * ratio
		var actor: Node3D = Cast.make(i)
		root.add_child(actor)
		# 不调用 animate()，直接取 _ready() 建立的定稿静止关节变换
		var parts := collect_parts(actor, hero, scale_m)

		# 组装 GLB 导出节点树（节点名严格等于部件名，变换为米制）
		# 先取下原 actor，避免同名节点被自动改名，保证根节点与部件名干净
		root.remove_child(actor)
		actor.free()
		var export_root := Node3D.new()
		export_root.name = hero
		root.add_child(export_root)
		for part in parts:
			var mi := MeshInstance3D.new()
			mi.name = String(part.name)
			mi.mesh = part.mesh
			mi.material_override = part.std_mat
			var rel: Transform3D = part.rel
			mi.transform = Transform3D(rel.basis * scale_m, rel.origin * scale_m)
			export_root.add_child(mi)

		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		var err := gltf.append_from_scene(export_root, state)
		if err != OK:
			errors += 1
			printerr("GLB append_from_scene 失败：", hero, " err=", err)
		else:
			err = gltf.write_to_filesystem(state, out_dir + "/" + hero + ".glb")
			if err != OK:
				errors += 1
				printerr("GLB 写出失败：", hero, " err=", err)

		# 组合 OBJ + 每部件独立 OBJ（统一采用角色米制坐标，独立载入也能对齐）
		write_obj(out_dir + "/" + hero + ".obj", hero + ".mtl", parts, scale_m)
		var parts_dir := out_dir + "/" + hero + "/parts"
		DirAccess.make_dir_recursive_absolute(parts_dir)
		var part_entries := []
		var h_min := Vector3(1e20, 1e20, 1e20)
		var h_max := Vector3(-1e20, -1e20, -1e20)
		var total_v := 0
		var total_tris := 0
		for part in parts:
			h_min = h_min.min(part.aabb_min_m)
			h_max = h_max.max(part.aabb_max_m)
			total_v += int(part.vertices)
			total_tris += int(part.triangles)
			if part.index_bad > 0 or (hero == "Bibi" and part.name == "head" and part.degenerate > 0):
				errors += 1
				printerr("网格索引或 Bibi 定稿头模退化异常：", hero, "/", part.name, " bad=", part.index_bad, " deg=", part.degenerate)
			# 注：Godot 原生 SphereMesh 与 _loft 在极点自带重合顶点退化面（球 96、放样头 112），
			# 记为原始统计值供后续拓扑整理参考，不作为导出失败。Bibi 定稿头模退化必须为 0。
			write_obj(parts_dir + "/" + String(part.name) + ".obj", String(part.name) + ".mtl", [part], scale_m)
			part_entries.append({
				"name": part.name,
				"joint": part.joint,
				"vertices": part.vertices,
				"triangles": part.triangles,
				"surfaces": part.surfaces,
				"has_uv": part.has_uv,
				"source_degenerate_tris": part.degenerate,
				"origin_m": v3_json(part.origin_m),
				"aabb_min_m": v3_json(part.aabb_min_m),
				"aabb_max_m": v3_json(part.aabb_max_m),
				"transform_basis_m": v3_json(part.rel.basis.x * scale_m) + v3_json(part.rel.basis.y * scale_m) + v3_json(part.rel.basis.z * scale_m),
				"transform_origin_m": v3_json(part.rel.origin * scale_m),
				"coat_srgb_hex": srgb_to_hex(part.coat),
				"feature": part.feature,
				"marking": part.marking,
				"sha256": part.sha256,
				"obj": "parts/" + String(part.name) + ".obj",
			})
			if hero == "Bibi" and part.name == "head" and part.sha256 != BIBI_HEAD_SHA256:
				errors += 1
				printerr("Bibi 头模 SHA-256 与定稿不一致：", part.sha256)

		manifest.heroes[hero] = {
			"hero": hero,
			"team_ratio": ratio,
			"scale_m_per_local_unit": scale_m,
			"vertex_count": total_v,
			"triangle_count": total_tris,
			"aabb_min_m": v3_json(h_min),
			"aabb_max_m": v3_json(h_max),
			"height_m": snappedf(h_max.y - h_min.y, 0.000001),
			"glb": hero + ".glb",
			"obj": hero + ".obj",
			"parts": part_entries,
		}
		print("EXPORTED ", hero, " parts=", parts.size(), " verts=", total_v, " tris=", total_tris,
			" aabb_min_m=", h_min, " aabb_max_m=", h_max, " height_m=", snappedf(h_max.y - h_min.y, 0.000001))
		export_root.free()

	var jf := FileAccess.open(out_dir + "/manifest.json", FileAccess.WRITE)
	if jf == null:
		errors += 1
		printerr("无法写 manifest.json")
	else:
		jf.store_string(JSON.stringify(manifest, "  ", false) + "\n")
		jf.close()
	print("CAST_EXPORT_DONE dir=", out_dir, " errors=", errors)
	quit(1 if errors > 0 else 0)
