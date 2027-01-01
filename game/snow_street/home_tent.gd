extends RefCounted
## 固定客厅帐篷。逻辑脚点始终在帘外，钻入和退回由模型沿帘口完成。
const Choices = preload("res://snow_street/companion_choices.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const CENTER := Vector2(5.4,3.14)
const DOOR := Vector2(5.2,4.91)
const SIDE := Vector2(3.40,4.84)
# 两侧及后方给身体留边，南面保留客厅集合点和通向餐桌的过道。
const OLD_BLOCK := [3.93,2.12,6.47,4.40]
const BLOCK := [3.14,1.72,7.66,4.68]
const TAB := "帐篷"
const SCENE := "res://snow_street/library/home_tent.glb"
const ENTER := .88
const PASS := .94
var built_on := 0
var lead := -1
var inside := -1
var outside := -1
var sleeping := false
var page := 0
var cushion := false
var phase := ""
var elapsed := 0.
var revision := 0
var preview := false
var partner := -1
var _paths := {}

func active() -> bool:
	return phase != ""

func built() -> bool:
	return built_on > 0

func block() -> Array:
	return (OLD_BLOCK if legacy else BLOCK) if built() else []

func today(sim) -> int:
	return Diary.day(sim)

func beside(sim) -> bool:
	# 拆掉后仍在刚才的帘外落脚点，可原地重新预览，不把附近沙发变成入口。
	return sim.actor().zone==1 and sim.actor().p.distance_to(SIDE)<=(.48 if built() else .08)

func near(sim) -> bool:
	var a: Dictionary = sim.actor()
	if a.zone!=1 or a.stair>=0.:return false
	var in_reach:bool=a.p.distance_to(DOOR)<=1.53 or beside(sim)
	return in_reach and sim.nav.clear(1,a.p,DOOR)

func quiet(sim) -> bool:
	var games = sim.days.games
	return not games.active() and not games.concert.running and games._quiet(sim) \
		and not sim.days.furniture.reading.active() and not sim.manual and sim.pace>0.

func available(sim, who: int) -> bool:
	if who not in range(5): return false
	var a: Dictionary = sim.people[who]
	return a.zone==1 and a.p.distance_to(DOOR)<=3.25 and Choices.free_to_play(a) and not sim.nav.solve(1,a.p,SIDE).is_empty()

func can_open(sim) -> bool:
	return active() or (near(sim) and quiet(sim) and available(sim,sim.selected))

func free_site(people: Array) -> bool:
	for a in people:
		if a.zone==1 and covers(a.p): return false
		for task in a.tasks:
			if task.z==1 and covers(task.goal): return false
	return true

static func covers(p: Vector2) -> bool:
	return p.x>=BLOCK[0] and p.x<=BLOCK[2] and p.y>=BLOCK[1] and p.y<=BLOCK[3]

func _layout(sim) -> void:
	sim.nav.set_tent(block())
	sim.history.clear()
	for a in sim.people:
		if a.zone==1: a.path=PackedVector2Array()
	revision+=1

func pitch(sim) -> bool:
	if built() or not preview or not can_open(sim) or not free_site(sim.people): return false
	legacy=false
	built_on=today(sim)
	preview=false
	_layout(sim)
	return true

func take_down(sim) -> bool:
	if not built() or active() or not can_open(sim): return false
	built_on=0
	partner=-1
	cushion=false
	page=0
	_layout(sim)
	return true

func start(sim, mate: int, stay_out: bool, nap: bool) -> bool:
	if not built() or legacy or active() or not can_open(sim) or not available(sim,mate) or mate==sim.selected: return false
	lead=sim.selected
	inside=mate if stay_out else lead
	outside=lead if stay_out else mate
	partner=mate
	sleeping=nap
	phase="walk"
	elapsed=0.
	_paths.clear()
	revision+=1
	return true

# 围读不改队伍和物品。帘前各自保留一个合法脚点，席位从里向外依次入座。
const LANDINGS := [Vector2(5.40,4.91),Vector2(4.32,4.91),Vector2(6.48,4.91),Vector2(4.79,5.84),Vector2(5.84,5.84)]
var guests:Array=[]
var seated:=0
var leaving:=-1
var disband:=false
var legacy:=false

func can_invite(sim,id:int)->bool:
	if id not in range(5) or id in guests or not available(sim,id):return false
	var p:Vector2=sim.people[id].p
	var path:PackedVector2Array=sim.nav.solve(1,p,LANDINGS[id])
	return not path.is_empty() and p.distance_to(LANDINGS[id])<4.

func gather(sim,solo:bool)->bool:
	if not built() or legacy or not can_open(sim) or (active() and (guests.is_empty() or phase!="rest")):return false
	var who:int=sim.selected
	if guests.is_empty() and not can_invite(sim,who):return false
	var next:Array=[]
	for i in [1,2,0,3,4]:
		if (not solo or i==who) and can_invite(sim,i):next.append(i)
	if next.is_empty() or (not solo and guests.is_empty() and next.size()<2):return false
	lead=who
	inside=who
	outside=-1
	guests.append_array(next)
	phase="gather"
	elapsed=0.
	sleeping=false
	_paths.clear()
	revision+=1
	return true

func send_out(id:int)->bool:
	if phase!="rest" or id==lead or id not in guests:return false
	leaving=id
	phase="out"
	elapsed=0.
	revision+=1
	return true

func seat_blend(id:int)->float:
	if phase=="out" and leaving==id:return 1.-smoothstep(0.,ENTER,elapsed)
	var index:=guests.find(id)
	if index<0:return 0.
	if index<seated:return 1.
	if index==seated and phase=="in":return smoothstep(0.,ENTER,elapsed)
	return 0.

func _file(sim,dt:float)->void:
	match phase:
		"gather":
			var who:int=guests[seated]
			if not _approach(sim,who,LANDINGS[who],dt):return
			phase="in"
		"in":
			if elapsed<ENTER:return
			seated+=1
			phase="rest" if seated==guests.size() else "gather"
		"out":
			if elapsed<ENTER:return
			guests.erase(leaving)
			leaving=-1
			seated=guests.size()
			if seated==0:
				stop()
				return
			if disband:leaving=guests.back()
			else:phase="rest"
	elapsed=0.
	revision+=1

func holds(who: int) -> bool:
	if not guests.is_empty():return who in guests
	return active() and who in [inside,outside]

func stop() -> void:
	if preview:revision+=1
	preview=false
	if not active(): return
	guests.clear()
	seated=0
	leaving=-1
	disband=false
	lead=-1
	inside=-1
	outside=-1
	sleeping=false
	phase=""
	elapsed=0.
	_paths.clear()
	revision+=1

func leave() -> void:
	if not active() or phase=="exit": return
	if not guests.is_empty():
		if disband:return
		disband=true
		if phase!="out":
			guests.resize(seated+int(phase=="in"))
			if guests.is_empty():
				stop()
				return
			leaving=guests.back()
			elapsed=ENTER-minf(ENTER,elapsed) if phase=="in" else 0.
			seated=guests.size()
			phase="out"
		revision+=1
		return
	if phase=="walk":
		stop()
		return
	elapsed=ENTER-minf(ENTER,elapsed) if phase=="enter" else 0.
	phase="exit"
	revision+=1

func action(sim, key: String) -> bool:
	if phase!="rest" or lead!=sim.selected or not quiet(sim): return false
	match key:
		"push":
			if outside!=lead or cushion: return false
			phase="push"
		"turn":
			if sleeping: return false
			phase="turn"
		"sleep":
			if sleeping: return false
			sleeping=true
		"read":
			if not sleeping: return false
			sleeping=false
		_: return false
	elapsed=0.
	revision+=1
	return true

func blend() -> float:
	if phase in ["","walk"]: return 0.
	if phase=="enter": return smoothstep(0.,ENTER,elapsed)
	if phase=="exit": return 1.-smoothstep(0.,ENTER,elapsed)
	return 1.

func intact(people: Array, selected: int) -> bool:
	if not active(): return true
	if lead!=selected: return false
	if not guests.is_empty():
		for i in guests.size():
			var id:int=guests[i]
			var person:Dictionary=people[id]
			if person.zone!=1 or person.stair>=0. or person.busy!="" or not person.tasks.is_empty():return false
			if (i<seated or (i==seated and phase=="in")) and person.p.distance_to(LANDINGS[id])>.01:return false
		return true
	for id in [inside,outside]:
		var a: Dictionary=people[id]
		if a.zone!=1 or a.stair>=0. or a.busy!="" or not a.tasks.is_empty(): return false
		if phase!="walk" and a.p.distance_to(DOOR if id==inside else SIDE)>.01: return false
	return true

func _approach(sim, id: int, goal: Vector2, dt: float) -> bool:
	var a: Dictionary=sim.people[id]
	if a.p.distance_to(goal)<.001: return true
	if not _paths.has(id): _paths[id]=sim.nav.solve(1,a.p,goal)
	var path: PackedVector2Array=_paths[id]
	if path.is_empty() or not sim.nav.clear(1,a.p,path[0]):
		stop()
		return false
	sim.move(a,a.p.move_toward(path[0],dt*2.48))
	if a.p.distance_to(path[0])<.001:
		path.remove_at(0)
		_paths[id]=path
	return false

func update(sim, dt: float) -> void:
	if legacy and built() and free_site(sim.people):
		legacy=false
		_layout(sim)
	if not active() or dt<=0.: return
	if not intact(sim.people,sim.selected) or not quiet(sim):
		stop()
		return
	elapsed+=dt
	if phase in ["gather","in","out"]:
		_file(sim,dt)
		return
	match phase:
		"walk":
			var first:=_approach(sim,inside,DOOR,dt)
			if not active(): return
			var second:=_approach(sim,outside,SIDE,dt)
			if not first or not second: return
			phase="enter"
		"enter":
			if elapsed<ENTER: return
			phase="rest"
		"push","turn":
			if elapsed<PASS: return
			if phase=="push": cushion=true
			else: page=(page+1)%3
			phase="rest"
		"exit":
			if elapsed>=ENTER: stop()
			return
		"rest":
			if not sleeping or elapsed<18.: return
			sleeping=false
	elapsed=0.
	revision+=1

func save() -> Dictionary:
	var data:={"day":built_on,"page":page,"cushion":cushion,"lead":lead,"inside":inside,
		"outside":outside,"phase":phase,"elapsed":elapsed,"sleeping":sleeping}
	if not legacy:data.den=[guests.duplicate(),seated,leaving,disband]
	return data

func restore(value: Variant) -> bool:
	if not value is Dictionary or value.size()!=9+int(value.has("den")): return false
	for k in ["day","page","cushion","lead","inside","outside","phase","elapsed","sleeping"]:
		if not value.has(k) or typeof(value[k])!=typeof(get("built_on" if k=="day" else k)): return false
	if not Diary._date_ok(value.day) or value.page not in range(3): return false
	if not is_finite(value.elapsed) or value.elapsed<0.:return false
	legacy=not value.has("den")
	if not legacy:
		var state:Variant=value.den
		if not state is Array or state.size()!=4 or not state[0] is Array or not state[1] is int or not state[2] is int or not state[3] is bool:return false
		for id in state[0]:
			if not id is int or id not in range(5) or id in guests:return false
			guests.append(id)
		seated=state[1]
		leaving=state[2]
		disband=state[3]
	if not guests.is_empty():
		if value.lead not in range(5) or value.inside!=value.lead or value.outside!=-1 or (value.lead not in guests and not disband):return false
		if value.phase not in ["gather","in","rest","turn","out"] or seated<0 or seated>guests.size():return false
		if (value.phase in ["gather","in"])!=(seated<guests.size()):return false
		if value.phase in ["in","out"] and value.elapsed>ENTER:return false
		if value.phase in ["gather","in"] and value.sleeping:return false
		if value.phase=="out":
			if leaving not in guests or (leaving==value.lead and not disband):return false
		elif leaving!=-1 or disband:return false
	elif seated!=0 or leaving!=-1 or disband or value.phase not in ["","walk","enter","rest","push","turn","exit"]:return false
	elif value.phase=="":
		if value.lead!=-1 or value.inside!=-1 or value.outside!=-1 or value.sleeping or value.elapsed!=0.: return false
	elif value.inside not in range(5) or value.outside not in range(5) or value.inside==value.outside \
			or value.lead not in [value.inside,value.outside]: return false
	if value.phase in ["enter","exit"] and value.elapsed>ENTER: return false
	if value.phase in ["turn","push"] and value.elapsed>PASS: return false
	if value.phase=="push" and (value.lead!=value.outside or value.cushion): return false
	if value.phase=="turn" and value.sleeping: return false
	for k in value:
		if k!="den":set("built_on" if k=="day" else k,value[k])
	partner=outside if lead==inside else inside
	return true
