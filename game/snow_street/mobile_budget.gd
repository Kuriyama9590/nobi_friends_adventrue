extends RefCounted
## 只缩放 3D。画布、文字、手势仍使用设备的完整分辨率。
const TRACE:="user://winter_street.log"
const PREVIOUS:="user://winter_street.previous.log"
const TRACE_LIMIT:=32768
const FRAME_LIMITS:=[30,45,60]
const HEIGHTS:=[540.,720.,1080.]
const PIXELS:=[610000.,1100000.,2400000.]
const LOD:=[4.,2.5,1.5]
var active := OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web") or "--mobile-budget" in OS.get_cmdline_user_args()
var quality:=1
var fps_limit:=30
var light:bool:
	get:return quality==0
var _trace:FileAccess
var _pending:=""
var _remaining:=0
var _started:=0
var _checkpoint_delay:=0
var _deferred_time:=0.
var _supper_mark:=-1
var prior := {}
var ceiling := 1.
var elapsed := 0.
var frames := 0
var slow := 0
var fast := 0
var display := Vector2i.ZERO
var high_view:=false
var details:Array[GeometryInstance3D]=[]
var limits:=PackedFloat32Array()

# 只写程序生成的阶段代号、相对耗时和资源计数。保留两段有上限的本机记录。
func _open_trace(roll:bool)->void:
	if _trace:_trace.close()
	_trace=null
	if roll:
		var folder:=DirAccess.open("user://")
		if not folder or folder.rename(TRACE.get_file(),PREVIOUS.get_file())!=OK:return
	var mode:=FileAccess.READ_WRITE if FileAccess.file_exists(TRACE) else FileAccess.WRITE_READ
	_trace=FileAccess.open(TRACE,mode)
	if _trace:_trace.seek_end()

func trace_text()->String:
	var text:=""
	for path in [PREVIOUS,TRACE]:
		if not FileAccess.file_exists(path):continue
		var file:=FileAccess.open(path,FileAccess.READ)
		if not file:continue
		if file.get_length()<=TRACE_LIMIT+512:text+=file.get_as_text()
		file.close()
	return text

func start(game)->void:
	if not active:return
	var prefs:=ConfigFile.new()
	prefs.load(game.PREFS)
	var ram:=int(OS.get_memory_info().get("physical",-1))
	var legacy:bool=prefs.get_value("graphics","light",OS.has_feature("web") or (ram>0 and ram<=4096*1048576))==true
	quality=0 if legacy else 1
	if not OS.has_feature("web"):
		var level:Variant=prefs.get_value("graphics","quality",quality)
		var limit:Variant=prefs.get_value("graphics","fps_limit",30)
		if level is int and level>=0 and level<HEIGHTS.size():quality=level
		if limit is int and limit in FRAME_LIMITS:fps_limit=limit
	if "--light-street" in OS.get_cmdline_user_args():quality=0
	# 网页的 user:// 持久化到 IndexedDB，不持续写入诊断日志。
	if OS.has_feature("web"):return
	_open_trace(false)
	game.autosave.writing.connect(_writing)
	game.autosave.written.connect(_written)
	var version:=str(ProjectSettings.get_setting("application/config/version",""))
	if version.is_empty():version="dev"
	note("boot build=%s quality=%d fps=%d ram=%d units=ms,MiB"%[version,quality,fps_limit,_mib(ram)])

func _mib(bytes:int)->int:
	return roundi(bytes/1048576.) if bytes>0 else -1

func note(step:String)->void:
	if not _trace:return
	if _trace.get_position()>=TRACE_LIMIT:
		_open_trace(true)
		if not _trace:return
	var memory:=OS.get_memory_info()
	# -1 代表该驱动或发行模板没有提供数据。显存为引擎估计值，不能与系统用量相加。
	var row:="%d f=%d %s heap=%d avail=%d gfx=%d pipes=%d" % [
		Time.get_ticks_msec(),Engine.get_process_frames(),step,
		_mib(int(Performance.get_monitor(Performance.MEMORY_STATIC))),
		_mib(int(memory.get("available",-1))),
		_mib(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)]
	_trace.store_line(row)
	_trace.flush()

func _writing()->void:
	note("save.begin")

func _written(ok:bool,usec:int,changed:bool)->void:
	note("save.end ok=%d changed=%d us=%d"%[int(ok),int(changed),usec])

func reset_supper_view()->void:
	_supper_mark=-1

# 围炉只在阶段、画质、树灯变化或重新进场时取一次场景状态。
# 这是送绘前的节点和材质计数，不能用来判断设备最后是否画出了像素。
func supper_view(game,zone:int)->void:
	if not _trace:return
	if zone!=1 or game.sim.days.tale.key!="meal":
		_supper_mark=-1
		return
	var phase:=0
	if game.sim.days.tale.away:phase=4
	elif game.sim.done.get("tale_soup_shared",false):phase=3
	elif game.tale.wait_for=="blocked":phase=2
	elif game.tale.wait_for=="loaded":phase=1
	var mark:=phase*8+quality*2+int(game.sim.tree_on)
	if mark==_supper_mark:return
	_supper_mark=mark
	var rooms:Node3D=game.get_node("Rooms")
	var visible:=0
	var shared:=0
	for batch in rooms.find_children("*","MultiMeshInstance3D",true,false):
		if not batch.is_visible_in_tree():continue
		visible+=1
		if batch.material_override==game.interior:shared+=1
	var grid=game.interior.get_shader_parameter("radiance_grid")
	var lights=game.interior.get_shader_parameter("home_lights")
	var night=game.interior.get_shader_parameter("night")
	note("supper.view phase=%s backend=%s quality=%d rooms=%d upper=%d batches=%d shared=%d grid=%d tree=%d fire=%d night=%.3f"%[
		["dinner","loaded","blocked","shared","away"][phase],RenderingServer.get_current_rendering_method(),quality,
		int(rooms.is_visible_in_tree()),int(rooms.get_node("Upper").is_visible_in_tree()),visible,shared,
		grid.get_depth() if grid is ImageTexture3D else -1,int(lights.x) if lights is Vector2 else -1,
		int(lights.y) if lights is Vector2 else -1,night if night is float else -1.])

func crossing(game,previous:int,zone:int)->void:
	if not active:return
	var route:="story" if game.tale.guiding() else ("yard" if game.yard.walking else "walk")
	_started=Time.get_ticks_usec()
	_pending="%s %d>%d"%[route,previous,zone]
	_remaining=0
	note("zone.begin "+_pending)
	# 仅错开定时轮询。手动保存、挂起、退出和提交作品仍立即落盘。
	if zone not in [0,3] or not game.autosave.active:
		_checkpoint_delay=0
	elif previous!=zone and _deferred_time==0.:
		_checkpoint_delay=2

func prepared(game)->void:
	if not active or _pending=="" or _remaining>0:return
	note("zone.ready %s us=%d scale=%.2f"%[_pending,Time.get_ticks_usec()-_started,game.get_viewport().scaling_3d_scale])
	if DisplayServer.get_name()=="headless":
		_pending=""
		return
	_remaining=4
	# 读档或进入近景时同一帧可能切换多次，只观察最终真正画出来的区域。
	if not RenderingServer.frame_post_draw.is_connected(_drawn):
		RenderingServer.frame_post_draw.connect(_drawn)

func _drawn()->void:
	if not active or _remaining<=0:
		RenderingServer.frame_post_draw.disconnect(_drawn)
		return
	_remaining-=1
	if _remaining in [3,0]:
		note("zone.draw%d %s us=%d calls=%d" % [4-_remaining,_pending,Time.get_ticks_usec()-_started,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	if _remaining==0:
		_pending=""
		RenderingServer.frame_post_draw.disconnect(_drawn)

func checkpoint(game,dt:float)->void:
	_deferred_time+=dt
	if _checkpoint_delay>0:
		_checkpoint_delay-=1
		return
	game.autosave.tick(game,_deferred_time)
	_deferred_time=0.

func _save_option(game,key:String,value:int)->void:
	# 只写这次手动改的选项。自动降档后改帧率，不能把临时画质存成玩家偏好。
	var prefs:=ConfigFile.new()
	var result:=prefs.load(game.PREFS)
	if result!=OK and result!=ERR_FILE_NOT_FOUND:
		game.ui.notice("无法读取原设置，这次调整仅在本次游戏生效。")
		return
	if key=="quality":prefs.set_value("graphics","light",value==0)
	if not OS.has_feature("web"):prefs.set_value("graphics",key,value)
	if prefs.save(game.PREFS)!=OK:game.ui.notice("画面设置只在这次游戏里生效。")
	note("%s=%d"%[key,value])

func set_fps(game,limit:int)->void:
	if not active or limit not in FRAME_LIMITS or OS.has_feature("web"):return
	fps_limit=limit
	Engine.max_fps=limit
	_reset_sample()
	_save_option(game,"fps_limit",limit)

func set_quality(game,level:int)->void:
	if not active or level<0 or level>=HEIGHTS.size():return
	if quality!=level:
		quality=level
		_apply_quality(game)
	_save_option(game,"quality",level)

func toggle(game)->void:
	if not active:return
	set_quality(game,1 if light else 0)
	game.ui.rebuild()

func memory_warning(game)->void:
	if not active:return
	note("memory.warning light=%d"%int(light))
	# 只在本次运行减轻负担，不覆盖玩家的画面偏好。已经降过分辨率时不能反向调高。
	if light:return
	quality=0
	if prior.is_empty():return
	var view:Viewport=game.get_viewport()
	_apply_quality(game,view.scaling_3d_scale)
	note("memory.reduced scale=%.2f"%view.scaling_3d_scale)

func copy_trace(game)->void:
	var text:=trace_text()
	if text.is_empty() or not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		game.ui.notice("未能复制诊断记录。")
		return
	DisplayServer.clipboard_set(text)
	game.ui.notice("已复制本机诊断记录，可粘贴给开发者。")

func install(game,finish:MeshInstance3D)->void:
	if not active:return
	var view:Viewport = game.get_viewport()
	prior = {"scale":view.scaling_3d_scale,"aa":view.msaa_3d,"canvas":view.msaa_2d,"fps":Engine.max_fps,"lod":view.mesh_lod_threshold,
		"post":view.screen_space_aa,"bias":view.texture_mipmap_bias}
	view.msaa_2d = Viewport.MSAA_DISABLED
	Engine.max_fps=fps_limit
	# 避免每像素的双向深度搜索、反射追踪及全屏多级模糊，保留角色脚底阴影。
	finish.hide()
	# 街景和室内已使用烘焙光照格。天空保留原画，不再为环境反射生成大立方图。
	game.scenery.sky.radiance_size=Sky.RADIANCE_SIZE_32
	game.scenery.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
	game.scenery.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	game.scenery.glow_enabled=false
	# 表情单独画到每只的贴图。保留原 768 坐标及 UV，只减小渲染目标和采样。
	for actor in game.art.models:
		var face:SubViewport=actor.canvas
		face.size_2d_override=face.size
		face.size_2d_override_stretch=true
		face.msaa_2d=Viewport.MSAA_DISABLED if OS.has_feature("web") else Viewport.MSAA_2X
		face.size=Vector2i(512,512)
		face.render_target_update_mode=SubViewport.UPDATE_ONCE
	_apply_quality(game)

func _apply_quality(game,upper:=1.)->void:
	var view:Viewport=game.get_viewport()
	view.mesh_lod_threshold=LOD[quality]
	# 屋檐、窗格和电线主要是几何边缘。轻量档避免分配多重采样目标。
	view.msaa_3d=Viewport.MSAA_DISABLED if light or OS.has_feature("web") else Viewport.MSAA_4X
	if not OS.has_feature("web"):
		view.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA if light else Viewport.SCREEN_SPACE_AA_DISABLED
	_resize(game,upper)

func _split_rest(root:Node)->void:
	# 休息区原批次横跨约 80 米，站在家门口会把另一头的装饰也送进绘制。
	# 与街区同样按 16 米切分，只原样分组 Blender 的实例，保留网格、材质、变换和显隐。
	if not root:return
	for node in root.get_children():
		if not node is MultiMeshInstance3D or node.get_child_count()!=0:continue
		var mm:MultiMesh=node.multimesh
		if not mm or mm.instance_count<100 or mm.visible_instance_count!=-1:continue
		if not mm.use_custom_data or mm.use_colors or mm.transform_format!=MultiMesh.TRANSFORM_3D:continue
		var source:=mm.buffer
		if source.size()!=16*mm.instance_count:continue
		var cells:={}
		for i in range(0,source.size(),16):
			var cell:=Vector2i(floori(source[i+3]/16.),floori(source[i+11]/16.))
			if not cells.has(cell):cells[cell]=PackedFloat32Array()
			cells[cell].append_array(source.slice(i,i+16))
		if cells.size()<2:continue
		var first:=true
		for buffer:PackedFloat32Array in cells.values():
			var part:=MultiMesh.new()
			part.transform_format=MultiMesh.TRANSFORM_3D
			part.use_custom_data=true
			part.mesh=mm.mesh
			part.instance_count=buffer.size()>>4
			part.buffer=buffer
			var batch:MultiMeshInstance3D=node if first else node.duplicate(0)
			batch.multimesh=part
			if not first:root.add_child(batch)
			first=false

func prepare_street(game)->void:
	_split_rest(game.district.get_node_or_null("Rest"))
	# 只调整绘制距离，不改变节点显隐、寻路、交互和楼层。保留原本成对切换的树木 LOD。
	for node:MultiMeshInstance3D in game.district.find_children("*","MultiMeshInstance3D",true,false):
		if not node.multimesh or node.visibility_range_end>0. or node.visibility_range_begin>0.:continue
		var size:Vector3=(node.global_transform*node.get_aabb()).size
		var span:=maxf(size.x,size.z)
		if span>36.:continue
		# 窗框与房顶继续和房屋同时出现。只缩短重复、面数高的装饰批次的可见距离。
		var mesh:=node.multimesh.mesh
		var dense:=false
		if mesh is ArrayMesh and mesh.get_surface_count()==1 and node.multimesh.instance_count>=20:
			dense=maxi(mesh.surface_get_array_index_len(0),mesh.surface_get_array_len(0))>=900
		var reach:=18. if dense else (44. if size.y>3. else 22.)
		var limit:=reach+size.length()*.5
		node.visibility_range_end=limit
		node.visibility_range_end_margin=1.5
		# 俯瞰时建筑保持完整，微小装饰仍由距离筛选，避免一次打开全街的高面数批次。
		if dense:continue
		details.append(node)
		limits.append(limit)

func street_view(game,zone:int)->void:
	var outside:=zone in [0,3]
	var wide:bool=outside and game.camera.position.y>(18. if high_view else 20.)
	if wide!=high_view:
		high_view=wide
		for i in details.size():
			if is_instance_valid(details[i]):details[i].visibility_range_end=0. if wide else limits[i]
	var far_limit:=maxf(36. if light else 56.,game.camera.position.y+(26. if light else 38.)) if outside else 260.
	if game.camera.far!=far_limit:game.camera.far=far_limit

func _resize(game,upper:=1.)->void:
	display = game.get_window().size
	var height:float=HEIGHTS[quality]
	var area:float=PIXELS[quality]
	ceiling = clampf(minf(height/maxi(display.y,1),sqrt(area/maxf(display.x*display.y,1.))),.24,1.)
	_set_scale(game.get_viewport(),minf(upper,ceiling))
	_reset_sample()

func _set_scale(view:Viewport,scale:float)->void:
	view.scaling_3d_scale=scale
	# Godot 下采样时会给纹理叠加 log2(scale) 的负偏移。按真实像素覆盖范围选 mip，
	# 避免细木纹和招牌在远处继续读取超出当前画面分辨率的细节。
	if not OS.has_feature("web"):view.texture_mipmap_bias=-log(scale)/log(2.)

func _reset_sample()->void:
	elapsed=0.
	frames=0
	slow=0
	fast=0

func frame(game,dt:float)->void:
	if not active:return
	if display!=game.get_window().size:_resize(game)
	if dt<=0. or game.skiing.visible or game.title.active:return
	# 很慢的设备仍需触发降档，单次切后台的长帧不能独占整个采样窗口。
	elapsed+=minf(dt,.2)
	frames+=1
	if elapsed<2.:return
	var fps:=frames/elapsed
	slow=slow+1 if fps<fps_limit*(26./30.) else 0
	fast=fast+1 if fps>fps_limit*(29./30.) else 0
	var view:Viewport=game.get_viewport()
	if slow>=2:
		_set_scale(view,maxf(ceiling*.70,view.scaling_3d_scale-ceiling*.10))
		slow=0
	elif fast>=6:
		_set_scale(view,minf(ceiling,view.scaling_3d_scale+ceiling*.05))
		fast=0
	elapsed=0.
	frames=0

func restore(game)->void:
	if not active:return
	if RenderingServer.frame_post_draw.is_connected(_drawn):
		RenderingServer.frame_post_draw.disconnect(_drawn)
	note("closed")
	if _trace:
		_trace.close()
		_trace=null
	active=false
	# 首帧装配提前退出时还没有可恢复的设置。
	if prior.is_empty():return
	var view:Viewport = game.get_viewport()
	view.scaling_3d_scale=prior.scale
	view.msaa_2d=prior.canvas
	view.msaa_3d=prior.aa
	view.screen_space_aa=prior.post
	view.texture_mipmap_bias=prior.bias
	view.mesh_lod_threshold=prior.lod
	Engine.max_fps=prior.fps
	prior.clear()
