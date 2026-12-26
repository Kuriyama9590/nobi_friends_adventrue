extends SceneTree
## 在隔离图形会话中核对实装的 591 个附加批次、按需初始化、主宅、街道及全店。
const Shops=preload("res://snow_street/shop_plan.gd")
var errors:=0

func _initialize()->void:
	# 无头渲染器无法核对被引擎合并后的实例数据，需改用服务器隔离图形会话。
	if DisplayServer.get_name()=="headless":
		printerr("SKIP 需要隔离的图形驱动才能比较合批数据")
		quit(2)
		return
	if not OS.get_user_data_dir().contains("/builds/verify/layout_test/") or AudioServer.get_driver_name()!="Dummy" or not ("--free-life" in OS.get_cmdline_user_args()):
		quit(2)
		return
	main.call_deferred()

func check(ok:bool,message:String)->void:
	if ok:return
	errors+=1
	if errors<9:printerr("FAIL ",message)

# 完整核对 PackedScene 原始批次，确保同一资源其他实例未受编辑影响。
func verify_base(layout:Dictionary,bank:FileAccess,diff:MappedChanges)->void:
	var trees:={"Rooms":load("res://snow_street/rooms.scn").instantiate(),
		"District":load("res://snow_street/district.scn").instantiate()}
	var count:=0
	var batches:=0
	for row in layout.rows:
		if row.phase!="base":continue
		var path:=String(row.path)
		var top:=path.get_slice("/",0)
		var part:=path.substr(top.length()+1)
		var node:=trees[top].get_node_or_null(part) as MultiMeshInstance3D
		if not node or not node.multimesh:
			check(false,"base missing "+path)
			continue
		bank.seek(int(row.buf[0]))
		var expected:=bank.get_buffer(int(row.buf[1])).to_float32_array()
		diff.apply(path,expected)
		check(node.multimesh.instance_count==int(row.count) and node.multimesh.buffer==expected,"base buffer "+path)
		count+=int(row.count)
		batches+=1
	for scene in trees.values():scene.free()
	print("LAYOUT_BASE groups=",batches," parts=",count," errors=",errors)

func verify_stools(node:MultiMeshInstance3D,expected:PackedFloat32Array)->void:
	# KitchenSteps 将踏凳从两个大批次拆到三个独立节点。保留重复行，逐条比对。
	var actual:=node.multimesh.buffer
	var child:="StepSupports" if node.name=="Batch0" else "TreadsAndLegs"
	for i in range(1,4):
		var stool:=node.get_parent().get_node_or_null("KitchenStool%d/%s"%[i,child]) as MultiMeshInstance3D
		if stool:actual.append_array(stool.multimesh.buffer)
	var delta:={}
	for sign_value in [1,-1]:
		var a:PackedFloat32Array=expected if sign_value==1 else actual
		for i in range(0,a.size(),16):
			var key:String=a.slice(i,i+16).to_byte_array().hex_encode()
			delta[key]=int(delta.get(key,0))+sign_value
	check(expected.size()==actual.size() and (expected==actual or delta.values().all(func(v):return v==0)),"kitchen split "+str(node.name))

func main()->void:
	var src:=OS.get_environment("SNOW_WORKSHOP")
	var layout:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(src.path_join("layout.json")))
	var bank:=FileAccess.open(src.path_join("layout.bin"),FileAccess.READ)
	var diff:=MappedChanges.new()
	var patch_paths:=OS.get_environment("SNOW_EDITS")
	for patch_path in patch_paths.split(";",false):
		var patch:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(patch_path))
		diff.read(patch.changes)
	verify_base(layout,bank,diff)
	var game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.user_save="user://layout_check_only.cfg"
	game.tick(0.)
	var sun=game.winter_sun
	check(sun._loaded.has(0) and sun._loaded.has(1),"street and rooms")
	check(game.district.has_node("Garden/YardWoodrackGLB") and game.district.has_node("Garden/YardShovelGLB"),"yard pair")
	var initial:int=sun._loaded.size()
	var stores:=0
	for zone in range(6,29):
		if not Shops.interior(zone):continue
		sun.update(game,zone,.13)
		check(sun._loaded.has(zone),"no resource for room %d"%zone)
		stores+=1
	check(stores==22 and sun._loaded.size()==24,"all layers")
	var count:=0
	var batches:=0
	var roots:={"District":game.district,"Rooms":game.get_node("Rooms")}
	var merged:={}
	if DisplayServer.get_name()!="headless":
		for branch in ["Horizon","Neighbors","Ground","Laneways","Market","North","Evening","Square"]:
			var buffers:=[]
			# 合批节点同名时 Godot 自动重命名。按缓冲验证，不能依赖显示名。
			for part in game.district.get_node(branch).get_children():
				if part is MultiMeshInstance3D:
					buffers.append(part.multimesh.buffer.to_byte_array().hex_encode())
			merged[branch]=buffers
	for row in layout.rows:
		if row.phase!="decor" and not diff.rows.has(row.path):continue
		var name:=String(row.path)
		var top:=name.get_slice("/",0)
		var part:=String(name).substr(top.length()+1)
		var node:=roots[top].get_node_or_null(part) as MultiMeshInstance3D
		# LifeArt 移走店铺，街边远景在首次安装时按大格合批。
		if part.begins_with("Shops/"):
			node=game.art.stores.get_node_or_null(part.trim_prefix("Shops/")) as MultiMeshInstance3D
		bank.seek(int(row.buf[0]))
		var expected:=bank.get_buffer(int(row.buf[1])).to_float32_array()
		diff.apply(name,expected)
		if node and name in ["Rooms/Lounge/Batch0","Rooms/Lounge/Batch4"]:
			verify_stools(node,expected)
		elif node:
			var mm:=node.multimesh
			check(mm.instance_count==int(row.count) and mm.use_custom_data,name)
			if DisplayServer.get_name()!="headless":check(mm.buffer==expected,"placement or paint "+name)
		else:
			var matched:=false
			var block:=expected.to_byte_array().hex_encode()
			for buffer:String in merged.get(part.get_slice("/",0),[]):
				if buffer.contains(block):
					matched=true
					break
			check(matched,"missing or incorrect merged block "+name)
		if row.phase=="decor":
			count+=int(row.count)
			batches+=1
	bank.close()
	for zone in range(6,29):
		if not Shops.interior(zone):continue
		sun.update(game,zone,.86)
	check(sun.decorated.size()==stores,"on repeat")
	check(batches==591 and count==19041,"count")
	print("LAYOUT_RUNTIME initial=",initial," stores=",stores," groups=",batches," parts=",count," variant=",DisplayServer.get_name()," errors=",errors)
	game.queue_free()
	await process_frame
	await process_frame
	quit(0 if errors==0 else 1)

class MappedChanges:
	var rows:={}
	func read(changes:Array)->void:
		for c in changes:
			if not rows.has(c.path):rows[c.path]=[]
			rows[c.path].append(c)
	func apply(name:String,expected:PackedFloat32Array)->void:
		for edit in rows.get(name,[]):
			for j in 16:expected[int(edit.slot)*16+j]=edit.after[j]
