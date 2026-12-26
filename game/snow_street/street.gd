extends "res://snow_street/stage.gd"
const Shops=preload("res://snow_street/shop_plan.gd")
const Walk=preload("res://snow_street/walk.gd")
# 机位保存对焦点、半径、水平角、俯仰角、垂直视场。
const SHOTS={
	"小庭园":[6,1.94,51.62,6.46,180,-2.4,49],
	"小动物":[0,.596,0,3.17,-6,7,41],
	"家门口":[10.35,3.45,15.5,16.7,-16,14,56],
	"斑马线":[10,1.88,26.8,10.54,-72,14,55],
	"商店街":[-49,3.19,16.3,11.89,-6,9,54],
	"灯笼广场":[-49,2.41,-10.1,0,0,-2,74],
	"便利店":[-51,2.02,35.05,10.1,176,6,51],
	"街角小店":[-49,4.71,-54.5,22.94,-44.3,-3.88,70],
	"北巷":[-16,2.18,-46,8.5,-29,6,64],
	"后院":[1.12,2.17,-2.13,7.71,147,19,44],
	"俯瞰":[-4,.15,9,154,-6,64,52],
	"远景":[12,15.6,23,0,0,9,65],
	"桥与隧道":[83.5,1.6,26.8,22.6,-34,19,53]
}
const CLOSE={
	"小庭园":{"树荫步道":[6,1.46,36,0,180,-1,54],"听雪亭":[6,2.48,59.2,7.16,177,3,55],"看红梅":[3,2.05,56.76,3.35,206,3,52],"邻里雪场":[-36.9,1.31,56.3,7.92,170,17,56]},
	"家门口":{"看院门":[14,1.84,14,7,1,6,53],"看夜路":[14,1.63,22,0,-97,0,68]},
	"商店街":{"走进拱廊":[-49,1.62,14,0,0,-3,70],"北口":[-49,3.38,-35,10.47,177,9,56]},
	"便利店":{"看后街":[-42,1.63,32.93,0,178,-1,72],"看灯箱":[-51,3.454,34.272,5.7,158,1,46],"售货机":[-56.05,1.16,33.6,3.14,204,6,48],"回看市场":[-51,1.68,33,0,6,-4,61]},
	"街角小店":{"电玩城":[-49,4.39,-51,15.06,0,2,73],"歇脚处":[-24.5,1.4,-33,7.65,170,10,54],"静雪花园":[46.5,1.55,-32,8.8,184,9,53],"玩具工房":[-54,2.02,52.5,8.37,179,8,66],"照相馆":[-34,2.02,36,9.21,175,8,62],"洗衣房":[48,2.02,53,7.446,180,8,65],"奶茶店":[47,2.02,35.6,9.51,181,8,52]},
	"北巷":{"抱鼓熊":[-58.7,2.67,-37,7.1,180,4,53],"夜市":[-21.62,2.68,-40.18,0,-54,6,62],"围炉":[8.2,1.76,-50.4,7.3,0,8,61],"桥下":[38.5,1.8,-54.6,0,-12,-19,74],"电车":[25,10.17,-62,18.1,29,12,55],"邻居 A":[-3,2.31,-39.87,0,180,-8,69],"邻居 B":[23,2.31,-39.87,0,180,-8,69],"东西步行巷":[-14,1.62,-41,0,-91,0,71]},
	"后院":{"看雪松":[1.78,2.18,-2.744,4.25,155,7,52],"温泉花坛":[17.1,.79,-4.91,6.29,-34,43,54]},
	"俯瞰":{"正上方":[-4,0,9,139,0,89,51],"市场上空":[-49,2,-9,61,32,46,58]},
	"远景":{"北 · 雪山":[12,15.6,23,0,0,9,65],"东 · 河岸":[71,7.3,12,0,-39,14,68],"南 · 杉林":[6,3.41,45,0,-180,6,68],"西 · 旧街":[-46,10,8,0,-270,1,68]},
	"桥与隧道":{"雪灯桥":[83.5,1.6,26.8,22.6,-34,19,53],"上桥":[69,1.81,25.06,0,-88,1,65],"桥上望电车":[82.75,2.49,21.82,0,-1,1,59],"松雪隧道":[-78,3.31,26.8,14.17,87,6,60],"从洞口看街":[-83.86,1.73,28.38,0,-87,0,69]}
}
const Ledger=preload("res://snow_street/errands.gd")
const STALLS:=["鲜花","茶叶","和菓子","杂货","面包","咖啡","鲜鱼","肉铺","豆腐","干货","蔬菜","水果"]
var camera:=Camera3D.new()
var nav:Walk
var selected:="小庭园"
var pose:Array=[]
var back:Array=[]
var walking:=false
var height_m:=1.56
var follow_id:=2
var pairing:=true
var crossing:=2
var stall:=0
var notice:=""
var dragging:=false
var hud:=CanvasLayer.new()
var compact:Button
var open_tools:=false
func toggle_tools()->void:
	hud.show()
	open_tools=not open_tools
	for node in hud.get_children():node.visible=not open_tools if node==compact.get_parent() else open_tools

var title:=Label.new()
var tip:=Label.new()
var readout:=Label.new()
var status:=Label.new()
var row:=HBoxContainer.new()
var places:=HBoxContainer.new()
var tools:=HBoxContainer.new()
var height_panel:=HBoxContainer.new()
var slider:=HSlider.new()
var hold:={}
var ring_button:Button
var overhead_return:Dictionary={}
var last_walk:Dictionary={}
var saved_view:Dictionary={}
var camera_file:="user://snow_street_camera.cfg"
var feedback_until:=0
var feedback:=""
var high_range:=false

func _ready()->void:
	super()
	nav=Walk.new(district.get_meta("paths"))
	camera.far=260.
	camera.near=.08
	add_child(camera)
	var quad:=MeshInstance3D.new()
	quad.mesh=QuadMesh.new()
	quad.mesh.size=Vector2(2,2)
	quad.extra_cull_margin=16000
	ambience.shader=preload("res://snow_street/depth.gdshader")
	quad.material_override=ambience
	set_night(night)
	quad.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(quad)
	_make_ui()
	var shortcut:=HBoxContainer.new()
	hud.add_child(shortcut)
	shortcut.position=Vector2(18,17)
	compact=add_button(shortcut,"≡   街景菜单   M",toggle_tools,true)
	open_tools=true
	toggle_tools()
	load_default()
	go_default()

func aim(v:Array)->void:
	last_walk.clear()
	pose=v.duplicate()
	notice=""
	high_range=not walking and (selected=="俯瞰" or pose[1]+pose[3]*sin(deg_to_rad(pose[5]))>10.)
	sync_camera()

func choose(place:String)->void:
	selected=place
	walking=false
	hold.clear()
	overhead_return.clear()
	crossing=2
	stall=0
	if selected=="小动物":
		follow_id=2
		pairing=true
	aim(SHOTS[place])
	refresh()

func sync_camera()->void:
	var origin:=Vector3(pose[0],pose[1],pose[2])
	var yaw:float=pose[4]
	var radius:float=pose[3]
	var fov:float=pose[6]
	if walking:
		origin.y=height_m+nav.floor_at(Vector2(origin.x,origin.z))
	elif selected=="小动物":
		var animal:Dictionary=state.walkers[4+follow_id]
		origin.x=animal.x
		origin.z=animal.z
		yaw+=rad_to_deg(animal.a)
		if pairing:
			var mate:Dictionary=state.walkers[9+follow_id]
			origin.x=(origin.x+mate.x)*.5
			origin.z=(origin.z+mate.z)*.5
	camera.rotation_degrees=Vector3(-pose[5],yaw,0)
	var ray:=camera.basis.z
	if selected=="小动物" and not walking and absf(ray.x)>.001:
		var bound:=(-44.91 if ray.x>0 else -53.09)
		var span:=minf(radius,maxf(.75,(bound-origin.x)/ray.x))
		fov=rad_to_deg(2.*atan(tan(deg_to_rad(fov*.5))*radius/span))
		radius=span
	camera.position=origin+radius*ray
	camera.position.y=maxf(.45,camera.position.y)
	camera.fov=clampf(fov,23,112)
	var eye_height:=height_m if walking else camera.position.y
	if height_panel.visible:
		if not walking and eye_height>10.01:high_range=true
		# 量程保持到切换机位，拖动过程中不改变滑块标尺。
		slider.set_block_signals(true)
		slider.max_value=210. if high_range and not walking else 10.
		slider.set_value_no_signal(eye_height)
		slider.set_block_signals(false)
		readout.text="视高  %.2f 米"%eye_height
	snowfall(camera.position)
	var message:=notice
	if walking:
		var entry:=Shops.action(0,Vector2(pose[0],pose[2]))
		if entry!="":message=entry+"   ·   切入生活模式"
		var at_bell:=near_bell()
		if is_instance_valid(ring_button):ring_button.visible=at_bell
		if at_bell:message="听雪亭   ·   按 F 拉铃祈愿"
		elif Vector2(origin.x,origin.z).distance_to(Vector2(-49,-49))<3.5:message="雪灯电玩城    ·    F 带大家进门"
		elif absf(origin.z+62.)<6.7 and absf(origin.x-38.5)<3.:
			message="桥下绿灯 · 可以通行" if north_green else "桥下红灯 · 等候过街"
		elif absf(origin.z-26.8)<5.88:
			message="请沿斑马线过街"
			for x in Cycle.CROSSINGS:
				if absf(origin.x-x)<2.7:
					message="行人绿灯 · 可以通行" if state.walk else "行人红灯 · 注意来车"
	elif selected=="斑马线":
		message="车行%s灯     行人%s"%[{"green":"绿","red":"红","amber":"黄"}[state.light],"绿灯 · 通行" if state.walk else "红灯 · 等候"]
	if Time.get_ticks_msec()<feedback_until:message=feedback
	status.visible=message!=""
	status.text=message

func raise_to(h:float)->void:
	if not walking:last_walk.clear()
	if h<=10. or walking:
		height_m=clampf(h,.48,10.)
	if walking:
		pose[1]=height_m
	elif pose[3]==0.:
		pose[1]=clampf(h,.48,210.)
	else:
		var flat:float=pose[3]*cos(deg_to_rad(pose[5]))
		var dy:float=clampf(h,.48,210.)-pose[1]
		pose[3]=maxf(.25,Vector2(flat,dy).length())
		pose[5]=rad_to_deg(atan2(dy,flat))
	sync_camera()

func walk_at(p:Vector2=Vector2.INF,dir:float=INF)->void:
	last_walk.clear()
	if not walking:back=pose.duplicate()
	overhead_return.clear()
	high_range=false
	var eye:=camera.position
	if not p.is_finite():
		p=Vector2(pose[0],pose[2]) if pose[3]>36. or selected=="俯瞰" and pose[3]>0. else Vector2(eye.x,eye.z)
	p=nav.nearest(p)
	walking=true
	notice=""
	pose=[p.x,height_m,p.y,0.,camera.rotation_degrees.y if is_inf(dir) else dir,clampf(pose[5],-20,8) if is_inf(dir) else 0.,69.]
	refresh()
	sync_camera()

func toggle_walk()->void:
	if not walking:
		if last_walk.is_empty():walk_at()
		else:restore_view(last_walk.duplicate(true))
		return
	var here:=snapshot()
	hold.clear()
	walking=false
	aim(back)
	last_walk=here
	refresh()

func visit_arcade()->void:
	get_tree().set_meta("visit_arcade",true)
	get_tree().change_scene_to_file("res://snow_street/life.tscn")

func near_bell()->bool:
	return Vector2(pose[0]-6.,pose[2]-58.).length()<2.6

func ring()->void:
	if not walking:aim([6,1.981,58.14,4.08,180,0,49])
	if near_bell():bell_time=0.

func on_north_crossing()->bool:
	return walking and pose[2]> -65.46 and pose[2]< -58.54

func _process(delta:float)->void:
	var dt:=minf(delta,.125)
	tick(dt)
	var yaw:=pressed([KEY_Q,KEY_LEFT])-pressed([KEY_E,KEY_RIGHT])
	var pitch:=pressed([KEY_PAGEDOWN])-pressed([KEY_PAGEUP])
	pose[4]+=yaw*dt*96.
	if pitch:pose[5]=clampf(pose[5]+pitch*dt*66.,-72.,89.)
	if walking:
		var motion:=Vector2(pressed([KEY_D])-pressed([KEY_A]),pressed([KEY_S,KEY_DOWN])-pressed([KEY_W,KEY_UP]))
		if motion.length_squared()>0:
			var unit:=motion.normalized().rotated(-deg_to_rad(pose[4]))
			var next:=nav.advance(Vector2(pose[0],pose[2]),unit*dt*(6.8 if hold.has(KEY_SHIFT) else 2.85))
			pose[0]=next.x
			if north_green or not Walk.entering_north_road(Vector2(pose[0],pose[2]),next):pose[2]=next.y
	if walking:press_tiles(Vector2(pose[0],pose[2]))
	flush_tiles(dt)
	var lift:=pressed([KEY_X])-pressed([KEY_Z])
	if lift:adjust(lift*dt*(8. if hold.has(KEY_SHIFT) else 2.1))
	else:sync_camera()

func pressed(keys:Array)->int:
	for k in keys:
		if hold.has(k):return 1
	return 0

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		dragging=false
		hold.clear()

func _unhandled_input(e:InputEvent)->void:
	if e is InputEventKey:
		var key:int=e.keycode if e.keycode!=KEY_NONE else e.physical_keycode
		if e.pressed and key==KEY_R and e.ctrl_pressed and not e.echo:
			restore_factory()
			return
		if not e.pressed:
			hold.erase(key)
			return
		if e.echo or e.ctrl_pressed or e.alt_pressed or e.meta_pressed:return
		hold[key]=true
		if key in [KEY_Q,KEY_E,KEY_LEFT,KEY_RIGHT,KEY_PAGEUP,KEY_PAGEDOWN]:last_walk.clear()
		if key in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_DOWN] and not walking:walk_at()
		match key:
			KEY_G:toggle_walk()
			KEY_TAB:toggle_overhead()
			KEY_Z,KEY_X:adjust((1. if key==KEY_X else -1.)*.1)
			KEY_1:preset(.8)
			KEY_2:preset(1.56)
			KEY_3:preset(4.5)
			KEY_M:toggle_tools()
			KEY_H:hud.visible=not hud.visible
			KEY_ENTER,KEY_KP_ENTER:
				var room:=Shops.nearby(Vector2(pose[0],pose[2]))
				if walking and Shops.interior(room):
					get_tree().set_meta("visit_shop",room)
					get_tree().change_scene_to_file("res://snow_street/life.tscn")
			KEY_F:
				if walking and Shops.nearby(Vector2(pose[0],pose[2]))==Shops.DINER:
					get_tree().set_meta("visit_shop",Shops.DINER)
					get_tree().change_scene_to_file("res://snow_street/life.tscn")
				elif walking and near_bell():ring()
				elif (walking and Vector2(pose[0],pose[2]).distance_to(Vector2(-49,-49))<3.5) or (not walking and selected=="街角小店"):visit_arcade()
			KEY_T:toggle_night()
			KEY_SPACE:toggle_pause()
			KEY_R,KEY_HOME:go_default()
			KEY_ESCAPE:
				if not hud.visible:hud.show()
				elif open_tools:toggle_tools()
				elif not overhead_return.is_empty():toggle_overhead()
				elif walking:toggle_walk()
				else:choose(selected)
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			dragging=e.pressed
			if e.double_click:
				var ray:=camera.project_ray_normal(e.position)
				if ray.y<-.02:
					var pt:=camera.position-ray*camera.position.y/ray.y
					if nav.allows(Vector2(pt.x,pt.z)):walk_at(Vector2(pt.x,pt.z))
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			last_walk.clear()
			var direction:=1. if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1.
			if e.shift_pressed:adjust(.25*direction)
			elif pose[3]>0:pose[3]=clampf(pose[3]*exp(-direction*.105),.74,224.)
			else:pose[6]=clampf(pose[6]*exp(-direction*.1),28,97)
	elif e is InputEventMouseMotion and dragging:
		dragging=e.button_mask&MOUSE_BUTTON_MASK_LEFT!=0
		if dragging:
			last_walk.clear()
			pose[4]-=e.relative.x*.217
			pose[5]=clampf(pose[5]+e.relative.y*.2,-65. if not pose[3] else -12.,89.)

func _input(e:InputEvent)->void:
	if e is InputEventKey and not e.pressed:hold.erase(e.keycode)
	if e is InputEventMouseButton and not e.pressed and e.button_index==MOUSE_BUTTON_LEFT:dragging=false

func preset(h:float)->void:
	# 俯看时先落回能走的地方，避免把低视角送进房屋内部。
	if not overhead_return.is_empty():toggle_overhead()
	if not walking and selected=="俯瞰":walk_at()
	raise_to(h)

func adjust(steps:float)->void:
	var eye:=height_m if walking else camera.position.y
	var speed:=maxf(1.,eye*.10)
	raise_to(eye+steps*speed)

func snapshot()->Dictionary:
	return {"place":selected,"pose":pose.duplicate(),"back":back.duplicate(),"walking":walking,
		"height":height_m,"animal":follow_id,"pair":pairing,"cross":crossing}

func restore_view(v:Dictionary)->void:
	hold.clear()
	dragging=false
	overhead_return.clear()
	selected=v.place
	walking=v.walking
	height_m=v.height
	back=v.back.duplicate()
	follow_id=v.animal
	pairing=v.pair
	crossing=v.cross
	aim(v.pose)
	refresh()

func toggle_overhead()->void:
	if not overhead_return.is_empty():
		restore_view(overhead_return.duplicate(true))
		return
	var here:=snapshot()
	var center:=Vector2(pose[0],pose[2])
	if selected=="小动物" and not walking:
		var actor:Dictionary=state.walkers[4+follow_id]
		center=Vector2(actor.x,actor.z)
	var angle:=camera.rotation_degrees.y
	choose("俯瞰")
	overhead_return=here
	aim([center.x,0.,center.y,32.,angle,79.,58.])
	refresh()

func valid_pose(v:Variant)->bool:
	if not v is Array or v.size()!=7:return false
	for x in v:
		if not (x is float or x is int) or not is_finite(x) or absf(x)>100000.:return false
	return v[3]>=0. and v[6]>=1. and v[6]<180.

func load_default()->void:
	var cfg:=ConfigFile.new()
	if not FileAccess.file_exists(camera_file) or cfg.load(camera_file)!=OK:return
	var v:Variant=cfg.get_value("camera","view",{})
	if not v is Dictionary or not v.has_all(["place","pose","back","walking","height","animal","pair","cross"]):return
	if not SHOTS.has(v.place) or not valid_pose(v.pose) or not v.back is Array:return
	if not v.walking is bool or not v.pair is bool or not v.height is float:return
	if not (v.height>=.48 and v.height<=10. and v.animal in range(6) and v.cross in range(4)):return
	if v.walking:
		var safe:=nav.restore_point(Vector2(v.pose[0],v.pose[2]))
		v.pose[0]=safe.x
		v.pose[2]=safe.y
	if v.walking and (not valid_pose(v.back) or not nav.allows(Vector2(v.pose[0],v.pose[2]))):return
	saved_view=v

func flash(text:String)->void:
	feedback=text
	feedback_until=Time.get_ticks_msec()+1900
	sync_camera()

func save_default()->void:
	var cfg:=ConfigFile.new()
	saved_view=snapshot()
	cfg.set_value("camera","view",saved_view)
	flash("默认视角已保存    ·    R 返回    Ctrl + R 恢复家门口" if cfg.save(camera_file)==OK else "默认视角仅本次有效")

func restore_factory()->void:
	saved_view={}
	var result:=ConfigFile.new().save(camera_file)
	go_default()
	flash("已恢复家门口的默认视角" if result==OK else "本次已恢复家门口视角")

func go_default()->void:
	hud.show()
	feedback_until=0
	if not saved_view.is_empty():
		restore_view(saved_view)
		return
	height_m=1.56
	choose("家门口")
	doorstep()

func doorstep()->void:
	walk_at(Vector2(10,22.94),180.)
	pose[5]=5.5
	pose[6]=60.
	sync_camera()

func toggle_pause()->void:
	paused=not paused
	refresh()

func toggle_night()->void:
	set_night(not night)
	refresh()

func change_phase(t:float)->void:
	clock=t
	tick(0.)
	sync_camera()

func crossing_view(i:int)->void:
	crossing=i
	aim([Cycle.CROSSINGS[i],1.88,26.8,10.54,-72,14,55])

func watch_traffic(bridge:bool)->void:
	change_phase(38.25 if bridge else 14.25)
	aim(CLOSE["桥与隧道"]["雪灯桥" if bridge else "松雪隧道"])

func rabbit_light()->void:
	aim([Cycle.CROSSINGS[crossing]+2.25,2.438,28.872,2.44,188,-5,45])

func pick(id:int)->void:
	pairing=id<0
	follow_id=follow_id%3+1 if pairing else id
	aim(SHOTS["小动物"] if pairing else [0,.59,0,2.63,10,8,49])

func next_stall()->void:
	var i:=stall%12
	var k:=floori(i*.5)
	aim([-44.5 if i%2 else -53.5,1.948,-31.5+7*k+(10 if k>=3 else 0),5.,-90 if i%2 else 90,6,57])
	notice="第 %d 摊   ·   %s"%[i+1,STALLS[i]]
	stall+=1

func style(bg:String)->StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=Color(bg)
	box.set_corner_radius_all(5)
	box.border_width_bottom=2
	box.border_color=Color("b57146") if bg=="ffdf99" else Color("543927a3")
	box.content_margin_left=10.
	box.content_margin_right=10.
	box.content_margin_top=8.
	box.content_margin_bottom=8.
	return box

func add_button(line:HBoxContainer,text:String,callback:Callable,on:=false)->Button:
	var b:=Button.new()
	b.text=text
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_color_override("font_color",Color("5f2930" if on else "ffefcf"))
	b.add_theme_color_override("font_hover_color",Color("fff6da"))
	b.add_theme_stylebox_override("normal",style("ffdf99" if on else "853345f7" if line==places else "17443ff0"))
	b.add_theme_stylebox_override("hover",style("b4463b"))
	b.add_theme_stylebox_override("pressed",style("672435"))
	b.pressed.connect(callback)
	line.add_child(b)
	return b

func _make_ui()->void:
	add_child(hud)
	var top:=HBoxContainer.new()
	hud.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left=22
	top.offset_right=-22
	top.offset_top=17
	var heading:=VBoxContainer.new()
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	heading.add_child(title)
	heading.add_child(tip)
	top.add_child(tools)
	tools.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var dock:=VBoxContainer.new()
	hud.add_child(dock)
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dock.offset_bottom=-17
	dock.grow_vertical=Control.GROW_DIRECTION_BEGIN
	dock.alignment=BoxContainer.ALIGNMENT_END
	dock.add_theme_constant_override("separation",7)
	for panel in [status,row,height_panel,places]:
		dock.add_child(panel)
		panel.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	for text in [title,tip,status,readout]:
		text.add_theme_font_size_override("font_size",23 if text==title else 15)
		text.add_theme_color_override("font_color",Color("fff1d1"))
		text.add_theme_color_override("font_shadow_color",Color("142432"))
		text.add_theme_constant_override("shadow_outline_size",4)
	status.add_theme_stylebox_override("normal",style("173b36ed"))
	readout.custom_minimum_size.x=148
	readout.add_theme_stylebox_override("normal",style("173b36ed"))
	height_panel.add_child(readout)
	add_button(height_panel,"－ 降低 Z",adjust.bind(-.25))
	slider.min_value=.48
	slider.max_value=10.
	slider.step=.01
	slider.custom_minimum_size=Vector2(240,38)
	slider.add_theme_stylebox_override("slider",style("173b36ef"))
	slider.add_theme_stylebox_override("grabber_area",style("eeb363"))
	slider.add_theme_stylebox_override("grabber_area_highlight",style("ffe6a8"))
	slider.tooltip_text="拖动调整镜头高度"
	slider.scrollable=false
	slider.focus_mode=Control.FOCUS_NONE
	slider.value_changed.connect(raise_to)
	height_panel.add_child(slider)
	add_button(height_panel,"＋ 升高 X",adjust.bind(.25))
	add_button(height_panel,"兔子视角 1",preset.bind(.8))
	add_button(height_panel,"平视 2",preset.bind(1.56))
	add_button(height_panel,"高处 3",preset.bind(4.5))
	height_panel.show()

func refresh()->void:
	ring_button=null
	for line in [places,tools,row]:
		for c in line.get_children():
			line.remove_child(c)
			c.queue_free()
	title.text="雪 灯 街 坊     ·     "+("自由步行" if walking else "北口" if selected=="街角小店" else selected)
	tip.text="WASD 步行    拖动转向    滚轮缩放    Shift + 滚轮升降"
	add_button(tools,"生活模式",func():get_tree().change_scene_to_file("res://snow_street/life.tscn"))
	add_button(tools,"回原镜头 G" if walking else "步行 G",toggle_walk,walking)
	add_button(tools,"返回 Tab" if not overhead_return.is_empty() else "俯看 Tab",toggle_overhead,not overhead_return.is_empty())
	add_button(tools,"默认 R",go_default).tooltip_text="返回默认位置和角度 · Ctrl + R 恢复最初的家门口"
	add_button(tools,"设为默认",save_default).tooltip_text="保存这个位置、朝向、缩放和高度，下次打开从这里开始"
	add_button(tools,"黄昏 T" if night else "入夜 T",toggle_night)
	add_button(tools,"继续" if paused else "暂停",toggle_pause)
	add_button(tools,"收起 M",toggle_tools)
	for place in SHOTS:add_button(places,"电玩城与小店" if place=="街角小店" else place,choose.bind(place),place==selected)
	if walking:
		ring_button=add_button(row,"拉铃祈愿 F",ring)
		ring_button.visible=near_bell()
		return
	if selected=="街角小店":add_button(row,"进电玩城 F",visit_arcade)
	if selected in CLOSE:
		for label in CLOSE[selected]:
			add_button(row,label,aim.bind(CLOSE[selected][label]))
	match selected:
		"小庭园":
			add_button(row,"门前步行",walk_at.bind(Vector2(6,48.25),180.))
			add_button(row,"拉铃祈愿",ring)
		"桥与隧道":
			add_button(row,"看车出洞",watch_traffic.bind(false))
			add_button(row,"看车过桥",watch_traffic.bind(true))
		"家门口":add_button(row,"出门步行",doorstep)
		"小动物":
			for i in Ledger.NEIGHBORS.size():add_button(row,Ledger.name_of(Ledger.NEIGHBORS[i]),pick.bind(i))
			add_button(row,"结伴采买",pick.bind(-1))
			for i in 3:add_button(row,["正面","侧面","背面"][i],func():pose[4]=float(i*90))
		"商店街","灯笼广场":add_button(row,"挑下一摊",next_stall)
		"斑马线":
			for i in 4:add_button(row,["市场南口","照相馆","家门前","奶茶店"][i],crossing_view.bind(i))
			add_button(row,"小兔行人灯",rabbit_light)
			add_button(row,"看车灯",func():aim([Cycle.CROSSINGS[crossing]+2.55,4.23,26.8,2.93,-97,-8,42]))
			add_button(row,"行人通行",change_phase.bind(4.12))
			add_button(row,"车辆通行",change_phase.bind(11.65))
			add_button(row,"看黄灯",change_phase.bind(21.15))
