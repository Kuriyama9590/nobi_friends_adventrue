extends SceneTree
const Studio=preload("res://nobi_study/studio.gd")
const OUT="res://builds/verify/nobi/"
var studio
var failed:=false

func _initialize() -> void: run.call_deferred()

func save(label:String,frames:=4) -> void:
	for i in frames:await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OUT+label+".png")!=OK:
		push_error("保存失败 "+label)
		failed=true

func angles(hero:String,angles_list:Array,label:String,walk_time:=-1.,elevation:=.035) -> void:
	var actors:=[]
	var num:=angles_list.size()
	for i in num:
		var model:Node3D
		if hero=="Yesbi":
			model=load("res://nobi_study/yesbi.gd").new()
		else:
			model=Studio.Rabbit.new()
			model.hero=hero
		studio.add_child(model)
		actors.append(model)
		model.scale=Vector3.ONE*Studio.SCALE
		model.position.x=(i-(num-1)*.5)*.85
		model.rotation.y=deg_to_rad(angles_list[i])
		model.animate({},"smile",maxf(0.,walk_time),walk_time>=0.)
		var shade:=studio.shadows[0].duplicate() as Node3D
		studio.add_child(shade)
		shade.visible=elevation<.7
		shade.position=model.position
		actors.append(shade)
	studio.camera.size=.555*num
	studio.camera.rotation.x=-elevation
	studio.camera.position=Vector3.UP*.38+studio.camera.basis.z*4.
	await save(label,6)
	for actor in actors:actor.queue_free()
	await process_frame

# 两只眼睛的粉色眼底必须在正面露出。检查实际画面，排除更靠外的腮红。
func check_ear() -> void:
	studio.select_hero(2)
	studio.hud.hide()
	studio.yaw=0.
	studio.elevation=.025
	var actor=studio.models[2]
	var counts:=[0,0,0]
	var least:=INF
	var highest:=-INF
	var lowest:=INF
	var hinge:=Studio.Rabbit.Shapes.EAR_HINGE
	# 耳梢底部两成在走路时也应悬空。只测裸网格，头部与耳瓣同在头部局部坐标系。
	var head_mesh:MeshInstance3D=actor.parts.head.get_child(0)
	var face:=head_mesh.mesh.generate_triangle_mesh()
	var ear:=preload("res://tests/bibi_skin.gd").ear_vertices(actor,false)
	var bounds:=AABB(ear[0],Vector3.ZERO)
	for v in ear:bounds=bounds.expand(v)
	var lower:=PackedVector3Array()
	var tip_rest:=ear[0]
	for v in ear:
		if v.y<=bounds.position.y+.20*bounds.size.y:lower.append(v)
		if v.y<tip_rest.y:tip_rest=v
	var min_gap:=INF
	for i in 24:
		studio.yaw=0.
		studio.motion="walk"
		studio.clock=.8*i/24.
		studio.present()
		var transform:Transform3D=actor.ear_motion
		if (transform*hinge).distance_to(hinge)>.01:failed=true
		var tip:Vector3=transform*tip_rest
		highest=maxf(highest,tip.y)
		lowest=minf(lowest,tip.y)
		if tip.x<55. or tip.z<45.:failed=true
		for vertex in lower:
			var p:=transform*vertex
			var dir:=Vector3(p.x,0,p.z).normalized()
			# 从头部内部朝外投射，第一层表面为脸，避免误击同一网格的垂耳。
			var hit:=face.intersect_ray(Vector3.UP*p.y,dir)
			if hit.is_empty():
				failed=true
				continue
			var radial:Vector3=(p-hit.position)*actor.parts.head.scale
			min_gap=minf(min_gap,radial.dot(dir))
		# 正面双眼和斜侧近眼。手绘五官在侧转时沿头部曲面挪动。
		for view in 2:
			studio.yaw=0. if view==0 else deg_to_rad(-52.)
			studio.present()
			for j in 3:await RenderingServer.frame_post_draw
			var img:=root.get_texture().get_image()
			var pixels:=Vector2(img.get_size())/root.get_visible_rect().size
			for eye in ([0,1] if view==0 else [2]):
				var at:Vector3=actor.parts.head.to_global([Vector3(-41,-17,67),Vector3(41,-17,67),Vector3(59,-17,56)][eye])
				var center:=Vector2i(studio.camera.unproject_position(at)*pixels)
				var radius:=int(img.get_height()*.031)
				var visible:=0
				for y in range(center.y-radius,center.y+radius):
					for x in range(center.x-radius,center.x+radius):
						var c:=img.get_pixel(x,y)
						if c.r8>155 and c.r8-c.g8>43 and c.b8>105 and abs(c.b8-c.g8)<34:visible+=1
				counts[eye]+=visible
				least=minf(least,visible)
	print("Bibi tip y ",lowest,"..",highest,", visible pink ",counts,", min ",least)
	print("Bibi lower ear min radial projection ",min_gap)
	if not is_finite(min_gap) or min_gap<=0.:failed=true
	if least<15 or highest-lowest<3. or lowest< -18.:failed=true
	if failed:push_error("垂耳固定点、摆幅、耳梢间隙或眼底可见度检查失败")
	studio.yaw=0.
	studio.motion="idle"
	studio.clock=0.
	studio.elevation=.038
	studio.select_hero(-1)
	studio.hud.show()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var soft:="--soft" in OS.get_cmdline_user_args()
	if soft or "--bibi18" in OS.get_cmdline_user_args():
		await bibi_round(soft)
		quit(1 if failed else 0)
		return
	if "--banban" in OS.get_cmdline_user_args():
		await banban_turntable()
		quit(1 if failed else 0)
		return
	if "--pairs" in OS.get_cmdline_user_args():
		await pairs()
		quit(1 if failed else 0)
		return
	var movie:="--movie" in OS.get_cmdline_user_args()
	if not movie:
		root.size=Vector2i(1920,1200)
		studio=Studio.new()
		root.add_child(studio)
		studio.set_process(false)
		studio.set_piece.hide()
		studio.hud.hide()
		studio.pad.hide()
		studio.rabbit.hide()
		await angles("Bibi",[0,-40,-90],"bibi")
		await angles("Bibi",[0,-22],"bibi_detail")
		await angles("Bibi",[-35,-86],"bibi_above",-1.,.62)
		await angles("Bibi",[0,-90],"bibi_plan",-1.,PI/2.)
		await angles("Bibi",[-52,-90],"bibi_turn")
		await angles("Bibi",[90,-139,180],"fold")
		await angles("Bibi",[-117,-137,-156],"rear_ear")
		# 走路时从侧面到后脑核对同一条折线，覆盖关节摆动的两端。
		await angles("Bibi",[-95,-125,-154],"root_walk_a",.14)
		await angles("Bibi",[-95,-125,-154],"root_walk_b",.34)
		await angles("Bibi",[105,135,165],"root_reverse")
		await angles("Bibi",[58,28,-18],"fold_turn")
		await angles("Bibi",[-57,-76,-104],"fold_turn2")
		await angles("Banban",[65,90,-95],"band")
		await angles("Bobo",[55,90,-75],"dots")
		await angles("Bobo",[0,-55,152],"bobo")
		await angles("Banban",[0,-48,147],"banban")
		if not FileAccess.file_exists("res://nobi_study/yesbi.gd"):
			push_error("缺少 Yesbi")
			quit(1)
			return
		await angles("Yesbi",[0,55,144],"yesbi")
		studio.queue_free()
		await process_frame
	studio=load("res://nobi_study/friends.gd").new()
	root.add_child(studio)
	studio.set_process(false)
	if movie:
		await reel()
	else:
		await check_ear()
		await save("all_ui")
		studio.hud.hide()
		await save("group")
		for i in 5:
			studio.select_hero(i)
			studio.yaw=-.35
			studio.present()
			await save("model%d"%i)
		studio.select_hero(2)
		studio.hud.show()
		studio._act(5)
		await save("drawn")
		studio._act(5)
		studio._act(8)
		await save("left_ui")
		studio._act(6)
		await save("indoor")
	print("Friends review complete")
	quit(1 if failed else 0)

func bibi_round(soft:bool) -> void:
	root.size=Vector2i(1280,800)
	studio=load("res://nobi_study/friends.tscn").instantiate()
	root.add_child(studio)
	studio.set_process(false)
	studio.dress(0,0)
	studio.select_hero(2)
	studio.clock=0.
	studio.elevation=.015
	studio.hud.hide()
	studio.set_piece.hide()
	var folder:="bibi_soft/" if soft else "bibi18/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT+folder))
	if soft:
		studio.select_hero(0)
		studio.zoom=.9
		studio.present()
		studio.set_piece.hide()
		await save(folder+"nobi",5)
		studio.select_hero(2)
	for version in ([18,20] if soft else [18,17]):
		if version==17:pair_key(KEY_V)
		if version==20:pair_key(KEY_G)
		if studio.bibi_new!=(version!=17) or studio.bibi_soft!=(version==20):
			failed=true
			push_error("未能切换到 %d 版"%version)
			return
		if version==18:
			studio.hud.show()
			await save(folder+"ui")
			studio.hud.hide()
		studio.zoom=.9
		# 背面略转看耳根与后脑，斜前方看垂耳顶端到外沿的过渡。
		var extra_angles:=[23.,-23.,155.,165.,170.,175.,190.,-32.5,-40.]
		for i in (8+extra_angles.size() if soft else 8):
			studio.yaw=-TAU*i/8. if i<8 else deg_to_rad(extra_angles[i-8])
			studio.present()
			studio.set_piece.hide()
			await save(folder+"v%d_%d"%[version,i],5 if i==0 else 2)
		if soft and OS.get_environment("NOBI_BIBI_CLIP")=="1":
			for i in 144:
				studio.yaw=TAU*i/144.
				studio.clock=i/24.
				studio.present()
				studio.set_piece.hide()
				await save(folder+"turn%d_%03d"%[version,i],3 if i==0 else 2)
		studio.clock=0.
		studio.yaw=0.
		studio.zoom=1.
	if soft:
		studio.soft_button.pressed.emit()
		if studio.bibi_soft or not studio.bibi_new:failed=true
		return
	pair_key(KEY_V)
	if not studio.bibi_new:
		failed=true
		return
	for side in 2:
		studio.pair_a=2 if side==0 else 1
		studio.pair_b=1 if side==0 else 2
		studio.select_hero(-1)
		studio.pair_action(1)
		for tick in [20,24,28,60,98]:
			studio.clock=tick/24.
			studio.yaw=.10*sin(TAU*tick/120.)
			studio.present()
			await save(folder+"hug_%d_%02d"%[side,tick],3)
		studio.leave_pair()
	studio.select_hero(2)
	if OS.get_environment("NOBI_BIBI_CLIP")!="1":return
	for i in 144:
		studio.yaw=-TAU*i/144.
		studio.zoom=.9
		studio.clock=i/24.
		studio.present()
		studio.set_piece.hide()
		await save(folder+"spin_%03d"%i,4 if i==0 else 2)
	studio.select_hero(-1)
	for action in 4:
		for side in 2:
			studio.pair_a=2 if side==0 else action%2
			studio.pair_b=action%2 if side==0 else 2
			studio.pair_action(action)
			studio.hud.hide()
			for i in 120:
				studio.clock=i/24.
				studio.yaw=(studio.LIFT_VIEW if action==2 else 0.)+.10*sin(TAU*i/120.)
				studio.present()
				await save(folder+"pair_%04d"%((action*2+side)*120+i),4 if i==0 else 2)
			studio.leave_pair()
	print("Bibi 18 · 144 个转台帧，960 个互动帧")

func banban_turntable() -> void:
	root.size=Vector2i(1280,800)
	studio=load("res://nobi_study/friends.gd").new()
	root.add_child(studio)
	studio.set_process(false)
	studio.select_hero(3)
	studio.hud.hide()
	studio.set_piece.hide()
	studio.zoom=.905
	studio.elevation=.03
	studio.clock=0.
	var folder:="banban_turn/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT+folder))
	for i in 144:
		studio.yaw=TAU*i/144.
		studio.present()
		await save(folder+"%03d"%i,6 if i==0 else 2)
	print("Banban 360° · 144 views")

func pair_key(key:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	root.push_input(event)
	event.pressed=false
	root.push_input(event)

func pairs() -> void:
	root.size=Vector2i(1280,800)
	studio=load("res://nobi_study/friends.tscn").instantiate()
	root.add_child(studio)
	studio.set_process(false)
	await save("pair_closet")
	studio.pair_entry.pressed.emit()
	studio.timeline.value=2.5
	pair_key(KEY_COMMA)
	if not studio.paused or not is_equal_approx(studio.clock,2.5-1./24.):
		failed=true
		push_error("拖动进度条或后退一帧失败")
	pair_key(KEY_PERIOD)
	pair_key(KEY_SPACE)
	if studio.paused or not is_equal_approx(studio.clock,2.5):
		failed=true
		push_error("前进一帧或继续播放失败")
	pair_key(KEY_ESCAPE)
	if studio.pair_index!=-1:
		failed=true
		push_error("Esc 未返回")
	for action in 4:
		studio.pair_action(action)
		for step in [0,8,12,14,18,23,28,34,40,43]:
			studio.clock=step*.1
			studio.present()
			await save("pair_%d_%02d"%[action,step],3)
		studio.clock=2.5
		for angle in [45,90,180]:
			studio.yaw=deg_to_rad(angle)
			studio.present()
			await save("pair_%d_view%d"%[action,angle],3)
		studio.yaw=studio.LIFT_VIEW if action==2 else 0.
		for order in range(1,6):
			studio.cycle_pair()
			await save("pair_%d_order%d"%[action,order],3)
			if action==2 and order==1:
				studio.clock=2.75
				studio.yaw=.33
				studio.present()
				await save("pair_wink",4)
				studio.clock=2.5
				studio.yaw=studio.LIFT_VIEW
		studio.leave_pair()
		studio.pair_a=0
		studio.pair_b=1
	await save("pair_return")
	if OS.get_environment("NOBI_PAIRS_CLIP")=="1":
		var path:="pairs/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT+path))
		studio.hud.hide()
		for action in 4:
			studio.pair_action(action)
			if action>=2:studio.cycle_pair()
			for i in 120:
				studio.clock=i/24.
				var arc:=.14*sin(TAU*i/120.)
				match action:
					1:studio.yaw=-.19*sin(PI*i/120.)
					2:studio.yaw=studio.LIFT_VIEW+arc*.60
					_:studio.yaw=arc
				studio.present()
				await save(path+"%04d"%(120*action+i),4 if i==0 else 2)
			studio.leave_pair()
	print("Rabbit pair review complete")

func reel() -> void:
	studio.hud.hide()
	var path:="friends/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT+path))
	var frame:=0
	for shot in [[-1,72],[2,216],[1,120],[3,120],[4,120],[0,120],[-1,84]]:
		studio.select_hero(shot[0])
		var count:int=shot[1]
		for i in count:
			var t:=float(i)/(count-1)
			studio.clock=i/24.
			studio.motion="idle"
			if shot[0]==-1:
				studio.motion="wave" if frame>700 else "walk"
				studio.yaw=0. if frame>700 else -.38*sin(PI*t)
			elif shot[0]==2:
				studio.yaw=-PI*.5*(smoothstep(.05,.29,t)+2.*smoothstep(.38,.73,t)+smoothstep(.77,.97,t))
				studio.motion="walk" if t>.32 and t<.81 else "idle"
			else:
				studio.yaw=-TAU*smoothstep(.025,.975,t)
			studio.present()
			await save(path+"%04d"%frame,5 if i==0 else 2)
			frame+=1
	print("FRIENDS frames ",frame)
