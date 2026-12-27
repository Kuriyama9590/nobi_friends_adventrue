extends Node3D
## 书脊沿 Z，+Y 是内页正面。三种尺寸共用封面、跨页与书签。
## 右页绕书脊翻起，背面印着下一幅的左半页。两面的 UV 固定在纸上。
const Eve=preload("res://snow_street/eve_dressing.gd")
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

# 两面各自持有插画和渲染缓冲，沿用同一条真实纸边。其余物件共享资产库。
var edges:Array[PackedVector3Array]=[]
# 当前纸面的局部坐标。碰触和纸边跟随直接取这份姿势，避免回读上帧的显存或静态原件。
var page_pose:Array[PackedVector3Array]=[]
var sides:Array[ArrayMesh]=[]
var front_attrs:Array[PackedByteArray]=[]
var back_attrs:Array[PackedByteArray]=[]
var color_at:int
var stride:int

func bind(volume:Node3D,spread:=0)->void:
	volume.add_child(self)
	name="BearBook"
	Eve.place(self,"小熊绘本",{},{
		"LeftInk":_paper(BaseMaterial3D.CULL_DISABLED),
		"RightInk":_paper(BaseMaterial3D.CULL_DISABLED)})
	left=get_node("Left")
	right=get_node("Right")
	leaf=_sheet("小熊绘本翻页正面","Front",BaseMaterial3D.CULL_BACK,front_attrs)
	back=_sheet("小熊绘本翻页背面","Back",BaseMaterial3D.CULL_FRONT,back_attrs)
	for j in ROWS+1:
		var strip:Array=sides[0].surface_get_arrays(maxi(0,j-1))
		var points:PackedVector3Array=strip[Mesh.ARRAY_VERTEX]
		var edge:=PackedVector3Array()
		for i in range(RIBS,-1,-1):
			edge.append(points[2*i+int(j>0)])
		edges.append(edge)
	display(spread)

static func _paper(cull:int)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode=cull
	mat.vertex_color_use_as_albedo=true
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func _sheet(label:String,role:String,cull:int,attrs:Array[PackedByteArray])->MeshInstance3D:
	var sheet:=Eve.part(label,{},{role:_paper(cull)})
	var local:ArrayMesh=sheet.mesh.duplicate()
	sheet.mesh=local
	sheet.custom_aabb=AABB(Vector3(-WIDTH-.01,0.,-HEIGHT),Vector3(2.*WIDTH+.02,WIDTH+BASE+.05,HEIGHT*2.))
	sides.append(local)
	add_child(sheet)
	for j in local.get_surface_count():
		var strip:Array=local.surface_get_arrays(j)
		var uv:PackedVector2Array=strip[Mesh.ARRAY_TEX_UV]
		var format:=local.surface_get_format(j)
		var uv_at:=RenderingServer.mesh_surface_get_format_offset(format,uv.size(),Mesh.ARRAY_TEX_UV)
		color_at=RenderingServer.mesh_surface_get_format_offset(format,uv.size(),Mesh.ARRAY_COLOR)
		stride=RenderingServer.mesh_surface_get_format_attribute_stride(format,uv.size())
		var raw:=PackedByteArray()
		raw.resize(uv.size()*stride)
		for k in uv.size():
			raw.encode_float(stride*k+uv_at,uv[k].x)
			raw.encode_float(stride*k+uv_at+4,uv[k].y)
		attrs.append(raw)
	return sheet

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
	if not lifting:
		page_pose.clear()
		return
	_ink(leaf,start)
	_ink(back,end)
	_bend()

# 以 Blender 内的直纸带为基准，只旋转原有纸段。正反两面的弧长、手指落点共用一个解。
func _bend()->void:
	page_pose.resize(ROWS)
	var prev:=PackedVector3Array()
	var prev_light:=PackedInt32Array()
	for j in ROWS+1:
		var f:=j/float(ROWS)
		var edge:=edges[j]
		var pos:=edge[0]
		var row:=PackedVector3Array([pos])
		var light:=PackedInt32Array([255])
		for i in RIBS:
			var span:=(i+.5)/RIBS
			var delay:=(1.-f)*.118+(1.-span)*.162
			var turn:=smoothstep(delay,delay+.721,progress)
			var angle:=lerpf(OPEN,PI-OPEN,turn)+breeze*span*span*pow(f,3.)
			pos+=(edge[i+1]-edge[i]).rotated(Vector3.BACK,angle-OPEN)
			if j==ROWS and i==11:
				thumb=pos+Vector3(-sin(angle)*.008,cos(angle)*.008,.014)
			row.append(pos)
			light.append(roundi(255.*(1.-.19*sin(turn*PI)-.052*span*clampf(breeze,.0,1.))))
		if j>0:
			var points:=PackedVector3Array()
			var a:=front_attrs[j-1]
			var b:=back_attrs[j-1]
			for i in range(RIBS,-1,-1):
				var slot:=stride*points.size()+color_at
				points.append(prev[i])
				points.append(row[i])
				for k in 2:
					var shade:=light[i] if k else prev_light[i]
					var rgba:=0xff000000+shade*0x010101
					a.encode_u32(slot,rgba)
					b.encode_u32(slot,rgba)
					slot+=stride
			page_pose[j-1]=points
			var vertices:=page_pose[j-1].to_byte_array()
			for sheet:ArrayMesh in sides:
				sheet.surface_update_vertex_region(j-1,0,vertices)
			sides[0].surface_update_attribute_region(j-1,0,a)
			sides[1].surface_update_attribute_region(j-1,0,b)
		prev=row
		prev_light=light
