extends SceneTree
## 从 verify_snow_wardrobe.ps1 运行。骨骼空间逐顶点检查只筛查错绑、脱离和异常变形。
## 渲染另取同姿态对照，像素变化不等同于版型、穿模、遮脸或造型验收。

const Rig = preload("res://nobi_study/rig_adapter.gd")
const Spec = preload("res://art/outfit_spec.gd")
const Assets = preload("res://art/asset_loader.gd")
const Models = preload("res://nobi_study/friend_models.gd")
const Wardrobe = preload("res://nobi_study/wardrobe.gd")
const Designs = preload("res://nobi_study/atelier/designs.gd")
const STEPS := 8
var work: String
var report: FileAccess
var failures := 0
var counts := {}
var cases := []

func _init() -> void:
	_run.call_deferred()

func _record(kind: String, key: String, errors: Array, data: Dictionary) -> void:
	counts[kind] = counts.get(kind, 0) + 1
	data.merge({"kind":kind, "key":key, "errors":errors})
	report.store_line(JSON.stringify(data))
	if not errors.is_empty():
		failures += 1
		print("FAIL ", kind, " ", key, " ", errors)

func _run() -> void:
	work = OS.get_environment("APPDATA").replace("\\", "/").get_base_dir()
	var base := ProjectSettings.globalize_path("res://builds/verify/wardrobe050/").replace("\\", "/")
	var review := "--review" in OS.get_cmdline_user_args()
	if not work.begins_with(base) or review == (DisplayServer.get_name() == "headless"):
		printerr("Use verify_snow_wardrobe.ps1 with an isolated profile and display.")
		quit(2)
		return
	report = FileAccess.open(work.path_join("results.jsonl"), FileAccess.WRITE)
	var errors := []
	var ids := {}
	var named := 0
	for item in Spec.load_catalog(true):
		if item.id.is_empty() or ids.has(item.id) or item.heroes.is_empty() or item.hero not in item.heroes:
			errors.append("invalid item " + item.id)
		ids[item.id] = true
		for hero in item.heroes:
			if hero not in Models.HEROES or item.heroes.count(hero) != 1:
				errors.append("invalid hero " + str(hero))
				continue
			cases.append({"item":item, "hero":hero, "shared":false})
			named += 1
	if ids.size() != 84 or named != 85:
		errors.append("expected 84 ids and 85 designated pairs")
	# 共享版型单独统计，不替代指定角色。
	for item in Spec.load_catalog():
		if item.rabbit_shared:
			for hero in ["Nobi", "Bobo", "Bibi"]:
				if hero not in item.heroes:
					cases.append({"item":item, "hero":hero, "shared":true})
	_record("catalog", "0.5.0", errors, {"items":ids.size(), "designated":named,
		"shared":cases.size()-named, "engine":Engine.get_version_info().string})
	if review:
		await _render()
	else:
		await _fit()
		_legacy()
	var expected := {"designated":85, "shared":102, "rig":5}
	if review:
		expected.merge({"legacy_view":75, "swap_view":5, "control":5})
	else:
		expected.merge({"legacy":75, "legacy_total":1, "body":5, "rotation":cases.size() + 5})
	for kind in expected:
		if counts.get(kind, 0) != expected[kind]:
			print("INCOMPLETE ", kind, " expected ", expected[kind])
			failures += 1
	report.close()
	print("WARDROBE_%s %s failures=%d" % ["RENDER" if review else "FIT", JSON.stringify(counts), failures])
	quit(1 if failures else 0)

func _spawn(parent: Node, hero: String) -> RigAdapter:
	var rig := Rig.spawn_default_glb(hero)
	if not rig or rig.backend() != Rig.Backend.SKELETON_GLB or rig.hero_id() != hero:
		_record("rig", hero, ["spawn failed or legacy fallback"], {})
		if rig:
			rig.free()
		return null
	parent.add_child(rig)
	var players := rig.find_children("*", "AnimationPlayer", true, false)
	var skeletons := rig.find_children("*", "Skeleton3D", true, false)
	if players.size() != 1 or skeletons.size() != 1 or not players[0].has_animation("walk"):
		_record("rig", hero, ["missing single skeleton/player or walk"], {})
		rig.free()
		return null
	var player: AnimationPlayer = players[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	rig.play(&"walk", -1, 1.0, 0.0)
	var sk: Skeleton3D = skeletons[0]
	var errors := []
	var moved := []
	for bone in ["Head", "Spine", "Pelvis", "PawL", "PawR", "FootL", "FootR"]:
		var idx := sk.find_bone(bone)
		if idx < 0:
			errors.append("missing " + bone)
			continue
		rig.seek(0)
		var start := sk.get_bone_global_pose(idx)
		for k in range(1, STEPS):
			rig.seek(k * rig.action_length(&"walk") / STEPS)
			var pose := sk.get_bone_global_pose(idx)
			if not pose.is_finite():
				errors.append("invalid pose " + bone)
			elif not pose.is_equal_approx(start) and bone not in moved:
				moved.append(bone)
	if player.current_animation != "walk" or not ("FootL" in moved and "FootR" in moved):
		errors.append("walk did not animate both feet")
	_record("rig", hero, errors, {"moving_joints":moved, "length":rig.action_length(&"walk"),
		"bones":sk.get_concatenated_bone_names(), "path":Rig.DEFAULT_GLBS[hero]})
	return rig

func _meshes(node: Node, skip := []) -> Array:
	var result := []
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		if mesh not in skip:
			result.append(mesh)
	return result

func _replace(rig: RigAdapter, base: Array, previous: String, oid: String) -> Array:
	var old := _meshes(rig, base)
	var ok := rig.wear_outfit_id(oid)
	var stale := []
	var errors := []
	for mesh in old:
		if is_instance_valid(mesh) and mesh.is_inside_tree() and mesh.is_visible_in_tree():
			stale.append([mesh.name, mesh.is_queued_for_deletion()])
	if not stale.is_empty():
		errors.append("old visible before frame flush")
	var now := _meshes(rig, base + old)
	if not ok or now.is_empty() != oid.is_empty():
		errors.append("wear/clear failed")
	if not rig.wear_outfit_id(oid) or _meshes(rig, base + old) != now:
		errors.append("repeat changed nodes")
	await process_frame
	if _meshes(rig, base) != now:
		errors.append("unexpected meshes next frame")
	_record("rotation", "%s/%s -> %s" % [rig.hero_id(), previous, oid], errors,
		{"visible_old_queued":stale, "new_count":now.size(), "next_count":_meshes(rig, base).size()})
	return _meshes(rig, base)

# Godot 的 ARRAY_BONES 索引指向 Skin 槽。命名绑定合法时 get_bind_bone 可为 -1。
func _resolve(skin: Skin, slot: int, sk: Skeleton3D) -> int:
	var label := skin.get_bind_name(slot)
	return sk.find_bone(label) if label != &"" else skin.get_bind_bone(slot)

func _part(mesh: MeshInstance3D, sk: Skeleton3D, src: MeshInstance3D, errors: Array) -> Dictionary:
	var tag := str(mesh.name)
	var skin := mesh.skin
	if not mesh.mesh or not skin or not mesh.get_skin_reference() or mesh.get_node_or_null(mesh.skeleton) != sk \
			or not mesh.is_visible_in_tree() or not mesh.transform.is_equal_approx(Transform3D.IDENTITY):
		errors.append(tag + " invalid mesh, visibility or skeleton")
		return {}
	var source_sk := src.get_node_or_null(src.skeleton) as Skeleton3D
	if not src.skin or not source_sk or src.skin.get_bind_count() != skin.get_bind_count():
		errors.append(tag + " missing source binding")
		return {}
	var indices := []
	var used := {}
	var surfaces := []
	var num := 0
	for slot in skin.get_bind_count():
		var idx := _resolve(skin, slot, sk)
		var original := _resolve(src.skin, slot, source_sk)
		if idx < 0 or idx >= sk.get_bone_count() or original < 0 or original >= source_sk.get_bone_count() \
				or sk.get_bone_name(idx) != source_sk.get_bone_name(original):
			errors.append("%s slot=%d target=%d source=%d" % [tag, slot, idx, original])
			return {}
		indices.append(idx)
	for surface in mesh.mesh.get_surface_count():
		var a := mesh.mesh.surface_get_arrays(surface)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var b = a[Mesh.ARRAY_BONES]
		var w = a[Mesh.ARRAY_WEIGHTS]
		if v.is_empty() or b == null or w == null or b.size() != w.size() or b.size() not in [4*v.size(), 8*v.size()]:
			errors.append(tag + " missing vertex weights")
			return {}
		var stride: int = b.size() / v.size()
		for i in v.size():
			var total := 0.0
			for j in range(i*stride, (i+1)*stride):
				if not is_finite(w[j]) or w[j] < 0 or b[j] < 0 or b[j] >= indices.size():
					errors.append("%s invalid weight/index at %d/%d" % [tag, surface, i])
					return {}
				total += w[j]
				if w[j] > 0:
					used[b[j]] = str(sk.get_bone_name(indices[b[j]]))
			if absf(total-1) > 0.001 or not v[i].is_finite():
				errors.append("%s vertex %d/%d sum=%f" % [tag, surface, i, total])
				return {}
		num += v.size()
		surfaces.append({"v":v, "b":b, "w":w, "stride":stride})
	var drift := 0.0
	for slot in used:
		var delta := sk.get_bone_global_rest(indices[slot]) * skin.get_bind_pose(slot)
		drift = maxf(drift, delta.origin.length())
		for axis in 3:
			drift = maxf(drift, (delta.basis[axis] - Basis.IDENTITY[axis]).length())
		if not delta.is_finite():
			errors.append(tag + " invalid inverse bind")
	if drift > 0.001 or used.is_empty():
		errors.append("%s rest mismatch %.6f" % [tag, drift])
	return {"skin":skin, "indices":indices, "surfaces":surfaces, "used":used,
		"stats":{"vertices":num, "joints":used, "rest_error":drift, "bounds":[]}}

func _bounds(part: Dictionary, sk: Skeleton3D) -> AABB:
	var poses := []
	poses.resize(part.indices.size())
	for slot in part.used:
		poses[slot] = sk.get_bone_global_pose(part.indices[slot]) * part.skin.get_bind_pose(slot)
	var box := AABB()
	var first := true
	for surface in part.surfaces:
		var v: PackedVector3Array = surface.v
		var w: PackedFloat32Array = surface.w
		var b: PackedInt32Array = surface.b
		var stride: int = surface.stride
		for i in v.size():
			var p := Vector3.ZERO
			for j in range(i*stride, (i+1)*stride):
				if w[j] > 0:
					p += (poses[b[j]] * v[i]) * w[j]
			if not p.is_finite():
				return AABB()
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box

func _sample(rig: RigAdapter, sk: Skeleton3D, part: Dictionary, body: Array, errors: Array, tag: String) -> Array:
	var boxes := []
	var moved := false
	for k in STEPS:
		rig.seek(k * rig.action_length(&"walk") / STEPS)
		var box := _bounds(part, sk)
		if not box.is_finite() or not box.has_volume():
			errors.append("%s invalid bounds step %d" % [tag, k])
			break
		if not body.is_empty():
			# 身高的 30% 余量容纳帽饰与背包，仅拦截明显脱离；非三角面碰撞判定。
			var ref_box: AABB = body[k]
			if not ref_box.grow(ref_box.size.y * 0.30).encloses(box):
				errors.append("%s outside body margin step %d" % [tag, k])
		if k > 0:
			var first: AABB = boxes[0]
			moved = moved or not first.is_equal_approx(box)
			var height: float = body[k].size.y if body else first.size.y
			if box.get_center().distance_to(first.get_center()) > 0.2 * height:
				errors.append("%s excessive displacement step %d" % [tag, k])
		boxes.append(box)
		part.stats.bounds.append([str(box.position), str(box.end)])
	if not moved:
		errors.append(tag + " no walk motion")
	return boxes

func _fit() -> void:
	for hero in Models.HEROES:
		var rig := _spawn(root, hero)
		if not rig:
			continue
		var base := _meshes(rig)
		var sk: Skeleton3D = rig.find_children("*", "Skeleton3D", true, false)[0]
		var errors := []
		var body := []
		if base.size() == 1:
			var part := _part(base[0], sk, base[0], errors)
			if part:
				body = _sample(rig, sk, part, [], errors, hero)
				_record("body", hero, errors, part.stats)
		if body.size() != STEPS:
			_record("body_missing", hero, ["cannot establish reference envelope"], {})
			rig.free()
			continue
		var previous := ""
		for c in cases:
			if c.hero != hero:
				continue
			var item: Dictionary = c.item
			var meshes := await _replace(rig, base, previous, item.id)
			previous = item.id
			errors = []
			var stats := {}
			var lowest := INF
			var src := Assets.instantiate(item.glb_path)
			var originals := _meshes(src) if src else []
			for mesh: MeshInstance3D in meshes:
				var idx := originals.find_custom(func(m): return m.mesh == mesh.mesh)
				if idx < 0:
					errors.append("unexpected mesh " + str(mesh.name))
					continue
				var part := _part(mesh, sk, originals.pop_at(idx), errors)
				if part.is_empty():
					continue
				var tag := str(mesh.name)
				var joints: Array = part.used.values()
				var expected := ["Pelvis", "Spine", "Neck"]
				match tag.get_slice("_", tag.count("_")):
					"Headgear", "FaceWear", "Headphone": expected = ["Head"]
					"Bottom": expected = ["Pelvis", "Spine"]
					"Neck": expected = ["Spine" if hero == "Yesbi" else "Neck"]
				for joint in joints:
					if joint not in expected:
						errors.append(tag + " unexpected " + joint)
				var boxes := _sample(rig, sk, part, body, errors, tag)
				for k in boxes.size():
					lowest = minf(lowest, (boxes[k].position.y - body[k].position.y) / body[k].size.y)
				stats[tag] = part.stats
			# 不强制分件或网格名。目录含下装，而整个周期没有一个衣装顶点到达下半身即缺件。
			if item.raw.slot_ids.has("4") and lowest > 0.5:
				errors.append("slot 4 missing lower geometry, min_y/height=%.3f" % lowest)
			if originals or stats.is_empty() or stats.size() != meshes.size():
				errors.append("missing or duplicate clothing mesh")
			if src:
				src.free()
			_record("shared" if c.shared else "designated", hero + "/" + item.id, errors,
				{"parts":stats, "slots":item.raw.slot_ids.keys(), "lowest_fraction":lowest})
		await _replace(rig, base, previous, "")
		rig.free()

func _legacy() -> void:
	var wardrobe := Wardrobe.new()
	var passed := 0
	var fallback := 0
	for id in Designs.ROWS:
		var ok := true
		var module := Designs.module(id)
		var spec := Spec.get_by_legacy(id)
		if not module:
			fallback += 1
		for who in Designs.models(id):
			var actor := Models.make(who)
			root.add_child(actor)
			actor.animate({}, "smile", 0, false)
			var base := _meshes(actor)
			var slots := []
			var errors := []
			if spec.is_empty() or actor.hero not in spec.heroes:
				errors.append("legacy/catalog hero mismatch")
			for slot in range(1, 6):
				wardrobe.change(actor, slot, id)
				var joint: Node3D = actor.parts.head if slot in [2, 5] else actor.parts.body
				var cloth := joint.get_node_or_null(Wardrobe.PLACE[slot])
				if not cloth:
					continue
				slots.append(slot)
				if _meshes(cloth).is_empty():
					errors.append("empty slot %d" % slot)
				if not module and (cloth.get_child_count() != 1 or cloth.get_child(0).get_meta(
						"art_asset_source", "") != spec.get("glb_path", "")):
					errors.append("wrong fallback source")
			var meshes := _meshes(actor, base)
			if not slots or not meshes:
				errors.append("empty outfit")
			if module and "SLOTS" in module and slots != module.SLOTS[id]:
				errors.append("wrong module slots")
			if not module and not spec.is_empty():
				var keys: Array = spec.raw.slot_ids.keys().map(func(s): return int(s))
				if slots != [keys.min()]:
					errors.append("fallback must occupy the first slot once")
			for mesh in meshes:
				if not mesh.mesh or not mesh.is_visible_in_tree() or not mesh.global_transform.is_finite():
					errors.append("invalid mesh " + str(mesh.name))
			for slot in range(1, 6):
				wardrobe.change(actor, slot, 0)
			if _meshes(actor) != base:
				errors.append("residual meshes")
			_record("legacy", "%s/%d" % [actor.hero, id], errors,
				{"fallback":not module, "slots":slots, "meshes":meshes.size()})
			ok = ok and errors.is_empty()
			actor.free()
		if ok:
			passed += 1
	_record("legacy_total", "ROWS", [] if passed == 74 and Designs.ROWS.size() == 74 else ["incomplete"],
		{"passed":passed, "fallback":fallback, "module":Designs.ROWS.size()-fallback})

# 固定灯光和相机，不使用阴影、时间抖动或逐帧曝光。像素差只计 RGB 至少一通道相差 8 以上。
const SIDE := 320
const VIEWS := [0, 90, 180, -90]
var stage: SubViewport
var eye: Camera3D
var caption: Label
var sheets := {}
var row_count := {}

func _studio() -> void:
	stage = SubViewport.new()
	stage.size = Vector2i(SIDE, SIDE)
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	eye = Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = 314
	eye.far = 2000
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color("66758b")
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	eye.environment.ambient_light_color = Color.WHITE
	eye.environment.ambient_light_energy = 0.68
	stage.add_child(eye)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42, -30, 0)
	light.light_energy = 1.0
	stage.add_child(light)
	caption = Label.new()
	caption.position = Vector2(5, SIDE - 26)
	caption.add_theme_font_size_override("font_size", 16)
	stage.add_child(caption)

func _view(index: int, rig: RigAdapter) -> void:
	var angle := deg_to_rad(VIEWS[index])
	var center := Vector3(0, 116, 0)
	eye.look_at_from_position(center + Vector3(sin(angle), 0.045, cos(angle))*700, center)
	if rig:
		rig.seek(index * rig.action_length(&"walk") / VIEWS.size())

func _shot() -> Image:
	await RenderingServer.frame_post_draw
	var img := stage.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img

func _changed(a: Image, b: Image) -> int:
	var x := a.get_data().to_int32_array()
	var y := b.get_data().to_int32_array()
	var n := 0
	for i in x.size():
		if x[i] == y[i]:
			continue
		if absi((x[i]&255)-(y[i]&255)) >= 8 or absi(((x[i]>>8)&255)-((y[i]>>8)&255)) >= 8 \
				or absi(((x[i]>>16)&255)-((y[i]>>16)&255)) >= 8:
			n += 1
	return n

func _save(img: Image, filename: String) -> void:
	if img.save_png(work.path_join(filename)) != OK:
		failures += 1
		push_error("cannot save " + filename)

func _sheet(strip: Image, kind: String, filename: String) -> Dictionary:
	_save(strip, filename)
	var index: int = row_count.get(kind, 0)
	var row := index % 6
	if row == 0:
		sheets[kind] = Image.create_empty(SIDE*4, SIDE*6, false, Image.FORMAT_RGBA8)
	var page := "%s_%02d.png" % [kind, 1 + floori(index/6.0)]
	sheets[kind].blit_rect(strip, Rect2i(Vector2i.ZERO, strip.get_size()), Vector2i(0, row*SIDE))
	row_count[kind] = index + 1
	if row == 5:
		_save(sheets[kind], page)
	return {"strip":filename, "page":page, "row":row+1}

# 单独重放一次常规换装，不让强制绘制影响玩家路径。即时读回可能仍是旧帧。
func _swap_view(rig: RigAdapter) -> void:
	var hero := rig.hero_id()
	var first := "outfit_021_" + hero.to_lower()
	var second := "outfit_020_" + hero.to_lower()
	var errors := []
	caption.text = hero + "  021 > 020"
	_view(0, rig)
	if not rig.wear_outfit_id(first):
		errors.append("missing 021")
	await _shot()
	var old := await _shot()
	await process_frame
	if not rig.wear_outfit_id(second):
		errors.append("missing 020")
	RenderingServer.force_draw(false)
	var immediate := stage.get_texture().get_image()
	immediate.convert(Image.FORMAT_RGBA8)
	await process_frame
	if not rig.wear_outfit_id(first):
		errors.append("cannot repeat 021")
	await _shot()
	await process_frame
	if not rig.wear_outfit_id(second):
		errors.append("cannot repeat 020")
	var normal := await _shot()
	var settled := await _shot()
	var strip := Image.create_empty(SIDE*4, SIDE, false, Image.FORMAT_RGBA8)
	for i in 4:
		strip.blit_rect([old, immediate, normal, settled][i], Rect2i(0, 0, SIDE, SIDE), Vector2i(i*SIDE, 0))
	var result := _sheet(strip, "swap", "switch_%s.png" % hero)
	result.immediate_delta = _changed(immediate, settled)
	result.immediate_vs_old = _changed(immediate, old)
	result.normal_delta = _changed(normal, settled)
	result.settled_vs_old = _changed(old, settled)
	if result.settled_vs_old < 8:
		errors.append("swap did not visibly change outfit")
	if result.normal_delta > 0:
		errors.append("ordinary swap differs from settled frame")
	_record("swap_view", hero, errors, result)
	rig.wear_outfit_id("")
	await process_frame

func _capture(actor: Node3D, base: Array, kind: String, oid: String, hero: String) -> void:
	var rig := actor as RigAdapter
	var clothes := _meshes(actor, base)
	var errors := []
	var strip := Image.create_empty(SIDE*4, SIDE, false, Image.FORMAT_RGBA8)
	var pixels := []
	var pieces := {}
	var key := hero + "/" + oid
	caption.text = hero + "   " + oid.trim_prefix("outfit_")
	if clothes.is_empty():
		errors.append("no clothing")
	for i in VIEWS.size():
		_view(i, rig)
		await _shot()
		var full := await _shot()
		strip.blit_rect(full, Rect2i(0, 0, SIDE, SIDE), Vector2i(i*SIDE, 0))
		if rig and clothes.size() > 1:
			# 对每个衣片单独做消融对照，避免帽子可见而衣身完全藏在体内仍报整套通过。
			for mesh in clothes:
				if not mesh.visible:
					errors.append("hidden " + str(mesh.name))
					continue
				mesh.hide()
				var without := await _shot()
				mesh.show()
				if not pieces.has(mesh.name):
					pieces[mesh.name] = []
				pieces[mesh.name].append(_changed(full, without))
		var visible := []
		for mesh in clothes:
			if mesh.visible:
				visible.append(mesh)
				mesh.hide()
		var bare := await _shot()
		pixels.append(_changed(full, bare))
		for mesh in visible:
			mesh.show()
		if rig and clothes.size() == 1:
			pieces[clothes[0].name] = pixels
	if pixels.max() < 8:
		errors.append("no reliable outfit pixels")
	for name in pieces:
		if pieces[name].max() < 8:
			errors.append("no reliable pixels " + str(name))
	var result := _sheet(strip, kind, "%s_%s_%s.png" % [kind, hero, oid])
	result.outfit_pixels = pixels
	result.piece_pixels = pieces
	_record(kind, key, errors, result)

func _render() -> void:
	_studio()
	_record("camera", "walk", [], {"yaw":VIEWS, "phase":[0,0.25,0.5,0.75],
		"swap":["021","forced immediate","ordinary end","next frame"], "legacy":"neutral"})
	for hero in Models.HEROES:
		var rig := _spawn(stage, hero)
		if not rig:
			continue
		var base := _meshes(rig)
		var strip := Image.create_empty(SIDE*4, SIDE, false, Image.FORMAT_RGBA8)
		caption.text = hero + "   base"
		for i in VIEWS.size():
			_view(i, rig)
			await _shot()
			strip.blit_rect(await _shot(), Rect2i(0, 0, SIDE, SIDE), Vector2i(i*SIDE, 0))
		_record("control", hero, [], _sheet(strip, "base", "base_%s.png" % hero))
		await process_frame
		await _swap_view(rig)
		for c in cases:
			if c.hero != hero:
				continue
			# frame_post_draw 返回时帧尾删除队列可能尚未处理。统一在 process_frame 换装。
			await process_frame
			if not rig.wear_outfit_id(c.item.id):
				_record("wear", hero+"/"+c.item.id, ["wear failed"], {})
			await process_frame
			await _capture(rig, base, "shared" if c.shared else "designated", c.item.id, hero)
		rig.free()
	var wardrobe := Wardrobe.new()
	for who in Models.HEROES.size():
		var actor := Models.make(who)
		stage.add_child(actor)
		actor.animate({}, "smile", 0, false)
		var base := _meshes(actor)
		for id in Designs.ROWS:
			if who not in Designs.models(id):
				continue
			await process_frame
			for slot in range(1, 6):
				wardrobe.change(actor, slot, id)
			await _capture(actor, base, "legacy_view", str(id), actor.hero)
		actor.free()
	for kind in row_count:
		var count: int = row_count[kind]
		if count % 6:
			var page: Image = sheets[kind]
			page.crop(SIDE*4, (count%6)*SIDE)
			_save(page, "%s_%02d.png" % [kind, ceili(count/6.0)])
	stage.free()
