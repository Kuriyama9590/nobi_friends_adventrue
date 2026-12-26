extends SceneTree
## 在 game 工程下把离线烘焙结果转为 Godot 原生场景。导出包不需要中间 JSON。
const INPUT := "res://builds/verify/street-bake/"
const OUTPUT := "res://snow_street/district.scn"
var scene := Node3D.new()
var town:=ShaderMaterial.new()
var glass:=ShaderMaterial.new()
const ATLAS={"faces":"portraits","lightmap":"lights","signs":"shop","north":"market_ink"}
var meshes := {}
var camera_shapes:={}
# 保存与实物同向的外包盒。跳过动态物体、薄地面、细饰件和中空月洞。
func camera_shape(label:String,shape:int,pos:Vector3,size:Vector3,rotation:Vector3)->void:
	if label.begins_with("Shops/") or label.begins_with("Wall") or label.begins_with("Car") or label.begins_with("Friend"):return
	if label in ["Horizon","Stop","Cross","Go","Amber","Tram","TramNorth","HallLid","MusicLid","Stairs","Served","Train","Folded"]:return
	if pos.y+size.y*.5<.86 or shape in [46,47,48] or maxf(size.x,size.z)>90.:return
	# 室内吊挂饰品虽小，连成一片时会挡住镜头。按挂件尺寸保留轮廓。
	var hanging:bool=(label=="Lounge" and pos.y>1.96) or (label=="Upper" and pos.y>5.66)
	if hanging:
		if maxf(size.x,size.z)<.145 and size.y<.2:return
	else:
		if size.y<.29 and (minf(size.x,size.z)<.62 or pos.y<1.):return
		if size.y<.7 and maxf(size.x,size.z)<.48:return
		if size.y<1.64 and maxf(size.x,size.z)<.17:return
	if label=="Upper" and pos.y<4.2:return
	var group:="home1" if label in ["Lounge","Table"] else "home2" if label in ["Upper","Quilts"] else label if label in ["Hall","Music"] else "street"
	if not camera_shapes.has(group):camera_shapes[group]=PackedVector3Array()
	# 亭顶是从轴心向外展开的六片瓦，并非以轴心居中的整方块。
	if shape==49:
		var local:AABB=meshes[shape].get_aabb()
		pos+=Basis(Vector3.UP,rotation.x)*(local.get_center()*size)
		size*=local.size
	var box:Vector3=size*.5
	if shape in [1,2]:box*=.81
	camera_shapes[group].append(pos)
	camera_shapes[group].append(box)
	camera_shapes[group].append(rotation)

var total := 0
var bulbs:=PackedVector4Array()
var colors:=PackedColorArray()

func _initialize() -> void:
	var inside:="--inside" in OS.get_cmdline_user_args()
	var data = JSON.parse_string(FileAccess.get_file_as_string(INPUT+("rooms.json" if inside else "scene.json")))
	if data == null or data.layers.size() < (10 if inside else 35):
		quit(1)
		return
	scene.name = "Rooms" if inside else "District"
	scene.set_meta("paths", data.walkways)
	town.shader=preload("res://snow_street/town.gdshader")
	town.resource_local_to_scene=true
	glass.shader=preload("res://snow_street/curtain_wall.gdshader")
	# 环境遮蔽取不透明场景。将幕墙放到全屏处理之后合成。
	glass.render_priority=120
	for title in [] if inside else ["sky","faces","signs","north","lightmap"]:
		var image := Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(INPUT+title+".png")) != OK:
			quit(2)
			return
		if title=="sky":
			image.resize(4096,1024,Image.INTERPOLATE_LANCZOS)
			scene.set_meta(title,image.save_png_to_buffer())
		else:
			var atlas:=PortableCompressedTexture2D.new()
			atlas.keep_compressed_buffer=true
			image.generate_mipmaps()
			atlas.create_from_image(image,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
			town.set_shader_parameter(ATLAS[title],atlas)
	# 枝干和叶束用名字关联材质。新增网格时无需跟着调整登记顺序。
	var kinds:Dictionary=data.get("shapes",{})
	for shape_name in kinds:
		var idx:=int(kinds[shape_name])
		if shape_name in ["c10Limb","c10Twig","holly24Limb","conifer24Trunk"]:branch_shapes[idx]=true
		if shape_name.begins_with("holly24Leaf"):leaf_shapes[idx]=true
	for key in data.meshes:
		var src: Array = data.meshes[key]
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		for i in range(0,src.size(),6):
			v.append(Vector3(src[i],src[i+1],src[i+2]))
			n.append(Vector3(src[i+3],src[i+4],src[i+5]).normalized())
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		meshes[int(key)] = mesh
	for label in data.layers:
		assemble(label, data.layers[label])
	if inside:preload("res://tests/snow_linen.gd").new().bake(scene)
	else:preload("res://tests/snow_rocks.gd").new().bake(scene)
	# 编辑器里的街区停在初始时刻。运行后由 stage.gd 驱动。
	if not inside:
		scene.get_node("Shops").hide()
		for room in scene.get_node("Shops").get_children():
			var light_data:=FileAccess.get_file_as_bytes(INPUT+str(room.name)+"-light.png")
			if light_data.is_empty():
				push_error("缺少室内光场 "+str(room.name))
				quit(1)
				return
			room.set_meta("room_light",light_data)
		scene.set_meta("bulbs",bulbs)
		scene.set_meta("bulb_colors",colors)
		var state:=preload("res://snow_street/cycle.gd").sample(2.9)
		for a in state.walkers:
			var friend:Node3D=scene.get_node("Friend%d"%a.n)
			friend.position=Vector3(a.x,0,a.z)
			friend.rotation.y=a.a
		scene.get_node("TramNorth").position=Vector3(34.,8.832,-64.13)
		for k in ["LampNorthStop","LampNorthGo","LampNorthAmber","Stop","Go","Amber","Car0","Car1","Car2","Car3"]:scene.get_node(k).hide()
		for v in state.cars:
			var car:Node3D=scene.get_node("Car%d"%posmod(v.id,4))
			car.position=Vector3(v.x,0,v.z)
			car.get_node("Tail").hide()
			car.show()
	var volume:=FileAccess.get_file_as_bytes(INPUT+("rooms" if inside else "scene")+"-radiance.png")
	if volume.is_empty():
		quit(4)
		return
	scene.set_meta("radiance",volume)
	scene.set_meta("occluders",camera_shapes)
	var probe: MultiMeshInstance3D=scene.find_children("*","MultiMeshInstance3D")[0]
	if probe.multimesh.buffer.is_empty() or probe.multimesh.get_instance_transform(0).basis.determinant()==0.:
		push_error("需要在隔离桌面使用真实渲染驱动烘焙 MultiMesh")
		scene.free()
		quit(3)
		return
	var packed := PackedScene.new()
	var status := packed.pack(scene)
	if status==OK:
		status=ResourceSaver.save(packed,"res://snow_street/rooms.scn" if inside else OUTPUT,ResourceSaver.FLAG_COMPRESS)
	print("District: ",total," instances, ",meshes.size()," meshes, ",scene.get_child_count()," layers, status ",status)
	scene.free()
	quit(status)

func branch(parent: Node3D, title: String) -> Node3D:
	if parent.has_node(title): return parent.get_node(title)
	var item := Node3D.new()
	item.name=title
	parent.add_child(item)
	item.owner=scene
	return item

# 普通场景的自定义数据小数位留给可平铺表面，整数部分始终是旧材质号。
# 居民与广告图另有编号，只在静态建筑和植栽上标注。按源构件而非相机远近分配。
const LIME:=1
const WOOD:=2
const BARK:=3
const LEAVES:=4
const STONE:=5
const WALL:=6
const GLAZE:=7
const SNOW:=8
const WOOL:=9
const ROAD:=10
const PINE:=11
const STRAW:=12
const SLATE:=13
const IRON:=14
const HEDGE:={ "245648":1,"386054":1,"255546":1,"315743":1,"204b39":1,"23554d":1,"265c48":1,"346c50":1,"295446":1 }
const CAP:={ "f6faff":1,"d6e5fa":1,"cadbf1":1,"e7f1fd":1,"dceafb":1,"b6c6e4":1,"eef4ff":1,"d8e6f8":1,
	"e9f1fd":1,"d3e0f2":1,"e6f0fe":1,"d4e3f7":1,"b5c9e4":1,"dde9fb":1,"e4efff":1,"e3eefc":1,"c2d2e8":1 }
const STAIN:={ "593137":1,"a35c39":1,"584340":1,"4c3a3d":1,"997345":1,"86633c":1,"855443":1,"b37752":1,
	"463238":1,"453438":1,"4a3536":1,"3e3236":1,"3d3237":1,"443135":1,"bb412d":1,"692633":1,"96634d":1 }
const MASON:={ "767a87":1,"505563":1,"606677":1,"585462":1,"55566b":1,"454f63":1 }
const ROCK:={ "4f5667":1,"555e6e":1,"78818d":1,"474f5e":1,"67717e":1,"414b57":1,"404958":1,"79828c":1, "939aa0":1,"6b7985":1,"607186":1,"86909b":1,"848896":1,"778c9f":1,"a7b1c0":1,"6f6963":1,
	"918574":1,"9d8f80":1,"8f8378":1,"5f697c":1,"768195":1,"8b95a7":1,"6b778a":1,"343f51":1 }
var branch_shapes:={}
var leaf_shapes:={}

func finish_kind(label:String,shape:int,p:Vector3,span:Vector3,color:Color)->int:
	var t:=int(color.a)
	if t==1 or t>=32 or t in [11,20,21,22,23,24,25]:return 0
	if label.ends_with("/Clerk") or label.ends_with("/Sleeves") or label.contains("Dining/Person"):return 0
	var big:=span[span.max_axis_index()]
	var c:=color.to_html(false)
	match t:
		2,10:
			if branch_shapes.has(shape) or c in ["623e29","4d322d"]:return BARK
			return WOOD
		3:return WOOL
		4:
			if label=="Upper" and p.x>15.82 and p.y>4.01 and p.y<4.39 and span.y<.28:return GLAZE
			return 0
		5:return IRON
		6,12:return STONE
		14:return ROAD
		18:return PINE
		26:return LEAVES if shape in [44,1,0] or leaf_shapes.has(shape) else PINE
		27:return SNOW
	if t!=0:return 0
	# 浴室、鱼铺和洗衣房沿用原有逐块砖缝，柜上瓷器不套地面接缝。
	if label.begins_with("Shops/") and absf(p.y-.023)<.001 and absf(span.y-.064)<.001 and span.z>.72:return GLAZE
	if c in CAP and big>.09:return SNOW
	if c in HEDGE and shape in [1,2,40,42,44]:return LEAVES if shape==1 or shape==44 else PINE
	if c in MASON and big>.53:return WALL
	if c in ROCK:return STONE
	if c in STAIN:return WOOD
	if c=="27374b":return IRON
	if c in ["303752","353f4f","3a4556","364458","514659","45425a","30394c"]:return SLATE
	if label=="Upper" and c in ["dbc48b","d6bf83"]:return STRAW
	if p.y<.24 and span.y<.29 and big>.33:return STONE
	if big>.55 and (shape==0 or shape==3 or shape==4):return LIME
	return 0

func assemble(label: String, items: Array) -> void:
	var group := scene
	for part in label.split("/"):
		group=branch(group,part)
	if "/Pendants/Lamp" in label and not items.is_empty():
		group.set_meta("light_center",Vector3(items[0][1],2.66,items[0][3]))
	if label.begins_with("Tableware/"):group.get_parent().hide()
	var batches := {}
	var actor := label.begins_with("Friend")
	var friend_id := int(label.trim_prefix("Friend")) if actor else 0
	var head := false
	if label=="Bell": group.position=Vector3(6,2.564,57.85)
	if label=="Tram": group.position=Vector3(72,0,-4)
	for row in items:
		var shape:=int(row[0])
		var pos:=Vector3(row[1],row[2],row[3])
		var scale3:=Vector3(row[4],row[5],row[6])
		var basis:=Basis(Vector3.UP,row[11])*Basis(Vector3.RIGHT,row[12])*Basis.from_scale(scale3)
		camera_shape(label,shape,pos,scale3,Vector3(row[11],row[12],0))
		var tag:=int(row[10])
		if tag==1 and shape in [0,1,4] and row[7]>.86 and pos.y>.27 and pos.y<9. and (label in ["Ground","Horizon","Neighbors","Garden","House","Laneways","Market","Evening","North","Rest","Square"] or label.begins_with("Store")):
			if scale3.x<.96 and scale3.y<1.2 and scale3.z<.96 and scale3.z>.038 and scale3.y>.043 and scale3.x>.04:
				bulbs.append(Vector4(pos.x,pos.y,pos.z,minf(scale3.x,scale3.y)))
				colors.append(Color(row[7],row[8],row[9]))
		var parent:=group
		var offset:=Vector3.ZERO
		if actor:
			head=head or tag>=64
			var bone:="Torso"
			if head: bone="Head"
			elif pos.y<0.04: bone="Shade"
			elif shape==1 and pos.y<0.14 and scale3.x>0.14: bone="Left" if pos.x<0 else "Right"
			elif tag>=23 and tag<=25: bone="Tail"
			elif pos.y<.35 and pos.x< -.268 and (friend_id%3==1 or friend_id==2): bone="PawL"
			elif shape==1 and pos.y<.34 and absf(pos.x)>.275 and scale3.x>.12: bone="PawL" if pos.x<0 else "PawR"
			parent=branch(group,bone)
		elif label=="Bell" or label=="Tram":
			offset=group.position
		elif label in ["Ground","Horizon","Neighbors","House","Market","Garden","Laneways","Hall","Music","Shell","Square","Evening","North"]:
			# 分区剔除视锥外的小物件，保留贯穿多区的路面和屋顶。
			if scale3.length()<20.0:
				parent=branch(group,"C%d_%d"%[floori(pos.x/16.0),floori(pos.z/16.0)])
		var key:=[parent,shape,tag==11 and label in ["LowerFront","UpperFront"]]
		if not batches.has(key): batches[key]=[]
		var paint:=Color(row[7],row[8],row[9],tag)
		paint.a+=(friend_id if actor else finish_kind(label,shape,pos,scale3,paint))/64.0
		batches[key].append([Transform3D(basis,pos-offset),paint])
		total+=1
	for key in batches:
		var items_in_cell:Array=batches[key]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=meshes[key[1]]
		mm.instance_count=items_in_cell.size()
		for i in items_in_cell.size():
			mm.set_instance_transform(i,items_in_cell[i][0])
			mm.set_instance_custom_data(i,items_in_cell[i][1])
		var part:=MultiMeshInstance3D.new()
		part.name="Glass" if key[2] else "Batch%d"%key[1]
		part.multimesh=mm
		part.material_override=glass if key[2] else town
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		key[0].add_child(part)
		part.owner=scene
