extends SceneTree
## 休息区分格只许改变提交批次。逐实例核对原网格、全变换、烘焙参数、材质和数量。
const District=preload("res://snow_street/district.scn")
const Budget=preload("res://snow_street/mobile_budget.gd")
var checks:=0
var failed:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func inventory(rest:Node)->Array:
	var rows:Array[String]=[]
	for node in rest.get_children():
		if not node is MultiMeshInstance3D:continue
		var mm:MultiMesh=node.multimesh
		if mm==null or mm.instance_count==0:continue
		var data:=mm.buffer
		var stride:=floori(float(data.size())/mm.instance_count)
		check(stride>=12 and stride*mm.instance_count==data.size(),"可读取 "+node.name)
		var identity:=var_to_bytes([mm.mesh.get_instance_id(),mm.transform_format,mm.use_custom_data,
			mm.use_colors,mm.visible_instance_count,node.transform,node.layers,node.visible,node.cast_shadow,
			node.material_override.get_instance_id() if node.material_override else 0]).hex_encode()
		for i in mm.instance_count:
			rows.append(identity+data.slice(i*stride,(i+1)*stride).to_byte_array().hex_encode())
	rows.sort()
	return rows

func run()->void:
	var district:=District.instantiate()
	root.add_child(district)
	var rest:=district.get_node("Rest")
	var before:=inventory(rest)
	var original:=rest.get_child_count()
	# 材质会按场景实例单独复制。用同一份未分格的参照场景做前后对照，避免把不同实例号当成改动。
	var fresh:=District.instantiate()
	var other:=fresh.get_node("Rest")
	var reference:=inventory(other)
	check(reference.size()==before.size() and other.get_child_count()==original,"原始实例数量一致")
	var b:=Budget.new()
	b._split_rest(rest)
	var cells:=rest.get_child_count()
	check(not before.is_empty() and cells>original,"真实街景被分到多个小格")
	check(inventory(rest)==before,"全部实例与自定义光照参数一一对应")
	b._split_rest(rest)
	check(rest.get_child_count()==cells and inventory(rest)==before,"重复准备不产生多余格子")
	check(other.get_child_count()==original and inventory(other)==reference,"另一次加载不受分组影响")
	print("REST ",before.size()," instances, ",original," -> ",cells," batches")
	fresh.free()
	district.free()
	await process_frame
	print("MOBILE_BATCHES checks=",checks," failures=",failed)
	quit(int(failed>0))
