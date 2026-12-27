extends SceneTree
## 只处理圣诞体验版的打包副本。源场景、建筑摆放和 5 只角色都不写回。
## 同一个基本形状只索引一次，远景交给渲染器按实际的屏幕误差选择。
const SCENES:=["district.scn","rooms.scn"]
const ORIGINAL:="res://snow_street/"
var errors:=0
var surfaces:=0
var reduced:=0
var indexed:=0
var levels:=0

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if (DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy"
		or ProjectSettings.get_setting("application/config/name")!="五小只过圣诞"
		or ProjectSettings.get_setting("application/run/main_scene")!="res://snow_street/life.tscn"
		or args.size()!=1 or args[0]!="--winter-stage"):
		printerr("只能在圣诞 Demo 打包副本中执行。")
		quit(2)
		return
	# 不保留原始压缩缓冲时，二次保存会丢失店招、人像和街灯图集。
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	for file in SCENES:
		prepare(file)
		if errors:break
	if surfaces==0 or levels==0:fail("未找到需要处理的街区网格")
	print("WINTER_MESHES meshes=",surfaces," lods=",levels," vertices=",indexed," skipped_vertices=",reduced," errors=",errors)
	quit(1 if errors>0 else 0)

func fail(message:String)->void:
	errors+=1
	printerr(message)

# 还原同一批实例后比对缓冲区和分区，防止无头驱动丢失变换或自定义颜色。
func snapshot(scene:Node)->Dictionary:
	var rows:={}
	var atlas_seen:=false
	for part:MultiMeshInstance3D in scene.find_children("*","MultiMeshInstance3D",true,false):
		var mm:=part.multimesh
		if not mm or not mm.mesh:continue
		var data:=mm.buffer
		if mm.instance_count>0 and data.is_empty():fail("缺少实例数据 "+str(scene.get_path_to(part)))
		var shader:=""
		if part.material_override is ShaderMaterial:shader=part.material_override.shader.resource_path
		if not atlas_seen and scene.name=="District" and shader.ends_with("/town.gdshader"):
			for key in ["portraits","shop","market_ink","lights"]:
				var atlas:=part.material_override.get_shader_parameter(key) as PortableCompressedTexture2D
				if not atlas or atlas.get("_data").is_empty():
					fail("图集缺失 "+key)
					continue
				rows[key]=hash(atlas.get("_data"))
			atlas_seen=true
		rows[scene.get_path_to(part)]=[mm.instance_count,hash(data),mm.mesh.get_aabb(),shader,part.transform,part.visible]
	return rows

func prepare(file:String)->void:
	var path:=ORIGINAL+file
	var result:=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if result==null:
		fail("无法载入 "+file)
		return
	var scene:=result.instantiate()
	var before:=snapshot(scene)
	var meshes:={}
	for part:MultiMeshInstance3D in scene.find_children("Batch*","MultiMeshInstance3D",true,false):
		var source:=part.multimesh.mesh as ArrayMesh
		if source==null or source.get_surface_count()!=1 or source.surface_get_array_index_len(0)>0:continue
		var count:=source.surface_get_array_len(0)
		if count<270 or source.surface_get_material(0)!=null:continue
		if source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:continue
		if not meshes.has(source):meshes[source]=optimize(source)
		part.multimesh.mesh=meshes[source]
	scene.free()
	if errors:return
	# 复用原 PackedScene 的节点表，避免重新打包时改变拥有者、元数据或层级。
	if ResourceSaver.save(result,path,ResourceSaver.FLAG_COMPRESS)!=OK:
		fail("暂存写入失败 "+file)
		return
	var again:=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if again==null:
		fail("复读失败 "+file)
		return
	var check:=again.instantiate()
	var after:=snapshot(check)
	if before!=after:fail("分区、实例缓冲区、材质或边界变化 "+file)
	var verified:=0
	for part:MultiMeshInstance3D in check.find_children("Batch*","MultiMeshInstance3D",true,false):
		var shape:=part.multimesh.mesh as ArrayMesh
		if shape and shape.surface_get_array_index_len(0)>0:verified+=1
	if verified==0:fail("未复读到已索引的网格 "+file)
	if ProjectSettings.get_setting("application/config/version","")=="0.6.0":
		read_fittings(check as Node3D,file)
	print("CHECK ",file," batches=",before.size()," indexed=",verified)
	check.free()

# 用回读的街道和房间查找每个 Blender 挂点。在临时副本验证独立柴架，释放场景时一并释放。
# 0.5.0 没有日常版的摆位入口，保持旧工程的构建方式。
func read_fittings(scene:Node3D,file:String)->void:
	var loader=load(ORIGINAL+"winter_fittings.gd")
	if not loader or not loader.can_instantiate():
		fail("缺少街区摆位入口")
		return
	var table:Dictionary=loader.layers()
	if table.is_empty():
		fail("街区或门店的摆位表不完整")
		return
	var rooms:=file=="rooms.scn"
	var count:=0
	var groups:=0
	var pieces:=0
	for zone:int in table:
		if (zone==1)!=rooms:continue
		var branch:=scene if zone<2 else scene.get_node_or_null("Shops/Room%d"%zone) as Node3D
		var part:Dictionary=loader.read_layer(table,zone,branch)
		if part.is_empty():
			fail("找不到 Blender 摆位、挂点或完整的实例数组，分区 %d"%zone)
			return
		for data:PackedFloat32Array in part.groups.values():
			for value in data:
				if not is_finite(value):
					fail("实例的变换或材质无效，分区 %d"%zone)
					return
		count+=1
		groups+=part.groups.size()
		pieces+=part.pieces
	if not rooms and not loader.mount_woodpile(scene.get_node_or_null("Garden") as Node3D):
		fail("现场模型缺少后院柴架或雪铲")
		return
	print("WINTER_LAYOUT ",file," zones=",count," batches=",groups," pieces=",pieces)

func optimize(source:ArrayMesh)->ArrayMesh:
	var builder:=SurfaceTool.new()
	builder.create_from(source,0)
	builder.index()
	builder.optimize_indices_for_cache()
	var data:=builder.commit_to_arrays()
	var old:=source.surface_get_array_len(0)
	if data[Mesh.ARRAY_INDEX].size()!=old:
		fail("索引重排改变了近景三角形数量")
		return source
	# 编码倒角的立方体用归一化前的特殊坐标参与顶点运算，只重排索引。
	var lods:={}
	if source.get_aabb().size.length_squared()<9. and old>=600:
		var imported:=ImporterMesh.new()
		imported.add_surface(Mesh.PRIMITIVE_TRIANGLES,data)
		imported.generate_lods(35.,120.,[])
		data=imported.get_surface_arrays(0)
		for i in imported.get_surface_lod_count(0):
			var indices:=imported.get_surface_lod_indices(0,i)
			var error:=imported.get_surface_lod_size(0,i)
			# 保留圆润轮廓，远处至少保留原面数的约八分之一。近景仍使用原网格。
			if indices.size()<old*.12 or error>.34:continue
			lods[error*1.25]=indices
	var target:=ArrayMesh.new()
	target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],lods)
	if not target.get_aabb().is_equal_approx(source.get_aabb()) or target.surface_get_array_index_len(0)!=old:
		fail("近景轮廓变化")
		return source
	# 河岸分件按母版的未索引顶点计数校验。保留本次重排前后的两个计数，
	# 只有恢复的网格与本次转换完全一致时，才能用近景索引还原母版计数。
	target.set_meta("winter_indexing",Vector2i(old,target.surface_get_array_len(0)))
	surfaces+=1
	levels+=lods.size()
	indexed+=target.surface_get_array_len(0)
	reduced+=old-target.surface_get_array_len(0)
	return target
