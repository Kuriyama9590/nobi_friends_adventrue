extends SceneTree
## 从初始存档沿出发菜单的导航走，测试全队、红灯、停留和再出发。与键盘逐点实走分开。
## 19 号「暖汤食堂」已改「灯下大排档」：只保留街面与露天席，无室内与二楼（见 docs/圣诞小屋/生活玩法待办.md）。
## 运行约束：后台无头静音；user:// 必须在工程根 game/builds/verify/ 之下（标准化绝对路径），
## 允许原工具 tools/build_snow_street.ps1 -NorthCheck 的 north-window/checks-<guid>/userdata 等本项目隔离目录，
## 真实玩家存档目录一律拒绝运行。
var bad:=false
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	if ok:return
	bad=true
	push_error(label)

## user:// 必须落在工程根 game/builds/verify/ 之下（绝对路径标准化，Windows 大小写不敏感）。
func verify_dir()->String:
	var user_dir:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()
	if base.ends_with("/"):base=base.substr(0,base.length()-1)
	if not user_dir.begins_with(base+"/"):return ""
	return user_dir

func run()->void:
	var user_dir:=verify_dir()
	if user_dir=="":
		print("FATAL user:// 不在工程根 game/builds/verify/ 隔离目录，拒绝运行以保护玩家存档：",ProjectSettings.globalize_path("user://"))
		quit(2)
		return
	var app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	var sim=app.sim
	var frames:=0
	for label in ["抱鼓熊","大灯笼","栗子炉房","花纸屋","灯下大排档","雪灯夜市","糖画铺","松风茶屋","玻璃花房","高架电车","桥北看台","电玩城广场","家门口"]:
		sim.visit(label)
		var goals:=[]
		for a in sim.people:
			if a.tasks.is_empty():push_error("no task "+label);quit(1);return
			goals.append(a.tasks[0].goal)
		for k in 1600:
			app._process(.06)
			frames+=1
			for a in sim.people:
				check(sim.nav.allows(a.zone,a.p),label+" 超界 "+str(a.p))
			if sim.people.all(func(a):return a.tasks.is_empty()):break
		for i in 5:
			var a:Dictionary=sim.people[i]
			check(a.tasks.is_empty() and a.p.distance_to(goals[i])<.17,"%s %d %s → %s"%[label,i,a.p,goals[i]])
		print("team ",label," ",goals," ",snappedf(sim.time,.01))
		if label in app.north.SHOPS:
			check_window(app,label)
		if bad:break
	for i in 5:sim.clear(i)
	var leader:Dictionary=sim.actor()
	leader.zone=0
	leader.p=Vector2(38.5,-57.8)
	app.clock=14.
	app.tick(0.)
	sim.north_light=app.north_green
	for j in 15:sim.follow(.06,Vector2.UP*2.75,true)
	check(leader.p.y>=-58.54 and leader.waiting,"桥下红灯")
	app.clock=31.73
	app.tick(0.)
	sim.north_light=app.north_green
	for j in 4:sim.follow(.06,Vector2.UP*2.75,false)
	check(leader.p.y< -58.54,"桥下起步")
	for j in 100:
		app.tick(.1)
		check(app.north_green,"晚起步的队员未离开")
		for car in app.north_cars:
			if car.visible:check(absf(car.position.x-38.5)>4.15,"车辆侵入")
	for i in 5:sim.people[i].p=Vector2(38.5,-67.)
	for j in 20:app.tick(.1)
	check(not app.north_green and app.north_signal.name=="LampNorthGo","信号放行")
	if not bad:print("North routes OK 13 x 5, ",frames," ticks, 10 s hold")
	quit(int(bad))

func key(app,code:int,pressed:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=pressed
	if pressed:app._unhandled_input(e)
	else:app._input(e)

# 接在实际到店之后，整队退到街心、转身跑回、贴窗停步，核对 F 的对象和退出落点。
func check_window(app,label:String)->void:
	var sim=app.sim
	var start:Vector2=sim.actor().p
	var away:=KEY_D if label=="花纸屋" else KEY_A if label=="玻璃花房" else KEY_S
	var back:=KEY_A if away==KEY_D else KEY_D if away==KEY_A else KEY_W
	app.reset_camera()
	check(sim.team(sim.selected).size()==5,label+" 全队")
	for k in [away,back]:
		key(app,k,true)
		if k==back:key(app,KEY_SHIFT,true)
		for frame in 18:
			var last:=PackedVector2Array()
			for a in sim.people:last.append(a.p)
			app._process(.06)
			for i in 5:
				var p:Vector2=sim.people[i].p
				check(last[i].distance_to(p)<.36 and sim.nav.clear(0,last[i],p),label+" 跟随 "+str(i))
		key(app,k,false)
		key(app,KEY_SHIFT,false)
		app._process(.06)
		if k==away:
			check(start.distance_to(sim.actor().p)>2.5 and app.near_name!=label,label+" 离开触发区")
	var stop:Vector2=sim.actor().p
	check(app.near_name==label,label+" 窗前 "+str(stop)+" 误选 "+app.near_name)
	for k in [KEY_F,KEY_ESCAPE]:
		key(app,k,true)
		key(app,k,false)
		app._process(.06)
		check(app.north.active==(label if k==KEY_F else "") and sim.actor().p==stop,label+" 进退")
	print("window team ",label," ",start," -> ",stop," tail ",sim.people[4].p)
