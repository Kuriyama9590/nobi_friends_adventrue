extends SceneTree
## 夜市四摊与采买剧情近景实拍（GLM 测试岗专用渲染复核）。
## 只驱动现有 tale 演出到剧情原镜头并截图，不改生产、不动他人脚本。
## 运行：隔离桌面启动器（game/builds/verify/glm-days/night-bites/render_fair.ps1）
##   Godot --windowed --resolution 1280x800 --max-fps 24 --script res://tests/snow_fair_views.gd
##        -- --isolated --shot-dir "<绝对目录>"
## 守卫：真实窗口渲染（隔离桌面内）、Dummy 音频、APPDATA 含 glm-days/night-bites。
## 当前版与旧包对比共用本脚本；旧包运行时 --path 指向 daily-dev 快照副本。

const CART_X:=[-19.35,-16.65,-9.2,-6.55,5.,8.2,11.4,26.5,29.2,31.9,34.6]
const STALL:={"octopus":1,"sweet":2,"fish":3,"candy":9}

var g
var d
var sim
var shot_dir:=""
var photos:=0
var fails:=0
var notes:Array=[]

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var user:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name().to_lower()!="windows" or AudioServer.get_driver_name()!="Dummy" \
			or not user.contains("builds/verify/glm-days/night-bites") or not "--isolated" in flags:
		printerr("FAIR_VIEWS 环境守卫拒绝 display=%s audio=%s user=%s isolated=%s"%[DisplayServer.get_name(),AudioServer.get_driver_name(),user,str("--isolated" in flags)])
		print("FAIR_VIEWS photos=0 failures=0 env=rejected")
		quit(2)
		return
	for i in flags.size():
		if flags[i]=="--shot-dir" and i+1<flags.size():shot_dir=flags[i+1]
	if shot_dir=="":
		shot_dir=ProjectSettings.globalize_path("user://fair_views")
	DirAccess.make_dir_recursive_absolute(shot_dir)
	go.call_deferred()

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	d=g.tale
	sim=g.sim
	d.begin()
	g.tick(0.)
	sim.bag.money=maxi(int(sim.bag.money),64) # 备零钱供真实购买，与 night_bites 同口径
	notes.append("env display=%s user=%s shot_dir=%s"%[DisplayServer.get_name(),OS.get_user_data_dir(),shot_dir])
	run()

func prop(h:String)->Node3D:
	return d.stage.props.cached.get(h) as Node3D

func reset_to(key:String,line:int)->void:
	d.reset()
	sim.done.erase("tale_cue")
	sim.meeting=false
	sim.story=0.
	sim.time=19.1
	sim.tree_on=true
	sim.dirt=false
	g.ui.motion_off=false
	g.art.leave_table()
	g.last_zone=-1
	g.dusk=-1.
	g.flurries=-1.
	d.st.key=key
	d.st.line=line
	d.st.away=false
	d.go_to(true)

func choose_real(stall_idx:int)->void:
	var a:Dictionary=sim.actor()
	a["p"]=Vector2(CART_X[stall_idx],-45.0)
	d.choose()
	if d.action!="":
		d.mark()
		d.read()

func settle()->void:
	for i in 5:
		g._update_view()
	await RenderingServer.frame_post_draw
	await process_frame
	await process_frame

func scene_at(id:String,age:float)->void:
	var parts:=id.split("-")
	var key:=String(parts[0])
	d.reset()
	for k in ["tale_flight","tale_melody","tale_visit","tale_album","tale_cue"]:
		sim.done.erase(k)
	sim.done.tale_red_thread=false
	g.ui.motion_off=false
	for j in 5:
		sim.clear(j)
	sim.meeting=false
	sim.story=0.
	g.art.leave_table()
	g.last_zone=-1
	d.st.key=key
	d.st.line=parts[1].to_int() if parts.size()>1 else 0
	d.st.away=false
	sim.time=19.1
	sim.tree_on=true
	sim.dirt=false
	d.go_to(true)
	d.age=age
	g.dusk=-1.
	g._update_view()
	g.ui.render()
	d.frame(0.)
	await settle()

func market_paint(line:int,age:float)->void:
	d.st.line=line
	d.read()
	d.age=age
	g.ui.motion_off=false
	await settle()

func shot(name:String,ok:bool,why:String)->void:
	RenderingServer.force_draw()
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var path:=shot_dir+"/"+name+".png"
	var saved:=false
	var lum:float=-1.
	if img!=null:
		saved=img.save_png(path)==OK
		var px:=[]
		for sy in 4:
			for sx in 4:
				var c:Color=img.get_pixel(int((sx+.5)*img.get_width()/4.),int((sy+.5)*img.get_height()/4.))
				px.append(0.299*c.r+0.587*c.g+0.114*c.b)
		lum=0.
		for v in px:lum+=v
		lum=lum/px.size()*255.
	photos+=1
	var dark:bool=lum>=0. and lum<3.
	if not ok or not saved or dark:fails+=1
	print("FAIR_VIEW %s saved=%s state_ok=%s lum=%.1f%s %s"%[name,str(saved),str(ok),lum," BLACK" if dark else "",why])


func frustum_ok(points:Array)->bool:
	var cam:Camera3D=g.camera
	for v in points:
		if not cam.is_position_in_frustum(v):return false
	return true

func flip_shot(name:String,node:Node3D,ok:bool,why:String,probe:Array=[])->void:
	# 纯测试操作：道具原地转半圈露出朝角色的正面，截完立即复原。
	var keep:float=node.rotation.y
	node.rotation.y=keep+PI
	var vis:bool=frustum_ok(probe)
	await shot(name,ok and vis,why+" 视锥内目标点=%d/%d"%[probe.size() if vis else 0,probe.size()])
	node.rotation.y=keep

func closeup_shot(name:String,cam_from:Vector3,look:Vector3,size:float,ok:bool,why:String)->void:
	# 纯测试操作：临时把剧情相机推到物件正面，截完恢复原机位。
	var cam:Camera3D=g.camera
	var keep_tf:Transform3D=cam.global_transform
	var keep_size:float=cam.size
	cam.global_position=cam_from
	cam.look_at(look,Vector3.UP)
	cam.size=size
	await shot(name,ok,why)
	cam.global_transform=keep_tf
	cam.size=keep_size


func run()->void:
	# 1. 小丸子整盒六颗（Bobo 扶盘）
	reset_to("octopus",0)
	market_paint(0,.76)
	var tray:=prop("fair_tray")
	var full:=tray!=null
	var balls:=0
	if full:
		for k in 6:
			if tray.get_node("Ball%d"%k).visible:balls+=1
	full=full and balls==6
	await shot("octopus-full",full,"六丸全在 balls=%d"%balls)
	# 补拍：托盘转半圈，六丸正面朝向原机位（剧情机位保留为对照）。
	if tray!=null:
		var pts:Array=[]
		for k in 6:
			pts.append(tray.get_node("Ball%d"%k).global_position)
		await flip_shot("octopus-full-flip",tray,full,"托盘转半圈后六丸正面朝机位 balls=%d"%balls,pts)
		# 推近特写：从角色一侧看向托盘，六丸正面无遮挡。
		var tp:Vector3=tray.global_position
		var ap3:Vector3=Vector3(sim.actor()["p"].x,0.,sim.actor()["p"].y)
		var dir:Vector3=(tp-ap3).normalized()
		await closeup_shot("octopus-tray-front",tp+dir*1.15+Vector3.UP*.72,tp+Vector3.UP*.03,1.25,frustum_ok(pts),"托盘正面推近（临时机位）")
	# 2. 少一颗
	choose_real(STALL["octopus"])
	market_paint(1,.5)
	market_paint(1,1.3)
	var gone:bool=tray!=null and not tray.get_node("Ball3").visible
	var others:=0
	if tray!=null:
		for k in 6:
			if k!=3 and tray.get_node("Ball%d"%k).visible:others+=1
	await shot("octopus-one-gone",gone and others==5,"Ball3 已被叼走 其余=%d"%others)
	# 3. 蜜薯整薯（Yesbi 挑薯）
	reset_to("sweet",0)
	market_paint(0,.76)
	var bag:=prop("fair_yam")
	var whole_ok:bool=bag!=null and bag.get_node("Full").visible and not bag.get_node("Empty").visible
	await shot("sweet-full",whole_ok,"整薯在袋 Full 可见")
	# 4. 空纸袋递到 Banban
	choose_real(STALL["sweet"])
	market_paint(2,.9)
	market_paint(3,.76)
	d.choose()
	market_paint(3,.9)
	var empty_ok:bool=bag!=null and bag.get_node("Empty").visible and not bag.get_node("Full").visible
	await shot("sweet-empty-handed",empty_ok,"空纸包已递出 Empty 可见")
	# 5. 鲷鱼烧两半掰开
	reset_to("fish",2)
	market_paint(2,.76)
	choose_real(STALL["fish"])
	market_paint(2,.9)
	var fish:=prop("fair_taiyaki")
	var sep:=INF
	if fish!=null:
		sep=(fish.get_node("Head").global_position).distance_to(fish.get_node("Tail").global_position)
	await shot("taiyaki-split",fish!=null and sep>.05,"两半掰开 sep=%.1fmm"%[sep*1000.])
	# 6. 苹果糖咬出牙印
	reset_to("candy",0)
	market_paint(0,.4)
	choose_real(STALL["candy"])
	market_paint(0,.4)
	market_paint(0,.8)
	var stick:=prop("fair_toffee")
	var bitten_ok:bool=stick!=null and stick.get_node("Bitten").visible and not stick.get_node("Whole").visible
	await shot("toffee-bitten",bitten_ok,"咬后缺口 Bitten 可见")
	# 补拍：糖原地转半圈让牙印面朝剧情机位。
	if stick!=null:
		await flip_shot("toffee-bitten-flip",stick,bitten_ok,"糖转半圈后牙印面朝机位",[stick.to_global(Vector3(0.,.192,0.))])
		# 推近特写：从 Nobi 面前一侧看糖，咬口朝角色即朝镜头。
		var apple3:Vector3=stick.to_global(Vector3(0.,.192,0.))
		var np3:Vector3=Vector3(sim.actor()["p"].x,0.,sim.actor()["p"].y)
		var ndir:Vector3=(apple3-np3).normalized()
		await closeup_shot("toffee-apple-front",apple3+ndir*.75+Vector3.UP*.14,apple3,.85,frustum_ok([apple3]),"苹果糖咬口正面推近（临时机位）")
	# 7-9. 便利店牛奶、传单小票、采购袋（tale_errands 剧情镜头）
	scene_at("milk-5",.64)
	await shot("milk-close",d.stage.current=="milk","牛奶拉手剧情镜头 stage=%s"%d.stage.current)
	# 补拍：milk-7 行是举瓶剧情，另用独立机位；再推近瓶身正面。
	scene_at("milk-7",.64)
	var bottle:=prop("groceries_milk")
	await shot("milk-close7",bottle!=null and bottle.is_visible_in_tree(),"milk-7 举瓶剧情镜头")
	if bottle!=null:
		var bp:Vector3=bottle.global_position
		var bf:Vector3=bp+bottle.global_basis.z*.85+Vector3.UP*.24
		await closeup_shot("milk-bottle-front",bf,bp,1.05,frustum_ok([bp]),"牛奶瓶正面推近（临时机位，剧情机位见 milk-close7）")
		var bf2:Vector3=bp-bottle.global_basis.z*.85+Vector3.UP*.24
		await closeup_shot("milk-bottle-front2",bf2,bp,1.05,frustum_ok([bp]),"牛奶瓶背面推近（临时机位）")
	scene_at("poster-7",.46)
	var note_p:=prop("shopping_list")
	var pen:=prop("brass_pencil")
	var poster_ok:bool=note_p!=null and pen!=null and note_p.is_visible_in_tree() and pen.is_visible_in_tree()
	await shot("poster-note",poster_ok,"小票与铅笔在场")
	scene_at("market-7",.82)
	var tote:=prop("produce_tote")
	var market_ok:bool=tote!=null and tote.is_visible_in_tree()
	await shot("market-bag",market_ok,"采购袋剧情镜头")
	for x in notes:
		print("NOTE "+x)
	print("FAIR_VIEWS photos=%d failures=%d"%[photos,fails])
	quit(1 if fails>0 else 0)
