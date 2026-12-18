extends "res://mill_hills/town.gd"
## 独立的山镇试走入口，始终在同一个外景中。
const Party = preload("res://mill_hills/party.gd")
const PanelMap = preload("res://mill_hills/compass.gd")
const STAGES := ["地基与木料","搭架铺瓦","封顶装窗","挂牌使用"]
const MARKS := ["街坊原牌","麦穗牌","小花牌"]
const START := Vector2(119,31.25)
const SITE := Vector2(48.65,86.25)
const SPOTS := [START,Vector2(119,39),Vector2(120.4,98),Vector2(48.6,99.5),SITE,Vector2(50.5,62.3),Vector2(137,81.4)]
var pos:=START
var view:=Camera3D.new()
var sun:=DirectionalLight3D.new()
var sky:=Environment.new()
var party:=Party.new()
var yaw:=0.
var pitch:=deg_to_rad(39.)
var zoom:=16.
var minutes:=540.
var overview:=false
var map_open:=false
var rotating:=false
var look:=Vector3.ZERO
var focus:=""
var fader:=0.
var nearby:=""
var info:=Label.new()
var prompt:=Label.new()
var guide:=Label.new()
var hud:=CanvasLayer.new()
var minimap:=PanelMap.new()
var _clock_tick:=-1
var _fade_keys:={}
var _target:=Vector3.ZERO
var _target_yaw:=0.
var _shot_yaw:=0.

func _ready() -> void:
	build_town()
	add_child(sun)
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=68.
	sun.shadow_normal_bias=.7
	var world:=WorldEnvironment.new()
	world.environment=sky
	add_child(world)
	sky.background_mode=Environment.BG_COLOR
	sky.background_color=Color("badbe2")
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color=Color("e6eaff")
	add_child(party)
	party.build(true)
	add_child(view)
	view.projection=Camera3D.PROJECTION_ORTHOGONAL
	view.far=660.
	view.current=true
	get_viewport().msaa_3d=Viewport.MSAA_2X
	get_viewport().msaa_2d=Viewport.MSAA_DISABLED
	add_child(hud)
	_label(info,Vector2(22,20),Vector2(540,43),21)
	_label(guide,Vector2(22,735),Vector2(1236,43),17)
	_label(prompt,Vector2(238,655),Vector2(804,44),19)
	hud.add_child(minimap)
	minimap.town=self
	_map_size()
	reset_at(START)
	_process(0.)

func _label(lbl:Label,p:Vector2,s:Vector2,font_size:int) -> void:
	hud.add_child(lbl)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("153e3ce3")
	style.set_corner_radius_all(12)
	style.content_margin_left=13
	style.content_margin_right=13
	lbl.add_theme_stylebox_override("normal",style)
	lbl.add_theme_color_override("font_color",Color("fff3d4"))
	lbl.add_theme_font_size_override("font_size",font_size)
	lbl.position=p
	lbl.size=s
	lbl.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	lbl.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _map_size() -> void:
	minimap.position=Vector2(196,32) if map_open else Vector2(1030,20)
	minimap.size=Vector2(888,686) if map_open else Vector2(225,178)
	minimap.queue_redraw()

func reset_at(p:Vector2) -> void:
	if not walkable(p):return
	pos=p
	focus=""
	fader=0.
	yaw=0.
	pitch=deg_to_rad(39.)
	zoom=16.
	overview=false
	map_open=false
	_map_size()
	party.place(self,p)
	look=xyz(p,1.)
	_shot_yaw=yaw

func _nearest() -> String:
	if pos.distance_to(SITE)<2.6:return "site"
	var closest:=2.35
	var result:=""
	for h in houses:
		var d:=pos.distance_to(h.stop)
		if d<closest and (pos-h.door).dot(h.stop-h.door)>0.:
			closest=d
			result=h.id
	return result

func interact() -> void:
	if map_open or overview:return
	if not focus.is_empty():
		if focus=="site":
			build_site(phase,(sign_choice+1)%3)
		else:focus=""
		return
	var id:=_nearest()
	if id.is_empty():return
	focus=id
	if id=="site":
		_target=xyz(Vector2(50.6,86.25),1.42)
		_target_yaw=-PI*.5
	else:
		_target=xyz(sites[id].door,1.55)
		_target_yaw=-deg_to_rad(sites[id].angle)
	_shot_yaw=yaw

func _input(event:InputEvent) -> void:
	if not is_node_ready():return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_F2:hud.visible=not hud.visible
		if event.keycode==KEY_ESCAPE:
			if map_open:
				map_open=false
				_map_size()
			elif focus!="":focus=""
			else:overview=false
			return
		if event.keycode==KEY_TAB and focus=="":
			map_open=not map_open
			hud.visible=true
			_map_size()
			return
		if map_open:return
		if event.keycode==KEY_E:interact()
		elif event.keycode==KEY_G:build_site((phase+1)%4,sign_choice)
		elif event.keycode==KEY_R:build_site(0,0)
		elif focus=="":
			match event.keycode:
				KEY_V:overview=not overview
				KEY_HOME:
					yaw=0.
					pitch=deg_to_rad(39.)
					zoom=14.
				KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7:
					reset_at(SPOTS[event.keycode-KEY_1])
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:rotating=event.pressed
		if not event.pressed or map_open or focus!="":return
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:zoom=maxf(6.5,zoom-1.4)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:zoom=minf(38.,zoom+1.4)
	if event is InputEventMouseMotion and rotating and not map_open and not overview and focus=="":
		yaw-=event.relative.x*.007
		pitch=clampf(pitch+event.relative.y*.005,.36,1.33)

func _process(dt:float) -> void:
	var running:=Input.is_key_pressed(KEY_SHIFT)
	var m:=Vector2.ZERO
	if not map_open and focus=="" and fader<.03 and not overview:
		m=Vector2(float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))-float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
		minutes=fposmod(minutes+dt,1440.)
		pos=move_step(pos,m.limit_length().rotated(-yaw)*minf(dt,.1)*(6.5 if running else 3.5))
	nearby=_nearest() if m==Vector2.ZERO else ""
	fader=move_toward(fader,0. if focus=="" else 1.,dt*2.2)
	if fader==0.:_shot_yaw=yaw
	if not map_open:wheel.rotate_x(-dt*.69)
	_lighting()
	_camera(dt)
	party.sync(self,pos,dt,running,view.rotation.y,-view.rotation.x,sun.global_basis.z)
	_shade()
	_refresh_ui()

func _lighting() -> void:
	if int(minutes)==_clock_tick:return
	_clock_tick=int(minutes)
	var day:=smoothstep(-.11,.25,sin((minutes-360.)*TAU/1440.))
	sun.rotation=Vector3(-.82,1.1-(minutes-540.)*.002,0)
	sun.light_energy=.16+day*.75
	sun.light_color=Color("ffecd2")
	sky.ambient_light_energy=.27+.49*day
	sky.background_color=Color("314568").lerp(Color("bfdfed"),day)

func _camera(dt:float) -> void:
	var t:=smoothstep(0.,1.,fader)
	var angle:=lerp_angle(_shot_yaw,_target_yaw,t)
	var tilt:=lerpf(pitch,.27,t)
	var aim:=xyz(pos,1.0).lerp(_target,t)
	if overview:
		aim=Vector3(width*.5,4,depth*.5)
		angle=0.
		tilt=1.48
	look=aim if overview or dt<=0. or look.distance_to(aim)>28. else look.lerp(aim,1.-exp(-dt*16.))
	view.size=226. if overview else lerpf(zoom,7.8,t)
	view.position=look+Vector3(sin(angle)*cos(tilt),sin(tilt),cos(angle)*cos(tilt))*(310. if overview else 54.)
	view.look_at(look,Vector3.UP)

func _shade() -> void:
	var ray:=view.global_basis.z*50.
	var screen:=get_viewport().get_visible_rect().size
	var frame:=Rect2(view.unproject_position(party.leader),Vector2.ZERO)
	for p in party.soles:frame=frame.expand(view.unproject_position(p))
	frame=frame.grow_individual(1100./view.size,1750./view.size,1100./view.size,500./view.size)
	if fader>.02:frame=frame.expand(view.unproject_position(_target)).grow(230./view.size)
	var middle:=frame.get_center()/screen
	var radius:=frame.size/screen*(.85 if fader>.1 else .68)
	for obj in occluders:
		var mesh:MeshInstance3D=obj.mesh
		var hide:=false
		if not overview and String(mesh.name)!="Lot_"+focus:
			var bounds:AABB=obj.box
			for p in party.soles:
				var head:=p+Vector3.UP*.84
				if bounds.intersects_segment(head,head+ray)!=null:
					hide=true
					break
		if not hide and not _fade_keys.has(mesh):continue
		if hide:_fade_keys[mesh]=true
		else:_fade_keys.erase(mesh)
		mesh.set_instance_shader_parameter("window_rect",Vector4(middle.x,middle.y,radius.x,radius.y) if hide else Vector4.ZERO)
		mesh.set_instance_shader_parameter("window_dir",view.global_basis.z)
		if obj.label:obj.label.visible=not hide

func _refresh_ui() -> void:
	info.visible=not map_open and not overview
	info.text="磨坊镇   %02d:%02d     山城试走    ·    库房 %s"%[int(minutes/60),int(minutes)%60,STAGES[phase]]
	prompt.visible=not map_open and not overview and (nearby!="" or focus!="")
	prompt.position=Vector2(238,74) if focus!="" else Vector2(238,656)
	if focus=="site":prompt.text="E 选认领牌 · "+MARKS[sign_choice]+"     G 换阶段     R 回到放样     Esc 返回"
	elif focus!="":prompt.text=sites[focus].name+"   ·   外景近看      E 或 Esc 返回"
	elif nearby=="site":prompt.text="E 观察后院扩建 · 选认领牌"
	elif nearby!="":prompt.text="E 近看  "+sites[nearby].name
	guide.text="WASD 走  Shift 跑     右拖转镜  滚轮缩放     Tab 地图    V 鸟瞰    Home 复位    1–7 试走点    G 工程    R 重置工程"
	guide.visible=not overview
	if map_open:guide.text="地图暂停    ·    Tab 或 Esc 回到原处     1 家   2 花阶   3 糖窗巷   4 拱门   5 扩建处   6 水磨坊   7 喷泉路口"
	minimap.visible=not overview and (map_open or fader<.1)
	if minimap.visible:minimap.queue_redraw()
