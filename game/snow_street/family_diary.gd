extends RefCounted
## 每页只记实际发生的事。照片仅保存原相册编号，换机缺图也能读文字。
## 页键是游戏日期，不依赖系统时钟。相同的活动在同一天合并，保留首次时间。
const STICKERS := ["", "雪花", "松枝", "爱心", "胡萝卜", "星星"]
const DAILY_LINES := 32
const DAILY_PHOTOS := 24
const Wishes := preload("res://snow_street/snow_wishes.gd")
static var _snow_lines := {}
var pages := {}

static func day(sim) -> int:
	return sim.year * 10000 + sim.month * 100 + sim.date

static func calendar(key: int) -> String:
	return "%d 年 %d 月 %d 日" % [key / 10000, key / 100 % 100, key % 100]

static func _date_ok(key: Variant) -> bool:
	if not key is int or key < 20260101 or key > 99991231: return false
	var y: int = key / 10000
	var m: int = key / 100 % 100
	var d: int = key % 100
	if m < 1 or m > 12 or d < 1: return false
	var leap := y % 4 == 0 and (y % 100 != 0 or y % 400 == 0)
	return d <= [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1]

static func _valid_people(who: Variant) -> bool:
	if not who is Array or who.is_empty() or who.size() > 5: return false
	for i in who:
		if not i is int or i < 0 or i > 4 or who.count(i) != 1: return false
	return true

static func _photo_id(v: Variant) -> bool:
	if not v is String or v.is_empty() or v.length() > 24: return false
	for n in v.length():
		if v.unicode_at(n) < 48 or v.unicode_at(n) > 57: return false
	return true

func dates() -> Array:
	var keys := pages.keys()
	keys.sort()
	keys.reverse()
	return keys

func _open_day(key: int) -> Dictionary:
	if not pages.has(key):
		pages[key] = {"lines": [], "photos": [], "cover": "", "sticker": 0}
	return pages[key]

# 同一场共同活动重试时，当前选中的伙伴可能已换人。送礼、主厨与帮厨等仍保留角色顺序。
static func _identity(line: Dictionary) -> Array:
	var people: Array = line.who
	if people.size() > 1 and line.kind in ["共同回忆", "围桌", "玩水", "玩雪", "睡前", "找小熊", "野餐", "家庭拼图", "沙发电影夜"]:
		people = people.duplicate()
		people.sort()
	return [line.kind, people, line.detail]

# 旧档中的重复项只在展示时合并。保留原行引用，纪念架仍能定位，读档不改写原件。
static func visible_lines(book: Dictionary) -> Array:
	var seen := {}
	var lines := []
	for line in book.lines:
		var identity := _identity(line)
		if seen.has(identity): continue
		seen[identity] = true
		lines.append(line)
	return lines

func record(sim, kind: String, who: Array, detail: String) -> void:
	if not _valid_people(who) or kind.strip_edges().is_empty() or detail.strip_edges().is_empty(): return
	var key := day(sim)
	if not _date_ok(key): return
	var book := _open_day(key)
	var line := {"time": clampi(int(sim.minutes), 0, 1439), "kind": kind.left(24), "who": who.duplicate(), "detail": detail.left(120)}
	var identity := _identity(line)
	for old in book.lines:
		if _identity(old) == identity: return
	# 忙碌的日子保留第一件事，给晚些时候的新经历留一行。
	if book.lines.size() >= DAILY_LINES: book.lines.remove_at(1)
	book.lines.append(line)
	sim.days.habits.remember(sim,line.kind,line.who,line.detail)
	sim.days.bonds.remember(sim,line.kind,line.who,line.detail)
	sim.days.mail.remember(sim,line.kind,line.who,line.detail)
	sim.days.wave += 1

# 只认五只一同堆好后记下的完整原文，不从后来换的衣帽或零散台词推断。
# 表中仅有固定的造型对照，不留存某个家庭的页、日期或人物引用。
func snowman(sim, key: int, line: Dictionary) -> Array:
	if line.get("kind") != "玩雪" or line.get("who") != [0,1,2,3,4]:
		return []
	if key > day(sim) or not pages.has(key) or line not in pages[key].lines:
		return []
	if Wishes.current(sim).is_empty():
		return []
	if _snow_lines.is_empty():
		for scarf in Wishes.SCARVES.size():
			for face in Wishes.EXPRESSIONS.size():
				for hat in range(-1, Wishes.BUCKET_HAT + 1):
					var look := [scarf, face, hat]
					_snow_lines[Wishes.diary_line(look)] = look
	var found: Array = _snow_lines.get(line.detail, [])
	if found.is_empty() or found[2] >= Wishes.hats(sim):
		return []
	return found.duplicate()

func add_photo(sim, id: String, framed := -1) -> void:
	if not _photo_id(id) or not _date_ok(day(sim)) or framed < -1 or framed > 31: return
	# 正在使用的日记只引用已经冲印的编号。独立日记仍可脱离相册整理索引。
	if self == sim.days.diary and not sim.days.photos.any(func(pic): return pic.id == id): return
	for page in pages.values():
		if id in page.photos: return
	var book := _open_day(day(sim))
	if book.cover.is_empty(): book.cover = id
	if book.photos.size() >= DAILY_PHOTOS:
		var removed: String = book.photos.pop_at(1 if book.photos.front() == book.cover else 0)
		if book.has("framed"): book.framed.erase(removed)
	book.photos.append(id)
	# 旧档无此字段。零表示确实是空镜，不能用拍摄者或同日的其他事件补人。
	if framed >= 0:
		if not book.has("framed"): book.framed = {}
		book.framed[id] = framed
	sim.days.wave += 1

func set_cover(key: int, id: String) -> bool:
	if not pages.has(key) or id not in pages[key].photos: return false
	pages[key].cover = id
	return true

func decorate(key: int, sticker: int) -> bool:
	if not pages.has(key) or sticker < 0 or sticker >= STICKERS.size(): return false
	pages[key].sticker = sticker
	return true

func save() -> Dictionary:
	return {"version": 1, "pages": pages.duplicate(true)}

static func _valid_book(book: Variant) -> bool:
	if not book is Dictionary or not book.has_all(["lines","photos","cover","sticker"]): return false
	if not book.sticker is int or book.sticker not in range(STICKERS.size()): return false
	if not book.photos is Array or book.photos.size() > DAILY_PHOTOS: return false
	for photo in book.photos:
		if not _photo_id(photo) or book.photos.count(photo) != 1: return false
	if book.has("framed"):
		if not book.framed is Dictionary or book.framed.size() > book.photos.size(): return false
		for id in book.framed:
			if not _photo_id(id) or id not in book.photos: return false
			var mask: Variant = book.framed[id]
			if not mask is int or mask < 0 or mask > 31: return false
	if book.photos.is_empty():
		if not book.cover is String or book.cover != "": return false
	elif not book.cover is String or book.cover not in book.photos: return false
	if not book.lines is Array or book.lines.size() > DAILY_LINES: return false
	if book.lines.is_empty() and book.photos.is_empty(): return false
	for line in book.lines:
		if not line is Dictionary or not line.has_all(["time","kind","who","detail"]): return false
		if not line.time is int or line.time < 0 or line.time > 1439: return false
		if not _valid_people(line.who): return false
		if not line.kind is String or line.kind.is_empty() or line.kind.length() > 24: return false
		if not line.detail is String or line.detail.is_empty() or line.detail.length() > 120: return false
	return true

func restore(data: Dictionary) -> bool:
	if data.is_empty():
		pages = {}
		return true
	if not is_same(data.get("version"), 1) or not data.get("pages") is Dictionary: return false
	for key in data.pages:
		if not _date_ok(key) or not _valid_book(data.pages[key]): return false
	pages = data.pages.duplicate(true)
	return true
