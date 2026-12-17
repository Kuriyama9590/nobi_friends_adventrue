extends "res://mill_3d/town/gameplay.gd"

## 室外始终是同一个三维世界。沿用镇上的时钟、队列、碰撞、住户状态、室内与甲板。
const Walkers=preload("res://mill_3d/walkers.gd")
const HOME_PITCH:=deg_to_rad(36.)
var stage:=Node3D.new()
var view:=Camera3D.new()
var valley:=preload("res://mill_3d/valley.gd").new()
var village:=preload("res://mill_3d/village.gd").new()
var landmarks:=preload("res://mill_3d/landmarks.gd").new()
var woods:=preload("res://mill_3d/groves.gd").new()
var friends:=Walkers.new()
var mat:=preload("res://mill_3d/picnic3d.gd").new()
var actions:=preload("res://mill_3d/street_actions.gd").new()
var overview:=false
var _had_ui:=true
var light:=DirectionalLight3D.new()
var sky:=Environment.new()
var yaw:=0.
var pitch:=HOME_PITCH
var _curtains: Array[Dictionary]=[]
var _lights: Array[OmniLight3D]=[]
var _lamps:=PackedVector3Array()
var _pressed:=false
var _drag:=Vector2.ZERO
var _turning:=false
var _pins:Array[Node2D]=[]
var _centers:Dictionary={}
var _scene_age:=0.
var _from:=Vector3.ZERO
var _look:=Vector3.ZERO
var _start_span:=0.
var _street_view:=true


func _ready() -> void:
	ui.camera_help="右拖转镜  滚轮缩放  Home 复位  V 鸟瞰  F2 隐藏"
	super._ready()
	add_child(stage)
	for node in [valley,village,landmarks,woods,friends,view,light]: stage.add_child(node)
	valley.build(plan)
	village.build(plan)
	landmarks.build(plan)
	stage.add_child(mat)
	mat.build(landmarks)
	woods.build(land)
	stage.add_child(actions)
	actions.build()
	friends.setup(land.people)
	_lighting()
	_collect()
	for i in 6:
		var pin:=Node2D.new()
		overlay.add_child(pin)
		_pins.append(pin)
	get_viewport().msaa_3d=Viewport.MSAA_4X
	get_viewport().msaa_2d=Viewport.MSAA_DISABLED
	view.projection=Camera3D.PROJECTION_ORTHOGONAL
	view.far=310.
	view.current=true
	_present(0)


func _lighting() -> void:
	var world:=WorldEnvironment.new()
	world.environment=sky
	stage.add_child(world)
	sky.background_mode=Environment.BG_COLOR
	sky.background_color=Color("b9dadd")
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color=Color("e0ebff")
	light.shadow_enabled=true
	light.shadow_blur=1.45
	light.shadow_bias=.025
	light.shadow_normal_bias=.72
	light.directional_shadow_max_distance=90.
	_lamps=woods.bulbs.duplicate()
	for house in village.get_children():
		var q:=Walkers.world(plan.stop(house.name))+Vector3(0,1.95,-.81)
		_lamps.append(q)
	for i in 7:
		var lamp:=OmniLight3D.new()
		lamp.omni_range=5.2
		lamp.light_color=Color("ffba65")
		lamp.omni_attenuation=1.4
		stage.add_child(lamp)
		_lights.append(lamp)


func _collect() -> void:
	for branch in [village,landmarks]:
		for node:Node3D in branch.get_children():
			var pieces:=node.find_children("*","MeshInstance3D",true,false)
			for mesh:MeshInstance3D in pieces:
				if not mesh.mesh: continue
				var box:AABB=mesh.global_transform*mesh.get_aabb()
				if not box.has_volume(): continue
				if branch==village:
					if mesh!=node.life.shell: continue
					_centers[String(node.name)]=box
				if box.size.y>1.:
					_curtains.append({"mesh":mesh,"box":box,"key":String(node.name),
						"whole":pieces if branch==village else [mesh]})
	for mesh:MeshInstance3D in woods.get_children():
		if mesh.name.begins_with("Pine"):
			_curtains.append({"mesh":mesh,"box":mesh.global_transform*mesh.get_aabb(),"key":"","whole":[mesh]})


func _shade(feet:PackedVector3Array,dt:float) -> void:
	var ray:=view.global_basis.z*28.
	var frame:=Rect2(view.unproject_position(feet[0]),Vector2.ZERO)
	for p in feet: frame=frame.expand(view.unproject_position(p))
	frame=frame.grow_individual(900./view.size,1570./view.size,900./view.size,470./view.size)
	var at:=frame.get_center()/VIEW
	var size:=frame.size/VIEW*.74
	var picnic:=location=="19" and focus_move.phase>.32
	if picnic:
		at=Vector2(.5,.5)
		size=Vector2(.76,.84)
	for obstacle in _curtains:
		var mesh:MeshInstance3D=obstacle.mesh
		var box:AABB=obstacle.box
		var fade:=0.
		var tree:=mesh.name.begins_with("Tree")
		if overview:
			fade=0.
		elif picnic and (obstacle.key=="19" or (obstacle.key=="" and box.get_center().distance_to(mat.target)<8.)):
			fade=.89
		elif location=="F1" and tree and obstacle.key=="F1" and mesh.name!="Tree01" and box.get_center().z>123.:
			fade=.89
		elif box.get_center().distance_squared_to(friends.leader)<1300. and (location=="" or location!=obstacle.key or tree):
			for p in feet:
				var head:=p+Vector3.UP*.85
				if box.grow(.42).intersects_segment(head,head+ray)!=null:
					fade=.89
					break
		if mesh.transparency==0. and fade==0.: continue
		mesh.transparency=move_toward(mesh.transparency,fade,dt*8. if dt>0 else 1.)
		var radius:=size*minf(1.,mesh.transparency/.55)
		for part:MeshInstance3D in obstacle.whole:
			part.set_instance_shader_parameter("window_rect",Vector4(at.x,at.y,radius.x,radius.y))
			part.set_instance_shader_parameter("window_dir",view.global_basis.z)
		if mesh.get_parent().get_parent()==village:
			for label in mesh.get_parent().get_children():
				if label is Label3D: label.visible=fade==0.


func _day() -> void:
	var time:=clock.minute+clock._fraction
	var dark:=clock.darkness
	var sun_angle:=clampf((720.-time)/225.,-1.3,1.3)
	var warm:=1.-smoothstep(10.,161.,absf(absf(time-720.)-360.))
	var sun_dir:=Vector3(8.5*sun_angle,10.-absf(sun_angle)*3.1,5.).lerp(Vector3(-5.,10.,4.),dark)
	light.position=sun_dir
	light.look_at(Vector3.ZERO)
	light.light_color=Color("ffefd6").lerp(Color("ffb46c"),warm).lerp(Color("93b9ff"),dark)
	light.light_energy=lerpf(1.27,.54,dark)
	sky.ambient_light_energy=lerpf(.58,.225,dark)
	sky.ambient_light_color=Color("e0ebff").lerp(Color("a2afff"),dark)
	woods.set_night(dark)
	village.set_night(dark)
	for lamp in _lights: lamp.visible=false
	if dark<.05: return
	var around:Array[Vector3]=[]
	for at in _lamps:
		if at.distance_squared_to(_look)<600.: around.append(at)
	around.sort_custom(func(a,b):return a.distance_squared_to(_look)<b.distance_squared_to(_look))
	for i in mini(_lights.size(),around.size()):
		_lights[i].position=around[i]
		_lights[i].light_energy=dark*3.5
		_lights[i].show()


func _motion() -> Vector2:
	var dir:=super._motion()
	return dir if active or _on_river else dir.rotated(-yaw)


func _release_controls() -> void:
	super._release_controls()
	_pressed=false
	_turning=false


func _input(event:InputEvent) -> void:
	if overview:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_V,KEY_TAB]:
			_survey(false)
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
			_survey(false)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and not event.pressed and _pressed:
		_pressed=false
		if not _turning and not active and not ui.chart.visible: _command("cancel")
		_turning=false
		get_viewport().set_input_as_handled()
		return
	if not (active or _talking or _on_river or ui.chart.visible or focus_move.running()):
		if event is InputEventMouseMotion and _pressed:
			_drag+=event.relative
			if _drag.length()>4.: _turning=true
			if _turning:
				yaw=wrapf(yaw-event.relative.x*.006,-PI,PI)
				pitch=clampf(pitch+event.relative.y*.004,deg_to_rad(24),deg_to_rad(73))
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_HOME:
			yaw=0.
			pitch=HOME_PITCH
			goal=.87
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_V:
			_survey(true)
			get_viewport().set_input_as_handled()
			return
	super._input(event)


func _survey(enabled:bool) -> void:
	_release_controls()
	overview=enabled
	if enabled: _had_ui=ui.visible
	ui.visible=not enabled and _had_ui
	light.directional_shadow_max_distance=228. if enabled else 90.
	if enabled:
		view.size=121.
		var center:=Vector3(90,1.,68)
		var angle:=deg_to_rad(54.)
		view.position=center+Vector3(0,sin(angle),cos(angle))*146.
		view.look_at(center)
		friends.face_view(0.,angle,light.position)
		_shade(friends.soles,0.)
	else: _present(0.)


func _unhandled_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not (active or _talking or _on_river or ui.chart.visible):
		if event.button_index==MOUSE_BUTTON_RIGHT:
			_pressed=true
			_drag=Vector2.ZERO
			return
		if event.button_index==MOUSE_BUTTON_LEFT:
			var id:=_pick(event.position)
			if id==nearby and id!="": open_place(id)
			elif id!="": _mark(id)
			return
	super._unhandled_input(event)


func _pick(screen:Vector2) -> String:
	var at:=view.project_ray_origin(screen)
	var ray:=view.project_ray_normal(screen)
	var ground:Vector3=Plane(Vector3.UP,0).intersects_ray(at,ray)
	var p:=Vector2(ground.x,ground.z)*Plan.M
	var available:=plan.available(flags)
	for id in available:
		if plan.stop(id).distance_to(p)<46: return id
	var winner:=""
	var closest:=INF
	for id in available:
		if _centers.has(id):
			var hit=_centers[id].intersects_ray(at,ray)
			if hit!=null and at.distance_to(hit)<closest:
				winner=id
				closest=at.distance_to(hit)
		elif plan.places.has(id) and plan.places[id].rect.has_point(p): return id
		elif id in ["boat","yellow","blue","red"] and plan.waterside(id).distance_to(p)<52: return id
	return winner


func open_place(id:String,board_now:=false) -> void:
	if not active and location=="":
		_from=_look
		_start_span=view.size
		_pressed=false
	super.open_place(id,board_now)


func _camera(dt:float) -> void:
	var size:=13.5/zoom
	var angle:=yaw
	var tilt:=pitch
	# 放大时为落在队尾的伙伴多留一点下缘空间。
	var lift:=lerpf(.18,.15,smoothstep(1.,1.6,zoom))
	var aim:=Walkers.world(party.leader.position)+Vector3.UP*size*lift
	if location!="":
		var t:=smoothstep(0.,.94,focus_move.phase)
		var target:=Walkers.world(plan.stop(location))
		var span:=6.7
		var close_tilt:=deg_to_rad(29.)
		var close_yaw:=0.
		if _room or location.begins_with("H") or location in ["04","09","10","11","18"]:
			target+=Vector3(0.,1.58,-1.28)
			span=5.9
		elif location=="19":
			target=mat.target
			close_tilt=deg_to_rad(mat.PITCH)
			span=mat.SIZE
		elif location=="21":
			target=Vector3(98.38,.81,67.46)
			span=5.52
			close_tilt=deg_to_rad(31.)
		else:
			var spot:Vector3=Walkers.world(plan.places[location].rect.get_center()) if plan.places.has(location) else landmarks.get_node(location).position
			target=target.lerp(spot,.64)+Vector3.UP*.91
			if location in ["14","15","16","13","F1","23"]: target.y=1.52
			if location in ["14","15","16"]:
				close_tilt=deg_to_rad(25.)
				target.y=1.05
			if location=="F1":
				target+=Vector3(.17,-.45,1.)
				close_tilt=deg_to_rad(41.)
				close_yaw=deg_to_rad(-24.)
				span=7.5
			if location in ["boat","blue","red","yellow","08","20","F3","F4","F6"]:
				close_tilt=deg_to_rad(49.)
			if location in ["23","F5"]: close_yaw=PI
			if location=="08": span=9.
		if focus_move.local and location not in ["19","21"]:
			var d:=Walkers.world(party.actors[VOICES.get(location,0)].position).distance_to(target)
			span=maxf(span,minf(d*1.68,12.))
			if location=="11":
				target=Vector3(136.15,1.,46.95)
				close_tilt=deg_to_rad(25.)
				close_yaw=deg_to_rad(12.)
				span=6.05
			elif location in ["13","20","23"]:
				target.y-=.52
				span=maxf(span,7.65)
			elif location=="08" and active is BoatLamp:
				target=Walkers.world(focus_move.aim)+Vector3.UP*.22
				span=7.5
			elif location.begins_with("H") or location in ["04","09","10","18"]:
				target.y=1.2
				span=maxf(span,6.5)
		aim=_from.lerp(target,t)
		angle=lerp_angle(yaw,close_yaw,smoothstep(0.,.6,focus_move.phase))
		tilt=lerpf(pitch,close_tilt,t)
		size=lerpf(_start_span,span,t)
	_look=aim
	view.size=size
	view.position=aim+Vector3(sin(angle)*cos(tilt),sin(tilt),cos(angle)*cos(tilt))*49.
	view.look_at(aim)
	friends.sync(self,dt,angle,tilt,light.position)
	var screen_feet := PackedVector2Array()
	for foot in friends.soles: screen_feet.append(view.unproject_position(foot))
	ui.clear_sight(screen_feet,dt)


func _outside_speech() -> void:
	if not (_talking or (active and focus_move.local)): return
	if not _talking and (focus_move.phase<.90 or (location=="21" and (not fishing.ready() or active.scene.mode=="reel"))):
		ui.speech.clear()
		return
	var who:int=VOICES.get(location,0)
	if location=="boat" and active.scene.mode=="ready": who=0
	for i in 5:
		var pt:=view.unproject_position(friends.soles[i])
		_pins[i].position=pt
		_pins[i].set_meta("projected_height",800.*1.38*Walkers.Yard.RATIO[i]/view.size)
	if location=="19":
		who=4 if active.scene.mode=="after" else 0 if active.scene.mode=="served" else 1
		for i in 5:
			_pins[i].position=view.unproject_position(mat.world_head(i))
			_pins[i].set_meta("projected_height",0.)
	if active is BoatLamp:
		who=party.actors.find(active.speaker)
		if who<0: who=2
	if friends.host.visible or (_talking and friends.guests.has(speaker)):
		var guest:Sprite3D=friends.host if friends.host.visible else friends.guests[speaker][0]
		_pins[5].position=view.unproject_position(guest.position)-Vector2(0,800.*guest.pixel_size*186./view.size)
		who=5
	ui.speech.follow(_pins[who],ui.words,_pins.slice(0,5))


func _present(dt:float) -> void:
	_street_view=not _on_river and (not _room or focus_move.phase<1.)
	stage.visible=_street_view
	if not _street_view: return
	_day()
	_camera(dt)
	var eating:=location=="19" and active!=null
	mat.sync(eating,focus_move.site,focus_move.phase)
	for foot in friends._feet: foot.visible=not eating or focus_move.phase<=.34
	var step:=0. if ui.chart.visible or _talking else dt
	_scene_age+=step
	var home_open:bool=location.begins_with("H") and active!=null and active.stage>0 and not flags.get("away",false)
	village.door(location if (_room or home_open or location=="04") and focus_move.phase>.27 else "")
	village.sync(flags,clock.minute,_scene_age)
	village.advance(step,flags.get("mill_on",false))
	landmarks.sync(flags,clock.darkness)
	actions.sync(self,_scene_age)
	valley.update_water(flags.get("gate",false))
	valley.stir(friends.soles)
	_shade(friends.soles,dt)
	_outside_speech()
	if marker!="" and ui.arrow.visible and not active:
		var q:=Walkers.world(plan.stop(marker))
		ui.arrow.point(view.unproject_position(friends.leader),view.unproject_position(q),plan.title(marker),ceili(q.distance_to(friends.leader)),elapsed)


func _process(delta:float) -> void:
	if overview: return
	super._process(delta)
	_present(minf(delta,.08))
