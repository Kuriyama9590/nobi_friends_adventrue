extends "res://tests/hills_clearance.gd"
## 从山镇入口连续走到各处。不赋值 pos，不传送，不关闭任何障碍。
## 沿用旧探针的位置与编号，移动、跑步、近看与返回都走实际按键。
const DIR:="res://builds/verify/hills_field/"
const GRID:=.5
const OFFSET:=Vector2(0,.25)
var town=preload("res://mill_hills/hills.tscn").instantiate()
var nav:=AStarGrid2D.new()
var targets:Array[Dictionary]=[]
var rows:Array[Dictionary]=[]
var tight:="--tight" in OS.get_cmdline_user_args()
var models:={}
var active:Dictionary
var distance:=0.
var errors:=0
var holds:=0
var rendered:=false
var old_misses:=0
var building:Dictionary
var data:FileAccess

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	rendered=DisplayServer.get_name()!="headless"
	var name:="frames" if rendered else ("glm" if "--glm" in OS.get_cmdline_user_args() else "walk")
	if "--recheck" in OS.get_cmdline_user_args():name+="_recheck"
	if tight:name+="_tight"
	data=FileAccess.open(DIR+name+".jsonl",FileAccess.WRITE)
	root.add_child(town)
	await process_frame
	town.set_process(false)
	Input.use_accumulated_input=false
	_grid()
	var remaining:Array=town.houses.duplicate()
	while remaining:
		var nearest:=0
		for j in remaining.size():
			if town.pos.distance_squared_to(remaining[j].stop)<town.pos.distance_squared_to(remaining[nearest].stop):nearest=j
		building=remaining.pop_at(nearest)
		var h:=building
		targets.clear()
		var poly:PackedVector2Array=h.outline
		_test_walls(town,h.id,poly,signf(_area2(poly)))
		await _visit({"id":h.id,"point":"门","legacy":false,"p":h.stop,"target":h.door,"out":h.door.direction_to(h.stop)})
		while targets:
			var next:=0
			for j in targets.size():
				if town.pos.distance_squared_to(targets[j].p)<town.pos.distance_squared_to(targets[next].p):next=j
			await _visit(targets.pop_at(next))
		if remaining.size()%10==0:
			print("FIELD left=",remaining.size()," ",h.id," rows=",rows.size()," errors=",errors," meters=",roundi(distance))
			data.flush()
	data.close()
	if rendered:
		var template:=FileAccess.get_file_as_string("res://tests/hills_field.html")
		var page:=FileAccess.open(DIR+"index.html",FileAccess.WRITE)
		page.store_string(template.replace("/*RUN*/[]",JSON.stringify(rows).replace("</","<\\/")))
		page.close()
	print("FIELD END count=",rows.size()," old=",old_misses," errors=",errors," frames=",holds," meters=",snappedf(distance,.1))
	quit(int(errors>0 or rows.size()!=755 or old_misses!=19))

func _probe(scene,poly:PackedVector2Array,tag:String,p:Vector2,move:Vector2,from_in:bool) -> int:
	if from_in:return 0
	var parts:=tag.split(" ")
	var label:=parts[1]
	var i:=int(label.substr(1))
	var target:=poly[i] if label.begins_with("角") else (poly[i]+poly[(i+1)%poly.size()])*.5
	var blocked:bool=Geometry2D.is_point_in_polygon(p,poly) or not scene.walkable(p)
	if blocked:old_misses+=1
	targets.append({"id":parts[0],"point":label,"p":p,"out":-move.normalized(),"target":target,"legacy":blocked})
	return 1

func _grid() -> void:
	nav.region=Rect2i(0,0,town.width*2,town.depth*2)
	nav.cell_size=Vector2.ONE*GRID
	nav.offset=OFFSET
	nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER
	nav.update()
	nav.fill_solid_region(nav.region,true)
	# 起点连通分量之外的孤立缝隙不能用来起跑。
	var todo:Array[Vector2i]=[_cell(town.pos)]
	var seen:=PackedByteArray()
	seen.resize(nav.region.get_area())
	nav.set_point_solid(todo[0],false)
	while todo:
		var cell:Vector2i=todo.pop_back()
		for delta:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var v:=cell+delta
			if not nav.region.has_point(v):continue
			var idx:=v.x+v.y*nav.region.size.x
			if seen[idx]!=0:continue
			seen[idx]=1
			var here:=nav.get_point_position(v)
			var clear:=true
			for side in ([Vector2.ZERO] if tight else [Vector2.ZERO,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]):
				if not town.walkable(here+side*.095):
					clear=false
					break
			if not clear:continue
			nav.set_point_solid(v,false)
			todo.append(v)

func _cell(p:Vector2) -> Vector2i:return Vector2i(((p-OFFSET)/GRID).round())

func _connect(p:Vector2) -> Vector2i:
	var near:=_cell(p)
	var best:=Vector2i(-1,-1)
	var score:=INF
	for r in range(6):
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				if maxi(absi(x),absi(y))!=r:continue
				var cell:=near+Vector2i(x,y)
				if not nav.region.has_point(cell) or nav.is_point_solid(cell):continue
				var q:=nav.get_point_position(cell)
				if p.distance_to(q)>=score:continue
				if town.move_step(p,q-p).distance_to(q)>.001 or town.move_step(q,p-q).distance_to(p)>.001:continue
				best=cell
				score=p.distance_to(q)
		if score<GRID*(r+.5):break
	return best

func _start(task:Dictionary) -> Vector2:
	var p:Vector2=task.p
	var out:Vector2=task.out
	if not task.legacy:
		for j in range(8,-1,-1):
			var at:=p+out*(j*.25)
			if town.walkable(at) and town.move_step(at,p-at).distance_to(p)<.001 and _connect(at).x>=0:return at
	# 从入口能到达、尽量接近原探针的边界外起跑。
	var base:=_cell(p)
	var best:=Vector2.INF
	var score:=INF
	for r in range(1,32):
		for dx in range(-r,r+1):
			for dy in range(-r,r+1):
				if maxi(absi(dx),absi(dy))!=r:continue
				var c:=base+Vector2i(dx,dy)
				if not nav.region.has_point(c) or nav.is_point_solid(c):continue
				var q:=nav.get_point_position(c)
				var cost:=q.distance_to(p)+.45*(1.-out.dot(p.direction_to(q)))
				if cost<score:
					score=cost
					best=q
		if score<GRID*r:break
	if best==Vector2.INF:return best
	var away:=p.direction_to(best)
	for j in range(6,0,-1):
		var q:=best+away*(.25*j)
		if town.walkable(q) and town.move_step(q,best-q).distance_to(best)<.001 and _connect(q).x>=0:return q
	return best

func _key(k:Key,down:bool) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=k
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _tap(k:Key) -> void:
	_key(k,true)
	_key(k,false)

func _face(v:Vector2) -> void:
	if v.length_squared()<.0000001:return
	town.yaw=atan2(-v.x,-v.y)

func _issue(reason:String) -> void:
	if reason in active.issues:return
	active.issues.append(reason)
	errors+=1
	if errors<15:print("FAIL ",active.id," ",active.point," ",town.pos," ",reason)

func _tick(dt:float) -> void:
	var before:Vector2=town.pos
	town._process(dt)
	holds+=1
	distance+=before.distance_to(town.pos)
	if not town.walkable(town.pos):_issue("领队越界")
	if before.distance_to(town.pos)>6.5*dt+.002:_issue("位移异常")
	if town.focus=="" and town.fader==0.:
		if town.view.is_position_behind(town.party.leader):_issue("领队在镜头后")

func _go(goal:Vector2) -> bool:
	for j in 80:
		var diff:Vector2=goal-town.pos
		if diff.length()<.004:return true
		_face(diff)
		var before:Vector2=town.pos
		_tick(minf(.09,diff.length()/6.5))
		if before==town.pos:
			active.stuck=[before,goal]
			return false
	active.stuck=[town.pos,goal]
	return false

func _navigate(start:Vector2) -> bool:
	for attempt in 16:
		if _route(start):return true
		if not active.has("stuck"):return false
		var blocked:=_cell(active.stuck[1])
		if not nav.region.has_point(blocked):return false
		if not active.has("reroute"):active.reroute=[]
		active.reroute.append(active.stuck)
		active.erase("stuck")
		nav.set_point_solid(blocked,true)
	return false

func _route(start:Vector2) -> bool:
	if start==Vector2.INF:return false
	var a:=_connect(town.pos)
	var b:=_connect(start)
	if a.x<0 or b.x<0:return false
	var path:=nav.get_point_path(a,b)
	if path.is_empty():return false
	_key(KEY_SHIFT,true)
	_key(KEY_W,true)
	var ok:=true
	for j in path.size():
		if j>0 and j+1<path.size() and path[j]-path[j-1]==path[j+1]-path[j]:continue
		if not _go(path[j]):
			if town.pos.distance_to(path[j])>GRID:
				active.stuck=[town.pos,town.pos+town.pos.direction_to(path[j])*GRID*.66]
			ok=false
			break
	if ok:ok=_go(start)
	_key(KEY_W,false)
	_key(KEY_SHIFT,false)
	return ok

func _visit(task:Dictionary) -> void:
	active=task
	task.issues=[]
	if task.legacy:task.reason=_reason(task.p)
	task.name=building.name
	var is_door:bool=task.point=="门"
	var start:=_start(task)
	task.start=start
	if not _navigate(start):
		_issue("未到起跑点")
		_save()
		return
	var goal:Vector2=task.p if is_door or task.legacy else task.target
	task.time=town.minutes
	task.nearest=town.pos.distance_to(task.p)
	_face(goal-town.pos)
	task.yaw=town.yaw
	_key(KEY_W,true)
	var steps:=ceili((town.pos.distance_to(goal)+.82)/.16)
	for i in steps:
		if i==2:_key(KEY_SHIFT,true)
		var speed:=3.5 if i<2 else 6.5
		var len:=.16
		if is_door:
			len=minf(len,town.pos.distance_to(goal))
			if len<.0002:break
		var before:Vector2=town.pos
		_tick(len/speed)
		task.nearest=minf(task.nearest,town.pos.distance_to(task.p))
		if before==town.pos:break
	_key(KEY_W,false)
	_key(KEY_SHIFT,false)
	task.end=town.pos
	task.standoff=town.pos.distance_to(task.target)
	task.nearby=town._nearest()
	if town.focus!="":_issue("路过时误触")
	if is_door:
		if town.pos.distance_to(task.p)>.01:_issue("门前落点偏离")
		if task.nearby!=task.id:_issue("错门 "+task.nearby)
	if not is_door and not task.legacy and task.nearest>.17:_issue("原点未到")
	for j in 8:_tick(.09)
	for j in 8:
		town.yaw+=PI*.25
		_tick(.08)
		_check_view()
		if rendered and not task.has("obstruction") and (task.has("sight") or (j==3 and task.point=="门")):
			await _shot("obstruction")
	if town.pos.distance_to(task.end)>.001:_issue("停步漂移")
	if task.has("sight"):_issue("建筑挡脸")
	var tail:=0.
	task.soles=[]
	for foot:Vector3 in town.party.soles:
		task.soles.append(Vector2(foot.x,foot.z))
		var pos:=Vector2(foot.x,foot.z)
		if not town.walkable(pos):_issue("跟随者越界")
		tail=maxf(tail,pos.distance_to(town.pos))
	task.tail=tail
	if tail>4.9:_issue("队尾脱离")
	if rendered and (is_door or task.legacy or not task.issues.is_empty()):
		await _shot()
	if is_door:
		_tap(KEY_E)
		_tick(.52)
		task.focus=town.focus
		if town.focus!=task.id:_issue("近看错触 "+town.focus)
		_tap(KEY_ESCAPE)
		_tick(.52)
		if town.focus!="" or town.pos.distance_to(task.end)>.001:_issue("退镜失败")
	_save()

func _check_view() -> void:
	var cam:Vector3=town.view.position
	var head:Vector3=town.party.leader+Vector3.UP
	if not town.view.is_position_in_frustum(head):_issue("领队离屏")
	if cam.y<town.ground_y(Vector2(cam.x,cam.z)):_issue("镜头入地")
	for lot in town.occluders:
		if not lot.has("shell"):continue
		var mesh:MeshInstance3D=lot.mesh
		if lot.box.intersects_segment(head,cam)==null:continue
		var id:=String(mesh.name).trim_prefix("Lot_")
		if lot.shell.has_point(lot.world_to_lot*cam) and Geometry2D.is_point_in_polygon(Vector2(cam.x,cam.z),town.sites[id].outline):
			_issue("镜头入墙 "+id)

		if not models.has(id):
			var shape:=TriangleMesh.new()
			if not shape.create_from_faces(mesh.mesh.get_faces()):_issue("网格不可用")
			models[id]=shape
		if not models[id].intersect_segment(head,cam).is_empty():
			if town._fade_keys.has(mesh):
				var rect:Vector4=mesh.get_instance_shader_parameter("window_rect")
				var uv:Vector2=town.view.unproject_position(head)/root.get_visible_rect().size
				if ((uv-Vector2(rect.x,rect.y))/Vector2(rect.z,rect.w)).length()<.9:continue
			if not active.has("sight"):active.sight=[]
			active.sight.append([id,town.yaw,cam])

func _shot(field:="image") -> void:
	active[field]="%s-%s-%s.jpg"%[active.id,active.point,field]
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	if pic.save_jpg(DIR+active[field],.91)!=OK:_issue("截图失败")

func _reason(p:Vector2) -> Array:
	var why:=[]
	if p.x<town.RADIUS or p.y<town.RADIUS or p.x>=town.width-town.RADIUS or p.y>=town.depth-town.RADIUS:
		why.append("地图边界")
	else:
		var at:int=town._surface_index(p)
		var stride:int=town.width*town.res*2
		for d:int in [0,2,-2,stride,-stride]:
			if town._surface[at+d]==150:
				why.append("水域")
				break
	var cell:=Vector2i(floori(p.x/8),floori(p.y/8))
	for poly:PackedVector2Array in town._bins.get(cell,[]):
		var near:=Geometry2D.is_point_in_polygon(p,poly)
		for j in poly.size():
			if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,poly[j-1],poly[j]))<.15999:near=true
		if not near:continue
		var tag:="外景实物"
		for h in town.houses:
			if h.outline==poly:tag=h.id+" "+h.name
		for key in town.outlines:
			if town.outlines[key]==poly:tag=key
		var center:=Vector2.ZERO
		for v in poly:center+=v/poly.size()
		for lamp in town.lamp_points:
			if center.distance_to(lamp)<.001:tag="路灯"
		for tree in town.layout.trees:
			if center.distance_to(town.point(tree))<.001:tag="树干"
		why.append(tag)
	return why

func _save() -> void:
	active.meters=distance
	rows.append(active)
	data.store_line(JSON.stringify(active))
