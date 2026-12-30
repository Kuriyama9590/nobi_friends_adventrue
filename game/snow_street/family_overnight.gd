extends RefCounted
## 过夜只约定起床日期。走路、等人、睡眠和自然换日仍由生活模拟执行。
const Diary=preload("res://snow_street/family_diary.gd")
const Calendar=preload("res://snow_street/family_calendar.gd")
const MORNING:=9.*60.

static func tomorrow(sim)->int:
	return Calendar.next_day(Diary.day(sim))

static func next_date(day:int)->String:
	var due:=Calendar.next_day(day)
	return Diary.calendar(due) if due else "日历范围外"

static func conflict(sim)->String:
	var days=sim.days
	if not days.daily_home() or days.tale.away:return "只有独立日常档能睡到明早。"
	if sim.meeting:return "晚饭还在集合，等大家散席再睡吧。"
	if sim.story>0. or days.night.ending or days.night.active>=0:return "正在赴约或演出，结束后再睡吧。"
	if days.duet.action!="" or not days.bonds.action.is_empty() or days.habits._pair_running():
		return "伙伴们正在一起活动，等他们忙完吧。"
	if days.games.active() or days.furniture.reading.active() or (days.using!="" and days.until>sim.time):
		return "家里的活动还没结束，稍后再睡吧。"
	if days.river.fisher>=0 or not days.river.party.is_empty():return "先结束钓鱼或野餐吧。"
	if days.market.cart>=0:return "先去集市收摊吧。"
	if days.tea.visiting(sim):return "先陪客人喝完茶吧。"
	return ""

static func reason(sim,overnight:=true)->String:
	var why:=conflict(sim)
	if why!="":return why
	if overnight and not tomorrow(sim):return "已经是日历最后一天了。"
	if sim.is_bedtime():return "已经约好一起睡了，等起床后再安排吧。"
	if sim.pace<=0.:return "时钟已暂停，先选一个倍速吧。"
	if sim.manual:return "先停下脚步再安排吧。"
	for i in sim.people.size():
		var a:Dictionary=sim.people[i]
		if a.busy!="" or a.remaining>0. or a.stair>=0. or a.bath_wait or a.waiting or a.moving:
			return "%s 正忙，等忙完再睡吧。"%sim.HEROES[i]
		if a.tasks.size()>=sim.TASK_LIMIT:return "%s 的待办已满，先完成一件吧。"%sim.HEROES[i]
		if a.tasks.any(func(t):return t.kind=="围炉" or t.has("tale_pose") or t.has("tale_route")):
			return "还有团聚或故事行程，结束后再睡吧。"
	return ""

## 只在五只同一轮自然睡醒的那一帧取代普通时钟步长。目标日已到就只补到九点。
static func wake_minutes(sim,dt:float)->float:
	var first:Dictionary=sim.people[0]
	if first.tasks.is_empty() or not first.tasks[0].has("wake_day"):return -1.
	var target:Variant=first.tasks[0].wake_day
	if not target is int or target<=0 or conflict(sim)!="":return -1.
	for a in sim.people:
		if a.zone!=2 or a.busy!="睡觉" or a.remaining<=0. or a.remaining>dt or a.tasks.is_empty():return -1.
		var task:Dictionary=a.tasks[0]
		if task.kind!="睡觉" or not is_same(task.get("wake_day"),target):return -1.
	if target==tomorrow(sim):return 1440.+MORNING
	if target==Diary.day(sim) and sim.minutes<MORNING:return MORNING
	return -1.
