extends RefCounted
## 两户共用原始相册目录。读旧照仅核对另一户三槽，冲印前核对两户六槽，不遍历备份目录。
## 原图从不改名或写回。新照和已贴原照以摘要为准；无摘要旧照仅在确有同号冲突时让位。
const Wall = preload("res://snow_street/photo_wall.gd")
var _owner := 0
var _slot := ""
var _other := {}
var _indexed := false
var _slot_ids := {}
var generation := 0

func invalidate() -> void:
	generation += 1
	_indexed = false
	_other.clear()
	_slot_ids.clear()

static func _other_slot(slot: String) -> String:
	return slot.trim_suffix(".daily.cfg") + ".cfg" if slot.ends_with(".daily.cfg") else slot.get_basename() + ".daily.cfg"

static func _slots(game, slot: String) -> Array:
	return [slot] + Array(game.autosave.paths_for(slot))

## 编号占用与原图归属分开。缺图、无摘要、只存主线单照的旧档同样保留编号。
static func _reserve(used: Dictionary, photos: Variant, frames: Variant, done: Variant) -> void:
	for entries in [photos, frames]:
		if entries is Array:
			for entry in entries:
				if entry is Dictionary and Wall.Diary._photo_id(entry.get("id")):
					used[entry.id] = true
	if done is Dictionary and Wall.Diary._photo_id(done.get("tale_print")):
		used[done.tale_print] = true

static func _saved_ids(bytes: PackedByteArray) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.parse(bytes.get_string_from_utf8()) != OK: return {}
	var data: Variant = cfg.get_value("life", "days", {})
	if not data is Dictionary: data = {}
	var wall: Variant = data.get("wall", {})
	var used := {}
	_reserve(used, data.get("photos", []), wall.get("frames", []) if wall is Dictionary else [],
			cfg.get_value("life", "done", {}))
	return used

## 每次冲印都核对当前六槽的实际内容。相同字节复用编号，换档、恢复或同秒替换无需猜测时间戳。
## 只保留本次六槽的编号集合，不缓存原档或照片。读取相片的归属判断仍独立进行。
func _next_id(game, stamp: int) -> String:
	var used := {}
	var album = game.sim.days
	_reserve(used, album.photos, album.wall.frames, game.sim.done)
	var current := {}
	for slot in [game.user_save, _other_slot(game.user_save)]:
		for path in _slots(game, slot):
			if not FileAccess.file_exists(path): continue
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes.is_empty(): continue
			var key := digest(bytes)
			if current.has(key): continue
			current[key] = _slot_ids[key] if _slot_ids.has(key) else _saved_ids(bytes)
			used.merge(current[key])
	_slot_ids = current
	while used.has(str(stamp)) or FileAccess.file_exists(game.photo_path(str(stamp))):
		stamp += 1
	return str(stamp)

## 时间取自按下快门那一帧，回帧后才选空号。只给成功冲印的新记录绑定原图。
func save_print(game, album, image: Image, stamp: int, label: String, hit := false, card := -1) -> String:
	if album != game.sim.days or image == null or image.is_empty(): return ""
	var id := _next_id(game, stamp)
	var path: String = game.photo_path(id)
	if image.save_png(path) != OK: return ""
	var sha := FileAccess.get_sha256(path)
	if not Wall.valid_hash(sha): return ""
	album.add_print(id, label, hit, card)
	album.photos.front().image_sha256 = sha
	return id

func _index_other(game) -> void:
	var slot: String = game.user_save
	var owner: int = game.sim.days.get_instance_id()
	if _indexed and _slot == slot and _owner == owner: return
	_slot = slot
	_owner = owner
	_other.clear()
	_indexed = true
	for path in _slots(game, _other_slot(slot)):
		if not FileAccess.file_exists(path): continue
		var cfg := ConfigFile.new()
		if cfg.load(path) != OK: continue
		var data: Variant = cfg.get_value("life","days",{})
		if not data is Dictionary or not data.get("photos",[]) is Array: continue
		var pinned := {}
		var display: Variant = data.get("wall",{})
		if display is Dictionary and display.get("frames",[]) is Array:
			for f in display.get("frames",[]):
				if f is Dictionary and Wall.Diary._photo_id(f.get("id")) and Wall.valid_hash(f.get("sha256")):
					pinned[f.id] = f.sha256
		# 旧主线单照只在本槽缺同号相册记录时占号，保留其他槽各自的证据。
		var done: Variant = cfg.get_value("life","done",{})
		var single: Variant = done.get("tale_print") if done is Dictionary else null
		for p in data.get("photos",[]):
			if not p is Dictionary or not Wall.Diary._photo_id(p.get("id")): continue
			if is_same(p.id, single): single = null
			var hash_value: Variant = p.get("image_sha256", pinned.get(p.id,""))
			if not _other.has(p.id): _other[p.id] = {}
			_other[p.id][hash_value if Wall.valid_hash(hash_value) else ""] = true
		if Wall.Diary._photo_id(single):
			if not _other.has(single): _other[single] = {}
			_other[single][""] = true

static func digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

## 只在显式打开、翻页、换档或恢复时按需取图。相册缩略图、大图及其他玩法共享同一个入口。
## 旧剧情相册仅存 done.tale_print 的版本也保留可读性。
func read(game, id: String, story := false) -> Dictionary:
	if not Wall.Diary._photo_id(id): return {}
	var d = game.sim.days
	var pic := Wall.unique(d.photos,id)
	if pic.is_empty() and not (story and game.sim.done.get("tale_print") == id and not d.photos.any(func(p): return p.id == id)): return {}
	var expected: String = pic.get("image_sha256","")
	var slot: int = d.wall.position(id)
	if slot >= 0:
		var f: Dictionary = d.wall.frames[slot]
		if f.family != Wall.family(d) or (expected != "" and expected != f.sha256): return {}
		expected = f.sha256
	var path: String = game.photo_path(id)
	if not FileAccess.file_exists(path): return {}
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 45 or bytes.slice(0,8).hex_encode() != "89504e470d0a1a0a": return {}
	var actual := digest(bytes)
	if expected != "":
		if expected != actual: return {}
	else:
		_index_other(game)
		var claims: Dictionary = _other.get(id,{})
		if claims.has("") or claims.has(actual): return {}
	return {"bytes":bytes, "sha256":actual}
