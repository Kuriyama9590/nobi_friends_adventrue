extends RefCounted
## 西岸差分替换后的地面。连续地表在片元中混合，挡土墙沿用街坊石材。
const TERRAIN_SHADER := preload("res://snow_street/river_terrain.gdshader")
const CACHE := "res://snow_street/river_terrain.res"
const FORMAT := 3
const ORIGIN := Vector3(68.0, -1.6, -17.0)
const SIZE := Vector3(30.0, 4.0, 76.0)
const GROUND_Y := -0.137
const BED_Y := -3.22
const GROUND := "Ground"
const STEP := "Coping"
const STONE := "Stone"
const BASE := "Foundation"
const PALETTE := {
	GROUND: Color.WHITE,
	STEP: Color("b3b6bd", 1.0 / 64.0),
	STONE: Color("8c99a8", 1.0 / 64.0),
	BASE: Color("738190", 1.0 / 64.0),
}

static var _cached: Resource


class GroundModel extends MultiMeshInstance3D:
	var source: ShaderMaterial
	var skin := ShaderMaterial.new()
	var last_values: Dictionary = {}

	func bind(street: ShaderMaterial) -> void:
		source = street
		skin.shader = TERRAIN_SHADER
		material_override = skin
		_process(0.0)

	func _process(_delta: float) -> void:
		# 街坊的昼夜、天光、灯位和角色接触阴影仍由原入口更新。
		for key: StringName in [&"night", &"sun_ray", &"lights", &"radiance_grid", &"winter_surfaces", &"contact_points"]:
			var value: Variant = source.get_shader_parameter(key)
			if value != null and last_values.get(key) != value:
				skin.set_shader_parameter(key, value)
				last_values[key] = value


## 在街坊差分完成之后调用。重复安装复用节点，多个街坊实例共享只读几何。
static func install(game) -> Node3D:
	if _cached == null:
		_cached = ResourceLoader.load(CACHE)
	return _mount(game, _cached)


static func _mount(game, resource: Resource) -> Node3D:
	var district: Node3D = game.district
	var existing := district.get_node_or_null("RiverTerrain") as Node3D
	if existing != null:
		return existing
	if resource == null or resource.get_meta("format", 0) != FORMAT:
		push_error("河岸母版导出资源缺失或版本不符。")
		return null
	var batches: Dictionary = resource.get_meta("batches", {})
	if batches.size() != PALETTE.size() or not batches.has_all(PALETTE.keys()):
		push_error("河岸物件清单不完整。")
		return null
	for name: String in batches:
		var item: Variant = batches[name]
		if not item is Array or item.size() != 2 or not item[0] is ArrayMesh \
				or not item[1] is PackedFloat32Array or item[1].size() != 16:
			push_error("河岸物件格式错误 " + name)
			return null
	var root := Node3D.new()
	root.name = "RiverTerrain"
	for name: String in batches:
		var payload: Array = batches[name]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = payload[0]
		batch.instance_count = 1
		batch.buffer = payload[1]
		var model: MultiMeshInstance3D
		if name == GROUND:
			var terrain := GroundModel.new()
			terrain.bind(game.surface)
			model = terrain
		else:
			model = MultiMeshInstance3D.new()
			model.material_override = game.surface
		model.name = name
		model.multimesh = batch
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(model)
	district.add_child(root)
	return root
