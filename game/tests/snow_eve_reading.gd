extends SceneTree
## 无头自检，另在隔离桌面加 -- --preview 输出正面与侧面图。
const Reading=preload("res://snow_street/eve_reading.gd")
const Cast=preload("res://nobi_study/friend_models.gd")
const DIR:="res://builds/verify/eve-reading/"
var failed:=0
var models:=[null,null,Cast.make(2),null,Cast.make(4)]
var reading:=Reading.new()
var camera:=Camera3D.new()

func _initialize():
	call_deferred("check")

func expect(condition:bool,label:String):
	if not condition:
		failed+=1
		printerr("FAIL ",label)

func check_transition(first:String,second:String):
	var end:=Reading.sample(first,1.)
	var start:=Reading.sample(second,0.)
	for i in 2:
		var label:=first+" → "+second
		expect(end[i].pos.is_equal_approx(start[i].pos) and is_equal_approx(end[i].yaw,start[i].yaw),label)
		expect(end[i].cel==start[i].cel,label+" 表情")
		for key in end[i].pose:
			expect(end[i].pose[key].is_equal_approx(start[i].pose[key]),label+" "+key)
	expect(end[0].ear_motion.is_equal_approx(start[0].ear_motion) and end[0].book.is_equal_approx(start[0].book),"耳根与书脊连续")
	expect(absf(end[1].sway-start[1].sway)<.0001 and absf(end[1].bend-start[1].bend)<.0001,"叶片连续")

func check():
	for pair in [["read","lift"],["lift","hold"],["hold","cover"],["cover","turn"],["cover","peek"],["turn","settle"],["peek","settle"]]:
		check_transition(pair[0],pair[1])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var preview:="--preview" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	var b=models[2]
	var y=models[4]
	root.add_child(b)
	root.add_child(y)
	b.scale=Vector3.ONE*Reading.S
	y.scale=Vector3.ONE*Reading.Y
	root.add_child(reading)
	root.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=1.29
	var old:Transform3D=b.ear_motion
	var a=Cast.Rabbit.BibiHead.surface_get_arrays(0)
	var sheet:=Image.create(1440,1200,false,Image.FORMAT_RGB8) if preview else null
	var k:=0
	for phase in ["read","lift","hold","cover","turn","peek","settle"]:
		for u in [0.,.5,1.]:
			reading.paint(models,Vector3.ZERO,phase,u,1.6+u)
			expect(b.ear_motion.basis.is_conformal() and is_equal_approx(b.ear_motion.basis.determinant(),1.),"耳尖比例")
			expect(b.ear_motion*Reading.HINGE==Reading.HINGE or (b.ear_motion*Reading.HINGE).distance_to(Reading.HINGE)<.001,"耳根")
			var p=reading.anchors()
			print(phase," ",u," ear ",p.ear," leaf ",p.leaf," book ",reading.book.global_position)
			for side in ["left_hand","right_hand"]:
				var palm:Vector3=reading.book.to_local(b.parts[side].global_position)
				var grip:=Vector3(clampf(palm.x,-.21,.21),absf(palm.x)*.11-.011,clampf(palm.z,-.122,.122))
				expect(palm.distance_to(grip)<.08,"Bibi 捧书 "+phase+" "+side)
			if phase=="cover" and u==1.:
				var gap:=INF
				for i in a[0].size():
					if a[Mesh.ARRAY_TEX_UV][i].y<.99:continue
					var local:Vector3=y.root_joint.to_local(b.parts.head.to_global(b.ear_motion*a[0][i]))
					gap=minf(gap,((local/Vector3(63,55,54)).length()-1.)*54*Reading.Y)
				print("耳尖至额头椭球 ",gap*1000.," mm，叶尖高于耳尖 ",(p.leaf.y-p.ear.y)*1000.," mm")
				expect(absf(gap)<.01 and p.leaf.y>p.ear.y+.08,"耳下露叶")
			if phase=="turn" and u==.5:expect(reading.page.visible,"翻页")
			if phase=="hold":
				for side in ["left_hand","right_hand"]:
					var d:=INF
					for i in a[0].size():
						if a[Mesh.ARRAY_TEX_UV][i].y<.99:continue
						var v:Vector3=y.parts[side].to_local(b.parts.head.to_global(b.ear_motion*a[0][i]))
						d=minf(d,((v/Vector3(11,8.4,8.4)).length()-1.)*Reading.Y*8.4)
					print("掌心椭球与耳缘间隙 ",side," ",d*1000.," mm")
					expect(absf(d)<.006,side)
			if preview and ((phase=="read" and u!=.5) or (phase in ["lift","hold","turn","peek"] and u==.5) or (phase=="cover" and u==1.) or (phase=="settle" and u==1.)):
				for view in 2:
					var focus:=Vector3(0,.51,.17)
					camera.position=focus+(Vector3(-.47,.42,2.5) if view==0 else Vector3(2.5,.33,.61))
					camera.look_at(focus)
					await RenderingServer.frame_post_draw
					await RenderingServer.frame_post_draw
					var img:=root.get_texture().get_image()
					var label:String=phase+str(int(100*u))+("_front" if view==0 else "_side")
					expect(img.save_png(DIR+label+".png")==OK,label)
					img.convert(Image.FORMAT_RGB8)
					img.resize(480,300,Image.INTERPOLATE_LANCZOS)
					if view==0 or phase in ["hold","cover","turn","peek"]:
						sheet.blit_rect(img,Rect2i(0,0,480,300),Vector2i(k%3*480,k/3*300))
						k+=1
		if phase=="turn":
			reading.paint(models,Vector3.ZERO,phase,.30,2.)
			var corner:Vector3=reading.book.to_local(y.parts.left_hand.global_position)
			print("翻页掌心到右页外缘 ",corner.distance_to(Vector3(.202,.064,clampf(corner.z,-.114,.114)))*1000.," mm")
			expect(corner.distance_to(Vector3(.202,.064,clampf(corner.z,-.114,.114)))<.033,"手指挑起书角")
		reading.paint(models,Vector3.ONE,phase,.47,2.)
		reading.release(models)
		expect(reading.anchors().is_empty() and not reading.book.visible and b.ear_motion==old,"中断恢复")
		b.animate({},"smile",0.,false)
		old=b.ear_motion
		y.animate({},"smile",0.,false)
	if preview:sheet.save_png(DIR+"sheet.png")
	print("reading failures ",failed)
	quit(1 if failed else 0)
