extends SceneTree
const Studio=preload("res://nobi_study/studio.gd")
var studio:=Studio.new()
var eye_pixels:Dictionary={}
const OUT="res://builds/verify/nobi/"
func _initialize() -> void: run.call_deferred()
func snap(label:String,yaw:float,elevation:=.095,compare:=false,indoors:=false,mood:=0) -> void:
	studio.yaw=yaw
	studio.elevation=elevation
	studio.compare=compare
	studio.indoors=indoors
	studio.mood=mood
	studio.present()
	for i in 4: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if label.begins_with("angle") or label in ["front","side","back","left"]:
		eye_pixels[label]=eye_area(img)
	if img.save_png(OUT+label+".png")!=OK:
		push_error("无法保存："+label)
		quit(1)
func run() -> void:
	root.add_child(studio)
	studio.set_process(false)
	if not check_model() or not check_controls() or not check_belly():
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if DisplayServer.get_name()=="headless":
		studio.present()
		print("STUDIO scene loaded")
		quit()
		return
	if "--movie" in OS.get_cmdline_user_args():
		await turntable()
		quit()
		return
	await snap("studio",-.42)
	await snap("compare",0.,.035,true)
	studio.hud.hide()
	for angle in [30,50,60,70,80,90,100,120]:
		await snap("angle%d"%angle,deg_to_rad(float(angle)),.035)
	await snap("left",-PI/2.)
	await snap("side",PI/2.)
	await snap("back",PI-.35)
	await snap("front",0.,.075)
	if not check_eyes():
		push_error("侧眼遮挡失效："+str(eye_pixels))
		quit(1)
		return
	await snap("home",-.33,.12,false,true,1)
	await compare_back()
	await lineup()
	print("STUDIO frames ready")
	quit()

func lineup() -> void:
	studio.hud.hide()
	studio.mood=0
	studio.indoors=false
	studio.compare=false
	studio.yaw=-PI*.25
	studio.elevation=.038
	studio.zoom=1.
	studio.clock=0.
	studio.present()
	studio.camera.size=1.64
	studio.set_piece.hide()
	studio.camera.position.y+=.012
	var front:Array[Node3D]=[]
	for sign_x:float in [-1.,1.]:
		var doll:=Studio.Rabbit.new()
		studio.add_child(doll)
		doll.position.x=sign_x*.854
		doll.scale=Vector3.ONE*Studio.SCALE
		doll.rotation.y=0. if sign_x<0 else -PI*.5
		doll.animate({},"smile",0.,false)
		var shadow:=studio.shadows[0].duplicate() as MeshInstance3D
		studio.add_child(shadow)
		shadow.position=doll.position
		if sign_x<0: front.assign([doll,shadow])
	var panel:=CanvasLayer.new()
	studio.add_child(panel)
	var header:=Label.new()
	header.text="Nobi"
	header.add_theme_font_size_override("font_size",42)
	header.add_theme_color_override("font_color",Color("fff1cb"))
	header.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	header.size=Vector2(1280,60)
	header.position.y=56
	panel.add_child(header)
	for i in 3:
		var l:=Label.new()
		l.text=["正面   0°","斜侧   45°","正侧   90°"][i]
		l.size=Vector2(300,55)
		l.position=Vector2(490.+(i-1)*418.,652)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size",24)
		l.add_theme_color_override("font_color",Color("ffefcc"))
		panel.add_child(l)
	for i in 5: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.save_png(OUT+"lineup.png")!=OK: quit(1)
	# 仅本地验收时显示用户提供的整张表情包，原图不打入程序。
	var path:=ProjectSettings.globalize_path("res://../参考资料/用户提供/Nobi正面全身.png").simplify_path()
	if not FileAccess.file_exists(path): return
	var source:=Image.load_from_file(path)
	if source==null: return
	for item in front: item.hide()
	studio.rabbit.rotation.y=0.
	var reference:=TextureRect.new()
	reference.texture=ImageTexture.create_from_image(source)
	reference.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	reference.size=Vector2(source.get_size())*1.775
	reference.position=Vector2(222,605)-Vector2(reference.size.x/2.,reference.size.y*.93)
	panel.add_child(reference)
	(panel.get_child(1) as Label).text="表情包原图"
	(panel.get_child(2) as Label).text="模型正面"
	(panel.get_child(3) as Label).text="模型正侧"
	for i in 4: await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OUT+"reference.png")!=OK: push_error("原图对照写入失败")


func turntable() -> void:
	studio.hud.hide()
	studio.zoom=.88
	studio.elevation=.057
	var path:=OUT+"turn/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	for i in 288:
		studio.clock=float(i)/24.
		# 侧面各停留一秒，最后两秒展示招手。
		var t:=studio.clock
		var revolution:=smoothstep(.4,2.4,t)+2.*smoothstep(3.4,6.6,t)+smoothstep(7.6,9.6,t)
		studio.yaw=-PI*.5*revolution
		if i>=230:
			studio.motion="wave"
			studio.clock-=230./24.
		studio.present()
		for frame in (4 if i==0 else 2):
			await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(path+"%03d.png"%i)!=OK:
			push_error("转台写入失败")
			return
	print("STUDIO 288 frames")
	studio.motion="walk"
	var walk_path:=OUT+"walk/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(walk_path))
	for i in 120:
		studio.clock=i/30.
		studio.yaw=-PI*.5*smoothstep(1.2,2.8,studio.clock)
		studio.present()
		for frame in 2: await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(walk_path+"%03d.png"%i)!=OK:
			push_error("走路帧写入失败")
			return


func eye_area(img:Image) -> int:
	# 只在眼睛高度读金色区域，避开台座金边。
	var count:=0
	var w:=img.get_width()
	var h:=img.get_height()
	for y in range(int(h*.355),int(h*.58)):
		for x in range(int(w*.32),int(w*.68)):
			var c:=img.get_pixel(x,y)
			if c.r8>170 and c.r8>c.g8+9 and c.g8>c.b8+42 and c.g8>146:
				count+=1
	return count

func check_eyes() -> bool:
	print("STUDIO visible gold area ",eye_pixels)
	if eye_pixels.front<100: return false
	for id in ["side","left","angle90"]:
		if eye_pixels[id]<=0 or eye_pixels[id]>.15*eye_pixels.front: return false
	for id in ["angle100","angle120","back"]:
		if eye_pixels[id]!=0: return false
	var last:int=eye_pixels.front
	for angle in [60,70,80,90]:
		var value:int=eye_pixels["angle%d"%angle]
		if value>=last: return false
		last=value
	return true

func check_model() -> bool:
	var parts:=studio.rabbit.parts
	for side in ["left","right"]:
		var sign_x:=1. if side=="right" else -1.
		for name in ["hand","foot"]:
			var joint:Node3D=parts[side+"_"+name]
			var mesh:MeshInstance3D=joint.get_child(0)
			var at:=Vector3(sign_x*61.,42.,10.) if name=="hand" else Vector3(sign_x*43.,10.,6.)
			var radius:=Vector3(13.2,13.,13.2) if name=="hand" else Vector3(16.,10.,15.)
			var coat:Color=mesh.material_override.get_shader_parameter("coat")
			if joint.position.distance_to(at)>.01 or mesh.mesh.get_aabb().size.distance_to(radius*2.)>.18 or not coat.is_equal_approx(Color("ceccd1")):
				push_error("手脚基线改变 "+side+" "+name)
				return false
	var head:MeshInstance3D=parts.head.get_child(0)
	var data:=head.mesh.surface_get_arrays(0)
	var peak:=Vector2.ZERO
	var valley:=-INF
	for p:Vector3 in data[Mesh.ARRAY_VERTEX]:
		if not p.is_finite(): return false
		if absf(p.x)<.01: valley=maxf(valley,p.y)
		elif p.x<0: peak.x=maxf(peak.x,p.y)
		else: peak.y=maxf(peak.y,p.y)
	for n:Vector3 in data[Mesh.ARRAY_NORMAL]:
		if not n.is_finite() or n.length_squared()<.98: return false
	print("STUDIO paws OK, peaks ",peak," middle ",valley)
	return absf(peak.x-peak.y)<.01 and peak.x-valley>12. and peak.x-valley<20.


func check_belly() -> bool:
	var body:Node3D=studio.rabbit.parts.body
	var belly:MeshInstance3D=body.get_child(0)
	var verts:PackedVector3Array=belly.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var low:=INF
	var center_y:=INF
	for p in verts:
		low=minf(low,p.y+body.position.y)
		if absf(p.x)<.1: center_y=minf(center_y,p.y+body.position.y)
	print("STUDIO belly / center ",low," / ",center_y)
	if low<7.5 or absf(center_y-low)>.26: return false
	for x in range(0,32,4):
		var floor_y:=INF
		for p in verts:
			if absf(p.x-x)<3.: floor_y=minf(floor_y,p.y+body.position.y)
		if absf(floor_y-low)>.32: return false
	var min_overlap:=INF
	key(KEY_2)
	for i in 48:
		studio.clock=.8*i/48.
		studio.present()
		var support:=false
		for side in ["left_foot","right_foot"]:
			var foot:Node3D=studio.rabbit.parts[side]
			var height:=foot.position.y-10.
			if height<-.01: return false
			if height<.01: support=true
			# 脚掌以椭球近似。检查迈步过程中脚掌与腹部始终衔接。
			var rel:=foot.transform.affine_inverse()*body.transform
			var nearest:=INF
			for p in verts:
				var offset:Vector3=(rel*p)/Vector3(16.,10.,15.)
				nearest=minf(nearest,offset.length())
			min_overlap=minf(min_overlap,1.-nearest)
		if not support: return false
	key(KEY_1)
	print("STUDIO walk contact 48 steps, min overlap ",min_overlap)
	return min_overlap>0.


func key(code: Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	studio._unhandled_input(event)
	studio.present()

func check_controls() -> bool:
	key(KEY_L)
	if not studio.paused or absf(studio.yaw+PI/2.)>.001: return false
	var now:=PackedVector3Array()
	for id in ["head","body"]:
		now.append_array(studio.rabbit.parts[id].get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	var ball:MeshInstance3D=studio.rabbit.parts.tail.get_child(0)
	var root_pos:Vector3=studio.rabbit.parts.tail.position
	if not ball.scale.is_equal_approx(Vector3.ONE*.84): return false
	key(KEY_V)
	if not studio.rabbit.previous or not ball.scale.is_equal_approx(Vector3.ONE*.9): return false
	if not root_pos.is_equal_approx(studio.rabbit.parts.tail.position): return false
	if studio.rabbit.parts.left_foot.position.x!=-43. or studio.rabbit.parts.right_foot.position.x!=43.: return false
	var i:=0
	for id in ["head","body"]:
		for p:Vector3 in studio.rabbit.parts[id].get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if not p.is_finite() or now[i]!=p:return false
			i+=1
	key(KEY_V)
	if not root_pos.is_equal_approx(studio.rabbit.parts.tail.position): return false
	if not ball.scale.is_equal_approx(Vector3.ONE*.84): return false
	key(KEY_SPACE)
	key(KEY_R)
	print("STUDIO profile vertices ",i)
	key(KEY_RIGHT)
	if absf(studio.yaw-PI/4.)>.001: return false
	key(KEY_RIGHT)
	if absf(studio.yaw-PI/2.)>.001: return false
	key(KEY_LEFT)
	key(KEY_R)
	if studio.yaw!=0. or studio.auto_spin: return false
	key(KEY_C)
	if not studio.paper.visible: return false
	key(KEY_C)
	key(KEY_2)
	studio._process(.4)
	if studio.rabbit.parts.left_foot.position.y<=10.: return false
	key(KEY_3)
	studio._process(.8)
	if studio.rabbit.parts.right_hand.position.y<=42.: return false
	key(KEY_SPACE)
	var mark:=studio.clock
	studio._process(.5)
	if studio.clock!=mark: return false
	key(KEY_SPACE)
	key(KEY_1)
	key(KEY_R)
	print("STUDIO controls OK")
	return true


func compare_back() -> void:
	studio._act(8)
	studio.zoom=.76
	studio.present()
	studio.set_piece.hide()
	var offset:=Vector3.RIGHT*.48
	studio.rabbit.position=offset
	studio.pad.position=offset
	var old:=Studio.Rabbit.new()
	old.previous=true
	studio.add_child(old)
	old.position=-offset
	old.scale=Vector3.ONE*Studio.SCALE
	old.rotation.y=studio.yaw
	old.animate({},"smile",0.,false)
	var shadow:=studio.shadows[0].duplicate() as MeshInstance3D
	studio.add_child(shadow)
	shadow.position=old.position
	var layer:=CanvasLayer.new()
	studio.add_child(layer)
	for i in 2:
		var caption:=Label.new()
		caption.text=["10 版","11 版"][i]
		caption.position=Vector2(166.+i*628.,680.)
		caption.size=Vector2(320,56)
		caption.add_theme_color_override("font_color",Color("ffefcc"))
		caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size",28)
		layer.add_child(caption)
	for shot in [["profile",-90.],["rear",-137.],["tail",-180.]]:
		var angle:=deg_to_rad(float(shot[1]))
		old.rotation.y=angle
		studio.rabbit.rotation.y=angle
		studio.pad.rotation.y=angle
		for j in 4: await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(OUT+shot[0]+".png")!=OK: push_error("尾巴对照图保存失败")
	layer.queue_free()
	old.queue_free()
	shadow.queue_free()
