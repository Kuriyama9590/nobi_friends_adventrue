extends RefCounted
## 84 款衣橱 OutfitSpec 数据结构与旧外观编号兼容层。
## 数据源：game/art/outfits/catalog.json，向下兼容 game/nobi_study/atelier/designs.gd 与旧存档编号。

const CATALOG_PATH := "res://art/outfits/catalog.json"
static var _loaded := false
static var _items: Array[Dictionary] = []
static var _by_id: Dictionary = {}
static var _by_legacy: Dictionary = {}

static func load_catalog(force := false) -> Array[Dictionary]:
	if _loaded and not force:
		return _items
	_loaded = true
	_items = []
	_by_id = {}
	_by_legacy = {}
	if not FileAccess.file_exists(CATALOG_PATH):
		return _items
	var text := FileAccess.get_file_as_string(CATALOG_PATH)
	var parsed: Variant = JSON.parse_string(text)
	var raw_list: Array = []
	if parsed is Dictionary:
		for key in ["outfits", "items", "catalog"]:
			if parsed.has(key) and parsed[key] is Array:
				raw_list = parsed[key]
				break
	elif parsed is Array:
		raw_list = parsed
	for entry in raw_list:
		if not (entry is Dictionary):
			continue
		var norm := _normalize(entry)
		_items.append(norm)
		var oid := str(norm.id)
		if not oid.is_empty():
			_by_id[oid] = norm
		var legacy := str(norm.legacy_code)
		if not legacy.is_empty() and legacy != "null":
			_by_legacy[legacy] = norm
	return _items

static func _normalize(raw: Dictionary) -> Dictionary:
	var heroes_raw: Variant = raw.get("heroes", [])
	var heroes: Array[String] = []
	if heroes_raw is Array:
		for h in heroes_raw:
			var hs := str(h).strip_edges()
			if not hs.is_empty():
				heroes.append(hs)
	var main_hero := str(raw.get("hero", "")).strip_edges()
	if heroes.is_empty() and not main_hero.is_empty():
		heroes.append(main_hero)
	var oid := str(raw.get("id", ""))
	var gpath := str(raw.get("glb_path", ""))
	if gpath.is_empty() and not oid.is_empty():
		gpath = "res://art/outfits/meshes/%s.glb" % oid
	return {
		"id": oid,
		"name": str(raw.get("name", raw.get("display_name", ""))),
		"hero": main_hero,
		"heroes": heroes,
		"category": str(raw.get("category", "")),
		"rabbit_shared": bool(raw.get("rabbit_shared", false)),
		"slot_parts": raw.get("slot_parts", raw.get("parts", {})),
		"palette": raw.get("palette", []),
		"ref_board": raw.get("ref_board", ""),
		"legacy_code": str(raw.get("legacy_code", "")) if raw.get("legacy_code", null) != null else "",
		"glb_path": gpath,
		"raw": raw,
	}

static func count() -> int:
	return load_catalog().size()

static func get_by_id(outfit_id: String) -> Dictionary:
	load_catalog()
	return _by_id.get(outfit_id, {})

static func get_by_legacy(legacy_code: Variant) -> Dictionary:
	load_catalog()
	var key := str(legacy_code).strip_edges()
	if key.is_empty():
		return {}
	return _by_legacy.get(key, {})

## 按角色筛选可用服装（Nobi/Bobo/Bibi 自动纳入 rabbit_shared 共享版型，同时完整识别 heroes 数组中的双人款）。
static func for_hero(hero_name: String, include_shared := true) -> Array[Dictionary]:
	load_catalog()
	var is_rabbit := hero_name in ["Nobi", "Bobo", "Bibi"]
	var out: Array[Dictionary] = []
	for item in _items:
		var heroes: Array = item.get("heroes", [])
		var h := str(item.hero)
		if hero_name in heroes or h == hero_name or h.contains(hero_name):
			out.append(item)
		elif include_shared and is_rabbit and bool(item.rabbit_shared):
			out.append(item)
	return out
