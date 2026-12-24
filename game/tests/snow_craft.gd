extends "res://tests/snow_sleigh.gd"
## 圣诞小屋玩家互动 · 24 日晚缝纫选色与圣诞早晨互拆。
## 沿用 snow_sleigh.gd 的主线骨架并继承其全部原有断言（原样保留、不删减不放宽）：
## 雪橇夜、早晨五扇窗、零变化、旧档 breakfast/parcels、跳晨与倍速等继续生效。
## 本脚本只补本次需求：
##  1. 24 号晚上 sewing:1 选色两次：蓝色经键盘 KEY_1，红色经桌面投影点选
##     （投影取 d.stage.color_threads[0] 蓝 / [1] 红的世界坐标，鼠标按下抬起都走 d.point）。
##  2. sim.done.tale_red_thread 各自保存、重读：蓝=false、红=true 各存一档，
##     直接读档核对键值，再 read_at + d.loaded() 确认重读不丢。
##  3. sewing:6 fold「把最后一页折好」按到并记 tale_cue。
##  4. 早上 parcels:0 mitt、:4 handle、:6 clip 依次按到；按下后道具在台面可见
##     （mitt / handle_* / bear_clip 前缀节点；handmade.gd 已由 tale_snacks 注册，
##     本脚本在 parcels 进场时另行直接构建四种道具核对注册本身，不依赖台面分支）。
##  5. parcels:0 离开再回来：仍停 parcels:0，提示不必重做；少动效（ui.motion_off）
##     下从 parcels 走进 breakfast。
##  6. 红色另起一轮：读回 sewing:1 落点档，先试台面误点（不误选）再点红色，
##     隔夜走到早饭，恢复完整动效，触屏点开三个小包；主分支走鼠标及少动效。
##
## 执行（仓库根目录 PowerShell，后台无窗无声；APPDATA 与日志隔离到 evening23/craft_tests）：
##  New-Item -ItemType Directory -Force 'game/builds/verify/evening23/craft_tests/appdata' | Out-Null
##  $env:APPDATA = (Resolve-Path 'game/builds/verify/evening23/craft_tests/appdata').Path
##  & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##    --path (Resolve-Path 'game').Path --script res://tests/snow_craft.gd `
##    --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/craft_tests').Path 'run.log')
## 退出码：0=全部通过；1=存在失败（含产品分支未接入的待复测项）；2=环境不合（user:// 不在 builds/verify 下、非 Dummy、非 headless）。
## 落盘产物：隔离 user:// 内的 sewing:1 落点档与蓝/红选色档、引擎日志；不写任何产品文件
## （Godot 首次加载可能自动生成同目录 snow_craft.gd.uid 伴生文件）。
## 不碰真实玩家档：APPDATA 隔离后 user:// 全部落在 craft_tests/appdata，脚本只用 user:// 路径存读。

# 已定接口：提示动作名与按钮文案。
var _craft_act:={"sewing:6":"fold","parcels:0":"mitt","parcels:4":"handle","parcels:6":"clip"}
var _craft_want:={"sewing:6":"把最后一页折好","parcels:0":"拆开 Nobi 的小包","parcels:4":"抽掉 Bobo 的绳结","parcels:6":"拉出小熊书签"}
var _craft_prop:={"parcels:0":"mitt","parcels:4":"handle","parcels:6":"bear_clip"}

# sewing:1 选色与存读档（隔离 user:// 内）。
var sew_land_path:="user://craft_sew_land.cfg"
var sew_blue_path:="user://craft_sew_blue.cfg"
var sew_red_path:="user://craft_sew_red.cfg"

# 观测结果。
var sew_cue_ok:=false
var sew_blue_keystroke:=false
var blue_saved:=false
var blue_reloaded:=false
var sew_fold_ok:=false
var red_fold_ok:=false
var sew_expected:=false
var stage_ready:=-1                 # -1 未判定；1 台面分支已接入；0 未接入（待复测）
var misclick_ok:=false
var red_click_done:=false
var red_saved:=false
var red_reloaded:=false
var parcels_leave_done:=false
var parcels_resume_ok:=false
var handmade_ok:=false
var low_walk_checked:=false
var prop_seen:={}
var prop_pending:={}                # 前缀 -> 已等待的帧数；按压不互相覆盖
var parcel_stage:=0                 # 0 提示挂起；1 已离开；2 已回来
var parcel_away_tries:=0
var red_stage:=0                    # 0 等提示；1 已处理

func _slot_enter(key:String)->void:
	super._slot_enter(key)
	if branch=="redclick" and key=="parcels":
		g.ui.motion_off=false
		check(sim.date==25 and sim.done.get("tale_red_thread",false),"选中的红布留到圣诞节早上")
	if branch!="main":return
	match key:
		"sewing":
			check(sim.date==24,"缝纫选色在 24 号晚上（date=%d %s）"%[sim.date,sim.clock_text()])
		"parcels":
			check(sim.date==25,"互拆小包在 25 号早上")
			check(sim.done.has("tale_red_thread") and bool(sim.done.get("tale_red_thread"))==sew_expected,
				"选色结果保持到早上 tale_red_thread="+str(sim.done.get("tale_red_thread")))
			if not handmade_ok:
				handmade_ok=true
				for kind in ["mitt","handle_red","handle_blue","bear_clip"]:
					var n:Node3D=d.stage.props.item(d.stage.art,kind,"qa_"+kind)
					check(n!=null and n.visible and n.get_child_count()>0,"tale_snacks 已注册手工道具 "+kind)
			g.ui.motion_off=true
		"breakfast":
			low_walk_checked=g.ui.motion_off
			check(low_walk_checked,"少动效下从 parcels 走进 breakfast")
			g.ui.motion_off=false

func _scripted(key:String)->void:
	super._scripted(key)
	# 基类只在主轮和跳晨专项按关灯。红布读档这一轮也要点一次，等它自然放完。
	if branch=="redclick" and key=="quilt" and d.action=="morning" and d.age>.56:
		d.choose()
	if not prop_pending.is_empty():
		for p in prop_pending.keys():prop_pending[p]=int(prop_pending[p])+1
		var ended:Array=[]
		for p in prop_pending.keys():
			var found:=false
			var gift:String=("handle_red" if sew_expected else "handle_blue") if p=="handle" else str(p)
			var n:Node=d.stage.props.cached.get("craft_"+gift)
			found=is_instance_valid(n) and n.visible and n.scale.x>.55
			if found:
				prop_seen[p]=true
				print("CRAFT_PROP ",p," 可见（t=",snappedf(total,.1),"）")
				ended.append(p)
			elif int(prop_pending[p])>200 or d.st.key!="parcels":
				prop_seen[p]=false
				ended.append(p)
		for p in ended:prop_pending.erase(p)

func _cue(key:String,stamp:String)->void:
	if d.age<=0.56:return
	if stamp=="sewing:1" and branch=="main":
		if not sew_cue_ok:_sew_blue()
		return
	if stamp=="sewing:1" and branch=="redclick":
		if red_stage==0:
			red_stage=1
			_sew_red()
		return
	if _craft_want.has(stamp) and branch in ["main","redclick"]:
		_craft_cue(stamp)
		return
	super._cue(key,stamp)

func _away_step(key:String)->void:
	if branch=="main" and parcel_stage==1:
		away_time+=DT
		if away_time<1.0:return
		away_time=0.
		parcel_away_tries+=1
		if parcel_away_tries>40:
			check(false,"parcels 中离开后一直回不来故事")
			parcel_stage=3
			return
		d.choose()
		if d.st.away:return
		parcel_stage=2
		parcels_resume_ok=true
		check(d.st.key=="parcels" and d.st.line==0,"回来仍停在 parcels:0")
		check(d.action=="mitt","回来后拆小包提示仍在，不必重做")
		check(String(sim.done.get("tale_cue",""))!="parcels:0","回来后 tale_cue 未提前记 parcels:0")
		return
	super._away_step(key)

func _craft_cue(stamp:String)->void:
	cue_pressed[stamp]=true
	var act:String=d.action
	check(act==String(_craft_act[stamp]),"提示动作名 "+stamp+"（实际 "+act+"）")
	var primary:String=String(d.options().get("primary",""))
	check(primary==String(_craft_want[stamp]),"提示按钮 "+stamp+"（实际 "+primary+"）")
	check(String(sim.done.get("tale_cue",""))!=stamp,"按下前 tale_cue 未提前记 "+stamp)
	if stamp=="parcels:0" and parcel_stage==0:
		parcel_stage=1
		parcel_away_tries=0
		away_time=0.
		d.leave()
		parcels_leave_done=true
		check(d.st.away and not d.guiding(),"parcels 中可以离开，先过自己的日子")
		return
	if _craft_prop.has(stamp):
		var prop:String=_craft_prop[stamp]
		if prop=="handle":prop="handle_red" if sew_expected else "handle_blue"
		var packet:Node3D=d.stage.props.cached.get("craft_bundle_"+prop)
		check(is_instance_valid(packet) and packet.visible,"看见礼物的包装 "+prop)
		if is_instance_valid(packet):
			var xy:Vector2=g.camera.unproject_position(packet.global_position)
			var size:Vector2=g.get_viewport().get_visible_rect().size
			check(d.stage.hit(xy,d),"小包投影可以点 "+prop)
			_click(Vector2(size.x*.05,size.y*.58))
			check(d.action==act,"点空白不会误拆 "+prop)
			if branch=="redclick":
				var finger:=InputEventScreenTouch.new()
				finger.index=0
				finger.position=xy
				finger.pressed=true
				d.point(finger)
				finger.pressed=false
				d.point(finger)
			else:_click(xy)
		# 断言失败也能继续验下一件。
		if d.action!="":
			check(false,"按包装没反应 "+prop)
			d.choose()
	else:d.choose()
	check(d.action=="","确认操作后本次提示消失 "+stamp)
	check(String(sim.done.get("tale_cue",""))==stamp,"tale_cue 记当前操作 "+stamp)
	if stamp=="sewing:6":
		if branch=="redclick":red_fold_ok=true
		else:sew_fold_ok=true
	if _craft_prop.has(stamp):
		prop_pending[String(_craft_prop[stamp])]=0

func _sew_blue()->void:
	sew_cue_ok=true
	cue_pressed["sewing:1"]=true
	check(d.action=="sew","sewing:1 提示动作是 sew")
	var opts:Dictionary=d.options()
	check(String(opts.get("primary",""))=="缝蓝色的","sewing:1 蓝色按钮文案")
	check(String(opts.get("secondary",""))=="缝红色的","sewing:1 红色按钮文案")
	check(not sim.done.has("tale_red_thread"),"按下前未提前写选色结果")
	check(sim.date==24,"sewing:1 在 24 号晚上")
	check(sim.save_at(sew_land_path),"sewing:1 落点存档（红色分支用）")
	# 台面分支判定：color_threads[0] 蓝、[1] 红的世界坐标与投影。
	var threads:Array=d.stage.color_threads
	if threads.size()==2:
		stage_ready=1
		_check_threads(threads)
	else:
		stage_ready=0
		print("PENDING tale_stage 尚无 sewing/parcels 台面分支（color_threads=%d）：点桌面选色、误点不误选、按后道具显示待产品接入后由主会话复测"%threads.size())
	# 蓝色：键盘 KEY_1。
	d.keypress(KEY_1)
	sew_blue_keystroke=true
	check(d.action=="","按 KEY_1 后选色提示消失")
	check(sim.done.has("tale_red_thread") and bool(sim.done.get("tale_red_thread"))==false,
		"蓝色：tale_red_thread=false")
	sew_expected=false
	check(sim.save_at(sew_blue_path),"蓝色结果存档")
	check(_done_value(sew_blue_path,"tale_red_thread")==false,"档内直接核对 tale_red_thread=false")
	check(sim.read_at(sew_blue_path),"蓝色结果读档")
	d.loaded()
	blue_saved=true
	blue_reloaded=true
	check(d.st.key=="sewing" and d.st.line==1,"重读仍在 sewing:1")
	check(sim.done.has("tale_red_thread") and bool(sim.done.get("tale_red_thread"))==false,"重读仍为蓝色 tale_red_thread=false")

func _check_threads(threads:Array)->void:
	var cam:Camera3D=g.camera
	var vp:Vector2=g.get_viewport().get_visible_rect().size
	var proj:Array=[]
	for i in 2:
		var behind:bool=cam.is_position_behind(threads[i])
		check(not behind,"布条 %d 在相机前方"%i)
		var at:Vector2=Vector2(-1,-1)
		if not behind:
			at=cam.unproject_position(threads[i])
			check(at.x>=0. and at.x<=vp.x and at.y>=78. and at.y<=vp.y*.78,
				"布条 %d 投影在可点区域内 %s（画面 %s）"%[i,at,vp])
		proj.append(at)
	if proj[0].x>=0.:
		check(d.stage.thread_at(proj[0])==0,"蓝布条投影命中 0（与 KEY_1 同义）")
	if proj[1].x>=0.:
		check(d.stage.thread_at(proj[1])==1,"红布条投影命中 1")
		check(d.stage.hit(proj[1],d),"桌面命中判定放行红色投影")

func _sew_red()->void:
	check(d.action=="sew","重读后仍是 sew 提示")
	g.ui.motion_off=true
	if stage_ready!=1:
		print("PENDING 台面分支未接入：红色改走同义键盘路径只验状态存读，点桌面选色待主会话复测")
		d.choose(true)
	else:
		var vp:Vector2=g.get_viewport().get_visible_rect().size
		_click(Vector2(vp.x*.5,vp.y*.95))
		misclick_ok=d.action=="sew" and not sim.done.has("tale_red_thread")
		check(misclick_ok,"台面误点不误选")
		if misclick_ok:
			var red:Vector2=g.camera.unproject_position(d.stage.color_threads[1])
			_click(red)
			red_click_done=d.action=="" and bool(sim.done.get("tale_red_thread",false))
			check(red_click_done,"点桌面红布条选定红色（经 d.point 鼠标事件）")
			if not red_click_done:return
	check(sim.done.has("tale_red_thread") and bool(sim.done.get("tale_red_thread"))==true,"红色：tale_red_thread=true")
	sew_expected=true
	check(sim.save_at(sew_red_path),"红色结果存档")
	check(_done_value(sew_red_path,"tale_red_thread")==true,"档内直接核对 tale_red_thread=true")
	check(sim.read_at(sew_red_path),"红色结果读档")
	d.loaded()
	red_saved=true
	red_reloaded=true
	check(sim.done.has("tale_red_thread") and bool(sim.done.get("tale_red_thread"))==true,"重读仍为红色 tale_red_thread=true")

func _click(at:Vector2)->void:
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	press.position=at
	d.point(press)
	var release:=InputEventMouseButton.new()
	release.button_index=MOUSE_BUTTON_LEFT
	release.pressed=false
	release.position=at
	d.point(release)

func _done_value(path:String,key_name:String)->Variant:
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK:return "<读不出>"
	var data:Variant=cfg.get_value("life","done",{})
	if not data is Dictionary:return "<done 不是字典>"
	return (data as Dictionary).get(key_name,"<缺键>")

func _final()->void:
	super._final()
	print("CRAFT_PROP_SEEN ",prop_seen)
	check(sew_cue_ok and sew_blue_keystroke,"蓝色经键盘 KEY_1 选定（24 号晚上 sewing:1）")
	check(blue_saved and blue_reloaded,"蓝色 tale_red_thread=false 已保存并重读")
	check(sew_fold_ok,"sewing:6 折页已按到")
	check(stage_ready>=0,"台面分支接入情况已判定")
	check(handmade_ok,"tale_snacks 手工道具注册已验（mitt/handle_red/handle_blue/bear_clip）")
	check(parcels_leave_done and parcels_resume_ok,"parcels:0 离开与回来已验，提示不必重做")
	for stamp in ["sewing:6","parcels:0","parcels:4","parcels:6"]:
		check(cue_pressed.has(stamp),"提示按到 "+stamp)
	check(low_walk_checked,"少动效对照已执行（parcels→breakfast）")
	check(prop_seen.get("mitt",false) and prop_seen.get("handle",false) and prop_seen.get("bear_clip",false),"蓝布分支实走三件礼物")
	prop_seen.clear()
	_craft_redclick()
	if stage_ready==0:
		check(false,"tale_stage sewing/parcels 台面分支未接入：点桌面选色、误点不误选、按后道具显示本轮未测，主会话待产品接入后复测")
	else:
		check(misclick_ok,"台面误点不误选")
		check(red_click_done,"红色经桌面投影点选")
		check(red_saved and red_reloaded,"红色 tale_red_thread=true 已保存并重读")
		check(prop_seen.get("mitt",false) and prop_seen.get("handle",false) and prop_seen.get("bear_clip",false),
			"三件手工道具按下后在台面可见（实际 "+str(prop_seen)+"）")

func _craft_redclick()->void:
	if not FileAccess.file_exists(sew_land_path):
		check(false,"缺 sewing:1 落点档，跳过红色点选分支")
		return
	branch="redclick"
	phase_keys={}
	red_stage=0
	stop_when=func():return phase_keys.has("breakfast")
	check(sim.read_at(sew_land_path),"红色分支：读回 sewing:1 落点档")
	check(not sim.done.has("tale_red_thread"),"落点档未提前写选色结果")
	d.loaded()
	money_expected=int(sim.bag.money)
	check(d.st.key=="sewing" and d.st.line==1,"读回仍在 sewing:1")
	_run("红色点选",4000)
	check(phase_keys.has("clock"),"红色重读后走到折页并翻到 clock（实际 "+str(phase_seq)+"）")
	check(red_fold_ok,"红色分支也按到 sewing:6 折页")
	check(phase_keys.has("breakfast"),"红色隔夜实走到早餐")
	g.ui.motion_off=false
