extends RefCounted
## 对话只摆镜头里的演员和手持物。生活坐标、身高、服装及碰撞始终用原来那一份。
const Errands=preload("res://snow_street/tale_errands.gd")
const Coats=preload("res://snow_street/tale_coats.gd")
const Homecoming=preload("res://snow_street/tale_homecoming.gd")
const Spring=preload("res://snow_street/tale_spring.gd")
const Reading=preload("res://snow_street/tale_reading.gd")
const Night=preload("res://snow_street/tale_market.gd")
const Props=preload("res://snow_street/tale_snacks.gd")
const Handcraft=preload("res://snow_street/tale_handcraft.gd")
const Feast=preload("res://snow_street/tale_feast.gd")
const Presents=preload("res://snow_street/tale_presents.gd")
var game
var art
var sim
var lunch:=preload("res://snow_street/tale_lunch.gd").new()
var props:=Props.new()
var marked:=[]
var targets:=[]
var color_threads:Array[Vector3]=[]
var speaker:=-1
var t:=0.
var age:=0.
var base:=Vector3.ZERO
var low:=false
var eye:=Vector3.ZERO
var center:=Vector3.ZERO
var zoom:=38.
var last:=""
var cam_pos:=Vector3.ZERO
var cam_aim:=Vector3.ZERO
var cam_fov:=38.
var perform:=false
var is_beat:=false
var tap:=1.
var lid:Node3D
var hot:=""
var current:=""
var line:=0
var holding:=""
var see:=""
var visitor_nodes:=[]
var line_color:=""

func setup(app)->void:
	game=app
	sim=app.sim
	art=app.art
	app.add_child(props)

func clear()->void:
	props.clear()
	if is_instance_valid(lid):lid.hide()
	targets.clear()
	color_threads.clear()
	last=""
	release_visitors()

func release_visitors()->void:
	for person in visitor_nodes:
		if is_instance_valid(person):person.show()
	visitor_nodes.clear()

# 以桌上两条布的实际投影选色，小屏裁切和少动效也复用这个位置。
func thread_at(at:Vector2)->int:
	if color_threads.size()!=2:return -1
	var cam:Camera3D=game.camera
	var best:float=maxf(38.,game.get_viewport().get_visible_rect().size.y*.131)
	var choice:=-1
	for i in 2:
		if cam.is_position_behind(color_threads[i]):continue
		var distance:=cam.unproject_position(color_threads[i]).distance_to(at)
		if distance<best:
			best=distance
			choice=i
	return choice

func hit(at:Vector2,director)->bool:
	if director.moving or director.wait_for!="":return false
	var size:Vector2=game.get_viewport().get_visible_rect().size
	if at.y<78. or at.y>size.y*.78:return false
	if director.action=="sew":return thread_at(at)>=0
	var cam:Camera3D=game.camera
	for p in targets:
		if cam.is_position_behind(p):continue
		if cam.unproject_position(p).distance_to(at)<maxf(57.,size.y*.148):return true
	return false

func paint(d,dt:float)->void:
	props.clear()
	if is_instance_valid(lid):lid.hide()
	targets.clear()
	color_threads.clear()
	art.ring.hide()
	for group in [art.icons,art.bags]:
		for icon in group:icon.hide()
	if d.moving or d.wait_for in ["blocked","next","loaded"] or d.episode!="":
		last=""
		return
	for dot in art.dots:dot.hide()
	if sim.meeting or sim.story>0. or d.wait_for in ["bath","sleep","lunch","dinner"]:
		last=""
		return
	var zone:int=sim.actor().zone
	current=d.st.key
	line=d.st.line
	hot=d.action
	low=game.ui.motion_off
	speaker=int(d.current[0]) if not d.current.is_empty() else -1
	t=sim.time
	age=d.age
	if current=="spring" and hot=="" and not Spring.sitting(self) or current=="quilt" and hot!="sleep":
		if sim.people.any(func(a):return a.busy!="" or a.tasks.size()>0):
			for i in 5:targets.append(art.models[i].position+Vector3.UP*.4)
			return

	is_beat=d.beats.target>0
	tap=clampf(d.beats.since/.33,0.,1.)
	perform=false
	marked.clear()
	line_color=""
	match current:
		"paper","menu","scarf","market","milk","poster":shopping()
		"kitchen","cook","pot","meal","bowl","star":supper(d)
		"coats":Coats.paint(self)
		"night","octopus","sweet","fish","candy":night_market()
		"frame","photo","spring","pages","book","clock","midnight","quilt":home()
		"sewing","parcels":Handcraft.pose(self)
		"hearth":d.dawn.hearth.pose(self,dt)
		"morning","breakfast","stockings","prints","parcel","album","mantel":christmas(d)
		"street","answer","encore","walk","lunch":outside(d)
	if not perform:return
	for i in 5:
		if i in marked:continue
		art.models[i].hide()
		art.shadows[i].hide()
	camera(current+line_color,dt)
	if zone==0:clear_sightline()
	if current in ["market","milk","poster"] and art.stores.visible:art.show_shop_walls(game.camera.position,zone)

# 散步的街坊每一帧都在走，摊前的顾客也会被生活层重新显示。
# 只隐藏挡在镜头与表演之间的路人，身后那条街仍能看见大家走过。
func clear_sightline()->void:
	var a:=Vector2(cam_pos.x,cam_pos.z)
	var b:=Vector2(cam_aim.x,cam_aim.z)
	var ray:=b-a
	var reach:=maxf(ray.length_squared(),.01)
	for person in game.strollers+game.folk.values():
		if not is_instance_valid(person) or not person.visible:continue
		var delta:=Vector2(person.position.x,person.position.z)-a
		var along:=ray.dot(delta)/reach
		if along<-.27 or along>1.+.73/sqrt(reach):continue
		var span:=.69+clampf(along,0.,1.)*minf(2.8,sqrt(reach)*.51)
		if (delta-ray*along).length_squared()>span*span:continue
		person.hide()
		visitor_nodes.append(person)

# 剧情赶路时沿街取侧景，不让灯笼、门楣或温泉前沿落在相机和队伍之间。
# 不改自由行走的缩放、旋转与俯视设置。玩家主动转向时逐步交还镜头。
# 从大通铺走向楼梯时五只排成一列。跟着同层队伍中心，转到梯口再交回楼梯镜头。
func hall_group(focus:Vector3,wanted:Vector3)->Vector3:
	var horizontal:=Vector2(wanted.x-focus.x,wanted.z-focus.z)
	var weight:=smoothstep(.55,.97,horizontal.normalized().y)*smoothstep(6.5,8.4,focus.z)*(1.-smoothstep(15.,18.65,focus.x))
	var dx:=0.
	for a in sim.people:
		if a.zone==2 and a.stair<0.:dx+=clampf(a.p.x-focus.x,-5.4,5.4)
	return Vector3.RIGHT*clampf(dx/5.,-2.4,2.4)*weight

func travel_camera(key:String,zone:int,focus:Vector3,wanted:Vector3)->Vector3:
	var arm:=wanted-focus
	var frontal:=smoothstep(.55,.97,Vector2(arm.x,arm.z).normalized().y)
	if frontal<=.0:return wanted
	var offset:=arm
	if zone==0 and key=="milk":
		offset=Vector3(4.54,3.33,1.07-.82*smoothstep(25.,31.,focus.z))
	elif zone==0 and key in ["octopus","sweet","fish","candy"]:
		offset=Vector3(.37,2.82,4.06)
	elif zone==3 and key in ["spring","pages"]:
		offset=Vector3(-2.45,3.71,clampf(-focus.z-.87,.49,2.83))
	elif zone==2 and key=="hearth":
		var turn:=1.-smoothstep(7.5,9.3,focus.z)
		var hall_weight:float=smoothstep(7.,8.55,focus.z)*(1.-smoothstep(16.,18.65,focus.x))
		offset=(arm+Vector3.UP*.85*hall_weight).lerp(Vector3(1.56,3.92,2.51),turn)
	return focus+arm.lerp(offset,frontal)

func aim_at(a:Vector3,b:Vector3,lens:=38.)->void:
	eye=a
	center=b
	zoom=lens

func camera(shot:String,dt:float)->void:
	var cam:Camera3D=game.camera
	var reset:=last=="" or last!=shot or dt<=0. or low
	var factor:=1. if reset else 1.-exp(-dt*5.)
	var distance:=eye.distance_to(center)
	var aspect:float=game.get_viewport().get_visible_rect().size.aspect()
	var extra:=maxf(1.,1.58/aspect)
	if not low:extra-=.021*smoothstep(0.,4.,age)
	cam_pos=cam_pos.lerp(center+(eye-center)*extra,factor)
	cam_aim=cam_aim.lerp(center-Vector3.UP*distance*.046,factor)
	cam_fov=lerpf(cam_fov,zoom,factor)
	cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	cam.position=cam_pos
	cam.look_at(cam_aim)
	cam.h_offset=0.
	cam.v_offset=0.
	cam.fov=cam_fov
	last=shot

func place(x:float,z:float,reach:float,h:=1.25,focus:=.7,side:=0.,back:=false)->void:
	perform=true
	base=Vector3(x,sim.nav.ground(sim.actor().zone,Vector2(x,z)),z)
	aim_at(base+Vector3(side,h,-reach if back else reach),base+Vector3.UP*focus)

# 一句话开头给说话的那只一次轻微的点头，等玩家翻页时就安静下来。
# 旁听者保留模型自己的呼吸和耳朵动作，不随每句对白一起摇头。
func reply_motion(i:int)->Vector2:
	if low or i!=speaker:return Vector2.ZERO
	var time:=age-.045*float((line+i)%3)
	if time<=.065 or time>=1.24:return Vector2.ZERO
	var nod:=smoothstep(.065,.41,time)*(1.-smoothstep(.41,.97,time))
	var tilt:=smoothstep(.12,.54,time)*(1.-smoothstep(.54,1.24,time))
	var side:=1. if (line+i)%2==0 else -1.
	return Vector2(.022*nod,.011*tilt*side)

func actor(i:int,x:float,z:float,angle:float,thing:="",face:="",gesture:=0,raise:=0.)->void:
	var m:Node3D=art.models[i]
	var pos:=base+Vector3(x,raise,z)
	var talks:=speaker==i
	var motion:=reply_motion(i)
	var lean:=motion.y-.021*gesture
	var nod:=0. if low else -.031+(.102 if thing!="" else 0.)+motion.x
	var pose:Dictionary=Props.grasp(i,thing) if thing!="" else {}
	if gesture!=0 and thing=="":
		pose["right_hand" if gesture==1 else "left_hand"]=Transform3D(Basis(Vector3.BACK,.44*gesture),Vector3(-13.*gesture,32.+4.*sin(3.1*t),21.))
	if thing=="stick" and is_beat:
		pose.right_hand=Transform3D(Basis(Vector3.BACK,.05),Vector3(-16.,22.-24.*(1.-tap),33.))
	if face=="":face="beam" if talks and line%3==1 else "smile"
	if talks and age>.65 and sin(age*6.4)>.67 and face=="grin":face="smile"
	pose.head=Transform3D(Basis(Vector3.RIGHT,nod)*Basis(Vector3.BACK,lean),Vector3.ZERO)
	m.show()
	m.position=pos
	m.rotation=Vector3(0,angle,0)
	m.animate(pose,face,0. if low else t+i*.53,false)
	var shadow:Node3D=art.shadows[i]
	shadow.position=pos+Vector3.UP*.015
	shadow.visible=raise<.1
	marked.append(i)
	targets.append(pos+Vector3.UP*.64*art.RATIO[i])
	if thing=="stick":
		for s in [-1,1]:
			var stick:=props.hold(art,i,thing,.49 if s<0 else .56,s)
			stick.rotate_object_local(Vector3.BACK,-s*.69)
			if s>0 and is_beat:stick.rotate_object_local(Vector3.RIGHT,1.08*(1.-tap))
	elif thing!="":
		var n:=props.hold(art,i,thing,-.13 if thing in ["octopus","fish"] else -.02)
		targets.append(n.global_position)

func circle(facing:=.0,object:="",owner:=-1)->void:
	actor(1,-1.63,-.1,facing+.48,object if owner==1 else "")
	actor(0,-.54,.17,facing+.18,object if owner==0 else "","beam")
	actor(4,.03,-.71 if facing>2. else .61,facing-.21,object if owner==4 else "")
	actor(2,.66,-.2,facing-.29,object if owner==2 else "")
	actor(3,1.66,.1,facing-.56,object if owner==3 else "","",1)

func shopping()->void:
	match current:
		"paper","menu","market","milk","poster":Errands.paint(self)
		"scarf":
			place(14.36,11.55,3.5,1.67,.71,-.2)
			actor(0,-.57,.04,.51,"","shy")
			actor(1,.57,-.04,-.59,"","beam")

func supper(d)->void:
	Feast.paint(self,d)
	# 先交代厨房位置，接着反打门边偷拿勺子的一对，最后才切锅盖。
	match current:
		"kitchen","cook":
			if hot=="cook" or current=="cook" and line<2:return
			if speaker in [0,2,3]:
				line_color="outside_spoon"
				aim_at(Vector3(12.45,1.52,5.8),Vector3(12.465,1.083,3.72),44.)
			elif line==0 or line==3 and current=="cook":
				line_color="whole_stove"
				aim_at(Vector3(13.88,3.53,6.57),Vector3(13.21,1.58,4.13),52.)
			else:
				line_color="chef"
				aim_at(Vector3(14.95,2.78,6.58),Vector3(14.12,2.065,4.6),37.)
		"pot":
			aim_at(Vector3(14.84,2.82,6.58),Vector3(14.1,2.05,4.63),36.)
		"meal","bowl","star":
			if speaker==3 or current=="meal" and line<2:
				line_color="five_stools"
				aim_at(Vector3(6.42,3.01,8.55),Vector3(7.72,1.25,6.26),46.)
			elif current=="meal" and line in [4,5,6,7]:
				line_color="second_bowl"
				aim_at(Vector3(7.85,2.6,7.97),Vector3(7.455,1.36,5.99),43.)
			else:
				line_color="give"
				aim_at(Vector3(7.31,3.02,8.25),Vector3(7.51,1.3,6.13),44.)

func night_market()->void:
	Night.paint(self)

func home()->void:
	match current:
		"frame","photo","clock","midnight":Homecoming.paint(self)
		"spring":
			if hot=="" and Spring.sitting(self):
				Spring.paint(self)
				return
			place(12.8,-5.03,4.01,2.32,.74,-2.6)
			circle()
		"pages","book":Reading.paint(self)
		"quilt":
			place(6.,4.91,5.16,2.29,.96)
			circle()

func christmas(d)->void:
	if current=="morning" and line>=9:
		d.dawn.show_gift(self)
		return
	if current=="breakfast" and line in [9,10,12] and hot!="toast":
		through_the_star()
		return
	Presents.paint(self,d)

func through_the_star()->void:
	# 按 Nobi 的视线把星星举起来，换 Yesbi 时只能从孔里看见叶尖。
	var small:=line==12
	place(6.46,3.14,2.02,1.28,1.04)
	var i:=4 if small else 1
	var u:=1. if low or line==10 else smoothstep(.0,.68,age)
	actor(i,lerpf(.14,.0,u),.0,.01,"","beam" if small else "shy" if line==10 else "smile",1 if line==10 else 0)
	var m:Node3D=art.models[i]
	var target:Vector3=m.to_global(Vector3(.0,178. if small else 91.,.0 if small else 62.))
	var view:=Vector3(.0,.05,1.51)
	var fixed:=target-Vector3.RIGHT*lerpf(.14,.0,u)
	aim_at(fixed+view,fixed,43.)
	line_color="peek" if small else "nose"
	var toast:=props.item(art,"toast_pov","held_toast")
	var raise:=lerpf(-.17,.0,u)
	var drift:=.009*sin(t*3.) if not low else 0.
	toast.global_position=fixed+view*.553+Vector3(drift,raise-.012,0.)
	toast.rotation=Vector3(-.032,0.,-.06-.24*(1.-u))
	targets.append(toast.global_position)

func outside(d)->void:
	match current:
		"street":Reading.paint(self)
		"answer","encore":
			place(-49.,-64.3,5.59,2.58,1.02)
			actor(3,-1.99,-.86,2.12,"stick","smile")
			actor(4,1.87,-.83,-2.2,"stick","grin")
			actor(0,-.42,.36,PI+.32,"","smile")
			actor(1,.69,.42,PI-.33,"","smile")
			actor(2,-1.93,1.21,PI+.2)
			if is_beat:
				var i:=4 if current=="answer" else 3
				var position:Vector3=art.models[i].position
				aim_at(position+Vector3(2.1 if i==3 else -2.1,1.12,-.49),position+Vector3.UP*.53,38.)
				line_color="drum"
		"walk":lunch.order(self)
		"lunch":lunch.paint(self)
