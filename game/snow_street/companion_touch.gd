extends RefCounted
## 把屏幕射线变到当前摆动的关节空间。交点按离相机的距离排序，避免点中后排。
const Shops=preload("res://snow_street/shop_plan.gd")
const DELAY:=.39
var target:={}
var elapsed:=0.
var rubbing:=false
var captured:=false
var origin:=Vector2.ZERO
var last:=Vector2.ZERO
# _input 记录在屏手指，只有通过 GUI 和剧情判定的探索触点才会写入有限坐标。
var fingers:={}
var touch_id:=-1
var multiple:=false
var last_screen:=-1

static func intersection(inv:Transform3D,ray:Vector3,dir:Vector3,offset:Vector3,radii:Vector3)->float:
	var p:Vector3=(inv*ray-offset)/radii
	var d:Vector3=(inv.basis*dir)/radii
	var b:=p.dot(d)
	var a:=d.length_squared()
	var h:=b*b-a*(p.length_squared()-1.)
	if h<0. or b>0. or a<=0.:return INF
	return (-b-sqrt(h))/a

static func test(best:Dictionary,i:int,part:String,inv:Transform3D,ray:Vector3,dir:Vector3,center:Vector3,r:Vector3)->void:
	var d:=intersection(inv,ray,dir,center,r)
	if d<=0. or d>=best.get("depth",INF):return
	best.id=i
	best.part=part
	best.depth=d
	best.side=-1 if (inv*(ray+dir*d)).x<0. else 1

static func behind_furniture(z:int,ray:Vector3,hit:Vector3)->bool:
	var layout:Array=Shops.LAYOUT[z-Shops.FIRST]
	for index in range(3,layout.size()):
		var r:Array=layout[index]
		var box:=AABB(Vector3(r[0]-r[2]*.5,.055,r[1]-r[3]*.5),Vector3(r[2],.83,r[3]))
		if not box.has_point(ray) and box.intersects_segment(ray,hit)!=null:return true
	if Shops.has_table(z):
		var desk:=Shops.table(z)
		var top:=AABB(Vector3(desk.x-1.47,.731,desk.y-.508),Vector3(2.94,.094,1.016))
		if top.intersects_segment(ray,hit)!=null:return true
	return false

func pick(game,screen:Vector2)->Dictionary:
	var camera:Camera3D=game.camera
	var ray:=camera.project_ray_origin(screen)
	var dir:=camera.project_ray_normal(screen)
	var best:={}
	for i in 5:
		var m:Node3D=game.art.models[i]
		if not m.is_visible_in_tree() or game.sim.people[i].zone!=game.sim.actor().zone:continue
		if camera.is_position_behind(m.global_position):continue
		var inv:Transform3D
		if i==4:
			inv=m.root_joint.global_transform.affine_inverse()
			test(best,i,"face",inv,ray,dir,Vector3(0,10,0),Vector3(64,49,56))
			test(best,i,"belly",inv,ray,dir,Vector3(0,-51,0),Vector3(56,44,52))
			for leaf in m.blades:
				test(best,i,"leaves",leaf.global_transform.affine_inverse(),ray,dir,Vector3.ZERO,Vector3(28,38,26))
			test(best,i,"leaves",inv,ray,dir,Vector3(-7,75,-6),Vector3(58,39,32))
		else:
			inv=m.parts.head.global_transform.affine_inverse()
			test(best,i,"face",inv,ray,dir,Vector3(0,-6,0),Vector3(94,53,74))
			for q in [-1,1]:
				test(best,i,"ear",inv,ray,dir,Vector3(q*40,48,-2),Vector3(49,45,61))
			if i==2:
				# Bibi 右耳垂到脸颊外，低于另一边耳尖。
				test(best,i,"ear",inv,ray,dir,Vector3(84,17,0),Vector3(28,43,42))
			inv=m.parts.body.global_transform.affine_inverse()
			test(best,i,"belly",inv,ray,dir,Vector3(0,-2,0),Vector3(68,39,54))
		for part in ["left_hand","right_hand","left_foot","right_foot"]:
			test(best,i,"paw",m.parts[part].global_transform.affine_inverse(),ray,dir,Vector3.ZERO,Vector3(17,15,17))
	if best.is_empty():return {}
	var z:int=game.sim.actor().zone
	var hit:Vector3=ray+dir*best.depth
	if Shops.interior(z):
		if behind_furniture(z,ray,hit):return {}
	else:
		var grid:Dictionary=game.boom.grids.get(["street","home1","home2","street","Hall","Music"][z],{})
		if game.boom.available(grid,hit,ray-hit)+.18<best.depth:return {}
	return best

func begin(game,screen:Vector2)->void:
	cancel(game)
	origin=screen
	last=origin
	if game.queued or multiple or not game.ground_enabled() or game.ui.expanded or game.north.active!="":return
	target=pick(game,screen)

func cancel(game)->void:
	if rubbing:game.art.moments.release()
	target.clear()
	elapsed=0.
	rubbing=false
	captured=false

func travel(game,screen:Vector2)->bool:
	if captured:
		if rubbing:
			if screen.distance_to(origin)>109.:
				game.art.moments.release()
				rubbing=false
			else:game.art.moments.stroke(screen-last)
		last=screen
		return true
	if not target.is_empty() and screen.distance_to(origin)>(16. if game.touch_drag else game.CLICK_RADIUS):
		cancel(game)
	return false

func step(game,dt:float)->void:
	if target.is_empty() or captured and not rubbing:return
	if not game.pointing or game.ui.page!="" or game.ui.expanded or game.navigating or game.dragged or game.orbit_left or multiple:
		cancel(game)
		return
	if rubbing:
		if not game.art.moments.petting:rubbing=false
		return
	elapsed+=dt
	if elapsed<DELAY:return
	# 按住期间如果伙伴走开了，不把长按转交给经过的另一只。
	var hit:=pick(game,origin)
	if hit.get("id",-1)!=target.id:
		captured=true
		return
	if game.art.moments.pet(game,target.id,target.part,target.side):
		captured=true
		rubbing=true

func finish(game,screen:Vector2)->bool:
	var consume:=captured
	if not consume and not target.is_empty():
		consume=true
		if screen.distance_to(origin)<=(16. if game.touch_drag else game.CLICK_RADIUS):
			var at:=pick(game,screen)
			if at.get("id",-1)==target.id:
				var who:int=target.id
				var part:String=target.part
				var side:int=target.side
				if who in [0,1] and game.eve.holiday.can_join(game):
					cancel(game)
					game.eve.start("midnight")
					return true
				game.set_hero(who)
				game.art.moments.greet(game,who,part,side)
	cancel(game)
	return consume

# Godot 可在 ScreenTouch 后发送模拟鼠标。直接处理触摸时只认一条事件流，
# 保留单独到达的模拟鼠标供桌面触控板和既有回放使用。
func simulated(e:InputEvent)->bool:
	return e.device==InputEvent.DEVICE_ID_EMULATION and (touch_id>=0 or multiple or (last_screen>=0 and Time.get_ticks_msec()-last_screen<145))

func cancel_pinch()->void:
	for id in fingers:fingers[id]=Vector2.INF

func pinch(game,e:InputEventScreenDrag)->void:
	var previous:Vector2=fingers.get(e.index,Vector2.INF)
	if not previous.is_finite():return
	fingers[e.index]=e.position
	if fingers.size()!=2:return
	for id in fingers:
		if id==e.index:continue
		var anchor:Vector2=fingers[id]
		if not anchor.is_finite():return
		# 两指交叉时限制最小间距，避免瞬间跳到缩放极限。
		var before:=maxf(32.,previous.distance_to(anchor))
		var after:=maxf(32.,e.position.distance_to(anchor))
		if not is_equal_approx(before,after):game.pinch_zoom(before/after)

func observe(game,e:InputEventScreenTouch)->void:
	last_screen=Time.get_ticks_msec()
	if e.pressed and not e.canceled:
		fingers[e.index]=Vector2.INF
		if fingers.size()>1:multiple=true
	else:fingers.erase(e.index)
	if multiple or e.canceled:
		cancel(game)
		touch_id=-1
		game.pointing=false
		game.dragged=false
		game.orbit_left=false
		if fingers.is_empty():multiple=false
	elif not e.pressed and touch_id==e.index:
		# 释放落到 UI 上时，未处理事件不会再来。下一帧彻底清理。
		game.call_deferred("finish_consumed_touch",e.index)
