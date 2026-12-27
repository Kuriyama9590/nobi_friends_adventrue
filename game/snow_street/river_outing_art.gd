extends RefCounted
## 直接使用手部挂点、地面和水面标高；提竿和小聚结束以后立刻收起道具。
const River=preload("res://snow_street/river_days.gd")
const Park=preload("res://snow_street/river_park.gd")
const SEATS:=[Vector2(0.,-.81),Vector2(-1.17,-.58),Vector2(1.17,-.58),Vector2(-1.28,.62),Vector2(1.28,.62)]
const COLORS:=["c44b44","3d937e","487bad"]
const Library=preload("res://snow_street/winter_library.gd")
const Assets=preload("res://snow_street/library/outing.res")
const SERVICES:=["Tea","Bowls","Tray"]
var rod:Node3D
var pole:Array[Node3D]=[]
var line:Array[Node3D]=[]
var float_root:Node3D
var reel:Node3D
var mat:Node3D
var china:Array[Node3D]=[]
var cloth:=ShaderMaterial.new()
var _materials:Dictionary={}
var _rest_scale:Dictionary={}
var _grip:Vector3
var _reel_offset:Vector3

static func pose(sim,i:int,loc:Vector3)->Dictionary:
	var river:River=sim.days.river
	var t:float=sim.time
	var pose:={}
	var center:=loc
	var angle:=0.
	var pitch:=0.
	var cel:="smile"
	if river.fisher==i:
		var cast:=1.-smoothstep(.0,.52,river.waited)
		var pull:=0. if not river.biting() else (.5+.5*cos(11.*river.waited))
		angle=1.45
		pitch=-.08*cast+.03*pull
		var hand:=Vector3(-9.,11.+13.*pull+26.*cast,39.-18.*cast)
		pose.right_hand=Transform3D(Basis(Vector3.RIGHT,-.38),hand)
		pose.left_hand=Transform3D(Basis.IDENTITY,Vector3(13.,7.+7.*pull,28.))
		pose.head=Transform3D(Basis(Vector3.RIGHT,.073-.106*pull),Vector3.UP*3.*pull)
		if pull>.22:cel="beam"
	elif i in river.party:
		var n:int=river.party.find(i)
		var seat:Vector2=River.PAVILION+SEATS[n]
		var f:=smoothstep(0.,.52,t-river.since)
		var eating:=0. if river.serving!=i else smoothstep(0.,.4,t-river.snack_at)*(1.-smoothstep(1.59,2.44,t-river.snack_at))
		var reach:=eating*(.5+.5*cos((t-river.snack_at)*3.6))
		angle=lerp_angle(sim.people[i].face,atan2(-SEATS[n].x,-SEATS[n].y)*.78,f)
		center=loc.lerp(Vector3(seat.x,.036,seat.y),f)
		center.y+=.071*sin(f*PI)
		pitch=.025*sin(t*1.8+i)+.04+.08*reach
		for side in [-1,1]:
			var key:="left_" if side<0 else "right_"
			pose[key+"foot"]=Transform3D(Basis(Vector3.RIGHT,-.75*f),Vector3(0.,5.,23.)*f)
			pose[key+"hand"]=Transform3D(Basis.IDENTITY,Vector3(-12.*side*reach,8.+32.*reach,24.+19.*reach)*f)
		if eating>.3:cel="beam"
	else:return {}
	return {"center":center,"angle":angle,"pitch":pitch,"pose":pose,"cel":cel}

## 母版 artwork/winter/library/outing.blend。材质槽沿用旧模型的无光照色。
func _model(art,key:String)->Node3D:
	if _materials.is_empty():
		cloth.shader=preload("res://snow_street/river_mat.gdshader")
		_materials["blanket"]=cloth
		var models:Dictionary=Assets.get_meta("models")
		for records:Array in models.values():
			for record:Dictionary in records:
				for part:Array in record.parts:
					var role:String=part[1]
					if _materials.has(role) or not role.begins_with("ink_"):continue
					var hex:=role.trim_prefix("ink_")
					if not art.mats.has(hex):
						var ink:=StandardMaterial3D.new()
						ink.albedo_color=Color(hex)
						ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
						art.mats[hex]=ink
					_materials[role]=art.mats[hex]
	return Library.make(Assets,key,_materials)

func _tackle(art)->void:
	rod=_model(art,"RodAndFloat")
	art.add_child(rod)
	reel=rod.get_node("Reel")
	float_root=rod.get_node("Float")
	for n in 5:pole.append(rod.get_node("Pole%02d"%(n+1)) as Node3D)
	for n in 8:line.append(rod.get_node("Line%02d"%(n+1)) as Node3D)
	# 母版以右手为原点。固定原始横截面，动画只跟随两端位置与长度。
	for segment:Node3D in pole+line:_rest_scale[segment]=segment.scale
	_grip=pole[0].position-pole[0].basis.y*.5
	_reel_offset=reel.position

func _link(node:Node3D,a:Vector3,b:Vector3)->void:
	var axis:=b-a
	node.visible=axis.length_squared()>.00001
	if not node.visible:return
	node.position=(a+b)*.5
	var stretch:Vector3=_rest_scale[node]
	stretch.y=axis.length()
	node.basis=Basis(Quaternion(Vector3.UP,axis.normalized())).scaled_local(stretch)

func _fish(art,entry:River)->void:
	if not rod:_tackle(art)
	rod.show()
	var m=art.models[entry.fisher]
	var start:Vector3=m.parts.right_hand.global_position
	var cast:=smoothstep(0.,.49,entry.waited)
	var nibble:=smoothstep(entry.delay-.64,entry.delay,entry.waited)
	var dip:float=(.035+.065*nibble)*sin(10.*entry.waited)-.12*nibble
	var tip:=start+Vector3(1.06*cast+.09,.88-.45*cast+dip,.12)
	var drift:=minf(.24,entry.waited*.03)
	var splash:=Vector3(Park.shore_x(entry.launch.y)+1.51,Park.WATER_Y+.06+dip,entry.launch.y-.24+drift)
	var bulb:=start.lerp(splash,cast)+Vector3.UP*1.13*sin(PI*cast)
	float_root.position=bulb
	var prev:=start+_grip
	reel.position=start+_reel_offset
	for n in pole.size():
		var t:=float(n+1)/pole.size()
		var point:=start.lerp(tip,t)+Vector3.UP*sin(t*PI)*(.11+nibble*.14)
		_link(pole[n],prev,point)
		prev=point
	for n in line.size():
		var t:=float(n+1)/line.size()
		var point:=tip.lerp(bulb,t)-Vector3.UP*sin(PI*t)*.084
		_link(line[n],prev,point)
		prev=point

func _blanket(art)->void:
	mat=_model(art,"FamilyPicnic")
	mat.position=Vector3(River.PAVILION.x,.018,River.PAVILION.y)
	art.add_child(mat)
	for key in SERVICES:
		var service:=_model(art,key)
		mat.add_child(service)
		china.append(service)

func paint(art,zone:int,dressing:bool)->void:
	var entry:River=art.sim.days.river
	var outside:=zone==0 and not dressing
	var using_rod:=outside and entry.fisher>=0
	if rod:rod.visible=using_rod
	if using_rod:_fish(art,entry)
	var picnic:=outside and entry.host>=0
	if mat:mat.visible=picnic
	if picnic:
		if not mat:_blanket(art)
		mat.show()
		cloth.set_shader_parameter("dye",Color(COLORS[entry.mat]))
		cloth.set_shader_parameter("dusk",art.get_parent().dusk)
		for n in china.size():china[n].visible=n==entry.dishes
