extends RefCounted
## 用店铺当地时钟采样上下班，进店、出门与读档共用一条路线。室外最后一小段是店员自家的院内石板路。
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const STEP:=Vector2(0,1.02)
const PORCH:=[Vector2(-3,-32),Vector2(23,-32),Vector2(-13,39.6),Vector2(25,39.6),Vector2(-16,14),Vector2(36,14)]
const GATES:=[Vector2(-3,-40.05),Vector2(23,-40.05),Vector2(-13,31.54),Vector2(25,31.54),Vector2(-16,22.05),Vector2(36,22.05)]
## 按街面实走结果保留路口转折点，避免打烊一瞬间让全街同时做长距离寻路。
## 各条路由店门走到同侧的家门，无需斜穿车道。首项是归家院号。
const HOME_ROUTES:={
	6:[0,[-41.85,-39.15]],7:[1,[-45.15,-36.15],[-41.85,-39.15],[-16.65,-39.75]],
	8:[0,[-45.15,-36.15],[-41.85,-39.15]],9:[0,[-45.15,-36.15],[-41.85,-39.15]],
	10:[4,[-35.55,-5.85],[-29.55,.15],[-29.55,21.75]],11:[4,[-45.15,-11.85],[-35.25,-5.55],[-29.55,21.75]],
	12:[4,[-45.15,18.15],[-29.55,21.75]],13:[4,[-45.15,18.15],[-29.55,21.75]],
	14:[4,[-45.15,18.15],[-29.55,21.75]],15:[4,[-45.15,18.15],[-29.55,21.75]],
	16:[4,[-35.55,21.45],[-29.55,21.75]],17:[4,[-45.15,18.15],[-29.55,21.75]],
	18:[0],20:[1],21:[1],22:[0,[-16.65,-39.75]],23:[1,[36.45,-39.75]],
	25:[2,[-44.85,46.65],[-41.25,32.55],[-26.55,31.65]],26:[2,[-26.55,31.65]],
	27:[3,[40.65,46.05],[38.55,37.35],[38.55,31.65]],28:[3,[42.45,32.55],[38.55,31.65]]
}
var paths:={}
var on_street:={}
var rooms:Node3D
var stalls:=[]
var plan:={}
var prepared:=false

func setup(host:Node3D,stores:Node3D,keepers:Array)->void:
	rooms=stores
	prepared=stores.has_node("Room6/Clerk/Sleeves")
	if not prepared:return
	for id in HOME_ROUTES:
		var h:=Catalog.hours(Shops.cashier(id))
		plan[id]=Vector2(h[0]*60,h[1]*60)
	# 北口的十一台小吃车常开，露天食客与厨师也独立保留。只替换十二家带室内的橱窗。
	for i in 12:
		var old:Node3D=keepers[i]
		stalls.append(old.transform)
		old.hide()
		var body:Node3D=clone_actor(host,i+6)
		body.transform=old.transform

func clone_actor(host:Node3D,id:int)->Node3D:
	if on_street.has(id):return on_street[id]
	var actor:Node3D=rooms.get_node("Room%d/Clerk"%id).duplicate()
	actor.name="Returning%d"%id
	host.add_child(actor)
	on_street[id]=actor
	return actor

static func line(points:PackedVector2Array)->Dictionary:
	var distances:=PackedFloat32Array([0.])
	for i in range(1,points.size()):distances.append(distances[-1]+points[i-1].distance_to(points[i]))
	return {"p":points,"d":distances,"length":distances[-1]}

func route(sim,z:int)->Dictionary:
	if paths.has(z):return paths[z]
	var x:=Shops.counter_x(z)
	var side:=-1. if x>6. else 1.
	var hall:=Vector2(x+side*2.7,2.65)
	var room:=PackedVector2Array([STEP+Vector2(x,0),STEP+Vector2(hall.x,0),hall])
	var aisle:PackedVector2Array=sim.nav.solve(z,hall,Shops.DOOR)
	assert(not aisle.is_empty(),"柜后台阶与正门不通 "+str(z))
	room.append_array(aisle)
	room.append(Vector2(Shops.DOOR.x,7.53))
	var shape:Array=HOME_ROUTES[z]
	var home:int=shape[0]
	var street:=PackedVector2Array([Shops.street(z)])
	for k in range(1,shape.size()):street.append(Vector2(shape[k][0],shape[k][1]))
	street.append(GATES[home])
	street.append(PORCH[home].move_toward(GATES[home],.44))
	var indoors:=line(room)
	var outdoors:=line(street)
	var speed:=1.42+.125*((z*7)%5)
	var pack:=1.78+.42*(z%4)
	var leave:float=pack+indoors.length/1.39
	paths[z]={"room":indoors,"street":outdoors,"home":home,"speed":speed,"pack":pack,
		"leave":leave,"arrive":leave+outdoors.length/speed}
	return paths[z]

static func at_distance(path:Dictionary,d:float,reverse:bool)->Vector3:
	var p:PackedVector2Array=path.p
	var s:PackedFloat32Array=path.d
	var k:=clampi(s.bsearch(d),1,s.size()-1)
	var pt:=p[k-1].move_toward(p[k],maxf(0.,d-s[k-1]))
	var dir:=p[k]-p[k-1]
	var face:=atan2(dir.x,dir.y)
	# 转弯提前半步看向下个路口，脚底仍严格踩在折线上。
	if k+1<p.size() and s[k]-d<.24:
		var q:=p[k+1]-p[k]
		face=lerp_angle(face,atan2(q.x,q.y),smoothstep(-.24,0.,d-s[k]))
	return Vector3(pt.x,face+(PI if reverse else 0.),pt.y)

## 返回值只描述一个实体。上班沿同一路反向进店，开门那一刻已在柜台。
func sample(sim,z:int)->Dictionary:
	var hours:Vector2=plan.get(z,Vector2(0,1440))
	var incoming:bool=sim.minutes<hours.x
	var t:float=hours.x-sim.minutes if incoming else sim.minutes-hours.y
	if t<0.:return {"phase":"serve","t":0.,"inbound":false}
	if t>83.:return {"phase":"home"}
	var path:=route(sim,z)
	if t>path.arrive+.65:return {"phase":"home"}
	if t<path.pack:return {"phase":"pack","t":t/path.pack,"inbound":incoming}
	if t<path.leave:
		var d:float=(t-path.pack)*1.39
		var pose:=at_distance(path.room,d,incoming)
		# 踏台只在路径开头。穿过展台旁的过道时可能再次经过柜台的 x 坐标。
		var h:=.805-.25*(smoothstep(.493,.673,d)+smoothstep(.793,.973,d)+smoothstep(1.093,1.273,d))
		if d<.26:
			pose.y=lerp_angle(0.,pose.y,smoothstep(0.,.26,d))
		if z==27 and d<2.25:
			# 洗衣房的踏板宽 1.19，外侧两级各深 .30。矮脚店员越过棱边后再落身。
			h=.8052
			var hop:=0.
			for i in 3:
				var edge:=.595+i*.30
				h-=.25*smoothstep(edge+.224,edge+.337,d)
				hop+=.034*smoothstep(edge+.14,edge+.225,d)*(1.-smoothstep(edge+.225,edge+.31,d))
			return {"phase":"room","where":Vector3(pose.x,h,pose.z),"angle":pose.y,
				"stride":d,"t":(t-path.pack)/(path.leave-path.pack),"inbound":incoming,"steps":true,"hop":hop}
		return {"phase":"room","where":Vector3(pose.x,h,pose.z),"angle":pose.y,
			"stride":d,"t":(t-path.pack)/(path.leave-path.pack),"inbound":incoming}
	var dist:float=minf(path.street.length,(t-path.leave)*path.speed)
	var pos:=at_distance(path.street,dist,incoming)
	var p:=Vector2(pos.x,pos.z)
	var yard:bool=dist>path.street.d[-2]
	var height:float=.024+sim.nav.street.floor_at(p)
	if yard:height=lerpf(.024,.111,smoothstep(.87,1.31,p.distance_to(GATES[path.home])))
	return {"phase":"street","where":Vector3(p.x,height,p.y),"angle":pos.y,
		"stride":dist,"yard":yard,"inbound":incoming,"t":dist/path.street.length}

static func limbs(actor:Node3D,walk:float,down:float,reach:float)->void:
	var arms:=actor.get_node("Sleeves") as Node3D
	var pivot:=Vector3(0,.32,.06)
	# 放下手臂时前臂往围裙两侧收，手掌留在踏板上方，转身时不扫过后架。
	arms.scale.z=1.-.327*down
	arms.rotation=Vector3(.515*down-.064*reach,walk*.182,0.)
	arms.position=pivot-arms.basis*pivot
	for q in [-1,1]:
		var shoe:=actor.get_node("Left" if q<0 else "Right") as Node3D
		shoe.position=Vector3(0,.077*maxf(.0,q*walk),.133*q*walk)

static func walking(actor:Node3D,state:Dictionary)->void:
	var wave:=sin(state.stride*7.14)*(-1. if state.inbound else 1.)
	if state.has("steps"):
		laundry_steps(actor,state,wave)
		return
	actor.position=state.where+Vector3.UP*(.019*absf(wave))
	actor.rotation=Vector3(0,state.angle,.032*wave)
	limbs(actor,wave,1.,0.)

static func laundry_tail(actor:Node3D,tuck:float)->void:
	# 只在初次进入窄道时按尾网的局部包围盒查找，烘焙批次顺序不影响动作。
	if not actor.has_meta("laundry_tail"):
		if tuck==0.:return
		for child in actor.get_children():
			if child is not MultiMeshInstance3D:continue
			var mm:MultiMesh=child.multimesh
			if mm.instance_count!=1:continue
			var f:=mm.buffer
			var xf:=Transform3D(Vector3(f[0],f[4],f[8]),Vector3(f[1],f[5],f[9]),Vector3(f[2],f[6],f[10]),Vector3(f[3],f[7],f[11]))
			var box:=xf*mm.mesh.get_aabb()
			if box.end.x>.55 and box.end.z<0. and box.position.y>.05:
				actor.set_meta("laundry_tail",child.name)
				break
		if not actor.has_meta("laundry_tail"):return
	var tail:=actor.get_node(NodePath(actor.get_meta("laundry_tail"))) as Node3D
	var root:=Vector3(0,.21,-.17)
	tail.basis=Basis(Vector3.RIGHT,.43*tuck)*Basis(Vector3.BACK,.57*tuck)
	tail.position=root-tail.basis*root

static func laundry_steps(actor:Node3D,state:Dictionary,wave:float)->void:
	var d:float=state.stride
	var flat:=smoothstep(1.6,2.25,d)
	var tuck:=smoothstep(.06,.43,d)*(1.-smoothstep(1.65,2.12,d))
	actor.position=state.where+Vector3.UP*(float(state.hop)+.019*absf(wave)*flat-.0002*flat)
	actor.rotation=Vector3(0,state.angle,.032*wave*flat)
	limbs(actor,wave*flat,1.,0.)
	var arms:=actor.get_node("Sleeves") as Node3D
	var pivot:=Vector3(0,.32,.06)
	arms.rotation.x-=.63*tuck
	arms.position=pivot-arms.basis*pivot
	laundry_tail(actor,tuck)
	# 一级 25 厘米，比整只鞋还高。两脚错开起落，短跳时越过竖面，
	# 落地后脚心锁在同一踏面，避免随身体滑到下一级。
	var travel:float=-1. if state.inbound else 1.
	var lock:=smoothstep(.38,.6,d)*(1.-smoothstep(1.62,1.83,d))
	for q in [-1,1]:
		var shoe:=actor.get_node("Left" if q<0 else "Right") as Node3D
		var shift:float=sin(d*PI/.30)*q
		var swing:=Vector3(0,.04*maxf(0.,shift),.036*shift-.066*tuck)
		var plant:=.505
		var lift:=0.
		for i in 3:
			var edge:=.595+i*.30
			var lead:float=q*travel*(-1. if i%2 else 1.)
			var u:=smoothstep(edge+.123-lead*.018,edge+.322-lead*.012,d)
			plant+=.30*u
			lift+=.046*sin(u*PI)
		swing=swing.lerp(Vector3(-q*.06,lift,(plant-d)*travel-.0655),lock)
		shoe.position=swing.lerp(shoe.position,flat)

func paint_room(sim,z:int,room:Node3D)->void:
	if not prepared:return
	var state:=sample(sim,z)
	var clerk:=room.get_node("Clerk") as Node3D
	var work:=room.get_node("Work") as Node3D
	clerk.visible=state.phase in ["serve","pack","room"]
	work.visible=state.phase=="serve" or (state.phase=="pack" and state.t<.77)
	if z==27 and not state.has("steps"):laundry_tail(clerk,0.)
	if not clerk.visible:return
	if state.phase=="room":
		walking(clerk,state)
		return
	var pack:float=state.t
	var beat:float=sim.time*(7.7 if z==28 else 4.1)
	var guest:bool=sim.people.any(func(a):return a.zone==z and a.busy.begins_with("购物"))
	var mixing:float=(1. if guest else smoothstep(-.22,.42,sin(sim.time*1.9)))*(1.-smoothstep(0.,.47,pack))
	var down:=smoothstep(.69,1.,pack)
	var lean:=sin(pack*PI)
	var dx:=.035*sin(beat*.48)*mixing
	clerk.position=Vector3(Shops.counter_x(z)+dx,.805,1.02)
	clerk.rotation=Vector3(.024*cos(beat)*mixing+.149*lean,0.,.015*sin(beat*.5)*mixing)
	var lift:=.035 if z==28 else (.004 if z==27 else .015)
	var push:=lift*(1.+cos(beat))*mixing
	work.position=Vector3(dx+.036*sin(beat)*mixing,push-.128*smoothstep(.12,.61,pack),.02*sin(beat*.5)*mixing+.174*smoothstep(.28,.66,pack))
	limbs(clerk,0.,down,push*23.)
	if z==16 and work.visible:
		# 田野集的小纸袋直立在掌心之间，不能跟着独立的搅拌轨迹跑出手掌。
		# 掌心中点和袋身握点分别对应 sleeves23 和 workTool10 的 veg 分支。
		var sleeves:=clerk.get_node("Sleeves") as Node3D
		var grip:=clerk.transform*sleeves.transform*Vector3(0,.315,.61)
		work.position=grip-Vector3(Shops.counter_x(z),1.12,1.63)
		work.position.y=maxf(work.position.y,.92-1.063)

func paint_street(sim,host:Node3D,visible:bool)->void:
	if not prepared:return
	for z in plan:
		var actor:Node3D=on_street.get(z)
		if not visible:
			if actor:actor.hide()
			continue
		var state:=sample(sim,z)
		if state.phase=="street":
			if not actor:actor=clone_actor(host,z)
			actor.show()
			walking(actor,state)
		elif z<18 and state.phase!="home":
			actor.show()
			var a:Transform3D=stalls[z-6]
			var t:float=state.t
			var dir:float=signf(a.origin.x+49.)
			var door:=Shops.street(z)
			if state.phase=="room":
				# 透过真实店面看到的离柜路线。先退到货架前，再穿过本店的门洞。
				var depth:=smoothstep(.0,.22,t)
				var across:=smoothstep(.19,.68,t)
				var out:=smoothstep(.68,1.,t)
				var step:=sin(t*43.)*(-1. if state.inbound else 1.)
				actor.position=Vector3(lerpf(a.origin.x+dir*.29*depth,door.x,out),lerpf(lerpf(a.origin.y,.258,depth),.024,out)+.022*absf(step),lerpf(a.origin.z,door.y,across))
				actor.rotation=Vector3(0,lerp_angle(0. if dir<0. else PI,-dir*PI*.5,smoothstep(.53,.75,t))+(PI if state.inbound else .0),step*.025)
				limbs(actor,step,1.,0.)
			else:
				actor.position=a.origin
				actor.rotation=Vector3(.035*sin(sim.time*2.7+z)+.128*sin(t*PI),-dir*PI*.5+.102*cos(sim.time*1.4+z),0.)
				limbs(actor,.0,smoothstep(.65,1.,t),.43*sin(sim.time*3.1+z))
		elif actor:actor.hide()
