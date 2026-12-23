extends RefCounted
## 两个房间只共用一台小相机。把反射相机移到镜后，近裁面恰好穿过镜面，
## 按镜框相对视点的偏移做离轴投影，人物、帽子、衣服和挥手用场内同一套模型。
const MAIN_ONLY:=1<<19
const REFLECTION_ONLY:=1<<18
var view:SubViewport
var lens:Camera3D
var pane:MeshInstance3D
var surfaces:Array[MeshInstance3D]=[]

func setup(game,room:Node3D,home:Node3D)->void:
	if DisplayServer.get_name()=="headless":return
	surfaces=[room.get_node("Mirrors/Batch_mirror"),home.get_node("Batch_mirror")]
	for surface in surfaces:surface.layers=MAIN_ONLY
	view=SubViewport.new()
	view.name="DressingReflection"
	view.transparent_bg=true
	view.gui_disable_input=true
	view.size=Vector2i(240,504)
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	game.add_child(view)
	lens=Camera3D.new()
	game.camera.cull_mask&=~REFLECTION_ONLY
	lens.cull_mask=1|REFLECTION_ONLY
	view.add_child(lens)
	lens.current=true

func stop()->void:
	if not pane:return
	pane.material_override.set_shader_parameter("live",false)
	pane.material_override.set_shader_parameter("reflection",null)
	pane=null
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED

func sync(eye:Camera3D,in_store:bool)->void:
	if not view:return
	var surface:=surfaces[0 if in_store else 1]
	if not surface.is_visible_in_tree() or eye.projection!=Camera3D.PROJECTION_PERSPECTIVE:
		stop()
		return
	var box:=surface.get_aabb()
	var middle:=surface.to_global(box.get_center())
	var normal:=Vector3.BACK if in_store else Vector3.LEFT
	var pos:=eye.get_camera_transform().origin
	var ray:=pos-middle
	var gap:=normal.dot(ray)
	if gap<.24 or gap>12. or eye.is_position_behind(middle) or not eye.is_position_in_frustum(middle) and not eye.is_position_in_frustum(middle-Vector3.UP*.71):
		stop()
		return
	if pane!=surface:
		stop()
		pane=surface
		pane.material_override.set_shader_parameter("reflection",view.get_texture())
		pane.material_override.set_shader_parameter("live",true)
		view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		var h:=box.size.y
		view.size=Vector2i(roundi(504.*maxf(box.size.x,box.size.z)/h),504)
	var origin:=pos-normal*(2.*gap)
	lens.global_transform=Transform3D(Basis.looking_at(normal,Vector3.UP),origin)
	var relative:=lens.to_local(middle)
	lens.set_frustum(box.size.y,Vector2(relative.x,relative.y),gap,gap+16.)
