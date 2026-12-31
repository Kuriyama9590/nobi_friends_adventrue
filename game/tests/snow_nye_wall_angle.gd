extends "res://tests/snow_nye_wall_views.gd"
## 仅隔离渲染。由同一队实际走到沙发，四格均用快门原片；记录纸面与视口交集，不驱动同看。
func project(tag:String) -> void:
	var viewport := root.get_visible_rect()
	var eye: Vector3 = game.camera.get_camera_transform().origin
	print("CAM ",tag," ",eye," size=",viewport.size," p=",sim.people.map(func(a):return a.p))
	print("OBS ",game.photo_wall.observe(game))
	for i in 4:
		var paper: Sprite3D = game.photo_wall.paper[i]
		if not paper.texture:
			check(sim.days.wall.frames[i].is_empty(),"仅空位无图")
			continue
		var bounds: AABB = paper.get_aabb()
		var center: Vector2 = game.camera.unproject_position(paper.global_position)
		var rect := Rect2(center,Vector2.ZERO)
		var outline := PackedVector2Array()
		for j in [0,2,6,4]:
			var pixel: Vector2 = game.camera.unproject_position(paper.to_global(bounds.get_endpoint(j)))
			outline.append(pixel)
			rect = rect.expand(pixel)
		var front: float = paper.global_basis.z.normalized().dot(eye-paper.global_position)
		var area: float = rect.intersection(viewport).get_area()/maxf(1.,rect.get_area())
		print("PROJ ", i," center=",center," in=",viewport.has_point(center)," box=",rect," clip=",snappedf(area,.001)," front=",front," x=",paper.global_position.x," corners=",outline)
		check(front>0. and paper.is_visible_in_tree() and paper.texture!=null,"正面且原图在树 "+str(i))

func compare_prints(tag:String) -> void:
	# 同一相机、同一帧姿态，只隐去相纸作对照；投影在屏幕里不代表真的绘制出来。
	await RenderingServer.frame_post_draw
	var shown := root.get_texture().get_image()
	var prints: Array = game.photo_wall.paper.filter(func(p): return p.visible and p.texture != null)
	for p in prints: p.hide()
	await RenderingServer.frame_post_draw
	var blank := root.get_texture().get_image()
	for p in prints:
		p.show()
		var c: Vector2 = game.camera.unproject_position(p.global_position)
		var point := Vector2i(c * Vector2(root.size) / root.get_visible_rect().size)
		var area := Rect2i(point-Vector2i(10,10),Vector2i(20,20)).intersection(Rect2i(Vector2i.ZERO,root.size))
		var changed := 0
		for x in range(area.position.x,area.end.x):
			for y in range(area.position.y,area.end.y):
				var delta := shown.get_pixel(x,y)-blank.get_pixel(x,y)
				if absf(delta.r)+absf(delta.g)+absf(delta.b)>.10: changed+=1
		print("PIXEL ",tag," slot=",game.photo_wall.paper.find(p)," changed=",changed)
		check(changed>80,tag+" 相纸实际像素覆盖")
	await RenderingServer.frame_post_draw

func route() -> bool:
	game = Life.instantiate()
	if change_scene_to_node(game)!=OK: return false
	await settle(4)
	game.set_process(false)
	game.tick(0.)
	game.eve.audio=false
	game.music.enabled=false
	game.chatter.enabled=false
	sim=game.sim
	ui=game.ui
	ui.motion_off=true
	sim.days.tale.key="daily"
	sim.days.purse.unlock()
	sim.minutes=751.
	await _arrange()
	var prints := []
	for slot in 4:
		var id := await expose()
		if id=="":return false
		prints.append(id)
	ui.show_page("小家的日常")
	await stage_view()
	if not await tap_exact("客厅照片墙") or not await tap_exact("贴最近一张"):return false
	check(sim.days.wall.frames[3].get("id") == prints[3] and sim.days.wall.frames.count({})==3,"默认右下只贴最后一张")
	ui.show_page("")
	sim.teams=[[4,0,2],[1],[3]]
	game.set_hero(4)
	game.reset_camera()
	if not check(sim.visit("沙发"),"三人同行到沙发"): return false
	for i in 1400:
		game.tick(.06)
		sim.update(.06,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	if not check(sim.actor().zone == 1 and sim.actor().p.distance_to(Vector2(2.84,4.6))<.18,"实走抵达沙发"):return false
	sim.flash_until=0.
	await stage_view()
	project("default")
	await shot("default")
	if not touch:
		# 桌面邀约卡可能遮住相片中心，保留带界面的原帧，再取同机位无遮挡对照。
		ui.hide()
		await shot("default-clear")
	await compare_prints("default")
	if not touch: ui.show()
	sim.teams=[[0],[1],[2],[3],[4]]
	await stage_view()
	game.yaw=deg_to_rad(59.)
	await stage_view()
	project("turn")
	await shot("turn")
	await compare_prints("turn")
	for slot in 3:
		if not sim.days.wall.set_frame(sim,slot,View.source(game,prints[slot]).ref): return false
	await stage_view()
	project("all")
	await shot("all")
	await compare_prints("all")
	var frame = game.photo_wall.root.get_child(0)
	for node in frame.find_children("*","MultiMeshInstance3D",true,false):
		var mesh:MultiMesh = node.multimesh
		for i in mesh.instance_count:
			var matrix:Transform3D = node.global_transform * mesh.get_instance_transform(i)
			print("MODEL ",node.name," ",i," x=",matrix.origin.x," front=",matrix.origin.x+matrix.basis.z.length()*.5)
	return true

func run() -> void:
	if not rendered or not output.replace("\\", "/").get_base_dir().get_file().begins_with("lounge-wall-"):
		quit(2)
		return
	var ok:=await route()
	await end_home()
	print("SNOW_NYE_WALL_ANGLE checks=", checks, " failures=",failed," complete=", ok)
	quit(int(not ok or failed>0))
