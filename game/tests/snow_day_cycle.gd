extends SceneTree
## life.tscn 全图环境自动复核（GLM 独立测试单）。headless 纯状态断言：不测像素、
## 不读玩家存档、不依赖画质参数。覆盖本轮新装 winter_sun 的直射与阴影、surface 与
## interior 双材质、屏幕后期分区、住宅顶盖切区、相机投影开关、昼夜渐变、减少动态
## 时的水面时钟、店铺光照缓存 A→街→B→街→C→街→B。证据只写 verify 目录。
const Shops=preload("res://snow_street/shop_plan.gd")
const OUT:="res://builds/verify/day_cycle_test24/"
var game
var bad:=0
var n:=0
var rows:=PackedStringArray()

func ck(ok:bool,label:String)->void:
	n+=1
	if not ok:
		bad+=1
		printerr("FAIL ",label)

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "verify" in OS.get_user_data_dir().replace("\\","/"):
		printerr("只接受后台隔离运行：--headless --audio-driver Dummy，APPDATA 指到 verify 目录。")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	run.call_deferred()

func put(step:String)->void:
	rows.append("%s\t区%d\t%.2f时\tdusk%.3f\t夜色%.3f\t顶盖%d\t投影%d\t后期钟%.2f\t缓存%s"%[step,game.sim.actor().zone,game.sim.minutes/60.,game.dusk,float(game.surface.get_shader_parameter("night")),int(game.winter_sun.ceiling.visible),game.camera.projection,float(game.ambience.get_shader_parameter("winter_time")),game.shop_lighting.volumes.keys()])

func settle(hour:float)->void:
	# 读档和快进跨黄昏时渐变要追上时钟：这里用逐帧 dt 走真实收敛，不直接改 dusk。
	game.sim.minutes=hour*60.
	var goal:=1.-smoothstep(308.,402.,game.sim.minutes)+smoothstep(1070.,1170.,game.sim.minutes)
	for i in 90:
		game._update_view(.08)
		if absf(game.dusk-goal)<.002:break
	ck(absf(game.dusk-goal)<.002,"%.0f时 dusk 收敛"%hour)

func go(z:int,p:Vector2,step:String)->void:
	ck(game.sim.nav.allows(z,p),"%s 落点可走"%step)
	for i in 5:
		var a:Dictionary=game.sim.people[i]
		game.sim.clear(i)
		a.zone=z
		a.p=game.sim.position_for(z,p,i)
		a.face=0.
		a.stair=-1.
		a.moving=false
	game._update_view()
	put(step)

func run()->void:
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.ui.hide()
	game.sim.date=25;game.sim.time=8.1;game.flurries=-1.
	var key:DirectionalLight3D=game.winter_sun.key
	ck(key is DirectionalLight3D and key.is_inside_tree() and key.shadow_enabled,"winter_sun 装进真实场景且投射阴影")
	# ① 切区巡检：街、住宅两层、温泉、电玩两层、裁缝铺（取景同室内实拍）。
	var y1:=0.;var y2:=0.
	for spot in [["街",0,Vector2(14.,21.85)],["客厅",1,Vector2(5.5,4.81)],["卧室",2,Vector2(6.,4.98)],
		["温泉",3,Vector2(11.36,-5.71)],["电玩一层",4,Vector2(-49.7,-57.2)],["电玩二层",5,Vector2(-49.,-64.6)],
		["裁缝铺",30,Shops.TAILOR_LANDING]]:
		go(spot[1],spot[2],spot[0])
		var rs:Vector4=game.surface.get_shader_parameter("sun_ray")
		ck(rs==game.interior.get_shader_parameter("sun_ray") and rs.y>0. and absf(rs.w-game.dusk)<.001,"%s 直射方向同步 surface 与 interior"%spot[0])
		ck(int(game.ambience.get_shader_parameter("floor_id"))==spot[1],"%s 屏幕后期分区跟随"%spot[0])
		ck(game.winter_sun.ceiling.visible==(spot[1] in [1,2]),"%s 顶盖只随住宅出现"%spot[0])
		if spot[1] in [1,2]:
			if spot[1]==1:y1=game.winter_sun.ceiling.position.y
			else:y2=game.winter_sun.ceiling.position.y
			ck(game.interior.get_shader_parameter("contact_points")!=null,"%s 脚印写到室内材质"%spot[0])
		else:ck(game.surface.get_shader_parameter("contact_points")!=null,"%s 脚印写到街道材质"%spot[0])
		if spot[1]==30:ck(not game.surface.get_shader_parameter("shop_room"),"裁缝铺不占店内光照缓存")
	ck(y2>y1 and y1>0.,"住宅顶盖按两层分高")
	# ② 走梯时顶盖让位，避免俯视切掉顶盖后整层一起变亮。
	go(1,Vector2(5.5,4.81),"梯前客厅")
	var climber:Dictionary=game.sim.people[1]
	climber.zone=2
	climber.p=game.sim.position_for(2,Vector2(6.,4.98),1)
	climber.stair=2.2
	game._update_view()
	ck(not game.winter_sun.ceiling.visible,"伙伴走梯时一层顶盖让位")
	climber.stair=-1.
	game.sim.people[0].stair=2.2
	game._update_view()
	ck(not game.winter_sun.ceiling.visible,"自己走梯时顶盖让位")
	game.sim.people[0].stair=-1.
	# ③ 昼夜渐变与光照联动。
	go(0,Vector2(14.,21.85),"白天的街")
	settle(13.)
	ck(not game.night and float(game.surface.get_shader_parameter("night"))<.05,"白天夜色收起")
	var day_dir:Vector3=key.global_transform.basis.z
	var halo:float=float(game.ambience.get_shader_parameter("halo_strength"))
	settle(21.)
	put("入夜的街")
	ck(game.night and float(game.surface.get_shader_parameter("night"))>.95,"入夜点亮街道")
	var inight:float=float(game.interior.get_shader_parameter("night"))
	ck(inight>0. and inight<float(game.surface.get_shader_parameter("night")),"室内夜色弱于街道")
	ck(float(game.ambience.get_shader_parameter("halo_strength"))>halo,"夜里光晕增强")
	ck(key.global_transform.basis.z.distance_to(day_dir)>.05,"低角度太阳随黄昏转向")
	ck(absf(float(game.art.water.material_override.get_shader_parameter("night"))-game.dusk)<.001,"水面夜色跟随昼夜")
	# ④ 水面时钟与减少动态。
	for i in 4:game.tick(.05)
	game._update_view()
	ck(is_equal_approx(float(game.pool_shader.get_shader_parameter("seconds")),game.clock),"温泉水面走表")
	ck(is_equal_approx(float(game.ambience.get_shader_parameter("winter_time")),game.clock),"屏幕后期时钟走表")
	ck(not game.surface.get_shader_parameter("calm_water"),"河面正常起波")
	game.ui.motion_off=true
	game.tick(.05)
	game._update_view()
	ck(float(game.ambience.get_shader_parameter("winter_time"))==0. and float(game.pool_shader.get_shader_parameter("seconds"))==0.,"减少动态冻结水面时钟")
	ck(game.surface.get_shader_parameter("calm_water"),"减少动态压平河面")
	go(2,Vector2(6.,4.98),"卧室浴缸停摆")
	ck(float(game.art.water.material_override.get_shader_parameter("seconds"))==0.,"减少动态时浴缸水面停摆")
	game.ui.motion_off=false
	game._update_view()
	ck(is_equal_approx(float(game.art.water.material_override.get_shader_parameter("seconds")),game.sim.time),"恢复动效后浴缸水面走表")
	# ⑤ 投影开关。
	go(0,Vector2(14.,21.85),"投影切换前的街")
	game.toggle_view()
	game._update_view(.016)
	ck(game.camera.projection==Camera3D.PROJECTION_ORTHOGONAL and game.camera.size>0.,"俯视切正交投影")
	game.toggle_view()
	game._update_view(.016)
	ck(game.camera.projection==Camera3D.PROJECTION_PERSPECTIVE and game.camera.fov>0.,"切回透视投影")
	# ⑥ 店铺光照缓存：A→街→B→街→C→街→B，最近两间纹理不丢。
	var picks:=PackedInt32Array()
	for z in range(Shops.FIRST,18):
		var room:Node=game.art.stores.get_node_or_null("Room%d"%z)
		if room and room.has_meta("room_light"):picks.append(z)
		if picks.size()==3:break
	ck(picks.size()==3,"取到三家烘焙店 %s"%[picks])
	ck(game.shop_lighting.volumes.is_empty(),"进店前没有残留缓存")
	var grids:={}
	for z in picks:
		street(z)
		visit(z,grids)
	street(picks[1])
	visit(picks[1],grids)
	ck(game.shop_lighting.volumes.has(picks[1]) and game.shop_lighting.volumes.has(picks[2]) and game.shop_lighting.volumes.size()==2,"最近两间留在缓存")
	ck(not game.shop_lighting.volumes.has(picks[0]),"最早一店按约让出缓存")
	var f:=FileAccess.open(OUT+"day_cycle_readings.tsv",FileAccess.WRITE)
	if f==null:
		printerr("FAIL 证据写盘失败 "+OUT)
		quit(3)
		return
	f.store_string("步骤\t区域\t时钟\t黄昏\t夜色\t顶盖\t投影\t后期钟\t缓存\n"+"\n".join(rows)+"\n")
	f.close()
	game.queue_free()
	print("DAY_CYCLE %d checks, %d failures，店序 %s，证据 %s"%[n,bad,picks,OUT+"day_cycle_readings.tsv"])
	print("未测：像素与画面外观（headless 禁图形）、音频、真实导航步行进店、窗景与裁缝铺内部材质、帧率")
	quit(1 if bad else 0)

func street(next:int)->void:
	go(0,Shops.street(next),"%s门前街道"%Shops.cashier(next))
	ck(not game.surface.get_shader_parameter("shop_room"),"街上关店内光照")

func visit(z:int,grids:Dictionary)->void:
	go(z,Shops.landing(z),"进%s"%Shops.cashier(z))
	var grid=game.surface.get_shader_parameter("shop_grid")
	ck(game.surface.get_shader_parameter("shop_room"),"%s 开店内光照"%Shops.cashier(z))
	ck(grid!=null,"%s 有烘焙光照"%Shops.cashier(z))
	ck(float(game.surface.get_shader_parameter("work_lights"))>.5,"%s 营业灯亮"%Shops.cashier(z))
	ck(game.shop_lighting.volumes.has(z),"%s 进缓存"%Shops.cashier(z))
	ck(game.shop_lighting.volumes.size()<=2,"缓存不超过最近两间")
	if grids.has(z):ck(grids[z]==grid,"重进 %s 复用原纹理"%Shops.cashier(z))
	grids[z]=grid
