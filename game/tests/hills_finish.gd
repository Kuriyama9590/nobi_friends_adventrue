extends SceneTree
## 山镇几何审计。无头运行，入树耗时只作本机参考，不计作实机帧率。
const EXPECTED_HOUSES:=81
const NORMAL_TOLERANCE:=.05
var failed:=0

func _initialize() -> void:
	_run.call_deferred()

func _fail(reason:String) -> void:
	push_error(reason)
	failed+=1

func _audit_mesh(mi:MeshInstance3D,label:String,material:Material) -> int:
	if mi==null or mi.mesh==null or mi.mesh.get_surface_count()==0:
		_fail(label+" 缺网格")
		return 0
	if material==null or mi.material_override!=material:_fail(label+" 材质异常")
	var faces:=0
	for s in mi.mesh.get_surface_count():
		var data:=mi.mesh.surface_get_arrays(s)
		var count:int=data[Mesh.ARRAY_VERTEX].size() if data[Mesh.ARRAY_VERTEX]!=null else 0
		if count==0:_fail(label+" 表面没有顶点")
		var valid:=count>0
		for channel:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
			if data[channel]==null or data[channel].size()!=count:
				_fail("%s 表面 %d 通道 %d 数量与顶点不符"%[label,s,channel])
				valid=false
		if not valid:continue
		var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
		var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
		for i in count:
			if not vertices[i].is_finite() or not uv[i].is_finite() or not normals[i].is_finite() or absf(normals[i].length()-1.)>NORMAL_TOLERANCE:
				_fail("%s 表面 %d 顶点 %d 坐标、UV 或法线异常"%[label,s,i])
				break
		var indices:int=data[Mesh.ARRAY_INDEX].size() if data[Mesh.ARRAY_INDEX]!=null else 0
		if indices<=0 or indices%3:_fail(label+" 三角索引异常")
		faces+=floori(indices/3.)
	return faces

func _verge(obj:MeshInstance3D,town) -> void:
	var vertices:PackedVector3Array=obj.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in vertices:
		var point:=obj.position+v
		var at:=Vector2(point.x,point.z)
		if at.x<0. or at.y<0. or at.x>=town.width or at.y>=town.depth or town._surface[town._surface_index(at)]!=0:
			_fail("%s 路缘越界 %s"%[obj.name,at])
			break
		if Rect2(44.8,189.8,10.4,8.4).has_point(at) or ((at-Vector2(83.6,82.))/Vector2(7.8,2.4)).length_squared()<=1.:
			_fail("路缘进入操场或野餐毯 "+str(at))
			break
		for step:Array in town.STAIRS:
			if absf(at.x-step[0])<=step[3]*.5 and at.y>=step[1] and at.y<=step[2]:
				_fail("路缘进入花阶 "+str(at))
				return

func _audit_wares() -> void:
	const Wares=preload("res://mill_hills/wares.gd")
	const Kit=preload("res://mill_3d/kit.gd")
	var center:=Vector3(203.1,-2.8,168.)
	var rot:=Basis(Vector3.UP,1.83)
	var peak:=0
	for kind in ["药瓶","奶桶","陶罐","茶壶","蜜罐","喷壶","线轴","卷轴","粮袋","麦束","果筐"]:
		var kit:=Kit.new()
		Wares.place(kit,center,rot,kind,Color("bf5841"))
		if kit._vertices.is_empty():
			_fail(kind+" 货架空白")
			continue
		var bounds:=AABB(rot.inverse()*(kit._vertices[0]-center),Vector3.ZERO)
		for point in kit._vertices:
			bounds=bounds.expand(rot.inverse()*(point-center))
		var volume:=AABB(Vector3(-.84,-.38,.01),Vector3(1.68,1.07,.325))
		if not volume.grow(.001).encloses(bounds):_fail(kind+" 货物超出展示架 "+str(bounds))
		peak=maxi(peak,floori(kit._indices.size()/3.))
	print("WARES types=11 peak_faces=",peak)

func _run() -> void:
	_audit_wares()
	var town:=preload("res://mill_hills/hills.tscn").instantiate()
	var start:=Time.get_ticks_msec()
	root.add_child(town)
	var elapsed:=Time.get_ticks_msec()-start
	await process_frame
	town.set_process(false)
	var stats:=[]
	var seen:={}
	var total:=0
	if town.houses.size()!=EXPECTED_HOUSES:_fail("房屋数异常")
	for h:Dictionary in town.houses:
		var id:String=h.id
		if seen.has(id):_fail("重复编号 "+id)
		seen[id]=true
		var lot:=town.get_node_or_null("Lot_"+id) as MeshInstance3D
		var faces:=_audit_mesh(lot,id,town.house_finish)
		total+=faces
		stats.append({"id":id,"faces":faces})
	stats.sort_custom(func(a,b):return a.faces>b.faces)
	print("HOUSES count=",stats.size()," faces=",total," top=",stats.slice(0,3)," add_child_ms=",elapsed)
	var batches:=0
	var tree_faces:=0
	for entry:Dictionary in town.occluders:
		var node:=entry.mesh as MeshInstance3D
		if node and node.material_override==town.canopy:
			tree_faces+=_audit_mesh(node,node.name,town.canopy)
			batches+=1
	if batches<2 or tree_faces<=0:_fail("缺少分区树木网格")
	var decorations:=0
	var pieces:=0
	var regions:={}
	for obj in town.get_children():
		if obj is MeshInstance3D and obj.name.begins_with("Verge_"):
			pieces+=1
			_verge(obj,town)
			var region:=Vector2i(int(obj.position.x>town.width*.5),int(obj.position.z>town.depth*.5))
			regions[region]=true
			decorations+=_audit_mesh(obj,obj.name,obj.material_override)
	if pieces>160 or regions.size()!=4 or decorations<=0 or decorations>180000:_fail("路缘覆盖或网格开销异常")
	print("VERGE batches=",pieces," faces=",decorations," quadrants=",regions.size())
	print("CANOPY batches=",batches," faces=",tree_faces," failures=",failed)
	quit(int(failed>0))
