extends SceneTree
## 五块麦田的分区与六只羊的暂停复查。检查时钟、节点与数量，画面另看 hills_farm。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0
const WIND_MATS:=["wheat_material","plant_material","meadow","canopy","house_finish"]
var heads:Array[Node3D]=[]
var bodies:Array[Node3D]=[]

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> void:
	if ok:return
	push_error(msg)
	failed+=1

func _key(key:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	town._input(event)
	town._process(0.)

func _wind(mat:Variant) -> float:
	if not (mat is ShaderMaterial):return NAN
	var value:Variant=mat.get_shader_parameter("wind_time")
	return value if typeof(value)==TYPE_FLOAT else NAN

func _wind_times() -> PackedFloat64Array:
	var times:=PackedFloat64Array()
	for key:String in WIND_MATS:
		times.append(_wind(town.get(key)))
	return times

func _wind_sync(t:float,tag:String) -> void:
	for key:String in WIND_MATS:
		var v:=_wind(town.get(key))
		check(not is_nan(v) and is_equal_approx(v,t),"%s时 %s 的 wind_time 与 water_time 不同步"%[tag,key])

func _frozen(base:PackedFloat64Array,tag:String) -> void:
	var now:=_wind_times()
	for j in base.size():
		check(now[j]==base[j],"%s后 %s 的 wind_time 未冻结"%[tag,WIND_MATS[j]])

func _fields() -> Array[MultiMeshInstance3D]:
	var fields:Array[MultiMeshInstance3D]=[]
	var wheat:=town.get_node_or_null("Wheat")
	check(wheat!=null,"缺少 Wheat 节点")
	if wheat==null:return fields
	var batch:=RegEx.create_from_string("^Field[0-4]_")
	for child in wheat.get_children():
		var label:=String(child.name)
		if batch.search(label)==null:continue
		var field:=child as MultiMeshInstance3D
		check(field!=null,"麦田批次不是 MultiMeshInstance3D "+label)
		if field:fields.append(field)
	# Field0_ 至 Field4_ 是前缀，每块田可有多个分区，但每块田都不能空。
	for i in 5:
		var found:=false
		for field in fields:
			if String(field.name).begins_with("Field%d_"%i):found=true
		check(found,"Field%d_ 前缀下没有麦田批次"%i)
	return fields

func _flock() -> void:
	var flock:=town.get_node_or_null("Flock")
	check(flock!=null,"缺少 Flock 节点")
	if flock==null:return
	for sheep in flock.get_children():
		if not (sheep is Node3D):
			check(false,"羊只不是 Node3D "+str(sheep.name))
			continue
		var head:=sheep.get_node_or_null("Head") as Node3D
		check(head!=null,"羊只缺少直接子节点 Head "+str(sheep.name))
		if head:heads.append(head)
		bodies.append(sheep)
	check(bodies.size()==6,"羊群应有六只，实得 %d"%bodies.size())

func _poses(nodes:Array) -> Array[Transform3D]:
	var poses:Array[Transform3D]=[]
	for node in nodes:poses.append((node as Node3D).global_transform)
	return poses

func _check_batch(field:MultiMeshInstance3D,i:int) -> int:
	var mm:=field.multimesh
	check(mm!=null and mm.mesh!=null and mm.instance_count>0 and mm.transform_format==MultiMesh.TRANSFORM_3D,
		"批次缺多实例网格、网格或实例 "+str(field.name))
	check(field.is_visible_in_tree(),"批次未在场景中显示 "+str(field.name))
	var ink:=field.material_override
	if ink==null and mm!=null and mm.mesh!=null and mm.mesh.get_surface_count()>0:
		ink=mm.mesh.surface_get_material(0)
	check(ink==town.get("wheat_material"),"批次未共用 town.wheat_material "+str(field.name))
	return mm.instance_count if mm!=null else -1

func _check_fixed(fields:Array[MultiMeshInstance3D],field0:Array[Transform3D],body0:Array[Transform3D],tag:String) -> void:
	for i in fields.size():
		check(fields[i].global_transform==field0[i],"%s后麦田批次 Field%d_ 位置漂移"%[tag,i])
	for i in bodies.size():
		check(bodies[i].global_transform==body0[i],"%s后第 %d 只羊位置漂移"%[tag,i+1])

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	check(town.is_node_ready(),"hills.tscn 一帧后未就绪")
	var fields:=_fields()
	_flock()
	var counts:=PackedInt64Array()
	for i in fields.size():counts.append(_check_batch(fields[i],i))
	print("WHEAT batches=",fields.size()," counts=",counts)
	print("FLOCK sheep=",bodies.size()," heads=",heads.size())
	var body0:=_poses(bodies)
	var field0:=_poses(fields)
	var head0:=_poses(heads)
	var t0:float=town.water_time
	# 开图前：水面时钟累计，五份材质的风时跟进，六只羊头部都随时间摆动。
	for i in 4:town._process(.125)
	var t1:float=town.water_time
	check(is_equal_approx(t1,t0+.5),"water_time 未随步进累计")
	_wind_sync(t1,"行进")
	var head1:=_poses(heads)
	for i in heads.size():
		check(head1[i]!=head0[i],"第 %d 只羊头部未随时间摆动"%(i+1))
	_check_fixed(fields,field0,body0,"行进")
	# 开图：时钟、风时与羊头全部冻结，麦田与羊身原地不动。
	_key(KEY_TAB)
	check(town.map_open,"Tab 未展开大地图")
	var paused:float=town.water_time
	var paused_wind:=_wind_times()
	var paused_heads:=_poses(heads)
	for i in 4:town._process(.125)
	check(town.water_time==paused,"开图未暂停水面")
	_frozen(paused_wind,"开图")
	var held:=_poses(heads)
	for i in heads.size():
		check(held[i]==paused_heads[i],"开图后第 %d 只羊头部仍在动"%(i+1))
	_check_fixed(fields,field0,body0,"开图")
	# 关图：水面继续，风时恢复跟进，羊头重新摆动，批次与实例数不变。
	_key(KEY_TAB)
	check(not town.map_open,"再次 Tab 未收起地图")
	for i in 3:town._process(.125)
	var t2:float=town.water_time
	check(is_equal_approx(t2,paused+.375),"关图后水面未继续")
	_wind_sync(t2,"关图")
	var head2:=_poses(heads)
	for i in heads.size():
		check(head2[i]!=held[i],"关图后第 %d 只羊头部未恢复摆动"%(i+1))
	_check_fixed(fields,field0,body0,"关图")
	for i in fields.size():
		var mm:=fields[i].multimesh
		check(mm!=null and counts[i]>=0 and mm.instance_count==counts[i],"实例数在暂停恢复间变化 "+str(fields[i].name))
	print("BREEZE failures=",failed)
	quit(int(failed>0))
