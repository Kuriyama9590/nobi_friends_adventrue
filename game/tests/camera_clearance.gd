extends SceneTree
## 专项自检，工程和用户目录均使用隔离副本。--scan 定点，--walk 五人行走，
## --walk --stores 其余室内店，--crossing 路口低帧，--proof 记录取景。
## 真实截图仅由仓库不可见桌面工具加 --camera-proof 执行。
const Cycle = preload("res://snow_street/cycle.gd")
const Plan = preload("res://snow_street/home_plan.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
var g
var s
var cam: Camera3D
var fails := 0
var samples := 0
var rendered := false
var args := OS.get_cmdline_user_args()

func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var home := ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	rendered = DisplayServer.get_name() != "headless"
	if not home.begins_with(base) or AudioServer.get_driver_name() != "Dummy" or "--isolated" not in args or (rendered and "--camera-proof" not in args):
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	if not ok:
		fails += 1
		print("FAIL ",label)
	return ok

func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size = Vector2i(1440,648) if "--compact" in args else Vector2i(960,720)
	g = load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.music.enabled = false
	g.chatter.enabled = false
	g.eve.audio = false
	s = g.sim
	cam = g.camera
	g.tale.begin_daily()
	s.choose_preset(0)
	g.checkpoint = []
	g.reset_camera()
	g.ui.motion_off = false
	s.minutes = 19.*60. if "--night" in args else 12.*60.
	g._process(.05)
	await process_frame
	print("MODE ",root.size," ",DisplayServer.get_name()," minutes=",s.minutes," team=",s.team(0))
	if "--scan" in args: sweep()
	if "--orbit" in args: garden_orbit()
	if "--walk" in args: walk()
	if "--proof" in args: await proof()
	if "--crossing" in args: crossing()
	check(samples > 0,"指定 --scan、--walk、--proof 或 --crossing")
	g.free()
	await process_frame
	print("CAMERA_CLEARANCE samples=",samples," failures=",fails)
	quit(int(fails>0))

# 仅用作定点诊断。所有跟随者按正式队形取合法站位，另行记录跨门行走。
func place(zone: int, p: Vector2) -> bool:
	if not s.nav.allows(zone,p):
		print("RESTRICTED ",zone," ",p)
		return false
	for id in 5:
		s.clear(id)
		var a: Dictionary = s.people[id]
		a.zone = zone
		a.p = s.position_for(zone,p,id)
		a.moving = false
		a.stair = -1.
		a.busy = ""
		a.face = PI
	g.yaw = 0.
	g._update_view()
	return true

func face(id: int = 0) -> Vector3:
	return g.art.models[id].parts.head.to_global(Vector3.DOWN * 6.)

func sample(label: String, zone: int, p: Vector2) -> void:
	if not check(place(zone,p),label+" 可站立"): return
	var min_arm := INF
	var min_yaw := 0.
	var misses := []
	var blocked := []
	var feet := []
	var shortest := INF
	var peak := 0.
	var peak_yaw := 0.
	var prev := cam.position
	for i in 73:
		g.yaw = i * TAU/72.
		g._update_view(1./30.)
		var now := cam.position
		var arm := now.distance_to(g.boom.origin) if zone < 6 else now.distance_to(face())
		var delta := prev.distance_to(now)
		if delta > peak:
			peak = delta
			peak_yaw = g.yaw
		if arm < min_arm:
			min_arm = arm
			min_yaw = g.yaw
		prev = now
		shortest = minf(shortest,now.distance_to(face()))
		if not cam.is_position_in_frustum(face()): misses.append(i)
		if not cam.is_position_in_frustum(s.at(0)): feet.append(i)
		if zone == 0 and not g.boom.outdoor_clear(face(),now): blocked.append(i)
		samples += 1
	check(misses.is_empty(),label+" 领队脸中心在画内")
	if label in ["street7","street14","street15"]:
		check(peak < 1.,label+" 檐下无翻跳")
		check(feet.size()<=1,label+" 檐下不增加脚下出画角度")
	if zone == 0: check(blocked.is_empty(),label+" 脸中心无遮挡盒")
	print("STATION ",JSON.stringify([label,zone,p,min_arm,min_yaw,shortest,peak,peak_yaw,misses,blocked,feet]))

# 静雪花园合影散场后的长焦拖转。复用真实街道遮挡盒，只在专项里驱动机臂。
func garden_orbit() -> void:
	if not check(place(0,Vector2(46.5,-37.)),"合影散场点"): return
	var center := Vector3(46.5,1.4,-37.)
	var grid: Dictionary = g.boom.grids.street
	var clear_arm := Vector3(0.,1.418467,6.997521).normalized().rotated(Vector3.UP,1.512)*15.
	var blocked_arm := clear_arm.rotated(Vector3.UP,-.19)
	check(g.boom.available(grid,center,clear_arm)>14.99,"主方向无遮挡")
	check(g.boom.available(grid,center,blocked_arm)<6.,"相邻方向确有树冠")
	for dt: float in [1./60.,.06,.125,.2]:
		for quiet: bool in [false,true]:
			var boom = g.boom
			var start: Vector3 = boom.follow(center,center+clear_arm.rotated(Vector3.UP,.12),0,dt,true)
			var first: Vector3 = boom.follow(center,center+clear_arm,0,dt,quiet)
			var near: float = boom.length_m
			check(near<14.9,"转向障碍时预收")
			var peak := 0.
			var prev := first
			for i in ceili(1.2/dt):
				var eye: Vector3 = boom.follow(center,center+clear_arm,0,dt,quiet)
				peak=maxf(peak,eye.distance_to(prev))
				check(boom.available(grid,center,eye-center)>=eye.distance_to(center)-.001,"退镜不穿过树冠")
				if float(i+1)*dt>=.36: check(eye.distance_to(center)>10.,"停转恢复远景")
				prev=eye
				samples+=1
			check(prev.distance_to(center+clear_arm)<.015,"停转不残留预收")
			if not quiet: check(peak<=dt*15.*2.55+.001,"远景恢复连续")
			var held := prev
			for i in ceili(.6/dt):
				held=boom.follow(center,center+blocked_arm,0,dt,quiet)
				check(boom.outdoor_clear(center,held),"转入树冠时逐帧实际机臂不穿树")
				samples+=1
			check(held.distance_to(center)<6. and start.is_finite(),"转入树冠仍受硬碰撞限制")
			print("GARDEN_ORBIT dt=",dt," quiet=",quiet," pre=",near," end=",prev.distance_to(center)," peak=",peak," blocked=",held.distance_to(center))

func sweep() -> void:
	var start := samples
	for label in Plan.PLACES:
		var v: Array = Plan.PLACES[label]
		sample(label,v[0],Vector2(v[1],v[2]))
	for z in range(6,31):
		if not Shops.walkable_room(z): continue
		sample("street"+str(z),0,Shops.street(z))
		sample("landing"+str(z),z,Shops.landing(z))
		sample("counter"+str(z),z,Shops.TAILOR_MIRROR if z == 30 else Shops.checkout(z))

	check(samples-start >= 127*73,"逐站完整转镜")

func arrive(label: String, z: int) -> void:
	var ticks := 0
	var clipped := 0
	var peak := 0.
	var hidden := 0
	var streak := 0
	var longest := 0
	var last: Vector3 = cam.position
	var zone: int = g.last_zone
	for i in 2400:
		g._process(.06)
		ticks += 1
		if zone == s.actor().zone:
			if last.distance_to(cam.position)>1.5:
				print("SPIKE ",label," step=",ticks," zone=",zone," at=",s.actor().p," old=",last," new=",cam.position," center=",g.boom.origin," arm=",g.boom.last_arm)
			peak = maxf(peak, last.distance_to(cam.position))
		zone = s.actor().zone
		last = cam.position
		if not cam.is_position_in_frustum(face()): clipped += 1
		if zone == 0 and not g.boom.outdoor_clear(face(),cam.position):
			hidden += 1
			streak += 1
			longest = maxi(streak,longest)
			print("HIDDEN ",label," step=",ticks," at=",s.actor().p," face=",face()," eye=",cam.position)
		else: streak = 0
		if s.people.all(func(a): return a.tasks.is_empty() and not a.moving): break
	for i in 8: g._process(.06)
	samples += ticks
	print("ROUTE ",label," goal=",z," zone=",s.actor().zone," p=",s.actor().p," steps=",ticks,
			" out=",clipped," blocked=",hidden," peak=",peak," at_end=",cam.is_position_in_frustum(face()))
	check(peak <= 1.5,label+" 同区跟拍无跳变")
	check(longest <= 1,label+" 途中没有连续遮挡盒命中")
	check(clipped == 0,label+" 途中领队脸中心在画内")
	check(s.team(0).size()==5 and s.people.all(func(a): return a.zone==z and a.tasks.is_empty() and not a.moving)
			and ticks < 2400 and cam.is_position_in_frustum(face()),label+" 五人到达、领队在画内")

func walk() -> void:
	# 从日常厨房派出全队，只调用正式出发、跨门和行程逻辑，途中不再摆位。
	s.teams = [[0,1,2,3,4]]
	print("PARTY ",s.team(0)," start=",s.actor().zone," ",s.actor().p)
	var shops := [27,16,24,30]
	if "--stores" in args:
		shops = [6,7,8,9,10,11,12,13,14,15,17,18,20,21,22,23,25,26,28]
	for z in shops:
		var street: Vector2 = Shops.street(z)
		var landing: Vector2 = Shops.landing(z)
		var counter: Vector2 = Shops.TAILOR_MIRROR if z==30 else Shops.checkout(z)
		if not check(s.order(0, street, "门前"),"店外可达"): return
		arrive(str(z)+" 门前",0)
		var before: float = g.yaw
		g.shop_door()
		arrive(str(z)+" 进门",z)
		if not check(s.actor().p.distance_to(landing)<.05,"门垫落脚"): return
		if not check(s.order(z,counter,"柜前"),"柜前可达"): return
		arrive(str(z)+" 柜前",z)
		for i in 32:
			g.yaw += TAU/32.
			g._update_view(.05)
			check(cam.is_position_in_frustum(face()),str(z)+" 柜前转镜 "+str(i))
			samples += 1
		g.shop_door()
		arrive(str(z)+" 回街",0)
		check(s.actor().p.distance_to(street)<.05 and is_equal_approx(g.yaw,before),"原店门与原街向")
		if fails>0: return
	if "--stores" in args: return
	for label in ["静雪花园","雪灯桥","听雪亭","商店街","灯笼广场","电玩城广场","电玩城","抓娃娃","合影亭","气垫球","上楼","观景窗","双鼓舞台","下楼","二楼电梯","一楼电梯","家门口"]:
		var z: int = Plan.PLACES[label][0]
		if label=="上楼": z=5
		if label=="下楼": z=4
		if not check(s.visit(label),"可派出 "+label): return
		arrive(label,z)
		if fails>0: return

func capture(label: String) -> void:
	samples += 1
	print("FRAME ",label," yaw=",g.yaw," camera=",cam.position," fov=",cam.fov," face=",face()," near=",g.near_name)
	if not rendered: return
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img != null and not img.is_empty() and img.save_png("user://"+label+".png")==OK,"画面 "+label)

func proof() -> void:
	g.ui.hide()
	g.dusk = 1. if "--night" in args else 0.
	for id in [7,14,15]:
		if not check(place(0,Shops.street(id)),"门前取景站位"): continue
		var prev := cam.position
		for i in range(0,48 if id==14 else 14):
			g.yaw = i*TAU/72.
			g._update_view(1./30.)
			if i in (range(41,48) if id==14 else range(5,13)):
				print("ARM ",id," ",i," p=",cam.position," d=",prev.distance_to(cam.position)," arm=",g.boom.last_arm," length=",g.boom.length_m," rise=",g.boom.rise)
				if i in [7,8,9,10,43,44,45]: await capture("door-%d-%02d"%[id,i])
			prev=cam.position
	for v in [["planter",0,33.5,-39.75,0.],["post",0,-15.8,-39.75,0.],["lane",0,36.55,31.5,0.],["gate",0,14.,21.85,120.],["lamp",0,14.,21.85,240.],["fir",0,46.5,-37.,90.],["canopy",0,-49.,12.,0.],["hall",4,-52.,-67.05,90.],["window",5,-48.,-53.4,0.],["shop",27,1.32,5.63,0.],["counter",16,9.58,2.78,0.],["display",24,9.52,2.78,0.]]:
		if not check(place(v[1],Vector2(v[2],v[3])),v[0]+" 取景站位"): continue
		g.yaw=deg_to_rad(v[4])
		g._update_view()
		await capture(v[0])

# G08 原回应站位。独立推进信号，既覆盖向北过街和等候，也覆盖转身返程。
func crossing() -> void:
	var spots := [Vector2(10.,23.25),Vector2(8.4,24.15),Vector2(10.6,22.95),
			Vector2(9.6,22.85),Vector2(11.7,23.95)]
	var body: Node3D = g.folk[2]
	for dt: float in [.05,.2]:
		for quiet: bool in [false,true]:
			g.quiet_neighbors = quiet
			g.ui.motion_off = quiet
			if not check(place(0,spots[0]),"路口原站位"): return
			for i in 5: s.people[i].p = spots[i]
			g.yaw = -.58
			g._update_view()
			var eye := cam.transform
			var prev := Vector3.INF
			var peak := 0.
			var held := 0
			g.paused = false
			for i in range(roundi(32./dt)+1):
				g.clock = i*dt
				g.last_time = -INF
				g.tick(0.)
				var raw := Cycle.sample(g.clock)
				var walker: Dictionary = raw.walkers[2]
				check(g.state == raw,"信号、车流、街坊时序")
				check(cam.transform == eye and g.yaw == -.58,"不抢视角")
				check(s.people[0].p == spots[0] and s.people[2].p == spots[2] and s.people[3].p == spots[3],"不挪队伍")
				var pos := body.position
				check(s.nav.allows(0,Vector2(pos.x,pos.z)),"让行仍在可通行区")
				if prev.is_finite(): peak = maxf(peak,pos.distance_to(prev))
				prev = pos
				if g.clock >= 8.4 and g.clock < 21.8:
					held += 1
					check(pos.z < 22. and absf(pos.x-walker.x)>1.,"等候时让出回应双人")
				if walker.z >= 27.:
					check(pos.is_equal_approx(Vector3(walker.x,0.,walker.z)),"过街恢复原轨迹")
				samples += 1
			check(peak <= dt*2.8 and held > 60,"低帧连续移动及等候覆盖")
			# 再次进入等候段，暂停后离开，原地站立的行人也应自然归位。
			g.clock = 8.
			for i in roundi(2./dt): g.tick(dt)
			var wait_at := body.position
			check(wait_at.z < 22.,"再次让路")
			g.paused = true
			g.tick(.2)
			check(body.position == wait_at,"暂停无漂移")
			g.paused = false
			s.people[0].p = spots[0]+Vector2(4.,0.)
			for i in roundi(1.6/dt):
				var last := body.position
				g.tick(dt)
				check(body.position.distance_to(last) <= dt*1.66,"离开不瞬移")
			check(body.position.is_equal_approx(Vector3(10.,0.,23.5)),"离开后还原")
			print("CROSS dt=",dt," quiet=",quiet," peak=",peak," held=",held," end=",body.position)
