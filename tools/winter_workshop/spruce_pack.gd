extends SceneTree
## 将 Blender 两级原网格打包为按层和街区分组的只读实例。
## 不造树形，也不改顶点。相同空间格的全部部件用同一个包围盒切换细节。
const PARTS:=["trunk","branches","needles","snow","support"]
var meshes:=[]
var textures:=[]
var input:=""
var issue:=""

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or args.size()!=2:
		printerr("只在隐藏、无声的离线环境使用，参数为目录与输出 .res 文件")
		quit(2)
		return
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	input=args[0]
	var data=JSON.parse_string(FileAccess.get_file_as_string(input.path_join("spruces.json")))
	if not data is Dictionary or data.get("sites",[]).size()!=393 or data.get("anchors",[]).size()!=10:
		printerr("需要配套的母版与点位清单")
		quit(2)
		return
	for lod in data.anchors.size():
		_read(lod)
		if issue!="":
			printerr(issue)
			quit(1)
			return
	var result:=_assemble(data)
	if issue!="" or result==null or ResourceSaver.save(result,args[1],ResourceSaver.FLAG_COMPRESS)!=OK:
		printerr("雪杉打包失败 ",issue)
		quit(1)
		return
	print("SPRUCES sites=",data.sites.size()," batches=",result.get_meta("batches").size()," maps=",textures.size())
	quit(0)

# 直接保留 Blender 导出的针叶裁剪贴图，只在资源转换时生成 mipmap。
func _leaf(glb:PackedByteArray)->Texture2D:
	var length:=glb.decode_u32(12)
	var json:Dictionary=JSON.parse_string(glb.slice(20,20+length).get_string_from_utf8())
	for material:Dictionary in json.materials:
		if not "needles" in material.name and not "leaves" in material.name:continue
		var tex:Dictionary=json.textures[material.pbrMetallicRoughness.baseColorTexture.index]
		var image:Dictionary=json.images[tex.source]
		var buffer:Dictionary=json.bufferViews[image.bufferView]
		var offset:int=28+length+int(buffer.get("byteOffset",0))
		var img:=Image.new()
		if image.mimeType!="image/png" or img.load_png_from_buffer(glb.slice(offset,offset+int(buffer.byteLength)))!=OK:
			return null
		if img.get_format()!=Image.FORMAT_RGBA8:img.convert(Image.FORMAT_RGBA8)
		img.generate_mipmaps()
		var atlas:=PortableCompressedTexture2D.new()
		atlas.create_from_image(img,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
		return atlas
	return null

func _read(lod:int)->void:
	var source:=input.path_join("spruce%d.glb"%lod)
	var glb:=FileAccess.get_file_as_bytes(source)
	if glb.size()<32:
		issue="缺少云杉 "+source
		return
	var mask:=_leaf(glb)
	if not mask:
		issue="缺少针叶透明贴图 "+source
		return
	textures.append(mask)
	var state:=GLTFState.new()
	var doc:=GLTFDocument.new()
	if doc.append_from_buffer(glb,input,state)!=OK:
		issue="云杉 glTF 无法读入"
		return
	var scene:=doc.generate_scene(state)
	if not scene:
		issue="云杉原件没有生成场景"
		return
	var pieces:={}
	for branch:MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		var tag:=str(branch.name).get_slice("_",0)
		if tag not in PARTS or pieces.has(tag) or not branch.mesh is ArrayMesh:
			issue="部件标识不符 "+str(branch.name)
			break
		var xf:=branch.transform
		var parent:=branch.get_parent()
		while parent!=scene:
			if not parent is Node3D:
				issue="不支持的云杉层级"
				break
			xf=parent.transform*xf
			parent=parent.get_parent()
		var mesh:=branch.mesh
		for index in mesh.get_surface_count():mesh.surface_set_material(index,null)
		pieces[tag]=[mesh,xf]
	scene.free()
	var required:=["trunk","needles","support" if lod in [6,7] else "branches"]
	if lod<4:required.append("snow")
	if pieces.size()!=required.size() or not pieces.has_all(required):issue="树种部件缺失 "+source
	meshes.append(pieces)

# 石基与树木同为河坡布景，保留原整件的层级变换和单元调色。
func _foundation()->Array:
	var coat=JSON.parse_string(FileAccess.get_file_as_string(input.path_join("tea_finish.json")))
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	var glb:=FileAccess.get_file_as_bytes(input.path_join("tea_foundation.glb"))
	if not coat is Array or coat.size()!=4 or doc.append_from_buffer(glb,input,state)!=OK:
		issue="缺少茶屋坡面石基或石色"
		return []
	var scene:=doc.generate_scene(state)
	if scene==null:
		issue="无法导入茶屋石基"
		return []
	var parts:={}
	for obj:MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		var xf:=obj.transform
		var parent:=obj.get_parent()
		while parent!=null and parent is Node3D:
			xf=parent.transform*xf
			parent=parent.get_parent()
		var a:=xf.basis
		var p:=xf.origin
		var mesh:=obj.mesh
		if not parts.has(mesh):parts[mesh]=PackedFloat32Array()
		parts[mesh].append_array(PackedFloat32Array([
			a.x.x,a.y.x,a.z.x,p.x,a.x.y,a.y.y,a.z.y,p.y,a.x.z,a.y.z,a.z.z,p.z,
			coat[0],coat[1],coat[2],coat[3]]))
	scene.free()
	var result:=[]
	for mesh:Mesh in parts:
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_custom_data=true
		batch.mesh=mesh
		batch.instance_count=parts[mesh].size()/16
		batch.buffer=parts[mesh]
		result.append(batch)
	if result.is_empty():issue="茶屋石基缺少网格"
	return result

func _vec(p:Array)->Vector3:
	return Vector3(p[0],p[1],p[2])

func _place(site:Dictionary,anchor:Dictionary)->Transform3D:
	var radial:float=site.radius/anchor.radius
	var axes:=Basis(Vector3.UP,site.yaw).scaled_local(Vector3(radial,site.height/anchor.height,radial))
	return Transform3D(axes,_vec(site.root)-axes*_vec(anchor.base))

func _assemble(data:Dictionary)->Resource:
	var library:=Resource.new()
	var chunks:={}
	var shapes:=PackedVector3Array()
	var inventory:={}
	for site:Dictionary in data.sites:
		var p:=_vec(site.root)
		var far:bool=site.type=="ridge_far"
		var cell:=58. if far else 22.
		var key:=[site.layer,far,floori(p.x/cell),floori(p.z/cell),int(site.species)]
		if not chunks.has(key):chunks[key]=[]
		chunks[key].append(site)
		if inventory.has(site.id) or not p.is_finite() or not (site.height>0. and site.radius>0.):
			issue="无效的树位 "+str(site.id)
			return null
		inventory[site.id]=[p,site.radius,site.height,site.layer,site.type,int(site.species)]
		if far:continue
		var h:float=site.height
		var r:float=site.radius
		# 只用于摄像机的树芯避让框。外缘细枝不会把镜头弹回近处。
		shapes.append_array(PackedVector3Array([p+Vector3.UP*h*.31,Vector3(r*.47,h*.265,r*.47),Vector3.ZERO,
			p+Vector3.UP*h*.686,Vector3(r*.251,h*.184,r*.251),Vector3.ZERO]))
	var batches:=[]
	for key:Array in chunks:
		var sites:Array=chunks[key]
		var far:bool=key[1]
		var box:=AABB(_vec(sites[0].root),Vector3.ZERO)
		for site:Dictionary in sites:
			var h:float=site.height
			var r:float=site.radius
			var p:=_vec(site.root)
			box=box.expand(p-Vector3(r,.1,r)).expand(p+Vector3(r,h,r))
		for lod in ([1] if far else [0,1]):
			var slot:int=key[4]*2+lod
			for part:String in meshes[slot]:
				var src:Array=meshes[slot][part]
				var batch:=MultiMesh.new()
				batch.transform_format=MultiMesh.TRANSFORM_3D
				batch.use_custom_data=true
				batch.mesh=src[0]
				batch.instance_count=sites.size()
				batch.custom_aabb=box
				# 无头打包时逐实例设置只到渲染后端。直接写入整批可序列化缓冲，
				# 三行仿射变换按 Godot MultiMesh 格式排列，末尾四个数是材质参数。
				var rows:=PackedFloat32Array()
				for i in sites.size():
					var site:Dictionary=sites[i]
					var xf:Transform3D=_place(site,data.anchors[slot])*src[1]
					var a:=xf.basis
					var p:=xf.origin
					rows.append_array(PackedFloat32Array([
						a.x.x,a.y.x,a.z.x,p.x,a.x.y,a.y.y,a.z.y,p.y,a.x.z,a.y.z,a.z.z,p.z,
						site.tint,site.root[1],1./site.height,1. if site.type=="cedar_lit" else 0.]))
				batch.buffer=rows
				if batch.buffer.size()!=rows.size() or batch.buffer!=rows:
					issue="导入未保留实例位置 "+part
					return null
				batches.append([key[0],far,lod,part,batch,slot])
	library.set_meta("version",2)
	library.set_meta("foundation",_foundation())
	var shade:=FileAccess.get_file_as_bytes(input.path_join("ground_ao.r8"))
	if shade.size()!=480*1216:
		issue="缺少西岸根部遮光数据"
		return null
	var ground:=Image.create_from_data(480,1216,false,Image.FORMAT_L8,shade)
	ground.generate_mipmaps()
	var contact:=PortableCompressedTexture2D.new()
	contact.create_from_image(ground,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	library.set_meta("contact",contact)
	library.set_meta("batches",batches)
	library.set_meta("sites",inventory)
	library.set_meta("occluders",shapes)
	library.set_meta("textures",textures)
	return library
