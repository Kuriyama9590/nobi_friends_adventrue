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
	if probe.multimesh.get_instance_transform(0).basis.determinant()==0.:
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
		batches[key].append([Transform3D(basis,pos-offset),Color(row[7],row[8],row[9],tag+friend_id/64.0)])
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
