extends RefCounted
## 非存档的自主日常。只读队伍、背包与家具状态，不结算物品或进度。
const Choices=preload("res://snow_street/companion_choices.gd")
const Pose=preload("res://snow_street/companion_pose.gd")
const Furniture=preload("res://snow_street/family_furniture.gd")

const POSE_PATH:="res://snow_street/autonomous_daily_pose.gd"
const KINDS:=[&"nudge",&"echo_yesbi",&"echo_nobi",&"nap_form",&"bibi_read",&"bobo_kitchen",
	&"banban_pad",&"hide_seek",&"nobi_play",&"bobo_outdoor"]
const LIVE_KINDS:=[&"nudge",&"echo_yesbi",&"echo_nobi",&"bibi_read",&"nobi_play"]
const NAP_KINDS:=[&"nap_form",&"nap_guard"]
const SEAT_KINDS:=[&"nap_form",&"nap_guard",&"banban_pad"]
const STAGED_KINDS:=[&"bobo_kitchen",&"banban_pad",&"hide_seek",&"bobo_outdoor"]
const LENGTH:={&"nudge":5.8,&"echo_yesbi":6.1,&"echo_nobi":6.4,&"nap_form":16.0,&"nap_guard":16.0,
	&"bibi_read":12.4,&"bobo_kitchen":12.4,&"banban_pad":13.6,&"hide_seek":15.4,&"nobi_play":7.4,
	&"bobo_outdoor":10.8}
## 贴身动作只按实际肩宽留出接触带；隔空模仿可稍远，但不做拥抱、贴脸。
const CONTACT_MIN:=0.82
const CONTACT_MAX:=1.28
const NEAR_LIMIT:={&"nudge":CONTACT_MAX,&"echo_yesbi":2.62,&"echo_nobi":CONTACT_MAX}
const NAP_ITEM_BANBAN:="autonomous_daily:nap"
const NAP_ITEM_BIBI:="autonomous_daily:guard"
const KITCHEN_ITEM:="autonomous_daily:kitchen"
const KITCHEN_RETURN_ITEM:="autonomous_daily:kitchen_return"
const ROUTE_RETURN_ITEM:="autonomous_daily:return"
const HIDE_HIDER_ITEM:="autonomous_daily:hide"
const HIDE_SEEK_ITEM:="autonomous_daily:seek"
const OUTDOOR_ITEM:="autonomous_daily:outdoor"
const OWN_ITEMS:=[NAP_ITEM_BANBAN,NAP_ITEM_BIBI,KITCHEN_ITEM,KITCHEN_RETURN_ITEM,ROUTE_RETURN_ITEM,HIDE_HIDER_ITEM,HIDE_SEEK_ITEM,OUTDOOR_ITEM]
const KITCHEN_COUNTER:=Vector2(14.38,3.01)
const BOBO_WINDOW_SHOP:=10
const BOBO_WINDOW:=Vector2(-51.15,-15.205)
const OUTDOOR_ROUTE_WAIT:=48.0
## 自然触发只接主控眼前可达的一小段路；显式起演仍保留慢帧长距离能力。
const OUTDOOR_SHORT_WALK:=4.0
const OUTDOOR_WALK_SPEED:=3.35
const HIDE_SPOT:=Vector2(3.15,5.74)
const HIDE_WATCH_SPOTS:=[Vector2(3.3,4.5),Vector2(2.7,5.2),Vector2(2.75,4.8),Vector2(3.55,4.83)]
const ROUTE_HOLD:=60.0
const ROUTE_WAIT:=15.0
const NAP_FIRST:=42.0
const NAP_COOLDOWN:=78.0
const NAP_RETRY:=34.0
const NAP_WAIT:=12.0

var sequence:=0
var nudge_turn:=0
var yesbi_turn:=0
var nobi_turn:=0
var bibi_turn:=0
var kitchen_turn:=0
var pad_turn:=0
var pad_last_slot:=-1
var hide_turn:=0
var nobi_play_turn:=0
var outdoor_turn:=0
var recent_keys:Array[String]=[]
var last_partner:Dictionary={}
var nap_phase:=""
var nap_slots:Array[int]=[-1,-1]
var nap_round:=0
var nap_hero:=-1
var nap_cooldown:=NAP_FIRST
var nap_wait:=0.0
var route_phase:=""
var route_kind:=""
var route_event:Dictionary={}
var route_tasks:Dictionary={}
var route_hero:=-1
var route_wait:=0.0
var _pose_script:Script=null
var _save_result:Signal

func reset(sim=null)->void:
	if sim!=null:_clear_tasks(sim)
	sequence=0
	nudge_turn=0
	yesbi_turn=0
	nobi_turn=0
	bibi_turn=0
	kitchen_turn=0
	pad_turn=0
	pad_last_slot=-1
	hide_turn=0
	nobi_play_turn=0
	outdoor_turn=0
	recent_keys.clear()
	last_partner.clear()
	nap_phase=""
	nap_slots=[-1,-1]
	nap_round=0
	nap_hero=-1
	nap_cooldown=NAP_FIRST
	nap_wait=0.0
	_reset_route()

func sanitize(sim)->void:
	_clear_tasks(sim)
	nap_phase=""
	nap_slots=[-1,-1]
	nap_hero=-1
	nap_wait=0.0
	pad_last_slot=-1
	_reset_route()

# writing 在取槽锁前就会触发。磁盘内容由 saved_people 过滤，等本次自动档成功
# （含内容相同的去重）再让现场退场。手动快照与失败写入都不打断演出。
func prepare_save(sim)->void:
	if _save_result.is_null():return
	_save_result.connect(_after_save.bind(sim),CONNECT_ONE_SHOT)

func _after_save(ok:bool,_usec:int,_changed:bool,sim)->void:
	if not ok:return
	_clear_tasks(sim)
	if nap_phase!="":
		nap_cooldown=NAP_RETRY
	nap_phase=""
	nap_slots=[-1,-1]
	nap_hero=-1
	nap_wait=0.0
	pad_last_slot=-1
	_reset_route()

func active()->bool:
	return nap_phase!="" or route_phase!=""

func holds(who:int)->bool:
	return nap_phase!="" and who in [2,3]

func held_slots()->Array[int]:
	var result:Array[int]=[]
	if nap_phase=="" or nap_slots.size()!=2:
		return result
	for slot in nap_slots:
		if slot>=0 and slot not in result:
			result.append(slot)
	return result

func tick(dt:float)->void:
	if dt>0. and nap_cooldown>0.:
		nap_cooldown=maxf(0.,nap_cooldown-dt)

static func _ours(task:Dictionary)->bool:
	return String(task.get("kind",""))=="" and String(task.get("item","")) in OWN_ITEMS

func _clear_tasks(sim)->void:
	for who in range(sim.people.size()):
		var a:Dictionary=sim.people[who]
		if a.tasks.is_empty():
			continue
		var first_ours:bool=_ours(a.tasks[0])
		var keep:Array=[]
		var found:=false
		for task in a.tasks:
			if _ours(task):
				found=true
			else:
				keep.append(task)
		if not found:
			continue
		if not first_ours:
			a.tasks=keep
			continue
		if keep.is_empty():
			sim.clear(who)
			continue
		# 只撤掉自主日常自己的在途任务，保留玩家后来追加的待办。
		a.tasks=keep
		_reset_motion(a,sim.time)

static func _reset_motion(a:Dictionary,now:float)->void:
	a.path=PackedVector2Array()
	a.waiting=false
	a.remaining=0.
	a.busy=""
	a.intent=""
	a.stair=-1.
	a.moving=false
	a.trail=false
	a.bath_wait=false
	a.next_idle=now+14.

# 手动保存、自动保存和预览共用。只处理快照副本，不能调用会撤销现场互动的 sim.clear。
# 玩家也有空 kind 的移动任务，只按自主层保留的 item 精确匹配。
static func saved_people(people:Array,now:float)->Array:
	var saved:=people.duplicate(true)
	for a:Dictionary in saved:
		if a.tasks.is_empty():continue
		var first_ours:=_ours(a.tasks[0])
		a.tasks=a.tasks.filter(func(task):return not _ours(task))
		if first_ours:_reset_motion(a,now)
	return saved

func stand_down(sim)->void:
	_clear_tasks(sim)
	if nap_phase!="":
		nap_cooldown=NAP_RETRY
	nap_phase=""
	nap_slots=[-1,-1]
	nap_hero=-1
	nap_wait=0.0
	_reset_route()

func finish(sim)->void:
	_clear_tasks(sim)
	nap_phase=""
	nap_slots=[-1,-1]
	nap_hero=-1
	nap_wait=0.0
	nap_cooldown=NAP_COOLDOWN
	_reset_route()

func _reset_route()->void:
	route_phase=""
	route_kind=""
	route_event={}
	route_tasks={}
	route_hero=-1
	route_wait=0.0

static func _near(sim,a:int,b:int,limit:float=2.46)->bool:
	return Choices.near(sim,a,b,limit)

static func _contact(sim,a:int,b:int)->bool:
	var gap:float=sim.people[a].p.distance_to(sim.people[b].p)
	return gap>=CONTACT_MIN and gap<=CONTACT_MAX and Choices.near(sim,a,b,CONTACT_MAX)

func _eligible_ids(game)->Array[int]:
	var sim=game.sim
	var result:Array[int]=[]
	for raw in sim.team(sim.selected):
		var i:int=int(raw)
		if sim.people[i].zone!=sim.actor().zone:
			continue
		if Choices.free_to_play(sim.people[i]):
			result.append(i)
	return result

## 已在街坊且实际开启独行自由活动的 Bobo。玩家仍控制自己那只，不替任何人开门或授权。
func _outdoor_member_ok(sim,who:int)->bool:
	if who!=1 or sim==null or sim.people.size()<5:
		return false
	if sim.selected==1 or sim.selected<0 or sim.selected>=sim.people.size():
		return false
	if sim.team(1).size()!=1:
		return false
	var bobo:Dictionary=sim.people[1]
	if bobo.zone!=0 or bobo.stair>=0. or not bobo.auto or bobo.bath_wait:
		return false
	if 1==sim.tracks_occupant:
		return false
	if 1 in sim.days.river.party or sim.days.river.fisher==1 or sim.days.river.host==1:
		return false
	var bonds=sim.days.bonds
	if 1 in [bonds.invite.get("lead",-1),bonds.invite.get("mate",-1)]:
		return false
	return true

func _outdoor_bobo_ready(sim)->bool:
	if not _outdoor_member_ok(sim,1):
		return false
	if route_phase!="" or nap_phase!="":
		return false
	var bobo:Dictionary=sim.people[1]
	if not Choices.free_to_play(bobo) or bobo.remaining>0.:
		return false
	if sim.days.habits._reserved(sim,1) or sim.days.habits._listed(1):
		return false
	return true

## 仅复核“已出发”的独行路线时放行同街主控步行；自然抽池和起演仍要求停稳。
func _outdoor_walking_quiet(sim)->bool:
	if sim.meeting or sim.story>0. or sim.pace<=0. or sim.is_bedtime():
		return false
	if sim.days.night.active>=0 or sim.days.night.ending or sim.days.games.active():
		return false
	if sim.days.duet.action!="" or not sim.days.bonds.action.is_empty():
		return false
	if sim.days.furniture.reading.active() or sim.days.tale.active():
		return false
	if sim.days.using!="" and sim.days.until>sim.time:
		return false
	if sim.days.habits._pair_running() or not sim.days.habits.invite.is_empty() or sim.days.habits.idle.speaking(sim):
		return false
	return true

func _outdoor_short_walk(sim)->bool:
	var here:Vector2=sim.people[1].p
	if here.distance_to(BOBO_WINDOW)<=.08:
		return true
	var route:PackedVector2Array=sim.nav.solve(0,here,BOBO_WINDOW)
	if route.is_empty():
		return false
	var total:=0.0
	for raw in route:
		var point:Vector2=raw
		total+=here.distance_to(point)
		here=point
	return total<=OUTDOOR_SHORT_WALK*OUTDOOR_WALK_SPEED+.02

func _outdoor_allowed(sim,underway:=false)->bool:
	if sim==null or sim.people.is_empty():
		return false
	var walking_main:bool=sim.manual or sim.actor().moving
	if underway and walking_main:
		if not _outdoor_walking_quiet(sim):
			return false
	elif not sim.days.habits.ambient_quiet(sim):
		return false
	if sim.actor().zone!=0 or sim.actor().stair>=0.:
		return false
	if sim.actor().moving and not underway:
		return false
	if sim.days.river.fisher>=0 or sim.days.river.host>=0:
		return false
	if sim.days.games.active() or sim.days.games.concert.running or sim.days.games.tent.active():
		return false
	if sim.days.furniture.reading.active():
		return false
	if sim.days.using!="" and sim.days.until>sim.time:
		return false
	for person in sim.people:
		if String(person.busy).begins_with("烹饪"):
			return false
		if not person.tasks.is_empty() and String(person.tasks[0].get("kind",""))=="烹饪":
			return false
	return true

func _pick_partner(sim,ids:Array[int],lead:int,order:Array,turn:int,kind:String)->int:
	var candidates:Array[int]=[]
	for step in order.size():
		var who:int=int(order[(turn+step)%order.size()])
		if who==lead or who not in ids:
			continue
		if _contact(sim,lead,who):
			candidates.append(who)
	if candidates.is_empty():
		return -1
	var pick:=0
	var last:int=int(last_partner.get(kind,-1))
	if candidates.size()>1 and candidates[pick]==last:
		pick=(pick+1)%candidates.size()
	return candidates[pick]

func _key(event:Dictionary)->String:
	return "%s:%d:%d:%d"%[String(event.get("kind","")),int(event.get("lead",-1)),
		int(event.get("friend",-1)),int(event.get("variant",0))]

func _remember(event:Dictionary)->void:
	var key:=_key(event)
	recent_keys.push_front(key)
	if recent_keys.size()>6:
		recent_keys.pop_back()
	var kind:String=String(event.get("kind",""))
	last_partner[kind]=int(event.get("friend",-1))
	if kind=="nudge":
		nudge_turn+=1
	elif kind=="echo_yesbi":
		yesbi_turn+=1
	elif kind=="echo_nobi":
		nobi_turn+=1
	elif kind=="bibi_read":
		bibi_turn+=1
	elif kind=="bobo_kitchen":
		kitchen_turn+=1
	elif kind=="banban_pad":
		pad_turn+=1
		var chosen:=int(event.get("slot",-1))
		if chosen>=0:
			pad_last_slot=chosen
	elif kind=="hide_seek":
		hide_turn+=1
	elif kind=="nobi_play":
		nobi_play_turn+=1
	elif kind=="bobo_outdoor":
		outdoor_turn+=1
	sequence+=1

func _pad_slot_open(sim,slot:int)->bool:
	if slot<0 or slot>=Furniture.LANDINGS.size():
		return false
	if _slot_taken(sim,slot) or not _reachable(sim,3,slot):
		return false
	return _spot_free(sim,3,Furniture.LANDINGS[slot],.62)

## 每次换到没有占用、可达且离当前落脚点有实际位移的另一块软垫或沙发座。
func _choose_pad_slot(sim)->int:
	for raw in _rotated([0,1,2,3,4],pad_turn):
		var slot:int=int(raw)
		if slot==pad_last_slot or not _pad_slot_open(sim,slot):
			continue
		if sim.people[3].p.distance_to(Furniture.LANDINGS[slot])>.42:
			return slot
	return -1

func _hide_plan(sim)->Dictionary:
	var hider:int=0 if hide_turn%2==0 else 4
	var seeker:int=4 if hider==0 else 0
	if not _reachable_point(sim,hider,HIDE_SPOT) or not _spot_free(sim,hider,HIDE_SPOT,.76):
		return {}
	for raw in _rotated(HIDE_WATCH_SPOTS,hide_turn):
		var watch:Vector2=raw
		if watch.distance_to(HIDE_SPOT)<1.05 or not sim.nav.clear(1,watch,HIDE_SPOT):
			continue
		if not _reachable_point(sim,seeker,watch) or not _spot_free(sim,seeker,watch,.72):
			continue
		return {"hider":hider,"seeker":seeker,"hide_spot":HIDE_SPOT,"watch_spot":watch}
	return {}

## 两人同行且此刻已有可执行双人候选时，先不抽单人离队项，避免留下一只原地落单。
## 只检查当前真实候选；多人、独处、没有合适双人互动时仍沿用原抽池。
func _pair_keeps_together(game,eligible:Array[int],own:Array,run_left:float)->bool:
	var sim=game.sim
	var team:Array=sim.team(sim.selected)
	if team.size()!=2 or eligible.size()!=2:
		return false
	for raw in team:
		if int(raw) not in eligible:
			return false
	var actual:Array=Choices.list(game,run_left)
	actual.append_array(own)
	for item in actual:
		if not (item is Dictionary):
			continue
		var event_ids:Array=item.get("ids",[])
		if event_ids.size()<2:
			continue
		var together:=true
		for raw in team:
			if int(raw) not in event_ids:
				together=false
				break
		if together:
			return true
	return false

func list(game,_run_left:float)->Array:
	var sim=game.sim
	var ids:=_eligible_ids(game)
	var result:Array=[]
	if not sim.days.habits.ambient_quiet(sim):
		return result
	# Nobi 会找一个近旁的朋友肩碰肩；第一拍由 Nobi 起，第二拍按对方性格回应。
	if 0 in ids:
		var friend:int=_pick_partner(sim,ids,0,[1,3,2,4],nudge_turn,"nudge")
		if friend>=0 and sim.days.habits.ambient_ok(sim,[0,friend]):
			var variant:int=[1,3,2,4].find(friend)
			var event:Dictionary={"kind":"nudge","daily":true,"lead":0,"friend":friend,"ids":[0,friend],
				"weight":3.95+(.35 if friend==3 else 0.),
				"item":"","owner":-1,"length":LENGTH[&"nudge"],"variant":variant}
			result.append(event)
	# Nobi 换一位可接触的朋友，轻拍邀玩、蹦回两步，再等对方回拍。
	if 0 in ids:
		var playmate:int=_pick_partner(sim,ids,0,[1,3,2,4],nobi_play_turn,"nobi_play")
		if playmate>=0 and sim.days.habits.ambient_ok(sim,[0,playmate]):
			var event_p:Dictionary={"kind":"nobi_play","daily":true,"lead":0,"friend":playmate,
				"ids":[0,playmate],"weight":3.55+(.18 if playmate!=1 else 0.),
				"item":"","owner":-1,"length":LENGTH[&"nobi_play"],"variant":nobi_play_turn%4}
			result.append(event_p)
	# Bibi 与 Yesbi 轮流起头，另一只延迟模仿，再把动作送回来。
	if 2 in ids and 4 in ids and _near(sim,2,4,float(NEAR_LIMIT[&"echo_yesbi"])) \
			and sim.days.habits.ambient_ok(sim,[2,4]):
		var lead_y:int=2 if yesbi_turn%2==0 else 4
		var friend_y:int=4 if lead_y==2 else 2
		var event_y:Dictionary={"kind":"echo_yesbi","daily":true,"lead":lead_y,"friend":friend_y,"ids":[2,4],
			"weight":3.35,"item":"","owner":-1,"length":LENGTH[&"echo_yesbi"],
			"variant":yesbi_turn%4}
		result.append(event_y)
	# Nobi 和 Bobo 的贴贴轮流由一边先靠过去，另一边慢半拍搭回来。
	if 0 in ids and 1 in ids and _contact(sim,0,1) \
			and sim.days.habits.ambient_ok(sim,[0,1]):
		var variant_n:int=nobi_turn%4
		var lead_n:int=0 if nobi_turn%2==0 else 1
		var friend_n:int=1 if lead_n==0 else 0
		var event_n:Dictionary={"kind":"echo_nobi","daily":true,"lead":lead_n,"friend":friend_n,"ids":[0,1],
			"weight":3.6,"item":"","owner":-1,"length":LENGTH[&"echo_nobi"],
			"variant":variant_n}
		result.append(event_n)
	# Bibi 独自读绘本：不拉人陪读，留在原地慢慢翻页、合书。
	if 2 in ids and _allowed(sim) and sim.people[2].zone==1:
		var event_b:Dictionary={"kind":"bibi_read","daily":true,"lead":2,"friend":-1,"ids":[2],
			"weight":3.25,"item":"","owner":-1,"length":LENGTH[&"bibi_read"],
			"variant":bibi_turn%4}
		result.append(event_b)
	# Bobo 闲时去料理台翻看真书，不碰锅、食材、杯盘和账本；散场自己回客厅。
	if 1 in ids and sim.selected!=1 and _allowed(sim) and sim.people[1].zone==1 \
			and _spot_free(sim,1,KITCHEN_COUNTER,.82) and _reachable_point(sim,1,KITCHEN_COUNTER):
		var event_k:Dictionary={"kind":"bobo_kitchen","daily":true,"staged":true,"lead":1,"friend":-1,"ids":[1],
			"weight":2.9,"item":"","owner":-1,"length":LENGTH[&"bobo_kitchen"],
			"variant":kitchen_turn%4,"target":KITCHEN_COUNTER,"origin":sim.people[1].p}
		result.append(event_k)
	# Banban 每轮换到另一块空着的软垫或沙发座，先落脚再试探、蜷好，结束站起。
	if 3 in ids and sim.selected!=3 and _allowed(sim) and sim.people[3].zone==1:
		var pad_slot:=_choose_pad_slot(sim)
		if pad_slot>=0:
			var event_pad:Dictionary={"kind":"banban_pad","daily":true,"staged":true,"lead":3,"friend":-1,"ids":[3],
				"weight":2.85,"item":"","owner":-1,"length":LENGTH[&"banban_pad"],"slot":pad_slot,
				"variant":pad_turn%4,"target":Furniture.LANDINGS[pad_slot],"origin":sim.people[3].p}
			result.append(event_pad)
	# Yesbi 和 Nobi 轮流藏、找。主控留在画外观望，双方只走真实可达点的任务。
	if 0 in ids and 4 in ids and sim.selected not in [0,4] and _allowed(sim):
		var hide_info:=_hide_plan(sim)
		if not hide_info.is_empty():
			var hider:int=int(hide_info.hider)
			var seeker:int=int(hide_info.seeker)
			var event_h:Dictionary={"kind":"hide_seek","daily":true,"staged":true,"lead":hider,"friend":seeker,
				"ids":[hider,seeker],"weight":3.1,"item":"","owner":-1,
				"length":LENGTH[&"hide_seek"],"variant":hide_turn%4,
				"hider":hider,"seeker":seeker,"hide_spot":HIDE_SPOT,"watch_spot":hide_info.watch_spot}
			result.append(event_h)
	# Bobo 已被玩家带到街坊且独行自由活动开启时，自己去麦穗巷橱窗看看再沿原路回来。
	if _outdoor_bobo_ready(sim) and _outdoor_allowed(sim) and _outdoor_short_walk(sim) \
			and _reachable_point(sim,1,BOBO_WINDOW,0) and _spot_free(sim,1,BOBO_WINDOW,.82,0):
		var event_o:Dictionary={"kind":"bobo_outdoor","daily":true,"staged":true,"lead":1,"friend":-1,"ids":[1],
			"weight":3.05,"item":"","owner":-1,"length":LENGTH[&"bobo_outdoor"],"variant":outdoor_turn%4,
			"target":BOBO_WINDOW,"focus":sim.Plan.Shops.street(BOBO_WINDOW_SHOP),"origin":sim.people[1].p}
		result.append(event_o)
	if _pair_keeps_together(game,ids,result,_run_left):
		var together:Array=[]
		for event_item in result:
			var event_ids:Array=event_item.get("ids",[])
			if String(event_item.get("kind","")) in STAGED_KINDS and event_ids.size()==1:
				continue
			together.append(event_item)
		result=together
	for event_item in result:
		var hit:=recent_keys.find(_key(event_item))
		if hit==0:
			event_item.weight*=.28
		elif hit>0:
			event_item.weight*=maxf(.38,1.-.14*float(hit))
	return result

func note(event:Dictionary)->void:
	if String(event.get("kind","")) in LIVE_KINDS:
		_remember(event)

func _allowed(sim)->bool:
	if not Furniture.available(sim) or not sim.days.habits.ambient_quiet(sim):
		return false
	if sim.days.river.fisher>=0 or sim.days.river.host>=0:
		return false
	if sim.days.games.active() or sim.days.furniture.reading.active():
		return false
	return true

func _slot_taken(sim,slot:int)->bool:
	for person in sim.people:
		if Furniture._reserved(person)==slot:
			return true
	return false

func _reachable(sim,who:int,slot:int)->bool:
	var landing:Vector2=Furniture.LANDINGS[slot]
	if sim.people[who].p.distance_to(landing)<=.08:
		return true
	return not sim.nav.solve(1,sim.people[who].p,landing).is_empty()

func _reachable_point(sim,who:int,point:Vector2,zone:int=1)->bool:
	if not point.is_finite() or not sim.nav.allows(zone,point):
		return false
	if sim.people[who].zone!=zone:
		return false
	if sim.people[who].p.distance_to(point)<=.08:
		return true
	return not sim.nav.solve(zone,sim.people[who].p,point).is_empty()

func _spot_free(sim,who:int,point:Vector2,clearance:float=.86,zone:int=1)->bool:
	for i in sim.people.size():
		if i==who:
			continue
		var other:Dictionary=sim.people[i]
		if other.zone==zone and other.stair<0. and other.p.distance_to(point)<clearance:
			return false
	return true

func _rotated(values:Array,turn:int)->Array:
	var result:Array=[]
	for i in values.size():
		result.append(values[(i+turn)%values.size()])
	return result

static func _gap_less(a:Dictionary,b:Dictionary)->bool:
	return float(a.get("gap",INF))<float(b.get("gap",INF))

func can_start_nap(game)->bool:
	var sim=game.sim
	if nap_phase!="" or route_phase!="" or nap_cooldown>0. or sim.selected in [2,3]:
		return false
	if not _allowed(sim):
		return false
	var team:Array=sim.team(sim.selected)
	if 2 not in team or 3 not in team:
		return false
	for who in [2,3]:
		var person:Dictionary=sim.people[who]
		if person.zone!=1 or person.stair>=0. or person.remaining>0. or person.bath_wait:
			return false
		if not Choices.free_to_play(person):
			return false
	return true

func try_start_nap(game)->bool:
	if not can_start_nap(game):
		return false
	var sim=game.sim
	var order:Array=_rotated([0,1,2,3,4],nap_round)
	var round_id:int=nap_round
	for slot_b in order:
		if _slot_taken(sim,slot_b) or not _reachable(sim,3,slot_b):
			continue
		var guards:Array=[]
		for slot_g in 5:
			if slot_g==slot_b or _slot_taken(sim,slot_g) or not _reachable(sim,2,slot_g):
				continue
			guards.append({"slot":slot_g,"gap":Furniture.SEATS[slot_g].distance_to(Furniture.SEATS[slot_b])})
		if guards.is_empty():
			continue
		guards.sort_custom(_gap_less)
		var pick_guard:int=int(guards[mini(round_id%2,guards.size()-1)].slot)
		if not sim.queue(3,1,Furniture.LANDINGS[slot_b],Furniture.LABELS[slot_b],"",
				NAP_ITEM_BANBAN,Furniture.NAP_HOLD):
			continue
		sim.people[3].tasks.back()["nap_slot"]=int(slot_b)
		if not sim.queue(2,1,Furniture.LANDINGS[pick_guard],Furniture.LABELS[pick_guard],"",
				NAP_ITEM_BIBI,Furniture.NAP_HOLD):
			sim.clear(3)
			continue
		sim.people[2].tasks.back()["nap_slot"]=pick_guard
		_save_result=game.autosave.written
		nap_phase="approach"
		nap_slots=[int(slot_b),pick_guard]
		nap_hero=sim.selected
		nap_wait=0.0
		nap_round+=1
		return true
	return false

func _nap_event(sim)->Dictionary:
	var banban_slot:int=nap_slots[0]
	var bibi_slot:int=nap_slots[1]
	return {"kind":"nap_form","daily":true,"guard_kind":"nap_guard","role_kinds":{3:"nap_form",2:"nap_guard"},
		"slots":{3:banban_slot,2:bibi_slot},
		"lead":3,"friend":2,"ids":[2,3],"item":"","owner":-1,
		"length":LENGTH[&"nap_form"],"variant":maxi(0,nap_round-1)%4,
		"targets":{3:Furniture.SEATS[banban_slot],2:Furniture.SEATS[bibi_slot]},
		"yaws":{3:Furniture.YAW[banban_slot],2:Furniture.YAW[bibi_slot]},
		"nap_slots":[banban_slot,bibi_slot]}

func _route_task_valid(sim,who:int,info:Dictionary)->bool:
	var person:Dictionary=sim.people[who]
	if person.tasks.size()!=1 or not _ours(person.tasks[0]):
		return false
	var task:Dictionary=person.tasks[0]
	if String(task.get("item",""))!=String(info.get("item","")):
		return false
	var target:Vector2=info.get("target",Vector2.INF)
	if not target.is_finite() or not (task.get("goal") is Vector2) \
			or (task.goal as Vector2).distance_to(target)>.03 \
			or String(task.get("label",""))!=String(info.get("label","")):
		return false
	if info.has("slot") and int(task.get("nap_slot",-1))!=int(info.slot):
		return false
	return true

func _route_person_ready(person:Dictionary,info:Dictionary)->bool:
	var target:Vector2=info.get("target",Vector2.INF)
	var label:String=String(info.get("label",""))
	return not person.moving and not person.waiting and person.busy==label \
			and person.remaining>0. and person.p.distance_to(target)<=.12

## 只在全员空闲且房间安静时接一件分阶段小事。先排真实走位任务，到了才交给表现层。
func begin_staged(game,event:Dictionary)->bool:
	var kind:String=String(event.get("kind",""))
	if kind not in STAGED_KINDS or kind not in KINDS:
		return false
	if route_phase!="" or nap_phase!="":
		return false
	var sim=game.sim
	var outdoor:=kind=="bobo_outdoor"
	if outdoor:
		if not _outdoor_allowed(sim) or not _outdoor_bobo_ready(sim):
			return false
	elif not _allowed(sim) or sim.actor().zone!=1 or sim.actor().stair>=0.:
		return false
	_save_result=game.autosave.written
	var hero:int=sim.selected
	var ids:Array=event.get("ids",[])
	if ids.is_empty():
		return false
	if hero==int(event.get("lead",-1)) or hero in ids:
		return false
	if not outdoor:
		for raw in ids:
			var i:int=int(raw)
			if i not in range(sim.people.size()) or i not in sim.team(hero):
				return false
			var person:Dictionary=sim.people[i]
			if i==sim.tracks_occupant or person.zone!=1 or person.stair>=0. or not Choices.free_to_play(person):
				return false
	match kind:
		"bobo_kitchen":
			if ids!=[1] or 1 not in _eligible_ids(game):
				return false
			var target:Vector2=KITCHEN_COUNTER
			if not _reachable_point(sim,1,target) or not _spot_free(sim,1,target,.82):
				return false
			var origin:Vector2=sim.people[1].p
			var label:="厨房 · 翻看食谱"
			if not sim.queue(1,1,target,label,"",KITCHEN_ITEM,ROUTE_HOLD):
				return false
			var task:Dictionary=sim.people[1].tasks.back()
			task["daily_kind"]=kind
			route_tasks={1:{"item":KITCHEN_ITEM,"target":target,"label":label}}
			route_event=event.duplicate(true)
			route_event["hero"]=hero
			route_event["origin"]=origin
			route_event["origins"]={1:origin}
			route_event["target"]=target
			route_kind=kind
			route_hero=hero
			route_phase="approach"
			route_wait=0.0
			_remember(route_event)
			return true
		"banban_pad":
			if ids!=[3] or 3 not in _eligible_ids(game):
				return false
			var slot:int=int(event.get("slot",-1))
			if not _pad_slot_open(sim,slot):
				return false
			var pad_target:Vector2=Furniture.LANDINGS[slot]
			var pad_label:String=Furniture.LABELS[slot]
			if not sim.queue(3,1,pad_target,pad_label,"",NAP_ITEM_BANBAN,Furniture.NAP_HOLD):
				return false
			var pad_task:Dictionary=sim.people[3].tasks.back()
			pad_task["nap_slot"]=slot
			pad_task["daily_kind"]=kind
			pad_task["daily_role"]="pad"
			var pad_origin:Vector2=sim.people[3].p
			route_tasks={3:{"item":NAP_ITEM_BANBAN,"target":pad_target,"label":pad_label,"slot":slot}}
			route_event=event.duplicate(true)
			route_event["hero"]=hero
			route_event["origin"]=pad_origin
			route_event["origins"]={3:pad_origin}
			route_event["target"]=pad_target
			route_event["targets"]={3:Furniture.SEATS[slot]}
			route_event["yaws"]={3:Furniture.YAW[slot]}
			route_kind=kind
			route_hero=hero
			route_phase="approach"
			route_wait=0.0
			_remember(route_event)
			return true
		"hide_seek":
			if ids.size()!=2 or 0 not in ids or 4 not in ids:
				return false
			var expected_hider:int=0 if hide_turn%2==0 else 4
			var hider:int=int(event.get("hider",-1))
			var seeker:int=int(event.get("seeker",-1))
			if hider!=expected_hider or seeker!=4-hider:
				return false
			var hide_spot:Vector2=event.get("hide_spot",Vector2.INF)
			var watch_spot:Vector2=event.get("watch_spot",Vector2.INF)
			if not hide_spot.is_finite() or not watch_spot.is_finite() \
					or hide_spot.distance_to(HIDE_SPOT)>.02 or watch_spot not in HIDE_WATCH_SPOTS \
					or watch_spot.distance_to(hide_spot)<1.05 or not sim.nav.clear(1,watch_spot,hide_spot) \
					or not _reachable_point(sim,hider,hide_spot) or not _spot_free(sim,hider,hide_spot,.76) \
					or not _reachable_point(sim,seeker,watch_spot) or not _spot_free(sim,seeker,watch_spot,.72):
				return false
			var hide_origin:Vector2=sim.people[hider].p
			var seek_origin:Vector2=sim.people[seeker].p
			var hide_label:="捉迷藏 · 躲到家具侧"
			var seek_label:="捉迷藏 · 去找伙伴"
			if not sim.queue(hider,1,hide_spot,hide_label,"",HIDE_HIDER_ITEM,ROUTE_HOLD):
				return false
			var hider_task:Dictionary=sim.people[hider].tasks.back()
			hider_task["daily_kind"]=kind
			hider_task["daily_role"]="hider"
			if not sim.queue(seeker,1,watch_spot,seek_label,"",HIDE_SEEK_ITEM,ROUTE_HOLD):
				sim.clear(hider)
				return false
			var seeker_task:Dictionary=sim.people[seeker].tasks.back()
			seeker_task["daily_kind"]=kind
			seeker_task["daily_role"]="seeker"
			route_tasks={
				hider:{"item":HIDE_HIDER_ITEM,"target":hide_spot,"label":hide_label},
				seeker:{"item":HIDE_SEEK_ITEM,"target":watch_spot,"label":seek_label},
			}
			route_event=event.duplicate(true)
			route_event["hero"]=hero
			route_event["origins"]={hider:hide_origin,seeker:seek_origin}
			route_kind=kind
			route_hero=hero
			route_phase="approach"
			route_wait=0.0
			_remember(route_event)
			return true
		"bobo_outdoor":
			if ids!=[1] or int(event.get("lead",-1))!=1 or int(event.get("friend",-2))!=-1:
				return false
			var out_target:Vector2=event.get("target",Vector2.INF)
			if not out_target.is_finite() or out_target.distance_to(BOBO_WINDOW)>.02:
				return false
			if not _outdoor_allowed(sim) or not _outdoor_bobo_ready(sim):
				return false
			if not _reachable_point(sim,1,out_target,0) or not _spot_free(sim,1,out_target,.82,0):
				return false
			var out_origin:Vector2=sim.people[1].p
			var out_label:="麦穗巷 · 看橱窗"
			if not sim.queue(1,0,out_target,out_label,"",OUTDOOR_ITEM,ROUTE_HOLD):
				return false
			var out_task:Dictionary=sim.people[1].tasks.back()
			out_task["daily_kind"]=kind
			out_task["daily_role"]="outdoor"
			route_tasks={1:{"item":OUTDOOR_ITEM,"target":out_target,"label":out_label}}
			route_event=event.duplicate(true)
			route_event["hero"]=hero
			route_event["origin"]=out_origin
			route_event["origins"]={1:out_origin}
			route_event["target"]=out_target
			route_event["focus"]=sim.Plan.Shops.street(BOBO_WINDOW_SHOP)
			route_kind=kind
			route_hero=hero
			route_phase="approach"
			route_wait=0.0
			_remember(route_event)
			return true
	return false

func _route_live_event()->Dictionary:
	var event:Dictionary=route_event.duplicate(true)
	event["hero"]=route_hero
	event["stage"]="live"
	return event

func _return_candidates(sim,who:int,preferred:Vector2,zone:int=1)->Array:
	var result:Array=[preferred]
	if sim.selected>=0 and sim.selected<sim.people.size():
		var rank:int=sim.team(sim.selected).find(who)
		if rank>=0:
			var spot:Vector2=sim.position_for(zone,sim.actor().p,rank)
			if spot not in result:
				result.append(spot)
		for step in 8:
			var spot:Vector2=sim.actor().p+Vector2.RIGHT.rotated(float(step)*TAU/8.)*1.2
			if spot not in result and (zone==1 or sim.nav.allows(zone,spot)):
				result.append(spot)
	return result

func _origin_for(who:int)->Vector2:
	var origins:Variant=route_event.get("origins",{})
	if origins is Dictionary:
		if origins.has(who) and origins[who] is Vector2:
			return origins[who]
		if origins.has(str(who)) and origins[str(who)] is Vector2:
			return origins[str(who)]
	if who==1 and route_event.get("origin") is Vector2:
		return route_event.origin
	return Vector2.INF

func _safe_return_point(sim,who:int,reserved:Array=[],zone:int=1)->Vector2:
	var preferred:Vector2=_origin_for(who)
	for raw in _return_candidates(sim,who,preferred,zone):
		var point:Vector2=raw
		if not _reachable_point(sim,who,point,zone) or not _spot_free(sim,who,point,.66,zone):
			continue
		var blocked_by_reserved:=false
		for used in reserved:
			if point.distance_to(used)<.72:
				blocked_by_reserved=true
				break
		if blocked_by_reserved:
			continue
		var avoid:Variant=route_event.get("target",Vector2.INF)
		if avoid is Vector2 and (avoid as Vector2).is_finite() and point.distance_to(avoid)<.45:
			continue
		if route_kind=="hide_seek" and point.distance_to(HIDE_SPOT)<.65:
			continue
		return point
	return Vector2.INF

func _finish_route(sim)->void:
	_clear_tasks(sim)
	_reset_route()

## 自然演完时决定是否转入回程。返回 true 表示仍有一段自主走位，调用方只收画面、不整段撤销。
func complete_event(game,event:Dictionary)->bool:
	var sim=game.sim
	var kind:String=String(event.get("kind",""))
	if kind in NAP_KINDS:
		finish(sim)
		return false
	if kind not in STAGED_KINDS:
		return false
	if kind=="banban_pad" and route_phase=="live" and route_kind==kind:
		_finish_route(sim)
		return false
	if kind=="hide_seek" and route_phase=="live" and route_kind==kind:
		_clear_tasks(sim)
		var ids:Array=event.get("ids",[])
		var targets:={}
		var new_tasks:={}
		var reserved:Array=[]
		var queued_all:=ids.size()==2
		for raw in ids:
			var who:int=int(raw)
			var point:Vector2=_safe_return_point(sim,who,reserved)
			var label:="回到伙伴旁"
			if not point.is_finite() or not sim.queue(who,1,point,label,"",ROUTE_RETURN_ITEM,ROUTE_HOLD):
				queued_all=false
				break
			var task:Dictionary=sim.people[who].tasks.back()
			task["daily_kind"]=kind
			task["daily_role"]="return"
			targets[who]=point
			reserved.append(point)
			new_tasks[who]={"item":ROUTE_RETURN_ITEM,"target":point,"label":label}
		if queued_all:
			route_tasks=new_tasks
			route_event["stage"]="return"
			route_event["return_targets"]=targets
			route_phase="return"
			route_wait=0.0
			return true
		_finish_route(sim)
		return false
	if kind=="bobo_kitchen" and route_phase=="live" and route_kind==kind:
		var target:Vector2=_safe_return_point(sim,1)
		if target.is_finite():
			_clear_tasks(sim)
			var label:="回客厅 · 陪伙伴"
			if sim.queue(1,1,target,label,"",KITCHEN_RETURN_ITEM,ROUTE_HOLD):
				var task:Dictionary=sim.people[1].tasks.back()
				task["daily_kind"]=kind
				route_tasks={1:{"item":KITCHEN_RETURN_ITEM,"target":target,"label":label}}
				route_event["stage"]="return"
				route_event["return_target"]=target
				route_event["return_targets"]={1:target}
				route_phase="return"
				route_wait=0.0
				return true
	if kind=="bobo_outdoor" and route_phase=="live" and route_kind==kind:
		var out_return:Vector2=_safe_return_point(sim,1,[],0)
		if out_return.is_finite():
			_clear_tasks(sim)
			var out_back:="回街坊 · 陪伙伴"
			if sim.queue(1,0,out_return,out_back,"",ROUTE_RETURN_ITEM,ROUTE_HOLD):
				var out_task:Dictionary=sim.people[1].tasks.back()
				out_task["daily_kind"]=kind
				out_task["daily_role"]="return"
				route_tasks={1:{"item":ROUTE_RETURN_ITEM,"target":out_return,"label":out_back}}
				route_event["stage"]="return"
				route_event["return_target"]=out_return
				route_event["return_targets"]={1:out_return}
				route_phase="return"
				route_wait=0.0
				return true
	_finish_route(sim)
	return false

func approach(game,dt:=0.0)->Dictionary:
	var sim=game.sim
	if nap_phase=="approach":
		if sim.selected!=nap_hero or not _allowed(sim):
			stand_down(sim)
			return {}
		var ready:=true
		for who in [2,3]:
			var person:Dictionary=sim.people[who]
			if who not in sim.team(nap_hero) or person.zone!=1 or person.stair>=0.:
				stand_down(sim)
				return {}
			var which:=0 if who==3 else 1
			var slot:int=int(nap_slots[which])
			if person.tasks.size()!=1 or not _ours(person.tasks[0]) \
					or int(person.tasks[0].get("nap_slot",-1))!=slot:
				stand_down(sim)
				return {}
			var at_seat:bool=not person.moving and not person.waiting and person.busy==Furniture.LABELS[slot] \
				and person.remaining>0. and person.p.distance_to(Furniture.LANDINGS[slot])<=.12
			if not at_seat:
				ready=false
		if not ready:
			nap_wait+=maxf(0.,dt)
			if nap_wait>NAP_WAIT:
				stand_down(sim)
			return {}
		nap_phase="active"
		nap_wait=0.0
		return _nap_event(sim)
	if route_phase=="":
		return {}
	var outdoor:=route_kind=="bobo_outdoor"
	if sim.selected!=route_hero:
		stand_down(sim)
		return {}
	if outdoor:
		if not _outdoor_allowed(sim,true) or not _outdoor_member_ok(sim,1):
			stand_down(sim)
			return {}
	elif not _allowed(sim) or sim.actor().zone!=1 or sim.actor().stair>=0.:
		stand_down(sim)
		return {}
	if route_phase=="live":
		return {}
	var route_ready:=true
	var route_zone:=0 if outdoor else 1
	for raw in route_tasks.keys():
		var who:int=int(raw)
		var info:Dictionary=route_tasks[raw]
		var person:Dictionary=sim.people[who]
		if outdoor:
			if not _outdoor_member_ok(sim,who):
				stand_down(sim)
				return {}
		elif who not in sim.team(route_hero) or person.zone!=1 or person.stair>=0.:
			stand_down(sim)
			return {}
		if person.zone!=route_zone or person.stair>=0.:
			stand_down(sim)
			return {}
		if not _route_task_valid(sim,who,info):
			stand_down(sim)
			return {}
		if not _route_person_ready(person,info):
			route_ready=false
	if not route_ready:
		route_wait+=maxf(0.,dt)
		if route_wait>(OUTDOOR_ROUTE_WAIT if outdoor else ROUTE_WAIT):
			stand_down(sim)
		return {}
	if route_phase=="approach":
		route_phase="live"
		route_wait=0.0
		return _route_live_event()
	_finish_route(sim)
	return {}

func valid_live(event:Dictionary,sim)->bool:
	var kind:String=String(event.get("kind",""))
	if kind not in LIVE_KINDS or not sim.days.habits.ambient_quiet(sim):
		return false
	if kind=="bibi_read":
		var solo:Array=event.get("ids",[])
		if solo!=[2] or int(event.get("lead",-1))!=2 or int(event.get("friend",-2))!=-1:
			return false
		if not _allowed(sim) or sim.actor().zone!=1 or sim.actor().stair>=0.:
			return false
		var bibi:Dictionary=sim.people[2]
		return 2 in sim.team(sim.selected) and 2!=sim.tracks_occupant and bibi.zone==1 \
				and bibi.stair<0. and Choices.free_to_play(bibi) and not bibi.bath_wait \
				and 2 not in sim.days.river.party and 2!=sim.days.river.fisher and 2!=sim.days.river.host
	var lead:int=int(event.get("lead",-1))
	var friend:int=int(event.get("friend",-1))
	var ids:Array=event.get("ids",[])
	if lead not in ids or friend<0 or friend not in ids or friend==lead:
		return false
	for raw in ids:
		var i:int=int(raw)
		if i not in range(5) or i==sim.tracks_occupant:
			return false
		var person:Dictionary=sim.people[i]
		if i not in sim.team(sim.selected) or person.zone!=sim.actor().zone \
				or not Choices.free_to_play(person) or person.bath_wait:
			return false
		if i in sim.days.river.party or i==sim.days.river.fisher or i==sim.days.river.host:
			return false
	if kind in ["nudge","echo_nobi","nobi_play"]:
		return _contact(sim,lead,friend)
	return _near(sim,lead,friend,float(NEAR_LIMIT.get(kind,2.62)))

func valid_pose(event:Dictionary,sim)->bool:
	if not _allowed(sim):
		return false
	if not event.has("nap_slots") or sim.actor().zone!=1 or sim.actor().stair>=0.:
		return false
	if nap_hero>=0 and sim.selected!=nap_hero:
		return false
	var slots:Array=event.nap_slots
	if slots.size()!=2:
		return false
	var team:Array=sim.team(sim.selected)
	if 2 not in team or 3 not in team:
		return false
	for offset in 2:
		var who:int=3 if offset==0 else 2
		var person:Dictionary=sim.people[who]
		var slot:int=int(slots[offset])
		if slot not in range(Furniture.LANDINGS.size()) or person.zone!=1 or person.stair>=0.:
			return false
		if person.tasks.size()!=1 or not _ours(person.tasks[0]) \
				or int(person.tasks[0].get("nap_slot",-1))!=slot:
			return false
		if person.busy!=Furniture.LABELS[slot] or person.remaining<=0.:
			return false
		if person.p.distance_to(Furniture.LANDINGS[slot])>.18:
			return false
	return true

func valid_event(event:Dictionary,sim)->bool:
	var kind:String=String(event.get("kind",""))
	if kind in NAP_KINDS:
		return valid_pose(event,sim)
	if kind in STAGED_KINDS:
		return _valid_staged(event,sim)
	return valid_live(event,sim)

func _valid_staged(event:Dictionary,sim)->bool:
	var kind:String=String(event.get("kind",""))
	if kind not in STAGED_KINDS or route_phase!="live" or route_kind!=kind:
		return false
	var outdoor:=kind=="bobo_outdoor"
	if outdoor:
		if not _outdoor_allowed(sim,true) or not _outdoor_member_ok(sim,1):
			return false
	elif not _allowed(sim) or sim.actor().zone!=1 or sim.actor().stair>=0.:
		return false
	if int(event.get("hero",-1))!=route_hero or sim.selected!=route_hero:
		return false
	var route_zone:=0 if outdoor else 1
	for raw in route_tasks.keys():
		var who:int=int(raw)
		var info:Dictionary=route_tasks[raw]
		var person:Dictionary=sim.people[who]
		if outdoor:
			if not _outdoor_member_ok(sim,who):
				return false
		elif who not in sim.team(route_hero) or who==sim.tracks_occupant:
			return false
		if person.zone!=route_zone or person.stair>=0. or person.bath_wait or person.remaining<=0.:
			return false
		if who in sim.days.river.party or who==sim.days.river.fisher or who==sim.days.river.host:
			return false
		if not _route_task_valid(sim,who,info) or not _route_person_ready(person,info):
			return false
	return true

func _load_backend()->void:
	if _pose_script!=null or not ResourceLoader.exists(POSE_PATH):
		return
	var loaded:Resource=load(POSE_PATH)
	if loaded is Script:
		_pose_script=loaded

func _normalized(raw:Dictionary,event:Dictionary,who:int,sim)->Dictionary:
	var raw_pose:Variant=raw.get("pose",null)
	if raw.is_empty() or not raw_pose is Dictionary or raw_pose.is_empty():
		return {}
	var result:Dictionary=raw.duplicate()
	if not (result.get("offset") is Vector3):
		result["offset"]=Vector3.ZERO
	if not (result.get("rot") is Vector3):
		result["rot"]=Vector3.ZERO
	if not (result.get("cel") is String):
		result["cel"]="smile"
	for key in ["flick","pulse","tilt","press","reveal","bite","point"]:
		if not result.has(key):
			result[key]=0.
	if not result.has("prop"):
		result["prop"]=""
	for key in ["cream","powder","flash"]:
		if not result.has(key):
			result[key]=false
	if not result.has("kind"):
		result["kind"]=String(event.get("kind",""))
	if event.get("targets") is Dictionary and event.targets.has(who):
		var target:Vector3=event.targets[who]
		var offset:Vector3=result.get("offset",Vector3.ZERO)
		if offset.length_squared()<.000001:
			result["offset"]=target-sim.at(who)
		var rot:Vector3=result.get("rot",Vector3.ZERO)
		if event.get("yaws") is Dictionary and event.yaws.has(who) and absf(rot.y)<.000001:
			rot.y=float(event.yaws[who])
			result["rot"]=rot
	return result

## 到达座位后先用现有走姿站定，再在首尾平滑进入/离开坐垫，避免接管瞬间跳到猫背。
func _settle_nap(result:Dictionary,event:Dictionary,t:float,who:int,sim)->void:
	var duration:float=maxf(float(event.get("length",16.)),.5)
	var targets:Variant=event.get("targets",{})
	var target:Vector3=sim.at(who)
	if targets is Dictionary and targets.has(who):
		target=targets[who]
	var settle:=Pose.band(t,0.,.85,duration-1.25,duration)
	var base:Vector3=target-sim.at(who)
	var raw_offset:Vector3=result.get("offset",Vector3.ZERO)
	var extra:Vector3=raw_offset-base
	result["offset"]=(base+extra)*settle
	var rot:Vector3=result.get("rot",Vector3.ZERO)
	var yaw:float=rot.y
	var yaws:Variant=event.get("yaws",{})
	if yaws is Dictionary and yaws.has(who):
		yaw=float(yaws[who])
	var face:float=float(sim.people[who].face)
	result["rot"]=Vector3(rot.x*settle,lerp_angle(face,yaw,settle),rot.z*settle)

func frame(event:Dictionary,t:float,who:int,sim,camera:Camera3D,soft:bool)->Dictionary:
	if who not in event.get("ids",[]):
		return {}
	var view:Dictionary=event.duplicate()
	if event.has("role_kinds"):
		view["kind"]=String(event.role_kinds.get(who,event.kind))
		if String(view.kind)=="nap_guard":
			view["lead"]=2
			view["friend"]=3
		elif String(view.kind)=="nap_form":
			view["lead"]=3
			view["friend"]=2
	var slots:Variant=event.get("slots",{})
	if slots is Dictionary and slots.has(who):
		view["slot"]=int(slots[who])
	var local_t:=clampf(t,0.,float(view.get("length",6.1)))
	_load_backend()
	if _pose_script!=null:
		var raw:Variant=_pose_script.call("frame",view,local_t,who,sim,camera,soft)
		if raw is Dictionary:
			if raw.is_empty():
				return {}
			var custom:=_normalized(raw,view,who,sim)
			if not custom.is_empty():
				if String(view.kind) in SEAT_KINDS:
					_settle_nap(custom,view,local_t,who,sim)
				return custom
	var result:Dictionary=_fallback(view,local_t,who,sim,camera,soft)
	if not result.is_empty() and String(view.kind) in SEAT_KINDS:
		_settle_nap(result,view,local_t,who,sim)
	return result

func _fallback(event:Dictionary,t:float,who:int,sim,camera:Camera3D,soft:bool)->Dictionary:
	var kind:String=String(event.get("kind",""))
	if kind in NAP_KINDS:
		return _nap_fallback(event,t,who,sim,camera,soft)
	if kind=="bobo_outdoor":
		if who!=1:
			return {}
		var solo:Dictionary={"kind":"look","length":float(event.get("length",10.8)),
			"ids":[who],"lead":who,"friend":-1}
		var look_result:Dictionary=Pose.frame(solo,t,who,sim,camera,Vector2.ZERO,soft)
		if look_result.is_empty():
			return {}
		look_result["kind"]="bobo_outdoor"
		return _normalized(look_result,event,who,sim)
	var base_kind:="shadow" if kind=="echo_yesbi" else "lean"
	var base_event:Dictionary={"kind":base_kind,"length":float(event.get("length",6.1)),
		"ids":event.get("ids",[]),"lead":int(event.get("lead",-1)),"friend":int(event.get("friend",-1))}
	var result:Dictionary=Pose.frame(base_event,t,who,sim,camera,Vector2.ZERO,soft)
	if result.is_empty():
		return {}
	var strength:=.43 if soft else 1.
	var lead:int=int(event.get("lead",-1))
	var friend:int=int(event.get("friend",-1))
	var is_lead:=who==lead
	var variant:int=int(event.get("variant",0))
	var side:=1. if (who+lead)%2==0 else -1.
	if kind=="nudge":
		var local:=t-(0. if is_lead else .34)
		var bump:=Pose.band(local,.55,.82,1.,1.28)+Pose.band(local,1.55,1.82,2.,2.3)
		var reply:=Pose.band(local,2.72,3.05,3.35,3.75)
		var gesture:float=clampf(bump+reply*(1. if not is_lead else .55),0.,1.35)
		var head:Transform3D=result.pose.get("head",Transform3D.IDENTITY)
		head.basis=head.basis*Basis(Vector3.BACK,side*.14*gesture*strength)*Basis(Vector3.RIGHT,.07*gesture*strength)
		result.pose["head"]=head
		for side_name in ["left","right"]:
			var key:String=side_name+"_hand"
			var hand:Transform3D=result.pose.get(key,Transform3D.IDENTITY)
			hand.origin.y+=14.*gesture*strength
			result.pose[key]=hand
		var delta:Vector3=sim.at(friend)-sim.at(lead)
		if delta.length_squared()>.001:
			var back:=1. if is_lead else -1.
			result.offset=Vector3(result.get("offset",Vector3.ZERO))+delta.normalized()*back*.035*bump*strength
		result.cel="laugh" if gesture>.34 else "beam" if t>2.65 else "smile"
		result.flick=side*(.25+.24*gesture)*strength
		result.pulse=.32*gesture*strength
	elif kind=="echo_yesbi":
		var echo:=Pose.band(t,.45,.92,1.35,1.85)*Pose.band(t,2.25,2.72,3.08,3.58)
		var beat:=sin(t*5.2+(0. if is_lead else .9))
		var head:Transform3D=result.pose.get("head",Transform3D.IDENTITY)
		head.basis=head.basis*Basis(Vector3.BACK,side*(.1 if variant==0 else -.1)*echo*strength)
		result.pose["head"]=head
		var wave_key:="right_hand" if (who==2)!=(variant==0) else "left_hand"
		var wave:Transform3D=result.pose.get(wave_key,Transform3D.IDENTITY)
		wave.origin.y+=10.*echo*strength
		result.pose[wave_key]=wave
		result.flick=(.22+.24*absf(beat))*strength
		result.pulse=beat*.4*strength
		result.cel="laugh" if t>3.0 else "wink" if who==2 and 1.4<t and t<2.25 else "beam" if t>.9 else "smile"
	else:
		var local_n:=t-(0. if is_lead else .62)
		var lean:=Pose.band(local_n,.42,.86,1.55,2.05)
		var pat:=Pose.band(local_n,1.8,2.15,2.65,3.18)
		var pat2:=Pose.band(local_n,2.85,3.18,3.55,4.05)
		var head_n:Transform3D=result.pose.get("head",Transform3D.IDENTITY)
		head_n.basis=head_n.basis*Basis(Vector3.BACK,side*(.11*lean+.06*pat-.05*pat2)*strength)
		result.pose["head"]=head_n
		var hand_n:Transform3D=result.pose.get("right_hand",Transform3D.IDENTITY)
		hand_n.origin.y+=(9.*pat+7.*pat2)*strength
		result.pose["right_hand"]=hand_n
		result.offset=Vector3(result.get("offset",Vector3.ZERO))+Vector3.UP*(.012*absf(sin(t*3.6))*lean*(0. if soft else 1.))
		result.cel="love" if pat>.55 and not soft else "shy" if pat>.3 else "beam" if lean>.35 else "smile"
		result.pulse=sin(t*3.1)*.3*strength
		result.flick=sin(t*4.3)*.16*strength
	return _normalized(result,event,who,sim)

func _nap_fallback(event:Dictionary,t:float,who:int,sim,camera:Camera3D,soft:bool)->Dictionary:
	var duration:float=float(event.get("length",16.))
	var targets:Dictionary=event.get("targets",{})
	var yaws:Dictionary=event.get("yaws",{})
	var target:Vector3=targets.get(who,sim.at(who))
	var yaw:float=float(yaws.get(who,sim.people[who].face))
	var strength:=.43 if soft else 1.
	var settle:=Pose.band(t,.2,.85,maxf(.9,duration-1.05),duration-.3)
	var solo:Dictionary={"kind":"look","length":duration,"ids":[who],"lead":who,"friend":-1}
	var result:Dictionary=Pose.frame(solo,clampf(t+.28,.42,1.42),who,sim,camera,Vector2.ZERO,soft)
	if result.is_empty():
		result={"pose":{"head":Transform3D.IDENTITY,"body":Transform3D.IDENTITY},
			"cel":"smile","offset":Vector3.ZERO,"rot":Vector3.ZERO,"flick":0.,"pulse":0.,
			"tilt":0.,"kind":"look","prop":"","reveal":0.,"bite":0.,"point":0.,"press":0.,
			"cream":false,"powder":false,"flash":false}
	var breathe:=sin(t*1.72+(.35 if who==3 else 1.1))
	var toward:Vector3=Vector3(targets.get(3,sim.at(3)))-Vector3(targets.get(2,sim.at(2)))
	var side:=signf(toward.dot(Vector3.RIGHT)) if absf(toward.x)>.03 else -1.
	result.offset=(target-sim.at(who))+Vector3.UP*(.015*breathe*settle*strength)
	if who==3:
		result.rot=Vector3(-1.18+.025*breathe*strength,yaw,side*.045*strength)
		result.pose["head"]=Transform3D(Basis(Vector3.RIGHT,.16*strength)*Basis(Vector3.BACK,side*.1*strength),
			Vector3(0.,8.-3.*breathe*strength,2.))
		result.pose["body"]=Transform3D(Basis.IDENTITY,Vector3(0.,-8.,0.))
		for side_name in ["left","right"]:
			var key:String=side_name+"_hand"
			result.pose[key]=Transform3D(Basis(Vector3.RIGHT,.22*strength),Vector3(0.,-6.,30.*strength))
			result.pose[side_name+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.38*strength),Vector3(0.,4.,12.*strength))
		result.cel="sleep" if t<duration-1.05 else "smile"
		result.pulse=breathe*.35*strength
		result.flick=breathe*.16*strength
	else:
		result.rot=Vector3(0.,yaw,side*.035*strength)
		result.pose["head"]=Transform3D(Basis(Vector3.UP,side*.18*strength)*Basis(Vector3.RIGHT,.08*strength),Vector3.ZERO)
		var lean:Transform3D=result.pose.get("body",Transform3D.IDENTITY)
		lean.basis=Basis(Vector3.BACK,-side*.075*strength)
		result.pose["body"]=lean
		result.cel="sleep" if 2.8<t and t<4.2 else "smile"
		result.pulse=sin(t*1.3)*.18*strength
		result.flick=0.
	return _normalized(result,event,who,sim)
