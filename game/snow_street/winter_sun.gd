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

func install(game)->void:
	install_street(game)
	game.interior.set_shader_parameter("winter_surfaces",SURFACE_ATLAS)
	joinery.begin(game.get_node("Rooms"),game.interior)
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
	preload("res://snow_street/snow_architecture.gd").build(joinery)
	preload("res://snow_street/toy_shopfront.gd").build(joinery)
	preload("res://snow_street/winter_stalls.gd").build(joinery)
	joinery.use("Horizon")
	preload("res://snow_street/river_handmade.gd").build(joinery)
	joinery.use("Horizon")
	preload("res://snow_street/bridge_handmade.gd").build(joinery)
	joinery.finish()
	key=DirectionalLight3D.new()
	key.name="WinterSun"
	key.light_cull_mask=1
	key.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	key.shadow_enabled=true
	# 视角靠近角色，一张近处阴影图即可，避免把全街和整层家具重复提交两次。
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	key.shadow_normal_bias=.95
	key.shadow_bias=.04
	key.shadow_blur=1.44
	game.add_child(key)
	casters(game.district,game.district.get_node("Horizon"))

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
	key.directional_shadow_max_distance=(21. if phone else 30.) if outside else (20. if zone in [4,5] else 14.)
	return Vector4(v.x,v.y,v.z,dusk)
