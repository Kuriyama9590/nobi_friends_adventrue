extends SceneTree
## 直接对独立场景发按键，另从家门沿路径逐段验证所有入口。
var app
var failures:=0
var checks:=0
func _initialize()->void:run.call_deferred()

func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func key(k:Key,down:bool=true)->void:
	var event:=InputEventKey.new()
	event.keycode=k
	event.pressed=down
	app._unhandled_input(event)

func press(k:Key,t:float=0.)->void:
	key(k)
	while t>0.00001:
		app._process(minf(.1,t))
		t-=.1
	key(k,false)

func route(label:String,points:Array)->void:
	var p:=Vector2(10,23)
	for dest in points:
		var target:=Vector2(dest[0],dest[1])
		p=app.nav.advance(p,target-p)
		expect(p.distance_to(target)<.004,"%s %s -> %s"%[label,p,target])

func click(label:String,container:Control)->void:
	for b in container.get_children():
		if b is Button and b.text==label:
			for down in [true,false]:
				var e:=InputEventMouseButton.new()
				e.button_index=MOUSE_BUTTON_LEFT
				e.position=b.get_global_rect().get_center()
				e.pressed=down
				root.push_input(e,true)
			return
	expect(false,"缺少按钮 "+label)

func run()->void:
	app=load("res://snow_street/street.tscn").instantiate()
	# 在 _ready 之前检查，编辑器加载时也应有街景和图集。
	var loaded:Node3D=app.get_node("District")
	var batches:=loaded.find_children("*","MultiMeshInstance3D")
	var material:ShaderMaterial=batches[0].material_override
	expect(loaded.has_node("House") and loaded.has_node("Market") and loaded.has_node("Shop"),"静态场景")
	var glazing:=batches.filter(func(part):return part.material_override!=material)
	expect(glazing.size()==2 and glazing.has(loaded.get_node_or_null("LowerFront/Glass")) and glazing.has(loaded.get_node_or_null("UpperFront/Glass")),"仅两层幕墙单独绘制，其他批次共享街区材质")
	for part in glazing:
		var pane:ShaderMaterial=part.material_override
		expect(pane!=null and pane.shader==preload("res://snow_street/curtain_wall.gdshader") and pane.render_priority>0 and part.multimesh.instance_count>0,"透明幕墙在全屏阴影后绘制")
	for atlas in ["portraits","lights","shop"]:
		var tex:Texture2D=material.get_shader_parameter(atlas)
		expect(tex!=null and tex.get_width()>0,atlas)
	app.camera_file="res://builds/verify/north-window/test-camera.cfg"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds/verify/north-window"))
	root.add_child(app)
	app.paused=true
	app.set_process(false)
	await process_frame
	expect(app.SHOTS.size()==13 and app.folk.size()==19,"场景数量")
	for place in app.SHOTS:
		app.choose(place)
		expect(app.camera.transform.is_finite(),place)
		for view in app.CLOSE.get(place,{}):
			app.aim(app.CLOSE[place][view])
			expect(app.camera.transform.is_finite(),view)
	app.choose("小动物")
	for i in range(-1,6):
		app.pick(i)
		expect(app.camera.transform.is_finite(),"跟随")
	app.choose("斑马线")
	for i in 4:
		app.crossing_view(i)
		app.rabbit_light()
		for t in {0:"Stop",3:"Cross",11:"Go",21:"Amber"}:
			app.change_phase(t)
			expect(app.current_lights.name=={0:"Stop",3:"Cross",11:"Go",21:"Amber"}[t] and app.current_lights.visible,"信号")
		var x:float=app.Cycle.CROSSINGS[i]
		route("过街",[[x,23],[x,31]])
	app.choose("桥与隧道")
	for is_bridge in [false,true]:
		app.watch_traffic(is_bridge)
		expect(app.district.get_node("Car0/Tail").visible,"行驶尾灯")
	app.change_phase(3.)
	expect(app.district.get_node("Car0/Brake").visible,"刹车灯")
	var north:=[[ -49,23],[-49,-41]]
	route("北巷",north+[[-24.5,-41],[-24.5,-36.4],[-24.5,-41],[-3,-41],[23,-41],[46.5,-41],[46.5,-36.5]])
	route("桥隧",[[95,23],[-77,23]])
	route("便利店、玩具工房、雪场",[[10,31],[-51,31],[-51,33.7],[-51,31],[-42,31],[-42,49],[-54,49],[-54,51.4],[-54,49],[-37,49],[-37,53]])
	route("照相馆、奶茶店、洗衣房",[[10,31],[-34,31],[-34,34],[-34,31],[47,31],[47,34],[47,31],[55,31],[55,49],[48,49],[48,51.8]])
	expect(app.nav.advance(Vector2(6,23),Vector2(0,10)).y<24.54,"车道护栏")
	expect(app.nav.advance(Vector2(4.8,49),Vector2(0,4)).y<51.01,"园墙")
	app.choose("家门口")
	app.walk_at(Vector2(10,22.94),180.)
	app.change_phase(11.)
	expect(app.status.text.contains("红灯"),"红灯提示")
	app.raise_to(.8)
	press(KEY_W,8.06/2.85)
	press(KEY_D,4./2.85)
	key(KEY_SHIFT)
	press(KEY_W,27.08/6.8)
	key(KEY_SHIFT,false)
	print("步行终点 ",app.camera.position)
	expect(app.camera.position.distance_to(Vector3(6,1.16,58.08))<.005,"兔子视高与台阶")
	press(KEY_F,.1)
	expect(absf(app.district.get_node("Bell").rotation.z)>.05,"拉铃")
	press(KEY_Z,1.)
	expect(is_equal_approx(app.height_m,.48),"最低")
	key(KEY_SHIFT)
	press(KEY_X,1.3)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	expect(is_equal_approx(app.height_m,10.) and app.hold.is_empty(),"最高和失焦")
	press(KEY_G)
	expect(not app.walking and app.pose==app.SHOTS["家门口"],"退回")
	press(KEY_T)
	expect(app.night,"入夜")
	press(KEY_H)
	expect(not app.hud.visible,"拍照")
	press(KEY_ESCAPE)
	expect(app.hud.visible,"恢复")
	press(KEY_W,.2)
	expect(app.walking,"自动落地")
	app.choose("商店街")
	for i in 12:
		app.next_stall()
		var eye:Vector3=app.camera.position
		expect(app.nav.allows(Vector2(eye.x,eye.z)) and app.notice.contains(app.STALLS[i]),"摊位 "+app.STALLS[i])
	app.choose("小庭园")
	app.restore_factory()
	await process_frame
	await process_frame
	expect(app.compact.is_visible_in_tree() and not app.places.is_visible_in_tree(),"巡览默认收起")
	press(KEY_M)
	expect(app.places.is_visible_in_tree() and not app.compact.is_visible_in_tree(),"展开巡览")
	press(KEY_M)
	await process_frame
	click("≡   街景菜单   M",app.compact.get_parent())
	await process_frame
	await process_frame
	expect(app.places.is_visible_in_tree(),"点按展开")
	click("家门口",app.places)
	await process_frame
	await process_frame
	expect(app.selected=="家门口","菜单切换")
	click("出门步行",app.row)
	await process_frame
	await process_frame
	expect(app.walking,"出门")

	expect(app.height_panel.visible,"高度面板")
	click("兔子视角 1",app.height_panel)
	expect(is_equal_approx(app.height_m,.8),"高度预设")
	var k:=InputEventKey.new()
	k.keycode=KEY_W
	k.pressed=true
	root.push_input(k,true)
	app._process(.1)
	k.pressed=false
	root.push_input(k,true)
	expect(absf(app.camera.position.z-23.225)<.001 and app.hold.is_empty(),"按钮后键盘焦点")
	click("＋ 升高 X",app.height_panel)
	expect(is_equal_approx(app.camera.position.y,1.05),"点击升高")
	click("－ 降低 Z",app.height_panel)
	expect(is_equal_approx(app.camera.position.y,.8),"点击降低")
	var point:Vector2=app.slider.get_global_rect().get_center()
	for down in [true,false]:
		var mouse:=InputEventMouseButton.new()
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.position=point
		mouse.pressed=down
		root.push_input(mouse,true)
	expect(absf(app.camera.position.y-5.24)<.1,"点击滑轨")
	press(KEY_2)
	press(KEY_Z)
	expect(is_equal_approx(app.height_m,1.46),"短按降低")
	press(KEY_X)
	expect(is_equal_approx(app.height_m,1.56),"短按升高")
	press(KEY_3)
	press(KEY_Q,.15)
	var before:Transform3D=app.camera.transform
	for down in [true,false]:
		var tab:=InputEventKey.new()
		tab.keycode=KEY_TAB
		tab.pressed=down
		root.push_input(tab,true)
	expect(app.camera.position.y>30 and not app.walking,"原地俯看")
	press(KEY_TAB)
	expect(app.walking and app.camera.transform.is_equal_approx(before),"回到原位")
	press(KEY_G)
	press(KEY_G)
	expect(app.walking and app.camera.transform.is_equal_approx(before),"切换保留步行位置")
	app.save_default()
	app.saved_view={}
	app.load_default()
	app.choose("俯瞰")
	press(KEY_R)
	expect(app.walking and app.camera.transform.is_equal_approx(before),"保存并重读默认视角")
	app.restore_factory()
	expect(app.walking and app.camera.position.distance_to(Vector3(10,1.56,22.94))<.01,"恢复开场")
	app.choose("小庭园")
	press(KEY_1)
	press(KEY_W,.1)
	expect(absf(app.camera.position.y-.8)<.001,"固定机位调高度后步行")
	press(KEY_TAB)
	press(KEY_3)
	expect(app.walking and is_equal_approx(app.camera.position.y,4.5),"俯看切回步行高度")
	app.choose("俯瞰")
	press(KEY_2)
	expect(app.walking and app.nav.allows(Vector2(app.pose[0],app.pose[2])),"全景回到可走步道")
	# 漫步入口在门外不得误触。到达门口后将所有权交给生活场景，不能依赖直接启动参数。
	app.walk_at(Vector2(-49,-43),0.)
	press(KEY_F)
	expect(not has_meta("visit_arcade"),"门外不换场景")
	app.walk_at(Vector2(-49,-48),0.)
	current_scene=app
	key(KEY_F)
	for i in 10:
		await process_frame
		if current_scene!=null and current_scene.scene_file_path.ends_with("life.tscn"):break
	var life=current_scene
	var opened:bool=life!=null and life.scene_file_path.ends_with("life.tscn")
	expect(opened and not has_meta("visit_arcade"),"门前 F 转入生活模式")
	if opened:
		life.set_process(false)
		for i in 200:
			life._process(.06)
			if life.sim.people.all(func(a):return a.zone==4 and a.tasks.is_empty()):break
		expect(life.sim.people.all(func(a):return a.zone==4 and a.tasks.is_empty()),"五只进入一楼")
	print("snow_street_check ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
