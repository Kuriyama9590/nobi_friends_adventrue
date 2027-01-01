extends RefCounted
## 拍摄锚点和朝外法线。住宅每层四面，电玩城每层一面。
const VIEWS=[
	[Vector3(6,2.1,-.56),Vector3.FORWARD],
	[Vector3(6,2.43,14.71),Vector3.BACK],
	[Vector3(-.5,2.37,7),Vector3.LEFT],
	[Vector3(20.5,2.37,7),Vector3.RIGHT],
	[Vector3(11,6,.35),Vector3.FORWARD],
	[Vector3(10,6,14.42),Vector3.BACK],
	[Vector3(1.48,6,6),Vector3.LEFT],
	[Vector3(20.5,6,7.5),Vector3.RIGHT],
	[Vector3(-49,2.15,-50.33),Vector3.BACK],
	[Vector3(-49,7.15,-50.33),Vector3.BACK]
]
const FOV=110.
const ATLAS="res://snow_street/window_views.res"
const UPPER_PATH:="res://snow_street/upper_window.res"
const UPPER_LIGHT:="res://snow_street/upper_window_light.res"
const UPPER_CROP:=Rect2(.15625,.3125,.65625,.5625)
var upper_glass:ShaderMaterial
var watching_upper:=false
var arcade_connected:=false
var near_upper:=false
var pending_upper:=""
const UpperStreet=preload("res://snow_street/upper_street.gd")
var pedestrians:UpperStreet

# 只在早餐后靠近后院玻璃的几句里打开。让玻璃里的表情、衣服和动作与当前模型一致。
const FIGURES:=1<<16
var parlor:MeshInstance3D
const Curtain=preload("res://snow_street/parlor_drapes.gd")
const KitchenSash=preload("res://snow_street/kitchen_sash.gd")
var drapes: Curtain
var small: Curtain
var bedroom: Curtain
var mirror:SubViewport
var lens:Camera3D
var masked:Array[GeometryInstance3D]=[]
var fronts:Array[MeshInstance3D]=[]
var panes:Array[ShaderMaterial]=[]
var glass:=preload("res://snow_street/window.gdshader")
var texture:Texture2D=load(ATLAS)

func pane(wall:Node3D,tile:int,point:Vector3,w:float,h:float)->void:
	var quad:=QuadMesh.new()
	quad.size=Vector2(w,h)
	var mat:=ShaderMaterial.new()
	mat.shader=glass
	mat.set_shader_parameter("atlas",texture)
	mat.set_shader_parameter("tile",tile)
	mat.set_shader_parameter("anchor",VIEWS[tile][0])
	mat.set_shader_parameter("outward",VIEWS[tile][1])
	if tile==9:upper_glass=mat
	panes.append(mat)
	var part:=MeshInstance3D.new()
	part.mesh=quad
	part.material_override=mat
	part.position=point
	if tile%4 in [2,3] and tile<8:part.rotation.y=PI*.5
	wall.add_child(part)
	if tile>=8:fronts.append(part)
	if tile==0:parlor=part
	if tile>0 and tile<8:_hang(wall,tile,point,w,h)

func _hang(wall:Node3D,tile:int,point:Vector3,w:float,h:float)->void:
	var cloth:Node3D
	if tile==4 and point.x==6.:
		bedroom=Curtain.new()
		bedroom.setup(true)
		cloth=bedroom
	elif not small:
		small=Curtain.new()
		small.setup(true)
		small.set_open(.085)
		cloth=small
	else:
		cloth=small.another_pair()
	cloth.name="WindowCurtain"+str(wall.get_child_count())
	wall.add_child(cloth)
	var axes:=Basis.looking_at(VIEWS[tile][1]).scaled_local(Vector3(w/6.,(h+.012)/Curtain.CLOTH_H,.82))
	cloth.transform=Transform3D(axes,point-axes*Vector3(6.,(Curtain.TOP_Y+Curtain.BOTTOM_Y)*.5,.022))
	# 通铺窗台向屋里伸到 z=1.663。床帘从它前面垂下，拉开前只从中缝透一点红。
	if cloth==bedroom:cloth.position.z+=.492

func setup(rooms:Node3D,district:Node3D)->void:
	# 一楼东墙靠冰箱那扇窗整扇移到 z=4.70 实墙段；窗框、玻璃底、窗景与内帘共用同一新中轴。
	var kitchen_moved:=KitchenSash.apply(rooms)
	# 玻璃嵌在木格与发光衬底之间，沿用原窗台、窗帘和格栅。
	for floor_id in [1,2]:
		var k:int=4*(floor_id-1)
		var top:bool=floor_id==2
		var y:=4.05 if top else .45
		var north:=rooms.get_node("Wall%dN"%floor_id)
		var south:=rooms.get_node("Wall%dS"%floor_id)
		if top:
			for x in [6.,13.,18.]:pane(north,k,Vector3(x,y+1.946,1.122),1.73 if x==18. else 3.24,1.52)
			for x in [4.5,13.49]:pane(south,k+1,Vector3(x,y+1.913,10.878),2.877,1.608)
			pane(south,k+1,Vector3(18,y+1.768,13.878),1.69,1.78)
			pane(south,k+1,Vector3(9,y+1.34,10.944),4.2,2.68)
		else:
			pane(north,0,Vector3(6,y+1.34,.056),6.,2.68)
			drapes=Curtain.new()
			north.add_child(drapes)
			drapes.setup()
			for x in [3.11,9.04]:pane(south,1,Vector3(x,y+1.978,13.878),3.998,1.641)
		for side in ["W","E"]:
			var length:=14. if not top else 10. if side=="W" else 13.
			var x:=19.87 if side=="E" else 2.13 if top else .13
			for j in [-1,0,1]:
				var z:float=(1. if top else .0)+length*(.5+j*.31)
				var w:float=2.
				var py:float=y+1.921
				var ph:float=1.562
				if kitchen_moved and floor_id==1 and side=="E" and j==-1:
					z=KitchenSash.NEW_Z
					w=KitchenSash.NEW_W
				# 一楼东墙第三扇整窗移到平台上方实墙段，与 Blender 工作副本 8 件差分同轴。
				if floor_id==1 and side=="E" and j==1:
					z=12.92
					py=2.92
					w=0.96
					ph=0.75
				pane(rooms.get_node("Wall%d%s"%[floor_id,side]),k+(2 if side=="W" else 3),Vector3(x,py,z),w,ph)
		pane(district.get_node("UpperFront" if top else "LowerFront"),9 if top else 8,Vector3(-49,7.49 if top else 2.49,-50.99),30.,5.)

func lighting(night:float)->void:
	if drapes:drapes.set_dusk(night)
	if bedroom:bedroom.set_dusk(night)
	if small:small.set_dusk(night)
	for mat in panes:mat.set_shader_parameter("after_dark",night)

func _end_reflection()->void:
	if not mirror or mirror.render_target_update_mode==SubViewport.UPDATE_DISABLED:return
	mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
	parlor.material_override.set_shader_parameter("show_friends",false)
	parlor.material_override.set_shader_parameter("portraits",null)
	for part in masked:
		if is_instance_valid(part):part.layers &= ~FIGURES
	masked.clear()

func _upper_source(g)->String:
	return UPPER_LIGHT if g.mobile_budget.active and g.mobile_budget.light else UPPER_PATH

func _take_upper()->Texture2D:
	if pending_upper.is_empty():return null
	var path:=pending_upper
	pending_upper=""
	return ResourceLoader.load_threaded_get(path) as Texture2D

func _prepare_upper(g)->void:
	# 只在接近互动点时预读一份。路过不进窗也要收回请求，退出机台后不立即重载。
	var near:bool=g.near_name=="观景窗"
	if near and not near_upper and pending_upper.is_empty():
		var path:=_upper_source(g)
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path)==OK:
			pending_upper=path
	near_upper=near
	if not near and not pending_upper.is_empty() and ResourceLoader.load_threaded_get_status(pending_upper)!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_take_upper()

func _station_changed(g)->void:
	# 快门会暂时隐藏控件。按机台状态保持原片和预览一致，退场才释放纹理。
	var watching:bool=g.arcade.active and g.arcade.station=="观景窗"
	if watching==watching_upper:return
	watching_upper=watching
	if watching:
		var path:=_upper_source(g)
		var requested:=pending_upper
		var detail:=_take_upper()
		if requested!=path:
			detail=load(path) as Texture2D if ResourceLoader.exists(path) else null
		if detail and detail.get_size() in [Vector2(1344,1440),Vector2(2016,2160)]:
			upper_glass.set_shader_parameter("upper_pair",detail)
			upper_glass.set_shader_parameter("upper_crop",Vector4(UPPER_CROP.position.x,UPPER_CROP.position.y,UPPER_CROP.size.x,UPPER_CROP.size.y))
			pedestrians=UpperStreet.new()
			pedestrians.open(g,VIEWS[9][0],FOV)
			var crop:=UpperStreet.CROP
			upper_glass.set_shader_parameter("street_crop",Vector4(crop.position.x,crop.position.y,crop.size.x,crop.size.y))
			upper_glass.set_shader_parameter("street_people",pedestrians.get_texture())
			return
	if pedestrians:
		upper_glass.set_shader_parameter("street_people",null)
		upper_glass.set_shader_parameter("street_crop",Vector4.ZERO)
		pedestrians.queue_free()
		pedestrians=null
	upper_glass.set_shader_parameter("upper_crop",Vector4.ZERO)
	upper_glass.set_shader_parameter("upper_pair",null)

func reflect_friends(g,inside:bool)->void:
	if upper_glass and DisplayServer.get_name()!="headless":
		if not arcade_connected:
			g.arcade.visibility_changed.connect(_station_changed.bind(g))
			g.tree_exiting.connect(_take_upper)
			arcade_connected=true
			_station_changed(g)
		_prepare_upper(g)
	# 日常只留窄缝。站到玻璃前找倒影的镜头才将两幅内帘收起。
	var at_glass:bool=inside and g.tale.guiding() and g.tale.st.key=="mantel" and g.tale.st.line>=3
	if drapes:drapes.set_open(1. if at_glass else 0.)
	if bedroom:
		var watching:bool=g.tale.guiding() and g.tale.st.key=="morning"
		var pulling:bool=watching and g.tale.st.line==9
		var found:bool=g.sim.done.get("tale_melody",false) and g.sim.date==25 and g.sim.minutes<720.
		var discovered:bool=g.tale.st.line>9 if watching else found
		var opening:=.7 if discovered else 0.
		if pulling and g.tale.action!="sill":
			opening=.7 if g.ui.motion_off else .7*smoothstep(0.,.68,g.tale.age)
		bedroom.set_open(opening)
	if not inside or not g.tale.guiding() or g.tale.st.key!="mantel" or g.tale.st.line<3 or g.ui.page!="" or g.eve.active or not parlor or not parlor.is_visible_in_tree() or DisplayServer.get_name()=="headless":
		_end_reflection()
		return
	var center:=parlor.global_position
	var eye:Vector3=g.camera.get_camera_transform().origin
	var gap:=eye.z-center.z
	if gap<=.25:
		_end_reflection()
		return
	if not mirror:
		mirror=SubViewport.new()
		mirror.name="ParlorReflection"
		mirror.transparent_bg=true
		mirror.gui_disable_input=true
		mirror.size=Vector2i(992,443)
		mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
		g.add_child(mirror)
		lens=Camera3D.new()
		lens.cull_mask=FIGURES
		mirror.add_child(lens)
		lens.current=true
	if mirror.render_target_update_mode==SubViewport.UPDATE_DISABLED:
		for friend in g.art.models:
			for part:GeometryInstance3D in friend.find_children("*","GeometryInstance3D",true,false):
				if part.layers&FIGURES:continue
				masked.append(part)
				part.layers |= FIGURES
		parlor.material_override.set_shader_parameter("portraits",mirror.get_texture())
		parlor.material_override.set_shader_parameter("show_friends",true)
		mirror.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	lens.global_transform=Transform3D(Basis.looking_at(Vector3.BACK,Vector3.UP),eye-Vector3.BACK*(gap*2.))
	var relative:=lens.to_local(center)
	lens.set_frustum(parlor.mesh.size.y,Vector2(relative.x,relative.y),gap,gap+6.)
