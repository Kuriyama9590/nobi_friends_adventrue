extends Node3D
## 非存档演出。生活时钟、物品账本、队伍、镜头和移动任务均由原来的系统持有。
const Choices=preload("res://snow_street/companion_choices.gd")
const Pose=preload("res://snow_street/companion_pose.gd")
const Autonomous=preload("res://snow_street/autonomous_daily.gd")
const PHOTO_WAIT:=[3.1,4.8]
const PHOTO_COOLDOWN:=9.
var bubble:=preload("res://snow_street/companion_whisper.gd").new()
var props:=preload("res://snow_street/companion_props.gd").new()
var autonomous:=Autonomous.new()
var rng:=RandomNumberGenerator.new()
var current:={}
var elapsed:=0.
var quiet:=0.
var delay:=10.
var recent:=[]
var previous:=-1
var zone:=-1
var hero:=-1
var running:=0.
var run_left:=0.
var last_press:=-1
var taps:=0
var repeat_for:=0.
var petting:=false
var rub:=Vector2.ZERO
var fresh:={}
var pending:={}
var pending_wait:=0.
var photo_cool:=0.
var _game:Node3D

func setup(game)->void:
	_game=game
	autonomous.sanitize(game.sim)
	add_child(props)
	bubble.setup(game)
	game.sim.bag.purchased.connect(notice_item)
	if game.autosave!=null and game.autosave.has_signal("writing") \
			and not game.autosave.writing.is_connected(_prepare_autosave):
		game.autosave.writing.connect(_prepare_autosave)
	delay=rng.randf_range(9.,12.)

## 自动档在取快照前触发 writing；先摘掉自主层内部走位任务，真实委托不受影响。
func _prepare_autosave()->void:
	if _game!=null and is_instance_valid(_game) and _game.sim!=null:
		autonomous.prepare_save(_game.sim)

func notice_item(who:int,item:String)->void:
	if item in Choices.ITEMS:
		fresh[item]={"who":who,"left":93.}

func _halt_show()->void:
	quiet=0.
	petting=false
	rub=Vector2.ZERO
	pending={}
	pending_wait=0.
	if not current.is_empty() and String(current.get("kind",""))=="portrait":
		photo_cool=maxf(photo_cool,PHOTO_COOLDOWN)
	current={}
	elapsed=0.
	props.clear()
	bubble.hide()
	bubble.speaker=-1

func halt()->void:
	_halt_show()
	if _game!=null and is_instance_valid(_game) and _game.sim!=null:
		autonomous.stand_down(_game.sim)

func reset()->void:
	halt()
	if _game!=null and is_instance_valid(_game) and _game.sim!=null:
		autonomous.reset(_game.sim)
	fresh.clear()
	running=0.
	run_left=0.
	repeat_for=0.
	previous=-1
	recent.clear()
	photo_cool=0.
	delay=rng.randf_range(9.,12.)

## 拍照成功后的挂起回应：只记当时，不打断当前演出，不叠加。冷却或静置到点后由 step 起演。
func notice_photo(game)->void:
	pending={}
	pending_wait=0.
	if not current.is_empty() or autonomous.active() or blocked(game) or game.pointing or game.contact.multiple:return
	var sim=game.sim
	if not Choices.free_to_play(sim.actor()):return
	var shot:=Choices.photo_reply(game)
	if shot.is_empty():return
	shot["hero"]=sim.selected
	shot["zone"]=sim.actor().zone
	pending=shot
	pending_wait=rng.randf_range(PHOTO_WAIT[0],PHOTO_WAIT[1])

func blocked(game,outdoor_walk:=false)->bool:
	var sim=game.sim
	if sim.days.river.fisher>=0 or sim.days.river.host>=0:return true
	if game.arcade.active or game.snapping or game.stop_motion or game.navigating or game.north.active!="" or game.ui.page!="" or game.ui.expanded or game.ui.speaker.visible or game.art.table_zone>=0 or sim.pace<=0. or sim.story>0. or sim.meeting or sim.days.night.playing() or (sim.days.using!="" and sim.days.until>sim.time):return true
	return not outdoor_walk and (sim.manual or sim.actor().moving)

## 只放行已经起演的独行 Bobo 在街面收尾时主控自己的同街步行，其他时刻仍按 blocked 收回。
func _outdoor_walk_ok(game)->bool:
	if not autonomous.active() or autonomous.route_kind!="bobo_outdoor":return false
	if String(autonomous.route_phase) not in ["approach","live","return"]:return false
	var sim=game.sim
	if sim==null or sim.people.size()<5 or sim.selected!=autonomous.route_hero:return false
	if sim.actor().zone!=0 or sim.actor().stair>=0. or sim.people[1].zone!=0:return false
	return sim.people[1].auto and sim.team(1).size()==1

func ready_for(game,who:int)->bool:
	return who>=0 and who<5 and not blocked(game) and game.sim.people[who].zone==game.sim.actor().zone and Choices.free_to_play(game.sim.people[who])

func start(game,event:Dictionary,keep_daily:=false)->void:
	_halt_show()
	if not keep_daily and _game!=null and is_instance_valid(_game) and _game.sim!=null:
		autonomous.stand_down(_game.sim)
	if event.is_empty():return
	current=event
	hero=game.sim.selected
	zone=game.sim.actor().zone

func greet(game,who:int,part:String,side:int)->bool:
	if not ready_for(game,who):return false
	taps=(taps+1)%3 if last_press==who and repeat_for>0. else 0
	last_press=who
	repeat_for=3.14
	start(game,{"kind":"greet","lead":who,"friend":-1,"ids":[who],"item":"","part":part,"side":side,"index":taps,"length":1.95})
	return true

func pet(game,who:int,part:String,side:int)->bool:
	if not ready_for(game,who):return false
	start(game,{"kind":"pet","lead":who,"friend":-1,"ids":[who],"item":"","part":part,"side":side,"length":INF})
	petting=true
	return true

func stroke(delta:Vector2)->void:
	if petting:rub=(rub+delta*.067).limit_length(1.)

func release()->void:
	if not petting:return
	petting=false
	current.length=elapsed+.41

func valid(game)->bool:
	var outdoor_walk:=_outdoor_walk_ok(game)
	if game.sim.selected!=hero or game.sim.actor().zone!=zone or blocked(game,outdoor_walk):return false
	var sim=game.sim
	if current.get("daily",false):
		return autonomous.valid_event(current,sim)
	if current.item!="" and sim.bag.quantity(current.owner,current.item)<=0:return false
	var on_touch:bool=current.kind in ["greet","pet"]
	if not on_touch and (game.pointing or game.contact.multiple):return false
	for i in current.ids:
		if sim.people[i].zone!=zone or not Choices.free_to_play(sim.people[i]):return false
		if not on_touch and (i not in sim.team(hero) or sim.people[i].p.distance_to(sim.people[hero].p)>2.94):return false
	return true

func step(game,dt:float)->void:
	# 结账后，给刚拿到手的物件一次优先机会。翻菜单、暂停与读档不会偷偷消耗物品。
	var outdoor_walk:=_outdoor_walk_ok(game)
	var frozen:bool=blocked(game,outdoor_walk) or game.sim.pace<=0.
	autonomous.tick(0. if frozen else dt)
	if not fresh.is_empty() and not blocked(game):
		for item in fresh.keys():
			var info:Dictionary=fresh[item]
			info.left-=dt
			if info.left<=0. or game.sim.bag.quantity(info.who,item)==0:fresh.erase(item)
	if photo_cool>0. and not blocked(game):photo_cool=maxf(0.,photo_cool-dt)
	repeat_for=maxf(0.,repeat_for-dt)
	rub*=exp(-dt*6.)
	if game.sim.actor().moving:
		running+=dt
		if running>=2.3:run_left=17.
	else:
		running=0.
		run_left=maxf(0.,run_left-dt)
	if not current.is_empty():
		elapsed+=dt
		if not valid(game):
			halt()
			return
		if elapsed>=float(current.get("length",INF)):
			if current.get("daily",false):
				autonomous.complete_event(game,current)
				_halt_show()
				return
			halt()
		return
	# Banban/Bibi 走向座位时保持这一段独占，别人不能插入另一段待机演出。
	if autonomous.active():
		if blocked(game,_outdoor_walk_ok(game)) or game.pointing or game.contact.multiple:
			autonomous.stand_down(game.sim)
			quiet=0.
			return
		var arrived:Dictionary=autonomous.approach(game,dt)
		quiet=0.
		if not arrived.is_empty():
			start(game,arrived,true)
		return
	if not pending.is_empty():
		if blocked(game) or game.pointing or game.contact.multiple or not Choices.photo_valid(game,pending):
			pending={}
			pending_wait=0.
		else:
			pending_wait-=dt
			if pending_wait<=0. and photo_cool<=0.:
				var shot:Dictionary=pending
				pending={}
				pending_wait=0.
				quiet=0.
				start(game,shot)
				fresh.erase(shot.item)
				recent.push_front(shot.kind)
				if recent.size()>4:recent.pop_back()
				previous=shot.lead
				delay=rng.randf_range(14.5,27.2)
		return
	if blocked(game) or game.pointing or game.contact.multiple or not Choices.free_to_play(game.sim.actor()):
		quiet=0.
		return
	for key in [KEY_Q,KEY_E,KEY_X,KEY_Z,KEY_W,KEY_A,KEY_S,KEY_D,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
		if game.held.has(key):
			quiet=0.
			return
	quiet+=dt
	var winded:=run_left>0. and quiet>=4.45 and not "breath" in recent
	if quiet<delay and not winded:return
	# 只让尚未抽取的随机动作等到旧照答句结束，保留静候时间和随机序列。
	if game.sim.days.habits.idle.speaking(game.sim):return
	quiet=0.
	if autonomous.try_start_nap(game):
		var seated_now:Dictionary=autonomous.approach(game,0.)
		if not seated_now.is_empty():
			start(game,seated_now,true)
		return
	var pool:=Choices.list(game,run_left)
	pool.append_array(autonomous.list(game,run_left))
	for option in pool:
		if fresh.has(option.item) and fresh[option.item].who==option.owner:
			option.weight*=4.2
	var event:=Choices.choose(pool,recent,previous,rng)
	if event.is_empty():return
	var kind:=String(event.get("kind",""))
	if kind in Autonomous.STAGED_KINDS:
		if autonomous.begin_staged(game,event):
			var arrived_now:Dictionary=autonomous.approach(game,0.)
			if not arrived_now.is_empty():start(game,arrived_now,true)
			recent.push_front(kind)
			if recent.size()>4:recent.pop_back()
			previous=int(event.get("lead",-1))
			delay=rng.randf_range(18.5,27.2)
		return
	start(game,event)
	if kind in Autonomous.LIVE_KINDS:
		autonomous.note(event)
	fresh.erase(event.item)
	recent.push_front(event.kind)
	if recent.size()>4:recent.pop_back()
	previous=event.lead
	if event.kind=="breath":run_left=0.
	delay=rng.randf_range(18.5,27.2) if String(event.get("kind","")) in Autonomous.LIVE_KINDS else rng.randf_range(14.5,27.2)

func before_paint(game)->void:
	props.clear()
	if current.is_empty():return
	if not valid(game):
		halt()
		return

func frame(game,i:int)->Dictionary:
	if current.is_empty() or i not in current.ids:return {}
	if current.get("daily",false):
		return autonomous.frame(current,elapsed,i,game.sim,game.camera,game.ui.motion_off)
	return Pose.frame(current,elapsed,i,game.sim,game.camera,rub,game.ui.motion_off)

func after_actor(art,i:int,m:Node3D,frame_data:Dictionary)->void:
	Pose.accents(m,i,frame_data)
	props.detail(art,i,m,frame_data,frame_data.get("habit_elapsed",elapsed))

func after_paint(game)->void:
	if current.is_empty():return
	if current.get("daily",false):
		# 自主动作会平移角色上身或落到坐垫；影子跟随实际模型的水平落点，仍贴在地面。
		var art=game.art
		if art!=null and is_instance_valid(art):
			for raw in current.get("ids",[]):
				var i:int=int(raw)
				if i<0 or i>=art.models.size() or i>=art.shadows.size():continue
				var model:Node3D=art.models[i]
				var shadow:Node3D=art.shadows[i]
				if not model.visible or not shadow.visible:continue
				shadow.position=Vector3(model.position.x,game.sim.at(i).y+.016,model.position.z)
		bubble.hide()
		bubble.speaker=-1
		return
	bubble.update_bubble(game,bubble.at(current,elapsed),elapsed)
