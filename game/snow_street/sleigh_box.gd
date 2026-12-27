extends Node3D
## 红礼盒、八音盒、雪橇与窗景都取自 sleigh_props.blend。
const Shop=preload("res://snow_street/fitting_room.gd")
const Library=preload("res://snow_street/winter_library.gd")
static var _assets:Resource
var parcel:Node3D
var bow:Node3D
var house:Node3D
var dial:Node3D
var door:Node3D
var trail:Node3D
var lamps:Array[Node3D]=[]
var sparks:Array[Node3D]=[]

# 只在看到这段故事或相应的礼物时装入。
static func assets()->Resource:
	if not _assets:
		_assets=load("res://snow_street/library/sleigh_props.res")
	return _assets

static func attach(root:Node3D,label:String,mats:Dictionary)->void:
	Library.mount(root,assets(),label,{},mats)

static func film(label:String,paint:Material)->MeshInstance3D:
	return Library.single(assets(),label,{},{"film":paint})

static func at(p:Node3D,label:String,point:=Vector3.ZERO)->Node3D:
	var n:=Node3D.new()
	n.name=label
	p.add_child(n)
	n.position=point
	return n

func build(paper:=true,custom:Dictionary={})->void:
	var mats:=custom if not custom.is_empty() else Shop._make_mats(.95)
	if paper:
		parcel=Library.make(assets(),"窗台红礼盒",mats)
		add_child(parcel)
		bow=parcel.get_node("GoldRibbon")
	house=Library.make(assets(),"雪屋八音盒",mats)
	add_child(house)
	door=house.get_node("TinyShutter")
	dial=house.get_node("Wind")
	trail=house.get_node("ShootingStar")
	for i in 5:lamps.append(house.get_node("Light%d"%i))
	for j in 9:sparks.append(trail.get_node("Glint%d"%j))
	show_box(0. if paper else 1.,0.,0.)

func show_box(opening:float,wind:float,last:float,soft:=false)->void:
	if parcel:
		parcel.visible=opening<1.
		var shrink:=maxf(.001,1.-smoothstep(.43,1.,opening))
		parcel.scale=Vector3(1.,shrink,1.)
		bow.visible=opening<.52
		bow.scale=Vector3.ONE*maxf(.001,1.-smoothstep(.22,.54,opening))
		bow.rotation.y=opening*2.6
		bow.position.y=.495+sin(opening*PI)*.077
	house.visible=opening>.1
	if not house.visible:return
	house.position.y=0. if soft else .084*sin(PI*opening)
	dial.rotation.z=-PI*smoothstep(.0,.53,wind)
	door.rotation.y=-1.96*smoothstep(0.,.49,last)
	for i in 5:lamps[i].visible=last>.21 if i==4 else wind>.17+.38*i
	trail.visible=last>.23 and last<3.3
	if trail.visible:
		for j in sparks.size():
			var k:=clampf((last-.26-.049*j)*.62,0.,1.)
			if soft:k=.72-j*.054
			sparks[j].position=Vector3(lerpf(-.295,.313,k),.347+.148*sin(k*PI),.15)
			sparks[j].rotation.z=k*1.32+j
			sparks[j].scale=Vector3.ONE*maxf(.001,smoothstep(0.,.17,k)*(1.-smoothstep(.85,1.,k)))
