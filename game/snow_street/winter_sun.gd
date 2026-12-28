extends RefCounted
## 雪镇低角度天光。沿用场景光照网格和夜间灯位，只让可见几何体遮住直射的这部分。
const SURFACE_ATLAS=preload("res://snow_street/winter_surfaces.res")
const TOWN=preload("res://snow_street/town.gdshader")
const Joinery=preload("res://snow_street/winter_joinery.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
var joinery:Joinery
var river:=preload("res://snow_street/river_furnish.gd").new()
var grove:=preload("res://snow_street/spruce_grove.gd").new()
var decorated:={}
var key:DirectionalLight3D
var ceiling:MeshInstance3D
var plaster:ShaderMaterial
var last_hour:=-1.
var last_zone:=-1
var last_dusk:=-1.

const Fittings=preload("res://snow_street/winter_fittings.gd")
var _parts:Dictionary={}
var _loaded:Dictionary={}

# 只在首次进入时装配当前层的 Blender 摆位，保持原场景的楼层、暖光、着色和隐藏规则。
func _place_parts(zone:int)->bool:
	var parts:=Fittings.read_layer(_parts,zone,joinery.root)
	if parts.is_empty():
		push_error("冬日摆位读取失败，分区 %d，请核对 winter_layout.res 与场景层级。"%zone)
		return false
	if zone==0:
		if joinery.meshes.size()==10:
			joinery.meshes.append(Joinery.unit("黑胶圆盘"))
		# 独立场景损坏时只影响这两件道具，街上其余摆位照常加载。
		if not Fittings.mount_woodpile(joinery.root.get_node_or_null("Garden") as Node3D):
			push_warning("后院柴架和雪铲不完整，已跳过这两件。")
	joinery.groups=parts.groups
	joinery.pieces=parts.pieces
	_loaded[zone]=parts.pieces
	return true

func install(game)->void:
	install_street(game,game.mobile_budget.active)
	game.interior.set_shader_parameter("winter_surfaces",SURFACE_ATLAS)
	joinery.begin(game.get_node("Rooms"),game.interior)
	_place_parts(1)
	joinery.finish()
	casters(game.get_node("Rooms"))
	casters(game.art.stores)
	var panel:=Joinery.unit("客厅顶面")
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
func install_street(game,phone_budget:=false)->void:
	game.surface.set_shader_parameter("winter_surfaces",SURFACE_ATLAS)
	joinery=Joinery.new(game.district)
	joinery.begin(game.district,game.surface,true)
	_parts=Fittings.layers()
	_loaded.clear()
	decorated.clear()
	_place_parts(0)
	joinery.finish()
	var failure:=preload("res://snow_street/river_cut.gd").apply(game.district)
	var plant:=false
	if failure!="":
		push_error(failure)
	else:
		var cleared:=preload("res://snow_street/tree_patch.gd").apply(game.district)
		plant=cleared.is_empty()
		if not plant:push_error(cleared)
		preload("res://snow_street/river_terrain.gd").install(game)
		river.install(game,joinery)
	joinery.begin(game.district,game.surface,true)
	joinery.use("House")
	preload("res://snow_street/yard_stage.gd").snowbank(joinery)
	joinery.finish()
	key=DirectionalLight3D.new()
	key.name="WinterSun"
	key.light_cull_mask=1
	key.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	# 移动端常驻烘焙明暗与脚下接触阴影。跨门时不重新申请光源阴影图。
	key.shadow_enabled=not phone_budget
	# 视角靠近角色，一张近处阴影图即可，避免把全街和整层家具重复提交两次。
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	key.shadow_normal_bias=1.05
	key.shadow_bias=.07
	key.shadow_blur=1.44
	game.add_child(key)
	casters(game.district,game.district.get_node("Horizon"))
	# 手机上保留母版的 16 米小格。大格横跨数条街，门口只看到一个角也会提交整格。
	if not phone_budget:merge_static_batches(game.district)
	# 同一片林子的两档网格必须共用裁剪边界，不能混进无距离分档的街景合批。
	if plant:grove.install(game.district,game.surface)
	if phone_budget:game.mobile_budget.prepare_street(game)

## 桌面端视距较远，将同网格、同材质、同阴影的静态层按大格合并，不改实例缓冲。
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
	grove.light(ray)
	street.surface.set_shader_parameter("sun_ray",ray)

func update(game,zone:int,dusk:float)->void:
	river.update(game,zone)
	if game.mobile_budget.active:game.mobile_budget.street_view(game,zone)
	var hour:float=clampf((game.sim.minutes-780.)/433.,-1.,1.)*(1.-dusk)
	if last_zone==zone and absf(dusk-last_dusk)<.0001 and absf(hour-last_hour)<.0004:return
	# 同一店的细部随楼层保留。只在首次进门时布置，不在开场生成整条街的室内。
	if last_zone!=zone and Shops.interior(zone) and not decorated.has(zone):
		game.mobile_budget.note("shop.begin zone=%d"%zone)
		var store:Node3D=game.art.stores.get_node("Room%d"%zone)
		joinery.begin(store,game.surface)
		var mounted:=_place_parts(zone)
		joinery.finish()
		if mounted:decorated[zone]=true
		game.mobile_budget.note("shop.ready zone=%d ok=%d"%[zone,int(mounted)])
	last_hour=hour
	last_dusk=dusk
	last_zone=zone
	var house:=zone in [1,2]
	ceiling.visible=house
	if house:
		plaster.set_shader_parameter("dusk",dusk)
		ceiling.position=Vector3(10.,3.87 if zone==1 else 7.47,7.)
	var ray:=orient(zone,dusk,hour,game.ui.phone)
	grove.light(ray)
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
