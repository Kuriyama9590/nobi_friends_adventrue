extends Node3D

## 独立外景试样，保留原来镇图的两处建筑，不加载剧情与存档。
const House=preload("res://mill_3d/house.gd")
const Meadow=preload("res://mill_3d/meadow.gd")
const Wheel=preload("res://mill_3d/wheel.gd")
const River=preload("res://mill_3d/river.gd")
const Friends=preload("res://mill_3d/friends.gd")
var friends:=Friends.new()
var wheel:Wheel
var drive_on:=true
var mill:=true
var view:=Camera3D.new()
var _sun:=DirectionalLight3D.new()
var _set:Node3D
var _hint:=Label.new()
var _yaw:=0.
var _tilt:=0.
var _point:=Vector3.ZERO
var _follow:=false
var _dusk:=false


func _ready() -> void:
	get_viewport().msaa_2d=Viewport.MSAA_DISABLED
	get_viewport().msaa_3d=Viewport.MSAA_4X
	var sky:=WorldEnvironment.new()
	sky.environment=Environment.new()
	sky.environment.background_mode=Environment.BG_COLOR
	sky.environment.background_color=Color("b7dcdf")
	sky.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color=Color("e0ebff")
	sky.environment.ambient_light_energy=.55
	add_child(sky)
	_sun.light_color=Color("ffefd6")
	_sun.light_energy=1.29
	_sun.shadow_enabled=true
	_sun.shadow_blur=1.6
	_sun.shadow_bias=.032
	_sun.shadow_normal_bias=.78
	_sun.directional_shadow_max_distance=75.
	add_child(_sun)
	_sun.position=Vector3(7,9,4.5)
	_sun.look_at(Vector3.ZERO)
	view.projection=Camera3D.PROJECTION_ORTHOGONAL
	view.far=105.
	add_child(view)
	view.current=true
	add_child(friends)
	var canvas:=CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(_hint)
	var font:=SystemFont.new()
	font.font_names=["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"]
	_hint.add_theme_font_override("font",font)
	_hint.add_theme_font_size_override("font_size",18)
	_hint.add_theme_color_override("font_color",Color("fff7e3"))
	_hint.add_theme_color_override("font_outline_color",Color("331d21bd"))
	_hint.add_theme_constant_override("outline_size",6)
	_hint.position=Vector2(23,751)
	show_house(true)


func show_house(is_mill:bool) -> void:
	if _set:
		remove_child(_set)
		_set.queue_free()
	_set=Node3D.new()
	add_child(_set)
	mill=is_mill
	drive_on=true
	var land:=Meadow.new()
	_set.add_child(land)
	land.build(mill)
	var house:=House.new()
	_set.add_child(house)
	house.build(mill)
	wheel=null
	if mill:
		var water:=River.new()
		_set.add_child(water)
		water.build()
		wheel=Wheel.new()
		_set.add_child(wheel)
		wheel.build()
	friends.build(mill)
	_home()
	_update_hint()


func _home() -> void:
	if mill: pose(28,28,16.5,Vector3(1.,3.38,.97))
	else: pose(21,28,13.96,Vector3(0,3.58,.77))


func _update_hint() -> void:
	var action:="    空格 "+("停轮" if drive_on else "开轮") if mill else ""
	_hint.text="Tab "+("织工家" if mill else "水磨坊")+"    WASD 走动    Shift 跑    右键拖动 转视角    滚轮 缩放    1 全景    2 "+("水轮" if mill else "烟囱")+"    3 跟随"+action+"    F 人物光影    L 斜阳    F2 隐藏"


func pose(yaw_deg:float,pitch_deg:float,size_m:float,target:Vector3) -> void:
	_follow=false
	_yaw=deg_to_rad(yaw_deg)
	_tilt=deg_to_rad(pitch_deg)
	view.size=size_m
	_point=target
	_aim()


func _aim() -> void:
	var direction:=Vector3(sin(_yaw)*cos(_tilt),sin(_tilt),cos(_yaw)*cos(_tilt))
	view.position=_point+direction*42.
	view.look_at(_point)
	friends.face_view(_yaw,_tilt,_sun.position)


func clean(hide_hint:bool) -> void:
	_hint.visible=not hide_hint


func _input(event:InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB: show_house(not mill)
			KEY_F2: clean(_hint.visible)
			KEY_F: friends.blend(not friends.lit)
			KEY_L: sunset(not _dusk)
			KEY_1,KEY_HOME,KEY_ESCAPE: _home()
			KEY_2:
				if mill: pose(57,22,7.8,Vector3(8.03,1.46,2.))
				else: pose(38,29,6.2,Vector3(2.82,7.,-.61))
			KEY_3:
				pose(18,23,6.8,friends.leader+Vector3.UP*.75)
				_follow=true
			KEY_SPACE:
				if mill:
					drive_on=not drive_on
					_update_hint()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP: view.size=maxf(view.size/1.12,4.)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN: view.size=minf(view.size*1.12,19.)
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
		_yaw-=event.relative.x*.006
		_tilt=clampf(_tilt+event.relative.y*.004,.29,1.26)
		_aim()


func sunset(enabled:bool) -> void:
	_dusk=enabled
	_sun.position=Vector3(-8,7,-3.5) if enabled else Vector3(7,9,4.5)
	_sun.light_color=Color("ffbe7d") if enabled else Color("ffefd6")
	_sun.light_energy=1.97 if enabled else 1.29
	_sun.look_at(Vector3.ZERO)
	_aim()


func _down(a:Key,b:Key) -> float:
	return float(Input.is_key_pressed(a) or Input.is_key_pressed(b))


func _process(dt:float) -> void:
	var motion:=Vector2(_down(KEY_D,KEY_RIGHT)-_down(KEY_A,KEY_LEFT),_down(KEY_S,KEY_DOWN)-_down(KEY_W,KEY_UP))
	friends.advance(dt,motion.rotated(-_yaw),Input.is_key_pressed(KEY_SHIFT),_yaw)
	if wheel: wheel.advance(dt,drive_on)
	if _follow:
		_point=_point.lerp(friends.leader+Vector3.UP*.75,1.-exp(-dt*8.))
		_aim()
