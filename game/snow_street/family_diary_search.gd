extends RefCounted
## 一次查找只看当前存档。名单要在同一条事件、同一次交接或同一张照片里同时出现。
const Diary := preload("res://snow_street/family_diary.gd")
const TYPES := ["全部", "有照片", "五只一起", "作品", "合影", "共同回忆"]
var category := "全部"
var people := 0

static func mask(who: Array) -> int:
	var bits := 0
	for i in who: bits |= 1 << i
	return bits

func _matches(bits: int) -> bool:
	return (bits & people) == people and (category != "五只一起" or bits == 31)

func _works(sim, date: int) -> Dictionary:
	var results := {}
	var craft = sim.days.craft
	# 即使当天的手工日记已被后来的事件挤出，原作的制作和转赠记录仍在。
	for work in craft.entries:
		for n in work.history.size():
			var event: Array = work.history[n]
			var key: int = event[3]
			if key == 0 or (date != 0 and key != date) or not sim.days.diary.pages.has(key): continue
			var who := [event[1]]
			if event[0] == craft.GIFT: who.append(event[2])
			if not _matches(mask(who)): continue
			if not results.has(key): results[key] = {"works": {}}
			# 同日同作只列一次，优先最近一次符合条件的交接。
			results[key].works[work.id] = n
	return results

func find(sim, date := 0) -> Dictionary:
	if category == "作品": return _works(sim, date)
	var diary = sim.days.diary
	var results := {}
	# 早期合影只有共同经历保存了编号和名单。必须同时对上编号和日期。
	var legacy := {}
	for event in sim.days.bonds.events:
		if event.kind == "合影" and event.photo != "":
			legacy[event.photo] = event
	for key in ([date] if date != 0 else diary.pages.keys()):
		if not diary.pages.has(key): continue
		var page: Dictionary = diary.pages[key]
		var lines := []
		var photos := []
		var framed := {}
		var saved: Dictionary = page.get("framed", {})
		if category not in ["有照片", "合影"]:
			for line in Diary.visible_lines(page):
				if category == "共同回忆" and line.kind != category: continue
				if not _matches(mask(line.who)): continue
				lines.append(line)
		if category != "共同回忆":
			for id in page.photos:
				var bits: int = saved.get(id, -1)
				if bits == -1 and legacy.has(id) and legacy[id].date == key:
					bits = mask(legacy[id].who)
				if bits == -1:
					if people == 0 and category in ["全部", "有照片"]: photos.append(id)
					continue
				if category == "合影" and (bits & (bits - 1)) == 0: continue
				if _matches(bits):
					photos.append(id)
					framed[id] = bits
		if not lines.is_empty() or not photos.is_empty():
			results[key] = {"lines": lines, "photos": photos, "cover": page.cover, "framed": framed}
	return results
