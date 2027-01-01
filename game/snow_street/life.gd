extends "res://snow_street/stage.gd"
const Sim=preload("res://snow_street/life_state.gd")
const Shops=Sim.Plan.Shops
const Art=preload("res://snow_street/life_art.gd")
const PanelUI=preload("res://snow_street/life_menu.gd")
const SAVE="user://winter_life_1.cfg"
var sim:Sim
var art:=Art.new()
var chestnuts:=preload("res://snow_street/chestnut_stall.gd").new()
var neighbor_wardrobe:=preload("res://snow_street/winter_neighbors.gd").new()
var winter_sun:=preload("res://snow_street/winter_sun.gd").new()
var garden_art:=preload("res://snow_street/patch_garden_art.gd").new()
var craft_art:=preload("res://snow_street/family_craft_art.gd").new()
var market_art:=preload("res://snow_street/weekend_market_art.gd").new()
var tea_art:=preload("res://snow_street/tea_neighbours_art.gd").new()
var furniture_art:=preload("res://snow_street/family_furniture_art.gd").new()
var garden_corner_art:=preload("res://snow_street/garden_corner_art.gd").new()
var games_art:=preload("res://snow_street/home_games_art.gd").new()
var tent_view:=preload("res://snow_street/home_tent_view.gd").new()
var lounge:=preload("res://snow_street/lounge_corner.gd").new()
var skiing:=preload("res://snow_street/sofa_ski.gd").new()
var mobile_budget:=preload("res://snow_street/mobile_budget.gd").new()
var night_crowd:=preload("res://snow_street/street_yield.gd").new()
var tale:=preload("res://snow_street/tale.gd").new()
var story_log:=preload("res://snow_street/story_log.gd").new()
var fitting:=preload("res://snow_street/fitting.gd").new()
var outing:=preload("res://snow_street/outing.gd").new()
var yard:=preload("res://snow_street/snow_yard.gd").new()
var after:=preload("res://snow_street/afterword.gd").new()
var stats:=preload("res://snow_street/playtest.gd").new()
var title:=preload("res://snow_street/winter_opening.gd").new()
var welcome:=preload("res://snow_street/welcome.gd").new()
var keepsake:=preload("res://snow_street/tale_album.gd").new()
const Conversation=preload("res://snow_street/conversation.gd")
const SaveStore=preload("res://snow_street/save_store.gd")
var chatter:=preload("res://snow_street/chatter.gd").new()
var music:=preload("res://snow_street/winter_music.gd").new()
var eve:=preload("res://snow_street/eve_stage.gd").new()
var ui:=PanelUI.new()
var routes:=preload("res://snow_street/route_guard.gd").new()
var touch_walk:=preload("res://snow_street/touch_walk.gd").new()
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
var allow_ground:=can_toggle_ground()
var orbit_left:=false
var touch_drag:=false
var contact:=preload("res://snow_street/companion_touch.gd").new()
const PREFS:="user://winter_camera.cfg"
const CLICK_RADIUS:=7.
var user_save:=SAVE
var autosave:=preload("res://snow_street/winter_checkpoint.gd").new()
var browser:=preload("res://snow_street/winter_web.gd").new()
var save_guard:=preload("res://snow_street/save_guard.gd").new()
const SavePrompt=preload("res://snow_street/save_prompt.gd")
const SaveDesk=preload("res://snow_street/save_desk.gd")
var save_desk:SaveDesk
var recovery_errors:={}
var save_prompt:SavePrompt
var gesture_pos:=Vector2.INF
var bell_mark:=-1.
var contact_points:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
var boom:=preload("res://snow_street/camera_boom.gd").new()
var last_zone:=-1
var last_hero:=-1
var previous_time:=1.
var snapping:=false
var save_after_photo:=false
var _manual_expected:Variant=null
var near_name:=""
var north:=preload("res://snow_street/north_focus.gd").new()
var checkpoint:=[]
var display_home=preload("res://snow_street/family_furniture_display.gd").new()
var photo_wall:=preload("res://snow_street/photo_wall_view.gd").new()
var photo_library:=preload("res://snow_street/photo_wall_library.gd").new()
var tracks:=preload("res://snow_street/family_tracks.gd").new()
var interior:ShaderMaterial
var previous_page:=""
var changing:=0.
var stop_motion:=false
var closing:=false
var handles_close:=false
var accept_close:=true
var accept_back:=true
var arcade=preload("res://snow_street/arcade.gd").new()
var workshop:=preload("res://snow_street/workshop.gd").new()

func _ready()->void:
	has_swimmers=true
	compact_street=mobile_budget.active
	mobile_budget.start(self)
	super()
	sim=Sim.new(district.get_meta("paths"))
	yard.setup(self)
	add_child(art)
	art.setup(sim,district,$Rooms)
	interior=$Rooms.find_children("*","MultiMeshInstance3D")[0].material_override
	var inside_grid:=load_light_grid($Rooms,interior,true)
	art.water.material_override.set_shader_parameter("radiance_grid",inside_grid)
	art.water.material_override.set_shader_parameter("house_grid",true)
	var prefs:=ConfigFile.new()
	if prefs.load(PREFS)==OK:
		music.enabled=bool(prefs.get_value("sound","music",true))
		eve.audio=bool(prefs.get_value("sound","foley",true))
		chatter.enabled=bool(prefs.get_value("sound","chatter",eve.audio))
		allow_ground=can_toggle_ground() and bool(prefs.get_value("camera","ground",true))
		var values:Variant=prefs.get_value("camera","view",[])
		if values is Array and values.size()==4 and values.all(func(x):return x is float and is_finite(x)):
			checkpoint=values
			reset_camera()
	camera.far=260.
	camera.near=.08
	camera.fov=48.
	add_child(camera)
	var finish:=MeshInstance3D.new()
	finish.mesh=QuadMesh.new()
	finish.mesh.size=Vector2(2,2)
	ambience.shader=preload("res://snow_street/depth.gdshader")
	finish.material_override=ambience
	# 主视口的屏幕效果不参与试衣镜二次取景。
	finish.layers=preload("res://snow_street/dressing_mirror.gd").MAIN_ONLY
	finish.extra_cull_margin=16000
	finish.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(finish)
	add_child(eve)
	add_child(music)
	add_child(chatter)
	add_child(ui)
	add_child(routes)
	routes.game=self
	eve.invite.install(ui)
	ui.setup(self)
	browser.install(self)
	touch_walk.install(self)
	add_child(skiing)
	mobile_budget.install(self,finish)
	art.moments.setup(self)
	add_child(arcade)
	arcade.setup(self)
	add_child(workshop)
	display_home.setup(self)
	tale.setup(self)
	fitting.setup(self)
	lounge.install($Rooms/Lounge)
	preload("res://snow_street/kitchen_steps.gd").install($Rooms,art.supper.booster)
	winter_sun.install(self)
	garden_corner_art.install(self)
	if OS.has_feature("web"):browser.surface(interior,"HOME")
	mobile_budget.note("street.built")
	boom.index_scene(district)
	boom.index_scene($Rooms)
	_make_glints()
	garden_art.install(self)
	craft_art.install(self)
	market_art.install(self)
	tea_art.install(self)
	furniture_art.install(self)
	photo_wall.install(self)
	games_art.install(self)
	neighbor_wardrobe.install(self,winter_sun.joinery)
	chestnuts.setup(self,winter_sun.joinery)
	outing.setup(self)
	after.setup(self)
	keepsake.setup(self)
	add_child(story_log)
	arcade.round_finished.connect(stats.play)
	var regular_start:=get_tree().current_scene==self and "--free-life" not in OS.get_cmdline_user_args() and not get_tree().has_meta("visit_shop") and not get_tree().has_meta("visit_arcade")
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
		if fast:sim.say("穿过北口广场去二楼，到了鼓前"+("点「互动」" if ui.phone else "按 F"))
	if get_tree().has_meta("visit_shop"):
		var shop_id:int=get_tree().get_meta("visit_shop")
		get_tree().remove_meta("visit_shop")
		var door:=Shops.street(shop_id)
		for i in 5:sim.people[i].p=sim.position_for(0,door,i)
		if shop_id==Shops.DINER:interact()
		else:shop_door()
	_update_view()
	ui.render()
	touch_walk.sync_view(self)

	welcome.setup(self,false)
	get_viewport().size_changed.connect(_release_layout_press)
	if regular_start and not fast:
		handles_close=true
		accept_close=get_tree().auto_accept_quit
		accept_back=get_tree().quit_on_go_back
		get_tree().auto_accept_quit=false
		get_tree().quit_on_go_back=false
		# 先处理被断电、关页中断的替换，再让封面检查这两个独立家庭。
		var transfer:=SaveDesk.Transfer.new()
		transfer.world_paths=district.get_meta("paths")
		for path:String in [user_save,user_save.get_basename()+".daily.cfg"]:
			if not transfer.recover_pending(SaveDesk.Transfer.path_slot(path),path) or transfer.has_pending(path):
				recovery_errors[path]=transfer.last_error if not transfer.last_error.is_empty() else "请先检查本机存档，原件已保留。"
			elif not transfer.last_metadata.is_empty():browser.sync(false)
		if not recovery_errors.has(user_save):autosave.bind(user_save)
		title.open(self)

# 先落盘，再让混音线程处理最后一次 stop。离开封面、关窗口和安卓返回走同一个出口。
func request_quit()->void:
	if closing:return
	autosave.flush(self)
	# 网页仍在写入时先留住引擎、两份家庭进度和页面锁，允许重新保存或下载。
	if browser.hold_exit(self):return
	_finish_quit()

func _finish_quit()->void:
	if closing:return
	closing=true
	set_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)
	get_viewport().gui_disable_input=true
	music.finish()
	chatter.silence()
	eve.sound.stop_all()
	await get_tree().create_timer(.14,true,false,true).timeout
	if is_inside_tree():get_tree().quit()

func _exit_tree()->void:
	if handles_close:
		get_tree().auto_accept_quit=accept_close
		get_tree().quit_on_go_back=accept_back
	autosave.flush(self)
	browser.detach()
	mobile_budget.restore(self)
	if stats.enabled():stats.keep(true)

func set_hero(i:int)->void:
	if album_viewing():return
	interrupt_moment()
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
	if sim.days.river.host>=0 and sim.selected in sim.days.river.party:
		p=Vector3(Sim.Days.River.PAVILION.x,.05,Sim.Days.River.PAVILION.y)
	elif sim.days.river.fisher==sim.selected:
		p.x=lerpf(p.x,Sim.Plan.Walk.River.shore_x(p.z)+1.5,.41)
		p.y=lerpf(p.y,Sim.Plan.Walk.River.WATER_Y,.41)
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
var wash:=preload("res://snow_street/laundry_view.gd").new()
var shop_lighting:=preload("res://snow_street/shop_light.gd").new()

# 沙发的位置不变。翻绘本时让一位或两位读者的中点落在纸页左侧的空位。
# 用相机本体计算，不把上一帧的水平偏移叠到下一帧上。
func _reading_shift(normal:float)->float:
	var room=sim.days.furniture
	var readers:Array=room.reading.readers
	if not room.reading.active() or sim.selected not in readers or readers.is_empty():return normal
	var focus:=Vector3.ZERO
	for who:int in readers:
		var slot:int=room.seated(sim,who)
		if slot not in [0,1]:return normal
		focus+=room.SEATS[slot]
	focus=focus/readers.size()+Vector3.UP*.52
	return _sidebar_shift(focus,normal)

func _sidebar_shift(focus:Vector3,normal:float)->float:
	var screen:=get_viewport().get_visible_rect().size
	var edge:=ui.panel.get_global_transform_with_canvas().origin.x
	if screen.y<=0. or edge<=0. or edge>=screen.x:return normal
	var toward:=focus-camera.global_position
	var depth:float=-toward.dot(camera.global_basis.z)
	if depth<=camera.near:return normal
	var half_height:=depth*tan(deg_to_rad(camera.fov)*.5)
	return toward.dot(camera.global_basis.x)+(screen.x-edge)*half_height/screen.y

func _update_view(dt:float=0.)->void:
	tale.stage.release_visitors()
	var a:=sim.actor()
	var zone:int=a.zone
	art.preview=ui.preview if ui.page=="衣橱" else -1
	var indoors:=zone not in [0,3]
	art.update_table(zone)
	var center:=focus()
	var switched:=last_zone!=zone or last_hero!=sim.selected
	if last_zone!=zone:mobile_budget.crossing(self,last_zone,zone)
	if switched:
		changing=0.
		confined=indoors
		if OS.has_feature("web"):browser.surface(surface,"SHOP" if Shops.interior(zone) else "STREET")
		ambience.set_shader_parameter("floor_id",zone)
		surface.set_shader_parameter("visitor_zone",zone)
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
			if zone==Shops.LAUNDRY:yaw=-.545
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
	var parcel:=Vector3.INF
	if zone==1 and not (special or dressing or bird or together or snapping) and ui.page=="家庭厨房":
		parcel=art.left_meals.page_focus(sim,ui.kitchen_menu)
		if parcel.is_finite():special=true
	var walking:=not (special or dressing or bird or together)
	var overhead:bool=oblique and ui.page!="电视机" and not (zone>=Shops.FIRST and (ui.page=="采买" or order_zoom>0.)) and not bird and not dressing and (walking or a.busy.begins_with("泡澡"))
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
			if zone==1:
				# 两排柜子之间把镜头举过台面。退到客厅或转向门口时渐渐放平。
				var lane:=smoothstep(11.75,13.06,center.x)*(1.-smoothstep(17.58,18.46,center.x))
				var prep:=lane*(1.-smoothstep(4.08,5.48,center.z))*smoothstep(.1,.73,offset.z)
				var front:=lane*(1.-smoothstep(6.3,7.9,center.z))*smoothstep(5.,6.,center.z)*smoothstep(.1,.73,-offset.z)
				var over:=maxf(prep,front)
				center.y+=.065*over
				# 靠边时越过砧板，靠墙时保留人物和灶台的围合感。
				var gap:=maxf(4.16-center.z,center.z-6.10)
				var room:=smoothstep(.3,1.65,gap)
				look=lerpf(look,minf(look,lerpf(1.22,3.08,room)),over)
				camera.fov+=lerpf(15.,6.,room)*over
				height=lerpf(height,maxf(height,base_height+3.63-center.y-height_m+focus_y),over)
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
	var seated:bool=art.table_zone==zone and art.diners.get(sim.selected,-1.)>=0.
	if (zone>=Shops.FIRST or seated) and not (bird or overhead or dressing):
		center.x=lerpf(center.x,6.,.42)
		center.z=lerpf(center.z,3.6,.38)
		if zone==Shops.TAILOR:
			center=sim.at(sim.selected).lerp(Vector3(3.46,.06,2.08),.58)+Vector3.UP*.86
		if seated:
			var desk:=Shops.table(zone)
			center=Vector3(desk.x,1.04,desk.y-.18)
		if zone==Shops.LAUNDRY:
			center.x=lerpf(center.x,6.18,.34)
			center.z=lerpf(center.z,3.42,.47)
		var reach_scale:=.95 if seated else 1.32 if zone==Shops.LAUNDRY else 1.38
		target=center+offset*clampf(look*reach_scale,2.,8.5)+Vector3.UP*maxf(2.65,height+(.34 if seated else 1.13))
		if zone==Shops.TAILOR:target=center+offset*clampf(look*.95,2.18,5.95)+Vector3.UP*clampf(height,1.21,3.42)
	if zone==Shops.LAUNDRY or wash.focus>=0:
		var shot:=wash.shot(self,dt,center,target,ui.page=="" and not (bird or overhead or dressing))
		center=shot[0]
		target=shot[1]
	var ordering:=zone>=Shops.FIRST and ui.page=="采买"
	var goal_zoom:=float(ordering)
	order_zoom=goal_zoom if switched or dt<=0. or ui.motion_off else move_toward(order_zoom,goal_zoom,dt*2.15)
	var zoom:=smoothstep(0.,1.,order_zoom)
	if zone>=Shops.FIRST and zoom>0.:
		var aspect:=get_viewport().get_visible_rect().size.aspect()
		var cx:=Shops.counter_x(zone)
		center=center.lerp(Vector3(cx+.41*aspect,1.34,1.08),zoom)
		target=target.lerp(Vector3(cx+.15,1.92,3.4),zoom)
		tilt*=1.-zoom
	# 从中庭上方看向折返梯。转过平台时抬高机位，避开墙和最小的 Yesbi 头前的扶手。
	if zone in [4,5] and a.stair>=0. and not bird and not dressing:
		var step:=sim.at(sim.selected)
		var rise:=smoothstep(.3,4.8,step.y)
		var crossing:=smoothstep(-37.5,-35.4,step.x)
		var turn_in:=smoothstep(0.,1.46,minf(step.y-.06,5.06-step.y))
		center=step+Vector3.UP*.4
		center=center.lerp(Vector3(-36.45,2.91,-62.3),.26*turn_in)
		var walk_eye:=step+Vector3(-5.46,3.9,1.57)
		var landing_eye:=Vector3(-41.7+crossing*3.3,8.34+rise*2.32,-58.7+(step.z+62.3)*.44)
		target=walk_eye.lerp(landing_eye,turn_in)
		camera.fov=48.-turn_in*5.
		tilt=0.
	# 沿当前梯段看，走到平台才横移越过中隔板。踏板高度逐级变化，取景改用连续的行程。
	if zone in [1,2] and a.stair>=0. and not bird and not dressing:
		var stair_point:=sim.at(sim.selected)
		var progress:float=3.-a.stair if zone==2 else a.stair
		var across:=smoothstep(.87,2.13,progress)
		var rise:=smoothstep(.08,.96,progress)+smoothstep(2.04,2.92,progress)
		var turn:=smoothstep(8.85,12.7,stair_point.z)
		# 从梯井内顺着中隔板看。下行收尾从西侧看落点，给已经下梯的伙伴让出视线。
		var upper_run:=smoothstep(1.95,2.96,progress)
		var foot:float=1.-smoothstep(.08,.58,progress) if zone==2 else 0.
		center=Vector3(lerpf(17.25,18.19,across),1.09+rise*1.72,lerpf(9.76+.72*foot,11.26,turn))
		target=Vector3(17.76-1.32*foot+.97*upper_run+.12*sin(yaw),5.85+1.13*turn+.9*upper_run,13.5+.1*turn)
		camera.fov=46.+turn*4.+foot*2.
	if walking and not overhead and tale.moving and ui.page=="":
		if a.stair<0. and zone==2 and tale.st.key=="hearth":
			var group:=tale.stage.hall_group(center,target)
			center+=group
			target+=group
		target=tale.stage.travel_camera(tale.st.key,zone,center,target)
	var book_view:=false
	if walking and not overhead and not tale.moving and not (arcade.active or yard.active or eve.active or workshop.active or fitting.active):
		# 避开夜市前排的高灯箱。合影和游玩都沿用当前朝向和缩放。
		var m:=sim.days.market
		var opening:=ui.page=="周末集市" and m.destination>=0 and m.traveler==sim.selected
		var stall:int=m.destination if opening else m.cart
		if zone==0 and stall>=0 and (opening or m.owner==sim.selected) and Sim.Days.Market.spot(sim)==stall:
			center=Vector3(Sim.Days.Market.X[stall],.96,-45.19)
			var angle:=yaw+.24
			target=center+Vector3(sin(angle),0.,cos(angle))*clampf(look*.82,2.65,5.45)+Vector3.UP*clampf(height-.33,1.,3.95)
			camera.fov=57.
			tilt=0.
		elif zone==0 and sim.days.river.host>=0 and sim.selected in sim.days.river.party:
			target=center+offset*clampf(look*.78,2.5,4.45)+Vector3.UP*clampf(height-.85,.72,4.1)
			camera.fov=51.
			tilt=0.
		elif zone==1 and sim.days.furniture.seated(sim,sim.selected)>=0:
			book_view=ui.page=="家居布置" and ui.visible and not snapping and sim.days.furniture.reading.active()
			center=Vector3(2.43,1.39,10.42)
			target=center+offset*clampf(look*.64,1.72,2.8)+Vector3.UP*clampf(height-.9,.8,2.1)
			target.z=clampf(target.z,9.31,13.29)
			target.x=clampf(target.x,.62,5.48)
			camera.fov=63.
			if book_view:
				# 阅读时仍使用沙发前面的取景区，避开背后柜体。留出帽檐和书页两侧的空隙。
				var duo:bool=sim.days.furniture.reading.readers.size()>1
				var radius:=clampf(look*.66,2.76 if duo else 2.32,2.82)
				camera.fov=68. if duo else 64.
				target=center+offset*radius+Vector3.UP*clampf(height-1.21,1.02,1.52)
				# 单人读左座时画幅向左偏，长镜臂会穿进电视边框。把眼位留在屏幕前。
				target.z=clampf(target.z,9.31,13.24 if duo else 12.30)
				target.x=clampf(target.x,.62,5.48)
			if ui.page!="电视机":tilt=0.
			special=true
	lounge.sync(self,dt)
	# 从沙发后面拍到电视和观众。关页后沿用玩家的原取景。
	var film_view:=zone==1 and ui.page=="电视机" and ui.visible and not snapping \
			and lounge.film.step>=lounge.film.Step.PICK
	if film_view:
		var film_shot:=lounge.film_menu.shot(self)
		target=film_shot[0]
		center=film_shot[1]
		special=true
	# 以侧面交代手、餐具和床沿。临时取景不写回转角和远近，手动转镜或俯视优先。
	if a.busy in Sim.Housework.CHORES and not a.tasks.is_empty() and ui.page=="" and walking and not overhead:
		var progress:=art.supper.phase(a)
		var side:=1.-smoothstep(.16,.91,absf(angle_difference(0.,yaw)))
		var blend:=float(progress>=.17 and progress<=.86) if ui.motion_off else Art.Bath.band(progress,0.,.24,.75,1.)
		blend*=side
		if blend>0.:
			var shot:=Sim.Housework.camera_for(a.busy)
			center=center.lerp(shot[0],blend)
			target=target.lerp(shot[1],blend)
			special=true
	if parcel.is_finite():
		var meal_shot:=art.left_meals.shot(self,parcel)
		center=meal_shot[0]
		target=meal_shot[1]
		camera.fov=40.
	if zone==1 and ui.page in ["饮料冰箱","零食台"]:
		var cooler:=ui.page=="饮料冰箱"
		target=Vector3(4.36,2.21,9.68) if cooler else Vector3(8.9,3.18,8.25)
		center=Vector3(5.29,1.53,12.52) if cooler else Vector3(8.18,1.22,11.61)
		camera.fov=53.
		special=true
	var snack_view := lounge.snack.who >= 0 and not (bird or overhead)
	if snack_view:
		var closeup := lounge.snack.shot(self)
		target = closeup[0]
		center = closeup[1]
		special = true
	# 只调整住宅普通跟拍。泡澡、家务和故事特写各自取景，不写回转镜或缩放。
	var bath_aim:=0.
	var home_walk:=walking and not (special or overhead or tale.moving) and zone in [1,2]
	if home_walk and center.x>14.:
		var entrance:=smoothstep(14.45,16.25,center.x)
		if zone==1:
			# 从下梯口退向厨房时先越过扶手端头，避免从第二段踏板背面看人。
			var rail:=entrance*smoothstep(7.12,8.52,center.z)*(1.-smoothstep(9.31,10.22,center.z))*smoothstep(.08,.58,offset.z)
			if rail>0.:
				center.y-=.25*rail
				var landing:=center+offset*minf(look,2.68)
				var end_post:=1.-smoothstep(.12,.94,absf(center.x-16.))
				landing.x=lerpf(minf(landing.x,maxf(17.56,center.x)),17.67,end_post)
				# 正对下梯落点往西侧让少许，避开近处隔板和远侧端柱。
				var entry:float=(1.-smoothstep(.15,.86,absf(center.x-17.)))*smoothstep(.75,1.,offset.z)
				landing.x-=.44*entry
				landing.z-=.49*entry
				landing.z=lerpf(landing.z,center.z+.51,end_post)
				# 扶手横木高 1.49 米，紧贴端柱时从同侧横木下方看，离开后恢复原高度。
				landing.y=lerpf(center.y+maxf(2.64,height_m-.62),1.34,end_post)
				target=target.lerp(landing,rail)
				camera.fov+=(7.+16.*end_post)*rail
		else:
			# 浴室矮墙在队尾前方。瞄准队伍脚下稍前，视线从墙上缘越过。
			var door:=entrance*(1.-smoothstep(6.62,8.68,center.z))
			var near_side:=door*smoothstep(-.2,.62,offset.z)
			center.y-=.32*near_side
			center.z+=minf(.45,tail*.33)*near_side
			target.y+=1.52*near_side
			camera.fov+=5.*near_side
			# 由浴池向梯井回看时，北墙和浴池限制了后退距离。抬高视线越过池沿，
			# 把远端画幅收在楼板上，避免从楼梯窗侧和上下层交界看见屋外。
			var bath_room:=door*smoothstep(16.,16.72,center.x)
			var back:=bath_room*smoothstep(-.16,.51,-offset.z)
			target.z=lerpf(target.z,maxf(target.z,1.54+.48*absf(offset.x)),bath_room)
			target.y+=1.78*back
			bath_aim=back
			# 西侧墙上的花洒离人很近，沿墙转时让出人前的空间。
			var side:=bath_room*smoothstep(.15,.86,-offset.x)
			target.x=lerpf(target.x,maxf(target.x,16.32),side)
			center.x+=.74*side
			center.z-=.16*back
			camera.fov+=5.*side*(1.-back)
			target.x=lerpf(target.x,minf(target.x,19.32),entrance*smoothstep(3.,4.,center.z))
	if zone==2 and a.busy.begins_with("泡澡") and not (bird or overhead):
		target.x=minf(target.x,19.42)
	if special or zone>=Shops.FIRST:
		boom.length_m=-1.
		camera.position=target
	else:
		camera.position=boom.follow(center,target,zone,dt,reset)
	# 按避障后实际臂长俯看，长臂避开窗下接缝，花洒旁的短臂不再叠加俯角。
	if bath_aim>0.:
		var arm:=camera.position-center
		var span:=Vector2(arm.x,arm.z).length()
		var slope:=clampf(arm.y/maxf(span,.01),1.31,1.63)
		center.y+=clampf(arm.y-span*slope,-1.16,1.)*bath_aim
	var reach:=camera.position.distance_to(center)
	var fixed_aim:=snack_view or ui.page in ["零食台","饮料冰箱"] or film_view or parcel.is_finite()
	camera.look_at(center if fixed_aim else center+Vector3.UP*tilt*minf(1.,reach/3.))
	var shift:=(.21 if dressing else .55 if ui.page!="" and not bird else .0)*minf(1.,reach/3.)
	if zone>=Shops.FIRST:shift=0.
	if book_view:shift=_reading_shift(shift)
	if film_view:shift=_sidebar_shift(center,shift)
	if parcel.is_finite():shift=_sidebar_shift(center,shift)
	var ease_shift:=changing>0. and not ui.motion_off and (not book_view or dt>0.)
	camera.h_offset=lerpf(camera.h_offset,shift,1.-exp(-dt*24.)) if ease_shift else shift
	tent_view.frame(self,dt)
	display_home.sync(self)
	photo_wall.sync(self)
	photo_wall.close_up(self)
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
	shop_lighting.update(art,surface,zone,sim.minutes,dusk)
	winter_sun.update(self,zone,dusk)
	# 入睡前炉火熄掉，清晨在烟囱里找礼物时，冷掉的木炭不能继续发亮。
	var burning:bool=sim.days.tale.key not in ["quilt","morning","hearth"]
	interior.set_shader_parameter("home_lights",Vector2(float(sim.tree_on),float(burning)))
	exhaust.set_shader_parameter("fireplace",burning)
	if ui.motion_off:exhaust.set_shader_parameter("seconds",0.)
	ambience.set_shader_parameter("winter_time",0. if ui.motion_off else clock)
	surface.set_shader_parameter("calm_water",ui.motion_off)
	art.windows.lighting(dusk)
	art.water.material_override.set_shader_parameter("night",dusk)
	if ui.motion_off:pool_shader.set_shader_parameter("seconds",0.)
	ambience.set_shader_parameter("halo_strength",lerpf(.26,.365,dusk) if indoors else lerpf(.43,.73,dusk))
	interior.set_shader_parameter("night",.17*dusk)
	if not indoors:night_crowd.update(self,dt)
	if not sim.days.portrait.is_empty():
		art.face_postcard(self,dt,dressing or together or bird or north.active!="" or arcade.active or yard.active or eve.active)
	art.paint(camera.position,zone,dressing)
	if parcel.is_finite():art.left_meals.look_at_meal(self,parcel)
	tracks.paint(self)
	if mobile_budget.active:mobile_budget.supper_view(self,zone)
	if switched and mobile_budget.active:mobile_budget.note("visibility zone=%d street=%d"%[zone,int(district.visible)])
	if zone in [1,2]:winter_sun.ceiling.visible=a.stair<0. and not (zone==1 and $Rooms/Upper.visible)
	fitting.sync(dt)
	keepsake.update()
	var tint:=Vector3(.975,.971,.983).lerp(Vector3(.714,.762,.924),dusk)
	if indoors:tint=Vector3(.987,.96,.932).lerp(Vector3(.984,.918,.863),dusk)
	if zone==3:
		tint=tint.lerp(Vector3(1.012,.938,.856),dusk*.92)
	elif zone==0:
		var near_terrace:=1.-smoothstep(1.78,4.75,a.p.distance_to(Shops.TERRACE))
		tint=tint.lerp(Vector3(1.046,.869,.722),near_terrace*(.63+.37*dusk))
	art.fill_light(Vector3.ONE if dressing else tint)
	tale.stage.lunch.sync(self)
	tale.frame(dt)
	if zone==0:yard.stage.display(self)
	garden_art.update(self)
	craft_art.update(self)
	market_art.update(self)
	tea_art.update(self)
	furniture_art.update(self)
	garden_corner_art.update(self,zone,dusk)
	if lounge.snack.who >= 0:lounge.snack.paint(self)
	if film_view:lounge.film_menu.hold(self)
	games_art.update(self)
	tent_view.paint(self)
	art.windows.reflect_friends(self,zone==1)
	chestnuts.update(self,dt,zone)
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
		snow.multimesh.visible_instance_count=roundi(lerpf(320.,620.,flurries) if mobile_budget.light else lerpf(795.,1430.,flurries))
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
	var corner:=lounge.spot(a)
	if photo_wall.nearby(sim):near_name=Sim.Days.Wall.PAGE
	if corner!="":near_name=corner
	if zone==4 and arcade.machine_at(a.p)>=0:near_name="抓娃娃"
	if zone==0 and a.p.y< -43.:
		var stall:=north.stall(a.p,CART_X)
		if stall!="":near_name=stall
	mobile_budget.prepared(self)

func on_north_crossing()->bool:
	if sim:
		for a in sim.people:
			if a.zone==0 and a.p.y> -65.46 and a.p.y< -58.54:return true
	return false

func _process(delta:float)->void:
	# 快门先取日期和入镜名单，渲染完成后才写相册、日记和回忆。这一帧不推进生活时钟。
	if managing_saves() or routes.visible or snapping:return
	# 演奏的时钟来自曲目，排练与暂停期间保留五人的原始进度和生活倍速。
	if ui.concert_menu.active():return
	touch_walk.frame(self,delta)
	if story_log.opened:return
	mobile_budget.frame(self,delta)
	if skiing.visible:
		skiing.advance(delta)
		return
	if title.active:
		title.frame(delta)
		return
	chatter.mix(self,delta)
	if chatter.phrase==null:Conversation.quiet(self)
	music.mix(self,delta)
	if welcome.active:return
	if not mobile_budget.active:autosave.tick(self,delta)
	_play_frame(delta)
	if mobile_budget.active:mobile_budget.checkpoint(self,delta)

func _play_frame(delta:float)->void:
	# 覆盖询问期间也要停住雪橇和近景，防止选完后保存到另一段。
	if confirming_save():return
	if stats.enabled():
		stats.tick(delta,sim.pace>0. and get_window().has_focus() and not (eve.active and eve.paused) and not (arcade.active and arcade.paused) and not (tale.sleigh.active and tale.sleigh.paused))
		var state=sim.days.tale
		stats.reach(state.ORDER.find(state.key)+1)
	if yard.active:
		yard.frame(minf(delta,.08))
		return
	if tale.sleigh.active:
		tale.sleigh.step(minf(.5,delta))
		return
	if outing.active:
		outing.frame(minf(delta,.08))
		return
	if after.echo.active:
		after.echo.frame(minf(delta,.08))
		return
	if fitting.active:
		fitting.pose(minf(delta,.08))
		return
	if not tale.guiding():eve.holiday.tick(self,delta)
	if eve.active:
		eve.step(delta)
		if eve.active and not eve.paused:Conversation.paint(self)
		return
	if eve.again and sim.actor().zone not in [1,2]:eve.again=false
	if arcade.active:
		if not art.moments.current.is_empty() or pointing:interrupt_moment()
		arcade.update_game(delta)
		return
	var dt:=minf(delta,.08)
	var dir:=Vector2.ZERO
	if not stop_motion and _page_clear() and not album_viewing() and sim.story<=0.:
		var keys:=Vector2(pressed(KEY_D,KEY_RIGHT)-pressed(KEY_A,KEY_LEFT),pressed(KEY_S,KEY_DOWN)-pressed(KEY_W,KEY_UP))
		if keys.length_squared()>0.:
			dir=keys.normalized().rotated(-yaw)*(5.35 if held.has(KEY_SHIFT) else 2.75)
		else:
			var touch_dir:Vector2=touch_walk.move_axis()
			if touch_dir!=Vector2.ZERO:
				dir=touch_dir.rotated(-yaw)*(5.35 if touch_walk.running else 2.75)
		yaw+=dt*1.6*(pressed(KEY_Q)-pressed(KEY_E))
		lift(dt*2.4*(pressed(KEY_X)-pressed(KEY_Z)))
	if quiet_neighbors!=ui.motion_off:
		quiet_neighbors=ui.motion_off
		last_time=-INF
	paused=sim.pace==0.
	if paused:tick(0.)
	else:
		var left:=dt*sim.pace
		while left>.00001:
			var span:=minf(.06,left)
			tick(span)
			sim.north_light=north_green
			sim.tracks_occupant=tracks.occupant(sim,self,dir)
			sim.update(span/sim.pace,dir,state.walk)
			sim.tracks_occupant=-1
			tracks.step(sim)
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
		if sim.waiting_for_supper().is_empty():
			sim.days.night.ending=false
			sim.days.night.closer=false
			sim.story=11.
			if not sim.days.daily_home():sim.tree_on=true
			sim.days.reunion(sim)
			for person in sim.people:person.face=0.
	if not tale.guiding():contact.step(self,dt)
	if tale.guiding():tale.step(dt)
	elif not sim.days.games.tent.active():art.moments.step(self,dt)
	_update_view(dt)
	ui.render()
	touch_walk.sync_view(self)
	ui.tick_subtitle(0. if paused else dt)
	Conversation.paint(self)
	fitting.arrived()
	after.step()
	yard.travel()
	if workshop.active:workshop.tick(dt)

func pressed(k:int,alt:=0)->int:return 1 if held.has(k) or held.has(alt) else 0

func album_viewing()->bool:
	return is_instance_valid(ui) and ui.has_method("album_view_open") and ui.album_view_open()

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
	var key:="点菜单里的「复位」" if ui.phone else "按 R "
	sim.say(key+"恢复这个跟随镜头" if prefs.save(PREFS)==OK else "本次游戏中"+key+"恢复镜头")

func toggle_sound(track:bool)->void:
	if track:
		music.enabled=not music.enabled
		if not music.enabled:music.silence()
	else:
		eve.audio=not eve.audio
		if not eve.audio:eve.sound.stop_all()
	save_audio()

func toggle_chatter()->void:
	chatter.enabled=not chatter.enabled
	if not chatter.enabled:chatter.silence()
	save_audio()

func save_audio()->void:
	var prefs:=ConfigFile.new()
	prefs.load(PREFS)
	prefs.set_value("sound","music",music.enabled)
	prefs.set_value("sound","foley",eve.audio)
	prefs.set_value("sound","chatter",chatter.enabled)
	if prefs.save(PREFS)!=OK:ui.notice("声音设置只在这次游戏里生效。")
	ui.rebuild()

# 与手机摇杆共用入口判定。ground_enabled 还供伙伴、实物互动和摇杆使用。
func can_toggle_ground()->bool:
	return not ui.phone

func toggle_ground()->void:
	if not can_toggle_ground():return
	pointing=false
	allow_ground=not allow_ground
	var prefs:=ConfigFile.new()
	prefs.load(PREFS)
	prefs.set_value("camera","ground",allow_ground)
	var note:="点地走动已打开" if allow_ground else "点地走动已关闭，按 WASD 走动"
	if prefs.save(PREFS)!=OK:note+="（仅本次）"
	sim.say(note)
	if ui.page=="时光":ui.rebuild()

func confirming_save()->bool:
	return is_instance_valid(save_prompt) and save_prompt.visible

func managing_saves()->bool:
	return is_instance_valid(save_desk) and save_desk.visible

func open_save_desk()->void:
	if confirming_save() or managing_saves() or closing or snapping or album_viewing():return
	if not is_instance_valid(save_desk):
		save_desk=SaveDesk.new()
		add_child(save_desk)
	save_desk.open()

func save_game()->void:
	if confirming_save() or managing_saves() or album_viewing():return
	# 留影跨一个渲染帧，存档必须等照片和手帐索引一起写完。
	if snapping:
		save_after_photo=true
		return
	_manual_expected=SaveStore.fingerprint(user_save)
	if save_guard.needs_confirmation(user_save):
		if save_guard.last_reason=="unreadable":
			_manual_expected=null
			ui.notice("原存档暂时读不出，这次没有覆盖。请稍后重试")
			return
		interrupt_moment()
		clear_gesture()
		held.clear()
		navigating=false
		if tale.sleigh.active:tale.sleigh.cancel_hold()
		if eve.active:eve.controls.reset(eve)
		if yard.active:yard.cancel_input()
		if outing.active:outing.cancel_input()
		if not is_instance_valid(save_prompt):
			save_prompt=SavePrompt.new()
			add_child(save_prompt)
			save_prompt.confirmed.connect(_confirm_save)
			save_prompt.cancelled.connect(_cancel_save)
		save_prompt.show_prompt(ui)
		return
	_write_progress()

func _cancel_save()->void:
	_manual_expected=null
	save_guard.cancel()

func _confirm_save()->void:
	# 询问期间可能有另一份试玩进程更新了这个档。
	var expected:Variant=_manual_expected
	_manual_expected=null
	if not save_guard.confirm(user_save):
		if save_guard.last_reason=="unreadable":
			ui.notice("原存档暂时读不出，这次没有覆盖。请稍后重试")
		else:
			ui.notice("存档已变化，这次没有覆盖。请重新选择")
		return
	_write_progress(expected)

func _write_progress(expected:Variant=null)->void:
	if expected==null and _manual_expected!=null:
		expected=_manual_expected
	_manual_expected=null
	if sim.save_at(user_save,0,tale.before_cut(),expected,350,Callable(autosave,"prepare_save")):
		save_guard.mark_current(user_save)
		var auto_ready:bool=autosave.manual_saved(user_save)
		# 在时光页第一次保存后，立即开放旁边的读档键。
		if ui.page=="时光":ui.rebuild()
		if OS.has_feature("web"):
			browser.sync(auto_ready or autosave.error.is_empty())
			if not auto_ready and not autosave.error.is_empty():ui.notice(autosave.error)
			elif browser.page==null:ui.notice("进度已写入本页，尚未确认浏览器保存。")
		else:ui.notice("进度已保存到本机" if auto_ready or autosave.error.is_empty() else autosave.error)
	elif sim.last_save_result==SaveStore.Result.CONFLICT:
		if SaveStore.fingerprint(user_save)==SaveStore.UNREADABLE:
			ui.notice("原存档暂时读不出，这次没有覆盖。请稍后重试")
		else:
			ui.notice("存档已变化，这次没有覆盖。请重新选择")
	elif sim.last_save_result==SaveStore.Result.BUSY:
		ui.notice("另一份进度正在写入，这次没有覆盖，请稍后再保存")
	else:ui.notice("保存失败，原存档仍保留")

func load_game(manual_only:=false)->void:
	if eve.active or outing.active or managing_saves():return
	if fitting.active:fitting.leave()
	if confirming_save():return
	if snapping:
		ui.notice("正在留影，请稍后再继续上次")
		return
	# 验档失败时保留正在操作的货单、试做进度和镜头。
	if not autosave.read(self,manual_only):
		ui.notice("还没有可用的手动存档" if manual_only else "没有可用的生活存档")
		return
	resume_loaded()

func resume_loaded()->void:
	mobile_budget.reset_supper_view()
	tracks.stop()
	routes.dismiss()
	yard.walking=false
	if autosave.loaded==user_save:save_guard.mark_current(user_save)
	autosave.begin(self,false)
	ui.expanded=false
	ui.photo_ix=0
	ui.show_page("") # 同正常关页一起收起试做台、清空点单和按键。
	clear_gesture()
	art.moments.reset()
	eve.again=false
	art.leave_table(false)
	bell_mark=sim.done.get("bell",-1.)
	# 同一间店也可能相隔一整天。第一帧按存档时钟和落脚点重新取景。
	dusk=-1.
	flurries=-1.
	previous_page=""
	last_zone=-1
	has_shop_return_yaw=false
	reset_camera()
	fitting.asked=-1
	wash.reset()
	after.reset()
	tale.loaded()
	ui.notice("最近的存档打不开，已接上前一次的进度。" if autosave.recovered else "已继续上次的生活进度")
	if arcade.active:
		arcade.leave() # 退出机台时会刷新镜头和界面。
	else:
		_update_view()
		ui.render()

func pause_game()->void:
	if sim.pace>0:
		previous_time=sim.pace
		sim.pace=0.
	else:sim.pace=previous_time

func clear_gesture()->void:
	touch_walk.cancel(self)
	contact.fingers.clear()
	contact.multiple=false
	dragged=false
	queued=false
	orbit_left=false
	touch_drag=false
	gesture_pos=Vector2.INF

func _release_layout_press()->void:
	# 窗口换向时可能收不到旧坐标系的松手；不能让它占着下一次触摸。
	if title.active:title.cancel_touch()
	if eve.active:eve.controls.reset(eve)
	if workshop.active:workshop.cancel_press()

func _notification(what:int)->void:
	if mobile_budget and what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_RESUMED]:
		mobile_budget.reset_supper_view()
	var interrupted:=what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]
	if photo_wall:
		if interrupted:photo_wall.interrupted=true
		elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_WM_WINDOW_FOCUS_IN]:
			photo_wall.interrupted=false
			photo_library.invalidate()
			photo_wall.invalidate()
			if ui and ui.page==Sim.Days.Wall.PAGE:ui.rebuild.call_deferred()
	if routes and routes.visible and (interrupted or what in [NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_WM_CLOSE_REQUEST]):
		routes.dismiss()
		if what==NOTIFICATION_WM_GO_BACK_REQUEST:return
	if what==NOTIFICATION_OS_MEMORY_WARNING and mobile_budget:
		mobile_budget.memory_warning(self)
		return
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and confirming_save():
		save_prompt._cancel()
		return
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and managing_saves():
		save_desk.back()
		return
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and story_log and story_log.back():return
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and tale:
		if snapping:return
		if ui.page=="小家音乐会":
			if ui.concert_menu.active() and not sim.days.games.concert.paused:ui.concert_menu.pause()
			else:ui.show_page("")
			return
		if tale.sleigh.active:
			tale.sleigh.back()
			return
		if eve.active:
			if not eve.capturing:eve.leave()
			return
		if yard.active:
			yard.close()
			return
		if outing.active:
			outing.leave()
			return
	if interrupted and tale and tale.sleigh.active:
		tale.sleigh.cancel_hold()
		if not tale.sleigh.paused:tale.sleigh.freeze()
	if skiing and skiing.visible:
		if what==NOTIFICATION_WM_GO_BACK_REQUEST:
			skiing.back()
			return
		if interrupted:skiing.freeze()
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and ui and not title.active:
		if welcome.active:
			welcome.dismiss()
			return
		if fitting.active:
			var back:=InputEventKey.new()
			back.keycode=KEY_ESCAPE
			back.pressed=true
			fitting.keypress(back)
			return
		if after.echo.active:
			after.echo.leave()
			return
		if workshop.active:
			workshop.close()
			return
		if arcade.active:
			if arcade.picker.command(arcade,KEY_ESCAPE):return
			if arcade.phase in ["play","loading"] and not arcade.paused:arcade.toggle_pause()
			else:arcade.leave()
			return
		if ui.system_back():return
		if north.active!="":
			north.active=""
			return
		if tale.visible():
			tale.leave()
			return
		if sim.days.river.fisher>=0:
			sim.days.river.stop(sim)
			return
		if sim.days.river.host>=0:
			sim.days.river.clear_mat(sim)
			return
	if handles_close and what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_WM_GO_BACK_REQUEST]:
		request_quit()
		return
	if what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_GO_BACK_REQUEST,NOTIFICATION_APPLICATION_FOCUS_OUT] and autosave and not managing_saves():
		if mobile_budget:mobile_budget.note("system.event id=%d"%what)
		autosave.flush(self)
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED] and stats and stats.enabled():
		stats.keep(true)
	if interrupted:
		lounge.snack.stop()
		if title.active:title.cancel_touch()
		if eve.active:eve.freeze(true)
		if workshop.active:workshop.cancel_press()
		if arcade.active and not arcade.paused:arcade.toggle_pause()
		if sim and sim.days:sim.days.habits.lost.interrupt()
		interrupt_moment()
		clear_gesture()
		contact.last_screen=-1
		held.clear()
		navigating=false

func _input(e:InputEvent)->void:
	if managing_saves():return
	if ui.concert_menu.active():
		if e is InputEventKey:
			if e.pressed and not e.echo and e.keycode in [KEY_ESCAPE,KEY_SPACE]:ui.concert_menu.pause()
			get_viewport().set_input_as_handled()
		return
	if routes.visible:
		if routes.intercept(e):get_viewport().set_input_as_handled()
		return
	if touch_walk.handle(self,e):
		get_viewport().set_input_as_handled()
		return
	if confirming_save():return
	if story_log.intercept(e):
		get_viewport().set_input_as_handled()
		return
	if skiing.visible:
		get_viewport().set_input_as_handled()
		skiing.command(e)
		return
	if yard.active:
		if e is InputEventKey or e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventMouse:
			get_viewport().set_input_as_handled()
			yard.command(e)
		return
	if title.active:
		title.touch(e)
		return
	if tale.sleigh.active:
		if e is InputEventKey:
			get_viewport().set_input_as_handled()
			tale.sleigh.keypress(e)
		elif tale.sleigh.skip_input(e):get_viewport().set_input_as_handled()
		return
	if welcome.active:
		if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			welcome.dismiss()
		return
	if outing.active:
		if e is InputEventKey:
			get_viewport().set_input_as_handled()
			outing.keypress(e)
		return
	if after.echo.active:
		if e is InputEventKey:
			get_viewport().set_input_as_handled()
			after.echo.keypress(e)
		return
	if fitting.active:
		if e is InputEventKey:
			get_viewport().set_input_as_handled()
			fitting.keypress(e)
		return
	if eve.active:
		get_viewport().set_input_as_handled()
		eve.controls.command(eve,e)
		return
	# 相册大图模态期间不吃触点、不路由工坊/机台、不改按键表；左键与触屏照常交给大图 GUI。
	if album_viewing():
		if e is InputEventKey and not e.pressed:held.erase(e.keycode)
		return
	if e is InputEventScreenTouch:contact.observe(self,e)
	if workshop.active:
		get_viewport().set_input_as_handled()
		if not (e is InputEventMouse and contact.simulated(e)):workshop.command(e)
		return
	if arcade.active:
		get_viewport().set_input_as_handled()
		arcade.command(e)
		return
	if e is InputEventMouse and contact.simulated(e):return
	if e is InputEventKey and not e.pressed:held.erase(e.keycode)
	if e is InputEventMouseButton and not e.pressed:
		if e.button_index==MOUSE_BUTTON_RIGHT:navigating=false
		# 松手落在界面上时，GUI 会吃掉释放事件。
		if e.button_index==MOUSE_BUTTON_LEFT and get_viewport().gui_get_hovered_control()!=null:
			contact.cancel(self)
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

func pinch_zoom(scale:float)->void:
	if bird:bird_distance=clampf(bird_distance*scale,2.,24.)
	elif oblique:map_span=clampf(map_span*scale,6.5,38.)
	elif street_controls():
		# 沿当前视线伸缩，保留低机位。刚从室内带出的镜头若已超限，只允许往范围内收。
		var arm:=Vector2(distance,height_m-AIM)
		var length_m:=arm.length()
		var next_length:=clampf(length_m*scale,minf(length_m,4.),maxf(length_m,15.))
		arm=arm.normalized()*next_length
		distance=arm.x
		height_m=clampf(AIM+arm.y,.48,10.)
	else:distance=clampf(distance*scale,1.35,26.)

func _page_clear()->bool:
	# 收起时 page 先清空，面板在退场回调中才隐藏。
	return ui.page=="" and not ui.panel.visible

func ground_enabled()->bool:
	return _page_clear() and sim.actor().busy!="睡觉" and not sim.meeting and sim.story<=0.

func _unhandled_input(e:InputEvent)->void:
	if managing_saves() or routes.visible or ui.concert_menu.active():
		get_viewport().set_input_as_handled()
		return
	if story_log.opened:return
	if title.active or yard.active:
		get_viewport().set_input_as_handled()
		return
	if tale.sleigh.active:return
	if welcome.active:
		get_viewport().set_input_as_handled()
		return
	if fitting.active or after.echo.active or outing.active:
		get_viewport().set_input_as_handled()
		return
	if eve.active:
		get_viewport().set_input_as_handled()
		return
	if confirming_save():return
	# 兜底拦截一切漏过 GUI 的输入，确保不触发走路、点地、转镜、拍照、切人或二次 Esc 关手帐。
	if album_viewing():
		if e is InputEventKey and not e.pressed:held.erase(e.keycode)
		get_viewport().set_input_as_handled()
		return
	if workshop.active:return
	if e is InputEventMouse and contact.simulated(e):return
	if not e is InputEventKey and tale.point(e):return
	if e is InputEventScreenTouch:
		if e.pressed and not e.canceled and touch_walk.enabled:
			contact.fingers[e.index]=e.position
		if contact.multiple or e.canceled:return
		if e.pressed:
			contact.touch_id=e.index
			point_begin(e.position,true,false)
		elif contact.touch_id==e.index:
			contact.touch_id=-1
			point_end(e.position)
		return
	if e is InputEventScreenDrag:
		# 单指转镜时也要跟踪当前位置，第二指落下后才能用当下的间距开始缩放。
		if touch_walk.enabled:contact.pinch(self,e)
		if not contact.multiple and e.index==contact.touch_id and pointing:point_travel(e.position,e.relative,false)
		return
	if e is InputEventKey:
		if not e.pressed or e.echo or e.alt_pressed or e.meta_pressed:return
		interrupt_moment()
		if e.ctrl_pressed:
			if e.keycode==KEY_S:save_game()
			return
		if tale.keypress(e.keycode):return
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
				if sim.actor().zone>=Shops.FIRST or dining_id()==Shops.DINER:shop_sit()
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
				elif sim.days.river.fisher>=0:sim.days.river.stop(sim)
				elif sim.days.river.host>=0:sim.days.river.clear_mat(sim)
				elif sim.days.using!="" and sim.time<sim.days.until:sim.days.using=""
				elif sim.story>0:
					sim.story=0.
					sim.days.night.ending=false
				elif bird:bird=false
				else:sim.cancel()
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT:
			interrupt_moment()
			navigating=e.pressed
			return
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			interrupt_moment()
			var k:=1. if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1.
			pointing=false
			if e.shift_pressed or navigating:lift(k*.35)
			elif bird:bird_distance=clampf(bird_distance*exp(-.115*k),2.,24.)
			elif oblique:map_span=clampf(map_span-k*1.4,6.5,38.)
			elif street_controls():orbit_street(0.,-.78*k)
			else:distance=clampf(distance*exp(-.115*k),1.35,26.)
		if e.button_index==MOUSE_BUTTON_LEFT and not navigating:
			if e.pressed:point_begin(e.position,e.device==InputEvent.DEVICE_ID_EMULATION,e.shift_pressed)
			else:point_end(e.position)
	elif e is InputEventMouseMotion:
		if navigating:
			if not e.button_mask&MOUSE_BUTTON_MASK_RIGHT:navigating=false
			else:orbit_drag(e.relative,e.ctrl_pressed)
		elif pointing:
			if not e.button_mask&MOUSE_BUTTON_MASK_LEFT:
				contact.cancel(self)
				pointing=false
			else:point_travel(e.position,e.relative,e.ctrl_pressed)

func interrupt_moment()->void:
	contact.cancel(self)
	contact.cancel_pinch()
	contact.touch_id=-1
	pointing=false
	art.moments.halt()

func finish_consumed_touch(id:int)->void:
	if contact.touch_id==id and not contact.fingers.has(id):
		contact.touch_id=-1
		contact.cancel(self)
		pointing=false
		orbit_left=false

func point_begin(screen:Vector2,touch:bool,shift:bool)->void:
	touch_drag=touch
	orbit_left=false
	pointing=true
	dragged=false
	press_point=screen
	gesture_pos=Vector2.INF
	queued=shift and can_toggle_ground()
	contact.begin(self,screen)
	eve.invite.begin(self,screen)
	art.moments.halt()

func point_travel(screen:Vector2,delta:Vector2,ctrl:bool)->void:
	if contact.travel(self,screen):return
	if can_toggle_ground() and (touch_drag or queued):
		if ground_enabled() and (touch_drag or allow_ground) and screen.distance_to(press_point)>16.:
			if direct(screen,queued or dragged,false):dragged=true
		return
	if ui.phone and not touch_walk.enabled:return
	if orbit_left or screen.distance_to(press_point)>(16. if touch_drag else CLICK_RADIUS):
		orbit_drag(delta if orbit_left else screen-press_point,ctrl)
		orbit_left=true

func point_end(screen:Vector2)->void:
	if not pointing:return
	pointing=false
	if sim.story>6.5 and sim.story<11. and sim.days.night.ending and ui.page=="" and not dragged and not orbit_left and screen.distance_to(press_point)<=(18. if touch_drag else CLICK_RADIUS):
		if contact.pick(self,screen).get("id",-1)==1:sim.days.night.closer=true
	if orbit_left or not ground_enabled():
		orbit_left=false
		contact.cancel(self)
		return
	if contact.finish(self,screen):return
	if eve.invite.finish(self,screen):return
	if not dragged and sim.actor().zone==Shops.LAUNDRY and screen.distance_to(press_point)<=(18. if touch_drag else CLICK_RADIUS) and wash.tap(self,screen,queued):return
	if not dragged and not touch_drag and screen.distance_to(press_point)>CLICK_RADIUS:return
	if can_toggle_ground() and (allow_ground or touch_drag):direct(screen,queued or dragged,true)

func direct(screen:Vector2,append:bool,last:bool)->bool:
	if not can_toggle_ground():return false
	var zone:int=sim.actor().zone
	var ray:=camera.project_ray_normal(screen)
	if ray.y>=-.018:return false
	var p:=camera.project_ray_origin(screen)
	var hit:Vector3=p+ray*(((.06 if zone>=Shops.FIRST else [0.,.49,4.1,0.,.06,5.06][zone])-p.y)/ray.y)
	if zone==0:
		hit=Sim.Swim.pick(p,ray,hit)
		if hit.z>7. and hit.z<17. and hit.x>Sim.Plan.Walk.River.shore_x(hit.z)+Sim.Plan.Walk.River.wade_width(hit.z)+.012:
			if last:sim.say("留在浅水湾吧，这里就能游一圈。")
			return false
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
func dining_id()->int:
	var a:=sim.actor()
	if a.zone==0:return Shops.DINER if Shops.nearby(a.p)==Shops.DINER else -1
	return a.zone if Shops.interior(a.zone) and Shops.has_table(a.zone) else -1

func can_sit()->bool:
	var id:=dining_id()
	return id>=0 and sim.open(Shops.cashier(id)) and not sim.meeting and sim.story<=0. and not sim.days.night.playing()

func shop_sit(everyone:=false)->void:
	if sim.actor().zone==Shops.LAUNDRY and ui.page=="":
		wash.approach(sim)
		return
	interrupt_moment()
	var a:=sim.actor()
	if sim.story>0. or sim.meeting or sim.days.night.playing():return
	if art.table_zone==a.zone and art.diners.has(sim.selected):
		if ui.page!="":ui.show_page("")
		art.leave_table()
		sim.say("起身啦，继续逛逛吧。")
		return
	if not can_sit():
		var id:=dining_id()
		if id<0:
			sim.say("这里可以挑好带走。")
		else:
			var opens:int=Sim.Pantry.Catalog.hours(Shops.cashier(id))[0]
			sim.say("还没开门，今天 %02d:00 再来吧。"%opens if sim.minutes<opens*60 else "打烊啦，明天再来吧。")
		return
	if ui.page!="":ui.show_page("")
	art.leave_table()
	art.table_zone=a.zone
	sim.manual=false
	sim.history.clear()
	for i in 5:
		var friend:Dictionary=sim.people[i]
		if a.zone==0 and ((not everyone and i not in sim.team(sim.selected)) or friend.p.distance_to(Shops.TERRACE)>9.):continue
		if friend.zone!=a.zone or friend.tasks.size()>=24:continue
		if friend.tasks.any(func(step):return step.z!=a.zone):continue
		art.diners[i]=-1.
		sim.queue(i,a.zone,Shops.aisle(a.zone,i),Art.TERRACE_SEAT if a.zone==0 else Art.TO_TABLE)
	if art.diners.is_empty():
		art.leave_table()
		sim.say("还有别的行程，先办完再来坐吧。")
	else:sim.say("去灯笼下坐吧。" if a.zone==0 else "去窗边坐坐。")

func shop_door()->void:
	if ui.page!="" or sim.story>0. or sim.days.night.playing() or sim.meeting:return
	if sim.actor().zone==Shops.TAILOR:
		fitting.asked=-1
		sim.order(0,Shops.TAILOR_STREET,"回到裁缝铺门口")
		return
	if fitting.nearby()!=-1:
		fitting.use()
		return
	var a:=sim.actor()
	if a.zone==0:
		var stall:=north.stall(a.p,CART_X)
		if stall!="" and Shops.nearby(a.p)<0:
			ui.shop=Sim.Pantry.Catalog.CART_NAMES[north.STALLS.find(stall)]
			ui.show_page("采买")
			return
		var room:=Shops.nearby(a.p)
		if not Shops.interior(room):return
		north.active=""
		sim.order(room,Shops.landing(room),"进 "+Sim.AREAS[room])
	elif a.zone>=Shops.FIRST:
		sim.order(0,Shops.street(a.zone),"回到店门口")

func by_window()->bool:
	if not near_name in north.SHOPS:return false
	var room:=Shops.nearby(sim.actor().p)
	if room==Shops.DINER:return false
	if room<0:return true
	var delta:Vector2=sim.actor().p-Shops.street(room)
	return absf(delta.y if room in [22,23] else delta.x)>1.1

func interact()->void:
	if skiing.visible:return
	if album_viewing():return
	if sim.story>0.:
		if sim.days.night.ending and sim.story>6.5 and sim.story<11.:sim.days.night.closer=true
		return
	if sim.days.night.playing() and sim.selected in sim.days.night.pair():
		sim.days.night.respond(sim)
		return
	if tale.visible():
		tale.advance_dialogue()
		return
	if sim.days.duet.state=="invited" and sim.days.duet.action=="invite" and sim.days.duet.at_home(sim):
		after.answer_duet("answered")
		return
	if ui.games_menu.local(ui):return
	if yard.nearby():
		yard.visit()
		return
	if sim.swim.play(sim):return
	if ui.river_menu.local(ui):return
	if Sim.Days.Mail.near(sim):
		ui.show_page("家门信箱")
		return
	if north.active=="" and Sim.Days.Market.shortcut(sim):
		ui.show_page("周末集市")
		return
	if Sim.Days.Garden.near(sim.actor()) and sim.days.purse.unlocked:
		ui.show_page("后院菜园")
		return
	if fitting.nearby()!=-1:
		fitting.use()
		return
	if sim.actor().zone==Shops.TAILOR:
		return
	if tale.dawn.near:
		tale.dawn.ring()
		return
	if keepsake.nearby():
		keepsake.open()
		return
	var episode:=eve.nearby()
	if episode!="":
		eve.start(episode)
		return
	var a:=sim.actor()
	var spot:=lounge.spot(a)
	if a.zone==1 and ui.visible and spot=="" and (not sim.days.tale.active() or sim.days.tale.away):
		if photo_wall.nearby(sim):
			ui.show_page(Sim.Days.Wall.PAGE)
			return
		if near_name=="冰箱":
			ui.kitchen_menu.open_fridge(ui)
			return
		if near_name=="餐桌":
			ui.kitchen_menu.open_table(ui)
			return
		if sim.days.daily_home():
			match near_name:
				"沙发","客厅":
					sim.days.furniture.section="落座" if near_name=="沙发" else ""
					ui.show_page("家居布置")
					return
				"圣诞树":
					if not sim.actor().tasks.is_empty():
						sim.say("等手头的事忙完再拨树灯吧")
						return
					if sim.queue(sim.selected,1,a.p,"点树灯","点树灯","",.7):
						sim.say("关上树灯" if sim.tree_on else "点亮树灯")
					return
	if spot=="电视机":
		lounge.open_tv(self)
	elif spot!="":
		ui.show_page(spot)
	elif a.zone>=Shops.FIRST:
		if a.zone==Shops.LAUNDRY and wash.use(self):return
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
	elif a.zone in [4,5] and near_name in ["一楼电梯","二楼电梯"]:
		ui.ride_lift("二楼电梯" if near_name=="一楼电梯" else "一楼电梯")
	elif a.zone>=4 and near_name in ["上楼","下楼"]:
		sim.visit(near_name)
	elif a.zone>=4 and near_name in ["双鼓舞台","选曲台","练习鼓","抓娃娃","气垫球","兑换台","合影亭","观景窗"]:
		arcade.enter(near_name)
		after.pair(sim.days.purse.quest)
	elif a.zone>=4:ui.show_page("出发")
	elif a.zone==0 and a.p.distance_to(Vector2(14,15.61))<1.8:sim.visit("玄关")
	elif a.zone==1 and a.p.distance_to(Vector2(14,12.9))<1.8:sim.visit("家门口")
	elif a.zone==1 and a.p.distance_to(Vector2(17,8.85))<1.85:sim.visit("游戏室")
	elif a.zone==2 and a.p.distance_to(Vector2(18.8,8.85))<1.85:sim.visit("楼梯")
	elif near_name in ["街角歇脚处","静雪花园"]:arcade.enter(near_name)
	elif near_name=="厨房" and (not sim.days.tale.active() or sim.days.tale.away):ui.show_page("家庭厨房")
	elif near_name=="听雪亭":sim.visit("听雪亭",false,"拉铃","",.4,true)
	else:ui.show_page("生活")

func celebrate()->void:
	if sim.meeting or sim.story>0.:return
	if tale.guiding() and tale.dinner_pending():
		if not sim.has_route(range(5)):_call_home()
		return
	var plan:=sim.days.supper_plan(sim)
	var title_text:="叫大家回家团聚？"
	if not plan.is_empty():
		var food:=sim.days.party_food(sim)
		title_text="招待"+Sim.Days.Ledger.name_of(sim.days.guest)+(" · "+food if food!="" else " · 空手团聚")
	routes.ask(title_text,range(5),_call_home)

func _call_home()->void:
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

func photo_subjects()->int:
	return PanelUI.AlbumView.photo_subjects(self)

func snow_subjects()->int:
	return photo_subjects() if snow.visible else 0

func take_photo()->void:
	if eve.active:
		eve.capture(false)
		return
	if album_viewing():return
	if snapping:return
	interrupt_moment()
	if ui.preview>=7:
		ui.notice("先选一套已经拥有的衣服吧")
		return
	if DisplayServer.get_name()=="headless":
		ui.notice("请在图形试玩中拍照")
		return
	var folder:=ProjectSettings.globalize_path("user://winter_album")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		ui.notice("无法建立相册目录")
		return
	snapping=true
	story_log.entry.hide()
	var hud:=ui.visible
	var everyday:bool=ui.page=="" and not yard.active and not arcade.active and not workshop.active and sim.story<=0. and not sim.meeting and not sim.days.night.playing() and art.table_zone<0
	var photographer:=sim.selected
	var place:int=sim.actor().zone
	ui.hide()
	if arcade.active:arcade.hide()
	for dot in art.dots:dot.hide()
	for icon in art.icons:icon.hide()
	art.ring.hide()
	var stamp:=int(Time.get_unix_time_from_system()*1000.)
	var album:=sim.days
	var framed:=photo_subjects()
	album.bonds.prepare_photo(self,framed)
	# 合照可能改变站姿。人物星标、雪景卡和双人回忆统一按最终入镜者判定。
	framed=photo_subjects()
	var hit:=PanelUI.AlbumView.photo_hit(sim,framed)
	var card:=album.earned_card(sim.minutes,framed if snow.visible else 0)
	var subject:String=near_name if near_name!="" else Sim.area_name(place)
	if everyday and place==3:
		var portrait:String=garden_art.portrait_title(sim,framed,camera)
		if portrait!="":subject=portrait
	var label:String="%02d/%02d  %s   %s · %s"%[sim.month,sim.date,sim.clock_text(),Sim.HEROES[photographer],subject]
	if yard.active:label="前院   ·   "+ui.scene_clock()+"   ·   我们有六个啦"
	if sim.story>0. and sim.days.night.ending:label="围炉   ·   "+ui.scene_clock()+"   "+Sim.HEROES[sim.selected]+" · 平安夜"
	await RenderingServer.frame_post_draw
	var frame:=get_viewport().get_texture().get_image()
	ui.visible=hud
	if arcade.active:arcade.show()
	snapping=false
	var pending:=save_after_photo
	save_after_photo=false
	if album!=sim.days:return
	var id:=photo_library.save_print(self,album,frame,stamp,label,hit,card)
	var saved:=id!=""
	if saved:
		album.diary.add_photo(sim,id,framed)
		album.bonds.photo(sim,id,framed)
		if everyday and photographer==sim.selected and place==sim.actor().zone:art.moments.notice_photo(self)
		ui.photo_ix=0
		if card>=0:ui.notice(("★  " if hit else "")+"收下这场雪    ·    "+album.SNOW_CARDS[card])
		elif album.tracking and album.in_frame(sim) and not hit:
			ui.notice("照片已收好。"+Sim.HEROES[photographer]+" 被挡住了，换个角度再拍一张吧。")
		else:ui.notice("拍到了！手帐里多了一颗星星" if hit else "拍好啦，去手帐的「相册」看看吧")
	else:
		ui.notice("相片保存失败")
	if pending:
		save_game()
		if not saved:ui.notice("相片保存失败，"+sim.message)
	ui.rebuild()
