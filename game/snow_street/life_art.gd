extends Node3D
## 角色直接使用立体样角的头模、关节、服装和身高比。
const Cuddle=preload("res://nobi_study/rabbit_cuddle.gd")
const Bath=preload("res://snow_street/bath_motion.gd")
var wake:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
var river_wake:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
var river_on:=false
var outside_day:=preload("res://snow_street/river_outing_art.gd").new()
var drops:=[]
const Cast=preload("res://nobi_study/friend_models.gd")
const RigAdapter=preload("res://nobi_study/rig_adapter.gd")
const Rabbit=Cast.Rabbit
const SpeakingInk=preload("res://snow_street/speaking_ink.gd")
const Carrot=Cast.Carrot
const Wardrobe=preload("res://nobi_study/wardrobe.gd")
const Sim=preload("res://snow_street/life_state.gd")
const RATIO=Cast.RATIO
const OUTFITS=["原造型","圣诞礼服","小驯鹿","森林精灵","雪地漫步","炉边冬日","双耳圣诞帽","莓果来信","薄荷松林","姜饼派对"]
const COLORS=["ffb7bb","86c9f1","ffd090","d6c0ff","a5d884"]
var bridge:=preload("res://snow_street/bridge_lights.gd").new()
var supper:=preload("res://snow_street/supper_motion.gd").new()
var left_meals:=preload("res://snow_street/kitchen_leave_view.gd").new()
var decor:=preload("res://snow_street/winter_decor.gd").new()
var wardrobe:=Wardrobe.new()
var models:Array=[]
var rigs:Array=[]
var clothes:=[-1,-1,-1,-1,-1]
var marks:Array=[]
var shadows:Array=[]
var ring:MeshInstance3D
var water:MeshInstance3D
var lights:Array=[]
var crumbs:Array=[]
var icons:Array=[]
var idle_caption:=Label.new()
var brooms:Array=[]
var bags:Array=[]
var sim:Sim
var rooms:Node3D
var dots:Array=[]
var district:Node3D
var stores:Node3D
var current_room:Node3D
var shift:=preload("res://snow_street/shop_shift.gd").new()
var moments:=preload("res://snow_street/companion_moments.gd").new()
var inside:=false
var preview:=-1
var visitors:={}
var hearth_seat:=-1
var plaza_pose:=-1
const WinterLibrary=preload("res://snow_street/winter_library.gd")
var mats:={}
const HomeProps=preload("res://snow_street/library/home_props.res")
var fur_materials:=[]
var illumination:=Vector3.ZERO
var outfit_changed:=false
var ear_weight:=[.0,.0,.0,.0]

# 同一批灯和碎屑的相对位置随 Blender 原件保存，移入街坊后各自仍能亮起或收起。
func _arrange(label:String,origin:Vector3,items:Array)->void:
	var group:=WinterLibrary.colored(HomeProps,label,mats)
	for piece:MeshInstance3D in group.get_children():
		group.remove_child(piece)
		piece.position+=origin
		add_child(piece)
		items.append(piece)
	group.free()

func make_tools(i:int)->void:
	var beads:=Node3D.new()
	add_child(beads)
	drops.append(beads)
	var splash:=WinterLibrary.single(HomeProps,"甩下的水滴",mats)
	beads.add_child(splash)
	for j in 11:beads.add_child(splash.duplicate())
	var broom:=WinterLibrary.colored(HomeProps,"木柄扫帚",mats)
	add_child(broom)
	brooms.append(broom)
	var tote:Node3D=rooms.get_node("Tableware/Satchel%d"%i).duplicate()
	for batch in tote.find_children("*","MultiMeshInstance3D",true,false):
		batch.material_override=get_parent().surface
	add_child(tote)
	bags.append(tote)
	var bubble:=Label3D.new()
	# Web 内置字体不含选中标记和中文任务名，三维标签也要显式指定随包字体。
	if OS.has_feature("web"):bubble.font=preload("res://snow_street/winter_fonts.gd").face(true)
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
	idle_caption.hide()
	idle_caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	idle_caption.add_theme_font_override("font",preload("res://snow_street/winter_fonts.gd").face(true))
	idle_caption.add_theme_font_size_override("font_size",22)
	idle_caption.add_theme_constant_override("outline_size",5)
	idle_caption.add_theme_color_override("font_color",Color("fff5d4"))
	idle_caption.add_theme_color_override("font_outline_color",Color("302337"))
	get_parent().ui.add_child(idle_caption)
	get_parent().ui.visibility_changed.connect(idle_caption.hide)
	add_child(moments)
	add_child(meal)
	district=d
	stores=district.get_node("Shops")
	stores.reparent(self)
	for room in stores.get_children():room.hide()
	shift.setup(self,stores,get_parent().keepers)
	rooms=r
	# 与一楼陈设共用显隐，切到单独的演出布景时不留下餐具。
	rooms.get_node("Lounge").add_child(left_meals)
	windows.setup(rooms,district)
	add_child(decor)
	add_child(supper)
	supper.setup(decor)
	add_child(bridge)
	bridge.setup()
	# 出包时会给同一份顶点附加远景索引。开发工程保留原始网格。
	var cast_path:String=get_script().resource_path.get_base_dir().path_join("winter_cast.res")
	var cast_meshes:Dictionary=load(cast_path).get_meta("meshes") if ResourceLoader.exists(cast_path) else {}
	for i in 5:
		var m:=Cast.make(i)
		var plain:=m.ink
		m.ink=SpeakingInk.new()
		plain.free()
		add_child(m)
		m.scale=Vector3.ONE*Cast.HOME_UNIT*RATIO[i]
		models.append(m)
		var rig:=RigAdapter.wrap(m)
		add_child(rig)
		rigs.append(rig)
		for part in m.find_children("*","MeshInstance3D",true,false):
			if not cast_meshes.is_empty():
				var id:="%s/%s/%d"%[m.name,part.get_parent().name,part.get_index()]
				if cast_meshes.has(id):part.mesh=cast_meshes[id]
			var mat:Material=part.material_override
			if mat is ShaderMaterial and mat.shader==Rabbit.Fur:fur_materials.append(mat)
		var shade:=WinterLibrary.single(HomeProps,"脚下软影",mats)
		shade.scale*=RATIO[i]
		add_child(shade)
		shadows.append(shade)
		make_tools(i)
	ring=WinterLibrary.single(HomeProps,"脚下光圈",mats)
	add_child(ring)
	var spark:=WinterLibrary.single(HomeProps,"带路光点",mats)
	for i in 70:
		var dot:MeshInstance3D=spark if i==0 else spark.duplicate()
		add_child(dot)
		dots.append(dot)
	_arrange("餐桌旁的碎屑",Vector3(4.58,.558,5.23),crumbs)
	Sim.Housework.place_crumbs(crumbs,brooms[0])
	_arrange("树上的三色灯",Vector3(10.38,1.04,1.79),lights)
	var liquid:=ShaderMaterial.new()
	liquid.shader=preload("res://snow_street/spring.gdshader")
	water=WinterLibrary.single(HomeProps,"温泉水面",mats,{"HotPool":liquid})
	water.position=Vector3(18,4.762,2.44)
	add_child(water)

func outfit(i:int,set_id:int)->Array:
	if set_id<=5:return Cast.outfit(i,set_id)
	var skirt:=i in [0,2,3]
	match set_id:
		6:return [1,1,0,3 if skirt else 1,1]
		7:return [5,6,1,4 if skirt else 2,5]
		8:return [3,4,3,3 if skirt else 1,4]
		9:return [2,1,2,3 if skirt else 2,7]
		10,11,12:
			var pattern:=set_id+10
			return [pattern,pattern,pattern,pattern,pattern]
	return [0,0,0,0,0]

func wear(i:int,index:int)->void:
	if clothes[i]==index:return
	outfit_changed=true
	var set_pieces:=outfit(i,index)
	for j in 5:wardrobe.change(models[i],j+1,set_pieces[j])
	clothes[i]=index

func fill_light(color:Vector3)->void:
	if color.distance_squared_to(illumination)<.000006 and not outfit_changed:return
	illumination=color
	for mat in fur_materials:mat.set_shader_parameter("environment_tint",color)
	for mat in wardrobe.materials.values():mat.set_shader_parameter("environment_tint",color)
	outfit_changed=false

func twirl(i:int)->void:
	var m:Node3D=models[i]
	if m.has_meta("change_motion"):
		var old:Tween=m.get_meta("change_motion")
		old.kill()
	var anim:=m.create_tween()
	m.set_meta("change_motion",anim)
	var normal:Vector3=Vector3.ONE*Cast.HOME_UNIT*RATIO[i]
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
	beads.rotation.y=0.
	var age:float=(bath.phase-2.59 if bath.phase<6. else maxf(0.,(y-center.y)+.15))
	for j in 12:
		var angle:=TAU*j/12.
		var r:=.32+.33*age+.053*sin(34.*j)
		var b:Node3D=beads.get_child(j)
		b.position=Vector3(sin(angle)*r,(.17+.14*sin(j*4.))*bath.hit,cos(angle)*r)
		b.scale=Vector3(.047,.082,.047)*sqrt(bath.hit)
		b.rotation=Vector3(.5,angle,0)

const TO_TABLE:="去窗边坐下"
const TERRACE_SEAT:="去灯笼下坐下"
const Shops=Sim.Plan.Shops
var table_zone:=-1
var diners:={}
var meal:=preload("res://snow_street/meal_tray.gd").new()

func ready_to_share(id:int)->bool:
	return diners.has(id) and diners.values().all(func(t):return t>=0.) and meal.since<0.

func serve(item:String)->void:
	sim.done.erase("tale_terrace")
	meal.set_table(self,item,diners.keys(),sim.time)
	if meal.since>=0. and diners.values().all(func(t):return t>=0.):
		sim.days.bonds.meal(sim,diners.keys(),item)


func leave_table(cancel_steps:=true)->void:
	if cancel_steps:
		sim.done.erase("tale_terrace")
		for i in diners:
			var steps:Array=sim.people[i].tasks
			if not steps.is_empty() and steps.back().label in [TO_TABLE,TERRACE_SEAT]:
				if steps.size()==1:sim.clear(i)
				else:steps.pop_back()
	table_zone=-1
	meal.clear()
	diners.clear()

func update_table(zone:int)->void:
	if table_zone<0:return
	var shop:=Shops.DINER if table_zone==0 else table_zone
	if zone!=table_zone or sim.manual or sim.meeting or not sim.open(Shops.cashier(shop)):
		leave_table()
		return
	if meal.since>=0. and sim.time-meal.since>=5.4:meal.clear()
	for i in diners.keys():
		var a:Dictionary=sim.people[i]
		if a.zone==zone and a.tasks.size()>0:
			if a.tasks.back().label in [TO_TABLE,TERRACE_SEAT]:continue
			if diners[i]>=0. and a.tasks.all(func(step):return step.kind=="购物" and step.goal==a.p):continue
		if a.zone!=zone or a.tasks.size()>0 or a.p.distance_to(Shops.aisle(zone,i))>.04:
			diners.erase(i)
			if meal.since>=0.:meal.cups[i].hide()
		elif diners[i]<0.:
			diners[i]=sim.time
			if i==sim.selected:
				var line:String=["快看看菜单，我都饿啦！","坐下来歇歇爪子吧，外面好冷。","窗边亮亮的，坐这里吧。","哇，这椅子还能转半圈呢！","板凳够高，我都够着桌子啦！"][i]
				if zone==0:line=["好香！这一锅是咱们的？","坐我旁边吧，我帮你挡着风。","火炉烤着爪子，一点也不冷呢。","哇，锅盖咕嘟咕嘟直响！","一、二……正好五个碗！"][i]
				sim.say(line+("    ·    点「点单 / 分享」或「起身」" if get_parent().ui.phone else "    ·    F 一起享用    ·    G 起身"))
	if diners.is_empty():leave_table()

# 抵达后只看一次镜头。把当时的方向记在临时姿势中，转镜能拍侧脸与背影。
func face_postcard(game,dt:float,occupied:bool)->void:
	var turn:Dictionary=sim.days.portrait
	var a:Dictionary=sim.actor()
	if occupied or not sim.days.tracking or turn.who!=sim.selected or not sim.days.in_frame(sim) \
			or a.p!=turn.spot or a.busy!="" or not a.tasks.is_empty() or sim.meeting or sim.story>0. \
			or table_zone>=0 or sim.days.games.active() or sim.days.night.playing():
		turn.clear()
		return
	if a.moving:return
	if is_nan(turn.aim):
		var to_eye:Vector3=game.camera.global_position-sim.at(sim.selected)
		turn.aim=atan2(to_eye.x,to_eye.z)
	turn.time=1. if game.ui.motion_off else minf(1.,turn.time+dt/.32)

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
	var turn_to:Dictionary=sim.days.portrait
	if not turn_to.is_empty() and i==turn_to.who and not is_nan(turn_to.aim) and not a.moving:
		angle=lerp_angle(turn_to.face,turn_to.aim,smoothstep(0.,1.,turn_to.time))
	var task:String=a.busy
	var pitch:=0.
	var roll:=0.
	var center:=loc
	var chore:bool=task in Sim.Housework.CHORES and not a.tasks.is_empty()
	var u_chore:=supper.phase(a) if chore else 0.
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
			center=center.lerp(Vector3(4.98,loc.y,4.94)+frame.pos*Cast.HOME_UNIT,blend)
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
		if zone==3 and action.get("tale_pose","")=="spring" and not sim.days.tale.away and bath.wet>.75:
			# 下水和上岸保留原路径。在池子里多坐一会儿时也有呼吸和水纹。
			var naptime:float=1.-smoothstep(4.18,5.1,a.remaining)
			center.y+=.012*sin(t*2.7)*naptime
			bath.phase+=t*naptime
			if i in [2,3]:
				var lean:float=smoothstep(2.25,4.6,float(sim.days.tale.line))*naptime
				cel="beam" if i==3 and sim.days.tale.line in [2,4] else "smile" if i==2 and sim.days.tale.line<5 else "sleep"
				angle=lerp_angle(angle,-.25 if i==2 else -.91,naptime)
				pose.head=Transform3D(Basis(Vector3.UP,.17 if i==3 else -.15)*Basis(Vector3.BACK,.075*lean if i==3 else -.19*lean),Vector3.ZERO)
				if i==3:pose.left_hand=Transform3D(Basis.IDENTITY,Vector3(0.,5.+17.*lean,13.+21.*lean))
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
	elif chore:
		var lean:=Bath.band(u_chore,0.,.21,.79,1.)
		var touch:=Bath.band(u_chore,.33,.62,.75,.93)
		var stroke:=sin(u_chore*TAU*3.)
		pose.head=Transform3D(Basis(Vector3.RIGHT,.18*lean),Vector3.ZERO)
		if task=="洗碗":
			# 水槽前的第三张踏凳，和灶台的第一张可同时使用。
			center=loc.lerp(Vector3(14.51,1.434,1.61),lean)
			center.y+=.16*Bath.arc(lean)
			angle=lerp_angle(a.face,-2.27,lean)
			pose.left_hand=Transform3D(Basis.IDENTITY,Vector3(-32.,10.,52.)*lean)
			pose.right_hand=Transform3D(Basis.IDENTITY,Vector3(-35.+stroke*20.,22.-touch*19.,60.+stroke*17.)*lean)
		elif task=="扫地":
			angle=lerp_angle(a.face,-1.21,lean)
			center.x-=lean*(.13+.31*touch)
			pose.right_hand=Transform3D(Basis.IDENTITY,Vector3(-29.,20.,45.+stroke*22.)*lean)
		else:
			angle=lerp_angle(a.face,PI,lean)
			center.z-=lean*(.4+.32*touch)
			pitch=-.11*touch
			for side in [-1,1]:
				var spread:=touch if task=="铺被子" else 1.-touch
				pose["right_hand" if side>0 else "left_hand"]=Transform3D(Basis.IDENTITY,Vector3(side*(-37.+spread*35.),22.,68.)*lean)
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
		# 脚照常迈，靠躯干吸收落脚的起伏。头只稍微跟一下步子。
		var bob:=Vector3(.92*sin(step),1.94*pow(cos(step),2.),0)
		for part in ["body","tail"]:pose[part]=Transform3D(Basis(Vector3.BACK,.014*sin(step)),bob)
		if not get_parent().ui.motion_off:
			pose.head=Transform3D(Basis(Vector3.BACK,.006*sin(step)),bob*.47)
	elif task!="" or dancing:
		cel="beam" if dancing or "合影" in task else "laugh"
		var both:bool=dancing or task=="合影" or task=="击掌"
		pose["right_hand"]=Transform3D(Basis.IDENTITY,Vector3(9*wave,20.+12.*cos(t*6.),35.))
		if both:pose["left_hand"]=Transform3D(Basis.IDENTITY,Vector3(-9*wave,25.-12.*cos(t*6.),35.))
		var tilt:=.041*wave if dancing else .012*sin(t*1.8)
		pose["head"]=Transform3D(Basis(Vector3.BACK,0. if get_parent().ui.motion_off else tilt),Vector3.UP*2.)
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
		var table:=Shops.table(zone)
		var seat:Vector2=table+Shops.STOOLS[i]
		var u:=smoothstep(0.,.42,sim.time-float(diners[i]))
		center=loc.lerp(Vector3(seat.x,loc.y+.413,seat.y),u)
		center.y+=.18*sin(u*PI)
		angle=atan2(table.x-seat.x,table.y-seat.y)*.7 if seat.y<table.y else PI+(seat.x-table.x)*.36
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
	var idle:=moments.frame(get_parent(),i)
	if idle.is_empty():idle=sim.days.habits.pose(get_parent(),i)
	if idle.is_empty():idle=sim.days.bonds.pose(get_parent(),i)
	if idle.is_empty():idle=sim.days.habits.idle.pose(get_parent(),i)
	if not idle.is_empty():
		pose=idle.pose
		cel=idle.cel
		center+=idle.offset
		angle=idle.rot.y
		pitch=idle.rot.x
		roll=idle.rot.z
	var outdoors:bool=zone==0 and (i==sim.days.river.fisher or i in sim.days.river.party) and get_parent().ui.page!="衣橱"
	if outdoors:
		var leisure:=outside_day.pose(sim,i,loc)
		pose=leisure.pose
		cel=leisure.cel
		center=leisure.center
		angle=leisure.angle
		pitch=leisure.pitch
		roll=0.
	var swimming:bool=Sim.Swim.wet(a) and get_parent().ui.page!="衣橱"
	var floating:=false
	if swimming:
		var f:=sim.swim.frame(i,a,sim.time,loc,get_parent().ui.motion_off)
		floating=f.floating>.1 or f.splash>=0. and f.splash<1.32
		if floating:
			pose=f.pose
			cel=f.cel
			center=f.root
			pitch=f.pitch
			roll=f.roll
			angle=f.turn
		Sim.Swim.fountain(drops[i],i,f,get_parent().ui.motion_off)
		river_wake[i]=Vector4(a.p.x,a.p.y,f.ripples,RATIO[i])
	wear(i,0 if bathing or sleeping or swimming else preview if preview>=0 and i==sim.selected else a.look)
	m.position=center
	m.rotation=Vector3(-1.41 if sleeping else pitch,angle,roll)
	m.animate(pose,cel,t,a.moving and not bathing and not cooking and not sipping and not floating)
	if i<4:
		var press:float=idle.get("press",.0)
		if not is_equal_approx(ear_weight[i],press):
			for mat in [m.surface,m.outline]:mat.set_shader_parameter("ear_touch",press)
			ear_weight[i]=press
	if not idle.is_empty():moments.after_actor(self,i,m,idle)
	if i<2:
		if not frame.is_empty():
			var head:Transform3D=m.parts.head.transform
			var normal:=Basis(Vector3.UP,-angle)*(Vector3.RIGHT if i==1 else Vector3.LEFT)
			var axis:=head.basis.transposed()*normal
			cheek=Vector4(axis.x,axis.y,axis.z,head.origin.dot(normal)-absf(frame.pos.x)+.3)
		for mat in [m.surface,m.outline]:mat.set_shader_parameter("cheek_plane",cheek)
	if chore and task=="洗碗":supper.rinse(m,u_chore)
	if chore and task in Sim.Housework.QUILT:Sim.Housework.quilt_pose(m,u_chore,task=="铺被子")
	if sipping:supper.sip(m,i,u_food,drink,dish,sim.time)
	if cooking:supper.stir(m,u_food,sim.time)
	shadows[i].position=(Vector3(center.x,loc.y,center.z) if ending or chore else center if outdoors else loc)+Vector3.UP*.016
	shadows[i].visible=not (chore and task=="洗碗") and not swimming and not sleeping and not bathing and i!=hearth_seat and not at_table
	brooms[i].visible=scrubbing
	if chore and task=="扫地":
		Sim.Housework.sweep_pose(m,brooms[i],crumbs,u_chore)
		shadows[i].position=m.position+Vector3.UP*.016
	elif scrubbing:
		brooms[i].basis=Basis.IDENTITY
		brooms[i].position=center+Vector3(.42+.19*wave,.02,-.29 if sweeping else .18)
	bags[i].visible=not chore and not dancing and not sleeping and not bathing and not cooking and not sipping and not scrubbing and not sim.bag.items(i).is_empty()
	if i==hearth_seat or at_table or swimming or outdoors:bags[i].hide()
	if bags[i].visible:
		var stride:float=sin(a.stride*8.4) if a.moving else .0
		var base:=m.basis.orthonormalized()
		var offset:=Vector3(.212,.074+.012*absf(stride),-.195) if i!=4 else Vector3(.202,.162,-.212)
		bags[i].position=center+base*offset*RATIO[i]
		bags[i].basis=base*Basis.from_euler(Vector3(.042+.063*stride,2.33,.029*wave-.103*stride))
		bags[i].scale=Vector3.ONE*.92*RATIO[i]
	icons[i].visible=not sleeping and not bathing and not cooking and not sipping
	icons[i].position=center+Vector3.UP*(1.25*RATIO[i]+.22)
	icons[i].text=sim.current(i) if task!="" or a.waiting else ("◆  "+Sim.HEROES[i] if i==sim.selected else "")
	if i==sim.selected:
		ring.visible=not swimming and not outdoors and not sleeping and not bathing and not cooking and not sipping and not at_table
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

# 镜头走进伙伴内部时会看到内侧的描边和帽子。以实际头、身关节判断，
# 只在穿入附近时临时让开，屏幕两侧仍保留正常的耳朵、毛色和衣服。
func camera_inside(i:int,eye:Vector3)->bool:
	var m:Node3D=models[i]
	if m.global_position.distance_squared_to(eye)>2.:return false
	if i==4:
		var carrot:Vector3=m.root_joint.to_local(eye)
		return (carrot/Vector3(83.,105.,78.)).length_squared()<1.
	var head:Vector3=m.parts.head.to_local(eye)
	if ((head-Vector3.UP*14.)/Vector3(111.,109.,103.)).length_squared()<1.:return true
	var body:Vector3=m.parts.body.to_local(eye)
	return (body/Vector3(81.,60.,68.)).length_squared()<1.

func cut_shop_roof(room:Node3D,eye:Vector3,zone:int)->void:
	# 拆掉屋顶俯看时，靠近镜头或挡住主角脸的灯独立让开。使用滞回避免转动时来回闪。
	var ceiling:=room.get_node_or_null("Ceiling")
	if ceiling:ceiling.visible=eye.y<(3.39 if ceiling.visible else 3.31)
	var seal:=room.get_node_or_null("Seal")
	if seal:seal.visible=eye.z>.69
	var pendants:=room.get_node_or_null("Pendants")
	if not pendants:return
	var focus:=sim.at(sim.selected)+Vector3.UP*.92
	# 与 shopWall23 的招牌两端对齐。把整块匾投到灯罩所在的平面，逐盏判断。
	var cx:float=Sim.Plan.Shops.counter_x(zone)
	var left:=.32 if cx>6. else cx+3.42
	var right:=cx-3.42 if cx>6. else 11.68
	var title:=Vector3((left+right)*.5,2.417,.712)
	var half_width:=minf(1.189,(right-left)*.27)
	# 店员在店可见时（营业、收摊、店内走动）按店员当前变换保护脸与眼；店员离场不多隐灯。
	# 本地脸中心约 (0,.69,.23)，街坊头宽约 1.0m（半头宽 .48m），双眼在两侧约 .22m。
	const FACE_LOCAL:=Vector3(0,.69,.23)
	const HEAD_HALF_W:=.48
	const SHADE_R:=.32
	var clerk:=room.get_node_or_null("Clerk") as Node3D
	var clerk_on:=clerk!=null and clerk.visible
	var face:=Vector3.ZERO
	var eye_l:=Vector3.ZERO
	var eye_r:=Vector3.ZERO
	if clerk_on:
		var ct:=clerk.global_transform
		face=ct*FACE_LOCAL
		eye_l=ct*(FACE_LOCAL+Vector3(-HEAD_HALF_W*.46,.01,.01))
		eye_r=ct*(FACE_LOCAL+Vector3(HEAD_HALF_W*.46,.01,.01))
	for lamp in pendants.get_children():
		var center:Vector3=lamp.get_meta("light_center",Vector3.INF)
		if not center.is_finite():continue
		var nearest:=Geometry3D.get_closest_point_to_segment(center,eye,focus)
		var margin:=.0 if lamp.visible else .12
		var show_lamp:=eye.y<6.75-margin and eye.distance_to(center)>.86+margin and nearest.distance_to(center)>.66+margin
		if show_lamp and eye.z>center.z and center.z>title.z:
			var at_z:=(eye.z-center.z)/(eye.z-title.z)
			var line:=eye.lerp(title,at_z)
			if absf(line.x-center.x)<half_width*at_z+.36+margin and absf(line.y-center.y)<.276*at_z+.36+margin:
				show_lamp=false
		if show_lamp and zone==Shops.LAUNDRY:
			# 让出后排机门和上方店名，侧排前的两盏也会随视线避开。
			for p:Vector2 in Shops.WASHERS:
				var top:=2.59 if p.y<2. else 1.39
				if absf(eye.z-p.y)<.001:continue
				var f:float=(eye.z-center.z)/(eye.z-p.y)
				if f<=0. or f>=1.:continue
				var aim:=eye.lerp(Vector3(p.x,top,p.y),f)
				if absf(aim.x-center.x)<.54*f+.33+margin and aim.y>center.y-.35-margin:
					show_lamp=false
					break
		if show_lamp and clerk_on and clerk_lamp_blocks(center,eye,face,eye_l,eye_r,SHADE_R,margin):
			show_lamp=false
		lamp.visible=show_lamp

func clerk_lamp_blocks(center:Vector3,eye:Vector3,face:Vector3,eye_l:Vector3,eye_r:Vector3,shade_r:float,margin:float)->bool:
	# 灯罩半径加脸部核心与单眼半径的有界近似；沿用 margin 滞回，隐灯后需更大净距才恢复。
	if Geometry3D.get_closest_point_to_segment(center,eye,face).distance_to(center)<shade_r+.28+margin:return true
	if Geometry3D.get_closest_point_to_segment(center,eye,eye_l).distance_to(center)<shade_r+.18+margin:return true
	return Geometry3D.get_closest_point_to_segment(center,eye,eye_r).distance_to(center)<shade_r+.18+margin

# 走路和对话用同一组切墙平面。舞台切到门口的反打时再按最终机位校正一次。
func show_shop_walls(eye:Vector3,zone:int)->void:
	current_room.get_node("West").visible=eye.x>.28
	current_room.get_node("East").visible=eye.x<11.72
	cut_shop_roof(current_room,eye,zone)
	current_room.get_node("Back").visible=eye.z>.29
	current_room.get_node("Front").visible=eye.z<7.1

func show_home_walls(eye:Vector3,zone:int,stairs:bool)->void:
	# 浴室外能俯视折返梯。上层墙板只到楼板，关掉下面两面墙会露出场景底色。
	# 复用原有墙体并保留按机位切墙的规则，离开梯井后仍只绘制当前层。
	var well_below:bool=zone==2 and not stairs and sim.actor().p.x>=14. and sim.actor().p.y>=3.5
	for level in [1,2]:
		for side in ["N","W","S","E"]:
			var visible_wall:bool=level==zone and not stairs
			if well_below and level==1 and side in ["S","E"]:visible_wall=true
			if inside and stairs and side in ["N","E"]:visible_wall=true
			if side=="N" and eye.z<(1.2 if level==2 else .22):visible_wall=false
			if side=="S" and eye.z>(10.74 if level==2 and eye.x<16. else 13.72):visible_wall=false
			if side=="W" and eye.x<(2.3 if level==2 else .3):visible_wall=false
			if side=="E" and eye.x>19.6:visible_wall=false
			rooms.get_node("Wall%d%s"%[level,side]).visible=visible_wall

func paint(eye:Vector3,zone:int,dressing:=false)->void:
	idle_caption.hide()
	moments.before_paint(get_parent())
	inside=zone==1 or zone==2
	supper.reset()
	if zone==1:supper.sink(sim.dirty_dishes)
	var sink_step:=rooms.get_node_or_null("Lounge/KitchenStool3")
	if sink_step:sink_step.visible=zone==1 and sim.people.any(func(a):return a.zone==1 and a.busy=="洗碗")
	bridge.paint(sim,zone)
	var stairs:bool=sim.actor().stair>=0
	rooms.visible=inside
	isolate(zone)
	shift.paint_street(sim,self,zone==0)
	stores.visible=Shops.interior(zone)
	if stores.visible:
		var room:Node3D=stores.get_node("Room%d"%zone)
		if room!=current_room:
			if current_room:current_room.hide()
			current_room=room
			room.show()
		shift.paint_room(sim,zone,room)
		show_shop_walls(eye,zone)
	var gaming:=zone in [4,5]
	# 楼层编号只在整段走完后切换。上下楼都按脚下高度揭开楼板，楼梯井下保留一楼。
	var upper:bool=sim.at(sim.selected).y>3.5 if gaming and stairs else zone==5
	var stairwell:bool=gaming and (stairs or (zone==5 and sim.at(sim.selected).x> -43.))
	# 沿窗的吊灯与顶板在同一组。镜头从灯圈上方经过梯口时，先揭开这一层吊顶。
	var lid_height:=3.04 if eye.z> -60. and eye.x> -62. and eye.x< -38. else 4.7
	district.get_node("MusicLid").visible=not gaming or (upper and eye.y<5.+lid_height and not stairs)
	district.get_node("HallLid").visible=not gaming or (not upper and eye.y<lid_height and not stairs)
	district.get_node("Roof").visible=not gaming
	district.get_node("Shell").visible=not gaming
	district.get_node("Music").visible=not gaming or upper
	district.get_node("Hall").visible=not gaming or not upper or stairwell
	district.get_node("LowerFront").visible=not gaming or (not upper and eye.z< -51.4 and not stairs)
	district.get_node("UpperFront").visible=not gaming or (upper and eye.z< -51.4 and not stairs)
	district.get_node("Stairs").visible=true
	district.get_node("House").visible=not inside and not gaming
	# 折返梯两段和平台都在一楼的 Lounge 网格里。下楼时人物到终点才换区，
	# 二楼梯井一直需要露出下面的踏板，不能只根据当前楼层切换。
	rooms.get_node("Lounge").visible=inside
	var upper_landing:bool=zone==2 or (zone==1 and (stairs or sim.people.any(func(p):return p.zone in [1,2] and p.stair>=0.)))
	rooms.get_node("Upper").visible=upper_landing
	decor.paint(sim,zone,get_parent().ui.motion_off)
	left_meals.paint(sim,0 if dressing else zone)
	var meal:=sim.days.shared if sim.story>0. else sim.days.party_food(sim)
	rooms.get_node("Served").visible=zone==1 and (meal=="胡萝卜浓汤" or (meal=="" and not sim.bag.items(7).is_empty()))
	rooms.get_node("Table").visible=zone==1 and not rooms.get_node("Served").visible
	show_home_walls(eye,zone,stairs)
	var folded:bool=not preload("res://snow_street/bed_frame.gd").open_quilt(sim)
	var occupied:bool=sim.people.any(func(a):return a.busy=="睡觉")
	var together:bool=preload("res://snow_street/bed_frame.gd").joined(sim)
	var bedding:="Sleeping" if occupied else ("Bundle" if folded else "Together") if together else ("Folded" if folded else "Quilts")
	for layer in ["Quilts","Folded","Together","Bundle","Sleeping"]:
		rooms.get_node(layer).visible=upper_landing and layer==bedding
	var progress:=0.
	for person in sim.people:
		if person.busy=="玩小火车":progress=maxf(progress,1.-person.remaining/5.)
	rooms.get_node("Train").visible=upper_landing
	rooms.get_node("Train").position.x=1.-cos(TAU*progress)
	water.visible=upper_landing
	var game=get_parent()
	if zone==2:water.material_override.set_shader_parameter("seconds",0. if game.ui.motion_off else sim.time)
	var signal_time:float=game.eve.holiday.pulse if sim==game.sim else -1.
	if sim.days.night.ending and sim.story>0.:signal_time=16.-sim.story-4.7
	for b in lights:
		b.visible=zone==1 and sim.tree_on
		if signal_time>=0.:
			var chime:float=signal_time-(0. if game.ui.motion_off else (b.position.y-1.04)*.48)
			var glow:float=Bath.band(chime,0.,.17,.26,.7)
			# 关灯时只让钟声经过的几颗短暂闪亮，不碰玩家的树灯开关。
			if not sim.tree_on and sim==game.sim and game.eve.holiday.pulse>=0.:
				b.visible=zone==1 and glow>.001
				b.scale=Vector3.ONE*.095*2.15*glow
			else:b.scale=Vector3.ONE*.095*(1.+1.15*glow)
		else:b.scale=Vector3.ONE*.095
	for c in crumbs:
		c.visible=zone==1 and sim.dirt
		if c.visible:c.position=c.get_meta("scatter")
	sim.days.habits.idle.prepare(game,zone,dressing)
	for i in 5:
		wake[i]=Vector4.ZERO
		river_wake[i]=Vector4.ZERO
		drops[i].hide()
		var same:bool=sim.people[i].zone==zone or (sim.people[i].stair>=0. and ((inside and sim.people[i].zone in [1,2]) or (gaming and sim.people[i].zone>=4))) or (zone in [0,3] and sim.people[i].zone in [0,3])
		# 镜头还在折返梯上时，先到的人仍应站在可见的落脚平台上。
		if gaming and stairs and sim.people[i].zone in [4,5] and sim.people[i].stair<0.:
			same=sim.people[i].zone==4 or upper
		if inside and stairs and sim.people[i].zone in [1,2]:
			same=same or sim.people[i].p.x>=15.61
		if dressing:same=i==sim.selected
		for node in [models[i],shadows[i],bags[i],brooms[i],icons[i]]:node.visible=same
		if same:
			animate(i,sim.at(i))
			if camera_inside(i,eye):
				for n in [models[i],shadows[i],bags[i],brooms[i],icons[i],drops[i]]:n.hide()
				if sim.selected==i:ring.hide()
	if zone==2:water.material_override.set_shader_parameter("wakes",wake)
	outside_day.paint(self,zone,dressing)
	var rippling:bool=zone==0 and river_wake.count(Vector4.ZERO)<5
	if rippling or river_on:game.surface.set_shader_parameter("river_wakes",river_wake)
	river_on=rippling
	moments.after_paint(get_parent())
	sim.days.habits.idle.caption(game,idle_caption)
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
			var floor_y:=sim.nav.ground(zone,v)
			if zone==0:floor_y=maxf(Sim.Plan.Walk.River.WATER_Y,floor_y)
			dots[used].position=Vector3(v.x,floor_y+.057,v.y)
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
		var k:int=preload("res://snow_street/winter_neighbors.gd").REGULARS[who]
		var visitor:=district.get_node("Friend"+str(k)).duplicate(0) as Node3D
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

func _exit_tree()->void:
	rigs.clear()
