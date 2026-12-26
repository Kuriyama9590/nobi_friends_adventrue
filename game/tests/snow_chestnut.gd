extends SceneTree
## 栗香记（糖炒栗子炉）life.tscn 真实入口独立验收。
## （GLM 独立测试负责人；实现只读，不改 game/snow_street 任何脚本。）
## 覆盖：开门/打烊判据、靠近出叫卖后消失、F(g.interact) 进退栗子炉房特写、
## 暂停与减少动态、翻炒音效近远与暂停/进店收声、60 颗栗子翻滚有起落不穿铁、
## 关店收气泡、进室内（栗香记 18 号店）收气泡收声。
##
## 运行（仓库根目录 PowerShell；APPDATA、日志全部隔离到 snow_chestnut/）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_chestnut/appdata' | Out-Null
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/snow_chestnut/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --log-file (Join-Path (Resolve-Path 'game/builds/verify/snow_chestnut').Path 'run.log') `
##     --script res://tests/snow_chestnut.gd -- --free-life
##
## 判据与口径：
## - 从 life.tscn 实例化走真实 _ready 与 _process；--free-life 为 README 试玩表同款正式入口。
## - 关闭引擎自动 _process，由测试逐帧调 app._process(0.05)；按键 press 发 _unhandled_input、
##   release 发 _input（与引擎分发一致）。进出栗子炉房只用真实 F 键（interact→north.toggle），
##   进出栗香记店内只用真实 Enter（shop_door→sim.order 进 18 号店室内）。
## - 唯二 fixture：sim.minutes 直改以到达 22:00 打烊/21:00 复业（判定仍走 sim.open→update 真链路）；
##   ui.motion_off 布尔切换（与手帐菜单同一状态位）。其余位移全部来自真实寻路任务。
## - 音效只验状态层：playing/volume_db/gain（--audio-driver Dummy 无真实声音）。
## - 「不穿铁」判据：任一采样帧 max(|pos_i|+radius_i) ≤ BORE(0.475)+1e-5。
## - 全部产物只写 game/builds/verify/snow_chestnut/；APPDATA 重定向到其下 appdata/，
##   不碰玩家存档；无 Git 写入。

const Tumble=preload("res://snow_street/chestnut_tumble.gd")
const Shops=preload("res://snow_street/shop_plan.gd")

const OUT:="res://builds/verify/snow_chestnut"
const DT:=0.05
const STALL_ANCHOR:=Vector2(-24.74,-46.29) # _bark 的 seeing 距离锚点
const LISTEN_AT:=Vector2(-25.154,-46.5)    # _listen 的音源
const FRONT:=Vector2(-24.74,-45.29)        # 炉房前站位：gap≈1.0、在 18 号店触发盒侧翼（by_window）
const HOP:=Vector2(-24.74,-39.5)           # 叫卖迟滞环外（gap≈6.8>6.2），用来重置 near 触发新一轮叫卖
const MID:=Vector2(-25.154,-41.5)          # 距音源≈5.0m 的中距离听点
const FAR:=Vector2(-25.154,-36.5)          # 距音源≈10m，target=0 应收声

var app:Node
var sim
var st
var checks:=0
var errors:=0
var fails:Array=[]
var observations:Array=[]
var timeline:Array=[]
var phase_name:="init"
var held_keys:Array=[]

func check(okv:bool,label:String,data:Variant=null,details:Variant=null)->bool:
	if details!=null:
		label+=" "+str(data)
		data=details
	checks+=1
	if okv:return true
	errors+=1
	fails.append({"case":phase_name,"label":label,"data":data})
	if fails.size()<=80:print("FAIL [",phase_name,"] ",label," | ",data)
	return false

func obs(label:String,data:Variant=null)->void:
	observations.append({"label":label,"data":data})
	print("OBS ",label," | ",data)

func mark(label:String)->void:
	timeline.append({"t":snappedf(sim.time,.01),"min":snappedf(sim.minutes,.1),"at":label})
	print("MARK ",label," t=",snappedf(sim.time,.1)," min=",snappedf(sim.minutes,.1))

func to_jsonable(v:Variant)->Variant:
	if v is Vector2:return [snappedf(v.x,.001),snappedf(v.y,.001)]
	if v is Vector3:return [snappedf(v.x,.001),snappedf(v.y,.001),snappedf(v.z,.001)]
	if v is Dictionary:
		var d:={}
		for k in v:d[str(k)]=to_jsonable(v[k])
		return d
	if v is Array:
		var a:Array=[]
		for x in v:a.append(to_jsonable(x))
		return a
	return v

# ---------------- 输入模拟与逐帧驱动 ----------------

func send_key(k:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	e.echo=false
	app._input(e)
	if down:app._unhandled_input(e)
	if down:held_keys.append(k)

func release_keys()->void:
	for k in held_keys.duplicate():send_key(k,false)
	held_keys.clear()
	app.held.clear()

func press(k:Key)->void:send_key(k,true);send_key(k,false)

func step_once(dt:=DT)->void:
	var msg:=String(sim.message)
	app._process(dt)
	for i in 5:
		var a:Dictionary=sim.people[i]
		if float(a.stair)>=0.:continue
		check(sim.nav.allows(int(a.zone),a.p),"frame_allows","第 %d 只站进不可走点"%i,
			{"zone":a.zone,"p":to_jsonable(a.p),"phase":phase_name})
	check(sim.story<=0.,"story_guard","故事意外启动",{"story":sim.story})
	check(not app.welcome.active,"welcome_guard","报名卡意外弹出",{})
	check(not sim.meeting,"meeting_guard","围炉意外启动",{})
	var now:=String(sim.message)
	if now!=msg and (now.contains("落脚处") or now.contains("先停下")):
		check(false,"fail_word",now,{"phase":phase_name})

func steps(n:int)->void:
	for i in n:step_once(DT)

func wait_s(sec:float)->void:steps(int(ceil(sec/DT)))

func idle_all()->bool:
	for i in 5:
		var a:Dictionary=sim.people[i]
		if not a.tasks.is_empty() or float(a.remaining)>.001 or float(a.stair)>=0. \
				or bool(a.moving) or String(a.busy)!="":return false
	return true

## 派真实寻路任务并等到全队停稳；返回是否成功（失败细节已记 check）。
func settle(zone:int,goal:Vector2,timeout:=30.,label:="")->bool:
	release_keys()
	var t0:float=sim.time
	sim.order(zone,goal,label)
	if sim.actor().tasks.is_empty():
		check(false,"order_rejected",label+" 的任务未被接受",{"msg":String(sim.message)})
		return false
	var stable:=0
	var frames:=0
	var max_frames:=int(ceil(timeout/DT))
	while frames<max_frames:
		step_once(DT)
		frames+=1
		if idle_all():stable+=1
		else:stable=0
		if stable>=10:break
	var ok:bool=stable>=10
	check(ok,"settle_timeout",label+" 未在限时内停稳",
		{"leader":to_jsonable(sim.actor().p),"zone":sim.actor().zone,"sec":snappedf(sim.time-t0,.1)})
	check(int(sim.actor().zone)==zone,"settle_zone",label+" 领队落区不符",
		{"want":zone,"got":sim.actor().zone})
	if ok:check(sim.actor().p.distance_to(goal)<2.6,"settle_goal",label+" 停点离目标过远",
		{"goal":to_jsonable(goal),"p":to_jsonable(sim.actor().p)})
	mark(label)
	return ok

func wait_until(cond:Callable,max_s:float,label:="",data:Variant=null)->bool:
	var frames:=0
	var n:=int(ceil(max_s/DT))
	while frames<n:
		if cond.call():return true
		step_once(DT)
		frames+=1
	check(false,"wait_timeout",label,{"waited_s":snappedf(max_s,.1),"data":data})
	return false

# ---------------- 栗子炉状态读取 ----------------

func gap_anchor()->float:return sim.actor().p.distance_to(STALL_ANCHOR)
func hear_dist()->float:return sim.actor().p.distance_to(LISTEN_AT)
## 与 chestnut_stall._listen 相同的目标增益公式（只用于记录期望值，判定仍读 gain 本体）。
func listen_target()->float:
	if app.north.active=="栗子炉房":return .8
	var d:=hear_dist()
	return .54*(1.-smoothstep(1.7,7.4,d))

func sound_steady(expect:float,tol:float,label:String)->void:
	wait_s(1.6) # gain 以 1-exp(-9dt) 收敛，1.6s 后残差 <1e-6
	var g:float=st.gain
	check(absf(g-expect)<tol,label,{"gain":snappedf(g,.001),"expect":expect,
		"target":snappedf(listen_target(),.001),"playing":st.rattle.playing,
		"db":snappedf(st.rattle.volume_db,.1),"d":snappedf(hear_dist(),.2)})
	if st.rattle.playing:
		check(absf(st.rattle.volume_db-linear_to_db(maxf(g,.0001)))<.01,"sound_db",
			label+" volume_db 与 gain 不一致",{"db":st.rattle.volume_db,"gain":g})

func bark_snapshot()->Dictionary:
	return {"visible":st.box.visible,"call_no":st.call_no,"age":snappedf(st.age,.01),
		"text":st.words.text,"near":st.near}

func wait_call(prev_no:int,label:String)->bool:
	var got:bool=wait_until(func():return st.call_no!=prev_no,3.,label+" 未等到叫卖",
		{"prev":prev_no,"age":snappedf(st.age,.01),"gap":snappedf(gap_anchor(),.2)})
	if not got:return false
	check(st.call_no==(prev_no+1)%st.CALLS.size(),"bark_no",label+" 叫卖序号应轮转 +1",
		{"prev":prev_no,"got":st.call_no})
	check(st.words.text==st.CALLS[st.call_no],"bark_text",label+" 文案与序号不符",
		{"no":st.call_no,"text":st.words.text})
	# 命中即读：叫卖刚发生（回程进环的叫卖到停稳约再走 1~2s）。
	check(st.age<2.6,"bark_age",label+" 叫卖时 age 应刚重置",{"age":snappedf(st.age,.01)})
	var shown:bool=wait_until(func():return st.box.visible,1.5,label+" 气泡未随叫卖显示",
		{"age":snappedf(st.age,.01)})
	check(shown,"bark_shown",label+" 气泡未显示",{"no":st.call_no})
	obs(label,{"call_no":st.call_no,"text":st.words.text,"anchor_box":to_jsonable(st.box.position)})
	return shown

## 保证一次「离开叫卖迟滞环→等 age>8→回到炉前」的可控叫卖；返回触发到的 call_no。
func fresh_call(prev_no:int,label:String)->int:
	if gap_anchor()<6.4:
		var done:=false
		for h:Vector2 in [HOP,Vector2(-22.5,-39.5),Vector2(-27.,-40.)]:
			if not sim.nav.allows(0,h):continue
			if settle(0,h,20.,label+" · 退出叫卖环"):done=true
			break
		if not done:return -1
	if not wait_until(func():return st.age>8.,10.,label+" · 等 age>8",{"age":snappedf(st.age,.01)}):return -1
	if not settle(0,FRONT,30.,label+" · 回到炉前"):return -1
	if not wait_call(prev_no,label):return -1
	return st.call_no

func tumble_pen()->float:
	var worst:=-INF
	for i in st.tumble.COUNT:
		worst=maxf(worst,st.tumble.pos[i].length()+st.tumble.radius[i]-Tumble.BORE)
	return worst

# ---------------- 用例 ----------------

## 1. 启动与开门判据：--free-life 入口、隔离、18:00 营业中。
func case_entry()->void:
	phase_name="1_entry_open"
	check("--free-life" in OS.get_cmdline_user_args(),"launch_free_life","必须以 --free-life 启动",
		{"args":OS.get_cmdline_user_args()})
	check(DisplayServer.get_name()=="headless" and AudioServer.get_driver_name()=="Dummy",
		"headless_dummy","必须 headless + Dummy 音频",
		{"display":DisplayServer.get_name(),"audio":AudioServer.get_driver_name()})
	var ud:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path(OUT).replace("\\","/").to_lower()
	check(ud.begins_with(base),"user_isolated","user:// 不在隔离目录内",{"user":ud})
	check(sim.people.size()==5,"sim_ready","五只未就绪",{})
	check(not app.tale.guiding(),"tale_off","不应进入两日故事",{"key":app.tale.st.key})
	check(not app.ui.motion_off,"motion_on","减少动态应默认关闭（翻滚用例依赖）",{})
	check(app.ui.visible and app.ui.page=="","hud_on","HUD 应可见且无页面",{})
	check(st!=null and st.box!=null and st.words!=null and st.rattle!=null,"stall_built","栗子炉未建好",{})
	check(Tumble.COUNT==60 and Tumble.ROWS*Tumble.IN_ROW==60,"count_60","应为 60 颗",
		{"COUNT":Tumble.COUNT})
	check(st.tumble.fruit.instance_count==60,"instance_60","MultiMesh 应 60 实例",
		{"n":st.tumble.fruit.instance_count})
	check(sim.open("栗香记"),"open_18h","默认 18:00 栗香记应营业中",{"min":sim.minutes})
	check(sim.open("栗香记")==(sim.minutes>=600. and sim.minutes<1320.),"open_hours",
		"营业判据应为 10:00–22:00",{})
	check(st.bear.visible and st.grate.visible,"open_visible","营业时店员与炉口炭火应显示",
		{"bear":st.bear.visible,"grate":st.grate.visible})
	# 开局营业中时 last_open 初值为 true，首次 update 不翻转参数；north_steam.gdshader 的
	# uniform roasting 默认即 true，所以「有效状态=冒烟」仍成立。翻转赋值证据在 case_closing。
	var roast:Variant=app.exhaust.get_shader_parameter("roasting")
	check(roast==null or roast==true,"roasting_on","开局排烟有效状态应为冒烟（参数未置位时 shader 默认 true）",
		{"param":roast})
	check(not st.rattle.playing and st.rattle.volume_db==-72.,"rattle_idle","远离时翻炒声应静默",
		{"db":st.rattle.volume_db})
	obs("spawn",{"leader":to_jsonable(sim.actor().p),"zone":sim.actor().zone,
		"min":snappedf(sim.minutes,.1),"selected":sim.selected})
	# 打烊边界（纯函数层，随即还原，不影响后续真链路用例）：
	var keep:float=sim.minutes
	sim.minutes=10.*60.+59.99
	var in_open:bool=sim.open("栗香记")
	sim.minutes=22.*60.
	var out_open:bool=sim.open("栗香记")
	sim.minutes=keep
	check(in_open and not out_open,"open_boundary","10:00–22:00 边界判定",
		{"in":in_open,"out":out_open})

## 2. 靠近出叫卖后消失：_TIMEOUT 消失、原地 8 秒内不重叫、走远消失、回来再叫。
func case_bark()->void:
	phase_name="2_bark_cycle"
	if not settle(0,FRONT,120.,"走到栗香记炉前"):return
	var before:=bark_snapshot()
	obs("arrived_front",{"gap":snappedf(gap_anchor(),.2),"bark":before,
		"hear_d":snappedf(hear_dist(),.2)})
	# 拿到一次干净的叫卖：必要时先退出叫卖环再回。
	var no:int=st.call_no
	if not before.visible:
		no=fresh_call(no,"首叫")
		if no<0:return
	else:
		check(st.words.text==st.CALLS[st.call_no],"bark_text","路上已触发的叫卖文案应与序号一致",{})
	# 3.55s 后气泡自行消失（靠近出叫卖后消失·超时支）。
	var hidden:bool=wait_until(func():return not st.box.visible and st.age>=3.55,5.,"叫卖未按时消失",
		bark_snapshot())
	check(hidden,"bark_disappear_timeout","叫卖约 3.55s 后应消失",{})
	# 原地站着：age 过 8 也不许在原地重叫（near 持续为真）。
	wait_s(4.2)
	check(st.call_no==no,"bark_no_refire_while_near","原地持续可见时不应重叫",
		{"no":no,"now":bark_snapshot()})
	check(st.near and gap_anchor()<4.39,"near_state","站位应保持可见状态",{})
	# 走远：气泡收起、near=false（靠近出叫卖后消失·离开支）+ 远距收声。
	var far_ok:bool=settle(0,FAR,40.,"走到远听点")
	if far_ok:
		check(not st.near and not st.box.visible,"bark_disappear_leave","走远后 near 应解除、气泡收起",
			{"gap":snappedf(gap_anchor(),.2),"bark":bark_snapshot()})
		wait_s(2.2)
		check(not st.rattle.playing and st.gain<=.001,"sound_far_stop","距音源≈10m 翻炒声应收起",
			{"gain":snappedf(st.gain,.001),"d":snappedf(hear_dist(),.2)})
		no=fresh_call(no,"回归再叫")
		check(no>=0,"bark_refire","离开再回来应触发新一轮叫卖",{})

## 3. 翻炒音效近远：炉前≈0.54、中距按公式衰减、特写≈0.8、进 UI 页即停。
func case_sound()->void:
	phase_name="3_sound_distance"
	sound_steady(.54,.06,"炉前音量≈0.54")
	if not settle(0,MID,30.,"走到中距听点"):return
	var d:=hear_dist()
	check(absf(d-5.0)<.6,"mid_distance","中距听点应距音源≈5m",{"d":snappedf(d,.2)})
	var target:float=.54*(1.-smoothstep(1.7,7.4,d))
	sound_steady(target,.08,"中距音量按距离衰减")
	if not settle(0,FRONT,30.,"回到炉前"):return
	# 进 UI 页（B=背包）立即收声，退出恢复。
	press(KEY_B)
	step_once()
	check(app.ui.page!="","page_open","背包页应打开",{"page":app.ui.page})
	check(not st.rattle.playing,"sound_page_stop","打开 UI 页翻炒声应立即收起",
		{"gain":snappedf(st.gain,.001)})
	press(KEY_ESCAPE)
	step_once()
	check(app.ui.page=="","page_close","背包页应关闭",{"page":app.ui.page})
	sound_steady(.54,.06,"关页后音量恢复")

## 4. F(g.interact) 进退栗子炉房：机位、特写音量、特写叫卖节奏、F/W 退出。
func case_room()->void:
	phase_name="4_furnace_room_f"
	# 等叫卖节奏窗口（age>3.75 才允许特写进场首帧叫卖）。
	wait_until(func():return st.age>3.75,12.,"等特写叫卖窗口",{"age":snappedf(st.age,.01)})
	var prev:int=st.call_no
	press(KEY_F)
	step_once()
	check(app.north.active=="栗子炉房","room_enter","F 应进入栗子炉房特写",
		{"active":app.north.active,"msg":String(sim.message)})
	if app.north.active!="栗子炉房":return
	step_once()
	var eye:=Vector3(-24.422,2.235,-43.584)
	check(app.camera.position.distance_to(eye)<.02,"room_camera","特写机位应落在炉口前",
		{"cam":to_jsonable(app.camera.position)})
	check(absf(app.camera.fov-45.5)<.01,"room_fov","特写 fov 应 45.5",{"fov":app.camera.fov})
	sound_steady(.8,.06,"特写音量≈0.8")
	var called:bool=wait_until(func():return st.box.visible and st.call_no!=prev,2.5,"特写进场应叫卖",
		{"prev":prev,"age":snappedf(st.age,.01)})
	check(called,"room_bark","特写进场应触发一次叫卖",{})
	if called:check(st.words.text==st.CALLS[st.call_no],"room_bark_text","文案与序号一致",{})
	# 特写内驻留：close_up 持续为真，不许连发；3.55s 后气泡应收起。
	wait_s(4.)
	check(not st.box.visible,"room_bark_hidden","特写叫卖 3.55s 后应收起",{"age":snappedf(st.age,.01)})
	var no_now:int=st.call_no
	wait_s(1.)
	check(st.call_no==no_now,"room_bark_no_spam","特写驻留期间 call_no 不应增长",
		{"no":no_now,"now":st.call_no})
	# F 退出。
	press(KEY_F)
	step_once()
	check(app.north.active=="","room_exit_f","再按 F 应退出特写",{"active":app.north.active})
	wait_s(1.)
	check(app.camera.position.distance_to(eye)>.05,"room_camera_back","退出后镜头应离开特写机位",
		{"cam":to_jsonable(app.camera.position)})
	# W（非 P/H/Space/F）也应退出特写。
	wait_until(func():return st.age>3.75,12.,"等叫卖窗口2",{})
	press(KEY_F)
	step_once()
	check(app.north.active=="栗子炉房","room_reenter","F 应再次进入特写",{"active":app.north.active})
	if app.north.active=="栗子炉房":
		send_key(KEY_W,true)
		step_once()
		send_key(KEY_W,false)
		app.held.clear()
		check(app.north.active=="","room_exit_w","特写中按移动键应退出",{"active":app.north.active})
		release_keys()
		wait_s(.5)

## 5. 60 颗翻滚：有起落、不穿铁、滚筒同步、速度上限。
func case_tumble()->void:
	phase_name="5_tumble_60"
	check(not app.ui.motion_off,"motion_on","翻滚用例需要动效开启",{})
	var t=st.tumble
	var frames:=84 # ≈4.2s
	var max_rise:=0
	var max_fall:=0
	var both_frames:=0
	var worst_pen:=-INF
	var ymin:={}
	var ymax:={}
	# 逐帧记录最大离开初始角度的幅度。栗子会反向翻滚，末帧可恰好回到起点。
	var ang0=t.angles.duplicate()
	var excursion:=PackedFloat64Array()
	excursion.resize(t.COUNT)
	var unwrapped:float=t.angle
	var prev_angle:float=t.angle
	var vel_bad:=0
	for f in frames:
		step_once()
		worst_pen=maxf(worst_pen,tumble_pen())
		var rise:=0
		var fall:=0
		for i in t.COUNT:
			excursion[i]=maxf(excursion[i],absf(t.angles[i]-ang0[i]))
			var y:float=t.pos[i].y
			ymin[i]=minf(ymin.get(i,INF),y)
			ymax[i]=maxf(ymax.get(i,-INF),y)
			var v:float=t.vel[i].y
			if v>.08:rise+=1
			if v<-.08:fall+=1
			if t.vel[i].length()>2.91+1e-6:vel_bad+=1
		max_rise=maxi(max_rise,rise)
		max_fall=maxi(max_fall,fall)
		if rise>0 and fall>0:both_frames+=1
		var da:float=fposmod(t.angle-prev_angle,TAU)
		unwrapped+=da
		check(da>=0.,"angle_backwards","滚筒角度不应倒转",{"frame":f,"da":da})
		prev_angle=t.angle
		check(absf(t.drum.rotation.z-t.angle)<1e-6,"drum_sync","滚筒转角应与仿真同步",
			{"frame":f})
	check(worst_pen<=1e-5,"no_through_iron","任一时刻不得穿透桶壁 BORE=0.475",
		{"worst_pen_m":snappedf(worst_pen,1e-6)})
	check(vel_bad==0,"vel_limit","速度应被 limit_length(2.91) 约束",{"violations":vel_bad})
	check(max_rise>=5 and max_fall>=5,"tumble_rise_fall","窗口内应同时存在上升与下落的栗子",
		{"max_rise":max_rise,"max_fall":max_fall,"both_frames":both_frames})
	check(both_frames>=20,"tumble_both","上升与下落应大量同帧出现",{"frames":both_frames})
	var spread:=0
	var max_range:=0.
	var ranges:Array=[]
	for i in t.COUNT:
		var r:float=ymax[i]-ymin[i]
		ranges.append(snappedf(r,.001))
		max_range=maxf(max_range,r)
		if r>.02:spread+=1
	ranges.sort()
	check(spread>=30,"tumble_span","应有 ≥30 颗经历 >2cm 的升降",{"spread":spread,"max_range":snappedf(max_range,.001),
		"median_range":ranges[30]})
	var rotated:=0
	for i in t.COUNT:
		if excursion[i]>.01:rotated+=1
	check(rotated==t.COUNT,"tumble_rotate","位移应带动自转",{"rotated":rotated})
	check(unwrapped>3.,"drum_advanced","4.2s 滚筒应转过约 5.5rad",{"rad":snappedf(unwrapped,.01)})
	obs("tumble_stats",{"max_pen_m":snappedf(worst_pen,1e-6),"max_rise":max_rise,"max_fall":max_fall,
		"both_frames":both_frames,"spread":spread,"max_range":snappedf(max_range,.001),
		"rad":snappedf(unwrapped,.01)})

## 6. 暂停：翻滚冻结、音效收起、店员动作冻结；恢复后继续。
func case_pause()->void:
	phase_name="6_pause"
	var t=st.tumble
	wait_until(func():return not st.box.visible,6.,"等气泡先收起再暂停",{"age":snappedf(st.age,.01)})
	var pos0=t.pos
	var ang0:float=t.angle
	var bear0:Vector3=st.bear.position
	var rot0:Vector3=st.bear.rotation
	var age0:float=st.age
	press(KEY_SPACE)
	step_once()
	check(sim.pace==0. and app.paused,"paused","空格应暂停",{"pace":sim.pace,"paused":app.paused})
	check(not st.rattle.playing and st.gain==0.,"pause_sound","暂停应立即收声",
		{"gain":st.gain})
	steps(30)
	check(t.angle==ang0 and t.pos==pos0,"pause_tumble","暂停期间翻滚应完全冻结",
		{"d_angle":t.angle-ang0})
	check(st.bear.position==bear0 and st.bear.rotation==rot0,"pause_bear","店员动作应冻结",{})
	check(st.age==age0,"pause_age","叫卖计时应冻结",{})
	check(not st.box.visible,"pause_bubble","暂停前无气泡则保持无气泡",{})
	press(KEY_SPACE)
	step_once()
	check(sim.pace>0. and not app.paused,"resume","空格应恢复",{"pace":sim.pace})
	var moved:bool=wait_until(func():return t.angle!=ang0,1.5,"恢复后翻滚应继续",{})
	check(moved,"resume_tumble","恢复后翻滚应继续",{})
	wait_s(1.)
	check(st.rattle.playing and st.gain>.001,"resume_sound","恢复后翻炒声应回来",
		{"gain":snappedf(st.gain,.001)})
	obs("pause_done",{"angle":snappedf(t.angle,.001)})

## 7. 减少动态：翻滚停、店员钉在原位；关闭后恢复。
func case_motion_off()->void:
	phase_name="7_motion_off"
	var t=st.tumble
	app.ui.motion_off=true
	step_once()
	var ang0:float=t.angle
	steps(30)
	check(t.angle==ang0,"motion_tumble_frozen","减少动态下翻滚应停",
		{"d":t.angle-ang0})
	check(st.bear.position==st.HOME,"motion_bear_home","店员应钉在 HOME",
		{"p":to_jsonable(st.bear.position)})
	check(st.bear.rotation==Vector3(0.,-.16,0.),"motion_bear_rot","店员转角应固定",
		{"r":to_jsonable(st.bear.rotation)})
	obs("motion_sound",{"playing":st.rattle.playing,"gain":snappedf(st.gain,.001)})
	app.ui.motion_off=false
	var moved:bool=wait_until(func():return t.angle!=ang0,1.5,"关闭减少动态后翻滚应恢复",{})
	check(moved,"motion_resume","关闭减少动态后翻滚应恢复",{})
	wait_s(1.)
	check(st.bear.position.distance_to(st.HOME)>.0001 or st.bear.rotation!=Vector3(0.,-.16,0.),
		"motion_bear_alive","恢复后店员应重新动起来",{"p":to_jsonable(st.bear.position)})

## 8. 关店（打烊）：气泡收起不再来、店员与炭火隐藏、roasting 熄、收声；复业恢复。
func case_closing()->void:
	phase_name="8_closing"
	var prev:int=st.call_no
	sim.minutes=22.*60.+.5 # fixture：直接到 22:00:30，判定仍走 sim.open→update 真链路
	step_once()
	check(not sim.open("栗香记"),"closed_flag","22:00 后应判打烊",{"min":sim.minutes})
	check(not st.bear.visible and not st.grate.visible,"closed_visible","打烊应藏店员与炭火",{})
	check(app.exhaust.get_shader_parameter("roasting")==false,"roasting_off","roasting 应熄",{})
	check(not st.near and not st.box.visible,"closed_bubble","打烊应收起气泡",
		{"bark":bark_snapshot()})
	check(not st.rattle.playing and st.gain==0.,"closed_sound","打烊应收声",{"gain":st.gain})
	wait_s(3.)
	check(not st.box.visible and st.call_no==prev,"closed_no_bark","打烊后站在炉前也不再来叫卖",
		{"bark":bark_snapshot(),"prev":prev})
	check(st.age>=30.,"closed_age","打烊期间 age 应钉在 30",{"age":snappedf(st.age,.01)})
	sim.minutes=21.*60. # fixture：复业
	step_once()
	check(sim.open("栗香记"),"reopen_flag","21:00 应恢复营业",{"min":sim.minutes})
	check(st.bear.visible and st.grate.visible,"reopen_visible","复业应恢复店员与炭火",{})
	check(app.exhaust.get_shader_parameter("roasting")==true,"roasting_back","roasting 应复燃",{})
	wait_s(.5)
	check(st.rattle.playing,"reopen_sound","复业后近处翻炒声应恢复",{"gain":snappedf(st.gain,.001)})
	wait_call(prev,"复业叫卖")

## 9. 进室内（栗香记 18 号店）：气泡收起、收声；回到街上恢复。
func case_indoor()->void:
	phase_name="9_indoor"
	# 现成气泡：若无则制造一次。
	if not st.box.visible:
		var no:int=fresh_call(st.call_no,"进店前叫卖")
		if no<0:return
	check(st.box.visible,"bubble_before","进店前气泡应在场",{"bark":bark_snapshot()})
	press(KEY_ENTER) # shop_door：station 在 18 号店触发盒内 → order 进室内
	step_once()
	var t0:Dictionary=sim.actor()
	check(not t0.tasks.is_empty(),"order_room","Enter 应派进店任务",
		{"tasks":t0.tasks.size(),"msg":String(sim.message)})
	if t0.tasks.is_empty():return
	mark("enter_room_order")
	# 逐帧走到换区：记录翻区那一帧的气泡状态，随后验证 zone!=0 分支的收气泡与收声。
	var flip:Dictionary={}
	for i in int(40./DT):
		step_once()
		if int(sim.actor().zone)!=0:
			flip={"bark":bark_snapshot(),"zone":sim.actor().zone,"p":to_jsonable(sim.actor().p)}
			break
	if flip.is_empty():
		check(false,"enter_timeout","限时内未进入室内",{"zone":sim.actor().zone,"p":to_jsonable(sim.actor().p)})
		return
	mark("room_entered")
	check(int(flip.zone)==18,"room_zone","应进入栗香记室内 zone 18",{"flip":flip})
	obs("flip_bark",flip)
	check(not st.box.visible and not st.near,"indoor_bubble","进室内应收起气泡且 near 解除",
		{"bark":bark_snapshot()})
	check(not st.rattle.playing and st.gain==0.,"indoor_sound","进室内应收翻炒声",{"gain":st.gain})
	steps(40) # 室内驻留 2s：update 对 zone!=0 早退，气泡不得复现
	check(not st.box.visible,"indoor_stay","室内驻留期间气泡应保持收起",{})
	check(idle_all(),"indoor_idle","全队应在店内停稳",{})
	# 回到街上：Enter 触发 shop_door 出店。
	press(KEY_ENTER)
	step_once()
	mark("exit_room_order")
	if not wait_until(func():return int(sim.actor().zone)==0,40.,"出店超时",
		{"zone":sim.actor().zone}):return
	if not settle(0,FRONT,30.,"出店后回到炉前"):return
	wait_s(1.)
	check(st.rattle.playing,"street_sound_back","回到街上翻炒声应恢复",{"gain":snappedf(st.gain,.001)})
	var no:int=fresh_call(st.call_no,"出店回归叫卖")
	check(no>=0,"street_bark_back","回到街上应能再来叫卖",{})
	mark("done")

# ---------------- 主流程 ----------------

func _initialize()->void:
	run.call_deferred()

func run()->void:
	var start_ms:=Time.get_ticks_msec()
	print("== snow_chestnut start godot=",Engine.get_version_info().get("string"),
		" pid=",OS.get_process_id()," ==")
	print("ENV display=",DisplayServer.get_name()," audio=",AudioServer.get_driver_name(),
		" user_dir=",ProjectSettings.globalize_path("user://")," args=",OS.get_cmdline_user_args())
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		print("FATAL require headless and Dummy audio")
		quit(2)
		return
	var ud:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path(OUT).replace("\\","/").to_lower()
	if not ud.begins_with(base):
		print("FATAL user:// not inside ",OUT," isolated APPDATA; abort to protect player saves")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	app=load("res://snow_street/life.tscn").instantiate()
	if app==null:
		print("FATAL cannot instantiate life.tscn")
		quit(2)
		return
	root.add_child(app)
	current_scene=app
	app.set_process(false)
	app.user_save="user://snow_chestnut.cfg"
	if FileAccess.file_exists(app.user_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(app.user_save))
	sim=app.sim
	st=app.chestnuts
	step_once() # 走一帧真实 _process，让 chestnuts.update 先跑起来
	case_entry()
	case_bark()
	case_sound()
	case_room()
	case_tumble()
	case_pause()
	case_motion_off()
	case_closing()
	case_indoor()
	print("== snow_chestnut elapsed_s=",snappedf(float(Time.get_ticks_msec()-start_ms)/1000.,.01)," ==")
	write_report()
	print("RESULT: ","PASS" if errors==0 else "FAIL")
	# 叫卖声和场景都在本帧末回收，等播放队列和场景释放后再退出。
	st=null
	sim=null
	app.queue_free()
	app=null
	await process_frame
	await process_frame
	quit(1 if errors>0 else 0)

const UNTESTED:=["真实声音输出（--audio-driver Dummy 静音，仅验 playing/volume_db/gain 状态层）",
	"画面本身：翻滚视觉、气泡样式与屏幕遮挡、炉房特写构图、炭火与排烟粒子（headless 不渲染）",
	"触屏 HUD 与手机布局下的气泡位置（本单未启用 --touch-preview）",
	"打烊后在栗香记店内按 F/Enter 买栗子的交易链路（交易与存档非本单判据）",
	"真实玩家目录与旧档兼容（全程隔离在 snow_chestnut/appdata，未触碰）"]

func write_report()->void:
	var f:=FileAccess.open(OUT.path_join("report.json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(to_jsonable({"checks":checks,"errors":errors,
			"result":"PASS" if errors==0 else "FAIL","untested":UNTESTED,
			"timeline":timeline,"observations":observations,"fails":fails,
			"args":OS.get_cmdline_user_args()}),"  "))
		f.close()
	var f2:=FileAccess.open(OUT.path_join("failures.txt"),FileAccess.WRITE)
	if f2!=null:
		for item in fails:f2.store_line(JSON.stringify(to_jsonable(item)))
		f2.close()
	print("SUMMARY checks=",checks," errors=",errors," untested=",UNTESTED.size(),
		" obs=",observations.size())
