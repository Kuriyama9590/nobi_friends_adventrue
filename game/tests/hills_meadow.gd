extends SceneTree
## 五型草地的独立回归。数量与脚底在无头验证；无头空后端不保存 MultiMesh 实例矩阵
## （沿 hills_walk 注），地表根位与逐实例分布只在隔离桌面版验证，无头不虚报根位。
## 覆盖：Meadow_x_z_kind 命名与五型分布、掩码<25 与两处留白、地表根位、各型三角数上限（草32 花88）、
## 实按 N 到草地站后按住 W 走一段草地：五枚脚底均移动、行进偏移非零、trail 开图冻结、
## 伙伴站定后尾迹收敛、切站重置。
## 快照一律 .duplicate()：GDScript 里 Packed 数组赋值共享同一缓冲。
## 无头：Godot --headless --audio-driver Dummy --path game --script res://tests/hills_meadow.gd
## 画面观感另看 hills_grove，不在此处出图。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0
var rendered:=false
const BLANK_RECT:=Rect2(44.8,189.8,10.4,8.4)
const BLANK_DOT:=Vector2(83.6,82.)
const BLANK_ELLIPSE:=Vector2(7.8,2.4)
const LABEL:=["弯草","短草","白花","黄花","粉花"]

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> void:
	if ok:return
	push_error(msg)
	failed+=1

# 实际按键走 hills_field 的通道：parse_input_event 进 Input 状态并派发到 town._input。
func _press(k:Key,down:bool) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=k
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _tap(k:Key) -> void:
	_press(k,true)
	_press(k,false)

# 实际时间步进。dt<=0 会把尾迹重置回脚底，不能用来模拟行进或暂停。
func _step(dt:float) -> void:
	town._process(dt)

# Packed 数组赋值共享缓冲，快照必须复制。
func _copy(v:Variant) -> Variant:
	if v is PackedVector3Array or v is PackedVector2Array:return v.duplicate()
	return v

func _feet() -> Variant:
	return town.meadow.get_shader_parameter("feet")

func _trail() -> Variant:
	return town.meadow.get_shader_parameter("trail")

func _wind() -> float:
	var v:Variant=town.meadow.get_shader_parameter("wind_time")
	return v if typeof(v)==TYPE_FLOAT else NAN

# 五枚尾迹-脚底的最大偏移；trail 参数缺失时返回 -1。
func _reach() -> float:
	var pts:Variant=_trail()
	var soles:PackedVector3Array=town.party.soles
	if not (pts is PackedVector2Array):return -1.
	var trail:PackedVector2Array=pts
	var reach:=0.
	for j in mini(trail.size(),soles.size()):
		reach=maxf(reach,trail[j].distance_to(Vector2(soles[j].x,soles[j].z)))
	return reach

func _soles_ok(tag:String) -> void:
	var soles:PackedVector3Array=town.party.soles
	check(soles.size()==5,"party.soles 应有五枚，实得 %d"%soles.size())
	var feet:Variant=_feet()
	if not (feet is PackedVector3Array):
		check(false,"%s时 meadow 的 feet 不是五枚根点"%tag)
		return
	var roots:PackedVector3Array=feet
	if roots.size()!=soles.size():
		check(false,"%s时 meadow 的 feet 数量 %d 与 party.soles %d 不一致"%[tag,roots.size(),soles.size()])
		return
	for i in soles.size():
		check(roots[i].is_equal_approx(soles[i]),"%s时 meadow 的 feet 第 %d 枚与 party.soles 不同步"%[tag,i+1])

func _feet_frozen(base:Variant,tag:String) -> void:
	var now:Variant=_feet()
	if base is PackedVector3Array and now is PackedVector3Array:
		var held:PackedVector3Array=base
		var stop:PackedVector3Array=now
		for i in mini(held.size(),stop.size()):
			check(stop[i]==held[i],"%s后 meadow 的 feet 未冻结"%tag)
		return
	check(now==base,"%s后 meadow 的 feet 未冻结"%tag)

# 尾迹五枚一一对应脚底，偏移不超过单帧回弹上限 .78。
func _trail_ok(tag:String) -> void:
	var trail:Variant=_trail()
	var soles:PackedVector3Array=town.party.soles
	if not (trail is PackedVector2Array):
		check(false,"%s时 meadow 的 trail 不是 PackedVector2Array"%tag)
		return
	var pts:PackedVector2Array=trail
	check(pts.size()==soles.size(),"%s时 trail 数量 %d 与脚底 %d 不一致"%[tag,pts.size(),soles.size()])
	var reach:=_reach()
	check(reach>=0. and reach<=.781,"%s时尾迹离脚底 %.3f 超出回弹上限"%[tag,reach])

func _trail_frozen(base:Variant,tag:String) -> void:
	var now:Variant=_trail()
	if base is PackedVector2Array and now is PackedVector2Array:
		var held:PackedVector2Array=base
		var stop:PackedVector2Array=now
		for i in mini(held.size(),stop.size()):
			check(stop[i]==held[i],"%s后 meadow 的 trail 未冻结"%tag)
		return
	check(now==base,"%s后 meadow 的 trail 未冻结"%tag)

# 切站或到站后尾迹应精确等于脚底，不得带旧站残留。
func _trail_reset(tag:String) -> void:
	var trail:Variant=_trail()
	var soles:PackedVector3Array=town.party.soles
	if not (trail is PackedVector2Array):
		check(false,"%s时 meadow 的 trail 不是 PackedVector2Array"%tag)
		return
	var pts:PackedVector2Array=trail
	check(pts.size()==soles.size(),"%s时 trail 数量 %d 与脚底 %d 不一致"%[tag,pts.size(),soles.size()])
	for i in mini(pts.size(),soles.size()):
		check(pts[i]==Vector2(soles[i].x,soles[i].z),"%s后第 %d 枚尾迹未重置回脚底"%[tag,i+1])

func _blank(p:Vector2) -> bool:
	if BLANK_RECT.has_point(p):return true
	return ((p-BLANK_DOT)/BLANK_ELLIPSE).length_squared()<=1.

func _triangles(mesh:Mesh,cache:Dictionary) -> int:
	if cache.has(mesh):return cache[mesh]
	var tris:=0
	for s in mesh.get_surface_count():
		var idx:Variant=mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array:tris+=idx.size()/3
	cache[mesh]=tris
	return tris

func _meadows() -> Array:
	var pattern:=RegEx.create_from_string("^Meadow_([0-9]+)_([0-9]+)_([0-9]+)$")
	var found:=[]  # [块x,块z,种类,节点]
	var seen:={}
	for child in town.get_children():
		var m:=pattern.search(String(child.name))
		if m==null:continue
		var node:=child as MultiMeshInstance3D
		check(node!=null,"草地批次不是 MultiMeshInstance3D "+str(child.name))
		if node==null:continue
		var label:=String(child.name)
		check(not seen.has(label),"草地批次重名 "+label)
		seen[label]=true
		var x:=int(m.get_string(1))
		var z:=int(m.get_string(2))
		var k:=int(m.get_string(3))
		check(x%20==0 and z%20==0 and x>=0 and z>=0 and x<town.width and z<town.depth,"批次名不在 20 米网格内 "+label)
		check(k<5,"批次种类越界 "+label)
		found.append([x,z,k,node])
	return found

func _distribution(found:Array,cache:Dictionary) -> void:
	var stats:=[]
	for k in 5:
		stats.append({"batches":0,"instances":0,"cells":{},"tris":0,"bad":0,"sample":""})
	var total:=0
	for e in found:
		var x:int=e[0]
		var z:int=e[1]
		var k:int=e[2]
		var node:MultiMeshInstance3D=e[3]
		var mm:=node.multimesh
		check(mm!=null and mm.mesh!=null and mm.instance_count>0 and mm.transform_format==MultiMesh.TRANSFORM_3D,"批次缺多实例网格、网格或实例 "+node.name)
		var ink:=node.material_override
		if ink==null and mm!=null and mm.mesh!=null and mm.mesh.get_surface_count()>0:
			ink=mm.mesh.surface_get_material(0)
		check(ink==town.meadow,"批次未共用 town.meadow "+node.name)
		if k>=5 or mm==null or mm.mesh==null or mm.instance_count<1:continue
		var st:Dictionary=stats[k]
		st.batches+=1
		st.cells[Vector2i(x,z)]=true
		var tris:=_triangles(mm.mesh,cache)
		st.tris=tris
		var cap:=32 if k<2 else 88
		check(tris>0 and tris<=cap,"%s网格 %d 三角超出上限 %d %s"%[LABEL[k],tris,cap,node.name])
		st.instances+=mm.instance_count
		total+=mm.instance_count
		# 无头空后端不保存实例矩阵，逐实例的根位与分布只在隔离桌面版核。
		if not rendered:continue
		for i in mm.instance_count:
			var world:=node.to_global(mm.get_instance_transform(i).origin)
			var p:=Vector2(world.x,world.z)
			var stray:=p.x<float(x) or p.x>=float(x+20) or p.y<float(z) or p.y>=float(z+20)
			if not stray:
				stray=p.x<0. or p.y<0. or p.x>=town.width or p.y>=town.depth or town._surface[town._surface_index(p)]>=25 or _blank(p)
			if not stray:
				stray=absf(world.y-town.ground_y(p))>.002
			if stray:
				st.bad+=1
				if st.sample=="":st.sample="%s @ %.2f,%.2f"%[node.name,p.x,p.y]
	for k in 5:
		var st:Dictionary=stats[k]
		check(st.instances>0,"第 %d 型 %s 没有实例"%[k,LABEL[k]])
		if rendered:
			check(st.bad==0,"%s 有 %d 个实例出块、越界、进留白或根位悬空，如 %s"%[LABEL[k],st.bad,st.sample])
		print("MEADOW kind=",k," ",LABEL[k]," batches=",st.batches," instances=",st.instances," cells=",st.cells.size()," tris=",st.tris," bad=",st.bad)
	print("MEADOW batches=",found.size()," instances=",total)
	if not rendered:print("MEADOW roots=无头不核，实例矩阵留隔离桌面版")

# 实按 N 到草地站后按住 W 逐帧走一段。原地时转个向再走，队伍始终跟实际按键走。
func _walk() -> bool:
	var begin:Vector2=town.pos
	var start:PackedVector3Array=town.party.soles.duplicate()
	_press(KEY_W,true)
	var prev:Vector2=town.pos
	var still:=0
	for i in 96:
		_step(.03)
		var here:Vector2=town.pos
		if here.distance_to(prev)<.001:
			still+=1
			if still%8==0:town.yaw+=PI*.25
		else:
			still=0
		prev=here
	_press(KEY_W,false)
	var now:PackedVector3Array=town.party.soles
	var moved:=0
	for i in mini(start.size(),now.size()):
		if now[i].distance_to(start[i])>.05:moved+=1
	check(moved==5,"按住 W 行进后五枚脚底仅 %d 枚移动"%moved)
	print("MEADOW walk=",snappedf(begin.distance_to(town.pos),.1),"m soles_moved=",moved)
	return begin.distance_to(town.pos)>.5

# 伙伴会停下后再散开：先等五枚脚底站定，再验证尾迹收拢收敛。
func _converge() -> void:
	var prev:PackedVector3Array=town.party.soles.duplicate()
	var calm:=0
	for i in 240:
		_step(.03)
		var now:PackedVector3Array=town.party.soles
		var drift:=0.
		for j in mini(prev.size(),now.size()):
			drift=maxf(drift,now[j].distance_to(prev[j]))
		prev=now.duplicate()
		if drift<.0005:calm+=1
		else:calm=0
		if calm>=12:break
	check(calm>=12,"伙伴未在等待期内站定")
	var last:=-1.
	var shrink:=true
	for i in 45:
		_step(.03)
		var reach:=_reach()
		if last>=0. and reach>last+.002:shrink=false
		last=reach
	check(shrink and last<.05,"站定后尾迹未收敛（末距 %.3f）"%last)
	print("MEADOW rebound_end=",snappedf(last,.001))

func _still(nodes:Array,pose:Array[Transform3D],counts:PackedInt64Array,tag:String) -> void:
	for i in nodes.size():
		check(nodes[i].global_transform==pose[i],"%s后草地批次漂移 %s"%[tag,nodes[i].name])
		var mm:MultiMesh=nodes[i].multimesh
		check(mm!=null and counts[i]>=0 and mm.instance_count==counts[i],"实例数在暂停恢复间变化 "+nodes[i].name)

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	rendered=DisplayServer.get_name()!="headless"
	Input.use_accumulated_input=false
	check(town.is_node_ready(),"hills.tscn 一帧后未就绪")
	var found:=_meadows()
	if found.is_empty():
		check(false,"未发现 Meadow_ 前缀批次，五型草地尚未接入")
	else:
		_distribution(found,{})
	# 实按 N 到草地首站：到站后尾迹重置回五枚脚底。
	_tap(KEY_N)
	for i in 6:_step(.03)
	if town.MEADOWS.size()>0:
		var at:Vector2=town.MEADOWS[0][0]
		check(town._meadow_index==0 and town.pos.distance_to(at)<.01,"N 未落到首站 %s（现 %s）"%[str(at),str(town.pos)])
	_trail_reset("到站")
	_soles_ok("到站")
	# 按住 W 走一段草地，逐帧实际时间步。
	var trail0:Variant=_copy(_trail())
	var stand:Variant=_copy(_feet())
	if not _walk():check(false,"N 站四向被堵，按住 W 未能走动")
	_trail_ok("行进")
	_soles_ok("行进")
	check(_trail()!=trail0,"行进后 meadow 的 trail 未更新")
	check(_feet()!=stand,"行进后 meadow 的 feet 未更新")
	# 放手先证偏移非零；伙伴站定前不强求单调收敛。
	var reach0:=_reach()
	check(reach0>.01,"放手时尾迹无行进偏移（%.3f）"%reach0)
	print("MEADOW offset0=",snappedf(reach0,.001))
	# 趁尾迹尚有偏移测开图冻结：feet、trail、风时与批次全部暂停。
	_tap(KEY_TAB)
	_step(.033)
	check(town.map_open,"Tab 未展开大地图")
	var held_feet:Variant=_copy(_feet())
	var held_trail:Variant=_copy(_trail())
	var held_wind:float=_wind()
	var nodes:Array=[]
	var counts:PackedInt64Array=[]
	var pose:Array[Transform3D]=[]
	for e in found:
		var node:MultiMeshInstance3D=e[3]
		nodes.append(node)
		counts.append(node.multimesh.instance_count if node.multimesh else -1)
		pose.append(node.global_transform)
	for i in 4:_step(.125)
	check(is_equal_approx(_wind(),held_wind),"开图后 meadow 的 wind_time 未冻结")
	_feet_frozen(held_feet,"开图")
	_trail_frozen(held_trail,"开图")
	_still(nodes,pose,counts,"开图")
	# 关图：风时恢复，脚底与尾迹继续跟进，批次与实例数不变。
	_tap(KEY_TAB)
	_step(.033)
	check(not town.map_open,"再次 Tab 未收起地图")
	var resumed:float=_wind()
	for i in 3:_step(.125)
	check(is_equal_approx(_wind(),resumed+.375),"关图后 meadow 的 wind_time 未恢复")
	check(_feet()!=held_feet,"关图后 meadow 的 feet 未恢复跟进")
	check(_trail()!=held_trail,"关图后 meadow 的 trail 未恢复回弹")
	_trail_ok("恢复")
	_soles_ok("恢复")
	_still(nodes,pose,counts,"关图")
	# 等伙伴站定，再查尾迹收拢。
	_converge()
	_trail_ok("收敛")
	# 切站：N 下一站，尾迹跨站重新起算，不带旧站残留。
	_tap(KEY_N)
	for i in 4:_step(.03)
	_trail_reset("切站")
	_soles_ok("切站")
	print("MEADOW failures=",failed)
	quit(int(failed>0))
