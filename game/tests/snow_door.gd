extends SceneTree
## 在隔离的生活场景内走两次家门。--repeat 连走 30 轮。只在真正渲染时读 GPU 计数。
var g
var failed:=0
func _initialize()->void:
	if AudioServer.get_driver_name()!="Dummy" or "builds/verify/" not in OS.get_user_data_dir().replace("\\","/") or (DisplayServer.get_name()!="headless" and "--isolated" not in OS.get_cmdline_user_args()):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1

func sample(label:String)->void:
	if DisplayServer.get_name()=="headless":return
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var times:Array[float]=[]
	for i in 24:
		await RenderingServer.frame_post_draw
		var t:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if i>=8 and t>0.:times.append(t)
	times.sort()
	# 加载当帧驱动的计数可能还没有更新。按同一视角稳定后的数值比对。
	print("MEM ",label," tex_MB=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1048576.," buffers_MB=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)/1048576.)
	print("DRAW ",label," far=",g.camera.far," pos=",g.camera.position," scale=",root.scaling_3d_scale," gpu_ms=",times[times.size()/2] if times.size() else -1.," calls=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)," shadow=",root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)," vram_MB=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.)
	check(root.get_texture().get_image().save_png(OS.get_environment("APPDATA").path_join(label+".png"))==OK,label)
	RenderingServer.viewport_set_measure_render_time(rid,false)

func walk(zone:int)->void:
	for i in 1080:
		g._process(1./30.)
		if g.sim.actor().zone==zone:break
		if i%20==0:await process_frame
	check(g.sim.actor().zone==zone,"抵达分区 "+str(zone))

func rest()->void:
	for i in 1080:
		if not g.tale.busy():break
		g._process(1./30.)
	check(not g.tale.busy(),"队伍到齐")

func settle()->void:
	# 让过门的四帧、延后的存盘和失效节点释放全部完成，再比较同一机位。
	for i in 8:
		g._process(1./30.)
		if DisplayServer.get_name()=="headless":await process_frame
		else:await RenderingServer.frame_post_draw

func counters()->Dictionary:
	return {
		"nodes":get_node_count(),
		"orphans":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"heap":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.,
		"gfx":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.
	}

func repeat_doors()->void:
	g.user_save="user://door-cycles.cfg"
	g.autosave.bind(g.user_save,true)
	g.autosave.begin(g,true)
	var reference:={}
	var finished:=0
	for i in 30:
		var yard:=i%2==0
		var shop:=i%6==1
		# 每六轮再走一遍同样的昼夜、普通出门、进店和前院组合。只调整时段，不移动角色。
		g.sim.minutes=540. if i%6<=2 else 1190.
		g._process(1./30.)
		if yard:g.yard.visit()
		else:g.sim.visit("家门口")
		await walk(0)
		await settle()
		check(g.camera.far<100. and g.sim.actor().zone==0,"街景已切换")
		if yard:
			for j in 1080:
				if g.yard.active:break
				g._process(1./30.)
				if j%20==0:await process_frame
			check(g.yard.active,"全队走入前院")
			if not g.yard.active:break
			g.yard.advance()
			g.yard.advance()
			await settle()
			check(g.yard.meter>0.,"第一颗雪球已经滚动")
			g.yard.close()
		else:
			rest()
			if shop:
				var shop_id:int=g.Shops.FIRST
				g.sim.order(shop_id,g.Shops.landing(shop_id),"进小椿花舍")
				await walk(shop_id)
				rest()
				await settle()
				check(g.winter_sun.decorated.has(shop_id),"店内模型可用")
				g.shop_door()
				await walk(0)
				rest()
				await settle()
		var outdoors:=counters()
		g.sim.visit("厨房")
		await walk(1)
		rest()
		await settle()
		var back:=counters()
		print("CYCLE ",i+1," yard=",int(yard)," shop=",int(shop)," street=",outdoors," home=",back)
		check(g.autosave.error.is_empty() and g.autosave.has_auto(),"自动保存正常")
		check(not g.yard.active and not g.yard.walking and g.ui.visible and g.camera.far>=100.,"回家后还原画面")
		if i==5:reference=back
		elif i%6==5:
			check(back.nodes<=reference.nodes+8 and back.orphans<=reference.orphans,"未堆积节点")
			check(back.resources<=reference.resources+12,"未堆积场景资源")
			check(back.heap<=reference.heap+16. and back.gfx<=reference.gfx+16.,"回屋内存及图形分配与热身后相差不超过 16 MiB")
		if failed:break
		finished+=1
	check(finished==30 and g.autosave.flush(g),"完整往返并保存")
	print("DOOR_REPEAT ",finished," rounds ",failed," failures")

func run()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	var sky:Texture2D=g.sky_shader.get_shader_parameter("panorama")
	var light:Texture3D=g.surface.get_shader_parameter("radiance_grid")
	print("RESOURCE sky=",sky.get_size()," grid=",Vector3i(light.get_width(),light.get_height(),light.get_depth())," tex_MB=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)/1048576.," buffers_MB=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)/1048576.)
	g.tale.begin_daily()
	g._process(.05)
	check(g.sim.actor().zone==1,"日常厨房开场")
	if "--repeat" in OS.get_cmdline_user_args():
		await repeat_doors()
		print("DOOR ",failed," failures")
		quit(int(failed!=0))
		return
	await sample("kitchen")
	g.sim.visit("家门口")
	await walk(0)
	await sample("door")
	rest()
	g.yaw=PI*.5
	g._update_view()
	await sample("street")
	g.yaw=PI
	g._update_view()
	await sample("lane")
	g.reset_camera()
	g.bird=true
	for zoom in [6.,24.]:
		g.bird_distance=zoom
		g._update_view()
		check(g.camera.far>g.camera.position.y,"俯视可见地面")
		await sample("bird%d"%int(zoom))
	g.bird=false
	g.reset_camera()
	g.oblique=true
	g._update_view()
	await sample("oblique")
	g.reset_camera()
	g._update_view()
	g.sim.visit("厨房")
	await walk(1)
	rest()
	g.yard.visit()
	check(g.yard.walking,"前院邀约")
	await walk(0)
	await sample("outside")
	for i in 1080:
		g._process(1./30.)
		if g.yard.active:break
	check(g.yard.active,"五人到齐进入前院堆雪人")
	for i in 18:g._process(.05)
	await sample("yard")
	if g.yard.active:
		g.yard.advance()
		g.yard.advance()
		check(g.yard.meter>0.,"滚动第一颗雪球")
		g.yard.close()
		g.sim.visit("厨房")
		await walk(1)
		rest()
		await sample("back")
	print("DOOR ",failed," failures")
	quit(int(failed!=0))
