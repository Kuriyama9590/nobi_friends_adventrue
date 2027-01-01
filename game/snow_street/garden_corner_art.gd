extends RefCounted
## 第二批 07–09 花园与街角美术展示模块。
## 只实例化 Blender 母版 garden_corner_art.blend 产出的完整模型与正式库原件，不做参数造型。
const Library = preload("res://snow_street/winter_library.gd")
const Assets = preload("res://snow_street/library/garden_corner_art.res")
const Notions = preload("res://snow_street/library/notions.res")
const Tableware = preload("res://snow_street/library/tableware.res")

const ROOT_NAME := "GardenCornerArt"
const PAV_POS := Vector3(52.8, 0.05, -21.4)
const PAV_SCALE := 0.415
const STOVE_XZ := Vector2(-29.10, -35.18)
const STOOL_XZ := Vector2(-28.62, -35.34)
const BASKET_A_XZ := Vector2(-34.69, -32.45)
const BASKET_B_XZ := Vector2(-34.69, -31.90)

var _pav_light: OmniLight3D
var _stove_light: OmniLight3D
var _last_dusk := -1.0


func install(game) -> Node3D:
	var district: Node3D = game.district
	var existing := district.get_node_or_null(ROOT_NAME) as Node3D
	if existing != null:
		_cache_lights(existing)
		return existing
	var mats := _materials()
	var root := Node3D.new()
	root.name = ROOT_NAME
	district.add_child(root)

	var pav := Library.make(Assets, "花园暖亭", mats)
	pav.name = "WarmPavilion"
	root.add_child(pav)
	pav.position = PAV_POS
	pav.scale = Vector3.ONE * PAV_SCALE

	var stove := Library.make(Assets, "暖炉与水壶", mats)
	stove.name = "HotDrinkStove"
	root.add_child(stove)
	stove.position = _ground_pos(game, STOVE_XZ)

	var stool := Library.make(Notions, "鼓边高木凳", mats)
	stool.name = "HotDrinkStool"
	root.add_child(stool)
	stool.position = _ground_pos(game, STOOL_XZ)

	var mug := Library.make(Tableware, "随身马克杯", mats)
	mug.name = "HotDrinkMug"
	root.add_child(mug)
	var stool_box := _local_aabb(stool)
	var mug_box := _local_aabb(mug)
	var seat_top := stool.position.y + stool_box.end.y
	mug.position = Vector3(STOOL_XZ.x, seat_top - mug_box.position.y, STOOL_XZ.y)

	var b1 := Library.make(Assets, "补货水果篮", mats)
	b1.name = "RestockBasketA"
	root.add_child(b1)
	b1.position = _ground_pos(game, BASKET_A_XZ)
	b1.scale = Vector3.ONE * 1.35
	var b2 := Library.make(Assets, "补货水果篮", mats)
	b2.name = "RestockBasketB"
	root.add_child(b2)
	b2.position = _ground_pos(game, BASKET_B_XZ)
	b2.scale = Vector3.ONE * 1.35

	var pav_light := OmniLight3D.new()
	pav_light.name = "PavilionWarmLight"
	pav_light.position = pav.position + Vector3(0.0, 1.62, 0.0)
	pav_light.light_color = Color(1.0, 0.73, 0.42)
	pav_light.omni_range = 5.6
	pav_light.omni_attenuation = 1.25
	pav_light.shadow_enabled = false
	root.add_child(pav_light)

	var stove_light := OmniLight3D.new()
	stove_light.name = "StoveWarmLight"
	stove_light.position = stove.position + Vector3(0.0, 0.62, 0.0)
	stove_light.light_color = Color(1.0, 0.60, 0.27)
	stove_light.omni_range = 3.2
	stove_light.omni_attenuation = 1.3
	stove_light.shadow_enabled = false
	root.add_child(stove_light)
	_cache_lights(root)

	root.set_meta("rest_spots", [Vector2(53.0, -26.55), Vector2(52.0, -26.55), Vector2(51.5, -26.55)])
	root.set_meta("pavilion_footprint_center", Vector2(PAV_POS.x, PAV_POS.z))
	root.set_meta("model_sources", {
		"花园暖亭": "artwork/winter/rooms/garden.blend :: 整件 · 庭院亭 001 (统一等比缩放，含原雪顶与石基)",
		"暖炉与水壶": "artwork/winter/rooms/dining.blend :: 整件 · 暖炉与水壶 (完整原件)",
		"补货水果篮": "artwork/winter/rooms/shop_17.blend :: 整件 · 水果篮5 (两只整组摆放)",
	})
	update(game, 0, 0.35)
	return root


func _ground_pos(game, xz: Vector2) -> Vector3:
	var gy := 0.05
	if game != null and game.get("sim") != null and game.sim.get("nav") != null:
		gy = float(game.sim.nav.ground(0, xz))
	return Vector3(xz.x, gy, xz.y)


func update(game, _zone: int, dusk: float) -> void:
	if not is_instance_valid(game.district):
		return
	var root := game.district.get_node_or_null(ROOT_NAME) as Node3D
	if root == null:
		return
	if _pav_light == null or _stove_light == null or not is_instance_valid(_pav_light) or not is_instance_valid(_stove_light):
		_cache_lights(root)
	if _last_dusk >= 0.0 and absf(dusk - _last_dusk) < 0.004:
		return
	_last_dusk = dusk
	var n := clampf(dusk, 0.0, 1.0)
	if _pav_light != null:
		_pav_light.light_energy = lerpf(1.15, 2.75, n)
	if _stove_light != null:
		_stove_light.light_energy = lerpf(0.85, 2.15, n)


func _cache_lights(root: Node3D) -> void:
	_pav_light = root.get_node_or_null("PavilionWarmLight") as OmniLight3D
	_stove_light = root.get_node_or_null("StoveWarmLight") as OmniLight3D
	_last_dusk = -1.0


func _materials() -> Dictionary:
	var out := {}
	var roles := {}
	for res: Resource in [Assets, Notions, Tableware]:
		var models: Dictionary = res.get_meta("models", {})
		for records: Array in models.values():
			for record: Dictionary in records:
				for part: Array in record["parts"]:
					roles[str(part[1])] = true
	for role: String in roles.keys():
		var mat := StandardMaterial3D.new()
		if role.begins_with("glow_"):
			var hex := role.trim_prefix("glow_")
			mat.albedo_color = Color(hex)
			mat.emission_enabled = true
			mat.emission = Color(hex)
			mat.emission_energy_multiplier = 1.85
		elif role == "Ceramic":
			mat.albedo_color = Color("f4e7d3")
			mat.roughness = 0.35
		elif role == "Drink":
			mat.albedo_color = Color("5a3422")
			mat.roughness = 0.45
		elif role.length() in [6, 8] and Color.html_is_valid(role):
			mat.albedo_color = Color(role)
			mat.roughness = 0.82
			if role in ["dea759", "d4a551", "edb75c"]:
				mat.metallic = 0.3
				mat.roughness = 0.48
		else:
			mat.albedo_color = Color("d9b892")
			mat.roughness = 0.85
		out[role] = mat
	return out


func _local_aabb(root: Node3D) -> AABB:
	var state := {"has": false, "box": AABB()}
	for c in root.get_children():
		_accum_aabb(c, Transform3D.IDENTITY, state)
	return state["box"] as AABB


func _accum_aabb(n: Node, xf: Transform3D, state: Dictionary) -> void:
	var next_xf := xf
	if n is Node3D:
		next_xf = xf * (n as Node3D).transform
	if n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh != null and mmi.multimesh.mesh != null:
			var mb := mmi.multimesh.mesh.get_aabb()
			var mm := mmi.multimesh
			var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
			var buf := mm.buffer
			for i in mini(mm.instance_count, buf.size() / stride):
				var o := i * stride
				var t := Transform3D(Vector3(buf[o], buf[o+1], buf[o+2]), Vector3(buf[o+4], buf[o+5], buf[o+6]), Vector3(buf[o+8], buf[o+9], buf[o+10]), Vector3(buf[o+3], buf[o+7], buf[o+11]))
				_merge_aabb(next_xf * t * mb, state)
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			_merge_aabb(next_xf * mi.get_aabb(), state)
	for c in n.get_children():
		_accum_aabb(c, next_xf, state)


func _merge_aabb(b: AABB, state: Dictionary) -> void:
	if not state["has"]:
		state["box"] = b
		state["has"] = true
	else:
		state["box"] = (state["box"] as AABB).merge(b)
