extends SceneTree

## 从实际镇场景读碰撞和美术，无窗口测行走；截图只交给隔离桌面的 verify_render.ps1。
const Town = preload("res://mill_3d/street.gd")
var output_dir := "res://builds/立体小镇/建筑独立验收/"
var town: Town
var render := false
var failed := 0
var checks := 0
var swept := 0
var blocked := 0
var problems := {}
const SIDES := [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,
	Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]
const HEADINGS := ["北","南","西","东","西北","东北","西南","东南"]
# 保存旧图的北门中心线，不能从新的停靠点反推出旧门坐标。
const FORMER_NORTH := {
	"03":Vector2(27.5,64),"04":Vector2(42,65),"05":Vector2(77,65),"07":Vector2(77,90),
	"12":Vector2(136,65),"17":Vector2(139.5,100),"18":Vector2(163,119),
	"H04":Vector2(58.5,29),"H05":Vector2(74,29),"H06":Vector2(88.5,29),
	"H07":Vector2(6,65),"H08":Vector2(26,93),"H09":Vector2(42,93),
	"H10":Vector2(153.5,65),"H11":Vector2(172.5,65),"H12":Vector2(172.5,99)
}
const CROP := Vector2i(256,204)
var sheet: Image
var previous := {}
var stations := {}
var contact := ""
var nearest := INF
var checked_doors := 0
var checked_old := 0
var impacts := 0
var log_rows := PackedStringArray(["位置\t方向\t起点\t领队停点\t互动\t居民"])


func _initialize() -> void:
	town = preload("res://mill_3d/street.tscn").instantiate()
	_run.call_deferred()


func _check(ok: bool,note: String) -> void:
	checks += 1
	if ok: return
	failed += 1
	if failed < 40: print("FAIL ",note)


func _flag(kind: String,detail: String) -> void:
	if problems.has(kind): return
	problems[kind] = detail
	_check(false,kind+" "+detail)


func _shot(label: String) -> void:
	if not render: return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(output_dir+label+".png") == OK,"写图 "+label)


func _leader_screen() -> Vector2:
	return town.view.unproject_position(town.friends.leader)


func _inspect_side(_id: String,col: int,row: int) -> void:
	if not render: return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if sheet == null:
		sheet = Image.create_empty(CROP.x*8,CROP.y*4,false,image.get_format())
		sheet.fill(Color("293138"))
	var at := Vector2i(_leader_screen()*Vector2(image.get_size())/Town.VIEW)
	var pos := (at-CROP/2).clamp(Vector2i.ZERO,image.get_size()-CROP)
	sheet.blit_rect(image,Rect2i(pos,CROP).grow(-1),CROP*Vector2i(col,row)+Vector2i.ONE)


func _frame(note: String) -> void:
	var all: Array = []
	all.append_array(town.party.actors)
	var people := town.land.neighbors()
	for key in people:
		var person: Dictionary = people[key]
		all.append(person.actor)
		if stations.has(key):
			var target: Vector2 = stations[key]
			checks += 1
			if person.actor.position!=target or person.point!=target:
				_flag("居民被推走 "+key,str(note," 固定位置 ",target," 实际 ",person.actor.position))
			if contact == key:
				var gap := ((target-town.party.leader.position)*Town.Plan.FOOT_SCALE).length()
				nearest = minf(nearest,gap)
				for a in town.party.actors:
					if not previous.has(a): continue
					var near := Geometry2D.get_closest_point_to_segment(target,previous[a],a.position)
					checks += 1
					if target.distance_to(near)<27:
						_flag("穿过站定居民 "+key,str(a.hero," ",previous[a],"→",a.position))
	if contact!="" and not people.has(contact): _flag("冲撞时居民消失 "+contact,note)
	for i in all.size():
		var a: Node2D = all[i]
		var p := a.position
		checks += 1
		if not town.plan.allows(p): _flag("站入障碍 "+note,str(i," ",p))
		if previous.has(a):
			checks += 1
			# 一帧内沿墙角折线滑动时，首尾直线会擦过墙角。另查先横后纵与先纵后横两条路径。
			var start: Vector2 = previous[a]
			if not town.plan.clear_line(start,p):
				var across := Vector2(start.x,p.y)
				var along := Vector2(p.x,start.y)
				if not ((town.plan.clear_line(start,across) and town.plan.clear_line(across,p))
					or (town.plan.clear_line(start,along) and town.plan.clear_line(along,p))):
					_flag("穿越障碍 "+note,str(i," ",start,"→",p))
		previous[a] = p
		for j in i:
			var b: Node2D = all[j]
			var v := p-b.position
			checks += 1
			if v.length() < 27: _flag("人物同点 "+note,str(i," ",p," vs ",j," ",b.position))
			if absf(v.x)<44 and absf(v.y)<74 and absf(v.y)>2 and (a.z_index-b.z_index)*v.y < 0:
				_flag("前后错序 "+note,str(i," ",p," vs ",j," ",b.position))


func _set_stations(minute: int) -> void:
	stations.clear()
	var people := town.land.people
	for i in people.homes.size():
		var h: Dictionary = people.homes[i]
		var shift: Array = people.SHIFTS[i]
		# 只记录已到岗且整个测试片段内都不下班的居民。
		if minute >= shift[2]+ceilf(h.distance/h.speed) and minute+10 < shift[3]:
			stations[h.key] = h.path.sample_baked(h.distance)
	for i in people.guests.size():
		var visit: Array = people.VISITORS[i]
		if posmod(minute-visit[3],1440)+10 < posmod(visit[4]-visit[3],1440):
			stations[str(people.guests[i].name)] = Vector2(visit[1],visit[2])*Town.Plan.M


func _available(p: Vector2,at: Vector2,offsets: Array) -> bool:
	if not town.plan.allows(p): return false
	for spot in stations.values():
		if p.distance_to(spot)<65: return false
	for delta in offsets:
		if p.distance_to(at+delta)<50: return false
	for delta in offsets:
		if town.plan.clear_line(at+delta,p): return true
	return false


func _entry_offsets(at: Vector2,dir: Vector2) -> Array:
	# 只在测试起点布队。墙角和摊位之间若排不开五人，沿路排开，别把队尾生成在队长脚下。
	var offsets := [Vector2.ZERO]
	for i in range(1,5):
		var preferred := -dir*55*i
		if _available(at+preferred,at,offsets):
			offsets.append(preferred)
			continue
		var best := Vector2.INF
		var cost := INF
		for d in [59,107,154,213,265,321]:
			for j in 24:
				var move: Vector2 = (-dir).rotated(TAU*j/24.0)*d
				var score := move.distance_squared_to(preferred)
				if score>=cost or not _available(at+move,at,offsets): continue
				best = move
				cost = score
		if not best.is_finite():
			_flag("测试起点无法列队 ",str(at))
			best = Vector2.ZERO
		offsets.append(best)
	return offsets


func _approach(start: Vector2,dir: Vector2,steps: int,minute := 750) -> void:
	var at := start
	for i in 100:
		if town.plan.allows(at): break
		at -= 5*dir
	if not town.plan.allows(at):
		_flag("无起点 ",str(start))
		return
	previous.clear()
	town.clock.set_time(0,minute)
	_set_stations(minute)
	town.party._arrive(at,_entry_offsets(at,dir))
	town._update_field(0)
	town._keys[KEY_SHIFT] = true
	if dir.x!=0: town._keys[KEY_D if dir.x>0 else KEY_A] = true
	if dir.y!=0: town._keys[KEY_S if dir.y>0 else KEY_W] = true
	for i in steps:
		town._process(0.05)
		_frame("移动 "+str(start))
	town._keys.clear()
	for i in 13:
		town._process(0.08)
		_frame("停下 "+str(start))


func _detail(id: String,start: Vector2,dir: Vector2,n: int) -> void:
	_approach(start,dir,n)
	print(id," leader=",town.party.leader.position," nearby=",town.nearby," talk=",town.speaker)
	if id in ["05-面包房门廊","05-送货人","19-野餐松树","23-老柳树"]:
		for j in 50:
			town._process(0.08)
			_frame("让行后 "+id)
		_regroup(id)
	await _shot(id)


func _regroup(note: String,frame_time := 0.0) -> void:
	var origin := town.party.leader.position
	var farthest := 0.0
	# 已进队形仍可能在墙边来回踏步。多等一秒，核对每一位的实际动画和位置。
	var wait_step := frame_time if frame_time>0 else 0.08
	var idle_step := frame_time if frame_time>0 else 0.05
	for i in ceili(1.0/wait_step):
		town._process(wait_step)
		_frame(note+" 静止前")
	var resting := PackedVector2Array()
	for a in town.party.actors:
		resting.append(a.position)
		var d := a.position.distance_to(origin)
		farthest = maxf(farthest,d)
		_check(d <= Town.Party.SPACE[-1]*town.party._factor,note+" 停稳仍未归队 "+a.hero+" "+str(a.position))
	for i in ceili(0.6/idle_step):
		town._process(idle_step)
		_frame(note+" 静止中")
		for j in town.party.actors.size():
			var a := town.party.actors[j]
			checks += 1
			if a._clip!="idle" or a.position.distance_to(resting[j])>0.1:
				_flag("停稳仍移动 "+note+" "+a.hero,str(a._clip," ",resting[j],"→",a.position))
	print(note," 停稳后最远距离 ",snappedf(farthest,0.1))


func _from_spawn() -> void:
	var p := town.party.leader.position
	_check(town.plan.allows(p) and p.y>town.plan.stop("05").y,"出生点在面包房南面并可落脚")
	_set_stations(town.clock.minute)
	town._keys[KEY_SHIFT] = true
	town._keys[KEY_W] = true
	for i in 27:
		town._process(0.05)
		_frame("出生点跑向面包房")
	town._keys.clear()
	for i in 65:
		town._process(0.08)
		_frame("面包房等候")
	_regroup("出生点出发")
	_check(town.nearby=="05","出生点向北直达面包房南门")
	await _shot("05-出生点出发")
	town._keys[KEY_SHIFT] = true
	town._keys[KEY_S] = true
	for i in 49:
		town._process(.05)
		_frame("南行折返")
	town._keys.erase(KEY_S)
	town._keys[KEY_W] = true
	for i in 56:
		town._process(.05)
		_frame("折返面包房")
	town._keys.clear()
	for i in 65:
		town._process(0.08)
		_frame("折返后等候")
	_regroup("折返面包房")
	_check(town.nearby=="05","折返后仍能进入南门")


func _surface() -> void:
	for home in town.land.people.homes:
		var route: Curve2D = home.path
		for i in ceili(route.get_baked_length()/4)+1:
			var p := route.sample_baked(i*4.0)
			checks += 1
			if not town.plan.allows(p): _flag("居民路径 "+home.key,str(p))
	for item in town.land.forest:
		if item.kind in ["fir","rock"]:
			_check(not town.plan.allows(item.position),"树干或石头 "+str(item.position))
	for at in town.land.lanterns:
		for y in [-34,0,92]:
			_check(not town.plan.allows(at+Vector2(0,y)),"路灯 "+str(at))
	for prop in town.land.yard.placed:
		_check(not town.plan.allows(prop.point),"街具底座 "+str(prop.point))
	_check(not town.plan.allows(Vector2(624,749)),"泉眼北石")
	for at in [Vector2(1406,6164),Vector2(1787,6181),Vector2(1483,6054),Vector2(4697,3222)]:
		_check(not town.plan.allows(at),"野餐林木、提篮、钓竿 "+str(at))
	for j in 3:
		for i in 5:
			var p := Vector2(128+i*5.85+j*0.5,120.8+j*5.5+i%2)*48
			if i==1 and j==0: p=town.plan.places.F1.rect.get_center()
			_check(not town.plan.allows(p),"果园树根 "+str(p))


func _commutes() -> void:
	var people := town.land.people
	var world := Rect2(Vector2.ZERO,Town.Plan.EXTENT)
	_check(people.homes.size()==12,"十二户通勤")
	for i in people.homes.size():
		var home: Dictionary = people.homes[i]
		var shift: Array = people.SHIFTS[i]
		var route: Curve2D = home.path
		var transit: float = home.distance/home.speed
		var start: int = shift[2]
		var finish: int = shift[3]
		var halfway := floori(transit/2)
		_check(route.sample_baked(0).distance_to(town.plan.stop(home.key))<1,home.key+" 从新南门上班")
		for minute in [start-1,start,start+halfway,start+ceili(transit),finish-1,
				finish,finish+halfway,finish+ceili(transit)+1]:
			people.sync(Vector2.ZERO,minute,float(minute),world)
			var away: bool = minute>=start and minute<finish+transit
			_check(people.present.has(home.key)==away,home.key+" 在家或外出 "+str(minute))
			if not away: continue
			var distance: float = (minute-start)*home.speed if minute<finish else home.distance-(minute-finish)*home.speed
			var at := route.sample_baked(clampf(distance,0,home.distance))
			_check(home.actor.position.distance_to(at)<0.1,home.key+" 上下班走向 "+str(minute))
			_check(town.plan.allows(home.actor.position),home.key+" 通勤中途踩进障碍 "+str(minute))


func _porch(fps := 0) -> void:
	# 船娘家南面临水，两条路线各沿侧墙下到木廊，拐弯后到达同一扇门。
	var door := town.plan.stop("07")
	var house: Rect2 = town.plan.places["07"].rect
	var dt := 1.0/fps if fps>0 else 0.04
	var rest := dt if fps>0 else 0.08
	for sign_x in [-1,1]:
		var start := Vector2(door.x+sign_x*(house.size.x/2+Town.Plan.M),house.end.y-67)
		var label := "木廊西" if sign_x<0 else "木廊东"
		if fps>0: label += " %d FPS"%fps
		_check(town.plan.allows(start),label+" 起点 "+str(start))
		_approach(start,Vector2.DOWN,0)
		town._keys[KEY_SHIFT] = true
		town._keys[KEY_S] = true
		for i in ceili(0.88/dt):
			if town.party.leader.position.y>=door.y-6: break
			town._process(dt)
			_frame(label+" 转角")
		town._keys.erase(KEY_S)
		town._keys[KEY_D if sign_x<0 else KEY_A] = true
		for i in ceili(1.88/dt):
			if absf(town.party.leader.position.x-door.x)<9: break
			town._process(dt)
			_frame(label+" 沿廊")
		town._keys.clear()
		_check(town.nearby=="07" and town.party.leader.position.distance_to(door)<24,
			label+" 未到南门 "+str(town.party.leader.position))
		for i in ceili(3.6/rest):
			town._process(rest)
			_frame(label+" 停稳")
		_regroup(label,dt if fps>0 else 0.0)
		if fps==0: await _shot("07-"+label)


func _bump(key: String,minute: int) -> void:
	_set_stations(minute)
	_check(stations.has(key),"值班时段没有固定位置 "+key)
	if not stations.has(key): return
	var at: Vector2 = stations[key]
	_check(town.plan.allows(at),key+" 站在建筑或水中 "+str(at))
	var lanes: Array[Vector2] = []
	for side in SIDES:
		var dir: Vector2 = side.normalized()
		var far := at+dir*145
		var near := at+dir*65
		if not town.plan.allows(far) or not town.plan.clear_line(far,near): continue
		var clear := true
		for other in stations:
			if key==other: continue
			var point: Vector2 = stations[other]
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point,far,near)) < 57:
				clear = false
				break
		if clear: lanes.append(dir)
	_check(not lanes.is_empty(),"居民周围没有冲刺路线 "+key+" "+str(at))
	if lanes.is_empty(): return
	contact = key
	for pass_index in 3:
		nearest = INF
		var dir: Vector2 = lanes[pass_index%lanes.size()]
		_approach(at+dir*145,-dir,13,minute)
		_check(nearest <= Town.Plan.PASSAGE+2,key+" 未真正跑到居民碰撞边界 "+str(nearest))
		_check(nearest >= Town.Plan.PASSAGE-1,key+" 领队挤入居民碰撞边界 "+str(nearest))
		impacts += 1
		if pass_index==0 and key in ["H05","H09","G04","G05"]:
			await _shot("居民-"+key)
	contact = ""


func _residents() -> void:
	var people := town.land.people
	for home in people.homes: await _bump(home.key,750)
	for i in people.guests.size():
		var visit: Array = people.VISITORS[i]
		var middle: int = posmod(visit[3]+floori(posmod(visit[4]-visit[3],1440)/2.0),1440)
		await _bump(str(people.guests[i].name),middle)
	print("反复冲撞 ",impacts," 次。通勤住户 ",people.homes.size()," 位，固定客人 ",people.guests.size()," 位")


func _transition(id: String,forward: bool) -> void:
	var frames := 0
	var closer := false
	var phase := town.focus_move.phase
	var minute := town.clock.minute
	var step := 1 if forward else -1
	while town.focus_move.running() and frames<30:
		_check(town.focus_move.direction==step,id+" 镜头方向")
		town._process(0.08)
		var next := town.focus_move.phase
		_check((next-phase)*step>0,id+" 推镜没有推进")
		if not closer and next>0.48 and next<0.61:
			_check(town.view.size<town._start_span,id+" 镜头未靠近实景")
			closer = true
			if id in ["05","07"]:
				await _shot(id+("-推近南门" if forward else "-退出南门"))
		frames += 1
		phase = next
	_check(closer and not town.focus_move.running() and town.clock.minute==minute,id+" 推镜未完成或偷走时间")


func _interact(id: String,front: bool) -> void:
	var start := town.party.leader.position
	var zoom := town.zoom
	var clock := town.clock.minute
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_E
	town._input(event)
	event.pressed = false
	town._input(event)
	if front:
		_check(town.active!=null and town.location==id and town.focus_move.running(),id+" 正门按 E 未响应")
		var rect: Rect2 = town.plan.places[id].rect
		if id in ["14","15","16"]:
			_check(rect.has_point(town.focus_move.aim),id+" 推镜目标偏离摊位")
		else:
			_check(town.focus_move.aim.y>rect.get_center().y and rect.has_point(town.focus_move.aim),id+" 推镜目标偏离南门")
	else:
		_check(town.location!=id,id+" 后墙按 E 误入")
	if town.focus_move.running(): await _transition(id,true)
	if front:
		_check(town.active!=null and town.active.visible==town._room and town.stage.visible!=town._room and town.ui.panel.visible,id+" 进屋与门前交互分流")
	if town.active or town._talking:
		town._close()
		if front: _check(town.focus_move.running(),id+" 缺少离场退镜")
		if town.focus_move.running(): await _transition(id,false)
	_check(town.location=="" and not town.active and town.stage.visible,id+" 退镜后没有回街道")
	_check(town.party.leader.position==start and is_equal_approx(town.zoom,zoom),id+" 推拉后落脚点或缩放漂移")
	_check(town.party.modulate.a==1.0 and town.land.people.modulate.a==1.0,id+" 退镜后人物仍不可见")
	_check(not town.ui.panel.visible and town.ui.field.visible and town.clock.minute==clock,id+" 退镜后界面或时钟未恢复")
	if front: _check(town.nearby==id,id+" 退镜后无法再次进门")


func _doors(id: String,site: Dictionary,door: Vector2) -> void:
	var rect: Rect2 = site.rect
	checked_doors += 1
	_check(site.face=="南" and door.y>rect.end.y and absf(door.x-rect.get_center().x)<54,
		id+" 房屋入口没有对齐南面 "+str(door))
	var building := town.land.get_node("Place_"+id)
	var focus: Vector2 = building.focus_point()
	_check(rect.has_point(focus) and focus.y>rect.get_center().y and absf(focus.x-door.x)<90,
		id+" 门口特写未对准正面入口 "+str(focus))
	await _interact(id,true)
	if FORMER_NORTH.has(id):
		checked_old += 1
		var former: Vector2 = (FORMER_NORTH[id]-Vector2(0,1.65))*Town.Plan.M
		# 新版在旧停点铺了硬物时，退到同一中轴上最近的可站位置再按键。
		_approach(former,Vector2.DOWN,0)
		_check(town.nearby!=id,id+" 原北门误触 "+str(town.party.leader.position))
		await _interact(id,false)
		if id in ["05","07","H07"]: await _shot(id+"-旧北门")
	var behind := Vector2(rect.get_center().x,rect.position.y-24)
	if town.plan.allows(behind):
		_approach(behind,Vector2.DOWN,0)
		_check(town.nearby!=id,id+" 贴后墙误触 "+str(behind))
		await _interact(id,false)


func _sides() -> void:
	var keys := town.plan.places.keys()
	_check(keys.size()==46,"地标数量")
	var group := ""
	for n in keys.size():
		var id: String = keys[n]
		var site: Dictionary = town.plan.places[id]
		var rect: Rect2 = site.rect
		var door := town.plan.stop(id)
		var facing := (door-rect.get_center()).normalized()
		if n%4 == 0: group = id
		_check(town.plan.allows(door),id+" 门口无落脚点 "+str(door))
		_approach(door,-facing,0)
		_check(town.nearby==id,id+" 门口串台 "+town.nearby)
		if id in Town.Land.HOUSES or id.begins_with("H"):
			await _doors(id,site,door)
			town.ui.hide()
		if id not in ["19","21"]:
			for x in range(1,int(rect.size.x),11):
				for y in range(1,int(rect.size.y),11):
					var q := rect.position+Vector2(x,y)
					checks += 1
					if town.plan.allows(q): _flag("穿墙 "+id,str(q))
		for j in SIDES.size():
			var side: Vector2 = SIDES[j]
			var dir := side.normalized()
			var edge := rect.get_center()+side*rect.size/2
			# 河心与世界边缘没有有效起跑点时，仍检测这条边的碰撞与入口。
			var start := Vector2.INF
			for d in range(190,18,-4):
				var q: Vector2 = edge+dir*d
				if town.plan.allows(q):
					start = q
					break
			if not start.is_finite():
				blocked += 1
				log_rows.append(id+" "+site.title+"\t"+HEADINGS[j]+"\t无落脚点")
				continue
			swept += 1
			_approach(start,-dir,17)
			var foot := town.party.leader.position
			if id not in ["19","21"]:
				_check(not rect.has_point(foot),id+" 落在建筑内 "+str(foot))
			# 斜撞墙角后可能沿墙滑到正门，按实际脚底判断所在一侧。
			if site.levels>0 and (foot-rect.get_center()).dot(facing)<rect.size.dot(facing.abs())/2:
				_check(town.nearby!=id,id+" 从门外侧误触 "+str(foot))
			if side==facing and foot.distance_to(door)<72:
				_check(town.nearby==id,id+" 正门未触发 "+str(foot))
			log_rows.append("%s %s\t%s\t%s\t%s\t%s\t%s"%[id,site.title,HEADINGS[j],
				start,foot,town.nearby,town.speaker])
			await _inspect_side(id,j,n%4)
		if render and (n%4==3 or n==keys.size()-1):
			if n%4!=3: sheet.crop(8*CROP.x,(n%4+1)*CROP.y)
			_check(sheet.save_png(output_dir+"八向-"+group+"-"+id+".png")==OK,"八向图 "+group)
			sheet = null
	_check(checked_doors==25 and checked_old==FORMER_NORTH.size(),"房屋或历史北门数量")
	print("房屋正反面 ",checked_doors," 处，历史北门 ",checked_old," 处")


func _run() -> void:
	render = DisplayServer.get_name() != "headless"
	if render: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	root.add_child(town)
	town.set_process(false)
	town.goal = 1.52
	town.zoom = 1.52
	await process_frame
	await _from_spawn()
	await _detail("05-面包房门廊",town.plan.stop("05")+Vector2(0,140),Vector2.UP,27)
	await _detail("05-原北面冲刺",Vector2(3696,2820),Vector2.DOWN,27)
	_check(town.nearby!="05","原北面冲刺不应触发面包房")
	await _detail("H07-住宅门廊",town.plan.stop("H07")+Vector2(0,140),Vector2.UP,25)
	await _detail("07-木廊",town.plan.stop("07"),Vector2.UP,6)
	_check(town.nearby=="07","临水木廊可进入船娘家")
	await _porch()
	for fps in [75,100,144]: await _porch(fps)
	await _detail("02-双钟楼尖顶",Vector2(1248,32),Vector2.DOWN,12)
	await _detail("19-野餐松树",Vector2(1406,5900),Vector2.DOWN,21)
	await _detail("F1-果园护栏",Vector2(6144,5490),Vector2.DOWN,23)
	await _detail("F1-苹果树干",Vector2(6144,5895),Vector2.UP,12)
	await _detail("20-泉石",Vector2(624,586),Vector2.DOWN,19)
	await _detail("23-老柳树",Vector2(3864,5500),Vector2.DOWN,24)
	await _detail("Y4-长凳背后",Vector2(7479,4730),Vector2.DOWN,22)
	await _detail("Y2-公告栏",Vector2(7142,4540),Vector2.DOWN,21)
	await _detail("Y5-驿站回铃",Vector2(7214,359),Vector2.DOWN,20)
	await _detail("F5-旧路牌",Vector2(432,2100),Vector2.DOWN,21)
	await _detail("22-闸门",Vector2(3080,4930),Vector2.RIGHT,22)
	await _detail("05-送货人",town.plan.stop("05")+Vector2(84,212),Vector2.UP,16)
	await _detail("01-水轮",Vector2(2240,1644),Vector2.LEFT,20)
	_surface()
	_commutes()
	await _residents()
	town.ui.hide()
	town.goal = 1.05
	town.zoom = 1.05
	await _sides()
	if render:
		var log_file := FileAccess.open(output_dir+"八向落脚点.tsv",FileAccess.WRITE)
		log_file.store_string("\n".join(log_rows))
		log_file.close()
	print("八向实走 ",swept,"，水面、边界或硬物无可站起点 ",blocked)
	town.free()
	print("Mill clearance: ",checks," checks, ",failed," failed")
	quit(int(failed>0))
