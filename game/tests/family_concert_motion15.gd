extends "res://tests/snow_concert_walk.gd"
## 正式选曲入口与实触。按谱采样前奏、第一拍与交接，保留原始视口。
var high:=-INF
var low:=INF
var first:=0.
# 勺背网格相对盖面三角形的最小垂直间距，负值表示穿插。
func _clearance(band)->float:
	var bowl:MeshInstance3D=band.spoon.find_child("Part04",true,false)
	var clearance:=INF
	for mesh:MeshInstance3D in band.lid.find_children("*","MeshInstance3D",true,false):
		var faces:=mesh.mesh.get_faces()
		for v in bowl.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var origin:=mesh.to_local(bowl.to_global(v))+Vector3.UP
			for i in range(0,faces.size(),3):
				var hit=Geometry3D.ray_intersects_triangle(origin,Vector3.DOWN,faces[i],faces[i+1],faces[i+2])
				if hit!=null:clearance=minf(clearance,bowl.to_global(v).y-mesh.to_global(hit).y)
	return clearance

func _paw_edge(node:Node3D,axis:Vector3)->float:
	var reach:=-INF
	for mesh:MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		for v in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			reach=maxf(reach,axis.dot(mesh.to_global(v)-node.global_position))
	return reach

func inspect(frame:int)->void:
	var band=menu.performance
	if not check(is_instance_valid(band.spoon) and band.spoon.is_visible_in_tree() and band._camera.current,"主动开演独占"):return
	check(not ui.games_menu.shortcut.visible and not ui.prompt.visible and not game.art.idle_caption.visible,"演奏暂隐热点")
	var tip:Vector3=band.spoon.to_global(Vector3(0,0,.54))
	var lead:=0 if frame<142 else 1
	var grip:Node3D=band._cast[lead].parts.right_hand if lead==0 else band._cast[lead].parts.left_hand
	var local:Vector3=band.spoon.to_local(grip.global_position)
	check(absf(local.x)<.002 and absf(local.y)<.002 and local.z>=-.04 and local.z<=.17,"领奏爪持柄",[frame,local])
	var height:float=tip.y-band.lid.global_position.y
	if frame<=30:
		high=maxf(height,high)
		low=minf(height,low)
	if frame in [48,144]:
		var clearance:=_clearance(band)
		print("SPOON_SURFACE ",frame," ",clearance)
		check(absf(clearance)<.001 and absf(height-.1191)<.002 and absf(tip.x-band.lid.global_position.x)<.16,"勺背击中真实盖面",[height,clearance])
		print("BEAT ",frame," height=",height," grip=",local," front=",band._camera.current)
	if frame in [47,49,53,143,145,149]:
		var contact:=frame in [49,145]
		for i in [2,3]:
			var m=band._cast[i]
			var a:Vector3=m.parts.left_hand.global_position
			var b:Vector3=m.parts.right_hand.global_position
			var span:float=a.distance_to(b)/band._radii[i]
			var reach:float=(a.lerp(b,.5)-m.global_position).length()/band._radii[i]
			print("PAWS ",frame," ",m.hero," gap=",span," reach=",reach)
			check(span<=.13 and span>=.09 if contact else span>.256,"命中拍合，随后分开",span)
			check(reach<=.45,"手臂不悬远",reach)
			if contact:
				var gap:=a.distance_to(b)-_paw_edge(m.parts.left_hand,a.direction_to(b))-_paw_edge(m.parts.right_hand,b.direction_to(a))
				print("PAW_SURFACE ",m.hero," ",gap)
				check(gap<=.001 and gap>=-.009,"双爪表面接触",gap)

func run()->void:
	AudioServer.set_bus_mute(0,true)
	if await _home() and await _open():
		ui.motion_off="--low" in OS.get_cmdline_user_args()
		var old:Transform3D=game.camera.transform
		var stamp:float=sim.minutes
		var positions:=locations_snapshot()
		var visible:bool=ui.games_menu.shortcut.visible
		var previous:Camera3D=game.get_viewport().get_camera_3d()
		var before:Array=game.art.models.map(func(m):return [m.transform,m.visible,m.parts.left_hand.transform,m.parts.right_hand.transform])
		if await _start(false):
			print("STAGE viewport=",root.get_visible_rect()," edge=",ui.panel.get_global_transform_with_canvas().origin.x," clock=",concert.clock," low=",ui.motion_off)
			for frame in range(ceili(concert.clock*10.),154):
				if frame>55 and frame<132:continue
				if frame in [48,144]:
					if not await _hit(0 if frame==48 else 8):break
				elif not _until(frame/10.):break
				inspect(frame)
				check(concert.cursor==0 if frame<48 else concert.cursor>0,"首拍不提前")
				check(stamp==sim.minutes and positions==locations_snapshot(),"生活时钟与站位不变")
				if rendered:
					if frame in [10,48,49,141,144,145]:await shot("layout" if frame==10 else "layout-%03d"%frame)
					for n in ui.get_children():
						if n is CanvasItem:n.modulate.a=0.
					await RenderingServer.frame_post_draw
					var img:=root.get_texture().get_image()
					var edge:float=ui.panel.get_global_transform_with_canvas().origin.x
					var crop:=img.get_region(Rect2i(0,0,roundi(edge*img.get_width()/root.get_visible_rect().size.x),img.get_height()))
					check(crop.save_png(output.path_join("c%03d.png"%frame))==OK,"关字原画")
					for n in ui.get_children():
						if n is CanvasItem:n.modulate.a=1.
			check(high-low>(.075 if ui.motion_off else .17),"前三秒有抬落且未计拍",[low,high])
			menu.pause()
			var clock:float=concert.clock
			menu._frame(.8)
			check(concert.paused and concert.clock==clock,"暂停保留拍点")
			await tap_exact("离开")
			check(previous==game.get_viewport().get_camera_3d() and ui.games_menu.shortcut.visible==visible,"镜头与原热点恢复")
			check(before==game.art.models.map(func(m):return [m.transform,m.visible,m.parts.left_hand.transform,m.parts.right_hand.transform]),"早退归还位置、手势与显隐")
			check(not menu.active() and not concert.running and concert.program.is_empty() and game.camera.transform.is_equal_approx(old),"早退不记账、镜头归还")
	await end_home()
	print("CONCERT_MOTION ",checks," failures=",failed)
	quit(int(failed>0))
