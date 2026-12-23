extends RefCounted
## 白鲸洗衣（27 室）的免费洗围巾玩法。只读写 sim.time 与 sim.done["laundry"]，
## 不改货币、背包、装备或任务；一篮围巾洗 7 秒、烘 5 秒，完成后可再洗下一篮。

const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const KEY:="laundry"
const SAVE_VERSION:=1
const WASH_TIME:=7.
const DRY_TIME:=5.
const WASH_COST:=0
const REACH_MIN:=.43
const REACH_MAX:=1.90
const SIDE_MAX:=.70
const REACH_EPS:=.00001

static func _slot_ready(value:Variant)->int:
	if not (value is int or value is float):return -1
	var number:=float(value)
	if not is_finite(number) or number!=floorf(number):return -1
	if number<0. or number>=float(Shops.WASHERS.size()):return -1
	return int(number)

static func _stage_ready(value:Variant)->String:
	if not value is String:return ""
	return value if value in ["wash","dry"] else ""

static func _normal(index:int)->Vector2:
	return Vector2.DOWN if index<5 else Vector2.LEFT

static func _open(sim)->bool:
	if sim==null:return false
	if sim.has_method("open"):
		var value:Variant=sim.open("白鲸洗衣")
		if value is bool:return value
	var hours:Array=Catalog.hours("白鲸洗衣")
	if hours.is_empty():return false
	var m:Variant=sim.get("minutes")
	if not (m is float or m is int) or not is_finite(float(m)):return false
	return fposmod(float(m),1440.)>=float(hours[0])*60. and fposmod(float(m),1440.)<float(hours[1])*60.

static func _after_close(sim)->bool:
	var hours:Array=Catalog.hours("白鲸洗衣")
	if hours.is_empty():return false
	var m:Variant=sim.get("minutes")
	if not (m is float or m is int) or not is_finite(float(m)):return false
	return fposmod(float(m),1440.)>=float(hours[1])*60.

static func _read(sim)->Dictionary:
	if sim==null:return {}
	var d:Variant=sim.get("done")
	if not d is Dictionary:return {}
	if not d.has(KEY):return {}
	var raw:Variant=d[KEY]
	if not raw is Dictionary:return {}
	if typeof(raw.get("v",null))!=TYPE_INT or int(raw.get("v",0))!=SAVE_VERSION:return {}
	var index:=_slot_ready(raw.get("slot",null))
	if index<0:return {}
	var stage:=_stage_ready(raw.get("stage",null))
	if stage=="":return {}
	var since_value:Variant=raw.get("since",null)
	if not (since_value is float or since_value is int):return {}
	var since:=float(since_value)
	if not is_finite(since):return {}
	var now_value:Variant=sim.get("time")
	if not (now_value is float or now_value is int):return {}
	var now:=float(now_value)
	if not is_finite(now) or now<0.:return {}
	# 起始时刻早于零或晚于当前生活时钟，视为损坏并回到待机，不消耗异常档。
	if since<0. or since>now:return {}
	return {"slot":index,"stage":stage,"since":since,"now":now}

static func _phase_of(state:Dictionary)->String:
	var passed:=maxf(0.,float(state.now)-float(state.since))
	if state.stage=="wash":
		return "wet" if passed>=WASH_TIME else "wash"
	return "ready" if passed>=DRY_TIME else "dry"

static func _remaining(state:Dictionary)->int:
	var total:=WASH_TIME if state.stage=="wash" else DRY_TIME
	var left:=total-maxf(0.,float(state.now)-float(state.since))
	if left<=0.:return 0
	return maxi(1,ceili(left))

static func _store(sim,index:int,stage:String)->bool:
	if sim==null:return false
	var now_value:Variant=sim.get("time")
	if not (now_value is float or now_value is int):return false
	var now:=float(now_value)
	if not is_finite(now) or now<0.:return false
	var d:Variant=sim.get("done")
	# 损坏的 done 不覆盖重建，只放弃这次写入，避免波及其它玩法字段。
	if not d is Dictionary:return false
	d[KEY]={"v":SAVE_VERSION,"slot":index,"stage":stage,"since":now}
	return true

static func _clear(sim)->void:
	if sim==null:return
	var d:Variant=sim.get("done")
	if d is Dictionary:d.erase(KEY)

static func near(sim)->int:
	if sim==null:return -1
	var actor:Variant=sim.actor()
	if not actor is Dictionary:return -1
	var zone:Variant=actor.get("zone",-1)
	if not zone is int or zone!=Shops.LAUNDRY:return -1
	var pos:Variant=actor.get("p",null)
	if not pos is Vector2 or not pos.is_finite():return -1
	var p:Vector2=pos
	var best:=-1
	var best_gap:=INF
	for i in Shops.WASHERS.size():
		var w:Vector2=Shops.WASHERS[i]
		var normal:=_normal(i)
		var delta:=p-w
		var depth:=delta.dot(normal)
		var side:=absf(delta.cross(normal))
		if depth<REACH_MIN-REACH_EPS or depth>REACH_MAX+REACH_EPS or side>SIDE_MAX+REACH_EPS:continue
		var gap:=p.distance_squared_to(w+normal)
		if gap<best_gap:
			best_gap=gap
			best=i
	return best

static func slot(sim)->int:
	var state=_read(sim)
	if state.is_empty():return -1
	return int(state.slot)

static func phase(sim)->String:
	var state=_read(sim)
	if state.is_empty():return "idle"
	return _phase_of(state)

static func elapsed(sim)->float:
	var state=_read(sim)
	if state.is_empty():return 0.
	var passed:=maxf(0.,float(state.now)-float(state.since))
	if state.stage=="wash":return clampf(passed,0.,WASH_TIME)
	return clampf(passed,0.,DRY_TIME)

static func use(sim)->bool:
	var index:=near(sim)
	if index<0:return false
	var state=_read(sim)
	if not state.is_empty():
		var active:int=int(state.slot)
		if active!=index:
			sim.say("这篮还在 %d 号机，先回原台接着弄吧。"%[active+1])
			return true
		match _phase_of(state):
			"wash":
				sim.say("还在洗呢，还有 %d 秒。"%_remaining(state))
				return true
			"wet":
				if not _store(sim,index,"dry"):
					sim.say("这台机器好像卡住了，等会儿再试吧。")
					return true
				sim.say("洗好啦，放进烘干机烘 5 秒。")
				return true
			"dry":
				sim.say("还在烘呢，还有 %d 秒。"%_remaining(state))
				return true
			"ready":
				_clear(sim)
				sim.say("围巾烘得暖乎乎，收进篮子里啦。")
				return true
	if not _open(sim):
		var hours:Array=Catalog.hours("白鲸洗衣")
		if not hours.is_empty() and _after_close(sim)==false:
			sim.say("还没开门，白鲸洗衣 %02d:00 开门。"%int(hours[0]))
		else:
			sim.say("白鲸洗衣已经打烊啦，明天再来洗吧。")
		return true
	if not _store(sim,index,"wash"):
		sim.say("这台机器好像卡住了，等会儿再试吧。")
		return true
	sim.say("把围巾放进 %d 号机洗啦，7 秒就好。"%[index+1])
	return true

static func hint(sim,touch:=false)->String:
	var index:=near(sim)
	if index<0:return ""
	var state=_read(sim)
	if not state.is_empty():
		var active:int=int(state.slot)
		if active!=index:return "回 %d 号机"%[active+1]
		match _phase_of(state):
			"wash","dry":return "还有 %d 秒"%_remaining(state)
			"wet":return "放进烘干机"
			"ready":return "收围巾"
	if not _open(sim):
		return "已打烊" if _after_close(sim) else "还没开门"
	return "洗围巾"
