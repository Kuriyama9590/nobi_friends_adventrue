@tool
class_name SharedMaterials
extends RefCounted
## 圣诞篇 0.5.0 共享 PBR 材质库。
## 基于 game/art/materials/palette.json 与 game/art/textures/ 下 7 类 21 张无缝 PBR 贴图，
## 供编辑器和运行时复用同一份 StandardMaterial3D。绘制次数以实测为准。

const PALETTE_PATH := "res://art/materials/palette.json"

static var _palette: Dictionary = {}
static var _loaded := false
static var _mat_cache: Dictionary = {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(PALETTE_PATH):
		return
	var text := FileAccess.get_file_as_string(PALETTE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_palette = parsed


static func material_ids() -> PackedStringArray:
	_ensure_loaded()
	var mats: Dictionary = _palette.get("materials", {})
	var out := PackedStringArray()
	for k in mats.keys():
		out.append(str(k))
	out.sort()
	return out


static func swatch(name: String, fallback := Color.WHITE) -> Color:
	_ensure_loaded()
	var swatches: Dictionary = _palette.get("shared_swatches", {})
	if swatches.has(name):
		return Color.html(str(swatches[name]))
	return fallback


## 只允许完整的材质覆盖已有 GLB。编辑器试换、清空或拼错编号都能回到原材质。
static func for_slot(id: String, tint: Color) -> StandardMaterial3D:
	if id.is_empty():
		return null
	_ensure_loaded()
	if not _palette.get("materials", {}).has(id):
		return null
	var mat := get_material(id, tint, true)
	if not mat.albedo_texture or not mat.normal_texture or not mat.roughness_texture:
		return null
	return mat


static func get_material(id: String, tint: Color = Color.WHITE, triplanar: bool = false) -> StandardMaterial3D:
	_ensure_loaded()
	var key := "%s|%s|%d" % [id, tint.to_html(true), 1 if triplanar else 0]
	if _mat_cache.has(key):
		return _mat_cache[key]

	var mats: Dictionary = _palette.get("materials", {})
	var spec: Dictionary = mats.get(id, {})
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Shared_%s" % id
	mat.metallic = float(spec.get("metallic", 0.0))
	mat.roughness = float(spec.get("roughness", 0.78))
	var final_tint := tint
	if spec.has("alpha_hint") and is_equal_approx(tint.a, 1.0):
		final_tint.a = float(spec.get("alpha_hint", 1.0))
	mat.albedo_color = final_tint
	if final_tint.a < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var tex: Dictionary = spec.get("textures", {})
	var albedo_path := str(tex.get("albedo", ""))
	if albedo_path != "" and ResourceLoader.exists(albedo_path):
		mat.albedo_texture = ResourceLoader.load(albedo_path) as Texture2D

	var normal_path := str(tex.get("normal", ""))
	if normal_path != "" and ResourceLoader.exists(normal_path):
		mat.normal_enabled = true
		mat.normal_texture = ResourceLoader.load(normal_path) as Texture2D
		mat.normal_scale = float(spec.get("normal_scale", 0.8))

	var rough_path := str(tex.get("roughness", ""))
	if rough_path != "" and ResourceLoader.exists(rough_path):
		mat.roughness_texture = ResourceLoader.load(rough_path) as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

	if spec.has("emission_color"):
		mat.emission_enabled = true
		mat.emission = Color.html(str(spec.get("emission_color", "#F5C676")))
		mat.emission_energy_multiplier = float(spec.get("emission_energy_hint", 0.35))

	if triplanar:
		mat.uv1_triplanar = true
		var tile: Array = spec.get("uv_tile_size_meters", [1.5, 1.5])
		var sx: float = 1.0 / maxf(0.1, float(tile[0]))
		var sy: float = 1.0 / maxf(0.1, float(tile[1]))
		mat.uv1_scale = Vector3(sx, sy, sx)

	_mat_cache[key] = mat
	return mat


static func clear_cache() -> void:
	_mat_cache.clear()
	_palette.clear()
	_loaded = false
