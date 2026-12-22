extends Node3D
## 角色直接使用立体样角的头模、关节、服装和身高比。
const Cuddle=preload("res://nobi_study/rabbit_cuddle.gd")
const Bath=preload("res://snow_street/bath_motion.gd")
var wake:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
var drops:=[]
const Rabbit=preload("res://nobi_study/nobi.gd")
const Carrot=preload("res://nobi_study/yesbi.gd")
const Wardrobe=preload("res://nobi_study/wardrobe.gd")
const Sim=preload("res://snow_street/life_state.gd")
const RATIO=[1.,1.,1.,.75,.58]
const OUTFITS=["原造型","圣诞礼服","小驯鹿","森林精灵","雪地漫步","炉边冬日","双耳圣诞帽","莓果来信","薄荷松林","姜饼派对"]
const COLORS=["ffb7bb","86c9f1","ffd090","d6c0ff","a5d884"]
var bridge:=preload("res://snow_street/bridge_lights.gd").new()
var supper:=preload("res://snow_street/supper_motion.gd").new()
var decor:=preload("res://snow_street/winter_decor.gd").new()
var wardrobe:=Wardrobe.new()
var models:Array=[]
var clothes:=[-1,-1,-1,-1,-1]
var marks:Array=[]
var shadows:Array=[]
var ring:MeshInstance3D
var water:MeshInstance3D
var lights:Array=[]
var crumbs:Array=[]
var icons:Array=[]
var brooms:Array=[]
var bags:Array=[]
var sim:Sim
var rooms:Node3D
var dots:Array=[]
var district:Node3D
var stores:Node3D
var current_room:Node3D
var inside:=false
var preview:=-1
var visitors:={}
var hearth_seat:=-1
var plaza_pose:=-1
var mats:={}
var unit:=SphereMesh.new()

func mesh_at(root:Node3D,mesh:Mesh,p:Vector3,scale_by:Vector3,hex:String)->MeshInstance3D:
	var m:=MeshInstance3D.new()
	m.mesh=mesh
	if not mats.has(hex):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(hex)
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		if hex.length()==8:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mats[hex]=mat
	m.material_override=mats[hex]
	m.position=p
	m.scale=scale_by
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	return m

func ring_at(r:float,color:String)->MeshInstance3D:
	var band:=TorusMesh.new()
	band.inner_radius=r-.025
	band.outer_radius=r+.025
	band.rings=36
	band.ring_segments=6
	return mesh_at(self,band,Vector3.ZERO,Vector3.ONE,color)

func make_tools(i:int)->void:
	var beads:=Node3D.new()
	add_child(beads)
	drops.append(beads)
	for j in 12:mesh_at(beads,unit,Vector3.ZERO,Vector3.ONE*.03,"cfffffd9")
	var broom:=Node3D.new()
	add_child(broom)
	brooms.append(broom)
	mesh_at(broom,BoxMesh.new(),Vector3(0,.47,0),Vector3(.033,.93,.034),"925030")
	for j in 11:
		mesh_at(broom,BoxMesh.new(),Vector3((j-5)*.03,.082,0),Vector3(.026,.16,.079),"f3c275" if j%2 else "e3aa51")
	mesh_at(broom,BoxMesh.new(),Vector3(0,.17,0),Vector3(.38,.06,.10),"ab4841")
	var tote:=Node3D.new()
	add_child(tote)
	bags.append(tote)
	mesh_at(tote,BoxMesh.new(),Vector3.ZERO,Vector3(.17,.21,.22),"c58449")
	mesh_at(tote,BoxMesh.new(),Vector3(0,.09,0),Vector3(.18,.035,.23),"ffe5aa")
	mesh_at(tote,unit,Vector3(0,.101,.04),Vector3(.126,.2,.119),"9cb655")
	var bubble:=Label3D.new()
	bubble.font_size=40
	bubble.pixel_size=.0028
	bubble.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	bubble.modulate=Color("fff5d4")
	bubble.outline_modulate=Color("302337")
	bubble.outline_size=12
	add_child(bubble)
	icons.append(bubble)

func setup(world:Sim,d:Node3D,r:Node3D)->void:
	sim=world
	add_child(meal)
	district=d
	stores=district.get_node("Shops")
	stores.reparent(self)
	for room in stores.get_children():room.hide()
	rooms=r
	windows.setup(rooms,district)
	add_child(decor)
	add_child(supper)
	supper.setup(decor)
	add_child(bridge)
	bridge.setup(decor)
	unit.radial_segments=16
	unit.rings=8
	for i in 5:
		var m:Node3D=Carrot.new() if i==4 else Rabbit.new()
		m.name=Sim.HEROES[i]
		m.hero=Sim.HEROES[i]
		add_child(m)
		m.scale=Vector3.ONE*(1.06/211.)*RATIO[i]
		models.append(m)
		shadows.append(mesh_at(self,unit,Vector3.ZERO,Vector3(.82,.017,.56)*RATIO[i],"39233a66"))
		make_tools(i)
	ring=ring_at(.475,"ffe190")
	for j in 70:dots.append(mesh_at(self,unit,Vector3.ZERO,Vector3.ONE*.092,"ffc457"))
	for j in 14:
		var a:=TAU*j/14.
		crumbs.append(mesh_at(self,unit,Vector3(4.58+.6*sin(a),.558,5.23+.37*cos(a*3.)),Vector3(.072,.028,.063),"be7344"))
	for j in 36:
		var h:=j*.062
		var r0:=1.14-h*.39
		lights.append(mesh_at(self,unit,Vector3(10.38+r0*sin(j*2.4),1.04+h,1.79+r0*cos(j*2.4)),Vector3.ONE*.095,["ffd072","ff7265","fffeda"][j%3]))
	water=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(2.924,1.716) # 内壁净宽 2.904 × 1.696，四周各嵌入 1 厘米
	plane.subdivide_width=42
	plane.subdivide_depth=26
	water.mesh=plane
	water.position=Vector3(18,4.762,2.44)
	var liquid:=ShaderMaterial.new()
	liquid.shader=preload("res://snow_street/spring.gdshader")
	water.material_override=liquid
	add_child(water)

func outfit(i:int,set_id:int)->Array:
	var skirt:=i in [0,2,3]
	match set_id:
		1:return [1,1,0,3 if skirt else 1,5 if skirt else 0]
		2:return [2,2,1,4 if skirt else 2,2]
		3:return [3,3,0,4 if skirt else 2,6 if skirt else 0]
		4:return [4,4,3 if skirt else 1,1,7]
		5:return [5,5 if skirt else 4,0,3 if skirt else 1,7 if skirt else 0]
		6:return [1,1,0,3 if skirt else 1,1]
		7:return [5,6,1,4 if skirt else 2,5]
		8:return [3,4,3,3 if skirt else 1,4]
		9:return [2,1,2,3 if skirt else 2,7]
	return [0,0,0,0,0]

func wear(i:int,index:int)->void:
	if clothes[i]==index:return
	var set_pieces:=outfit(i,index)
	for j in 5:wardrobe.change(models[i],j+1,set_pieces[j])
	clothes[i]=index

func twirl(i:int)->void:
	var m:Node3D=models[i]
	if m.has_meta("change_motion"):
		var old:Tween=m.get_meta("change_motion")
		old.kill()
	var anim:=m.create_tween()
	m.set_meta("change_motion",anim)
	var normal:Vector3=Vector3.ONE*(1.06/211.)*RATIO[i]
	anim.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	anim.tween_property(m,"scale",normal*Vector3(1.03,.96,1.03),.075)
	anim.tween_property(m,"scale",normal*Vector3(.985,1.045,.985),.112)
	anim.tween_property(m,"scale",normal,.165)

func splash(i:int,bath:Dictionary,y:float)->void:
	var beads:Node3D=drops[i]
	beads.visible=bath.hit>.01
	if not beads.visible:return
	var center:Vector3=bath.p
	beads.position=Vector3(center.x,y,center.z)
	var age:float=(bath.phase-2.59 if bath.phase<6. else maxf(0.,(y-center.y)+.15))
	for j in 12:
		var angle:=TAU*j/12.
		var r:=.32+.33*age+.053*sin(34.*j)
		var b:Node3D=beads.get_child(j)
		b.position=Vector3(sin(angle)*r,(.17+.14*sin(j*4.))*bath.hit,cos(angle)*r)
		b.scale=Vector3(.047,.082,.047)*sqrt(bath.hit)
		b.rotation=Vector3(.5,angle,0)

const TO_TABLE:="去窗边坐下"
const AISLE:=[Vector2(10.13,2.79),Vector2(8.87,2.79),Vector2(8.3,6.30),Vector2(10.7,6.30),Vector2(9.5,6.30)]
const STOOLS:=[Vector2(10.13,3.32),Vector2(8.87,3.32),Vector2(8.3,5.38),Vector2(10.7,5.38),Vector2(9.5,5.38)]
var table_zone:=-1
var diners:={}
var meal:=preload("res://snow_street/meal_tray.gd").new()

func ready_to_share(id:int)->bool:
	return diners.has(id) and diners.values().all(func(t):return t>=0.) and meal.since<0.

func serve(item:String)->void:
	meal.set_table(self,item,diners.keys(),sim.time)


func leave_table()->void:
	table_zone=-1
	meal.clear()
	diners.clear()

func update_table(zone:int)->void:
	if table_zone<0:return
	if zone!=table_zone or sim.manual or sim.meeting:
		leave_table()
		return
	if meal.since>=0. and sim.time-meal.since>=5.4:meal.clear()
	for i in diners.keys():
		var a:Dictionary=sim.people[i]
		if a.zone==zone and a.tasks.size()>0:
			if a.tasks.back().label==TO_TABLE:continue
			if diners[i]>=0. and a.tasks.all(func(step):return step.kind=="购物" and step.goal==a.p):continue
		if a.zone!=zone or a.tasks.size()>0 or a.p.distance_to(AISLE[i])>.04:
			diners.erase(i)
			if meal.since>=0.:meal.cups[i].hide()
		elif diners[i]<0.:
			diners[i]=sim.time
			if i==sim.selected:sim.say(["窗边正好能看见飘雪。","这里好暖和呀。","再坐一会儿吧！","这张桌子刚好坐得下。","大家都靠过来一点。"][i]+"    ·    F 一起享用    ·    G 起身")
	if diners.is_empty():leave_table()

func animate(i:int,loc:Vector3)->void:
	var a:Dictionary=sim.people[i]
	var m:Node3D=models[i]
	var zone:int=a.zone
	var bathing:bool=a.busy.begins_with("泡澡")
	var dancing:bool=sim.story>0 and zone==1
	var n:=sim.days.night
	var ending:bool=dancing and n.ending
	var cheek:=Vector4.ZERO
	var frame:Dictionary={}
	var scrubbing:bool=a.busy=="扫地" or "扫净" in a.busy
	var t:=sim.time+i*.43
	var pose:={}
	var wave:=sin(t*6.)
	var cel:="smile"
	var angle:float=a.face
	var task:String=a.busy
	var pitch:=0.
	var roll:=0.
	var center:=loc
	var cooking:bool=task=="烹饪 · 胡萝卜浓汤" and not a.tasks.is_empty()
	var dish:String=a.tasks[0].item if not a.tasks.is_empty() and a.tasks[0].kind=="吃饭" and task!="" else ""
	if dancing and not ending:dish=sim.days.shared
	var sipping:=dish in ["胡萝卜浓汤","热可可","草莓牛奶"]
	var u_food:=clampf((11.-sim.story-i*.19)/9.7,0.,1.) if sim.story>0. else supper.phase(a) if sipping or cooking else 0.
	var drink:=0.
	var sleeping:bool=a.busy=="睡觉"
	if ending:
		var beat:=16.-sim.story
		if i in [0,1]:
			var second:=beat>=8.4
			var clock:=clampf(beat-(8.4 if second else 1.62),0.,4.85)
			var hug:bool=not second or n.closer
			frame=Cuddle.sample(hug,clock)[1-i]
			var blend:=Bath.band(beat,0.,1.46,13.35,15.9)
			center=center.lerp(Vector3(4.98,loc.y,4.94)+frame.pos*(1.06/211.),blend)
			angle=frame.yaw*blend
			pose=frame.pose
			cel=frame.cel
		else:
			var room:=Bath.band(beat,0.,1.48,12.5,15.9)
			if i==3:center.x-=.93*room
			if i==4:center.x+=.39*room
			var bounce:=Bath.band(beat,11.3+i*.27,12.3+i*.27,14.9,15.95)
			cel="beam" if bounce>.04 else "smile"
			angle=lerp_angle(0.,atan2(4.98-loc.x,4.94-loc.z),Bath.band(beat,0.,1.1,11.7,13.))
			center.y+=bounce*.075*absf(sin(beat*6.4))
			pose.right_hand=Transform3D(Basis.IDENTITY,Vector3(4.,bounce*(23.+wave*11.),26.*bounce))
			pose.head=Transform3D(Basis(Vector3.BACK,.1*sin(beat*2.+i)),Vector3.ZERO)
	elif n.playing() and i in n.pair():
		var lead:bool=i==n.card()[0]
		var friend:int=n.card()[1 if lead else 0]
		var delta:Vector3=sim.at(friend)-loc
		var beat:float=n.elapsed-(.0 if lead else .48)
		var lift:=Bath.band(beat,.1,.76,5.71,6.8)
		var echo:=lift*(.66+.34*sin(beat*6.)) if n.answer else 0.
		var turn:=atan2(delta.x,delta.z)
		var view:=n.camera_side(sim)
		var toward:=atan2(view.x,view.z)
		angle=lerp_angle(a.face,lerp_angle(toward,turn,.53),lift)
		var nod:=sin(beat*4.)*lift
		var hop:=absf(sin(beat*4.))*(lift*.092 if n.active in [3,9] else .0)
		if n.active==3:hop+=.14*echo
		if n.active==9 and not lead:hop-=.07*echo
		center.y+=hop
		if n.active in [1,5]:center+=delta.normalized()*(.07*lift+.04*echo)
		pose.head=Transform3D(Basis(Vector3.BACK,(.085*nod+.12*echo)*(-1 if lead else 1)),Vector3.UP*hop*26.)
		pose.right_hand=Transform3D(Basis.IDENTITY,Vector3(8.*nod,(20.+12.*nod)*lift,29.*lift))
		pose.left_hand=Transform3D(Basis.IDENTITY,Vector3(-6.*nod,24.*echo,28.*echo))
		cel="laugh" if echo>0. or n.active in [2,8] else "beam" if beat>2.4 else "smile"
		if n.active==5:cel="sleep" if echo>0. else "shy"
		if n.active in [4,6,7]:pose.right_hand.origin.y+=echo*22.
		if n.active in [2,8] and echo>0.:pose.head.basis=Basis(Vector3.BACK,.27*nod)
		if n.active==0 and lead:pose.right_hand.origin.y+=echo*23.*nod
	elif sleeping:
		center=Vector3(3.+1.5*i,4.66+.17*RATIO[i]+.009*sin(t*2.1),1.948+.762*RATIO[i])
		angle=0.
		cel="sleep"
	elif bathing:
		var action:Dictionary=a.tasks.front() if a.tasks.size() else {}
		var u:float=14.*(1.-a.remaining/maxf(.01,action.get("duration",14.))) if action.size() else 4.
		var slot:int=action.get("seat",i%2 if zone==2 else i)
		var bath:=Bath.sample(loc,u,slot,zone==2,RATIO[i],pose)
		center=bath.p
		angle=bath.rot.y
		pitch=bath.rot.x
		roll=bath.rot.z
		cel=bath.cel
		wake[i]=Vector4(center.x,center.z,bath.wet*(.23+.41*bath.drive)+bath.hit,bath.phase)
		splash(i,bath,4.762 if zone==2 else .506)
	elif "桥头挂雪灯" in task:
		var hang:=supper.phase(a)
		var step:=Bath.band(hang,0.,.37,.77,1.)
		center.z-=1.12*step
		center.y+=Bath.arc(step)*.096+Bath.band(hang,.34,.51,.64,.79)*.255
		angle=PI
		for hand in ["left_hand","right_hand"]:
			pose[hand]=Transform3D(Basis.IDENTITY,Vector3(0,19.*step,34.*step))
		cel="beam" if hang>.67 else "smile"
	elif cooking:
		var up:=Bath.band(u_food,0.,.174,.86,1.)
		var scoop:=Bath.band(u_food,.59,.73,.8,.912)
		var stir:=sin(u_food*20.)
		center=loc.lerp(Vector3(14.18,1.903+.254*(1.-RATIO[i]),4.224),up)
		center.y+=.325*Bath.arc(up)
		angle=-.052+.079*stir
		cel="beam" if scoop>.64 else "smile"
		pose.left_hand=Transform3D(Basis.IDENTITY,Vector3(19.,11.+4.*stir+7.*scoop,111. if i==4 else 36.))
		pose.right_hand=Transform3D(Basis.IDENTITY,Vector3(-18.,sin(u_food*13.)*6.,27.))
		pose.head=Transform3D(Basis(Vector3.RIGHT,.14-.09*scoop)*Basis(Vector3.BACK,.055*stir),Vector3.UP*3.)
	elif sipping:
		drink=supper.pour_pose(pose,u_food,i==4)
		cel="sleep" if drink>.5 else "beam" if u_food>.83 else "smile"
		angle=0.
		if sim.story>0.:
			center.x+=[0.,-.14,.15,-.39,.28][i]*Bath.band(11.-sim.story,0.,.9,9.85,11.)
	elif a.moving:
		var step:float=a.stride*8.4
		for s in [-1.,1.]:
			var key: String="left" if s<0 else "right"
			var swing:float=s*sin(step)
			var lift:=maxf(0.,s*cos(step))
			pose[key+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-swing*.22*lift),Vector3(0,7.*lift,swing*15.))
			pose[key+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(0,absf(swing)*2.,-swing*14.))
		var bob:=Vector3(1.25*sin(step),2.8*pow(cos(step),2.),0)
		for part in ["body","tail","head"]:pose[part]=Transform3D(Basis(Vector3.BACK,.02*sin(step)),bob)
	elif task!="" or dancing:
		cel="beam" if dancing or "合影" in task else "laugh"
		var both:bool=dancing or task=="合影" or task=="击掌"
		pose["right_hand"]=Transform3D(Basis.IDENTITY,Vector3(9*wave,20.+12.*cos(t*6.),35.))
		if both:pose["left_hand"]=Transform3D(Basis.IDENTITY,Vector3(-9*wave,25.-12.*cos(t*6.),35.))
		pose["head"]=Transform3D(Basis(Vector3.BACK,.08*wave),Vector3.UP*2.)
		if task.begins_with("烹饪") or task=="洗碗":angle=PI
		if task=="合影":angle=0.
		if dancing:center.y+=.13*absf(wave)
	elif fmod(t,4.7)<.11:cel="sleep"
	var sweeping:bool=zone==0 and a.p.distance_to(Vector2(6.,57.25))<.62 and ("扫净" in task or sim.days.thanks.get(i,{}).get("end",-1.)>sim.time)
	if sweeping:angle=PI
	if i==plaza_pose and zone==0:
		angle=PI
		cel="beam"
		pose.right_hand=Transform3D(Basis.IDENTITY,Vector3(19.,28.+6.*sin(6.*t),10.))
	var at_table:bool=table_zone==zone and diners.get(i,-1.)>=0.
	if at_table:
		var seat:Vector2=STOOLS[i]
		var u:=smoothstep(0.,.42,sim.time-float(diners[i]))
		center=loc.lerp(Vector3(seat.x,.425,seat.y),u)
		center.y+=.18*sin(u*PI)
		angle=atan2(9.5-seat.x,4.35-seat.y)*.7 if seat.y<4.35 else PI+(seat.x-9.5)*.36
		pitch=.035*sin(t*2.4)
		cel="beam" if sin(t*1.33)>.63 else "smile"
		for side in ["left","right"]:
			pose[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.56),Vector3(0,6,19))
			pose[side+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(0,9.+sin(3.*t),22))
		if meal.since>=0.:
			var bite:=.5-.5*cos((sim.time-meal.since)*3.49+i*.4)
			meal.pose(i,center,angle,RATIO[i],bite)
			pitch=.045-.13*bite
			cel="beam" if bite>.56 else "smile"
			for side in ["left","right"]:
				pose[side+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(0,16.+37.*bite,28))
	if i==hearth_seat and zone==0:
		center=Vector3(6.962,.582,-47.16)
		angle=-1.42
		pitch=.065*sin(t*2.4)
		cel="smile"
		for side in ["left","right"]:
			pose[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.56),Vector3(0,6,19))
			pose[side+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(0,9.+sin(3.*t),22))
	wear(i,0 if bathing or sleeping else preview if preview>=0 and i==sim.selected else a.look)
	m.position=center
	m.rotation=Vector3(-1.41 if sleeping else pitch,angle,roll)
	m.animate(pose,cel,t,a.moving and not bathing and not cooking and not sipping)
	if i<2:
		if not frame.is_empty():
			var head:Transform3D=m.parts.head.transform
			var normal:=Basis(Vector3.UP,-angle)*(Vector3.RIGHT if i==1 else Vector3.LEFT)
			var axis:=head.basis.transposed()*normal
			cheek=Vector4(axis.x,axis.y,axis.z,head.origin.dot(normal)-absf(frame.pos.x)+.3)
		for mat in [m.surface,m.outline]:mat.set_shader_parameter("cheek_plane",cheek)
	if sipping:supper.sip(m,i,u_food,drink,dish,sim.time)
	if cooking:supper.stir(m,u_food,sim.time)
	shadows[i].position=(Vector3(center.x,loc.y,center.z) if ending else loc)+Vector3.UP*.016
	shadows[i].visible=not sleeping and not bathing and i!=hearth_seat and not at_table
	brooms[i].visible=scrubbing
	if scrubbing:brooms[i].position=center+Vector3(.42+.19*wave,.02,-.29 if sweeping else .18)
	bags[i].visible=not dancing and not sleeping and not bathing and not cooking and not sipping and not scrubbing and not sim.bag.items(i).is_empty()
	if i==hearth_seat or at_table:bags[i].hide()
	if bags[i].visible:
		bags[i].position=center+m.basis.x.normalized()*.472*RATIO[i]+Vector3.UP*(.26+.025*wave)*RATIO[i]
		bags[i].rotation.y=angle
		bags[i].scale=Vector3.ONE*RATIO[i]
	icons[i].visible=not sleeping and not bathing and not cooking and not sipping
	icons[i].position=center+Vector3.UP*(1.25*RATIO[i]+.22)
	icons[i].text=sim.current(i) if task!="" or a.waiting else ("◆  "+Sim.HEROES[i] if i==sim.selected else "")
	if i==sim.selected:
		ring.visible=not sleeping and not bathing and not cooking and not sipping and not at_table
		ring.position=loc+Vector3.UP*.038

var hidden_street:Array[Node3D]=[]
var windows:=preload("res://snow_street/window_views.gd").new()

func isolate(zone:int)->void:
	district.visible=zone not in [1,2] and zone<Sim.Plan.Shops.FIRST
	for panel in windows.fronts:panel.visible=zone in [4,5]
	if zone in [4,5] and hidden_street.is_empty():
		for child:Node3D in district.get_children():
			if child.name in ["Hall","Music","HallLid","MusicLid","Stairs","LowerFront","UpperFront"]:continue
			if child.visible:
				hidden_street.append(child)
				child.hide()
	elif zone not in [4,5]:
		for child in hidden_street:child.show()
		hidden_street.clear()

func paint(eye:Vector3,zone:int,dressing:=false)->void:
	inside=zone==1 or zone==2
	supper.reset()
	bridge.paint(sim,zone)
	var stairs:bool=sim.actor().stair>=0
	rooms.visible=inside
	isolate(zone)
	stores.visible=zone>=Sim.Plan.Shops.FIRST
	if stores.visible:
		var room:Node3D=stores.get_node("Room%d"%zone)
		if room!=current_room:
			if current_room:current_room.hide()
			current_room=room
			room.show()
		room.get_node("West").visible=eye.x>.28
		room.get_node("East").visible=eye.x<11.72
		var clerk:=room.get_node_or_null("Clerk") as Node3D
		var work:=room.get_node_or_null("Work") as Node3D
		if clerk and work:
			var opened:bool=sim.open(Sim.Plan.Shops.cashier(zone))
			clerk.visible=opened
			work.visible=opened
			if opened:
				var beat:float=sim.time*(7.7 if zone==28 else 4.1)
				var preparing:bool=sim.people.any(func(guest):return guest.zone==zone and guest.busy.begins_with("购物"))
				var mix_work:=1. if preparing else smoothstep(-.22,.42,sin(sim.time*1.9))
				clerk.position=Vector3(.048*sin(beat*.48),.016*cos(beat),0.)
				var lift:=.035 if zone==28 else (.004 if zone==27 else .015)
				work.position=Vector3(clerk.position.x+.042*sin(beat)*mix_work,lift*(1.+cos(beat))*mix_work,.02*sin(beat*.5)*mix_work)
		room.get_node("Back").visible=eye.z>.29
		room.get_node("Front").visible=eye.z<7.1
	var gaming:=zone in [4,5]
	var upper:bool=zone==5 or (gaming and stairs and sim.at(sim.selected).y>3.)
	district.get_node("MusicLid").visible=not gaming or (upper and eye.y<9.7 and not stairs)
	district.get_node("HallLid").visible=not gaming or (not upper and eye.y<4.7 and not stairs)
	district.get_node("Roof").visible=not gaming
	district.get_node("Shell").visible=not gaming
	district.get_node("Music").visible=not gaming or upper
	district.get_node("Hall").visible=not gaming or not upper
	district.get_node("LowerFront").visible=not gaming or (not upper and eye.z< -51.4 and not stairs)
	district.get_node("UpperFront").visible=not gaming or (upper and eye.z< -51.4 and not stairs)
	district.get_node("Stairs").visible=true
	district.get_node("House").visible=not inside and not gaming
	for k in ["Lounge","Upper"]:rooms.get_node(k).visible=(zone==1 if k=="Lounge" else zone==2)
	decor.paint(sim,zone)
	var meal:=sim.days.shared if sim.story>0. else sim.days.party_food(sim)
	rooms.get_node("Served").visible=zone==1 and (meal=="胡萝卜浓汤" or (meal=="" and not sim.bag.items(7).is_empty()))
	rooms.get_node("Table").visible=zone==1 and not rooms.get_node("Served").visible
	for level in [1,2]:
		for side in ["N","W","S","E"]:
			var visible_wall:bool=level==zone and not stairs
			if side=="N" and eye.z<(1.2 if level==2 else .22):visible_wall=false
			if side=="S" and eye.z>(10.74 if level==2 and eye.x<16. else 13.72):visible_wall=false
			if side=="W" and eye.x<(2.3 if level==2 else .3):visible_wall=false
			if side=="E" and eye.x>19.6:visible_wall=false
			rooms.get_node("Wall%d%s"%[level,side]).visible=visible_wall
	var folded:bool=sim.done.get("folded",false)
	var occupied:bool=sim.people.any(func(a):return a.busy=="睡觉")
	var together:bool=sim.done.get("shared_bed",false)
	var bedding:="Sleeping" if occupied else ("Bundle" if folded else "Together") if together else ("Folded" if folded else "Quilts")
	for layer in ["Quilts","Folded","Together","Bundle","Sleeping"]:
		rooms.get_node(layer).visible=zone==2 and layer==bedding
	var progress:=0.
	for person in sim.people:
		if person.busy=="玩小火车":progress=maxf(progress,1.-person.remaining/5.)
	rooms.get_node("Train").visible=zone==2
	rooms.get_node("Train").position.x=1.-cos(TAU*progress)
	water.visible=zone==2
	if zone==2:water.material_override.set_shader_parameter("seconds",sim.time)
	for b in lights:
		b.visible=zone==1 and sim.tree_on
		if sim.days.night.ending and sim.story>0.:
			var chime:float=16.-sim.story-4.7-(b.position.y-1.04)*.48
			b.scale=Vector3.ONE*.095*(1.+1.15*Bath.band(chime,0.,.17,.26,.7))
		else:b.scale=Vector3.ONE*.095
	for c in crumbs:c.visible=zone==1 and sim.dirt
	for i in 5:
		wake[i]=Vector4.ZERO
		drops[i].hide()
		var same:bool=sim.people[i].zone==zone or (sim.people[i].stair>=0. and ((inside and sim.people[i].zone in [1,2]) or (gaming and sim.people[i].zone>=4))) or (zone in [0,3] and sim.people[i].zone in [0,3])
		if dressing:same=i==sim.selected
		for node in [models[i],shadows[i],bags[i],brooms[i],icons[i]]:node.visible=same
		if same:animate(i,sim.at(i))
	if zone==2:water.material_override.set_shader_parameter("wakes",wake)
	show_client(zone,dressing)
	if dressing:
		ring.hide()
		for node in [icons[sim.selected],bags[sim.selected],brooms[sim.selected]]:node.hide()
	var used:=0
	var p:Vector2=sim.actor().p
	for goal in sim.actor().path:
		var length:=p.distance_to(goal)
		for j in range(1,ceili(length/.42)+1):
			if used>=dots.size():break
			var v:=p.move_toward(goal,j*.42)
			dots[used].position=Vector3(v.x,sim.nav.ground(zone,v)+.057,v.y)
			used+=1
		p=goal
	for j in dots.size():dots[j].visible=j<used and not dressing

func show_client(zone:int,dressing:bool)->void:
	for node in visitors.values():node.hide()
	if dressing:return
	var a:=sim.actor()
	var d:=sim.days
	var who:=""
	var loc:=Vector3.ZERO
	var greeting:=false
	if zone==1 and sim.story>0 and d.visiting!="":
		who=d.visiting
		loc=Vector3(8.18,.52,4.31)
		greeting=true
	elif zone==0:
		var at:Vector2
		if d.thanks.has(sim.selected) and d.thanks[sim.selected].end>sim.time:
			at=d.thanks[sim.selected].p
			who=d.thanks[sim.selected].name
			greeting=true
		elif a.tasks.size() and a.tasks[0].kind=="街坊委托" and a.p.distance_to(a.tasks[0].goal)<8.:
			at=a.tasks[0].goal
			who=d.offer(a.tasks[0].item).get("who","")
		if who!="":
			var spot:=sim.position_for(0,at,2)
			for rank in [2,1,3,4]:
				var candidate:=sim.position_for(0,at,rank)
				if sim.people.all(func(person):return person.zone!=0 or person.p.distance_to(candidate)>.92):
					spot=candidate
					break
			loc=Vector3(spot.x,sim.nav.ground(0,spot),spot.y)
	if who=="":return
	if not visitors.has(who):
		var k:=Sim.Days.REPLIES.keys().find(who)
		var visitor:=district.get_node("Friend"+str(6+k)).duplicate(0) as Node3D
		add_child(visitor)
		visitors[who]=visitor
	var guest:Node3D=visitors[who]
	guest.show()
	guest.position=loc
	var t:=sim.time
	guest.rotation.y=-.28 if zone==1 else -2.83 if absf(loc.z-57.)<1. else -.8
	guest.get_node("Head").rotation.y=sin(t*3.)*.15
	guest.get_node("Head").position.y=.027*sin(t*5.)
	guest.get_node("PawR").position.y=(.11+.051*cos(t*8.)) if greeting else .0
