extends SceneTree
const Life = preload("res://snow_street/life.tscn")
const Sim = preload("res://snow_street/life_state.gd")
const Tent = preload("res://snow_street/home_tent.gd")
const SLOT := "user://tent_test.cfg"
var g
var s
var t
var failures:=0
var checks:=0

func _initialize() -> void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	if not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base) or AudioServer.get_driver_name()!="Dummy" or "--isolated" not in OS.get_cmdline_user_args() or (DisplayServer.get_name()!="headless" and "--tent-proof" not in OS.get_cmdline_user_args()):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok

func setup()->void:
	g=Life.instantiate()
	root.add_child(g)
	g.set_process(false)
	g.music.enabled=false
	g.chatter.enabled=false
	g.eve.audio=false
	g.user_save=SLOT
	g.autosave.bind(SLOT,true)
	g.tale.begin_daily()
	g.checkpoint=[]
	s=g.sim
	s.teams=[[0,1,2,3,4]]
	t=s.days.games.tent
	g.reset_camera()
	g.ui.motion_off=false
	g._process(.05)

func walk()->bool:
	if not check(s.visit("客厅"),"厨房派队去客厅"):return false
	for i in 500:
		g._process(.06)
		if s.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	print("LIVING ",s.people.map(func(a):return [a.zone,a.p])," near=",g.near_name," quiet=",t.quiet(s))
	return check(t.can_open(s) and t.near(s) and not t.built() and not t.preview,"进入客厅不自动搭起")

func wait_phase(phase:String)->bool:
	for i in 300:
		g._process(.06)
		if t.phase==phase:return true
	return check(false,"phase "+phase+" current="+t.phase)

func travel(goal:Vector2,label:String)->void:
	if not check(s.order(1,goal,label),"派队 "+label):return
	var targets:Array=s.people.map(func(a):return a.tasks.back().goal)
	var clear:=true
	for frame in 400:
		var before:Array=s.people.map(func(a):return a.p)
		s.update(.06,Vector2.ZERO,true)
		for i in 5:
			var a:Dictionary=s.people[i]
			if a.zone!=1 or not s.nav.clear(1,before[i],a.p):clear=false
		if s.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	check(clear,"全员逐段绕行 "+label)
	for i in 5:check(s.people[i].p.distance_to(targets[i])<.01 and s.people[i].tasks.is_empty(),"抵达 "+label+str(i))
	print("TRAVEL ",label," ",s.people.map(func(a):return a.p))

func manual_path(dt:float)->void:
	# 方向输入经正式 follow/step；先顶住正面，再绕左、后、右三个面。
	var valid:=true
	var moved:=[0.,0.,0.,0.,0.]
	# v4 右折线穿过五人帐篷，两种步长都须拦住，实际绕行需跨过新外沿。
	check(not s.nav.clear(1,Vector2(7.1,1.4),Vector2(7.1,4.86)),"拦住旧版右折线")
	check(not s.nav.clear(1,Vector2(3.2,1.4),Vector2(3.2,4.86)),"拦住旧版左折线")
	for dest in [Vector2(5.6,3.8),Vector2(2.86,4.86),Vector2(2.86,1.4),Vector2(8.05,1.4),Vector2(8.05,4.86),Vector2(5.6,4.86)]:
		for frame in 90:
			var before:Array=s.people.map(func(a):return a.p)
			var dir:Vector2=(dest-s.actor().p).limit_length(dt*2.75)/dt
			s.update(dt,dir,true)
			for i in 5:
				if not s.nav.clear(1,before[i],s.people[i].p):valid=false
				moved[i]+=before[i].distance_to(s.people[i].p)
			if s.actor().p==before[0] or s.actor().p.distance_to(dest)<.001:break
		if Tent.covers(dest):check(s.actor().p.y>Tent.BLOCK[3],"正面不能穿过")
		else:check(s.actor().p.distance_to(dest)<.01,"绕行转角 "+str(dest))
	for frame in 120:
		var before:Array=s.people.map(func(a):return a.p)
		s.update(dt,Vector2.ZERO,true)
		for i in 5:
			if not s.nav.clear(1,before[i],s.people[i].p):valid=false
		if s.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	print("FOLLOW dt=",dt," distance=",moved," finish=",s.people.map(func(a):return a.p))
	check(valid,"跟队逐段通行")
	for i in 5:
		check(moved[i]>6. and s.people[i].tasks.is_empty() and s.people[i].p.distance_to(s.actor().p)<4.7,"跟上队伍 "+str(i))
		check(s.nav.clear(1,s.actor().p,s.people[i].p),"停步后队尾与主角之间无帐篷遮挡 "+str(dt)+" "+str(i))

func reload_into(copy,phase:String)->void:
	if not check(s.save_at(SLOT) and copy.read_at(SLOT),"写盘并重读 "+phase):return
	var other=copy.days.games.tent
	check(other.phase==phase and other.inside==t.inside and other.outside==t.outside and other.sleeping==t.sleeping and other.page==t.page and other.cushion==t.cushion and is_equal_approx(other.elapsed,t.elapsed),"恢复动作 "+phase)
	check(copy.teams==s.teams and copy.selected==s.selected and not copy.nav.allows(1,Tent.CENTER),"恢复队伍和占地 "+phase)
	for i in 5:check(copy.people[i].zone==s.people[i].zone and copy.people[i].p.distance_to(s.people[i].p)<.001,"还原落脚 "+str(i))

func run()->void:
	setup()
	var off:ConfigFile=s.snapshot()
	walk()
	var center:Vector2=Tent.CENTER
	var north:=Vector2(5.2,1.2)
	check(s.nav.clear(1,north,Tent.DOOR),"搭前可直行")
	check(not t.pitch(s),"不能跳过预览")
	var bag:Dictionary=s.bag.dump(true).duplicate(true)
	var furniture:Dictionary=s.days.furniture.save()
	var teams:Array=s.teams.duplicate(true)
	t.preview=true
	check(s.queue(4,1,center,"去窗边") and not t.pitch(s),"保护行程目标")
	s.clear(4)
	var prior:Vector2=s.people[4].p
	s.people[4].p=center
	check(not t.pitch(s),"有人不能搭")
	s.people[4].p=prior
	s.select(1)
	check(not t.preview,"换人取消预览")
	s.select(0)
	t.preview=true
	check(t.pitch(s),"搭建成功")
	check(not t.pitch(s) and not s.nav.allows(1,center) and not s.nav.clear(1,north,Tent.DOOR),"不能重复搭或穿过")
	print("ROUTE ",s.nav.solve(1,Tent.DOOR,north))
	check(not s.queue(0,1,center,"去窗边") and not s.order(1,center,"穿过帐篷"),"拒绝占地内目标")
	manual_path(.06)
	manual_path(.12)
	travel(north,"北窗")
	travel(Vector2(5.6,5.2),"客厅")
	check(not t.start(s,0,false,false) and not t.start(s,5,true,false),"错误搭档")
	var copy:=Sim.new(g.district.get_meta("paths"))
	check(t.start(s,1,false,false),"选搭档")
	g._process(.06)
	reload_into(copy,"walk")
	for i in 50:copy.update(.06,Vector2.ZERO,true)
	check(copy.days.games.tent.phase=="rest","走位中读档仍能抵达")
	wait_phase("enter")
	g._process(.06)
	reload_into(copy,"enter")
	check(not s.save_at("") and t.phase=="enter","存档失败不打断")
	var before:float=t.blend()
	t.leave()
	check(is_equal_approx(before,t.blend()),"半途退回帘口不跳变")
	reload_into(copy,"exit")
	wait_phase("")
	check(t.start(s,1,false,false),"退出后重新进入")
	wait_phase("rest")
	reload_into(copy,"rest")
	check(not s.days.games.start(s) and not t.take_down(s) and not t.action(s,"push"),"帘内互斥")
	check(t.action(s,"turn"),"翻书")
	g._process(.06)
	reload_into(copy,"turn")
	s.pace=0.
	var paused:float=t.elapsed
	for i in 10:g._process(.06)
	check(t.elapsed==paused and not t.action(s,"sleep"),"暂停")
	s.pace=1.
	wait_phase("rest")
	check(t.page==1 and t.action(s,"sleep") and not t.action(s,"turn"),"看书后小睡")
	s.select(2)
	check(not t.active() and t.built() and s.people.all(func(a):return a.tasks.is_empty()),"切人让位")
	s.select(0)
	check(t.start(s,2,true,false),"换搭档留在帘外")
	wait_phase("rest")
	check(t.action(s,"push"),"开始递垫")
	g._process(.06)
	check(s.queue(2,1,Tent.DOOR,"等在帘口") and not t.active() and not t.cushion and s.people[2].tasks.back().label=="等在帘口","递物时新任务保留且不重复结算")
	for i in 3:g._process(.06)
	check(t.start(s,2,true,false),"再次留在帘外")
	wait_phase("rest")
	check(t.action(s,"push"),"重新递垫")
	for i in 7:g._process(.06)
	reload_into(copy,"push")
	for i in 12:copy.update(.06,Vector2.ZERO,true)
	check(copy.days.games.tent.phase=="rest" and copy.days.games.tent.cushion,"重读后继续推垫")
	wait_phase("rest")
	check(t.cushion and not t.action(s,"push") and t.action(s,"sleep"),"不重复推垫，隔布陪睡")
	reload_into(copy,"rest")
	for key in ["day","inside","phase","elapsed","outside"]:
		var cfg:ConfigFile=s.snapshot()
		var data:Dictionary=cfg.get_value("life","days")
		data.games.tent[key]={"day":20260230,"inside":t.outside,"phase":"bad","elapsed":-1.,"outside":4}[key]
		cfg.set_value("life","days",data)
		check(not copy.read_config(cfg) and copy.days.games.tent.sleeping and not copy.nav.allows(1,center),"拒绝坏档且保留原态 "+key)
	var bad:ConfigFile=s.snapshot()
	var people:Array=bad.get_value("life","people").duplicate(true)
	people[4].p=center
	bad.set_value("life","people",people)
	check(not copy.read_config(bad) and copy.days.games.tent.sleeping,"不载入帐篷内脚点")
	for i in 301:s.update(.06,Vector2.ZERO,true)
	check(t.active() and not t.sleeping,"自动醒来")
	t.leave()
	wait_phase("")
	check(t.start(s,1,false,true),"再次进帐篷")
	wait_phase("enter")
	s.update(.06,Vector2.DOWN,true)
	check(not t.active() and s.manual,"移动中断并接管")
	s.update(.06,Vector2.ZERO,true)
	travel(Vector2(5.6,5.2),"返回")
	check(t.start(s,1,false,false),"过夜前阅读")
	wait_phase("rest")
	var tomorrow:int=s.Overnight.tomorrow(s)
	check(s.sleep_together(tomorrow) and not t.active(),"睡到明早打断阅读")
	for i in 1300:
		s.update(.06,Vector2.ZERO,true)
		if not s.is_bedtime():break
	check(t.today(s)==tomorrow and t.built_on<tomorrow and s.people.all(func(a):return a.zone==2 and a.tasks.is_empty()),"跨日全员上楼")
	print("OVERNIGHT ",t.built_on," -> ",t.today(s)," people=",s.people.map(func(a):return [a.zone,a.p]))
	reload_into(copy,"")
	check(s.visit("客厅"),"次日下楼")
	for i in 600:
		s.update(.06,Vector2.ZERO,true)
		if s.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	check(t.take_down(s) and s.nav.allows(1,center) and s.nav.clear(1,north,Tent.DOOR),"拆除后还原通行")
	check(s.teams==teams and s.bag.dump(true)==bag and s.days.furniture.save()==furniture,"队伍、库存、家具保持")
	check(copy.read_config(off) and copy.nav.allows(1,center),"旧档切回")
	finish()

func finish()->void:
	g.free()
	print("TENT checks=",checks," failures=",failures)
	quit(int(failures>0))
