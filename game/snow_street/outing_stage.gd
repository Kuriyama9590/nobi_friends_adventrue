extends RefCounted
## 复用街上的两间店和小屋的五位演员。演出借镜头与衣架，不改队伍的生活坐标。
const Train=preload("res://snow_street/outing_train.gd")
const M=preload("res://snow_street/tale_market.gd")
const P=preload("res://snow_street/tale_presents.gd")
const Talk=preload("res://snow_street/conversation.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const TOYS:=25
var g
var s
var convoy:Node3D
var old:={}
var zone:=-1
var last_color:=-1
var ticket:Node3D
var curtain:Node3D

func start(game)->void:
	g=game
	s=g.tale.stage
	s.clear()
	old={"bg":g.scenery.background_mode,"color":g.scenery.background_color,"clothes":g.art.clothes.duplicate(),
		"outdoor":g.outdoors.visible,"confined":g.confined,"fov":g.camera.fov,"off":Vector2(g.camera.h_offset,g.camera.v_offset),
		"projection":g.camera.projection,"size":g.camera.size,"camera":g.camera.transform}
	g.confined=true
	g.outdoors.hide()
	g.scenery.background_mode=Environment.BG_COLOR
	g.scenery.background_color=Color("563c32")
	g.snow.hide()
	g.glints.hide()
	g.art.ring.hide()
	g.art.rooms.hide()
	g.district.hide()
	for group in [g.art.icons,g.art.bags,g.art.dots,g.art.drops,g.art.brooms]:
		for n in group:n.hide()
	g.art.fill_light(Vector3(.99,.966,.928))
	last_color=-1
	convoy=Node3D.new()
	convoy.name="BorrowedTrain"
	g.add_child(convoy)
	convoy.hide()
	curtain=preload("res://snow_street/outing_velvet.gd").build()
	g.add_child(curtain)
	curtain.hide()
	ticket=Node3D.new()
	g.add_child(ticket)
	ticket.hide()
	# 半张车票有个啃出来的小角，另一半正好够 Nobi 上车。
	for u in 18:
		if u in [3,4,5,6]:continue
		var a:=TAU*u/18.
		g.art.mesh_at(ticket,SphereMesh.new(),Vector3(.055*cos(a),.055*sin(a),0.),Vector3(.052,.052,.034),"dc8b43")
	g.art.mesh_at(ticket,SphereMesh.new(),Vector3.ZERO,Vector3(.131,.131,.038),"f9bf65")
	for p in [Vector2(-.027,.009),Vector2(.017,-.028),Vector2(-.018,-.032)]:
		g.art.mesh_at(ticket,SphereMesh.new(),Vector3(p.x,p.y,.017),Vector3(.016,.016,.012),"9a5232")

func shop(id:int)->void:
	zone=Shops.TAILOR if id==0 else TOYS
	s.clear()
	g.ambience.set_shader_parameter("floor_id",zone)
	g.surface.set_shader_parameter("visitor_zone",zone)
	g.shop_lighting.update(g.art,g.surface,zone,g.sim.minutes,g.dusk)
	g.winter_sun.update(g,zone,g.dusk)
	g.fitting.room.visible=id==0
	g.art.stores.visible=id!=0
	if id!=0:
		g.fitting.reflection.stop()
		var room:Node3D=g.art.stores.get_node("Room25")
		if g.art.current_room!=room:
			if g.art.current_room:g.art.current_room.hide()
			g.art.current_room=room
		room.show()
		g.art.shift.paint_room(g.sim,zone,room)
		if convoy.get_child_count()==0:Train.build(convoy)
	convoy.visible=id!=0

func finish()->void:
	s.clear()
	convoy.hide()
	convoy.queue_free()
	ticket.hide()
	ticket.queue_free()
	curtain.hide()
	curtain.queue_free()
	g.fitting.reflection.stop()
	g.confined=old.confined
	g.scenery.background_mode=old.bg
	g.scenery.background_color=old.color
	g.outdoors.visible=old.outdoor
	g.camera.projection=old.projection
	g.camera.fov=old.fov
	g.camera.size=old.size
	g.camera.h_offset=old.off.x
	g.camera.v_offset=old.off.y
	g.camera.transform=old.camera
	g.ambience.set_shader_parameter("floor_id",g.sim.actor().zone)
	g.surface.set_shader_parameter("visitor_zone",g.sim.actor().zone)
	for i in 5:
		if old.clothes[i]>=0:g.art.wear(i,old.clothes[i])
	g.tracked=Vector3.INF
	zone=-1
	old={}

func paint(play,dt:float)->void:
	s.props.clear()
	s.marked.clear()
	s.targets.clear()
	s.age=play.age
	s.t=0. if g.ui.motion_off else play.elapsed
	s.line=play.line
	s.speaker=play.voice[0]
	s.hot=""
	s.low=g.ui.motion_off
	s.current="outing"
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	ticket.hide()
	curtain.hide()
	if play.scene==0:_mirror(play)
	else:_rails(play)
	for i in 5:
		if i in s.marked:continue
		g.art.models[i].hide()
		g.art.shadows[i].hide()
	g.art.fill_light(Vector3(.99,.966,.928))
	s.camera("outing"+str(play.scene)+s.line_color,dt)
	if play.scene==0:
		g.fitting.cutaway(g.camera.position)
		g.fitting.lighting()
		g.fitting.reflection.sync(g.camera,true)
	else:g.art.show_shop_walls(g.camera.position,zone)

func _mirror(play)->void:
	var n:int=play.line
	var first:int=0 if play.note.outfit==0 else 2
	var who:int=s.speaker
	var new_look:bool=n in [5,7]
	var model:int=first if n<7 else 2-first
	var reveal:=M._step(s,.12,.94) if new_look else 1.
	var hop:=.0 if s.low or not new_look else .034*sin(PI*reveal)
	var admire:=M._beat(s,.15,.7,1.24,2.12)
	var wait:=M._beat(s,.47,1.1,1.82,2.49)
	var snug:=M._step(s,.04,1.15) if n==12 else .0
	s.base=Vector3(3.38,.067,2.446)
	if new_look and reveal<1.:
		var dir:=1. if model==2 else -1.
		curtain.show()
		curtain.position=s.base+Vector3(dir*(.577+.918*reveal),.021,.637+.05*sin(reveal*PI))
		curtain.scale.x=(1.-.43*reveal)*dir
		curtain.rotation.y=dir*.136*sin(PI*reveal)
	s.line_color="velvet"
	s.aim_at(s.base+Vector3(-.084,1.125,2.87),s.base+Vector3(0.,.51,.041),36.7)
	if n in [5,6,7,8]:
		var side:=1. if model==2 else -1.
		s.line_color="trying"+str(model)
		s.aim_at(s.base+Vector3(-side*.079,1.038,2.34),s.base+Vector3(.142*side,.534,.043),37.6)
	for i in [0,2]:
		var pos:=1. if i==2 else -1.
		var behind:bool=n in [0,1,2,3] and i==0
		var changed:bool=n>=7 or n>=5 and i==first
		var posing:bool=new_look and i==model
		var reveal_turn:=reveal if posing else 1.
		var step:=admire if who==i else wait
		var center:=.466 if n<5 else .493
		var at:=pos*(center+.217*(1.-reveal_turn)-.073*snug)
		var depth:=(-.11 if behind else .0)+(-.081 if i==2 else .058)*snug+(.093 if model==i and changed and n<9 else .0)-.28*(1.-reveal_turn)
		var look:float=-pos*(.604+.137*step)
		if n==1 and i==2:look=-.917
		if n==3 and i==0:look=.154
		if n in [5,6,7,8] and i==model:look=-pos*(.197+.191*wait+1.06*(1.-reveal_turn))
		var face:="beam" if who!=i and step>.63 else "smile"
		if n in [3,6,8,11] and i==who:face="wink" if n in [3,11] else "wow"
		if n==12:face="beam"
		g.art.wear(i,10 if changed else 12)
		var m:=M._player(s,i,at,depth,look,face,.062-.074*step+(.131*admire if changed and n in [6,8,9] else 0.),pos*.035*step,-pos*.123*wait,"",hop if posing else 0.)
		var inside:=-1 if i==2 else 1
		if n==12:
			var hand:Node3D=m.parts.right_hand if inside==1 else m.parts.left_hand
			var target:Vector3=s.base+Vector3(pos*.055,.234,.188)
			var start:=hand.global_position
			var clasp:=M._step(s,.24,.98)
			hand.global_position=start.lerp(target,clasp)+Vector3.UP*.046*sin(PI*clasp)
		elif posing:
			Talk.paw(m,-inside,17.*admire,25.*admire,7.*admire)
			Talk.paw(m,inside,13.*admire,27.*admire,7.*admire)
		else:
			var reach:=step if i==who or n in [1,5,7,11] else step*.34
			Talk.paw(m,inside,17.*reach,33.*reach,24.*reach)
			if i==2 and n in [8,9,10]:Talk.paw(m,1,-7.*wait,31.*wait,25.*wait)

func _rails(play)->void:
	var n:int=play.line
	var group:bool=play.scene==2
	var tail:bool=group and n>=2
	var seen:bool=group and n>=3
	var boarding:bool=not group and n==6
	var aboard:bool=group or n>=6
	var c:int=play.note.car
	if c!=last_color:
		Train.paint_last(convoy,c==1)
		last_color=c
	var tap:=M._beat(s,.12,.64,1.03,1.83)
	var look:=M._beat(s,.38,.98,1.58,2.27)
	var join:=M._step(s,.08,.86)
	var roll:=.0
	if group:
		roll=-.192 if n==0 else -.192-.065*join if n==1 else -.257
		if n==2:roll-=.027*sin(TAU*join)
		if n>=3:roll-=.075*(join if n==3 else 1.)
	else:
		if n==5:roll=-.068*M._step(s,.9,1.6)
		if n==6:roll=-.068-.328*join
		if n==7:roll=-.396+.204*join
		if n==8:roll=-.192
	# 车轨旁原有的长展柜在人物身后，活动车放在面前的空地上。
	s.base=Vector3(5.98,.066,5.797)
	convoy.position=s.base+Vector3(roll,.002,.41)
	for k in 5:
		var car:Node3D=convoy.get_child(k)
		var connect:=1. if group or n>k else join if n==k else .0
		if k==4:connect=1. if n>5 or group else join if n==5 else .0
		car.visible=k==0 or connect>.0
		car.position=Vector3(.58*(k-2)+.791*(1.-connect),.0,.0)
	Train.travel(convoy,roll)
	if not group and n in [1,2,3,5] and join<1.:
		var moving_car:Node=convoy.get_child(mini(n,4))
		Train.travel(moving_car,roll+.791*(1.-join))
	var wide:=group and (n<=2 or n>=6)
	var focus:=-.027 if wide else .0 if tail else -.22 if n<=2 else .026
	s.line_color="all" if wide else "seat" if tail else "wheels"
	s.aim_at(s.base+Vector3(.08+focus,1.497 if wide else 1.08 if tail else 1.377,4.046 if wide else 2.965 if tail else 3.353),s.base+Vector3(focus,.416,.175),39.)
	var moving:=M._beat(s,.0,.39,.79,1.46)
	for i in [1,3]:
		var left:bool=i==1
		var speaks:bool=i==s.speaker
		var point:=tap if speaks else look*.45
		var x:float=((-.533 if wide else -.773) if left else (.159 if wide else .014)) if group else (-.527 if left else .445)
		if not group and n>=6:
			x-=(.157 if left else .353)*(join if boarding else 1.)
		var z:float=-.19 if wide else -.127
		var yaw:=.592 if left else -.682
		var face:="smile" if not speaks else "grin"
		if n in [3,5] and not speaks:face="beam"
		if tail:yaw=.77 if left else .632
		if seen and n in [3,4]:face="wow" if not speaks else "smile"
		if not group and n in [2,5,6]:x+=(-.095 if left else .053)*moving
		g.art.wear(i,12)
		var m:=M._player(s,i,x,z,yaw,face,.201-.122*look,.031*point,.161*point*(1 if left else -1))
		var side:=1 if left else -1
		var push:bool=not group and (left and n in [1,3] or not left and n in [2,5,6])
		if push:
			var dest:=m.to_global(Vector3(32.*side,29.,43.))
			P._ik1(s,i,side,dest.lerp(m.to_global(Vector3(18.*side,24.,52.)),moving))
		else:Talk.paw(m,side,13.*point,31.*point,28.*point)
	if wide:
		for i in [0,2]:
			var sign_x:=1. if i==2 else -1.
			var x:=1.462 if i==2 else -1.447
			g.art.wear(i,10)
			var visitor:=M._player(s,i,x,-.164,-sign_x*.891,"grin" if i==s.speaker else "smile",.116-.061*look,sign_x*.03,-sign_x*.137*tap)
			Talk.paw(visitor,-int(sign_x),11.*tap,35.*tap,22.*tap)
	if aboard:
		var seat:Node3D=convoy.get_child(4)
		var at:Vector3=seat.global_position-s.base
		# 先让观众看见 Yesbi 从车尾爬上去，等同伴听见动静，才坐直亮票。
		var hop:=M._step(s,.0,.84) if boarding else 1.
		var sit:=M._step(s,.03,.57) if group and n==3 else 1. if seen else 0.
		var y:=(.093+.041*sit)*hop+.196*sin(PI*hop)
		at.x+=.661*(1.-hop)
		at.z-=.16*(1.-hop)
		g.art.wear(4,12)
		var yes:=M._player(s,4,at.x,at.z,-.319-.384*(1.-sit),"wow" if n==3 and tap>.5 else "smile",-.085*look,-.064*tap,-.159*look,"",y)
		if seen and n in [4,5,6]:
			P._ik1(s,4,-1,yes.to_global(Vector3(-33.,-8.,46.)))
			ticket.show()
			ticket.position=P._paw(yes,-1)+Vector3(-.055,-.019,.049)
			ticket.rotation=Vector3(-.08,-.13,-.204+.18*tap)
		Talk.paw(yes,1,28.*tap,25.*tap,13.*tap)
