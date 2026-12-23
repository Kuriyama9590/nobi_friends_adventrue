extends Node3D
## 与原机台同一坐标。两套支架复用模型和着色器，比赛时只更新杆件和脚下阴影。
const Surface=preload("res://snow_street/hockey_gear.gdshader")
const CENTER:=Vector3(-52.,0.,-69.21)
const TOP:=.929
var grips:=[]
var mats:Array[ShaderMaterial]=[]
var materials:={}

func piece(parent:Node3D,mesh:Mesh,p:Vector3,dimensions:Vector3,hex:String)->MeshInstance3D:
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	var key:=hex+str(mesh is BoxMesh)
	var is_mat:=hex=="2e4956"
	if is_mat or not materials.has(key):
		var mat:=ShaderMaterial.new()
		mat.shader=Surface
		mat.set_shader_parameter("tint",Color(hex))
		mat.set_shader_parameter("panel",mesh is BoxMesh)
		var finish:=0
		if hex in ["543a39","a06d47","794d38","43303a"]:finish=1
		if is_mat:
			finish=2
			mats.append(mat)
		if hex in ["f3cf88","ce9e59","935124","f0bf73"]:finish=3
		mat.set_shader_parameter("finish",finish)
		materials[key]=mat
	item.material_override=materials[key]
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	item.position=p
	item.scale=dimensions
	return item

# 两端站台中心沿球桌纵轴对称。面板、橡胶防滑条、包边及前踏步共用网格。
func build()->void:
	name="HockeyStage"
	var block:=BoxMesh.new()
	var ball:=SphereMesh.new()
	ball.radial_segments=18
	ball.rings=8
	var tube:=CylinderMesh.new()
	tube.height=1.
	tube.radial_segments=18
	for side in 2:
		var accent:String="2989a6" if side==0 else "c64543"
		var rim:String="94dada" if side==0 else "f2ac7c"
		var base:=Node3D.new()
		base.name="Platform"+str(side)
		add_child(base)
		base.position=Vector3(CENTER.x+(-2.515 if side==0 else 2.515),0.,CENTER.z)
		for q in [-1.,1.]:
			for r in [-1.,1.]:
				piece(base,block,Vector3(q*.36,.457,r*.986),Vector3(.096,.804,.096),"293848")
				piece(base,block,Vector3(q*.36,.1,r*.986),Vector3(.126,.082,.126),"142635")
			piece(base,block,Vector3(q*.36,.33,0),Vector3(.075,.085,2.02),"794d38")
			piece(base,block,Vector3(0,.738,q*.985),Vector3(.78,.182,.075),"794d38")
		piece(base,block,Vector3(0,.829,0),Vector3(.893,.086,2.262),"43303a")
		piece(base,block,Vector3(0,.866,0),Vector3(.91,.056,2.282),accent)
		piece(base,block,Vector3(0,.9,0),Vector3(.894,.014,2.252),rim)
		piece(base,block,Vector3(0,TOP-.013,0),Vector3(.842,.026,2.194),"2e4956")
		for q in [-1.,1.]:
			for r in [-1.,1.]:
				piece(base,ball,Vector3(q*.382,TOP,r*1.044),Vector3(.034,.01,.034),"ce9e59")
		for j in 2:
			var h:=.342+.287*j
			piece(base,block,Vector3(0,.055+(h-.055)*.5,1.673-.32*j),Vector3(.74,h-.055,.322),"543a39")
			piece(base,block,Vector3(0,h,1.673-.32*j),Vector3(.784,.051,.351),"a06d47")
			piece(base,block,Vector3(0,h+.026,1.814-.32*j),Vector3(.72,.004,.024),"f0bf73")
		# 机台配有儿童短柄。圆头咬住原拍，握把由实际关节定位，杆身对齐两端。
		var grip:=Node3D.new()
		grip.name="Grip"+str(side)
		self.add_child(grip)
		var pieces:={}
		for part in ["Joint","Shaft","Ring","Handle","Cap"]:
			var item:MeshInstance3D=piece(grip,ball if part in ["Joint","Cap"] else tube,Vector3.ZERO,Vector3.ONE,{"Joint":accent,"Shaft":"f3cf88","Ring":"935124","Handle":accent,"Cap":rim}[part])
			item.name=part
			pieces[part]=item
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
