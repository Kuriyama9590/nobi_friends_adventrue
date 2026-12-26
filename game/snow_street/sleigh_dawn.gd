extends RefCounted
## 同一只木盒用在晨起和自由活动。挨着床边的小地毯就能够到。
const Bed=preload("res://snow_street/bed_frame.gd")
const Gift=preload("res://snow_street/sleigh_box.gd")
const Shop=preload("res://snow_street/fitting_room.gd")
const Poses=preload("res://snow_street/tale_presents.gd")
const SILL:=Vector3(6.24,5.25,1.408)
const PILLOW:=Vector3(6.,4.608,3.229)
const QUILT_TOP:=Vector3(6.,4.634,3.229) # 木盒放在被面隆起处，角色仍各自按床面定位。
const RUG:=Vector2(6.,4.88)
var g
var present:Gift
var hearth:=preload("res://snow_street/sleigh_hearth.gd").new()
var ledge:Node3D
var music_time:=-1.
var again:=false
var near:=false

func install(game)->void:
	g=game
	present=Gift.new()
	g.add_child(present)
	present.name="TheFifthWindow"
	present.build()
	ledge=Gift.at(g.art.rooms,"AdventSill")
	ledge.position=SILL
	var b=Shop.Builder.new({})
	b.box(Vector3(0,-.04,-.02),Vector3(1.69,.073,.534),"895037")
	b.box(Vector3(0,-.016,-.02),Vector3(1.72,.032,.55),"d69b63")
	b.ball(Vector3(.54,.005,.008),Vector3(.564,.047,.296),"eef3f6")
	# 一前一后两枚分趾蹄印。下缘留一线亮雪，和压实的冷色印底分开。
	for j in 2:
		var step:=Vector3(.453+.171*j,.026,.044-.079*j)
		for side:float in [-1.,1.]:
			var tilt:=Basis(Vector3.UP,-.79+side*.24)
			var toe:=step+Basis(Vector3.UP,-.79)*Vector3(side*.021,0,0)
			b.ball(toe,Vector3(.036,.005,.078),"96aabd","solid",false,tilt)
			b.ball(toe+Vector3(0,.001,-.003),Vector3(.031,.006,.065),"b3c6d2","solid",false,tilt)
	for i in 5:
		Shop._holly(b,Vector3(-.72+.079*i,.026,-.032+i*.023),.71,Basis(Vector3.RIGHT,-.87)*Basis(Vector3.BACK,.56))
	b.finish(ledge,Shop._make_mats(.78),[])

func hide()->void:
	if present:present.hide()
	if ledge:ledge.hide()
	near=false

func sync(game,dt:float)->void:
	hearth.sync(game,dt)
	if hearth.near:
		hide()
		g=game
		near=true
		return
	near=false
	var a:Dictionary=game.sim.actor()
	var st=game.sim.days.tale
	if a.zone!=2 or game.eve.active or game.fitting.active or st.key=="morning" and game.tale.guiding() and st.line>=9:
		hide()
		return
	var opened:bool=game.sim.done.get("tale_melody",false)
	var wrapped:bool=game.sim.done.get("tale_visit",false) and st.key=="morning"
	if not opened and not wrapped:
		hide()
		return
	if not present:install(game)
	ledge.show()
	present.show()
	present.position=SILL
	present.rotation.y=-.24
	present.scale=Vector3.ONE*.84
	near=opened and not game.tale.guiding() and a.busy=="" and a.tasks.is_empty() and a.p.distance_to(RUG)<.88 and not game.snapping and game.sim.story<=0. and not game.sim.days.night.playing()
	if again and game.sim.pace>0.:
		var prev:=music_time
		music_time+=dt
		if prev<1.93 and music_time>=1.93 and game.eve.audio:game.tale.sleigh.bells.play("fifth")
		if music_time>=5.75:again=false
	present.show_box(1. if opened else 0.,music_time if again else 4.,maxf(0.,music_time-1.93) if again else 4.,game.ui.motion_off)

func ring()->void:
	if not near:return
	if hearth.near:
		hearth.shake(g)
		return
	again=true
	music_time=0.
	if g.eve.audio:g.tale.sleigh.bells.play("first")
	g.sim.say("听到了吗？最后那一下，是最小的窗户。")

func show_gift(s)->void:
	if not present:install(s.game)
	near=false
	s.perform=true
	s.base=PILLOW
	var ln:int=s.line
	var age:float=s.age
	var wait:bool=s.hot!=""
	ledge.show()
	present.show()
	# 开帘后给窗台一个停顿。切到床前时两只已经接住盒子，一起放下。
	var on_sill:bool=ln==9 and (wait or not s.low and age<.92)
	var settling:bool=ln==9 and not on_sill
	var lift:=.082*(1.-smoothstep(.92,1.56,age)) if settling and not s.low else .0
	var opened:=0. if ln<11 or ln==11 and wait else (smoothstep(.0,1.04,age) if ln==11 and not s.low else 1.)
	var wind:=0. if ln<13 or ln==13 and wait else (age if ln==13 and not s.low else 3.)
	var last:=0. if ln<16 or ln==16 and wait else (age if ln==16 and not s.low else (1.13 if s.low and ln<=17 else 4.))
	present.position=SILL if on_sill else QUILT_TOP+Vector3.UP*lift
	present.rotation.y=-.24 if on_sill else .064
	present.scale=Vector3.ONE*(.84 if on_sill else 1.12)
	present.show_box(opened,wind,last,s.low)
	var box:Vector3=present.position
	var focus:=box+Vector3.UP*.238
	s.targets.append(focus)
	s.targets.append(box+Vector3(-.135,.491,0))
	s.targets.append(box+Vector3(.104,.136,.156))
	if on_sill:
		s.line_color="发现"
		s.aim_at(focus+Vector3(-.38,.37,1.58),focus+Vector3(.094,.042,0.),38.)
		return
	if ln==10 and (s.low or age<1.42):
		s.line_color="蹄印"
		var tracks:=SILL+Vector3(.54,.035,.01)
		s.aim_at(tracks+Vector3(-.11,.59,.68),tracks,35.)
		return
	# 踩着自家的被子围过来，手和耳朵给发条留出地方。
	s.actor(1,-.681 if settling else -.75,.214 if settling else -.45,.39 if settling else .73,"","smile")
	s.actor(0,-1.64,-.14,.81,"","beam" if ln>=16 else "smile")
	s.actor(3,1.43,-.33,-.91,"","beam" if ln in [9,13] else "smile",-1 if ln==13 else 0)
	s.actor(2,.24,-.94,-.15,"","smile")
	var reaching:bool=ln in [15,16] and (wait or age<1.39)
	var off:=.09 if reaching else .0
	var small_z:=.179 if settling else .099 if ln>10 else -.12
	var small_yaw:=-.34 if settling else -.67 if ln>=13 and ln<17 else -.58
	s.actor(4,.549 if settling else .57-off,small_z,small_yaw,"","beam" if ln==16 and not wait else "smile",1 if reaching else 0)
	for i in 5:Bed.plant(s,i)
	if settling:
		Poses._ik1(s,1,1,present.to_global(Vector3(-.332,.184,.155)),"smile")
		Poses._ik1(s,4,-1,present.to_global(Vector3(.326,.136,.153)),"smile")
	if ln>=11 and ln not in [12,14,17,18]:
		for i in [0,1,2,3]:
			s.art.models[i].hide()
			s.art.shadows[i].hide()
	if ln in [9,10,12,14,17,18]:
		s.line_color="猜是谁"
		s.aim_at(PILLOW+Vector3(-.16,1.86,4.03),PILLOW+Vector3(-.143,.51,-.32),38.)
	elif ln==11 or ln==13:
		s.line_color="金星"
		s.aim_at(focus+Vector3(.018,.43,1.64),focus+Vector3(.105,.114,.0),35.)
	else:
		s.line_color="第五扇窗"
		s.aim_at(focus+Vector3(.036,.295,1.52),focus+Vector3(.161,.157 if last>0. else .023,.057),36.)
