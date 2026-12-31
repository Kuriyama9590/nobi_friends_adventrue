extends RefCounted
## 固定四格和两件小物。每格最多保留一份快门证据，不复制原图，不增减背包、相册或手工作品。
const Diary = preload("res://snow_street/family_diary.gd")
const PAGE := "客厅照片墙"
const TOYS := ["木火车头", "积木小屋车厢", "迷你礼物车厢", "木雕玩偶车厢"]
const SHORT := ["木火车头", "积木小屋", "迷你礼物", "木雕玩偶"]
var frames := [{}, {}, {}, {}]
var toys := [-1, -1]
var revision := 0

static func valid_hash(value: Variant) -> bool:
	return value is String and value.length() == 64 and value.is_valid_hex_number(false)

static func family(days) -> String:
	return "daily" if days.daily_home() else "story"

static func available(sim) -> bool:
	return sim.days.purse.unlocked and sim.days.tale.at_leisure() and not sim.days.tale.away

func save() -> Dictionary:
	if frames.all(func(f): return f.is_empty()) and toys == [-1,-1]: return {}
	return {"version":1, "frames":frames.duplicate(true), "toys":toys.duplicate()}

func restore(data: Dictionary) -> bool:
	if data.is_empty():
		frames = [{}, {}, {}, {}]
		toys = [-1, -1]
	else:
		if data.size() != 3 or not is_same(data.get("version"), 1) or not data.get("frames") is Array \
				or data.frames.size() != 4 or not data.get("toys") is Array or data.toys.size() != 2: return false
		var seen := []
		for f in data.frames:
			if not f is Dictionary: return false
			if f.is_empty(): continue
			if not Diary._photo_id(f.get("id")) or f.id in seen or not valid_hash(f.get("sha256")) \
					or f.get("family") not in ["daily","story"]: return false
			if f.size() != 3 and (f.size() != 5 or not Diary._date_ok(f.get("day")) \
					or not f.get("framed") is int or f.framed < 0 or f.framed > 31): return false
			seen.append(f.id)
		for toy in data.toys:
			if not toy is int or toy < -1 or toy >= TOYS.size() or (toy >= 0 and data.toys.count(toy) > 1): return false
		frames = data.frames.duplicate(true)
		toys = data.toys.duplicate()
	revision += 1
	return true

static func unique(photos: Array, id: String) -> Dictionary:
	var found := {}
	for pic in photos:
		if pic.id != id: continue
		if not found.is_empty(): return {}
		found = pic
	return found

func linked(photos: Array, daily: bool) -> bool:
	for f in frames:
		if f.is_empty(): continue
		var pic := unique(photos, f.id)
		if pic.is_empty() or f.family != ("daily" if daily else "story") or pic.get("image_sha256", f.sha256) != f.sha256: return false
	return true

func position(id: String) -> int:
	for i in frames.size():
		if frames[i].get("id", "") == id: return i
	return -1

func set_frame(sim, slot: int, reference: Dictionary) -> bool:
	if sim.days.wall != self or not available(sim) or slot not in range(4) or frames[slot] == reference: return false
	if not reference.is_empty():
		if not Diary._photo_id(reference.get("id")) or position(reference.id) != -1 or reference.size() != 3 \
				or reference.get("family") != family(sim.days) or not valid_hash(reference.get("sha256")): return false
		var pic := unique(sim.days.photos, reference.id)
		if pic.is_empty() or pic.get("image_sha256", reference.sha256) != reference.sha256: return false
	frames[slot] = reference.duplicate()
	if not reference.is_empty():
		# 两本索引各自轮换。只在贴上时从本户同编号的快门记录取证，替换或摘下即释放。
		var evidence := _record(sim.days, reference.id)
		if evidence.known:
			frames[slot].day = evidence.day
			frames[slot].framed = _mask(evidence.who)
	revision += 1
	sim.days.wave += 1
	return true

func set_toy(sim, slot: int, value: int) -> bool:
	if sim.days.wall != self or not available(sim) or slot not in [0,1] or value < -1 or value >= TOYS.size(): return false
	if toys[slot] == value or (value >= 0 and value in toys): return false
	toys[slot] = value
	revision += 1
	sim.days.wave += 1
	return true

## 只认原日记保留的入镜掩码。过期索引可从明确绑定同一照片编号的合影记录回查。
## 旧照无记录、同日其他合影、摄影者、当前队伍以及照片标题均不能补人。
static func subjects(days, id: String) -> Dictionary:
	var slot: int = days.wall.position(id)
	if slot >= 0:
		var f: Dictionary = days.wall.frames[slot]
		if f.family == family(days) and f.has("framed"): return _decode(f.framed, f.day)
	return _record(days, id)

static func _mask(who: Array) -> int:
	var mask := 0
	for i in who: mask |= 1 << i
	return mask

static func _decode(mask: int, day: int) -> Dictionary:
	var who: Array[int] = []
	for i in 5:
		if mask & (1 << i): who.append(i)
	return {"who":who, "known":true, "day":day}

static func _record(days, id: String) -> Dictionary:
	var who: Array[int] = []
	var day := 0
	for key in days.diary.pages:
		var page: Dictionary = days.diary.pages[key]
		if id not in page.photos: continue
		day = key
		if page.get("framed", {}).has(id):
			return _decode(page.framed[id], day)
		break
	for event in days.bonds.events:
		if event.photo != id or event.kind != "合影" or (day != 0 and day != event.date): continue
		return _decode(_mask(event.who), event.date)
	return {"who":who, "known":false, "day":day}
