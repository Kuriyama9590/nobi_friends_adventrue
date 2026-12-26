extends SceneTree
## 用独立的 builds/verify/.../APPDATA 运行 --headless --audio-driver Dummy
## --script res://tests/snow_yard_props.gd -- --free-life
## 在刻意少拷一件的测试副本中加 --expect-missing，检查真实缺件的整组回退。

const Yard := preload("res://snow_street/backyard_handmade.gd")
const Joinery := preload("res://snow_street/winter_joinery.gd")
const Loader := preload("res://art/asset_loader.gd")
const Palette := preload("res://art/shared_materials.gd")
const ORIGIN := Vector3(2.06, 0.03, -8.60)
const NAMES := ["YardWoodrackGLB", "YardShovelGLB"]
const MODELS := ["res://art/props/yard_woodrack.glb", "res://art/props/yard_shovel.glb"]
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + label)


func _check_prop(garden: Node3D, index: int) -> void:
	var name: String = NAMES[index]
	var prop := garden.get_node_or_null(NodePath(name)) as Node3D
	_check(prop != null, "Garden/" + name)
	if not prop:
		return
	var expected := Transform3D(Basis.IDENTITY, ORIGIN)
	if index == 1:
		expected = Transform3D(Basis(Vector3.UP, -0.32) * Basis(Vector3.FORWARD, 0.16),
			ORIGIN + Vector3(0.92, 0, 0.05))
	_check(prop.transform.is_equal_approx(expected), name + " 原锚点与朝向 " + str(prop.transform))
	_check(prop.get_meta(&"art_asset_source", "") == MODELS[index], name + " 来源兼容")
	_check(prop.has_method("is_complete") and prop.is_complete(), name + " 实挂完整场景")
	var meshes := prop.find_children("*", "MeshInstance3D", true, false)
	_check(meshes.size() == 1 and prop.is_visible_in_tree(), name + " 单份可见模型")
	if meshes.size() != 1 or not prop.has_method("is_complete"):
		return
	var actual := meshes[0] as MeshInstance3D
	var raw := Loader.instantiate(MODELS[index])
	var direct := raw.get_child(0) as MeshInstance3D
	_check(actual.mesh == direct.mesh and actual.is_visible_in_tree(), name + " 复用原网格")
	_check(actual.global_transform.is_equal_approx(garden.global_transform * expected * direct.transform),
		name + " 网格世界变换无损")
	var bounds := Loader.compute_bounds(prop)
	_check(bounds.size.is_equal_approx(prop.spec.size_m) and absf(bounds.position.y) < 0.00001,
		name + " 原点落地与尺寸 " + str(bounds))
	var marker := prop.get_node("Hotspot") as Marker3D
	_check(marker.position.is_equal_approx(prop.spec.hotspot_m) and bounds.has_point(marker.position),
		name + " 热点 " + prop.spec.hotspot_label)
	_check(prop.find_children("*", "Light3D", true, false).is_empty()
		and prop.find_children("*", "CollisionObject3D", true, false).is_empty(), name + " 无灯和碰撞")
	var count := actual.mesh.get_surface_count()
	_check(count == [5, 4][index] and count == prop.spec.material_tints.size(), name + " 材质槽数")
	for i in count:
		var mat := actual.get_active_material(i) as BaseMaterial3D
		_check(mat != null and mat == direct.get_active_material(i)
			and prop.spec.material_tints.has(mat.resource_name) and mat.albedo_texture != null
			and mat.normal_texture != null and mat.roughness_texture != null, name + " PBR 槽 " + str(i))
	# 用内存副本检验规格变化，不能污染另一个实例或原材质。
	var original: Resource = prop.spec
	prop.spec = original.duplicate(true)
	prop.spec.size_m = original.size_m * 1.25
	var tints: Dictionary[String, Color] = original.material_tints.duplicate()
	var slot := direct.get_active_material(0).resource_name
	tints[slot] = Color.CORAL
	prop.spec.material_tints = tints
	_check(Loader.compute_bounds(prop).size.is_equal_approx(original.size_m * 1.25)
		and marker.position.is_equal_approx(original.hotspot_m * 1.25), name + " 改尺寸时热点跟随")
	_check(actual.get_active_material(0).albedo_color == Color.CORAL
		and direct.get_active_material(0).albedo_color == Color.WHITE, name + " 实例调色隔离")
	var selection: Dictionary[String, String] = {slot:"warm_wood"}
	prop.spec.shared_materials = selection
	var wood := Palette.for_slot("warm_wood", Color.CORAL)
	_check(wood != null and actual.get_active_material(0) == wood and wood.uv1_triplanar
		and wood.albedo_color == Color.CORAL, name + " 共享暖木与调色叠加")
	_check(actual.get_active_material(0) != direct.get_active_material(0), name + " 共享材质不回写源网格")
	var unknown: Dictionary[String, String] = {slot:"no_such_material"}
	prop.spec.shared_materials = unknown
	_check(actual.get_active_material(0).albedo_color == Color.CORAL
		and actual.get_active_material(0).albedo_texture == direct.get_active_material(0).albedo_texture,
		name + " 未知材质退回 GLB 并保留调色")
	prop.spec = original
	_check(actual.get_active_material(0) == direct.get_active_material(0)
		and marker.position.is_equal_approx(original.hotspot_m), name + " 恢复原规格")
	raw.free()


func _check_build(fallback: bool, label: String) -> void:
	var district: Node3D = load("res://snow_street/district.scn").instantiate()
	var garden := district.get_node("Garden") as Node3D
	var actual := Joinery.new(district)
	var expected := Joinery.new(district)
	for builder in [actual, expected]:
		builder.begin(district, null, true)
		builder.use("Garden")
	Yard.build(actual, garden)
	Yard._bench(expected)
	if fallback:
		Yard._woodpile(expected, ORIGIN)
	else:
		Yard._iron_bucket(expected, ORIGIN + Vector3(0.92, 0, -0.19))
	Yard._edge_details(expected)
	_check(actual.pieces == expected.pieces and actual.groups == expected.groups,
		label + " 逐批比对构件与颜色，件数 " + str(actual.pieces))
	for name in NAMES:
		_check(garden.has_node(NodePath(name)) == not fallback, label + " " + name)
	district.free()


func _run() -> void:
	var data := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not data.contains("/builds/verify/"):
		print("FAIL 需要静音无头环境和隔离 APPDATA")
		quit(2)
		return
	if "--expect-missing" in OS.get_cmdline_user_args():
		_check(not Yard._resources_present(Yard.WOODPILE_SCENE, {}), "副本确有缺件")
		_check_build(true, "真实缺件整组回退")
	else:
		var ids := Palette.material_ids()
		_check(ids.size() == 7, "七类共享材质")
		for id in ids:
			var mat := Palette.for_slot(id, Color.WHITE)
			_check(mat != null and mat == Palette.for_slot(id, Color.WHITE), id + " 材质复用")
			if not mat:continue
			for tex:Texture2D in [mat.albedo_texture, mat.normal_texture, mat.roughness_texture]:
				_check(tex.get_size() == Vector2(512,512), id + " 贴图尺寸")
		_check_build(false, "正常路径只保留长椅、铁桶和周边")
		# 只在内存模拟第二件与规格不符，第一件也不得残留。恢复后从真实入口重新装配。
		var spec: Resource = load("res://art/props/yard/shovel.tres")
		var source: String = spec.source_glb
		spec.source_glb = "res://art/props/yard_woodrack.glb"
		_check_build(true, "雪铲规格失配整组回退")
		spec.source_glb = source
		var app: Node3D = load("res://snow_street/life.tscn").instantiate()
		root.add_child(app)
		app.set_process(false)
		var garden := app.get_node("District/Garden") as Node3D
		for i in NAMES.size():
			_check_prop(garden, i)
		app.queue_free()
		await process_frame
		await process_frame
	print("SNOW_YARD_PROPS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
