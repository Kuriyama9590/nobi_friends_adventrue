extends RefCounted
## 雪镇低角度天光。沿用场景光照网格和夜间灯位，只让可见几何体遮住直射的这部分。
const SURFACE_ATLAS=preload("res://snow_street/winter_surfaces.res")
const TOWN=preload("res://snow_street/town.gdshader")
const Joinery=preload("res://snow_street/winter_joinery.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
var joinery:Joinery
var decorated:={}
var key:DirectionalLight3D
var ceiling:MeshInstance3D
var plaster:ShaderMaterial
var last_hour:=-1.
var last_zone:=-1
var last_dusk:=-1.

const ROOM_PARTS:="res://snow_street/winter_layout.res"
const Backyard=preload("res://snow_street/backyard_handmade.gd")
var _parts:Dictionary={}
var _loaded:Dictionary={}

# 旧手作文件作为缺件回退。正常运行读取由 Blender 逐组复核的摆放数据，
# 沿用原来的层级、暖光、隐藏规则、MultiMesh 和商店首次进门时机。
func _place_parts(zone:int)->bool:
	if _parts.is_empty() or not _parts.has(zone):return false
	var items:Array=_parts[zone]
	if items.is_empty():return false
	var ready:={}
	var total:=0
	for row:Array in items:
		if row.size()!=4 or not row[0] is NodePath or not row[1] is int or not row[2] is Vector2i or not row[3] is PackedFloat32Array:
			return false
		var layer:=joinery.root.get_node_or_null(row[0]) as Node3D
		var kind:int=row[1]
		var positions:PackedFloat32Array=row[3]
		var k:=[layer,kind,row[2]]
		if layer==null or kind<0 or kind>10 or (kind==10 and zone!=0) or ready.has(k) or positions.is_empty() or positions.size()%16!=0:
			return false
		ready[k]=positions
		total+=positions.size()/16
	if zone==0:
		# 柴架和雪铲已经是独立的可编辑场景，不能再用静态零件画一次。
		if not Backyard._mount_woodpile_glb(joinery.root.get_node("Garden"),Backyard.RACK_ORIGIN):
			return false
		if joinery.meshes.size()==10:
			joinery.meshes.append(preload("res://snow_street/listening_booth.gd")._cyl_mesh())
	joinery.groups=ready
	joinery.pieces=total
	_loaded[zone]=total
	return true

func _read_parts()->void:
	_parts={}
	_loaded.clear()
	if not ResourceLoader.exists(ROOM_PARTS):return
	var bundle:=ResourceLoader.load(ROOM_PARTS)
	if bundle and bundle.get_meta("format",0)==1 and bundle.get_meta("layers",{}) is Dictionary:
		_parts=bundle.get_meta("layers",{})

func install(game)->void:
	install_street(game)
	game.interior.set_shader_parameter("winter_surfaces",SURFACE_ATLAS)
	joinery.begin(game.get_node("Rooms"),game.interior)
	if not _place_parts(1):
		preload("res://snow_street/home_handmade.gd").build(joinery)
	joinery.finish()
	casters(game.get_node("Rooms"))
	casters(game.art.stores)
	var panel:=PlaneMesh.new()
	panel.size=Vector2(20.,14.)
	panel.flip_faces=true
	plaster=ShaderMaterial.new()
	plaster.shader=preload("res://snow_street/home_ceiling.gdshader")
	ceiling=MeshInstance3D.new()
	ceiling.name="HomeCeiling"
	ceiling.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ceiling.mesh=panel
	ceiling.material_override=plaster
	ceiling.hide()
	game.get_node("Rooms").add_child(ceiling)

# 离线取窗景也用同一盏天光和同一套街道投影。
func install_street(game)->void:
	game.surface.set_shader_parameter("winter_surfaces",SURFACE_ATLAS)
	joinery=Joinery.new(game.district)
	joinery.begin(game.district,game.surface,true)
	_read_parts()
	if not _place_parts(0):
		preload("res://snow_street/snow_architecture.gd").build(joinery)
		preload("res://snow_street/toy_shopfront.gd").build(joinery)
		preload("res://snow_street/winter_shopfronts.gd").build(joinery)
		preload("res://snow_street/winter_stalls.gd").build(joinery)
		joinery.use("Horizon")
		preload("res://snow_street/river_handmade.gd").build(joinery)
		joinery.use("Horizon")
		preload("res://snow_street/bridge_handmade.gd").build(joinery)
		joinery.use("Garden")
		preload("res://snow_street/backyard_handmade.gd").build(joinery, game.district.get_node("Garden"))
		preload("res://snow_street/yard_stage.gd").snowbank(joinery)
		joinery.use("Music")
		preload("res://snow_street/arcade_gallery.gd").build(joinery)
		preload("res://snow_street/listening_booth.gd").build(joinery)
	joinery.finish()
	key=DirectionalLight3D.new()
	key.name="WinterSun"
	key.light_cull_mask=1
	key.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	key.shadow_enabled=true
	# 视角靠近角色，一张近处阴影图即可，避免把全街和整层家具重复提交两次。
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	key.shadow_normal_bias=1.05
	key.shadow_bias=.07
	key.shadow_blur=1.44
	game.add_child(key)
	casters(game.district,game.district.get_node("Horizon"))
	merge_static_batches(game.district)

## 将纯静态外景层中按 16m 切碎的同网格/同材质/同阴影 MultiMesh 按大格合并，显著压降移动端 DrawCall，实例缓冲逐字节保持一致。
func merge_static_batches(district:Node3D)->void:
	const TARGETS:={"Horizon":128.,"Neighbors":64.,"Ground":64.,"Laneways":48.,"Market":48.,"North":48.,"Evening":48.,"Square":48.}
	for branch_name in TARGETS:
		var root_node:=district.get_node_or_null(branch_name) as Node3D
		if root_node==null or not root_node.transform.is_equal_approx(Transform3D.IDENTITY):continue
		var cell_size:float=TARGETS[branch_name]
		var buckets:={}
		var victims:Array[MultiMeshInstance3D]=[]
		for node in root_node.find_children("*","MultiMeshInstance3D",true,false):
			var mm_node:=node as MultiMeshInstance3D
			if mm_node==null or not mm_node.visible or mm_node.multimesh==null:continue
			if not mm_node.transform.is_equal_approx(Transform3D.IDENTITY):continue
			var p_node:=mm_node.get_parent() as Node3D
			if p_node==null or (p_node!=root_node and (p_node.get_parent()!=root_node or not p_node.transform.is_equal_approx(Transform3D.IDENTITY))):continue
			var mm:=mm_node.multimesh
			if mm.transform_format!=MultiMesh.TRANSFORM_3D or not mm.use_custom_data or mm.instance_count<=0:continue
			var buf:=mm.buffer
			if buf.size()!=mm.instance_count*16:continue
			# 用首个实例的世界坐标确定所属大格（原切片本身就在 16m 格内）。
			var cx:=floori(buf[3]/cell_size)
			var cz:=floori(buf[11]/cell_size)
			var k:=[mm.mesh,mm_node.material_override,mm_node.cast_shadow,mm_node.layers,cx,cz]
			if not buckets.has(k):buckets[k]=[]
			buckets[k].append(mm_node)
		for k in buckets:
			var list:Array=buckets[k]
			if list.size()<=1:continue
			var total_inst:=0
			var merged_buf:=PackedFloat32Array()
			for item:MultiMeshInstance3D in list:
				total_inst+=item.multimesh.instance_count
				merged_buf.append_array(item.multimesh.buffer)
				victims.append(item)
			var new_mm:=MultiMesh.new()
			new_mm.transform_format=MultiMesh.TRANSFORM_3D
			new_mm.use_custom_data=true
			new_mm.mesh=k[0]
			new_mm.instance_count=total_inst
			new_mm.buffer=merged_buf
			var merged_node:=MultiMeshInstance3D.new()
			merged_node.name="Merged_%d_%d_%d"%[k[4],k[5],merged_buf.size()]
			merged_node.multimesh=new_mm
			merged_node.material_override=k[1]
			merged_node.cast_shadow=k[2]
			merged_node.layers=k[3]
			root_node.add_child(merged_node)
		for old_node in victims:
			var old_parent:=old_node.get_parent()
			old_node.get_parent().remove_child(old_node)
			old_node.free()
			if old_parent!=root_node and old_parent.get_child_count()==0:
				old_parent.get_parent().remove_child(old_parent)
				old_parent.free()

func casters(root:Node,horizon:Node=null)->void:
	for batch:MultiMeshInstance3D in root.find_children("*","MultiMeshInstance3D",true,false):
		if not (batch.material_override is ShaderMaterial) or batch.material_override.shader!=TOWN:continue
		if horizon and horizon.is_ancestor_of(batch):continue
		# 室内顶盖只用来封住仰视镜头，避免俯视切掉顶盖时整层一起变亮。
		if batch.get_parent().name in [&"HallLid",&"MusicLid",&"Ceiling"]:continue
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func photo(street,dusk:float)->void:
	street.set_night(dusk>.5)
	var ray:=orient(0,dusk,0.,false)
	street.surface.set_shader_parameter("sun_ray",ray)

func update(game,zone:int,dusk:float)->void:
	var hour:float=clampf((game.sim.minutes-780.)/433.,-1.,1.)*(1.-dusk)
	if last_zone==zone and absf(dusk-last_dusk)<.0001 and absf(hour-last_hour)<.0004:return
	# 同一店的细部随楼层保留。只在首次进门时布置，不在开场生成整条街的室内。
	if last_zone!=zone and Shops.interior(zone) and not decorated.has(zone):
		var store:Node3D=game.art.stores.get_node("Room%d"%zone)
		joinery.begin(store,game.surface)
		if not _place_parts(zone):
			preload("res://snow_street/shop_handmade.gd").build(joinery,zone)
		joinery.finish()
		decorated[zone]=true
	last_hour=hour
	last_dusk=dusk
	last_zone=zone
	var house:=zone in [1,2]
	ceiling.visible=house
	if house:
		plaster.set_shader_parameter("dusk",dusk)
		ceiling.position=Vector3(10.,3.87 if zone==1 else 7.47,7.)
	var ray:=orient(zone,dusk,hour,game.ui.phone)
	for mat:ShaderMaterial in [game.surface,game.interior]:
		mat.set_shader_parameter("sun_ray",ray)

func orient(zone:int,dusk:float,hour:float,phone:bool)->Vector4:
	var outside:=zone in [0,3]
	var house:=zone in [1,2]
	var sun:=Vector3(-.78,.94-.34*absf(hour),.48-.67*hour).normalized()
	if house:
		sun=Vector3(-.63-.45*hour,.825-.27*absf(hour),-.95).normalized()
	elif zone==30:sun=Vector3(-.39,.70,1.).normalized()
	elif not outside:sun=Vector3(-1.,.774,.369).normalized()
	var v:=sun.lerp(Vector3(-.39,1.,.25).normalized(),dusk*.78).normalized()
	key.look_at_from_position(Vector3.ZERO,-v,Vector3.UP)
	var mobile_gpu:bool=phone or OS.has_feature("mobile")
	key.shadow_bias=.12 if mobile_gpu else .07
	key.shadow_normal_bias=1.25 if mobile_gpu else 1.05
	key.directional_shadow_max_distance=(21. if phone else 30.) if outside else (20. if zone in [4,5] else 14.)
	return Vector4(v.x,v.y,v.z,dusk)
