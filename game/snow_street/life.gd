extends "res://snow_street/stage.gd"
const Sim=preload("res://snow_street/life_state.gd")
const Shops=Sim.Plan.Shops
const Art=preload("res://snow_street/life_art.gd")
const PanelUI=preload("res://snow_street/life_menu.gd")
const SAVE="user://winter_life_1.cfg"
var sim:Sim
var art:=Art.new()
var ui:=PanelUI.new()
var camera:=Camera3D.new()
var yaw:=0.
var shop_return_yaw:=0.
var has_shop_return_yaw:=false
# 沿用山镇街头的 6.2 米机臂和 0.20 弧度俯角。滑杆仍以离地高度为单位。
const AIM:=1.35
const OPEN_HEIGHT:=AIM+6.2*sin(.20)
const OPEN_REACH:=6.2*cos(.20)
var height_m:=OPEN_HEIGHT
var distance:=OPEN_REACH
var oblique:=false
var map_pitch:=deg_to_rad(39.)
var map_span:=16.
var tracked:=Vector3.INF
var tail:=0.
var tilt:=0.
var bird:=false
var bird_distance:=OPEN_REACH
var held:={}
var navigating:=false
var pointing:=false
var press_point:=Vector2.ZERO
var dragged:=false
var queued:=false
var allow_ground:=true
var orbit_left:=false
var touch_drag:=false
const PREFS:="user://winter_camera.cfg"
const CLICK_RADIUS:=7.
var user_save:=SAVE
var gesture_pos:=Vector2.INF
var bell_mark:=-1.
var contact_points:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
var boom:=preload("res://snow_street/camera_boom.gd").new()
var last_zone:=-1
var last_hero:=-1
var previous_time:=1.
var snapping:=false
var save_after_photo:=false
var near_name:=""
var north:=preload("res://snow_street/north_focus.gd").new()
var checkpoint:=[]
var display_home=preload("res://snow_street/plush_home.gd").new()
var interior:ShaderMaterial
var previous_page:=""
var changing:=0.
var stop_motion:=false
var arcade=preload("res://snow_street/arcade.gd").new()

func _ready()->void:
	has_swimmers=true
	super()
	sim=Sim.new(district.get_meta("paths"))
	add_child(art)
	art.setup(sim,district,$Rooms)
	interior=$Rooms.find_children("*","MultiMeshInstance3D")[0].material_override
	boom.index_scene(district)
	boom.index_scene($Rooms)
	var inside_grid:=load_light_grid($Rooms,interior,true)
	art.water.material_override.set_shader_parameter("radiance_grid",inside_grid)
	art.water.material_override.set_shader_parameter("house_grid",true)
	var prefs:=ConfigFile.new()
	if prefs.load(PREFS)==OK:
		allow_ground=bool(prefs.get_value("camera","ground",true))
		var values:Variant=prefs.get_value("camera","view",[])
		if values is Array and values.size()==4 and values.all(func(x):return x is float and is_finite(x)):
			checkpoint=values
			reset_camera()
	camera.far=320.
	camera.near=.035
	camera.fov=48.
	add_child(camera)
	var finish:=MeshInstance3D.new()
	finish.mesh=QuadMesh.new()
	finish.mesh.size=Vector2(2,2)
	ambience.shader=preload("res://snow_street/depth.gdshader")
	finish.material_override=ambience
	finish.extra_cull_margin=16000
	finish.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(finish)
	add_child(ui)
	ui.setup(self)
	add_child(arcade)
	arcade.setup(self)
	display_home.setup(self)
	var fast:bool="--arcade" in OS.get_cmdline_user_args() or get_tree().has_meta("arcade_fast")
	if get_tree().has_meta("arcade_fast"):get_tree().remove_meta("arcade_fast")
	if fast or get_tree().has_meta("visit_arcade"):
		if get_tree().has_meta("visit_arcade"):get_tree().remove_meta("visit_arcade")
		yaw=0.
		height_m=OPEN_HEIGHT
		distance=OPEN_REACH
		tilt=0.
		for i in 5:
			sim.clear(i)
			sim.people[i].zone=0
			sim.people[i].p=Vector2(-49,-41 if fast else -48)+Sim.LINE[i]
		sim.visit("双鼓舞台" if fast else "电玩城")
		if fast:sim.say("穿过北口广场去二楼，到了鼓前按 F")
	if get_tree().has_meta("visit_shop"):
		var shop_id:int=get_tree().get_meta("visit_shop")
		get_tree().remove_meta("visit_shop")
		var door:=Shops.street(shop_id)
		for i in 5:sim.people[i].p=sim.position_for(0,door,i)
		shop_door()
	_update_view()
	ui.render()

func set_hero(i:int)->void:
	sim.select(i)
	if ui.page=="背包":ui.origin=i
	ui.preview=-1
	held.clear()
	pointing=false
	_update_view()
	ui.rebuild()

func bath_blend(a:Dictionary)->float:
	if a.tasks.is_empty():return 1.
	return Art.Bath.band(14.*(1.-a.remaining/maxf(.01,a.tasks[0].duration)),0.,3.3,10.7,14.)

func focus()->Vector3:
	var p:=sim.at(sim.selected)
	var a:=sim.actor()
	if a.busy.begins_with("泡澡"):
		var f:=bath_blend(a)
		var target:=Vector3(18,4.65,2.44) if a.zone==2 else Vector3(17.45,.34,-5.07)
		p=p.lerp(target,f)
		if a.tasks.size():
			var u:float=14.*(1.-a.remaining/maxf(.01,a.tasks[0].duration))
			p.y+=.51*Art.Bath.band(u,1.1,2.,2.7,3.51)+.51*Art.Bath.band(u,10.8,11.6,12.2,13.)
	return p+Vector3.UP*(.52*Art.RATIO[sim.selected])

func follow_aim(aim:Vector3,back:Vector3,dt:float,reset:bool)->Vector3:
	var snap:=reset or tracked.distance_to(aim)>3.
	tracked=aim if snap else tracked.lerp(aim,1.-exp(-dt*16.))
	var behind:=0.
	# 只有跟着本队走的伙伴影响取景。留在别处办事的队友不会拉远镜头。
	for i in sim.team(sim.selected):
		var member:Dictionary=sim.people[i]
		if i==sim.selected or member.zone!=sim.actor().zone or member.busy!="":continue
		var delta:Vector3=sim.at(i)-aim
		if delta.length()<8.5:behind=maxf(behind,delta.dot(back))
	tail=behind if snap else lerpf(tail,behind,1.-exp(-dt*6.))
	return tracked

var order_zoom:=0.
var dusk:=-1.
var flurries:=-1.

func _update_view(dt:float=0.)->void:
	var a:=sim.actor()
	var zone:int=a.zone
	art.preview=ui.preview if ui.page=="衣橱" else -1
	var indoors:=zone not in [0,3]
	art.update_table(zone)
	var center:=focus()
	var switched:=last_zone!=zone or last_hero!=sim.selected
	if switched:
		changing=0.
		confined=indoors
		surface.set_shader_parameter("shop_room",zone>=Shops.FIRST)
		surface.set_shader_parameter("diner_room",zone in [19,29])
		ambience.set_shader_parameter("floor_id",zone)
		outdoors.visible=not indoors
		scenery.background_mode=Environment.BG_COLOR if indoors else Environment.BG_SKY
		scenery.background_color=Color("151728") if zone>=4 else Color("241e2d")
		if last_zone!=zone:
			if zone==0 and last_zone>=Shops.FIRST:
				# 出店回到街上时恢复进屋前的街面朝向；从店内存档直接出门且没有记录时回到默认朝向。
				yaw=shop_return_yaw if has_shop_return_yaw else 0.
				has_shop_return_yaw=false
			elif last_zone==0 and zone>=Shops.FIRST:
				shop_return_yaw=yaw
				has_shop_return_yaw=true
				yaw=0.
			elif zone>=3:yaw=0.
			elif last_zone==3:yaw=0.
		last_zone=zone
		last_hero=sim.selected
		pointing=false
	if switched or ui.page!="" or a.zone!=0 or a.moving or not a.tasks.is_empty() or a.p.distance_to(north.anchor)>.05 or sim.story>0. or sim.days.night.playing():
		north.active=""
	var azimuth:=yaw
	var offset:=Vector3(sin(azimuth),0,cos(azimuth))
	var look:float=distance*5.68/OPEN_REACH
	var base_height:=height_m-OPEN_HEIGHT+2.42
	var height:=base_height
	if indoors:
		look=minf(look,6. if zone>=4 else 4.4)
		if zone>=4 and not bird:height=maxf(height,3.3) if a.stair>=0. else height
	# 楼梯和电梯之间的东墙会遮住领队。沿中庭一侧渐转，离开时回到玩家原来的角度。
	if zone in [4,5] and not bird:
		var corner:=smoothstep(-44.,-38.,center.x)*smoothstep(-70.,-66.,center.z)
		var turn:float=corner*(1.-smoothstep(.07,.79,absf(wrapf(yaw,-PI,PI))))
		offset=Vector3(sin(yaw-turn*1.29),0,cos(yaw-turn*1.29))
		height=maxf(height,2.42+turn*1.27)
	if bird:
		look=1.65
		height=maxf(6.,bird_distance*(1.9 if indoors else 3.25))
	var dressing:bool=ui.page=="衣橱" and not a.busy.begins_with("泡澡") and a.busy!="睡觉"
	if dressing:
		look=2.3
		height=1.12
		azimuth=a.face+yaw
		offset=Vector3(sin(azimuth),0,cos(azimuth))
	if a.busy.begins_with("泡澡"):
		var blend:=bath_blend(a)
		var bath_angle:=yaw if zone==2 else yaw-.56*blend
		offset=Vector3(sin(bath_angle),0,cos(bath_angle))
		height=lerpf(height,maxf(1.12,(1.82 if zone==2 else 3.86)+height_m-OPEN_HEIGHT),blend)
		look=lerpf(look,clampf((3.12 if zone==2 else 5.05)*distance/OPEN_REACH,1.4,9.),blend)
		if zone==3 and offset.z>.01:
			# 池边移向池心时，机位也不能退进北墙和积雪雨篷。
			var limit:=maxf(.8,(-1.04-center.z)/offset.z)
			height+=minf(1.4,maxf(0.,look-limit)*.59)
			look=minf(look,limit)
		if bird:
			height=maxf(6.,bird_distance*1.9)
			look=1.65
	if sim.days.using!="" and sim.days.focus_owner==sim.selected and sim.time<sim.days.until and zone==1 and not bird and not dressing:
		center={"globe":Vector3(4.904,1.53,7.302),"lamps":Vector3(6.,2.,1.52),"tea":Vector3(7.72,1.07,6.46)}[sim.days.using]
		look=3. if sim.days.using!="lamps" else 5.
		height=1.8
		offset=Vector3(sin(yaw),0,cos(yaw))
	var pavilion:bool=zone==0 and a.p.distance_to(Vector2(6.,57.25))<.62 and not bird and not dressing and ("扫净" in a.busy or sim.days.thanks.get(sim.selected,{}).get("end",-1.)>sim.time)
	if pavilion:
		height=1.98
		look=3.68
		offset=Vector3(-.05,0,-.999)
		center.x+=.49
	var together:bool=sim.days.night.playing() and sim.selected in sim.days.night.pair() and not dressing and not bird
	if together:
		var couple:=sim.days.night.pair()
		center=(sim.at(couple[0])+sim.at(couple[1]))*.5+Vector3.UP*.54
		look=3.45
		height=2.18
		offset=sim.days.night.camera_side(sim)
		if sim.days.night.active in [2,5,8,9]:height=1.62
	if sim.story>0 and zone==1 and not dressing:
		center=Vector3(6.42,1.05,5.63)
		offset=Vector3(0,0,1)
		height=2.95
		look=5.35
		if sim.days.night.ending:
			var push:=Art.Bath.band(16.-sim.story,0.,1.5,12.8,15.6)
			center=center.lerp(Vector3(5.03,1.24,4.89),push)
			height=lerpf(height,2.13,push)
			look=lerpf(look,3.56,push)
	var cooking:bool=a.busy=="烹饪 · 胡萝卜浓汤" and not a.tasks.is_empty() and not bird and not dressing
	if cooking:
		var blend:=Art.Bath.band(art.supper.phase(a),0.,.18,.84,1.)
		center=center.lerp(Vector3(14.13,2.21,4.59),blend)
		var turn:=yaw+.71*blend
		offset=Vector3(sin(turn),0,cos(turn))
		look=lerpf(look,clampf(distance*5.68/OPEN_REACH*.455,1.4,5.),blend)
		height=lerpf(height,height_m-OPEN_HEIGHT+1.82,blend)
	var bedtime:bool=a.busy=="睡觉" and not dressing and not bird
	if bedtime:
		center=Vector3(6.,4.73,2.57)
		offset=Vector3(sin(yaw),0,cos(yaw))
		look=clampf(3.24*distance/OPEN_REACH,1.4,8.)
		height=5.87+height_m-OPEN_HEIGHT
	if ui.page=="手帐" and ui.section_name=="布置" and zone==1 and not sim.story>0.:
		center=Vector3(6.92,2.38,1.48)
		offset=Vector3(0,0,1)
		height=1.55
		look=6.84
	if ui.page!=previous_page:
		previous_page=ui.page
		changing=.23
	var special:bool=north.active!="" or (ui.page=="手帐" and ui.section_name=="布置" and zone==1) or (together and sim.days.night.active in [0,2,5,8,9]) or cooking or bedtime or (bird and indoors) or pavilion or a.stair>=0. or a.busy.begins_with("泡澡") or (zone==1 and (sim.story>0. or (sim.days.using!="" and sim.time<sim.days.until)))
	var walking:=not (special or dressing or bird or together)
	var overhead:bool=oblique and not (zone>=Shops.FIRST and (ui.page=="采买" or order_zoom>0.)) and not bird and not dressing and (walking or a.busy.begins_with("泡澡"))
	var reset:=switched or dt<=0. or ui.motion_off
	var projection:=Camera3D.PROJECTION_ORTHOGONAL if overhead else Camera3D.PROJECTION_PERSPECTIVE
	if camera.projection!=projection:
		camera.projection=projection
		reset=true
		changing=0.
	camera.fov=48.
	# 商店街的连拱顶下还有低垂的彩灯。出入口前就开始收镜，保留拱顶与摊位。
	var arcade_cover:=0.
	var eave:=0.
	if zone==0:
		arcade_cover=(1.-smoothstep(4.,8.,absf(center.x+49.)))*(1.-smoothstep(26.,31.,absf(center.z+9.)))
		eave=1.-smoothstep(1.7,3.7,Vector2(center.x,center.z).distance_to(Vector2(6.,57.25)))
	var target:=center+offset*look+Vector3.UP*(height-.5)
	if walking:
		var aim:=sim.at(sim.selected)
		var focus_y:=1. if overhead else minf(.87 if indoors else lerpf(AIM,.62,eave),height_m-.19)
		aim.y+=focus_y
		center=follow_aim(aim,offset,dt,reset)
		# 正交镜头不靠透视缩小队尾。队伍拉长时把取景点移向全队中间。
		if overhead:center+=offset*minf(3.45,tail*.5)*smoothstep(1.6,3.,tail)
		elif not indoors:center+=offset*clampf(tail-4.8,0.,1.6)
		if not indoors and not overhead:
			var file:=smoothstep(2.4,4.1,tail)
			var arm:=Vector2(distance,height_m-focus_y)
			var angle:=arm.angle()+file*clampf(.38-arm.angle(),0.,.14)
			camera.fov=rad_to_deg(2.*atan(.59))
			var reach_m:=arm.length()+file*2.84
			reach_m=lerpf(reach_m,minf(3.15,reach_m),eave)
			angle=lerpf(angle,minf(angle,asin(minf(1.,1.85/reach_m))),arcade_cover)
			target=center+(offset*cos(angle)+Vector3.UP*sin(angle))*reach_m
		elif not overhead:
			target=center+offset*look+Vector3.UP*(height_m-focus_y+height-base_height)
	else:
		tracked=Vector3.INF
	if overhead:
		# 正交投影的可见高度独立于机臂长度，收镜时不会把角色突然放大。
		camera.size=map_span*((.25 if indoors else .45) if not walking else (.56 if indoors else 1.))
		var cover:=maxf(arcade_cover,eave)
		camera.size=lerpf(camera.size,minf(camera.size,map_span*.53),cover)
		var ortho_arm:=lerpf(maxf(7.,camera.size*1.12),minf(3.8,2.25/sin(map_pitch)),cover)
		if zone==3 and not walking and offset.z>.01:
			ortho_arm=minf(3.,maxf(.8,(-1.04-center.z)/(offset.z*cos(map_pitch))))
		target=center+(offset*cos(map_pitch)+Vector3.UP*sin(map_pitch))*ortho_arm
	if changing>0. and not ui.motion_off and not switched and camera.position.distance_to(target)<6.:
		changing=maxf(0.,changing-dt)
		target=camera.position.lerp(target,1.-exp(-dt*24.))
	if zone>=Shops.FIRST and not (bird or overhead or dressing):
		center.x=lerpf(center.x,6.,.42)
		center.z=lerpf(center.z,3.6,.38)
		var seated:bool=art.table_zone==zone and art.diners.get(sim.selected,-1.)>=0.
		if seated:center=Vector3(9.45,1.05,3.86)
		var reach_scale:=.95 if seated else 1.38
		target=center+offset*clampf(look*reach_scale,2.,8.5)+Vector3.UP*maxf(3.1,height+1.13)
	var ordering:=zone>=Shops.FIRST and ui.page=="采买"
	var goal_zoom:=float(ordering)
	order_zoom=goal_zoom if switched or dt<=0. or ui.motion_off else move_toward(order_zoom,goal_zoom,dt*2.15)
	var zoom:=smoothstep(0.,1.,order_zoom)
	if zone>=Shops.FIRST and zoom>0.:
		var aspect:=get_viewport().get_visible_rect().size.aspect()
		center=center.lerp(Vector3(9.58+.41*aspect,1.34,1.08),zoom)
		target=target.lerp(Vector3(9.73,1.92,3.4),zoom)
		tilt*=1.-zoom
	if special or zone>=Shops.FIRST:
		boom.length_m=-1.
		camera.position=target
	else:
		camera.position=boom.follow(center,target,zone,dt,reset)
	var reach:=camera.position.distance_to(center)
	camera.look_at(center+Vector3.UP*tilt*minf(1.,reach/3.))
	var shift:=(.21 if dressing else .55 if ui.page!="" and not bird else .0)*minf(1.,reach/3.)
	if zone>=Shops.FIRST:shift=0.
	camera.h_offset=lerpf(camera.h_offset,shift,1.-exp(-dt*24.)) if changing>0. and not ui.motion_off else shift
	display_home.sync(self)
	if ui.page=="房间布置":display_home.camera_view(camera,zone)
	if north.active!="":north.camera_shot(camera,CART_X)
	art.hearth_seat=sim.selected if north.active=="雪灯夜市" else -1
	art.plaza_pose=sim.selected if north.active in ["抱鼓熊","大灯笼"] else -1
	var is_night:=sim.minutes>=19.*60. or sim.minutes<6.*60.
	night=is_night
	var twilight:=1.-smoothstep(308.,402.,sim.minutes)+smoothstep(1070.,1170.,sim.minutes)
	var wind:=smoothstep(-.42,.42,-sin(sim.minutes*TAU/30.))
	# 即使快进跨过了整个黄昏，也让窗景、河面、天空和雪量同步追上时钟。
	dusk=twilight if dusk<0. else move_toward(dusk,twilight,dt*.43)
	flurries=wind if flurries<0. else move_toward(flurries,wind,dt*.45)
	set_twilight(dusk)
	art.windows.lighting(dusk)
	art.water.material_override.set_shader_parameter("night",dusk)
	ambience.set_shader_parameter("halo_strength",.21 if indoors else lerpf(.43,.73,dusk))
	interior.set_shader_parameter("night",.36*dusk)
	if not indoors:
		for index in strollers.size():
			var guest:=strollers[index]
			guest.position=stroller_origins[index]
			guest.visible=north.active=="" or guest.position.distance_to(camera.position)>6.
			var shift_z:=0.
			for visitor in sim.people:
				if visitor.zone!=0 or absf(visitor.p.x-guest.position.x)>1.54:continue
				var gap:=Vector2(guest.position.x,guest.position.z).distance_to(visitor.p)
				shift_z=maxf(shift_z,1.13*(1.-smoothstep(.14,1.45,gap)))
			guest.position.z+=shift_z
	art.paint(camera.position,zone,dressing)
	if north.active in north.STALLS or north.active in north.SHOPS or north.active in ["桥北看台","高架电车"]:
		# 柜台镜头从客人眼前看，避免帽檐截在屏幕下缘。
		for i in 5:
			if art.models[i].position.distance_to(camera.position)<4.5:
				art.models[i].hide()
				art.shadows[i].hide()
				art.bags[i].hide()
	if not indoors:
		pool_shader.set_shader_parameter("wakes",art.wake)
		# 跳水和游动时，寻路坐标仍在岸边。必须在 animate 更新模型后取样。
		var bodies:=PackedVector3Array()
		for i in 5:
			if sim.people[i].zone!=3 or not art.models[i].visible:continue
			var pos:Vector3=art.models[i].position
			var radius:float=((.65 if i==2 else .58)*Art.RATIO[i]+.14)*(1.-smoothstep(.49,.695,pos.y))
			if radius<=0.:continue
			bodies.append(Vector3(pos.x,pos.z,radius))
		float_citrus(bodies)
	for i in 5:
		var feet:Vector3=art.shadows[i].position
		contact_points[i]=Vector4(feet.x,feet.y,feet.z,Art.RATIO[i]) if art.shadows[i].visible else Vector4.ZERO
		if not ui.expanded:art.icons[i].hide()
	var ground_mat:ShaderMaterial=interior if zone in [1,2] else surface
	ground_mat.set_shader_parameter("contact_points",contact_points)
	arcade.nearby()
	if north.active!="" or snapping or not ui.visible or sim.story>0. or together:
		for dot in art.dots:dot.hide()
		for icon in art.icons:icon.hide()
		art.ring.hide()
	glints.visible=not indoors
	snow.visible=not indoors
	if snow.visible:
		snow.multimesh.visible_instance_count=roundi(lerpf(795.,1430.,flurries))
		snowfall(camera.position)
	var k:float=sim.done.get("bell",-1.)
	if k!=bell_mark:
		bell_mark=k
		bell_time=0.
	near_name=""
	var best:=2.5
	for key in Sim.Plan.PLACES:
		var spot:Array=Sim.Plan.PLACES[key]
		if spot[0]!=zone or key=="抓娃娃":continue
		var delta:float=a.p.distance_to(Vector2(spot[1],spot[2]))
		if delta<best:
			best=delta
			near_name=key
	if zone==4 and arcade.machine_at(a.p)>=0:near_name="抓娃娃"
	if zone==0 and a.p.y< -43.:
		var stall:=north.stall(a.p,CART_X)
		if stall!="":near_name=stall

func on_north_crossing()->bool:
	if sim:
		for a in sim.people:
			if a.zone==0 and a.p.y> -65.46 and a.p.y< -58.54:return true
	return false

func _process(delta:float)->void:
	if arcade.active:
		arcade.update_game(delta)
		return
	var dt:=minf(delta,.08)
	var dir:=Vector2.ZERO
	if not stop_motion and ui.page=="" and sim.story<=0.:
		dir=Vector2(pressed(KEY_D,KEY_RIGHT)-pressed(KEY_A,KEY_LEFT),pressed(KEY_S,KEY_DOWN)-pressed(KEY_W,KEY_UP))
		dir=dir.normalized().rotated(-yaw)*(5.35 if held.has(KEY_SHIFT) else 2.75)
		yaw+=dt*1.6*(pressed(KEY_Q)-pressed(KEY_E))
		lift(dt*2.4*(pressed(KEY_X)-pressed(KEY_Z)))
	paused=sim.pace==0.
	if paused:tick(0.)
	else:
		var left:=dt*sim.pace
		while left>.00001:
			var span:=minf(.06,left)
			tick(span)
			sim.north_light=north_green
			sim.update(span/sim.pace,dir,state.walk)
			left-=span
	for visitor in sim.people:
		if visitor.zone==0:press_tiles(visitor.p)
	flush_tiles(dt)
	# 在商店街，成对街坊靠边走，给编队留出中间的直通带。保持真实交通和原有步频。
	for person in state.walkers:
		if person.n in [6,7,8,9,10,11,18,22,23]:
			var side:float=-cos(person.a)
			var outset:=.94 if person.has("with") else 1.23
			var body:Node3D=folk[person.n]
			body.position.x=person.x+side*outset
			body.position.z=person.z+sin(person.a)*outset
	if sim.meeting and sim.people.all(func(person):return person.tasks.is_empty()):
		sim.meeting=false
		if sim.people.all(func(person):return person.zone==1 and person.p.distance_to(Vector2(5.75,5.02))<2.):
			sim.days.night.ending=false
			sim.days.night.closer=false
			sim.story=11.
			sim.tree_on=true
			sim.days.reunion(sim)
			for person in sim.people:person.face=0.
	_update_view(dt)
	ui.render()

func pressed(k:int,alt:=0)->int:return 1 if held.has(k) or held.has(alt) else 0

func lift(change:float)->void:
	if change==0:return
	if bird:bird_distance=clampf(bird_distance+change,2.,24.)
	elif oblique:map_pitch=clampf(map_pitch+change*.16,.36,1.33)
	else:height_m=clampf(height_m+change,.48,10.)

func slide_height(value:float)->void:
	bird=false
	if oblique:map_pitch=remap(value,.48,10.,.36,1.33)
	else:height_m=value

func toggle_view()->void:
	pointing=false
	bird=false
	oblique=not oblique

func reset_camera()->void:
	oblique=false
	bird_distance=OPEN_REACH
	map_pitch=deg_to_rad(39.)
	map_span=16.
	tracked=Vector3.INF
	boom.length_m=-1.
	yaw=0.
	tilt=0.
	bird=false
	height_m=OPEN_HEIGHT
	distance=OPEN_REACH
	if checkpoint.size()==4:
		yaw=checkpoint[0]
		height_m=checkpoint[1]
		distance=checkpoint[2]
		tilt=checkpoint[3]

func remember_view()->void:
	checkpoint=[yaw,height_m,distance,tilt]
	var prefs:=ConfigFile.new()
	prefs.load(PREFS)
	prefs.set_value("camera","view",checkpoint)
	sim.say("按 R 恢复这个跟随镜头" if prefs.save(PREFS)==OK else "本次游戏中按 R 恢复镜头")

func toggle_ground()->void:
	pointing=false
	allow_ground=not allow_ground
	var prefs:=ConfigFile.new()
	prefs.load(PREFS)
	prefs.set_value("camera","ground",allow_ground)
	var note:="点地走动已打开" if allow_ground else "点地走动已关闭，按 WASD 走动"
	if prefs.save(PREFS)!=OK:note+="（仅本次）"
	sim.say(note)
	if ui.page=="时光":ui.rebuild()

func save_game()->void:
	# 留影跨一个渲染帧，存档必须等照片和手帐索引一起写完。
	if snapping:
		save_after_photo=true
		return
	if sim.save_at(user_save):sim.say("进度已保存到本机")
	else:sim.say("保存失败，原存档仍保留")

func load_game()->void:
	if snapping:
		sim.say("正在留影，请稍后再继续上次")
		return
	if sim.read_at(user_save):
		held.clear()
		ui.page=""
		ui.rebuild()
		ui.preview=-1
		ui.photo_ix=0
		bell_mark=sim.done.get("bell",-1.)
		sim.say("已继续上次的生活进度")
	else:sim.say("没有可用的生活存档")

func pause_game()->void:
	if sim.pace>0:
		previous_time=sim.pace
		sim.pace=0.
	else:sim.pace=previous_time

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		if arcade.active and not arcade.paused:arcade.toggle_pause()
		held.clear()
		pointing=false
		navigating=false

func _input(e:InputEvent)->void:
	if arcade.active:
		get_viewport().set_input_as_handled()
		arcade.command(e)
		return
	if e is InputEventKey and not e.pressed:held.erase(e.keycode)
	if e is InputEventMouseButton and not e.pressed:
		if e.button_index==MOUSE_BUTTON_RIGHT:navigating=false
		# 松手落在界面上时，GUI 会吃掉释放事件。
		if e.button_index==MOUSE_BUTTON_LEFT and get_viewport().gui_get_hovered_control()!=null:
			pointing=false

func street_controls()->bool:
	return not bird and not oblique and sim.actor().zone in [0,3] and not sim.actor().busy.begins_with("泡澡") and ui.page!="衣橱"

func orbit_street(turn:float,zoom:float)->void:
	var arm:=Vector2(distance,height_m-AIM)
	var angle:=clampf(arm.angle()+turn,.045,1.33)
	var length_m:=clampf(arm.length()+zoom,4.,15.)
	distance=cos(angle)*length_m
	height_m=minf(10.,AIM+sin(angle)*length_m)

func orbit_drag(delta:Vector2,pan:bool)->void:
	yaw-=delta.x*.007
	if pan:tilt=clampf(tilt+delta.y*.005,-1.,1.6)
	elif navigating and oblique and not bird:map_pitch=clampf(map_pitch+delta.y*.005,.36,1.33)
	elif navigating and street_controls():
		if delta.y!=0.:orbit_street(delta.y*.005,0.)
	elif navigating and not bird:lift(delta.y*.012)
	else:lift(-delta.y*(.024 if bird else .012))

func ground_enabled()->bool:
	return ui.page=="" and sim.actor().busy!="睡觉" and sim.story<=0.

func _unhandled_input(e:InputEvent)->void:
	if e is InputEventKey:
		if not e.pressed or e.echo or e.alt_pressed or e.meta_pressed:return
		if e.ctrl_pressed:
			if e.keycode==KEY_S:save_game()
			return
		if ui.page!="" and e.keycode in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_F]:return
		if north.active!="" and e.keycode not in [KEY_P,KEY_H,KEY_SPACE,KEY_F]:
			north.active=""
			if e.keycode==KEY_ESCAPE:return
		held[e.keycode]=true
		match e.keycode:
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:set_hero(e.keycode-KEY_1)
			KEY_TAB,KEY_V:bird=not bird
			KEY_C:toggle_view()
			KEY_R,KEY_HOME:reset_camera()
			KEY_Z:lift(-.1)
			KEY_X:lift(.1)
			KEY_G:
				if sim.actor().zone>=Shops.FIRST:shop_sit()
				else:toggle_ground()
			KEY_M:ui.toggle_menu()
			KEY_H:ui.visible=not ui.visible
			KEY_SPACE:pause_game()
			KEY_ENTER,KEY_KP_ENTER:shop_door()
			KEY_F:interact()
			KEY_B:ui.show_page("背包")
			KEY_J:ui.show_page("手帐")
			KEY_P:take_photo()
			KEY_ESCAPE:
				if not ui.visible:ui.show()
				elif ui.page!="":ui.show_page("")
				elif ui.expanded:ui.toggle_menu()
				elif sim.days.using!="" and sim.time<sim.days.until:sim.days.using=""
				elif sim.story>0:
					sim.story=0.
					sim.days.night.ending=false
				elif bird:bird=false
				else:sim.cancel()
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT:
			pointing=false
			navigating=e.pressed
			return
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var k:=1. if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1.
			pointing=false
			if e.shift_pressed or navigating:lift(k*.35)
			elif bird:bird_distance=clampf(bird_distance*exp(-.115*k),2.,24.)
			elif oblique:map_span=clampf(map_span-k*1.4,6.5,38.)
			elif street_controls():orbit_street(0.,-.78*k)
			else:distance=clampf(distance*exp(-.115*k),1.35,26.)
		if e.button_index==MOUSE_BUTTON_LEFT and not navigating:
			if e.pressed:
				touch_drag=e.device==InputEvent.DEVICE_ID_EMULATION
				orbit_left=false
				pointing=true
				dragged=false
				press_point=e.position
				gesture_pos=Vector2.INF
				queued=e.shift_pressed
			elif pointing:
				pointing=false
				if orbit_left or not ground_enabled():return
				if not dragged and not touch_drag and e.position.distance_to(press_point)>CLICK_RADIUS:return
				if not dragged:
					for i in 5:
						if not art.models[i].visible:continue
						var body:Vector3=art.models[i].position+Vector3.UP*.5*Art.RATIO[i]
						if camera.is_position_behind(body):continue
						var size:float=clampf(450./camera.position.distance_to(body),18.,86.)*Art.RATIO[i]
						if camera.projection==Camera3D.PROJECTION_ORTHOGONAL:size=get_viewport().get_visible_rect().size.y*.56*Art.RATIO[i]/camera.size
						if camera.unproject_position(body).distance_to(e.position)<size:
							set_hero(i)
							return
				if allow_ground or touch_drag:direct(e.position,queued or dragged,true)
	elif e is InputEventMouseMotion:
		if navigating:
			if not e.button_mask&MOUSE_BUTTON_MASK_RIGHT:navigating=false
			else:orbit_drag(e.relative,e.ctrl_pressed)
		elif pointing:
			if not e.button_mask&MOUSE_BUTTON_MASK_LEFT:pointing=false
			elif touch_drag or queued:
				if ground_enabled() and (touch_drag or allow_ground) and e.position.distance_to(press_point)>16:
					if direct(e.position,queued or dragged,false):dragged=true
			elif orbit_left or e.position.distance_to(press_point)>CLICK_RADIUS:
				orbit_drag(e.relative if orbit_left else e.position-press_point,e.ctrl_pressed)
				orbit_left=true

func direct(screen:Vector2,append:bool,last:bool)->bool:
	var zone:int=sim.actor().zone
	var ray:=camera.project_ray_normal(screen)
	if ray.y>=-.018:return false
	var p:=camera.project_ray_origin(screen)
	var hit:Vector3=p+ray*(((.06 if zone>=Shops.FIRST else [0.,.49,4.1,0.,.06,5.06][zone])-p.y)/ray.y)
	if camera.projection==Camera3D.PROJECTION_PERSPECTIVE and not touch_drag and not bird and hit.distance_to(p)>maxf(24.,distance*2.):return false
	var dest:=sim.nav.point(zone,Vector2(hit.x,hit.z),1.35 if touch_drag else .42)
	if not dest.is_finite():
		if last:sim.say("请点步道、房间空地或从地点栏选择")
		return false
	if dest.distance_to(gesture_pos)<(.32 if last else 1.45):return false
	sim.order(zone,dest,"路标",append)
	gesture_pos=dest
	return true

# 先走到桌边的可存档落脚点，入座偏移只施加到模型，不把导航点塞到家具里。
func shop_sit()->void:
	var a:=sim.actor()
	if a.zone<Shops.FIRST or sim.story>0. or sim.meeting:return
	if ui.page!="":ui.show_page("")
	if art.table_zone==a.zone:
		for i in art.diners:
			var steps:Array=sim.people[i].tasks
			if steps.size()==1 and steps[0].label==Art.TO_TABLE:sim.clear(i)
			elif steps.size()>1 and steps.back().label==Art.TO_TABLE:steps.pop_back()
		art.leave_table()
		sim.say("起身啦，继续逛逛吧。")
		return
	art.leave_table()
	art.table_zone=a.zone
	sim.manual=false
	sim.history.clear()
	for i in 5:
		var friend:Dictionary=sim.people[i]
		if friend.zone!=a.zone or friend.tasks.size()>=24:continue
		if friend.tasks.any(func(step):return step.z!=a.zone):continue
		art.diners[i]=-1.
		sim.queue(i,a.zone,Art.AISLE[i],Art.TO_TABLE)
	if art.diners.is_empty():
		art.leave_table()
		sim.say("还有别的行程，先办完再来坐吧。")
	else:sim.say("去窗边坐一会儿。坐好按 F 一起享用，G 起身。")

func shop_door()->void:
	if ui.page!="" or sim.story>0. or sim.days.night.playing() or sim.meeting:return
	var a:=sim.actor()
	if a.zone==0:
		var stall:=north.stall(a.p,CART_X)
		if stall!="" and Shops.nearby(a.p)<0:
			ui.shop=Sim.Pantry.Catalog.CART_NAMES[north.STALLS.find(stall)]
			ui.show_page("采买")
			return
		var room:=Shops.nearby(a.p)
		if room<0:return
		north.active=""
		sim.order(room,Shops.landing(room),"进 "+Sim.AREAS[room])
	elif a.zone==Shops.UPSTAIRS or Shops.is_stairs(a.zone,a.p):
		var up:bool=a.zone==Shops.DINER
		sim.order(Shops.UPSTAIRS if up else Shops.DINER,(Shops.landing(Shops.UPSTAIRS) if up else Vector2(4.89,6.44)),"上楼" if up else "下楼")
	elif a.zone>=Shops.FIRST:
		sim.order(0,Shops.street(a.zone),"回到店门口")

func by_window()->bool:
	if not near_name in north.SHOPS:return false
	var room:=Shops.nearby(sim.actor().p)
	if room<0:return true
	var delta:Vector2=sim.actor().p-Shops.street(room)
	return absf(delta.y if room in [22,23] else delta.x)>1.1

func interact()->void:
	if sim.story>0.:
		if sim.days.night.ending and sim.story>6.5 and sim.story<11.:sim.days.night.closer=true
		return
	if sim.days.night.playing() and sim.selected in sim.days.night.pair():
		sim.days.night.respond(sim)
		return
	var a:=sim.actor()
	if a.zone>=Shops.FIRST:
		ui.shop=Shops.cashier(a.zone)
		ui.show_page("采买")
	elif a.zone==0 and Sim.Plan.Walk.machine_at(a.p)>=0:
		ui.shop="自动贩卖机"
		ui.show_page("采买")
	elif a.zone==0 and north.active=="" and Shops.nearby(a.p)>=0 and not by_window():
		ui.shop=Shops.cashier(Shops.nearby(a.p))
		ui.show_page("采买")
	elif a.zone==0 and (north.active!="" or north.available(near_name)):
		north.toggle(sim,near_name)
		_update_view()
	elif arcade.near_lamp():arcade.switch_lamp()
	elif a.zone==0 and a.p.distance_to(Vector2(-49,-49.3))<3.1:sim.visit("电玩城")
	elif a.zone==4 and a.p.distance_to(Vector2(-49,-52.2))<2.8:sim.visit("电玩城广场")
	elif a.zone>=4 and near_name in ["上楼","下楼","一楼电梯","二楼电梯"]:
		sim.visit({"上楼":"上楼","下楼":"下楼","一楼电梯":"二楼电梯","二楼电梯":"一楼电梯"}[near_name])
	elif a.zone>=4 and near_name in ["双鼓舞台","选曲台","练习鼓","抓娃娃","气垫球","兑换台","合影亭","观景窗"]:
		arcade.enter(near_name)
	elif a.zone>=4:ui.show_page("出发")
	elif a.zone==0 and a.p.distance_to(Vector2(14,15.61))<1.8:sim.visit("玄关")
	elif a.zone==1 and a.p.distance_to(Vector2(14,12.9))<1.8:sim.visit("家门口")
	elif a.zone==1 and a.p.distance_to(Vector2(17,8.85))<1.85:sim.visit("游戏室")
	elif a.zone==2 and a.p.distance_to(Vector2(18.8,8.85))<1.85:sim.visit("楼梯")
	elif near_name in ["街角歇脚处","静雪花园"]:arcade.enter(near_name)
	elif near_name=="听雪亭":sim.visit("听雪亭",false,"拉铃","",.4,true)
	else:ui.show_page("生活")

func celebrate()->void:
	if sim.meeting:return
	sim.days.using=""
	sim.days.night.ending=false
	sim.story=0.
	sim.manual=false
	sim.history.clear()
	for i in 5:
		sim.clear(i)
		sim.queue(i,1,Sim.PARTY[i],"围炉","围炉","",.2)
	sim.pace=1.
	sim.meeting=true
	ui.page=""
	ui.rebuild()
	sim.say("大家在客厅集合，等最后一位到家")

func photo_path(id:String)->String:
	return "user://winter_album/"+id+".png"

func snow_subjects()->int:
	if not snow.visible or ui.page=="衣橱" or arcade.active:return 0
	var framed:=0
	for i in 5:
		if not art.models[i].visible:continue
		var face:Vector3=art.models[i].position+Vector3.UP*.75*Art.RATIO[i]
		var arm:=camera.position-face
		if not camera.is_position_in_frustum(face) or arm.length()>16.:continue
		if boom.available(boom.grids.street,face,arm)<arm.length()-.05:continue
		framed|=1<<i
	return framed

func take_photo()->void:
	if snapping:return
	if ui.preview>=7:
		sim.say("先选一套已经拥有的衣服吧")
		return
	if DisplayServer.get_name()=="headless":
		sim.say("请在图形试玩中拍照")
		return
	var folder:=ProjectSettings.globalize_path("user://winter_album")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		sim.say("无法建立相册目录")
		return
	snapping=true
	var hud:=ui.visible
	ui.hide()
	if arcade.active:arcade.hide()
	for dot in art.dots:dot.hide()
	for icon in art.icons:icon.hide()
	art.ring.hide()
	var id:=str(int(Time.get_unix_time_from_system()*1000.))
	var hit:=sim.days.in_frame(sim) and ui.page!="衣橱"
	var album:=sim.days
	var card:=album.earned_card(sim.minutes,snow_subjects())
	var label:String="%02d/%02d  %s   %s · %s"%[sim.month,sim.date,sim.clock_text(),Sim.HEROES[sim.selected],near_name if near_name!="" else Sim.AREAS[sim.actor().zone]]
	await RenderingServer.frame_post_draw
	var frame:=get_viewport().get_texture().get_image()
	ui.visible=hud
	if arcade.active:arcade.show()
	snapping=false
	var pending:=save_after_photo
	save_after_photo=false
	if album!=sim.days:return
	var saved:=frame!=null and frame.save_png(photo_path(id))==OK
	if saved:
		album.add_print(id,label,hit,card)
		ui.photo_ix=0
		if card>=0:sim.say(("★  " if hit else "")+"收下这场雪    ·    "+album.SNOW_CARDS[card])
		else:sim.say("拍到了！手帐里多了一颗星星" if hit else "拍好啦，打开手帐的留影页看看吧")
	else:
		sim.say("相片保存失败")
	if pending:
		save_game()
		if not saved:sim.say("相片保存失败，"+sim.message)
	ui.rebuild()
