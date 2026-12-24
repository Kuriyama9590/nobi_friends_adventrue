extends Node3D
## 书脊沿 Z，+Y 是内页正面。三种尺寸共用封面、跨页与书签。
## 右页绕书脊翻起，背面印着下一幅的左半页。两面的 UV 固定在纸上。
const NIGHT:=0
const MORNING:=1
const HONEY:=2
const PRINTS:=[
	preload("res://snow_street/bear_spread0.res"),
	preload("res://snow_street/bear_spread1.res"),
	preload("res://snow_street/bear_spread2.res")
]
const WIDTH:=.201
const HEIGHT:=.229
const BASE:=.0428
const OPEN:=.11
const RIBS:=17
const ROWS:=11
var left:MeshInstance3D
var right:MeshInstance3D
var leaf:MeshInstance3D
var back:MeshInstance3D
var first:=-1
var next:=-1
var progress:=-1.
var breeze:=.0
const GRIP:=Vector3(.142,.067,.129)
var thumb:=GRIP

static func _shape(parent:Node3D,pos:Vector3,size:Vector3,color:String,round_shape:=false)->MeshInstance3D:
	var obj:=MeshInstance3D.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(color)
	obj.mesh=SphereMesh.new() if round_shape else BoxMesh.new()
	obj.material_override=mat
	parent.add_child(obj)
	obj.position=pos
	obj.scale=size
	if round_shape:obj.scale.y*=.5
	return obj

func bind(volume:Node3D,spread:=0)->void:
	volume.add_child(self)
	name="BearBook"
	for q in [-1.,1.]:
		var half:=Node3D.new()
		add_child(half)
		half.rotation.z=.11*q
		_shape(half,Vector3(.105*q,0,0),Vector3(.212,.022,.246),"693330")
		_shape(half,Vector3(.105*q,-.008,0),Vector3(.202,.011,.236),"ab4641")
		_shape(half,Vector3(.105*q,.022,0),Vector3(.202,.026,.233),"efc88c")
		_shape(half,Vector3(.105*q,.036,0),Vector3(.201,.008,.231),"fff2ca")
		for j in [-1.,1.]:
			_shape(half,Vector3(.105*q,-.015,.097*j),Vector3(.17,.003,.004),"efb757")
			_shape(half,Vector3(.105*q+.029*j,-.017,-.031),Vector3(.04,.006,.04),"f2b569",true)
		_shape(half,Vector3(.105*q,-.018,0),Vector3(.09,.008,.083),"f2b569",true)
		for j in [-1.,1.]:
			_shape(half,Vector3(.105*q+.018*j,-.022,-.006),Vector3(.008,.003,.009),"683736",true)
		_shape(half,Vector3(.105*q,-.023,.012),Vector3(.014,.004,.01),"683736",true)
	_shape(self,Vector3.ZERO,Vector3(.024,.032,.251),"763638")
	_shape(self,Vector3(-.019,.022,.103),Vector3(.021,.006,.105),"b9363d")
	left=_flat(-1.)
	right=_flat(1.)
	leaf=_surface(ImmediateMesh.new(),BaseMaterial3D.CULL_BACK)
	back=_surface(ImmediateMesh.new(),BaseMaterial3D.CULL_FRONT)
	display(spread)

func _surface(mesh:Mesh,cull:int)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode=cull
	mat.vertex_color_use_as_albedo=true
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	n.material_override=mat
	n.mesh=mesh
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func _flat(q:float)->MeshInstance3D:
	var sheet:=ImmediateMesh.new()
	sheet.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for v in [0.,1.]:
		for i in 2:
			var x:float=float(i)*q
			sheet.surface_set_uv(Vector2(.5+.5*x,v))
			sheet.surface_set_color(Color.WHITE)
			sheet.surface_add_vertex(Vector3(x*WIDTH,BASE+absf(x)*WIDTH*OPEN,(v-.5)*HEIGHT))
	sheet.surface_end()
	return _surface(sheet,BaseMaterial3D.CULL_DISABLED)

func _ink(mesh:MeshInstance3D,which:int)->void:
	var mat:=mesh.material_override as StandardMaterial3D
	if mat.albedo_texture!=PRINTS[which]:mat.albedo_texture=PRINTS[which]

func display(start:int,end:=-1,t:=.0,wind:=.0)->void:
	if end<0:end=start
	if first==start and next==end and is_equal_approx(t,progress) and is_equal_approx(wind,breeze):return
	first=start
	next=end
	progress=t
	breeze=wind
	var over:=t>=.999
	var lifting:bool=not over and (t>.001 or wind>.0001)
	_ink(left,end if over else start)
	_ink(right,end if over or lifting else start)
	leaf.visible=lifting
	back.visible=lifting
	thumb=GRIP
	if not lifting:return
	_ink(leaf,start)
	_ink(back,end)
	_bend(leaf.mesh as ImmediateMesh,false)
	_bend(back.mesh as ImmediateMesh,true)

# 从书槽按实际弧长逐段铺纸。外角先离开桌面，翻过中线后近手的纸角最后落稳。
func _bend(mesh:ImmediateMesh,reverse:bool)->void:
	mesh.clear_surfaces()
	var step:=WIDTH/float(RIBS)
	var prev:=PackedVector3Array()
	var tint:=PackedColorArray()
	for j in ROWS+1:
		var f:=j/float(ROWS)
		var pos:=Vector3(0.,BASE+.0012,(f-.5)*HEIGHT)
		var row:=PackedVector3Array([pos])
		var shade:=PackedColorArray([Color.WHITE])
		for i in RIBS:
			var span:=(i+.5)/RIBS
			var delay:=(1.-f)*.118+(1.-span)*.162
			var turn:=smoothstep(delay,delay+.721,progress)
			var angle:=lerpf(OPEN,PI-OPEN,turn)+breeze*span*span*pow(f,3.)
			pos+=step*Vector3(cos(angle),sin(angle),0.)
			if j==ROWS and i==11 and not reverse:
				# 传给翻页的爪子同一行的真实纸边位置，避免单独插值时悬空。
				thumb=pos+Vector3(-sin(angle)*.008,cos(angle)*.008,.014)
			row.append(pos)
			shade.append(Color.WHITE.darkened(.19*sin(turn*PI)+.052*span*clampf(breeze,.0,1.)))
		if j>0:
			mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for i in range(RIBS,-1,-1):
				var u:=.5+(-.5 if reverse else .5)*i/float(RIBS)
				mesh.surface_set_color(tint[i])
				mesh.surface_set_uv(Vector2(u,f-1./ROWS))
				mesh.surface_add_vertex(prev[i])
				mesh.surface_set_color(shade[i])
				mesh.surface_set_uv(Vector2(u,f))
				mesh.surface_add_vertex(row[i])
			mesh.surface_end()
		prev=row
		tint=shade
