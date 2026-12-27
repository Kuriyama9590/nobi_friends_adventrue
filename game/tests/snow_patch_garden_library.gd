extends SceneTree
## 检查游戏包中的回导库，不依赖工作站母版和迁移脚本。面数取迁移前的实装快照。
const Garden=preload("res://snow_street/patch_garden.gd")
const Parts=preload("res://snow_street/patch_garden_mesh.gd")
const Library=preload("res://snow_street/winter_library.gd")
const Assets=preload("res://snow_street/library/garden.res")
const CROP_FACES:={"胡萝卜":[0,560,424,448,728],"草莓":[0,840,636,5856,6912],
	"苹果树":[2408,2408,2744,9128,3368],"茶花圃":[1452,1452,1452,4252,4588]}
const PROP_FACES:={"书":48,"尺子":224,"水壶":452,"水滴":140,"种子":420,"苹果":480,"茶叶":84,"草莓":1192,"萝卜":844}
var paint:=ShaderMaterial.new()
var glass:=StandardMaterial3D.new()
var town:=ShaderMaterial.new()
var parts:=Parts.new(paint,glass)
var remaining:=Library.names(Assets)
var checks:=0
var failed:=0
var states:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func valid(mesh:Mesh,faces:int,key:String)->void:
	check(mesh is ArrayMesh and mesh.get_surface_count()==1 and mesh.get_aabb().has_volume(),key+" 非空三维网格")
	if not mesh or mesh.get_surface_count()!=1:return
	var a:=mesh.surface_get_arrays(0)
	var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=a[Mesh.ARRAY_COLOR]
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	check(indices.size()==faces*3 and points.size()==normals.size() and colors.size()==points.size(),key+" 三角面、法线和顶点色")
	var intact:=true
	for i in points.size():
		if not points[i].is_finite() or not normals[i].is_normalized() or colors[i].a<=0.:intact=false
	for k in indices:
		if k<0 or k>=points.size():intact=false
	check(intact,key+" 全部顶点和索引有效")

func inspect(key:String,mesh:Mesh,faces:int)->void:
	check(key in remaining,key+" 集合名")
	remaining.erase(key)
	var a:=parts.instance(key)
	var b:=parts.instance(key)
	check(a!=b and a.mesh==mesh and b.mesh==mesh,key+" 独立摆放、共享网格")
	check(a.transform==Transform3D.IDENTITY and a.visible and a.material_override==(glass if key=="玻璃" else paint),key+" 枢轴和材质")
	valid(mesh,faces,key)
	a.free()
	b.free()

func plants()->void:
	for kind:String in CROP_FACES:
		var index:=Garden.NAMES.find(kind)
		for step in range(Garden.SEED if index<0 else Garden.EMPTY,Garden.READY+1):
			var dry:Mesh
			for wet in [false,true]:
				if step==Garden.EMPTY and wet:continue
				var key:=kind+"_"+str(step)+("_wet" if wet else "_dry")
				var mesh:=parts.crop(kind,step,wet) if index<0 else parts.perennial(index+Garden.BOXES,step,wet)
				inspect(key,mesh,CROP_FACES[kind][step])
				states+=1
				if not wet:
					dry=mesh
				else:
					check(dry!=mesh and dry.get_aabb().is_equal_approx(mesh.get_aabb()),key+" 浇水不改变轮廓")
					check(dry.surface_get_arrays(0)[Mesh.ARRAY_COLOR]!=mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR],key+" 干湿土色区分")
	for index in [Garden.TREE,Garden.TEA]:
		check(parts.perennial(index,Garden.EMPTY,true)==parts.perennial(index,Garden.SEED,true),"未照料湿土预览复用首浇 "+Garden.site(index))
	check(states==34,"四类植株真实状态总数")

func frame()->void:
	var model:=Parts.frame(town)
	check(model!=null and "暖箱" in remaining,"暖箱集合")
	remaining.erase("暖箱")
	if not model:return
	var batches:=model.find_children("*","MultiMeshInstance3D",true,false)
	check(batches.size()==2,"两批暖箱")
	var counts:=[0,0,0,0]
	for batch:MultiMeshInstance3D in batches:
		var mm:=batch.multimesh
		var data:=mm.buffer
		check(mm.mesh is ArrayMesh and batch.material_override==town and mm.use_custom_data and data.size()==16*mm.instance_count,"原街景材质和完整实例")
		for k in range(0,data.size(),16):
			var best:=0
			for i in Garden.BOXES:
				if absf(data[k+11]-Garden.BOX_Z[i])<absf(data[k+11]-Garden.BOX_Z[best]):best=i
			counts[best]+=1
	check(counts==[30,31,32,33],"四只暖箱含编号铜钉，共 126 件")
	model.free()

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	check(remaining.size()==46,"46 个集合全部可读")
	frame()
	inspect("盖框",parts.roof(false),652)
	inspect("玻璃",parts.roof(true),48)
	for kind:String in PROP_FACES:inspect("道具_"+kind,parts.prop(kind),PROP_FACES[kind])
	plants()
	check(remaining.is_empty(),"无遗漏资产 "+str(remaining))
	print("GARDEN LIBRARY checks=",checks," failed=",failed," states=",states," props=",PROP_FACES.size())
	quit(1 if failed else 0)
