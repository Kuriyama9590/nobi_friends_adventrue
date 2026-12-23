extends RefCounted
## 服装使用角色局部坐标，衣身、下装与头饰分别跟随自己的关节。
const Cloth=preload("res://nobi_study/cloth.gdshader")
const Edge=preload("res://nobi_study/edge.gdshader")
const Designs=preload("res://nobi_study/atelier/designs.gd")
const Winter=preload("res://nobi_study/winter_clothes.gd")
const CREAM="fff1ce"
const GOLD="ffbd43"
const RED="d62e43"
const PINE="12735e"
const BROWN="633336"
const WOOL=["",RED,"b67144",PINE,"639ada","bf3652"]
const TRIM=["",CREAM,"ffe1af","beec9b","e7f5ff",CREAM]
const DOWN={"Nobi":"e67992","Bobo":"416c9e","Bibi":"87c5be","Banban":"9d84c7","Yesbi":"357f95"}
const PLACE=["","Coat","Hat","Scarf","Bottom","HatRight"]
var fruit:=false
var girl:=false
var hero:String
var cloth:Node3D
var materials:={}
var unit:=SphereMesh.new()

func _init() -> void:
	unit.radius=1.
	unit.height=2.
	unit.radial_segments=24
	unit.rings=14

func change(actor:Node3D,slot:int,id:int) -> void:
	hero=actor.hero
	fruit=hero=="Yesbi"
	girl=hero in ["Nobi","Bibi","Banban"]
	var top:=slot==2 or slot==5
	var joint:Node3D=actor.root_joint if fruit else actor.parts.head if top else actor.parts.body
	var old:=joint.get_node_or_null(PLACE[slot])
	if old:old.free()
	if not id:return
	if id>=21:
		cloth=null
		Designs.dress(self,actor,slot,joint,id)
		return
	if id==20:
		cloth=null
		Winter.dress(self,actor,slot,joint)
		return
	cloth=Node3D.new()
	cloth.name=PLACE[slot]
	joint.add_child(cloth)
	match slot:
		1:_coat(id)
		2,5:_hat(id,-1 if slot==2 else 1)
		3:_scarf(id)
		4:_bottom(id)

func _add(mesh:Mesh,color:String,edge:float=0.,pattern:=0,accent:=CREAM) -> MeshInstance3D:
	var obj:=MeshInstance3D.new()
	var key:=[color,edge,pattern,accent]
	if not materials.has(key):
		var mat:=ShaderMaterial.new()
		mat.shader=Cloth
		mat.set_shader_parameter("dye",Color(color))
		mat.set_shader_parameter("trim",Color(accent))
		mat.set_shader_parameter("weave",pattern)
		if edge>0.:
			var line:=ShaderMaterial.new()
			line.shader=Edge
			line.set_shader_parameter("thickness",edge)
			mat.next_pass=line
		materials[key]=mat
	obj.mesh=mesh
	obj.material_override=materials[key]
	cloth.add_child(obj)
	return obj

func _ball(p:Vector3,size:Vector3,color:String,tilt:=0.) -> MeshInstance3D:
	var obj:=_add(unit,color,0.,6 if color==GOLD else 0)
	obj.position=p
	obj.rotation.z=tilt
	obj.scale=size
	return obj

func _stem(a:Vector3,b:Vector3,r:float,color:String) -> void:
	var link:=_ball((a+b)/2.,Vector3(r,a.distance_to(b)*.5+r,r),color)
	link.quaternion=Quaternion(Vector3.UP,(b-a).normalized())

# 每圈参数为高度、横向半径、前后半径、横向偏移。裙褶随布料向下展开。
func _sew(rows:Array,color:String,weave:=0,accent:=CREAM,fold:=0.,edge:=.74) -> MeshInstance3D:
	const N=80
	var v:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var norms:=PackedVector3Array()
	for i in rows.size():
		var r:Array=rows[i]
		var y:float=(r[0]-rows[0][0])/maxf(1.,rows[-1][0]-rows[0][0])
		for j in N+1:
			var u:=float(j)/N
			var a:=TAU*(u-.5)
			var pleat:=fold*(1.-y)*cos(16.*a)
			v.append(Vector3((r[1]+pleat)*sin(a)+(float(r[3]) if r.size()>3 else 0.),r[0]+.43*pleat,(r[2]+pleat)*cos(a)))
			uv.append(Vector2(u,y))
			if i>0 and j>0:
				var m:=v.size()-1
				indices.append_array([m-N-2,m-1,m-N-1,m-N-1,m-1,m])
	for i in rows.size():
		for j in N+1:
			var arc:=v[i*(N+1)+(j+1)%N]-v[i*(N+1)+(j+N-1)%N]
			var up:=v[mini(i+1,rows.size()-1)*(N+1)+j]-v[maxi(i-1,0)*(N+1)+j]
			norms.append(arc.cross(up).normalized())
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=norms
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return _add(mesh,color,edge,weave,accent)

func _bow(p:Vector3,color:String,scale_factor:float) -> void:
	for side in [-1,1]:
		_ball(p+Vector3(8*side,1,0)*scale_factor,Vector3(9,7,5)*scale_factor,color,side*.32)
	_ball(p+Vector3.BACK*4.*scale_factor,Vector3(5,5,4)*scale_factor,GOLD)

func _holly(p:Vector3) -> void:
	for sign_x in [-1,1]:
		_ball(p+Vector3(sign_x*7,6,0),Vector3(5,12,3),"298364",-sign_x*.92)
	for pt in [Vector3(-4,0,3),Vector3(4,0,3),Vector3(0,-5,4)]:
		_ball(p+pt,Vector3.ONE*4.7,RED)

func _coat(id:int) -> void:
	var color:String=DOWN[hero] if id==4 else WOOL[id]
	var trim:String=TRIM[id]
	if fruit:
		_sew([[-81,26,27],[-75,41,37],[-61,55,47],[-44,61,52],[-37,61,52],[-35,55,49]],color,[0,0,3,0,5,1][id],trim)
		_sew([[-81,28,29],[-79,38,35],[-73,45,41],[-72,42,40]],trim,5)
		if id!=5:
			_ball(Vector3(0,-53,49),Vector3(6,6,4),GOLD)
		return
	# 底边回折在肚子下。下装腰头盖过这条边，单穿时仍有完整下摆。
	if id==4:
		_sew([[-24,57,40],[-21,64,46],[-16,67,49],[-10,65,47],[-8,64,46],[-4,69,50],[1,69,50],[6,65,47],[8,64,46],[12,68,48],[18,67,46],[23,60,41],[25,51,36]],color,5)
		_ball(Vector3(0,0,48),Vector3(1.65,22,2),trim)
		_ball(Vector3(0,5,51),Vector3(3,4,1.8),GOLD)
		for sign_x in [-1,1]:
			_ball(Vector3(34*sign_x,-8,41),Vector3(2.4,8,2.6),trim,.62*sign_x)
		return
	_sew([[-23,56,40],[-21,62,45],[-15,64,46],[0,64,46],[15,63,44],[22,58,42],[25,50,35]],color,[0,0,3,0,0,1][id],trim)
	_sew([[-24,53,39],[-23,62,44],[-20,65,47],[-16,65,47],[-15,64,46]],trim,5)
	if id==5:return
	if id==1:
		# 白绒小翻领贴在衣身前片，两侧顺肩膀弯下。
		for side in [-1,1]:
			var collar:=_ball(Vector3(19*side,13,43),Vector3(19,6.2,5),CREAM,side*.17)
			collar.rotation.y=.25*side
		_sew([[-14,64,46],[-13,65,47],[-6,65,47],[-5,64,46]],"502c33")
		_ball(Vector3(0,-9.5,49),Vector3(9,6,2.8),GOLD)
		_ball(Vector3(0,-9.5,51),Vector3(5.5,3,2),BROWN)
	if id==2:
		_ball(Vector3(0,0,44),Vector3(24,18,4),trim)
	if id==3:
		for i in range(-2,3):
			_ball(Vector3(i*17,11,44-i*i*1.7),Vector3(10,9 if i%2==0 else 13,4),trim,-.23*i)
	if girl:
		_bow(Vector3(0,7,48),RED if id!=1 else "7e1630",1.05)
	else:
		for x in [-9.,9.]:
			for y in [-1,9]:
				_ball(Vector3(x,y,47),Vector3(3.,3.,2.6),GOLD)

func _bottom(id:int) -> void:
	var pants:=id in [1,2]
	var color:String=["","2c4663","824438",RED,"235951"][id]
	if fruit:
		_sew([[-94,9,9],[-90,25,23],[-80,41,37],[-71,49,43],[-69,47,42]],color,5)
		if pants:
			for x in [-1,1]:
				_ball(Vector3(23*x,-82,6),Vector3(17,12,21),color)
		return
	if pants:
		_sew([[-31,35,27],[-28,49,38],[-24,61,44],[-19,65,48],[-14,66,48],[-12,63,46]],color,5)
		for x in [-1,1]:
			_ball(Vector3(36*x,-20,13),Vector3(26,10,30),color)
			_ball(Vector3(34*x,-20,41),Vector3(9,1.6,2.7),"c19258",.4*x)
		_sew([[-17,66,48],[-16,67,49],[-12,67,49],[-11,61,44]],BROWN)
		_ball(Vector3(0,-14,49),Vector3(5,2.8,1.),GOLD)
	else:
		_sew([[-26,71,51],[-24,75,54],[-22,74,54],[-15,70,51],[-9,66,48],[-8,63,46]],color,2 if id==4 else 0,"273456",2.)
		_sew([[-28,66,46],[-27,74,54],[-25,77,56],[-22,77,56],[-21,74,54]],CREAM if id==3 else GOLD,0,CREAM,1.8)
		_sew([[-12,67,49],[-11,68,50],[-8,68,50],[-7,64,46]],"872138" if id==3 else "163f38")
		_ball(Vector3(0,-10,50),Vector3(6,4,2.6),GOLD)

func _scarf(id:int) -> void:
	var color:String=["","bd213e","1b8677","f6d295"][id]
	var accent:String=["","ffd083",CREAM,"b97548"][id]
	if fruit:
		_sew([[-49,59,50],[-46,65,55],[-39,66,56],[-35,63,54],[-34,55,49]],color,2,accent)
		_ball(Vector3(23,-54,50),Vector3(9,16,4),color,.34)
		_ball(Vector3(29,-66,45),Vector3(7,5,5),accent)
		return
	_sew([[0,59,43],[1,67,49],[5,70,51],[10,69,50],[13,67,49],[16,69,49],[21,65,46],[23,54,41]],color,2 if id==1 else 5,accent)
	_sew([[2,68,50],[3,70,51],[5,70,51]],accent,0,CREAM,0.,0.)
	var knot:=Node3D.new()
	knot.name="Drop"
	knot.position=Vector3(21,9,50)
	cloth.add_child(knot)
	var band:=cloth
	cloth=knot
	var tail:=_sew([[-16,8,3.5],[-15,10,4],[13,10,4],[16,8,3]],color,2 if id==1 else 5,accent)
	tail.position=Vector3(7,-12,0)
	tail.rotation.z=.36
	for i in 5:
		_ball(Vector3(5+4*i,-29+i*1.46,0),Vector3(1.9,5,2),accent,.36)
	cloth=band
	_ball(Vector3(21,9,50),Vector3(13,10,7),color)
	_ball(Vector3(22,9,56),Vector3(4,4,3),GOLD)

func _hat(id:int,side:int) -> void:
	var folded:=hero=="Bibi" and side==1
	var topper:=id<=4
	var x:=side*(43. if hero=="Banban" else 40.)
	var h:=76. if hero=="Banban" else 78.
	if folded:h=72.
	cloth.position=Vector3(x,h,9. if folded else -2.)
	cloth.rotation.z=-side*.20
	if fruit:
		cloth.position=Vector3(39*side,45,21)
		cloth.scale=Vector3.ONE*.62
		if id==4:
			# Yesbi 的针织帽落在前额中央，叶子在帽后摆动。只收短前后深度，帽檐贴住额头。
			cloth.position=Vector3(0,49,24)
			cloth.rotation=Vector3(.06,0,0)
			cloth.scale.z=.51
	if topper:
		if id==2:
			cloth.position.y+=9.
			cloth.position.z+=16.
			var base:=Vector3(0,0,0)
			var bend:=Vector3(12*side,29,0)
			_stem(base,bend,6.,BROWN)
			_stem(bend,Vector3(12*side,51,0),5.4,BROWN)
			_stem(bend,Vector3(29*side,43,0),5.2,BROWN)
			_stem(Vector3(6*side,16,0),Vector3(-10*side,33,1),5.,BROWN)
			_ball(Vector3(17*side,-2,6),Vector3(10,23,9),"a05936",-side*.9)
			_ball(Vector3(19*side,0,11),Vector3(6,15,6),"f6baa0",-side*.9)
			_holly(Vector3(0,1,24))
			return
		var color:String=DOWN[hero] if id==4 else WOOL[id]
		var trim:String=TRIM[id]
		if id==4:
			_sew([[-5,42,47],[6,43,49],[18,39,42],[29,32,35],[36,22,26],[39,9,12],[40,1,1]],color,1,CREAM)
			_ball(Vector3(0,42,0),Vector3.ONE*14,CREAM).name="Pom"
		else:
			var sign_x:=float(side)
			_sew([[-6,41,46],[6,40,45],[18,34,36,4*sign_x],[31,26,26,12*sign_x],[41,18,17,24*sign_x],[45,12,10,33*sign_x],[46,5,5,36*sign_x],[46.5,.1,.1,37*sign_x]],color,4 if id==3 else 0,"78b14d")
			_stem(Vector3(29*side,36,0),Vector3(48*side,31,0),11.,color)
			_ball(Vector3(52*side,26,0),Vector3.ONE*13.5,GOLD if id==3 else CREAM).name="Pom"
		_sew([[-12,37,41],[-10,44,48],[-6,47,52],[2,47,52],[7,44,49],[8,39,43]],trim,5)
		if id==1:_holly(Vector3(-5*side,0,51))
		return
	# 前置挂件沿耳面落位，不挤入耳沟。垂耳正面更靠前。
	cloth.position=Vector3(side*54,59,53)
	if folded:cloth.position=Vector3(59,52,89)
	if fruit:cloth.position=Vector3(39*side,36,34)
	cloth.rotation.y=side*.25
	if folded:
		cloth.position.z+=1.
	# 发夹底座穿入毛面。侧视只看到一圈金边，挂饰不悬空。
	_ball(Vector3(0,1,-5),Vector3(6,6,11),GOLD)
	if id==5:
		for s in [-1,1]:
			_ball(Vector3(9*s,-11,-1),Vector3(6,13,3),RED,.42*s)
		_bow(Vector3.ZERO,RED,1.65)
	elif id==6:
		_holly(Vector3(0,8,0))
		_stem(Vector3(0,6,0),Vector3(0,-7,5),2.,BROWN)
		_ball(Vector3(0,-10,6),Vector3(12,12,11),GOLD)
		_ball(Vector3(0,-14,16),Vector3(2.5,3,2),BROWN)
	else:
		for i in 3:
			var v:=Vector3(cos(PI*i/3.),sin(PI*i/3.),0.)
			_stem(-17.*v,17.*v,2.8,CREAM)
			for sign_x in [-1,1]:
				_ball(v*sign_x*17.,Vector3.ONE*4.1,CREAM)
		_ball(Vector3.BACK*3.,Vector3.ONE*6.,GOLD)


# 帽球、围巾末端相对固定的帽檐和绳结错半拍。直接按时间求值，暂停和回放不会漂移。
func follow(actor:Node3D,t:float,action:String) -> void:
	var head:Node3D=actor.root_joint if actor.hero=="Yesbi" else actor.parts.head
	var body:Node3D=actor.root_joint if actor.hero=="Yesbi" else actor.parts.body
	var pulse:=.18*sin(TAU*t/3.2)
	match action:
		"walk":pulse=sin(TAU*t/.4-.83)
		"dance":pulse=sin(TAU*t/1.2-.6)*1.6
		"hop":
			var x:=fmod(t,1.65)
			pulse=sin(PI*clampf((x-.24)/.95,0.,1.))*sin((x-.34)*10.)*2.
		"wave","clap":pulse=.55*sin(12.*t)
	for path in ["Hat/Pom","HatRight/Pom"]:
		var pom:=head.get_node_or_null(path) as MeshInstance3D
		if pom:
			var upright:=is_zero_approx(pom.position.x)
			pom.position.y=(42. if upright else 26.)+pulse*2.5
			pom.position.z=pulse*2.
	var end:=body.get_node_or_null("Scarf/Drop") as Node3D
	if end:
		end.rotation.z=.15*pulse
		end.rotation.x=-.07*absf(pulse)
