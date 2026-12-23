extends RefCounted
## 对话只摆镜头里的演员和手持物。生活坐标、身高、服装及碰撞始终用原来那一份。
const Props=preload("res://snow_street/tale_snacks.gd")
const Feast=preload("res://snow_street/tale_feast.gd")
const Presents=preload("res://snow_street/tale_presents.gd")
var game
var art
var sim
var props:=Props.new()
var marked:=[]
var targets:=[]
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
	last=""
	for person in visitor_nodes:
		if is_instance_valid(person):person.show()
	visitor_nodes.clear()

func hit(at:Vector2,director)->bool:
	if director.moving or director.wait_for!="":return false
	var size:Vector2=game.get_viewport().get_visible_rect().size
	if at.y<78. or at.y>size.y*.78:return false
	var cam:Camera3D=game.camera
	for p in targets:
		if cam.is_position_behind(p):continue
		if cam.unproject_position(p).distance_to(at)<maxf(57.,size.y*.148):return true
	return false

func paint(d,dt:float)->void:
	props.clear()
	if is_instance_valid(lid):lid.hide()
	targets.clear()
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
	if current=="spring" and hot=="" or current=="quilt" and hot!="sleep":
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
		"night","octopus","sweet","fish","candy":night_market()
		"frame","photo","spring","pages","book","clock","midnight","quilt":home()
		"morning","breakfast","stockings","prints","parcel","album","mantel":christmas(d)
		"street","answer","encore","walk","lunch":outside(d)
	if not perform:return
	for i in 5:
		if i in marked:continue
		art.models[i].hide()
		art.shadows[i].hide()
	if zone==0 and last=="":
		# 只在近景镜头移开从相机眼前路过的路人，退场时恢复。
		for v in game.strollers+game.folk.values():
			if v is Node3D and v.visible and v.global_position.distance_to(base)<5.65:
				v.hide()
				visitor_nodes.append(v)
	camera(current+line_color,dt)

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

func actor(i:int,x:float,z:float,angle:float,thing:="",face:="",gesture:=0,raise:=0.)->void:
	var m:Node3D=art.models[i]
	var pos:=base+Vector3(x,raise,z)
	var talks:=speaker==i
	var human:=1. if talks else .43
	var lean:float=.062*sin(3.6*age+i*.9)*human
	var nod:float=-.043+(.13 if thing!="" else 0.)+.049*sin(age*5.23+i)*human
	if low:
		nod=0.
		lean=0.
	var pose:Dictionary=Props.grasp(i,thing) if thing!="" else {}
	if gesture!=0 and thing=="":
		pose["right_hand" if gesture==1 else "left_hand"]=Transform3D(Basis(Vector3.BACK,.44*gesture),Vector3(-13.*gesture,32.+4.*sin(3.1*t),21.))
	if thing=="stick" and is_beat:
		pose.right_hand=Transform3D(Basis(Vector3.BACK,.05),Vector3(-16.,22.-24.*(1.-tap),33.))
	if face=="":face="beam" if talks and line%3==1 else "smile"
	if talks and age>.65 and sin(age*6.4)>.67 and face=="grin":face="smile"
	pose.head=Transform3D(Basis(Vector3.RIGHT,nod)*Basis(Vector3.BACK,lean-.041*gesture),Vector3.ZERO)
	m.show()
	m.position=pos
	m.rotation=Vector3(0,angle,0)
	m.animate(pose,face,t+i*.53,false)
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
		"paper":
			if line==0:
				place(5.66,5.55,3.86,1.86,.91,-.14)
				zoom=43.
				actor(0,-1.79,-.86,.61,"book","smile")
				actor(2,.69,-.92,-.57,"note","",1)
				actor(3,1.77,-1.21,-.54,"","beam",-1)
				actor(1,8.75,-3.42,1.12)
				actor(4,12.13,-2.46,-.78)
			elif line in [2,4,6]:
				place(7.12,4.49,3.18,1.34,.68,-.24)
				actor(2,-.46,.0,-.2,"note","wink")
				actor(3,.57,-.01,-.85,"","beam")
			else:
				place(3.31,4.54,2.4,1.16,.68,.26)
				actor(0,0.,0.,.32,"book" if line<5 else "","shy" if line==1 else "smile",1)
			line_color=str(line)
		"menu":
			place(7.61,4.4,3.96,1.66,.73)
			actor(0,-.53,.19,.41,"note" if line>=5 else "")
			actor(3,.42,.21,-.43,"note" if line<5 else "","beam")
			if line>7:
				actor(4,-.02,.9,.13,"","",1)
				actor(1,-1.59,-.14,.81)
			else:actor(2,1.36,-.18,-.81,"","smile")
		"scarf":
			place(14.36,11.55,3.5,1.67,.71,-.2)
			actor(0,-.57,.04,.51,"","shy")
			actor(1,.57,-.04,-.59,"","beam")
		"market","milk","poster":
			var carrot:=current=="market"
			var milk:=current=="milk"
			place(8.91,2.83,2.23,1.65,.71,.21)
			zoom=49.
			if carrot:
				eye=base+Vector3(-1.65,1.42,1.6)
				zoom=51.
				actor(0,-.22,-.03,-.17,"carrot" if line>1 or hot!="pick" and line==1 else "","grin")
				actor(1,.86,-.02,-.6,"carrot" if line>5 and hot!="catch" else "")
				actor(4,-1.05,-.12,.16,"note")
			elif milk:
				actor(2,-.71,-.02,.56,"","",1)
				actor(3,.33,.02,-.43,"camera","shy" if line==5 else "grin")
				actor(4,1.,.04,-.75)
			else:
				actor(1,-.48,.02,.34)
				actor(4,.17,.13,-.16,"note","beam",0,.48)
				actor(3,1.01,.0,-.57,"","",1)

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
	match current:
		"night":
			place(-39.4,-40.75,5.68,1.72,.82,.28,true)
			circle(PI)
		"octopus":
			if line<2:
				place(-16.65,-44.97,2.86,1.15,.68,-.27)
				actor(0,-.52,.09,.64,"octopus" if line==1 else "","grin",1)
				actor(1,.52,-.02,-.61,"octopus" if line==0 and hot!="snack" else "","smile")
			else:
				place(-15.98,-44.86,2.81,.99,.66,.3)
				actor(0,-.45,.15,.42,"","laugh",-1)
				actor(2,.55,.0,-.53,"","wink")
		"sweet":
			place(-9.2,-44.93,2.77,1.,.64,-.11)
			actor(0,.4,.07,-.34,"" if hot=="snack" else "sweet" if line<3 or hot=="paper" else "paper","shy" if line>=3 else "smile")
			actor(3,-.62,.06,.62,"camera" if line<3 else "","grin",1)
		"fish":
			place(-6.55,-44.95,2.75,.98,.64,.09)
			actor(0,-.44,.06,.43,"fish" if line>=2 and hot!="snack" else "","grin")
			actor(3,.48,0.,-.61,"","beam",-1)
			if line>4:actor(1,-1.49,-.17,.53,"","smile")
		"candy":
			place(31.9,-44.98,2.9,1.06,.68,-.25)
			if line<4:
				actor(3,-.64,-.14,.73,"camera","smile")
				actor(0,.37,.21,-.35,"candy" if hot!="snack" else "","wink")
			else:
				actor(0,.43,.05,-.48,"candy","shy")
				actor(1,-.57,0.,.63,"","beam",1)

func home()->void:
	match current:
		"frame","photo":
			place(6.54,4.39,4.59,1.68,.8)
			circle(0.,"camera",3)
		"spring":
			place(12.8,-5.03,4.01,2.32,.74,-2.6)
			circle()
		"pages","book":
			place(4.39,4.4,2.69,1.13,.55,-.17)
			actor(2,-.41,.12,.45,"book")
			actor(4,.38,.2,-.53,"","beam",1)
		"clock","midnight":
			place(5.38,4.17,3.25,1.32,.71,.1)
			actor(0,-.51,.05,.42,"","shy")
			actor(1,.51,.08,-.57,"","smile")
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
		"street":
			place(-58.7,-40.42,3.23,1.31,.65,.17,true)
			actor(2,-.67,.0,PI-.45,"book","smile")
			actor(4,.17,-.32,PI+.42,"","grin",1)
			actor(0,1.03,.06,PI+.71)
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
		"walk":
			place(-1.,-45.58,4.76,2.29,.81,.26)
			circle(0.,"note",3)
		"lunch":
			var table:Vector2=sim.Plan.Shops.TERRACE
			for i in 5:targets.append(art.models[i].position+Vector3.UP*.48)
			aim_at(Vector3(table.x+2.6,3.38,table.y+3.85),Vector3(table.x,1.21,table.y),41.)
			camera(current,.05)
