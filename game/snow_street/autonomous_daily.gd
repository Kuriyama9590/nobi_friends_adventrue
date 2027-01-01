extends RefCounted
## 非存档的自主日常。只读队伍、背包与家具状态，不结算物品或进度。
const Choices=preload("res://snow_street/companion_choices.gd")
const Pose=preload("res://snow_street/companion_pose.gd")
const Furniture=preload("res://snow_street/family_furniture.gd")

const POSE_PATH:="res://snow_street/autonomous_daily_pose.gd"
const KINDS:=[&"nudge",&"echo_yesbi",&"echo_nobi",&"nap_form"]
const LIVE_KINDS:=[&"nudge",&"echo_yesbi",&"echo_nobi"]
const NAP_KINDS:=[&"nap_form",&"nap_guard"]
const LENGTH:={&"nudge":5.8,&"echo_yesbi":6.1,&"echo_nobi":6.4,&"nap_form":16.0,&"nap_guard":16.0}
## 贴身动作只按实际肩宽留出接触带；隔空模仿可稍远，但不做拥抱、贴脸。
const CONTACT_MIN:=0.82
const CONTACT_MAX:=1.28
const NEAR_LIMIT:={&"nudge":CONTACT_MAX,&"echo_yesbi":2.62,&"echo_nobi":CONTACT_MAX}
const NAP_ITEM_BANBAN:="autonomous_daily:nap"
const NAP_ITEM_BIBI:="autonomous_daily:guard"
const NAP_FIRST:=42.0
const NAP_COOLDOWN:=78.0
const NAP_RETRY:=34.0
const NAP_WAIT:=12.0

var sequence:=0
var nudge_turn:=0
var yesbi_turn:=0
var nobi_turn:=0
var recent_keys:Array[String]=[]
var last_partner:Dictionary={}
var nap_phase:=""
var nap_slots:Array[int]=[-1,-1]
var nap_round:=0
var nap_hero:=-1
var nap_cooldown:=NAP_FIRST
var nap_wait:=0.0
var _pose_script:Script=null

func reset(sim=null)->void:
	if sim!=null:_clear_tasks(sim)
	sequence=0
	nudge_turn=0
	yesbi_turn=0
	nobi_turn=0
	recent_keys.clear()
	last_partner.clear()
	nap_phase=""
	nap_slots=[-1,-1]
	nap_round=0
	nap_hero=-1
	nap_cooldown=NAP_FIRST
	nap_wait=0.0

func sanitize(sim)->void:
	_clear_tasks(sim)
	nap_phase=""
	nap_slots=[-1,-1]
	nap_hero=-1
	nap_wait=0.0

func active()->bool:
	return nap_phase!=""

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

func _ours(task:Dictionary)->bool:
	return String(task.get("kind",""))=="" and String(task.get("item","")) in [NAP_ITEM_BANBAN,NAP_ITEM_BIBI]

func _clear_tasks(sim)->void:
	for who in [3,2]:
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
		a.path=PackedVector2Array()
		a.waiting=false
		a.remaining=0.
		a.busy=""
		a.intent=""
		a.stair=-1.
		a.moving=false
		a.trail=false
		a.bath_wait=false
		a.next_idle=sim.time+14.

func stand_down(sim)->void:
	_clear_tasks(sim)
	if nap_phase!="":
		nap_cooldown=NAP_RETRY
	nap_phase=""
	nap_slots=[-1,-1]
	nap_hero=-1
	nap_wait=0.0

func finish(sim)->void:
	_clear_tasks(sim)
	nap_phase=""
	nap_slots=[-1,-1]
	nap_hero=-1
	nap_wait=0.0
	nap_cooldown=NAP_COOLDOWN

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
	sequence+=1

func list(game,_run_left:float)->Array:
	var sim=game.sim
	var ids:=_eligible_ids(game)
	var result:Array=[]
	if ids.size()<2 or not sim.days.habits.ambient_quiet(sim):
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

func _rotated(values:Array,turn:int)->Array:
	var result:Array=[]
	for i in values.size():
		result.append(values[(i+turn)%values.size()])
	return result

static func _gap_less(a:Dictionary,b:Dictionary)->bool:
	return float(a.get("gap",INF))<float(b.get("gap",INF))

func can_start_nap(game)->bool:
	var sim=game.sim
	if nap_phase!="" or nap_cooldown>0. or sim.selected in [2,3]:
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

func approach(game,dt:=0.0)->Dictionary:
	if nap_phase!="approach":
		return {}
	var sim=game.sim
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

func valid_live(event:Dictionary,sim)->bool:
	var kind:String=String(event.get("kind",""))
	if kind not in LIVE_KINDS or not sim.days.habits.ambient_quiet(sim):
		return false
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
	if kind in ["nudge","echo_nobi"]:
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
				if String(view.kind) in NAP_KINDS:
					_settle_nap(custom,view,local_t,who,sim)
				return custom
	var result:Dictionary=_fallback(view,local_t,who,sim,camera,soft)
	if not result.is_empty() and String(view.kind) in NAP_KINDS:
		_settle_nap(result,view,local_t,who,sim)
	return result

func _fallback(event:Dictionary,t:float,who:int,sim,camera:Camera3D,soft:bool)->Dictionary:
	var kind:String=String(event.get("kind",""))
	if kind in NAP_KINDS:
		return _nap_fallback(event,t,who,sim,camera,soft)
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
