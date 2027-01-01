extends RefCounted
## 家庭共享一份布置。每件家具只有一份，摆位与方向由固定槽位决定。
const Choices = preload("res://snow_street/companion_choices.gd")
const Reading = preload("res://snow_street/family_reading.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const PAGE := "家居布置"
const ITEMS := [
	["双人沙发 · 软垫", 0, ["莓果在左", "莓果在右"], 2],
	["雪花小地毯", 3, ["窗边", "壁炉旁"], 4],
	["金边桌饰", 2, ["餐桌", "沙发圆几"], 4],
	["伙伴相框", 4, ["矮柜左侧", "矮柜右侧"], 2],
]
const SOFA := 0
const RUG := 1
const TRIM := 2
const FRAME := 3
const DYES := ["417d72", "bd5153", "587d9c", "c88439", "986787"]
const SHADE_NAMES := ["松绿", "莓红", "湖蓝", "蜂蜜", "梅紫"]
const FABRICS := ["curtain", "quilt"]
const PRINTS := ["left", "right"]
const SEATS := [
	Vector3(2.013, .937, 10.031), Vector3(2.827, .937, 10.031),
	Vector3(1.023, .687, 10.597), Vector3(3.865, .687, 10.628), Vector3(3.118, .687, 11.31),
]
const LANDINGS := [
	Vector2(2.013, 11.14), Vector2(2.827, 11.14), Vector2(1.023, 11.15),
	Vector2(3.865, 11.15), Vector2(3.118, 11.72),
]
const YAW := [.14, -.14, .53, -.51, -.42]
const LABELS := ["沙发左座", "沙发右座", "左边软凳", "右边软凳", "小软凳"]
const REST := 9.0
const SETTLE := .55
const MAX_UNDO := 12
## 自主趴睡沿用普通寻路任务，绘制由自主事件层接管；留足时长，散场时由事件层撤回。
const AUTONOMOUS_ITEMS := ["autonomous_daily:nap", "autonomous_daily:guard"]
const NAP_HOLD := 40.0

var owned: int = 1
var placed: Dictionary = {}
var preview: Dictionary = {}
var details: Dictionary = {}
var samples: Dictionary = {}
var photo_revisions: Dictionary = {}
var undo_stack: Array[Dictionary] = []
var message: String = ""
var revision: int = 0
var next_rest: float = 0.
var reading := Reading.new()
var section: String = ""


func save() -> Dictionary:
	var data := {"version": 1, "owned": owned, "placed": placed.duplicate(true)}
	if not details.is_empty():
		data.details = details.duplicate()
	var marks := reading.save()
	if not marks.is_empty():
		data.reading = marks
	return data


static func _valid(item: Variant, value: Variant, mask: int) -> bool:
	if not item is int or item < 0 or item >= ITEMS.size() or not (mask & (1 << item)):
		return false
	if not value is Vector2i:
		return false
	return value.x in range(ITEMS[item][2].size()) and value.y in range(ITEMS[item][3])


static func _valid_details(values: Variant, mask: int) -> bool:
	if not values is Dictionary:
		return false
	for key in values:
		var value: Variant = values[key]
		if key in FABRICS:
			if not value is int or value not in range(DYES.size()):
				return false
		elif key in PRINTS:
			if not (mask & (1 << FRAME)) or not Diary._photo_id(value):
				return false
		else:
			return false
	return true


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(["version", "owned", "placed"]):
		return false
	if data.size() != 3 + int(data.has("reading")) + int(data.has("details")):
		return false
	if not data.version is int or data.version != 1 or not data.owned is int or not data.placed is Dictionary:
		return false
	var mask: int = data.owned
	if mask < 1 or mask >= (1 << ITEMS.size()) or not (mask & 1):
		return false
	for item: Variant in data.placed:
		if not _valid(item, data.placed[item], mask):
			return false
	if not _valid_details(data.get("details", {}), mask):
		return false
	var restored := Reading.new()
	if not restored.restore(data.get("reading", {})):
		return false
	reading = restored
	section = ""
	owned = mask
	placed = data.placed.duplicate()
	details = data.get("details", {}).duplicate()
	photo_revisions = {"left":revision + 1, "right":revision + 1}
	samples.clear()
	preview.clear()
	undo_stack.clear()
	next_rest = 0.
	message = ""
	revision += 1
	return true


func has(item: int) -> bool:
	return item in range(ITEMS.size()) and bool(owned & (1 << item))


func _fail(text: String) -> bool:
	message = text
	return false


func buy(sim, item: int) -> bool:
	if item not in range(ITEMS.size()):
		return _fail("找不到这件家具。")
	if has(item):
		return _fail("这件已经在家里了。")
	var purse = sim.days.purse
	if not purse.unlocked:
		return _fail("吃过圣诞午饭，就能添置这件家具。")
	var cost: int = ITEMS[item][1]
	if purse.coins < cost:
		return _fail("还差 %d 枚萝卜币。" % (cost - purse.coins))
	purse.coins -= cost
	owned |= 1 << item
	sim.days.wave += 1
	message = "买好了，选个位置摆上吧。"
	return true


func try_place(item: int, position: int, direction: int) -> bool:
	var placement := Vector2i(position, direction)
	if not _valid(item, placement, (1 << ITEMS.size()) - 1):
		return _fail("这个位置放不下。")
	samples.clear()
	preview = {item: placement}
	message = ""
	revision += 1
	return true


func visible_details() -> Dictionary:
	var result := details.duplicate()
	for key in samples:
		if samples[key] == null:
			result.erase(key)
		else:
			result[key] = samples[key]
	return result


# 选色和换照片共用家具的预览与撤销。相框只记录原相册编号。
func try_detail(sim, key: String, value: Variant) -> bool:
	if key not in FABRICS and key not in PRINTS:
		return _fail("找不到这件布置。")
	if not can_style(sim):
		return _fail("回家歇一歇再布置吧。")
	if key in PRINTS:
		if not placed.has(FRAME):
			return _fail("先在客厅摆好伙伴相框。")
		if value != null and (not Diary._photo_id(value) or not sim.days.photos.any(func(p): return p.id == value)):
			return _fail("相册里找不到这张照片。")
		# 玩家在同一帧内换走又换回原编号，原图文件可能已经更新。
		photo_revisions[key] = revision + 1
	elif value != null and (not value is int or value not in range(DYES.size())):
		return _fail("请重新选一种颜色。")
	preview.clear()
	if details.get(key) == value:
		samples.erase(key)
	else:
		samples[key] = value
	message = ""
	revision += 1
	return true


func cancel_preview() -> void:
	if preview.is_empty() and samples.is_empty():
		return
	preview.clear()
	samples.clear()
	revision += 1


func visible_layout() -> Dictionary:
	return placed.merged(preview, true)


func _remember() -> void:
	undo_stack.append({"layout": placed.duplicate(), "details": details.duplicate()})
	if undo_stack.size() > MAX_UNDO:
		undo_stack.pop_front()


func commit() -> bool:
	if not samples.is_empty():
		var next := visible_details()
		if not _valid_details(next, owned):
			return _fail("这组布置已经变了，请再选一次。")
		_remember()
		details = next
		cancel_preview()
		message = "换好啦。"
		return true
	if preview.is_empty():
		return _fail("先选一个位置。")
	var item: int = preview.keys()[0]
	if not has(item):
		return _fail("买下后才能摆放。")
	if placed.get(item) != preview[item]:
		_remember()
		placed[item] = preview[item]
	cancel_preview()
	message = "摆好了。"
	return true


func collect(item: int) -> bool:
	if not placed.has(item):
		return _fail("这件还收在柜子里。")
	_remember()
	placed.erase(item)
	preview.clear()
	samples.clear()
	revision += 1
	message = "收回柜子了。"
	return true


func collect_all() -> bool:
	if placed.is_empty():
		return _fail("客厅软装已经收好了。")
	_remember()
	placed.clear()
	preview.clear()
	samples.clear()
	revision += 1
	message = "客厅软装已收回，配色和照片都留着。"
	return true


func undo() -> bool:
	if undo_stack.is_empty():
		return _fail("还没有可以撤销的摆放。")
	var previous: Dictionary = undo_stack.pop_back()
	placed = previous.layout
	details = previous.details
	preview.clear()
	samples.clear()
	revision += 1
	message = "回到上一次摆放。"
	return true


static func quiet_room(sim, floor_id: int = 1) -> bool:
	return sim.actor().zone == floor_id and sim.actor().stair < 0. and not sim.meeting and sim.story <= 0. \
			and not sim.days.tale.active() and sim.days.night.active < 0 and not sim.days.night.ending \
			and not sim.is_bedtime() and not sim.manual and sim.days.duet.action == "" \
			and sim.days.bonds.action.is_empty() \
			and not (sim.days.using != "" and sim.days.until > sim.time)


static func available(sim) -> bool:
	return quiet_room(sim) and sim.days.habits.runs.is_empty()


static func can_style(sim) -> bool:
	return (quiet_room(sim) or quiet_room(sim, 2)) and sim.days.purse.unlocked and not sim.days.games.active()


static func _standard_slot(job: Dictionary) -> int:
	if job.kind != "日常" or job.z != 1 or job.item != "家居落座":
		return -1
	var slot: int = LABELS.find(job.label)
	if slot < 0 or job.goal != LANDINGS[slot] or job.duration != REST:
		return -1
	return slot


static func _autonomous_slot(job: Dictionary) -> int:
	if job.kind != "" or job.z != 1 or job.item not in AUTONOMOUS_ITEMS:
		return -1
	if job.duration != NAP_HOLD or not job.has("nap_slot") or not job.nap_slot is int:
		return -1
	var slot: int = int(job.nap_slot)
	if slot not in range(LANDINGS.size()) or job.goal != LANDINGS[slot] or job.label != LABELS[slot]:
		return -1
	return slot


static func _reserved(person: Dictionary) -> int:
	if person.tasks.is_empty():
		return -1
	var job: Dictionary = person.tasks[0]
	var slot: int = _standard_slot(job)
	return slot if slot >= 0 else _autonomous_slot(job)


func seated(sim, who: int) -> int:
	var person: Dictionary = sim.people[who]
	if person.tasks.is_empty():
		return -1
	# 自主趴睡把座位当作逻辑占用，但显示交给 companion_moments/autonomous_daily，
	# 不让普通落座绘制覆盖趴睡和陪伴的逐帧姿势。
	var slot := _standard_slot(person.tasks[0])
	if slot < 0 or person.zone != 1 or person.stair >= 0. or person.busy != LABELS[slot] \
			or person.remaining <= 0. or person.p.distance_to(LANDINGS[slot]) > .01:
		return -1
	return slot


func _free_slots(sim) -> Array[int]:
	var open: Array[int] = [0, 1, 2, 3, 4]
	for person: Dictionary in sim.people:
		open.erase(_reserved(person))
	return open


static func unclaimed(sim, who: int) -> bool:
	return not sim.days.habits._reserved(sim, who) \
			and not sim.days.habits._listed(who) and who not in [sim.days.bonds.invite.get("lead", -1), \
			sim.days.bonds.invite.get("mate", -1)]


func _ready_to_sit(sim, who: int) -> bool:
	var person: Dictionary = sim.people[who]
	return person.zone == 1 and Choices.free_to_play(person) and person.remaining <= 0. \
			and not person.bath_wait and unclaimed(sim, who)


func _queue(sim, who: int, slot: int) -> void:
	sim.queue(who, 1, LANDINGS[slot], LABELS[slot], "日常", "家居落座", REST)


func _release_autonomous(sim, who: int) -> void:
	var person: Dictionary = sim.people[who]
	if person.tasks.is_empty():
		return
	var first_ours: bool = _autonomous_slot(person.tasks[0]) >= 0
	var keep: Array = []
	var removed := false
	for task: Variant in person.tasks:
		if task is Dictionary and _autonomous_slot(task) >= 0:
			removed = true
		else:
			keep.append(task)
	if not removed:
		return
	if first_ours:
		# 清掉自己占用的当前行动；玩家后来追加的待办继续保留。
		sim.clear(who)
	person.tasks = keep


func sit(sim, together: bool = false) -> bool:
	if not available(sim) or reading.active():
		return _fail("等大家忙完，再坐下来歇歇。")
	var members: Array = sim.team(sim.selected).duplicate() if together else [sim.selected]
	if members.is_empty():
		return _fail("先选一位伙伴。")
	for who: int in members:
		_release_autonomous(sim, who)
	# 刚合上书的伙伴可能还坐着。沿用本人的座位，不给他再订一张凳子。
	var staying: Array[int] = []
	var joining: Array[int] = []
	for who: int in members:
		var person: Dictionary = sim.people[who]
		if together and seated(sim, who) >= 0 and person.tasks.size() == 1 and unclaimed(sim, who):
			staying.append(who)
		else:
			joining.append(who)
	if joining.is_empty():
		return _fail("已经坐好了。")
	var slots := _free_slots(sim)
	if slots.size() < joining.size():
		return _fail("座位满了，稍等一会儿。")
	for i: int in joining.size():
		var who: int = joining[i]
		if not _ready_to_sit(sim, who) or sim.nav.solve(1, sim.people[who].p, LANDINGS[slots[i]]).is_empty():
			return _fail("等同行的伙伴到客厅，空下来再一起坐。")
	# 所有人都能加入再延长休息。已有别的安排时，不更改任何人的任务或计时。
	for who: int in staying:
		# 已坐稳的伙伴不重播从落脚点坐到软垫的那一段。
		sim.people[who].remaining = maxf(sim.people[who].remaining, REST - SETTLE)
	for i: int in joining.size():
		_queue(sim, joining[i], slots[i])
	message = ""
	return true


func update(sim, dt: float) -> void:
	if reading.active():
		reading.update(sim)
		return
	if dt <= 0. or sim.time < next_rest or not placed.has(SOFA) or not available(sim):
		return
	if not sim.days.purse.unlocked:
		return
	var slots := _free_slots(sim)
	if slots.is_empty() or slots[0] > 1:
		return
	for who: int in sim.people.size():
		var person: Dictionary = sim.people[who]
		if who == sim.selected or not person.auto or sim.team(who).size() != 1:
			continue
		if not _ready_to_sit(sim, who) or person.p.distance_to(LANDINGS[slots[0]]) > 3.5:
			continue
		if sim.nav.solve(1, person.p, LANDINGS[slots[0]]).is_empty():
			continue
		_queue(sim, who, slots[0])
		next_rest = sim.time + 36.
		return
