extends SceneTree
## 离线提取五小只圣诞定稿（legacy 21，gala.gd）的独立衣片几何与材质参数。
## 只读游戏源码与素体，不写 game/art、不改目录与适配器。
## 用法（全程后台静音、独立 APPDATA、只允许写入 kimi_holiday26 下）：
##   Godot --headless --audio-driver Dummy --path game --script <本文件绝对路径> -- --out=<kimi_holiday26/extracted> [--only=nobi,bobo]

const Models = preload("res://nobi_study/friend_models.gd")
const WardrobeScript = preload("res://nobi_study/wardrobe.gd")
const Gala = preload("res://nobi_study/atelier/gala.gd")

const OUT_ROOT := "res://builds/verify/kimi_holiday26/"
const ORDER := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]


func _initialize() -> void:
	_run.call_deferred()


func _fail(msg: String) -> void:
	printerr("HOLIDAY_EXTRACT_FAIL ", msg)
	quit(2)


func _hex_of(c: Color) -> String:
	return "%02x%02x%02x" % [roundi(clampf(c.r, 0.0, 1.0) * 255.0), roundi(clampf(c.g, 0.0, 1.0) * 255.0), roundi(clampf(c.b, 0.0, 1.0) * 255.0)]


func _v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _run() -> void:
	var root_prefix := ProjectSettings.globalize_path(OUT_ROOT).replace("\\", "/").to_lower()
	var appdata := OS.get_environment("APPDATA").replace("\\", "/").to_lower()
	if AudioServer.get_driver_name() != "Dummy" or DisplayServer.get_name() != "headless":
		_fail("requires --headless and --audio-driver Dummy")
		return
	if appdata == "" or not appdata.begins_with(root_prefix + "appdata"):
		_fail("APPDATA must be inside kimi_holiday26/appdata: " + appdata)
		return
	if not FileAccess.file_exists("res://nobi_study/atelier/gala.gd"):
		_fail("run with --path game")
		return

	var out_arg := "res://builds/verify/kimi_holiday26/extracted"
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_arg = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			for part in a.trim_prefix("--only=").split(",", false):
				only.append(part.strip_edges().to_lower())
	var out_global := ProjectSettings.globalize_path(out_arg).replace("\\", "/").trim_suffix("/")
	if not (out_global.to_lower() + "/").begins_with(root_prefix):
		_fail("out path outside kimi_holiday26: " + out_global)
		return
	DirAccess.make_dir_recursive_absolute(out_global)

	var wardrobe := WardrobeScript.new()
	var manifest := {
		"generator": "tools/bake/holiday_outfits.gd",
		"engine": Engine.get_version_info().string,
		"unit_note": "positions in Cast root-local design pixels (+Y up, +Z front, +X screen right); convert to rig meters by * (HOME_UNIT*ratio) and Blender g_to_bl",
		"home_unit": Models.HOME_UNIT,
		"heroes": {},
	}
	var total_pieces := 0
	var total_tris := 0
	var errors: Array = []

	for hero in ORDER:
		if not only.is_empty() and hero.to_lower() not in only:
			continue
		var idx := Models.HEROES.find(hero)
		var actor: Node3D = Models.make(idx)
		root.add_child(actor)
		# 不调用 animate：沿用 _ready 定稿静止关节变换（与 cast_raw/rig 素体来源一致）。
		var joints_info := {}
		if hero == "Yesbi":
			joints_info["root"] = {"origin": _v3(actor.root_joint.position), "basis_x": _v3(actor.root_joint.basis.x), "scale": _v3(actor.root_joint.scale)}
			if actor.root_joint.position.distance_to(Vector3(0, 102, 0)) > 0.05 or not actor.root_joint.basis.is_equal_approx(Basis.IDENTITY):
				errors.append(hero + " unexpected root_joint rest")
		else:
			joints_info["head"] = {"origin": _v3(actor.parts.head.position), "basis_x": _v3(actor.parts.head.basis.x)}
			joints_info["body"] = {"origin": _v3(actor.parts.body.position), "basis_x": _v3(actor.parts.body.basis.x)}
			if actor.parts.head.position.distance_to(Vector3(0, 109, 0)) > 0.05 or not actor.parts.head.basis.is_equal_approx(Basis.IDENTITY):
				errors.append(hero + " unexpected head rest")
			if actor.parts.body.position.distance_to(Vector3(0, 39, 0)) > 0.05 or not actor.parts.body.basis.is_equal_approx(Basis.IDENTITY):
				errors.append(hero + " unexpected body rest")
			if not actor.ear_motion.is_equal_approx(Transform3D.IDENTITY):
				errors.append(hero + " ear_motion not identity at rest")
		var base_meshes := actor.find_children("*", "MeshInstance3D", true, false).size()

		for slot in range(1, 6):
			wardrobe.change(actor, slot, 21)

		var bin_bytes := PackedByteArray()
		var pieces: Array = []
		var slots_found: Array = []
		var ratio: float = Models.RATIO[idx]

		for slot in range(1, 6):
			var joint: Node3D = actor.root_joint if hero == "Yesbi" else (actor.parts.head if slot in [2, 5] else actor.parts.body)
			var place: String = WardrobeScript.PLACE[slot]
			var part: Node3D = joint.get_node_or_null(place)
			if part == null:
				continue
			slots_found.append(slot)
			var mis := part.find_children("*", "MeshInstance3D", true, false)
			var group_i := 0
			for mi_node in mis:
				var mi := mi_node as MeshInstance3D
				if mi.mesh == null:
					continue
				var rel: Transform3D = actor.global_transform.affine_inverse() * mi.global_transform
				var nb := rel.basis.inverse().transposed()
				var mat := mi.material_override as ShaderMaterial
				var dye := Color.WHITE
				var trim := Color("fff1ce")
				var weave := 0
				var edge := 0.0
				if mat != null:
					var dv = mat.get_shader_parameter("dye")
					if dv is Color:
						dye = dv
					var tv = mat.get_shader_parameter("trim")
					if tv is Color:
						trim = tv
					var wv = mat.get_shader_parameter("weave")
					if wv != null:
						weave = int(wv)
					if mat.next_pass != null:
						var ep = mat.next_pass.get_shader_parameter("thickness")
						if ep != null:
							edge = float(ep)
				var color_hex := _hex_of(dye)
				var accent_hex := _hex_of(trim)
				for surf in mi.mesh.get_surface_count():
					var arrays := mi.mesh.surface_get_arrays(surf)
					var vv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					if vv.is_empty():
						continue
					var nn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
					var uv_var: Variant = arrays[Mesh.ARRAY_TEX_UV]
					var uu := PackedVector2Array(uv_var) if uv_var != null else PackedVector2Array()
					if uu.size() != vv.size():
						uu = PackedVector2Array()
						uu.resize(vv.size())
					var ii := PackedInt32Array()
					var idx_var: Variant = arrays[Mesh.ARRAY_INDEX]
					if idx_var != null:
						ii = PackedInt32Array(idx_var)
					else:
						for k in vv.size():
							ii.append(k)
					var tv_arr := PackedVector3Array()
					var tn_arr := PackedVector3Array()
					var mn := Vector3(1e20, 1e20, 1e20)
					var mx := Vector3(-1e20, -1e20, -1e20)
					for k in vv.size():
						var p: Vector3 = rel * vv[k]
						tv_arr.append(p)
						var nrm := Vector3(0, 1, 0) if nn.size() != vv.size() else (nb * nn[k]).normalized()
						tn_arr.append(nrm)
						mn = Vector3(minf(mn.x, p.x), minf(mn.y, p.y), minf(mn.z, p.z))
						mx = Vector3(maxf(mx.x, p.x), maxf(mx.y, p.y), maxf(mx.z, p.z))
					var b_v := tv_arr.to_byte_array()
					var b_n := tn_arr.to_byte_array()
					var b_uv := uu.to_byte_array()
					var b_i := ii.to_byte_array()
					var off_v := bin_bytes.size()
					bin_bytes.append_array(b_v)
					var off_n := bin_bytes.size()
					bin_bytes.append_array(b_n)
					var off_uv := bin_bytes.size()
					bin_bytes.append_array(b_uv)
					var off_i := bin_bytes.size()
					bin_bytes.append_array(b_i)
					var tris := ii.size() / 3
					total_tris += tris
					pieces.append({
						"slot": slot,
						"part_name": place,
						"group_index": group_i,
						"color": color_hex,
						"accent": accent_hex,
						"weave": weave,
						"edge": snappedf(edge, 0.001),
						"verts": vv.size(),
						"tris": tris,
						"v_off": off_v,
						"n_off": off_n,
						"uv_off": off_uv,
						"i_off": off_i,
						"aabb_min_px": _v3(mn),
						"aabb_max_px": _v3(mx),
					})
				group_i += 1
			total_pieces += mis.size()

		slots_found.sort()
		var expected_slots: Array = Gala.SLOTS[hero].duplicate()
		expected_slots.sort()
		if slots_found != expected_slots:
			errors.append("%s slots mismatch got %s expected %s" % [hero, str(slots_found), str(expected_slots)])

		# 验证脱下 21 后素体网格数完全还原，不残留衣片。
		for slot in range(1, 6):
			wardrobe.change(actor, slot, 0)
		var after_meshes := actor.find_children("*", "MeshInstance3D", true, false).size()
		if after_meshes != base_meshes:
			errors.append("%s residual meshes after undress %d != %d" % [hero, after_meshes, base_meshes])
		root.remove_child(actor)
		actor.free()

		var key: String = hero.to_lower()
		var bin_name := "%s_021_src.bin" % key
		var jf := FileAccess.open(out_global.path_join(bin_name), FileAccess.WRITE)
		if jf == null:
			errors.append("cannot write " + bin_name)
		else:
			jf.store_buffer(bin_bytes)
			jf.close()
		var sum_tris := 0
		for p in pieces:
			sum_tris += int(p.tris)
		manifest.heroes[key] = {
			"hero": hero,
			"oid": "outfit_021_" + key,
			"ratio": ratio,
			"scale_m_per_px": Models.HOME_UNIT * ratio,
			"slots": slots_found,
			"slot_ids": Gala.SLOTS[hero],
			"joints": joints_info,
			"bin": bin_name,
			"bin_bytes": bin_bytes.size(),
			"mesh_groups": pieces.size(),
			"raw_tris": sum_tris,
			"pieces": pieces,
		}
		print("EXTRACTED %s slots=%s groups=%d raw_tris=%d bin_bytes=%d" % [hero, str(slots_found), pieces.size(), sum_tris, bin_bytes.size()])

	manifest["errors"] = errors
	var mf := FileAccess.open(out_global.path_join("extract_manifest.json"), FileAccess.WRITE)
	if mf == null:
		_fail("cannot write manifest")
		return
	mf.store_string(JSON.stringify(manifest, "\t", false) + "\n")
	mf.close()
	if not errors.is_empty():
		_fail(str(errors))
		return
	print("HOLIDAY_EXTRACT_OK heroes=%d groups=%d raw_tris=%d out=%s" % [manifest.heroes.size(), total_pieces, total_tris, out_global])
	quit(0)
