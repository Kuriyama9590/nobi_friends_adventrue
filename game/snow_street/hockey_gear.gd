extends Node3D
## 与原机台同一坐标。两套支架复用模型和着色器，比赛时只更新杆件和脚下阴影。
const Surface=preload("res://snow_street/hockey_gear.gdshader")
const CENTER:=Vector3(-52.,0.,-69.21)
const TOP:=.929
var grips:=[]
var mats:Array[ShaderMaterial]=[]
var materials:={}

const Library=preload("res://snow_street/winter_library.gd")
const HomeProps=preload("res://snow_street/library/home_props.res")

# 踏台与手柄共用一套造型。两位玩家各自控制脚下的防滑垫，其余材质按颜色和表面复用。
func _surface(role:String,side:int)->ShaderMaterial:
	var panel:=role.begins_with("Board")
	var hex:=role.substr(5)
	if hex=="Accent":hex="2989a6" if side==0 else "c64543"
	if hex=="Rim":hex="94dada" if side==0 else "f2ac7c"
	var key:=hex+str(panel)
	var rubber:=hex=="2e4956"
	if not rubber and materials.has(key):return materials[key]
	var mat:=ShaderMaterial.new()
	mat.shader=Surface
	mat.set_shader_parameter("tint",Color(hex))
	mat.set_shader_parameter("panel",panel)
	var finish:=0
	if hex in ["543a39","a06d47","794d38","43303a"]:finish=1
	if rubber:
		finish=2
		mats.append(mat)
	if hex in ["f3cf88","ce9e59","935124","f0bf73"]:finish=3
	mat.set_shader_parameter("finish",finish)
	materials[key]=mat
	return mat

func _piece(label:String,title:String,side:int)->Node3D:
	var palette:={}
	var models:Dictionary=HomeProps.get_meta("models")
	for record:Dictionary in models[label]:
		for surface:Array in record.parts:
			var role:String=surface[1]
			if not palette.has(role):palette[role]=_surface(role,side)
	var result:=Library.make(HomeProps,label,palette)
	result.name=title+str(side)
	add_child(result)
	return result

func build()->void:
	name="HockeyStage"
	for side in 2:
		var base:=_piece("冰球踏台","Platform",side)
		base.position=Vector3(CENTER.x+(-2.515 if side==0 else 2.515),0.,CENTER.z)
		var grip:=_piece("冰球短柄","Grip",side)
		var pieces:={}
		for part in ["Joint","Shaft","Ring","Handle","Cap"]:
			pieces[part]=grip.get_node(part)
		grips.append(pieces)
	hide()

func place(side:int,hand:Vector3,top:Vector3,pos:Vector3,ratio:float)->void:
	mats[side].set_shader_parameter("feet",Vector3(pos.x,ratio,pos.z))
	var g:Dictionary=grips[side]
	var stem:=hand-top
	var d:=stem.length()
	var dir:=stem.normalized()
	var rot:=Basis(Quaternion(Vector3.UP,dir))
	var radius:=.058*ratio
	var length:=.146*ratio
	g.Joint.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(.112,.087,.112)),top)
	g.Shaft.transform=Transform3D(rot*Basis.from_scale(Vector3(.039*ratio,d,.039*ratio)),top+stem*.5)
	g.Ring.transform=Transform3D(rot*Basis.from_scale(Vector3(radius+.003,.023,radius+.003)),hand-dir*length*.54)
	g.Handle.transform=Transform3D(rot*Basis.from_scale(Vector3(radius,length,radius)),hand)
	g.Cap.transform=Transform3D(rot*Basis.from_scale(Vector3(radius+.006,.036,radius+.006)),hand+dir*length*.5)
