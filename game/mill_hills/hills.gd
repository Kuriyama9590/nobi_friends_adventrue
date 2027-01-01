extends "res://mill_hills/town.gd"
## 独立的山镇试走入口，始终在同一个外景中。
const Party = preload("res://mill_hills/party.gd")
const PanelMap = preload("res://mill_hills/compass.gd")
const STAGES := ["地基与木料","搭架铺瓦","封顶装窗","挂牌使用"]
const MARKS := ["钥匙牌","麦穗牌","小花牌"]
const START := Vector2(119,31.25)
const SITE := Vector2(48.65,86.25)
const MILL_BANK := Vector2(63.1,56.6)
const CLOCK_HILL := Vector2(43.833,22.3924)
const SHOP_ROW := Vector2(110.,97.5)
const SPOTS := [START,Vector2(119,39),Vector2(120.4,98),Vector2(48.6,99.5),SITE,Vector2(50.5,62.3),Vector2(137,81.4),MILL_BANK,CLOCK_HILL]
var scenic_offset:=Vector3.ZERO
const STAMPS := {"05":"麦穗","L01":"草莓","L02":"小火车","03":"风车","01":"水轮"}
const HOMECOMING_TEXT := "五枚印章都带回家了"
var visited := {}
var homecoming := false
var stamp_notice := ""
var show_keys := false
var pos:=START
var view:=Camera3D.new()
var sun:=DirectionalLight3D.new()
var sky:=Environment.new()
var horizon:=ShaderMaterial.new()
var party:=Party.new()
var life:=preload("res://mill_hills/wildlife.gd").new()
var _grass_trail:=PackedVector2Array()
const CameraWall=preload("res://mill_hills/camera_wall.gd")
const STREET_TILT:=.20
const STREET_REACH:=6.2
# 跟拍自动抬高不超过 22 度。更大的手调俯角仍按玩家输入。
const WALL_STEEP:=.38
var street_view:=true
var street_pitch:=STREET_TILT
var street_reach:=STREET_REACH
var _walls:Array[Dictionary]=[]
var _lift:=0.
var _lens:=0.
var _tail:=0.
# 最近一栋遮挡楼的开窗进度。
var _through:=0.
var _through_wall:MeshInstance3D
var yaw:=0.
var pitch:=deg_to_rad(39.)
var zoom:=16.
var water_time:=0.
var minutes:=540.
var overview:=false
var map_open:=false
var rotating:=false
var look:=Vector3.ZERO
var focus:=""
var fader:=0.
const Warm=preload("res://snow_street/ui/warm_ui.gd")
var info:=Label.new()
var prompt:=Label.new()
var guide:=Label.new()
var hud:=CanvasLayer.new()
var minimap:=PanelMap.new()
var book:=preload("res://mill_hills/stamp_book.gd").new()
var _book_state := []
var lamps: Array[OmniLight3D]=[]
var _quay_lights:ShaderMaterial
var pool_light:=OmniLight3D.new()
var _clock_tick:=-1
var _fade_keys:={}
var _target:=Vector3.ZERO
var _target_yaw:=0.
var _shot_yaw:=0.
# 试走点在原路面上，朝向由景物和停靠点共同确定。
const SCENERY:=[
	# 站位、看点、视野高度、偏航修正、俯角
	[Vector2(119,36),Vector2(124,46),17.,.64,.49],
	[Vector2(127,46),Vector2(127,47),10.,-.65,.49],
	[Vector2(127,52),Vector2(127,46),10.,0.,.49],
	[Vector2(108,54),Vector2(104,50.5),12.,0.,.49],
	[Vector2(83.6,83.1),Vector2(83.6,81),12.,0.,1.23],
	[Vector2(27,126),Vector2(27,120),17.,0.,.57],
	[Vector2(25,192),Vector2(25,201),17.,.81,.61],
	[Vector2(49,189),Vector2(50,194),12.,-.51,.62],
	[Vector2(174,136.8),Vector2(177,132),13.6,1.73,.49],
	[Vector2(224,134),Vector2(224,119),16.3,-.34,.54],
	[Vector2(128,120),Vector2(128,113),18.,0.,.63],
	[Vector2(225,184),Vector2(230,183),14.,.64,.61]]
# 与 F3 的十二站分开，F4 在田埂和牧场两处实地近看，走动就回跟随。
const FIELD_PATH:=Vector2(89,198)
const FOLD_PATH:=Vector2(25,201.4)
var _next_flock:=false
# 站在原有草地和步道上，依次看独松、花树、绿树和林边。
const GROVES:=[
	[Vector2(152,41),Vector2(157,41),3.21],
	[Vector2(109,53),Vector2(107,48),2.52],
	[Vector2(97.3,49.35),Vector2(102,47),3.16],
	[Vector2(50,187),Vector2(54.35,183.61),3.25]]
var _grove_index:=-1
const MEADOWS:=[
	# 站位、花簇、花心高度、俯角。黄花俯看杯口，花穗平看保留羊群。
	[Vector2(59.6,185.7),Vector2(57.14,183.06),.25,.32],
	[Vector2(136,46),Vector2(136.38,42.65),.28,.46],
	[Vector2(29.5,205),Vector2(25.9,205.48),.32,.26]]
var _meadow_index:=-1
# 合并验收路线。站位、看点、离地高度、俯角、画幅、站名，均沿用现有地点。
const LIFE_STOPS:=[
	[Vector2(21.5,203.5),Vector2(18.36,202.06),.82,.157,2.18,"小羊的铃铛"],
	[Vector2(107,46.4),Vector2(107,43),.585,.44,1.18,"花丛停蝶"],
	[Vector2(104,54.5),Vector2(104,51.78),2.53,.28,2.53,"藤架下"],
	[Vector2(82.5,31.5),Vector2(81.6,27.4),.33,.43,2.54,"菜园"],
	[Vector2(108.5,62),Vector2(115.72,62),.11,.54,3.47,"睡莲"],
	[Vector2(113.5,55),Vector2(118.6,57.8),.15,.34,3.38,"鸭妈妈和宝宝"],
	[Vector2(149,64.8),Vector2(143.2,63.8),.065,.7,1.23,"水面游鱼"],
	[Vector2(143,48.65),Vector2(142.65,44.76),.37,.24,2.34,"草地上的山雀"],
	[Vector2(57,165.66),Vector2(56.86,161.9),.31,.258,1.99,"母鸡带小鸡"],
	[Vector2(74,186.5),Vector2(74.48,182),.46,.17,2.27,"牧羊人家的猫狗"]]
var _life_index:=-1
var _life_view:=false
# 特写独立保存俯角和画幅，结束后斜俯视不会沿用花丛的微距。
var _nature_frame:=Vector2.ZERO
var _scenery_index:=-1
var _tour_index:=-1
var _tour_lot:MeshInstance3D

func _ready() -> void:
	build_town()
	_walls=CameraWall.prepare(occluders,sites)
	life.build(self)
	var bakery:=xyz(sites["05"].door,1.89)+Vector3.BACK*.84
	var boat:MeshInstance3D=get_node("OldBoat")
	var lanterns:ShaderMaterial=boat.material_override.duplicate()
	boat.material_override=lanterns
	get_node("QuayLamp").material_override=lanterns
	_quay_lights=lanterns
	for p:Vector3 in [bakery-Vector3.RIGHT*1.26,bakery+Vector3.RIGHT*1.26,
			Quay.LAMP+Vector3.UP*2.51,boat.to_global(Quay.Craft.LANTERN)]:
		var lamp:=OmniLight3D.new()
		lamp.position=p
		lamp.light_color=Color("ffbb68")
		lamp.omni_range=4.25
		lamp.omni_attenuation=1.15
		lamps.append(lamp)
		add_child(lamp)
	pool_light.position=basin.position+Vector3.UP*1.92
	pool_light.light_color=Color("8df3ec")
	pool_light.omni_range=5.37
	pool_light.omni_attenuation=1.26
	add_child(pool_light)
	add_child(sun)
	sun.light_color=Color("ffecd2")
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=68.
	sun.shadow_normal_bias=.7
	var world:=WorldEnvironment.new()
	world.environment=sky
	add_child(world)
	sky.sky=Sky.new()
	horizon.shader=preload("res://mill_hills/horizon.gdshader")
	sky.sky.sky_material=horizon
	sky.background_mode=Environment.BG_SKY
	sky.fog_sky_affect=0.
	sky.fog_density=.00265
	sky.fog_light_energy=.88
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	add_child(party)
	party.build(true)
	add_child(view)
	view.projection=Camera3D.PROJECTION_ORTHOGONAL
	view.far=660.
	view.current=true
	get_viewport().msaa_3d=Viewport.MSAA_2X
	get_viewport().msaa_2d=Viewport.MSAA_DISABLED
	add_child(hud)
	_label(info,Vector2(24,22),Vector2(278,82),20)
	_label(guide,Vector2(24,729),Vector2(176,48),18)
	_label(prompt,Vector2(238,655),Vector2(804,52),22)
	hud.add_child(minimap)
	minimap.town=self
	minimap.clip_contents=true
	hud.add_child(book)
	book.town=self
	reset_at(START)
	_process(0.)

func _label(lbl:Label,p:Vector2,s:Vector2,font_size:int) -> void:
	hud.add_child(lbl)
	var action:=lbl==prompt
	var tint:=Warm.GOLD_SOFT if action else Warm.PAPER_CLEAR if lbl==info else Color(Warm.PINE_DEEP,.94)
	var edge:=Warm.GOLD if action else Warm.BORDER if lbl==info else Warm.MINT_EDGE
	lbl.add_theme_stylebox_override("normal",Warm.make_box(tint,edge,24,2,18,7,.11))
	lbl.add_theme_font_override("font",Warm.ROUND if lbl==guide else Warm.MARKER)
	lbl.add_theme_color_override("font_color",Warm.INK if action else Warm.PINE_DEEP if lbl==info else Warm.PAPER)
	lbl.add_theme_font_size_override("font_size",font_size)
	lbl.mouse_filter=Control.MOUSE_FILTER_IGNORE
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
	_grass_trail.clear()
	_life_view=false
	_tour_lot=null
	_nature_frame=Vector2.ZERO
	pos=p
	focus=""
	stamp_notice=""
	fader=0.
	yaw=0.
	street_pitch=STREET_TILT
	street_reach=STREET_REACH
	_lift=0.
	_lens=0.
	_through=0.
	_through_wall=null
	_tail=0.
	pitch=deg_to_rad(39.)
	zoom=16.
	scenic_offset=Vector3.ZERO
	if p==SHOP_ROW:
		pitch=.38
		zoom=20.6
		scenic_offset=Vector3(0,1.14,-3.8)
	elif p==SPOTS[6]:
		yaw=-.76
	elif p==MILL_BANK:
		yaw=1.24
		pitch=.38
		zoom=13.
		scenic_offset=Vector3(-3.2,1.52,-1.6)
	elif p==CLOCK_HILL:
		yaw=-.26
		pitch=.365
		zoom=23.6
		scenic_offset=Vector3(-1.4,5.86,-4.09)
	elif p==SPOTS[5]:
		yaw=.71
		pitch=.43
		zoom=19.6
		scenic_offset=Vector3(1.78,2.92,-5.38)
	overview=false
	map_open=false
	_map_size()
	party.place(self,p,yaw)
	look=xyz(p,1.)+scenic_offset

func _visit_farm() -> void:
	if _next_flock:
		_nature_stop([FOLD_PATH,Vector2(18,202),.89],.247,3.55)
	else:
		_nature_stop([FIELD_PATH,Vector2(98,188),.83],.242,6.1)
	_next_flock=not _next_flock

func _visit_scenery() -> void:
	_scenery_index=(_scenery_index+1)%SCENERY.size()
	var entry:Array=SCENERY[_scenery_index]
	var at:Vector2=entry[0]
	var target:Vector2=entry[1]
	reset_at(at)
	var offset:=xyz(target)-xyz(at)
	yaw=atan2(-offset.x,-offset.z)+entry[3]
	pitch=entry[4]
	zoom=entry[2]
	scenic_offset=offset*.57+Vector3.UP*.72
	look=xyz(at,1.)+scenic_offset
	party.place(self,at,yaw)

func _visit_grove() -> void:
	_grove_index=(_grove_index+1)%GROVES.size()
	var stop:Array=GROVES[_grove_index]
	_nature_stop(stop,.054,stop[2]*2.48)

func _visit_meadow() -> void:
	_meadow_index=(_meadow_index+1)%MEADOWS.size()
	var stop:Array=MEADOWS[_meadow_index]
	_nature_stop(stop,stop[3],1.15)

func _visit_life(step:int) -> void:
	var index:=posmod(_life_index+step,LIFE_STOPS.size())
	if _life_index<0 and step<0:index=LIFE_STOPS.size()-1
	var stop:Array=LIFE_STOPS[index]
	if not walkable(stop[0]):return
	_nature_stop(stop,stop[3],stop[4])
	_life_index=index
	_life_view=true
	look=_life_target()
	if index in [5,6]:
		# 入镜先看侧脸，此后只平移镜头，避免跟着每次摆尾来回转动。
		var subject:Node3D=life.lake.ducks[0] if index==5 else life.lake.fish[3]
		var front:=subject.basis.x
		yaw=atan2(front.x,front.z)+(-.67 if index==5 else -.87)

# 水上的主角会游出固定构图。跟随母鸭一家和红锦鲤，岸上队伍仍留在原站位。
func _life_target() -> Vector3:
	var stop:Array=LIFE_STOPS[_life_index]
	var center:=Vector3.ZERO
	if _life_index==5:
		var ducks=life.lake.ducks
		center=ducks[0].position*.45+ducks[1].position*.2+ducks[2].position*.35
	elif _life_index==6:
		center=life.lake.fish[3].position
	else:
		return xyz(stop[1],stop[2])
	return center+Vector3.UP*stop[2]

func _nature_stop(stop:Array,tilt:float,span:float) -> void:
	var at:Vector2=stop[0]
	if not walkable(at):return
	reset_at(at)
	var target:Vector2=stop[1]
	yaw=atan2(at.x-target.x,at.y-target.y)
	_nature_frame=Vector2(tilt,span)
	look=xyz(target,stop[2])
	scenic_offset=look-xyz(at,1.)
	party.place(self,at,yaw)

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

# 试样巡览按住宅、近看店铺、重点建筑排序。从原门前出发，退镜和走动沿用街景控制。
func _tour(step:int) -> void:
	var ids:=Design.RECORDS.keys()
	_tour_index=posmod(_tour_index+step,ids.size()) if _tour_index>=0 else (0 if step>0 else ids.size()-1)
	var h:Dictionary=sites[ids[_tour_index]]
	reset_at(h.stop)
	var width:float=h.size.x
	_tour_lot=get_node("Lot_"+h.id)
	var height:float=_tour_lot.get_aabb().end.y-ground_y(h.door)
	var normal:=Basis(Vector3.UP,-deg_to_rad(h.angle))
	yaw=-deg_to_rad(h.angle)+.36
	pitch=.335
	zoom=maxf(width*.931+h.size.y*.49,height*1.27+h.size.y*.394)
	scenic_offset=-normal.z*(1.65+h.size.y*.39)+Vector3.UP*(height*.392-1.)
	look=xyz(pos,1.)+scenic_offset
	party.place(self,pos,yaw)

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
	stamp_notice=""
	if id=="site":
		_target=xyz(Vector2(50.6,86.25),1.42)
		_target_yaw=-PI*.5
	else:
		_target=xyz(sites[id].door,1.55)
		_target_yaw=-deg_to_rad(sites[id].angle)
	_shot_yaw=yaw

func destination() -> String:
	for id in STAMPS:
		if not visited.has(id):return id
	return "" if homecoming else "05"

func stop_name(id:String) -> String:
	return "公会" if id=="03" else sites[id].name

func _stamp() -> void:
	if not STAMPS.has(focus) or not stamp_notice.is_empty():return
	if not visited.has(focus):
		visited[focus]=true
		stamp_notice="盖上了「%s」  %d / %d" % [STAMPS[focus],visited.size(),STAMPS.size()]
	if focus=="05" and visited.size()==STAMPS.size() and not homecoming:
		homecoming=true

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
			overview=false
			map_open=not map_open
			hud.visible=true
			_map_size()
			return
		if map_open:return
		if event.keycode==KEY_H:show_keys=not show_keys
		if event.keycode==KEY_T:
			minutes=1200. if minutes>=360. and minutes<1080. else 540.
			_lighting()
		if event.keycode==KEY_E:interact()
		elif event.keycode==KEY_G:build_site((phase+1)%4,sign_choice)
		elif event.keycode==KEY_R:build_site(0,0)
		elif focus=="":
			match event.keycode:
				KEY_V:overview=not overview
				KEY_C:
					street_view=not street_view
					scenic_offset=Vector3.ZERO
					overview=false
				KEY_F3:_visit_scenery()
				KEY_F4:_visit_farm()
				KEY_B:_visit_grove()
				KEY_N:_visit_meadow()
				KEY_J:_visit_life(-1 if event.shift_pressed else 1)
				KEY_PAGEDOWN:_tour(1)
				KEY_PAGEUP:_tour(-1)
				KEY_0:reset_at(SHOP_ROW)
				KEY_HOME:
					scenic_offset=Vector3.ZERO
					yaw=0.
					pitch=deg_to_rad(39.)
					street_pitch=STREET_TILT
					street_reach=STREET_REACH
					zoom=14.
				KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9:
					reset_at(SPOTS[event.keycode-KEY_1])
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:rotating=event.pressed
		if not event.pressed or map_open or focus!="":return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			scenic_offset=Vector3.ZERO
			var step:=1. if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1.
			if street_view:street_reach=clampf(street_reach+step*.78,4.,15.)
			else:zoom=clampf(zoom+step*1.4,6.5,38.)
	if event is InputEventMouseMotion and rotating and not map_open and not overview and focus=="":
		scenic_offset=Vector3.ZERO
		yaw-=event.relative.x*.007
		if street_view:street_pitch=clampf(street_pitch+event.relative.y*.005,.045,1.33)
		else:pitch=clampf(pitch+event.relative.y*.005,.36,1.33)

func advance_outdoors(dt:float,with_animals:=true) -> void:
	wheel.advance(dt,true)
	water_time+=dt
	basin.jets.advance(dt)
	basin.water.set_shader_parameter("water_time",water_time)
	landscape.set_shader_parameter("water_time",water_time)
	for material:ShaderMaterial in [canopy,meadow,wheat_material,plant_material,house_finish]:
		material.set_shader_parameter("wind_time",water_time)
	if with_animals:life.update(self,dt,1.-_daylight())

func _process(dt:float) -> void:
	var running:=Input.is_key_pressed(KEY_SHIFT)
	var m:=Vector2.ZERO
	var previous:=pos
	if not map_open and focus=="" and fader<.03 and not overview:
		m=Vector2(float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))-float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
		minutes=fposmod(minutes+dt,1440.)
		if m!=Vector2.ZERO:scenic_offset=Vector3.ZERO
		pos=move_step(pos,m.limit_length().rotated(-yaw)*minf(dt,.1)*(6.5 if running else 3.5))
	if pos!=previous:minimap.queue_redraw()
	fader=move_toward(fader,0. if focus=="" else 1.,dt*2.2)
	if fader==1.:_stamp()
	if fader==0.:_shot_yaw=yaw
	if not map_open:advance_outdoors(dt,false)
	_lighting()
	street_lamps.follow(pos)
	var before:=view.rotation.y
	_camera(dt)
	if not is_equal_approx(before,view.rotation.y):minimap.queue_redraw()
	if not map_open:
		party.sync(self,pos,dt,running,view.rotation.y,-view.rotation.x,sun.global_basis.z)
		_stir_grass(dt)
		life.update(self,dt,1.-_daylight())
		wheat_material.set_shader_parameter("feet",party.soles)
	_shade()
	_refresh_ui(m==Vector2.ZERO)

# 脚后留一小段正在回弹的草。五人的轨迹各自收拢，跨站定位时重新起算。
func _stir_grass(dt:float) -> void:
	var reset:=_grass_trail.is_empty() or dt<=0.
	_grass_trail.resize(party.soles.size())
	var decay:=exp(-dt*7.5)
	for i in party.soles.size():
		var sole:Vector3=party.soles[i]
		var p:=Vector2(sole.x,sole.z)
		var behind:=_grass_trail[i]-p
		_grass_trail[i]=p if reset else p+(behind*decay).limit_length(.78)
	meadow.set_shader_parameter("feet",party.soles)
	meadow.set_shader_parameter("trail",_grass_trail)

func _daylight() -> float:
	return smoothstep(-.11,.25,sin((minutes-360.)*TAU/1440.))

func _lighting() -> void:
	if int(minutes)==_clock_tick:return
	_clock_tick=int(minutes)
	belfry.set_time(minutes)
	var day:=_daylight()
	sun.rotation=Vector3(-.82,1.1-(minutes-540.)*.002,0)
	sun.light_energy=.19+day*.84
	sky.ambient_light_energy=.34+.21*day
	sky.ambient_light_color=Color("90acff").lerp(Color("dae6ff"),day)
	house_finish.set_shader_parameter("window_light",.88*(1.-day))
	pool_light.visible=day<1.
	pool_light.light_energy=(1.-day)*2.75
	_quay_lights.set_shader_parameter("window_light",1.-day)
	street_lamps.lighting(1.-day)
	street_lamps.follow(pos)
	for lamp in lamps:
		lamp.visible=day<1.
		lamp.light_energy=(1.-day)*1.75
	basin.water.set_shader_parameter("daylight",day)
	landscape.set_shader_parameter("daylight",day)
	horizon.set_shader_parameter("daylight",day)
	sky.fog_light_color=Color("38497a").lerp(Color("f0ebdb"),day)

# 从廊侧看可略高，顺着檐下看需更接近平视。距离沿图纸中线算，
# 进廊前先降镜，出廊后缓升。独立于玩家设定的 pitch、zoom 和水平朝向。
func _shelter(angle:float) -> Vector2:
	if not Rect2(103,35,58,30).has_point(pos):return Vector2.ZERO
	var dir:=Vector2(sin(angle),cos(angle))
	var weight:=0.
	var tilt:=.24
	for i in WALKWAY.size()-1:
		var a:Vector2=WALKWAY[i]
		var b:Vector2=WALKWAY[i+1]
		var closest:=Geometry2D.get_closest_point_to_segment(pos,a,b)
		var mix:=1.-smoothstep(2.7,7.4,pos.distance_to(closest))
		var sideways:=absf(dir.cross(a.direction_to(b)))
		tilt=minf(tilt,lerpf(.24,.047+.193*sideways,mix))
		weight=maxf(weight,mix)
	var hut:=1.-smoothstep(3.85,8.1,pos.distance_to(PAVILION))
	tilt=minf(tilt,lerpf(.24,.147,hut))
	return Vector2(maxf(weight,hut),tilt)

# 镜头将要贴柱时沿视线缩短后退距离，接近柱边时渐变，保持旋转方向与地图同步。
func _post_limit(back:Vector3,tilt:float,reach:float) -> float:
	var dir:=Vector2(back.x,back.z)
	var free:=reach
	for p in gallery_posts:
		var d:=p-Vector2(look.x,look.z)
		var along:=d.dot(dir)
		if along<2.2 or along>reach+1.1:continue
		var w:=(1.-smoothstep(.4,1.14,absf(d.cross(dir))))*smoothstep(2.2,2.85,along)
		free=minf(free,lerpf(reach,maxf(2.43,(along-.95)/cos(tilt)),w))
	return free

func _camera(dt:float) -> void:
	var t:=smoothstep(0.,1.,fader)
	var angle:=lerp_angle(_shot_yaw,_target_yaw,t)
	var nature:=scenic_offset!=Vector3.ZERO and _nature_frame!=Vector2.ZERO and not overview
	var cover:=Vector2.ZERO if nature else _shelter(angle)
	var walk:=street_view and scenic_offset==Vector3.ZERO and not overview
	var weight:=(1. if walk else cover.x)*(1.-t) if not overview else 0.
	var frame_zoom:=_nature_frame.y if nature else zoom
	var tilt:=_nature_frame.x if nature else (street_pitch if walk else pitch)
	tilt=lerpf(lerpf(tilt,minf(tilt,cover.y),cover.x),.27,t)
	var reach:=lerpf(street_reach if walk else 5.9,5.9,cover.x)
	var aim:=(xyz(pos,1.+.35*weight*(1.-cover.x))+scenic_offset*(1.-weight)).lerp(_target,t)
	if nature and _life_view and _life_index in [5,6] and t==0.:
		aim=_life_target()
	if overview:
		aim=Vector3(width*.5,4,depth*.5)
		angle=0.
		tilt=1.48
	look=aim if overview or dt<=0. or look.distance_to(aim)>28. else look.lerp(aim,1.-exp(-dt*16.))
	var back:=Vector3(sin(angle),0.,cos(angle))
	# 取景范围和镜头距离分开。贴墙只略抬视角，房子遮住视线时按队伍位置裁切。
	if walk and t==0.:
		# 在巷中排成单列时为队尾让出近景，主动放大仍可查看领队。
		var tail:=0.
		for foot in party.soles:
			tail=maxf(tail,(foot-aim).dot(back))
		_tail=tail if dt<=0. else lerpf(_tail,tail,1.-exp(-dt*6.))
		var file:=smoothstep(2.4,4.1,_tail)*(1.-cover.x)
		reach+=file*2.84
		tilt+=file*clampf(WALL_STEEP-tilt,0.,.14)
		var hit:=CameraWall.clearance(_walls,look,back,reach*cos(tilt))
		var free:float=hit.free
		var pressure:=0. if hit.wall.is_empty() else 1.-smoothstep(1.4,5.4,free)
		# 背坡高于机位时，沿视线量坡度。墙后只量地形，桥上另计实际桥面。
		var slope:=0.
		for i in range(1,ceili(reach*cos(tilt))+1):
			var sample:=look+back*i
			slope=maxf(slope,(ground_y(Vector2(sample.x,sample.z))+.24-look.y)/i)
		var floor_tilt:=minf(WALL_STEEP,atan(slope))
		var desired:=maxf(floor_tilt,maxf(tilt,lerpf(tilt,WALL_STEEP,pressure)))
		_lift=desired if dt<=0. or _lift==0. else lerpf(_lift,desired,1.-exp(-dt*9.))
		tilt=maxf(floor_tilt,maxf(tilt,minf(_lift,WALL_STEEP)))
		_through_wall=hit.wall.mesh if not hit.wall.is_empty() else null
		_through=0. if hit.wall.is_empty() else 1.-smoothstep(1.6,4.7,free)
	else:_lift=0.;_lens=0.;_through=0.;_through_wall=null
	if cover.x>0. and not overview:
		reach=lerpf(reach,_post_limit(back,tilt,reach),cover.x*(1.-t))
	var span:=lerpf(reach*1.18,minf(8.4,reach*1.53),cover.x) if walk else minf(frame_zoom,8.4)
	var close:=minf(5.48,span*.8) if walk else 7.8
	view.size=226. if overview else lerpf(span if walk else lerpf(frame_zoom,span,cover.x),close,t)
	var distance:=310. if overview else 54.
	if nature or weight>.016:
		distance=frame_zoom*1.26 if nature else reach/weight
		if walk and t==0.:
			var ray:=back*cos(tilt)+Vector3.UP*sin(tilt)
			# 扩展镜头臂后同步收窄视场角，人物的画面尺寸保持不变。
			var target:=CameraWall.outside(_walls,look,ray,distance)
			if dt>0. and _lens>target:
				var eased:=lerpf(_lens,target,1.-exp(-dt*7.))
				var safe:=CameraWall.outside(_walls,look,ray,eased)
				if is_equal_approx(eased,safe):target=safe
			# 廊缘的过渡权重和回弹可能把机位推回柱内，最终落点也要留足余量。
			if cover.x>0.:
				var eye:=Vector2(look.x,look.z)+Vector2(ray.x,ray.z)*target
				for post:Vector2 in gallery_posts:
					if eye.distance_squared_to(post)<.4*.4:
						target=CameraWall.outside(_walls,look,ray,_post_limit(back,tilt,target))
						break
			_lens=target
			distance=target
		view.projection=Camera3D.PROJECTION_PERSPECTIVE
		view.fov=rad_to_deg(2.*atan(view.size*.5/distance))
	else:view.projection=Camera3D.PROJECTION_ORTHOGONAL
	sky.fog_enabled=nature or (walk and weight>.75)
	view.position=look+(back*cos(tilt)+Vector3.UP*sin(tilt))*distance
	view.look_at(look,Vector3.UP)

# 轴对齐的墙体不含挑檐、窗台与招牌。只在射线穿过包围盒时细查，
# 保留最近遇到的少数网格，避免为全镇复制碰撞面。
var _sight_meshes:Dictionary={}

func _blocks_face(mesh:MeshInstance3D) -> bool:
	if not _sight_meshes.has(mesh):
		var surface:=TriangleMesh.new()
		if not surface.create_from_faces(mesh.mesh.get_faces()):return false
		if _sight_meshes.size()>=6:_sight_meshes.erase(_sight_meshes.keys()[0])
		_sight_meshes[mesh]=surface
	var shape:TriangleMesh=_sight_meshes[mesh]
	var eye:=mesh.to_local(view.position)
	for h:float in [1.,.72,1.32]:
		var head:=mesh.to_local(party.leader+Vector3.UP*h)
		if not shape.intersect_segment(head,eye).is_empty():return true
	return false

func _shade() -> void:
	var direction:=view.global_basis.z
	var perspective:=view.projection==Camera3D.PROJECTION_PERSPECTIVE
	var ray:=direction*50.
	var screen:=get_viewport().get_visible_rect().size
	var frame:=Rect2(view.unproject_position(party.leader),Vector2.ZERO)
	for p in party.soles:frame=frame.expand(view.unproject_position(p))
	frame=frame.grow_individual(1100./view.size,1750./view.size,1100./view.size,500./view.size)
	var touring:=_tour_lot!=null and scenic_offset!=Vector3.ZERO and fader<.02 and not overview
	if touring:
		var box:=_tour_lot.get_aabb()
		for i in 8:frame=frame.expand(view.unproject_position(box.get_endpoint(i)))
	if fader>.02:frame=frame.expand(view.unproject_position(_target)).grow(230./view.size)
	var middle:=frame.get_center()/screen
	var radius:=frame.size/screen*(.85 if fader>.1 else .68)
	# 越墙时给挡路的房屋开整窗，窗心移向画面中心，镜头贴到墙面之前房屋已让开视线。
	var crossing:=_through_wall if _through>.001 else null
	for obj in occluders:
		var mesh:MeshInstance3D=obj.mesh
		var hide:=mesh==crossing
		if not overview and String(mesh.name)!="Lot_"+focus and not (touring and mesh==_tour_lot):
			var bounds:AABB=obj.box
			for p in party.soles:
				var head:=p+Vector3.UP*.84
				var end:Vector3=view.position if perspective else head+ray
				if bounds.intersects_segment(head,end)!=null:
					if obj.has("shell"):
						var inverse:Transform3D=obj.world_to_lot
						if obj.shell.intersects_segment(inverse*head,inverse*end)==null:continue
					hide=true
					break
			if not hide and perspective and obj.has("shell") and bounds.grow(.33).intersects_segment(party.leader+Vector3.UP,view.position)!=null:
				hide=_blocks_face(mesh)
		if not hide and not _fade_keys.has(mesh):continue
		if hide:_fade_keys[mesh]=true
		else:_fade_keys.erase(mesh)
		var aperture:=Vector4.ZERO
		if hide:
			var wide:=_through if mesh==crossing else 0.
			var mid:=middle.lerp(Vector2(.5,.5),wide)
			var rad:=radius.lerp(Vector2(.8,.8),wide)
			aperture=Vector4(mid.x,mid.y,rad.x,rad.y)
		mesh.set_instance_shader_parameter("window_rect",aperture)
		mesh.set_instance_shader_parameter("window_dir",direction)
		if mesh.material_override==canopy:
			var limit:=view.position.distance_to(look) if perspective and hide else 0.
			mesh.set_instance_shader_parameter("tree_limit",limit)
		if mesh.name=="Lot_02":
			for hand in [belfry.minute,belfry.hour]:
				hand.set_instance_shader_parameter("window_rect",aperture)
				hand.set_instance_shader_parameter("window_dir",direction)

func _refresh_ui(still:bool) -> void:
	var nearby:=_nearest() if still and focus=="" and not map_open and not overview else ""
	var dest:=destination()
	var route:="集章完成  ·  到家啦"
	if dest!="":
		var verb:="回到" if visited.size()==STAMPS.size() else "去"
		route="印章 %d/%d   ·   %s%s"%[visited.size(),STAMPS.size(),verb,stop_name(dest)]
	info.visible=not map_open and not overview and focus==""
	info.text="磨坊镇    %02d:%02d\n%s"%[int(minutes/60),int(minutes)%60,route]
	prompt.visible=not map_open and not overview and (nearby!="" or focus!="")
	if focus=="site":prompt.text="%s  ·  %s     E 换牌    G 施工    R 重置    Esc 返回"%[STAGES[phase],MARKS[sign_choice]]
	elif focus!="":
		var note:=stamp_notice if stamp_notice!="" else str(sites[focus].name)
		if focus=="05" and homecoming:note=HOMECOMING_TEXT
		prompt.text=note+"     ·     E / Esc 返回"
	elif nearby=="site":prompt.text="E    观察后院扩建"
	elif nearby!="":
		var action:="近看"
		if STAMPS.has(nearby) and not visited.has(nearby):action="近看集章"
		if nearby=="05" and dest=="05" and visited.has("05"):action="回家"
		prompt.text="E    "+action+"   ·   "+sites[nearby].name
	prompt.size=Vector2(prompt.get_minimum_size().x+24,48)
	prompt.position=Vector2(roundf((1280.-prompt.size.x)*.5),665)
	if scenic_offset!=Vector3.ZERO and focus=="":prompt.position=Vector2(24,111)
	guide.visible=focus==""
	if map_open:
		var route_hint:=HOMECOMING_TEXT
		if not homecoming:
			var returning:=dest=="05" and visited.size()==STAMPS.size()
			route_hint=("回家  ·  " if returning else "金环标出下一站  ·  ")+stop_name(dest)
		guide.text=route_hint+"      Tab / Esc 收起地图"
	elif overview:guide.text="V    返回街头"
	elif _life_view and scenic_offset!=Vector3.ZERO and not show_keys:
		guide.text="%02d / %02d   %s      J 下一站     Shift + J 上一站     T 昼夜     走动回跟随"%[_life_index+1,LIFE_STOPS.size(),LIFE_STOPS[_life_index][5]]
	elif show_keys:guide.text="WASD 走  Shift 跑  右拖转镜  滚轮缩放  C 视角  E 互动  Tab 地图  V 鸟瞰  T 昼夜  F3 外景  F4 田园  B 树  N 花草  J 巡游  0–9 定位  PgUp/Dn 逐栋  Home 复位  F2 隐藏  H 收起"
	else:guide.text="J   动植物巡游     F4   麦田与羊     B   树木     N   花草     F3   外景     PgDn   逐栋     C   视角     Tab   地图     H   操作"
	# 展开全部按键时拆成两行，留出地图和集章印记。
	if show_keys and not map_open and not overview:
		guide.text=guide.text.replace("  F3 外景","\nF3 外景")
	guide.size=Vector2(guide.get_minimum_size().x+12,48)
	guide.position.y=780.-guide.size.y
	guide.position.x=roundf((1280.-guide.size.x)*.5) if map_open or show_keys or overview else 24.
	minimap.visible=not overview and (map_open or fader<.1)
	var state:=[map_open,focus,fader==1.,visited.size(),homecoming]
	if state!=_book_state:
		_book_state=state
		minimap.queue_redraw()
		book.queue_redraw()
