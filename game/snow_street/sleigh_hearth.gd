extends RefCounted
## 从一楼壁炉取出昨夜的绿盒。开过的雪景球留在松枝后面，回家还能再摇。
const Globe=preload("res://snow_street/sleigh_globe.gd")
const Gift=preload("res://snow_street/sleigh_box.gd")
const Shop=preload("res://snow_street/fitting_room.gd")
const Actors=preload("res://snow_street/tale_presents.gd")
const SHELF:=Vector3(10.966,2.279,6.69)
const GRATE:=Vector3(10.904,.914,6.686)
const CARPET:=Vector3(9.779,.486,6.697)
const NEAR:=Vector2(10.05,6.69)
const FRONT:=-PI*.5
var box:Globe
var setting:Node3D
var drift:Node3D
var near:=false
var spin:=-1.
var stood:=Vector2.ZERO
var watcher:=-1
var first_spin:=-1.
const Snow=preload("res://snow_street/snow_wishes.gd")

func install(g)->void:
	box=Globe.new()
	g.add_child(box)
	box.name="TheSleighInTheGlobe"
	box.build()
	setting=Gift.at(g.art.rooms,"ChristmasHearth")
	var b=Shop.Builder.new({})
	# 熄火的炉子里垫着一层随礼物落进来的雪。取出来后，砖缝里还留着几粒。
	b.box(Vector3(11.018,.803,6.69),Vector3(.558,.205,1.1),"51403c")
	b.ball(Vector3(10.961,.87,6.69),Vector3(.647,.115,1.074),"e9edf3")
	for i in 9:
		b.ball(Vector3(10.746,.869+.009*sin(i*3.26),6.231+.114*i),Vector3(.183,.083,.15),"f2f5ff","solid",true)
		b.ball(Vector3(10.678,.674,6.215+.116*i),Vector3(.044,.023,.079),"eaf4ff","solid",true)
	drift=Gift.at(setting,"Drift")
	b.finish(drift,Shop._make_mats(.95),[])
	b=Shop.Builder.new({})
	# 小小的针织圆垫让翻下来的四片包装纸有落脚的地方。
	for layer in [[.466,1.72,"a33a31"],[.47,1.626,"edd29c"],[.474,1.529,"1b5751"],[.478,1.176,"28635b"]]:
		b.cyl(Vector3(CARPET.x,layer[0],CARPET.z),Vector3(layer[1],.012,layer[1]),layer[2],1.,Basis.IDENTITY,"solid",56)
	for i in 24:
		var a:=TAU*i/24.
		var trim:=CARPET+Vector3(cos(a),-.006,sin(a))*.657
		b.ball(trim,Vector3(.058,.009,.025),"efd18b","solid",true,Basis(Vector3.UP,-a+.58))
	b.finish(setting,Shop._make_mats(.95),[])

func sync(g,dt:float)->void:
	near=false
	if setting:setting.hide()
	if box:box.hide()
	var sim=g.sim
	var st=sim.days.tale
	if st.key!="hearth" or st.line<4:first_spin=-1.
	var player:Dictionary=sim.actor()
	var away:bool=st.key=="hearth" and st.away
	if player.zone!=1 or g.fitting.active or g.eve.active or (not away and st.ORDER.find(st.key)<=st.ORDER.find("hearth")):
		spin=-1.
		return
	if not box:install(g)
	box.scarf_color(Snow.memory(sim))
	# 中途去逛逛，礼物留在当时的状态。回到故事仍在原来的那一步。
	var cue:String=sim.done.get("tale_cue","")
	var inside:bool=away and st.line==0 and cue!="hearth:0"
	var wrapped:bool=away and (st.line<2 or (st.line==2 and cue!="hearth:2"))
	box.show()
	box.position=GRATE if inside else SHELF
	box.rotation=Vector3(0.,FRONT,0.)
	box.scale=Vector3.ONE*(.82 if wrapped else .985)
	if wrapped:
		if inside:
			setting.show()
			drift.show()
		box.show_gift(0.,-1.,true)
		return
	var free:bool=not g.tale.guiding() and player.busy=="" and player.tasks.is_empty() and not g.snapping and sim.story<=0. and not sim.days.night.playing()
	var discovered:bool=not away or st.line>4 or (st.line==4 and cue=="hearth:4")
	near=free and discovered and player.p.distance_to(NEAR)<.83
	if spin>=0.:
		if not near or player.p.distance_to(stood)>.105 or sim.selected!=watcher or g.ui.page!="" or g.ui.expanded or g.confirming_save():
			spin=-1.
		elif sim.pace>0.:
			spin+=dt
			if spin>10.:spin=-1.
	box.display_only(spin,g.ui.motion_off)
	if spin>=0.:look_closer(g)

func look_closer(g)->void:
	# 普通跟随镜头每帧都会先更新。只在驻足看球时覆盖它，迈步就能回到原视角。
	var cam:Camera3D=g.camera
	var aspect:float=g.get_viewport().get_visible_rect().size.aspect()
	var focus:=SHELF+Vector3(0.,.26,0.)
	var reach:=.946 if g.ui.motion_off else 1.13-.215*smoothstep(.15,3.4,spin)
	cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	cam.h_offset=0.
	cam.v_offset=0.
	cam.position=focus+Vector3(-reach,.146,.031)*maxf(1.,1.14/aspect)
	cam.look_at(focus-Vector3.UP*.018)
	cam.fov=36.

func shake(g)->void:
	if spin>=0.:
		spin=-1.
		return
	watcher=g.sim.selected
	stood=g.sim.actor().p
	spin=0.
	if g.eve.audio:g.tale.sleigh.bells.play("chink")

func pose(s,dt:float)->void:
	s.set_meta("mp_frame_id",int(s.get_meta("mp_frame_id",0))+1)
	if not box:install(s.game)
	box.scarf_color(Snow.memory(s.game.sim))
	setting.show()
	box.show()
	s.perform=true
	s.base=CARPET
	var l:int=s.line
	var pending:bool=s.hot!=""
	var take:=0. if l==0 and pending else (smoothstep(.0,1.41,s.age) if l==0 and not s.low else 1.)
	var open:=0. if l<2 or (l==2 and pending) else (smoothstep(.0,1.21,s.age) if l==2 and not s.low else 1.)
	# 翻页速度由玩家决定，雪橇在球里的航线有自己的时钟。读档才按台词恢复进度。
	if l<=4:
		first_spin=s.age if l==4 and not pending else -1.
	elif l==6:
		# 第二次从树梢飞过，等 Yesbi 招呼大家再蹲下来看，手动翻页也能赶上。
		first_spin=minf(10.,6.+s.age)
	elif first_spin<0.:
		first_spin=[3.35,5.83,8.19][mini(2,l-5)]+s.age
	elif s.sim.pace>0.:
		first_spin=minf(10.,first_spin+dt)
	drift.visible=l<2 or open<.96
	box.position=GRATE.lerp(CARPET,take)+Vector3.UP*.147*sin(take*PI)
	box.scale=Vector3.ONE*lerpf(.82,1.04,take)
	box.rotation=Vector3(0.,FRONT+.047*(1.-take),.078*sin(take*PI))
	box.show_gift(open,first_spin,s.low)
	var focus:=box.position+Vector3.UP*lerpf(.279,(Globe.GLOBE_Y_OPEN+Globe.SPHERE_C.y)*box.scale.y,open)
	s.targets.append(focus)
	s.targets.append(box.bow.global_position)
	s.targets.append(box.globe.global_position+Vector3.UP*.183)
	if l==1:
		wipe(s)
		return
	if l==0:
		# Yesbi 从左边托住纸盒，Bibi 在另一边帮他拿稳。
		Actors._actor_g(s,4,box.position.x-.321+.275*take,6.124,-.684,"beam" if take>.9 else "smile",{},.042)
		Actors._actor_g(s,2,box.position.x-.51+.665*take,7.436,-2.282,"smile",{},.137)
		if take>.01 and take<.98:
			Actors._ik1(s,4,1,box.position+Vector3(-.07,.11,-.233))
			Actors._ik1(s,2,-1,box.position+Vector3(.016,.226,.247))
		s.line_color="炉口"
		s.aim_at(focus+Vector3(-2.836+.097*take,.596+.250*take,.131),focus+Vector3.UP*(-.055+.210*take),38.)
		return
	# 看球时把镜头落到 Yesbi 的高度。解开纸带、掀盖、摇动分别有自己的停顿。
	if l in [2,3,4,6]:
		if l==2:
			Actors._actor_g(s,1,9.944,7.527,-2.353,"smile",{},.181)
			Actors._actor_g(s,3,9.968,5.911,-.677,"beam",{},.172)
			if open<.6:
				Actors._ik1(s,1,-1,box.bow.global_position+Vector3(.066,.057,.132))
		if l==4:
			Actors._actor_g(s,0,9.906,6.02,-.586,"smile",{},.144)
			if pending or s.age<.57:
				Actors._ik1(s,0,1,focus+Vector3(.04,.01,-.24))
		if l==3:
			# Yesbi 找到小小的自己。镜头压到前排眼睛的高度，后面仍能看到笑起来的雪人。
			s.line_color="球里的我们"
			var spot:=focus+Vector3(-.05,-.026,0.)
			s.aim_at(spot+Vector3(-.687,.127,.003),spot,35.)
			return
		s.line_color="金结" if l==2 else "玻璃球"
		var zoom:=1.-smoothstep(.14,1.94,s.age) if l==2 and not s.low else 0.
		if l==2 and pending:zoom=1.
		var eye:=Vector3(-1.149-.96*zoom,.239+.487*zoom,.074)
		s.aim_at(focus+eye,focus+Vector3.UP*.003,37.)
		return
	Actors._actor_g(s,4,9.651,7.199,-2.41,"beam",{},.091)
	Actors._actor_g(s,3,9.82,5.889,-.789,"smile" if l==5 else "beam",{},.16,.09)
	Actors._actor_g(s,0,10.371,6.336,-1.326,"beam",{},.181)
	Actors._actor_g(s,1,10.316,7.12,-1.828,"smile",{},.153)
	Actors._actor_g(s,2,10.049,7.939,-2.23,"smile",{},.169)
	if l==7:
		var packet:Node3D=s.props.item(s.art,"bundle","hearth_bundle")
		packet.position=Vector3(10.118,.588,6.004)
		packet.rotation=Vector3(-1.53,FRONT+.54,0.)
		s.targets.append(packet.position)
	s.line_color="围看"
	s.aim_at(CARPET+Vector3(-2.737,1.126,.126),CARPET+Vector3(.161,.572,.085),40.)

# Bibi 把手绢搭在 Yesbi 伸过来的那只小手上。
func wipe(s)->void:
	var reach:=1. if s.low else smoothstep(.06,.81,s.age)
	var dab:=0. if s.low else sin(s.age*9.2)*smoothstep(.69,.97,s.age)*(1.-smoothstep(1.96,2.39,s.age))
	var b:=Actors._actor_g(s,2,9.601,5.854,-.79,"smile",{},.205+.013*dab,.045)
	var y:=Actors._actor_g(s,4,9.225,6.374,-2.313,"beam" if reach>.96 else "smile",{},-.09)
	var point:=Vector3(9.23,.763,6.176)
	var hand:=Actors._inner_hand_side(y,point)
	Actors._ik1(s,4,hand,point)
	point=Actors._paw(y,hand)+Vector3(-.016,.025,.006)
	var hand_b:=Actors._inner_hand_side(b,point)
	var pass_to:=point+Vector3(.067,.041,-.037)+Vector3(.062,.092,-.14)*(1.-reach)+Vector3(0.,.012,.016)*dab
	Actors._ik1(s,2,hand_b,pass_to)
	var cloth:Node3D=s.props.item(s.art,"handkerchief","wipe")
	cloth.position=Actors._paw(b,hand_b)+Vector3(-.062,-.041,.079)
	cloth.scale.x=1.24
	cloth.rotation=Vector3(.15,FRONT+.285,-.31+.124*dab)
	s.targets.append(cloth.position)
	s.line_color="擦擦手"
	s.aim_at(Vector3(7.822,1.771,5.859),Vector3(9.49,.948,6.165),41.)
