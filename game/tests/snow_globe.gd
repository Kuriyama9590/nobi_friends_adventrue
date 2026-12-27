extends SceneTree
## 玻璃球近景与通关后复玩。必须将 APPDATA 隔离到 game/builds/verify 下。
## --headless --audio-driver Dummy --path game --script res://tests/snow_globe.gd
## 另加 -- --touch-preview，实走触屏交互按钮和少动效。
const Cast=preload("res://nobi_study/friend_models.gd")
const Globe=preload("res://snow_street/sleigh_globe.gd")
const Shelf=preload("res://snow_street/sleigh_hearth.gd")
const Snow=preload("res://snow_street/snow_wishes.gd")
var g
var d
var h:Shelf
var sim
var failures:=0
var checks:=0

func _initialize()->void:
	var folder:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	if not user.begins_with(folder) or AudioServer.get_driver_name()!="Dummy" or DisplayServer.get_name()!="headless":
		printerr("请使用隔离存档、无窗及 Dummy 音频")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,desc:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",desc)

func paint(dt:=0.)->void:
	g._update_view(dt)
	g.ui.render()

func run()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	d=g.tale
	sim=g.sim
	d.begin()
	g.eve.audio=false
	g.tick(0.)
	await process_frame
	h=d.dawn.hearth
	d.reset()
	d.st.auto_read=false
	d.st.away=false
	d.st.key="hearth"
	d.st.line=0
	sim.done.erase("tale_cue")
	for i in 5:sim.clear(i)
	sim.story=0.
	sim.meeting=false
	g.ui.motion_off=g.ui.phone
	d.go_to(true)
	paint()
	print("CHECK phone=",g.ui.phone," view=",root.get_visible_rect().size)
	check(h.box!=null and h.box.visible,"壁炉分场已经摆出绿盒")
	_open()
	_friends()
	_orbit()
	_replay()
	_looks()
	g.queue_free()
	await process_frame
	print("SNOW_GLOBE ",checks," checks ",failures," failures")
	quit(1 if failures else 0)

func _tap(id:String)->void:
	check(d.action==id,"等待 "+id)
	var pos:Vector2=g.camera.unproject_position(d.stage.targets[0])
	check(d.stage.hit(pos,d),"点中实物 "+id+" "+str(pos))
	var event:InputEvent
	if g.ui.phone:
		event=InputEventScreenTouch.new()
		event.index=0
	else:
		event=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
	event.position=pos
	event.pressed=true
	d.point(event)
	event.pressed=false
	d.point(event)
	check(d.action=="" and d.talking,"按下松开仅触发一次 "+id)
	d.age=1.98
	paint()

func _open()->void:
	check(not h.near and h.box._packaging.visible,"剧情中没有自由互动按钮")
	d.leave()
	paint()
	check(h.box.position.is_equal_approx(Shelf.GRATE) and h.box._packaging.visible,"没取就走，仍在炉子里")
	d.resume()
	paint()
	_tap("retrieve")
	check(h.box.position.is_equal_approx(Shelf.CARPET),"绿盒落在地垫上")
	d.choose()
	paint()
	check(d.stage.props.cached.has("wipe"),"Bibi 的手绢")
	d.choose()
	paint()
	d.leave()
	paint()
	check(h.box.position.is_equal_approx(Shelf.SHELF) and h.box._packaging.visible,"已取未拆，封好放架上")
	d.resume()
	paint()
	_tap("unwrap")
	check(h.box.globe.visible and h.box.globe.scale.x>.98,"开盒托起雪景球")
	d.choose()
	paint()
	var group=h.box._globe_body.get_node("Friends")
	var size:Vector2=root.get_visible_rect().size
	for actor in group.get_children():
		var head:Node3D=actor.root_joint if actor.hero=="Yesbi" else actor.parts.head
		var p:Vector2=g.camera.unproject_position(head.global_position)
		var top:float=d.paper._card_rect.position.y + g.ui.offset.y
		check(p.x>0. and p.x<size.x and p.y>0. and p.y<minf(top,size.y*.806),"近景不被对白盖住 "+actor.hero+" "+str(p))
	d.choose()
	paint()
	_tap("swirl")
	check(not h.box._at_rest,"第一次摇动")
	check(not h.near,"剧情不重复占用 F")
	if g.ui.motion_off:
		var frozen:=h.box._sleigh.transform
		d.age=3.4
		paint(.25)
		check(frozen.is_equal_approx(h.box._sleigh.transform),"少动效雪橇固定在合影位置")

func _friends()->void:
	var body:=h.box._globe_body
	check(body.has_node("Snowman/Head/Pebbles"),"雪人石子脸 Pebbles")
	check(body.has_node("Snowman/Belly/TwigLeft") and body.has_node("Snowman/Belly/TwigRight"),"雪人双树枝挂点")
	check(body.has_node("Snowman/Head/Carrot") and body.has_node("Snowman/Belly/BodyTrim"),"雪人鼻子与石扣挂点")
	for i in 4:check(body.has_node("Snowman/Belly/Scarf%d"%i),"围巾挂点 Scarf%d"%i)
	for i in 3:check(body.has_node("Snowman/Head/Face%d"%i),"表情挂点 Face%d"%i)
	for i in 4:check(body.has_node("Snowman/Head/Hat%d"%i),"帽子挂点 Hat%d"%i)
	var sm=body.get_node("Snowman")
	var yard_sm=g.yard.stage.snowman
	check(sm.get_script()==load("res://snow_street/snow_friend.gd"),"球内雪人为前院同款 SnowFriend 脚本")
	check(str(sm.get_meta("wardrobe_source",""))=="blender","球内雪人来自 Blender 围巾雪人库")
	var lft=sm.get_node("Belly/TwigLeft")
	var rgt=sm.get_node("Belly/TwigRight")
	var pbl=sm.get_node("Head/Pebbles")
	var f0=sm.get_node("Head/Face0")
	var f1=sm.get_node("Head/Face1")
	var h0=sm.get_node("Head/Hat0")
	var h1=sm.get_node("Head/Hat1")
	var s0=sm.get_node("Belly/Scarf0")
	check(lft.visible and rgt.visible,"默认款双树枝可见")
	check(pbl.visible and f0.visible and not f1.visible,"默认眯眼石脸可见")
	check(h0.visible and not h1.visible,"默认绒线帽 Hat0")
	check(s0.visible,"默认 Scarf0 围巾可见")
	var kids:=body.get_node("Friends")
	check(kids.get_child_count()==5,"球里恰好五小只")
	for i in 5:
		var tiny=kids.get_child(i)
		var original=g.art.models[i]
		check(tiny!=original and tiny.hero==Cast.HEROES[i] and tiny.get_script()==original.get_script() and tiny.visible,"独立的正式角色 "+tiny.hero)
		check(is_equal_approx(tiny.scale.x,Globe.MINI_HEIGHT/211.*Cast.RATIO[i]),"身高比例 "+tiny.hero)
		var joint:Node3D=tiny.root_joint if i==4 else tiny.parts.body
		check(joint.has_node("Coat"),"针织衫 "+tiny.hero)
		var closest:=INF
		for other in kids.get_children():
			if other!=tiny:closest=minf(closest,tiny.position.distance_to(other.position))
		check(closest<.077,"挨着身边的伙伴 "+tiny.hero)

func _orbit()->void:
	var box:=h.box
	var sleigh:=box._sleigh
	var points:=PackedVector3Array()
	for mesh:MeshInstance3D in sleigh.find_children("*","MeshInstance3D",true,false):
		var xf:=sleigh.global_transform.affine_inverse()*mesh.global_transform
		for surface in mesh.mesh.get_surface_count():
			var verts:PackedVector3Array=mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			points.append_array(xf*verts)
	check(points.size()>50,"读到球内驯鹿和雪橇网格")
	var far:=0.
	# 用雪橇网格的凸包顶点核算每个姿态到玻璃球心的最大距离。
	var cloud:=ConvexPolygonShape3D.new()
	cloud.points=points
	var hull:=cloud.get_debug_mesh()
	if hull and hull.get_surface_count()>0:
		points=hull.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	box.display_only(-1.,false)
	var launch:=box._sleigh.position
	var rise:=0.
	for frame in 301:
		box.display_only(frame/30.,false)
		var xf:=sleigh.transform
		for v in points:
			far=maxf(far,(xf*v).distance_to(Globe.SPHERE_C))
		rise=maxf(rise,xf.origin.y)
	print("GLOBE_ORBIT cloud=",points.size()," min_clearance=",Globe.SPHERE_R-far," rise=",rise)
	check(far<Globe.SPHERE_R,"全程不穿出玻璃")
	check(rise>.36 and sleigh.position.is_equal_approx(launch),"绕过树梢再落下")
	check(box._f_rest.size()==Globe.SNOW_COUNT and box._at_rest,"雪花全落下")
	var snow_max:=0.
	for i in box._f_rest.size():
		var radial:=box._f_rest[i].length()+box._f_local_r[i]
		var dy:=Globe.GROUND_Y+.34*box._f_size[i]-Globe.SPHERE_C.y
		snow_max=maxf(snow_max,Vector2(radial,maxf(absf(dy),absf(dy+box._f_peak[i]))).length()+box._f_size[i])
	print("GLOBE_SNOW min_clearance=",Globe.SPHERE_R-snow_max)
	check(snow_max<Globe.SPHERE_R,"扬起的雪不穿玻璃")

func _press()->void:
	if g.ui.phone:
		g.ui.touch.first.pressed.emit()
	else:
		var event:=InputEventKey.new()
		event.keycode=KEY_F
		event.pressed=true
		g._unhandled_input(event)

func _replay()->void:
	d.leave()
	d.st.key="end"
	sim.actor().p=Shelf.NEAR
	sim.flash_until=0.
	g.ui.page=""
	g.ui.expanded=false
	g.tracked=Vector3.INF
	paint()
	check(h.near and d.dawn.near and h.box.visible and not h.box._packaging.visible,"散场后摆在架上")
	var done:Dictionary=sim.done.duplicate(true)
	var old_look:Array=sim.people.map(func(a):return a.look)
	var start:Vector3=g.camera.position
	if g.ui.phone:
		check(g.ui.touch.first.visible and g.ui.touch.first.text=="摇雪景球","触屏按钮")
	else:
		check("摇一摇" in g.ui.displayed,"键盘提示")
	_press()
	paint(.1)
	check(h.spin>=0. and g.camera.position.distance_to(Shelf.SHELF)<1.56,"复玩近景")
	check(g.camera.position.distance_to(start)>.32,"相机已切换")
	check((g.ui.touch.first.text if g.ui.phone else g.ui.displayed).contains("放回去"),"提示可返回")
	_press()
	paint()
	check(h.spin<0. and h.near and h.box._at_rest,"按第二次放回")
	_press()
	sim.actor().p+=Vector2(-.21,0.)
	paint(.1)
	check(h.spin<0. and h.box._at_rest,"离开归位")
	_press()
	paint(10.51)
	check(h.spin<0. and h.box._at_rest,"看完归位")
	_press()
	g.ui.expanded=true
	paint()
	check(h.spin<0.,"菜单收起近景")
	g.ui.expanded=false
	check(sim.done==done and sim.people.map(func(a):return a.look)==old_look,"不改进度和角色穿搭")

func _looks()->void:
	# 壁炉雪景球各状态：无主线默认款、旧档眯眼绒帽、昨晚裸头留影、昨晚帽子留影。
	var body:=h.box._globe_body
	var sm=body.get_node("Snowman")
	var cases:=[
		{"done":null,"look":[0,0,0],"label":"无主线默认款"},
		{"done":{"v":1,"scarf":2,"face":0,"hat":1,"memory":-1,"rounds":0},"look":[0,0,0],"label":"未堆主线默认款"},
		{"done":{"v":1,"scarf":2,"face":0,"hat":1,"memory":2,"rounds":1},"look":[2,0,0],"label":"旧档眯眼绒帽"},
		{"done":{"v":1,"scarf":3,"face":2,"hat":0,"memory":2,"rounds":2,"keepsake":[2,-1]},"look":[2,2,-1],"label":"昨晚裸头留影"},
		{"done":{"v":1,"scarf":1,"face":1,"hat":0,"memory":2,"rounds":2,"keepsake":[1,2]},"look":[2,1,2],"label":"昨晚小橘子帽留影"},
	]
	for c in cases:
		if c["done"]==null:
			sim.done.erase("yard_snow")
		else:
			sim.done["yard_snow"]=c["done"]
		var look:Array=Snow.memory_look(sim)
		check(look==c["look"],"memory_look "+c["label"]+" 实际="+str(look))
		h.box.remember_snowman(look)
		check(sm.get_node("Belly/Scarf%d"%look[0]).visible,"球内围巾 "+c["label"])
		check(sm.get_node("Head/Face%d"%look[1]).visible,"球内表情 "+c["label"])
		if look[2]>=0:
			check(sm.get_node("Head/Hat%d"%look[2]).visible,"球内帽子 "+c["label"])
		else:
			var any_hat:=false
			for i in 4:
				any_hat=any_hat or sm.get_node("Head/Hat%d"%i).visible
			check(not any_hat,"球内裸头 "+c["label"])
	# 院子换装不改昨晚留影：改当前记录后 memory_look 仍取 keepsake。
	var keep_case:Dictionary=cases[4]["done"].duplicate()
	keep_case["scarf"]=0
	keep_case["face"]=0
	keep_case["hat"]=1
	sim.done["yard_snow"]=keep_case
	check(Snow.memory_look(sim)==[2,1,2],"院子换装后 memory_look 仍是昨晚留影")
	sim.done.erase("yard_snow")
	h.box.remember_snowman([0,0,0])
