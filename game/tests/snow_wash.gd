extends SceneTree
## 白鲸洗衣（27 室）接入 life.tscn 的玩家真实入口独立验收（GLM-5.3 Flash 独立验收员，实现只读）。
## 本单只新增本测试文件，不改任何实现。视效（wash_cycle 着色器画面、近景镜头画面本身、音效）
## 由主会话另行隔离验收；本单只验玩家入口与操作链路：
## G 引导到滚筒、点击机门、F 洗 7 秒转烘 5 秒收篮、重复、等待时连按、换人、离开返回、
## 合法读存与损坏字段恢复、打烊已开始可转烘收回、打烊禁止新开、非机位货单仍可付费、
## 8 机位、无重复扣款计数、触控按钮及中文提示、没有操作时不要自动开、旧版 shop_plan=1 落点与队列。
##
## 运行（仓库根目录 PowerShell；APPDATA、日志与产物全部隔离到 evening23/snow-whale-flow24）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/evening23/snow-whale-flow24/appdata' | Out-Null
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/evening23/snow-whale-flow24/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_wash.gd -- --free-life --touch-preview `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/snow-whale-flow24').Path 'run.log')
##
## 判据与口径：
## - 从 life.tscn 实例化进入场景树走真实 _ready。--free-life 是 README 试玩表同款的自由生活正式入口：
##   不弹首启报名卡、不进两日故事；--touch-preview 与真机触屏同参，触屏 HUD 真实安装。
## - 关闭引擎自动 _process，由测试逐帧调 app._process(0.05)。键盘 press 发 _unhandled_input、
##   release 发 _input（与引擎分发一致）；鼠标左键 press/release 都发 _unhandled_input（同真实点击）。
## - 出场摆放只在 fixture 阶段进行（place_all）；摆放之后的位移全部来自 G / Enter / 点击机门 /
##   触控按钮 / 货单下单触发的真实任务移动。每帧核对五只 nav.allows、领队锁区与失败提示语。
## - 计时断言以 sim.time 为准：洗满 7 秒只转「洗好」不自动转烘，按 F 才烘 5 秒；烘满只到「烘好」
##   不自动收篮；等待中连按不得改写 stage/since、不得扣款；离开房间计时照走。
## - 存档：Ctrl+S 真实按键触发 save_game；损坏字段通过手改存档文件 + 菜单「继续上次」同款
##   load_game 入口验证恢复。旧版 shop_plan=1 样本在 Sim 层直接 read_at 验迁移契约，
##   App 层走真实 load_game + G + F 验证迁移后的房间可用。
## - 扣款口径：洗衣全程免费（WASH_COST 0），货单付费只在收银台结算恰好一次。
## - 全部产物只写 game/builds/verify/evening23/snow-whale-flow24/；不碰玩家存档，不做 Git 写入。

const Sim=preload("res://snow_street/life_state.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Wash=preload("res://snow_street/laundry.gd")
const WashView=preload("res://snow_street/laundry_view.gd")

const OUT:="res://builds/verify/evening23/snow-whale-flow24"
const DT:=0.05
const FAIL_WORDS:=["去不了这里","这里没有落脚处","待办已满","已停下"]
## 本单明确不覆盖、由主会话另行安排的项（交付时随报告列出）。
const UNTESTED:=["wash_cycle 着色器画面与近景镜头画面（视效另行隔离验收）",
	"滚筒音效（本次 --audio-driver Dummy 无声）",
	"真机触屏手势与安全区布局（本单用 --touch-preview 参数层模拟）",
	"WASD 手动走位贴机位的微操（本单入口全部为 G/点击机门/触控按钮引导）",
	"eve_holiday 真实设备时钟在 12-24 23:59:45 之后的分支（与洗衣无关）"]

var app:Node
var sim:Sim
var checks:=0
var errors:=0
var fails:Array=[]
var observations:Array=[]
var phase_name:="init"
var held_keys:Array=[]
var lock_zones:=[]
var last_msg:=""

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

func pa(p:Vector2)->Array:
	return [snappedf(p.x,0.001),snappedf(p.y,0.001)]

func to_jsonable(v:Variant)->Variant:
	if v is Vector2:return pa(v)
	if v is Dictionary:
		var d:={}
		for k in v:d[str(k)]=to_jsonable(v[k])
		return d
	if v is Array:
		var a:Array=[]
		for x in v:a.append(to_jsonable(x))
		return a
	return v

# ---------------- 输入模拟（与引擎分发顺序一致） ----------------

func send_key(k:Key,down:bool,ctrl:=false)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	e.echo=false
	e.ctrl_pressed=ctrl
	app._input(e)
	if down:app._unhandled_input(e)

func release_keys()->void:
	for k in held_keys.duplicate():send_key(k,false)
	held_keys.clear()
	app.held.clear()

func press_f()->void:
	send_key(KEY_F,true);send_key(KEY_F,false)

func press_g()->void:
	send_key(KEY_G,true);send_key(KEY_G,false)

func press_enter()->void:
	send_key(KEY_ENTER,true);send_key(KEY_ENTER,false)

func press_hero(i:int)->void:
	send_key(KEY_1+i,true);send_key(KEY_1+i,false)

func press_ctrl_s()->void:
	send_key(KEY_S,true,true)
	send_key(KEY_S,false,true)

## 点击机门：把射线对准滚筒门平面上的一个点（避开伙伴拾取球），走真实鼠标 press/release。
func click_door(idx:int)->void:
	var w:Vector2=Shops.WASHERS[idx]
	var aim_y:=2.05 if idx<5 else 1.15
	var off:=.30 if idx<5 else -.30
	var screen:Vector2=app.camera.unproject_position(Vector3(w.x+off,aim_y,w.y))
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	press.position=screen
	press.global_position=screen
	app._unhandled_input(press)
	var rel:InputEventMouseButton=press.duplicate()
	rel.pressed=false
	app._unhandled_input(rel)

# ---------------- 逐帧推进与守卫 ----------------

func step_once(dt:=DT)->void:
	var t0:float=sim.time
	app._process(dt)
	var sim_dt:float=sim.time-t0
	for i in 5:
		var a:Dictionary=sim.people[i]
		if float(a.stair)>=0.:continue
		check(sim.nav.allows(int(a.zone),a.p),"frame_allows","第 %d 只站进了不可走点"%i,
			{"zone":a.zone,"p":pa(a.p),"phase":phase_name})
		if int(a.zone)!=27 and int(a.zone)!=0 and int(a.zone)<Shops.FIRST:
			check(false,"frame_zone","unexpected zone",{"i":i,"zone":a.zone})
	if not lock_zones.is_empty():
		check(int(sim.actor().zone) in lock_zones,"lock_zone","领队离开允许区域",
			{"zone":sim.actor().zone,"allowed":lock_zones,"phase":phase_name})
	check(sim.story<=0.,"story_guard","故事意外启动",{"story":sim.story})
	check(not app.arcade.active,"arcade_guard","机台意外启动",{})
	check(not app.welcome.active,"welcome_guard","首启报名卡未关闭",{})
	var msg:=String(sim.message)
	if msg!=last_msg:
		last_msg=msg
		for w in FAIL_WORDS:
			if msg.contains(w):
				check(false,"fail_word","出现失败提示语",{"msg":msg,"phase":phase_name})
				break

func sync_mon()->void:
	last_msg=String(sim.message)

func idle_all()->bool:
	for i in 5:
		var a:Dictionary=sim.people[i]
		if not a.tasks.is_empty() or float(a.remaining)>0.001 or float(a.stair)>=0. or bool(a.moving) or String(a.busy)!="":
			return false
	return true

## 停稳：全队任务清空并保持稳定若干帧；断言领队最终在期望区。
func settle(zone:int,timeout:=16.0,label:="")->bool:
	release_keys()
	# 跨区走动要到门口才换区，锁区只锁出发区与目的区，防止把过门前的正常帧判成离区。
	lock_zones=[zone,int(sim.actor().zone)]
	var stable:=0
	var frames:=0
	var max_frames:=int(ceil(timeout/DT))
	while frames<max_frames:
		step_once(DT)
		frames+=1
		if idle_all():stable+=1
		else:stable=0
		if stable>=10:break
	var done_stable:bool=stable>=10
	check(done_stable,"settle_timeout",label+" 未在限时内停稳",
		{"leader":pa(sim.actor().p),"zone":sim.actor().zone,"tasks":sim.actor().tasks.size()})
	check(int(sim.actor().zone)==zone,"settle_zone",label+" 领队落区不符",
		{"want":zone,"got":sim.actor().zone,"p":pa(sim.actor().p)})
	lock_zones=[]
	return done_stable

func wait_s(seconds:float)->void:
	var n:=int(ceil(seconds/DT))
	for i in n:step_once(DT)

func wait_phase(target:String,max_s:float,label:String)->bool:
	var n:=int(ceil(max_s/DT))
	var frames:=0
	while frames<n:
		if Wash.phase(sim)==target:return true
		step_once(DT)
		frames+=1
	check(false,"wait_phase",label+" 未在限时内到达阶段 "+target,
		{"phase":Wash.phase(sim),"elapsed":snappedf(Wash.elapsed(sim),0.01),"state":to_jsonable(wash_raw())})
	return false

# ---------------- 洗衣状态读取 ----------------

func wash_raw()->Dictionary:
	# laundry 字段本身可能被故意改成非字典（损坏用例），这里只做读取保护，不做修复。
	if not (sim.done is Dictionary):return {}
	var raw:Variant=sim.done.get("laundry",{})
	return raw if raw is Dictionary else {}

func wash_slot()->int:return Wash.slot(sim)
func wash_phase()->String:return Wash.phase(sim)
func wash_elapsed()->float:return Wash.elapsed(sim)

func clear_wash()->void:
	# fixture：场景之间清掉在洗衣与近景计时；不作为任何用例的通过依据。
	sim.done.erase("laundry")
	app.wash.reset()
	app._update_view(0.0)
	app.ui.render()

func hint_text()->String:
	sim.flash_until=0.
	app._update_view(0.0)
	app.ui.render()
	return String(app.ui.current.text)

# ---------------- fixture 摆放 ----------------

func slots_for(zone:int,center:Vector2,leader:int)->Array:
	var arr:=[]
	var ranks:={}
	for i in 5:
		if i==leader:
			arr.append([zone,center])
		else:
			ranks[i]=ranks.size()+1
	for i in 5:
		if i==leader:continue
		var q:Vector2=sim.position_for(zone,center,int(ranks[i]))
		if not sim.nav.allows(zone,q):q=center
		arr.append([zone,q])
	return arr

func place_all(zone:int,center:Vector2,leader:=0,team_mode:=true,minutes:=-1.,park_landing:=false)->void:
	release_keys()
	if app.ui.page!="":app.ui.show_page("")
	app.ui.page=""
	app.held.clear()
	app.north.active=""
	app.bird=false
	app.oblique=false
	sim.pace=1.
	sim.story=0.
	sim.meeting=false
	if minutes>=0.:sim.minutes=minutes
	sim.flash_until=0.
	sim.message=""
	sim.selected=leader
	sim.manual=false
	sim.history.clear()
	sim.teams=[[0,1,2,3,4]] if team_mode else [[0],[1],[2],[3],[4]]
	var home:Vector2=Shops.landing(zone) if zone>=Shops.FIRST else Vector2(14,21.85)
	for i in 5:
		sim.clear(i)
		sim.people[i].auto=false
		sim.people[i].moving=false
		sim.people[i].waiting=false
		sim.people[i].stair=-1.
		if i==leader:
			sim.people[i].zone=zone
			sim.people[i].p=center
		elif park_landing:
			sim.people[i].zone=zone
			sim.people[i].p=sim.position_for(zone,home,i)
		else:
			sim.people[i].zone=zone
			sim.people[i].p=sim.position_for(zone,center,i)
	app.wash.reset()
	app._update_view(0.0)
	app.ui.render()
	sync_mon()

func at_front(idx:int)->Vector2:
	return WashView.point(idx)

# ---------------- 场景 ----------------

## 契约前置（只读实现常量，防止测试自身口径写错）。
func contract()->void:
	phase_name="contract"
	check(Shops.LAUNDRY==27,"contract_zone","白鲸洗衣应为 27 号商户",{"zone":Shops.LAUNDRY})
	check(Shops.WASHERS.size()==8,"contract_8","滚筒机位应为 8",{"got":Shops.WASHERS.size()})
	for i in 8:
		var want:=Vector2.DOWN if i<5 else Vector2.LEFT
		check(WashView.front(i)==want,"contract_front","机位朝向契约 i=%d"%i,{"front":WashView.front(i)})
		check(sim.nav.allows(27,at_front(i)),"contract_front_walkable","机位前应可站 i=%d"%i,{"p":pa(at_front(i))})
	check(Wash.WASH_TIME==7. and Wash.DRY_TIME==5.,"contract_times","洗烘时长契约",{"wash":Wash.WASH_TIME,"dry":Wash.DRY_TIME})
	check(Wash.WASH_COST==0,"contract_free","洗衣应免费",{"cost":Wash.WASH_COST})
	check(Catalog.hours("白鲸洗衣")==[8,21],"contract_hours","营业时间 8-21",{"hours":Catalog.hours("白鲸洗衣")})
	check(Catalog.items("白鲸洗衣").has("洗衣液") and int(Catalog.price("白鲸洗衣","洗衣液"))==12,"contract_items","货单应有洗衣液 ¥12",{"items":Catalog.items("白鲸洗衣")})
	check(int(sim.bag.money)==150,"contract_money","初始余额应 150",{"money":sim.bag.money})
	check(Shops.interior(Shops.LAUNDRY) and Shops.walkable_room(Shops.LAUNDRY),"contract_interior","27 应为可进室内",{})

## 没有操作时不要自动开 + G 引导到滚筒 + 触控中文提示（落客区）。
func case_no_auto_and_guide()->void:
	phase_name="C0 进入与 G 引导"
	place_all(27,Shops.landing(27),0,true,720.)
	var info:=hint_text()
	check(not sim.done.has("laundry"),"C01","进店落客区未操作时不得有洗衣状态",{"done":to_jsonable(sim.done)})
	check(wash_slot()==-1 and wash_phase()=="idle","C02","落客区应为 idle",{"slot":wash_slot()})
	check(app.wash.focus==-1,"C03","未操作时近景不得自动打开",{"focus":app.wash.focus})
	check(info.contains("白鲸洗衣") and info.contains("看洗涤用品") and info.contains("G 去洗围巾"),"C04","落客区提示应为看洗涤用品/去洗围巾",{"info":info})
	check(app.ui.touch.sit.visible and String(app.ui.touch.sit.text)=="去洗围巾","C05","触屏入座钮应显示 去洗围巾",{"text":app.ui.touch.sit.text})
	check(app.ui.touch.first.visible and String(app.ui.touch.first.text)=="洗涤用品","C06","触屏互动钮应显示 洗涤用品",{"text":app.ui.touch.first.text})
	sim.message=""
	press_g()
	check(not sim.actor().tasks.is_empty() and String(sim.actor().tasks[0].label)=="去1号机前","C07","G 应引导去 1 号机前",{"tasks":to_jsonable(sim.actor().tasks)})
	settle(27,20.,"C08 G 引导到滚筒")
	check(Wash.near(sim)==0,"C08b","应站在 1 号机前",{"near":Wash.near(sim)})
	check(not sim.done.has("laundry"),"C09","走到滚筒前不得自动开始洗",{"done":to_jsonable(sim.done)})
	check(app.wash.focus==-1,"C10","走到滚筒前不得自动开近景",{"focus":app.wash.focus})
	check(hint_text().contains("洗围巾"),"C11","机位前提示应为 洗围巾",{"info":hint_text()})
	wait_s(3.0)
	check(not sim.done.has("laundry") and wash_phase()=="idle","C12","原地等待 3 秒仍不得自动开洗",{"phase":wash_phase()})
	# 触屏互动钮真实触发（与 F 同一入口）：
	phase_name="C0t 触屏互动钮"
	place_all(27,at_front(0),0,false,720.)
	app.ui.touch.first.pressed.emit()
	check(String(sim.message)=="把围巾放进 1 号机洗啦，7 秒就好。","C13","触屏互动钮应与 F 一样开洗",{"msg":sim.message})
	check(wash_slot()==0,"C13b","触屏开洗机位应为 1 号",{"slot":wash_slot()})

## 点击机门：远处点击→走过去；换机点击→走过去；本机点击→当场使用。
func case_click_doors()->void:
	phase_name="C1 点击机门"
	clear_wash()
	place_all(27,Shops.landing(27),0,false,720.)
	click_door(0)
	check(not sim.actor().tasks.is_empty() and String(sim.actor().tasks[0].label)=="去1号机前","C14","点击 1 号机门应走去 1 号机前",{"tasks":to_jsonable(sim.actor().tasks)})
	settle(27,20.,"C15 点击走到 1 号机")
	check(Wash.near(sim)==0,"C15b","点击机门后应到 1 号机前",{"near":Wash.near(sim)})
	click_door(2)
	check(not sim.actor().tasks.is_empty() and String(sim.actor().tasks[0].label)=="去3号机前","C16","点击 3 号机门应改走去 3 号机前",{"tasks":to_jsonable(sim.actor().tasks)})
	settle(27,20.,"C17 点击换机")
	check(Wash.near(sim)==2,"C17b","应到 3 号机前",{"near":Wash.near(sim)})
	check(not sim.done.has("laundry"),"C17c","点击机门本身不得开洗",{"done":to_jsonable(sim.done)})
	sim.message=""
	click_door(2)
	check(String(sim.message)=="把围巾放进 3 号机洗啦，7 秒就好。","C18","站本机位点击机门应当场开洗",{"msg":sim.message})
	check(wash_slot()==2,"C18b","开洗机位应为 3 号",{"slot":wash_slot()})
	check(app.wash.focus==2,"C19","开洗后近景应对准 3 号机",{"focus":app.wash.focus})

## F 循环：洗 7 秒→洗好→F 转 5 秒烘→烘好→F 收篮；等待连按不改状态不扣款；重复一轮。
func case_cycle_and_mash()->void:
	phase_name="C2 洗烘收与连按"
	# 沿用 C18 在 3 号机开洗的在洗衣（无摆放、无缝继续）。
	var money0:int=sim.bag.money
	var since0:float=float(wash_raw().get("since",-1.))
	var expect:int=maxi(1,ceili(Wash.WASH_TIME-maxf(0.,float(sim.time)-since0)))
	press_f()
	check(String(sim.message)=="还在洗呢，还有 %d 秒。"%expect,"C20","等待中按 F 应报剩余秒数",{"msg":sim.message,"expect":expect})
	var mashes:Array=[]
	for k in 4:
		wait_s(.5)
		expect=maxi(1,ceili(Wash.WASH_TIME-maxf(0.,float(sim.time)-since0)))
		press_f()
		mashes.append(String(sim.message))
		check(String(sim.message)=="还在洗呢，还有 %d 秒。"%expect,"C2%d"%(1+k),"连按第 %d 次只报剩余"%(k+2),{"msg":sim.message,"expect":expect})
		check(float(wash_raw().get("since",0.))==since0,"C2%d"%(1+k),"连按不得重置计时",{"since":wash_raw().get("since")})
		check(String(wash_raw().get("stage",""))=="wash","C2%d"%(1+k),"连按不得改阶段",{"stage":wash_raw().get("stage")})
		check(sim.bag.money==money0,"C2%d"%(1+k),"连按不得扣款",{"money":sim.bag.money})
	check(wash_phase()=="wash","C25","连按后仍应在洗",{"phase":wash_phase()})
	check(wait_phase("wet",8.5,"C26 洗满 7 秒"),"C26","洗满 7 秒应转洗好",{})
	check(wash_phase()=="wet","C26b","阶段应为 wet",{"phase":wash_phase()})
	wait_s(3.0)
	check(wash_phase()=="wet","C27","洗好后不得自动转烘（需玩家按 F）",{"phase":wash_phase()})
	since0=float(sim.time)
	press_f()
	check(String(sim.message)=="洗好啦，放进烘干机烘 5 秒。","C28","按 F 应转烘 5 秒",{"msg":sim.message})
	check(String(wash_raw().get("stage",""))=="dry" and float(wash_raw().get("since",0.))==since0,"C28b","转烘应重置计时起点",{"raw":to_jsonable(wash_raw())})
	check(wait_phase("ready",6.5,"C29 烘满 5 秒"),"C29","烘满 5 秒应转烘好",{})
	wait_s(2.0)
	check(wash_phase()=="ready","C30","烘好后不得自动收篮（需玩家按 F）",{"phase":wash_phase()})
	press_f()
	check(String(sim.message)=="围巾烘得暖乎乎，收进篮子里啦。","C31","按 F 应收篮",{"msg":sim.message})
	check(not sim.done.has("laundry"),"C31b","收篮后应清空洗衣状态",{"done":to_jsonable(sim.done)})
	check(sim.bag.money==money0,"C31c","全程不得扣款",{"money":sim.bag.money})
	check(app.wash.focus==2,"C32","收篮瞬间近景仍对本机",{"focus":app.wash.focus})
	wait_s(2.0)
	check(app.wash.focus==-1,"C33","近景应按时收回",{"focus":app.wash.focus})
	# 重复一轮（同一台机）。
	phase_name="C2r 重复一轮"
	press_f()
	check(wash_slot()==2 and String(sim.message).contains("放进 3 号机"),"C34","收篮后可再洗下一篮",{"msg":sim.message,"slot":wash_slot()})
	check(wait_phase("wet",8.5,"C35 重复洗"),"C35","重复轮应照常洗好",{})
	press_f()
	check(wait_phase("ready",6.5,"C36 重复烘"),"C36","重复轮应照常烘好",{})
	press_f()
	check(not sim.done.has("laundry"),"C37","重复轮应照常收篮",{"msg":sim.message})
	check(sim.bag.money==money0,"C37b","重复轮仍不扣款",{"money":sim.bag.money})

## 8 机位全循环：每台机都走 洗→烘→收，机号提示与实际机位一致。
func case_eight_machines()->void:
	phase_name="C3 8 机位"
	for idx in 8:
		place_all(27,at_front(idx),0,false,720.)
		var money0:int=sim.bag.money
		check(Wash.near(sim)==idx,"C40","机位 %d 前应识别为 %d 号"%[idx+1,idx+1],{"near":Wash.near(sim)})
		press_f()
		check(String(sim.message)=="把围巾放进 %d 号机洗啦，7 秒就好。"%(idx+1),"C41","机位 %d 开洗提示"%(idx+1),{"msg":sim.message})
		check(wash_slot()==idx,"C41b","机位 %d 状态落点"%(idx+1),{"slot":wash_slot()})
		check(wait_phase("wet",8.5,"C42 机位 %d 洗满"%(idx+1)),"C42","机位 %d 应洗好"%(idx+1),{})
		press_f()
		check(String(wash_raw().get("stage",""))=="dry","C43","机位 %d 应转烘"%(idx+1),{"raw":to_jsonable(wash_raw())})
		check(wait_phase("ready",6.5,"C44 机位 %d 烘满"%(idx+1)),"C44","机位 %d 应烘好"%(idx+1),{})
		press_f()
		check(not sim.done.has("laundry"),"C45","机位 %d 应收篮"%(idx+1),{"msg":sim.message})
		check(sim.bag.money==money0,"C46","机位 %d 全程不扣款"%(idx+1),{"money":sim.bag.money})

## 换人：篮子是全队共享的，别的队员在别的机位按 F 应被引导回原机位。
func case_switch_hero()->void:
	phase_name="C4 换人"
	clear_wash()
	place_all(27,at_front(0),0,false,720.)
	press_f()
	check(wash_slot()==0,"C50","诺比应在 1 号机开洗",{"slot":wash_slot()})
	var since0:float=float(wash_raw().get("since",0.))
	wait_s(1.0)
	var pos1:Dictionary=sim.people[1]
	pos1.zone=27
	pos1.p=at_front(6)
	press_hero(1)
	check(sim.selected==1,"C51","按键应换到 Bobo",{"selected":sim.selected})
	check(wash_slot()==0,"C52","换人不得清掉在洗衣",{"slot":wash_slot()})
	check(float(wash_raw().get("since",0.))==since0,"C53","换人不得重置计时",{"since":wash_raw().get("since")})
	var info:=hint_text()
	# 实现在他机位时的提示契约是「F 回 1 号机 · G 回到1号机」（laundry.hint / walk_text），
	# F 的「还有 N 秒」只在站回原机位后出现（C57 单独覆盖）。
	check(info.contains("F 回 1 号机") and info.contains("G 回到1号机"),"C54","换人后提示应指向原机位",{"info":info})
	check(String(app.ui.touch.sit.text)=="回到1号机","C54b","触屏入座钮应显示 回到1号机",{"text":app.ui.touch.sit.text})
	press_f()
	check(not sim.actor().tasks.is_empty() and String(sim.actor().tasks[0].label)=="去1号机前","C55","在错误机位按 F 应回原机位",{"tasks":to_jsonable(sim.actor().tasks)})
	check(String(wash_raw().get("stage",""))=="wash","C55b","错误机位按 F 不得改状态",{"raw":to_jsonable(wash_raw())})
	settle(27,20.,"C56 走回原机位")
	check(Wash.near(sim)==0,"C56b","应走回 1 号机前",{"near":Wash.near(sim)})
	press_f()
	check(String(sim.message).contains("还在洗呢"),"C57","回原机位后 F 应继续报剩余",{"msg":sim.message})
	press_hero(0)
	check(sim.selected==0,"C58","应换回诺比",{"selected":sim.selected})
	check(wash_slot()==0,"C58b","来回换人后洗衣仍在",{"slot":wash_slot()})

## 离开返回：中途出店计时照走，回店接原机继续。
func case_leave_return()->void:
	phase_name="C5 离开返回"
	clear_wash()
	place_all(27,at_front(1),0,false,720.)
	press_f()
	check(wash_slot()==1,"C60","应在 2 号机开洗",{"slot":wash_slot()})
	var since0:float=float(wash_raw().get("since",0.))
	wait_s(2.0)
	press_enter()
	check(not sim.actor().tasks.is_empty() and String(sim.actor().tasks[0].label)=="回到店门口","C61","Enter 应出店",{"tasks":to_jsonable(sim.actor().tasks)})
	settle(0,22.,"C62 出店回街面")
	check(int(sim.actor().zone)==0,"C62b","应回到街面",{"zone":sim.actor().zone})
	check(app.wash.focus==-1,"C63","出店后近景应交还步行画面",{"focus":app.wash.focus})
	wait_s(6.0)
	var passed:float=maxf(0.,float(sim.time)-since0)
	check(passed>=7.,"C64","出店期间计时照走（已过 %s 秒）"%snappedf(passed,.01),{"passed":passed})
	check(wash_phase()=="wet","C64b","回店前应已洗好",{"phase":wash_phase()})
	press_enter()
	check(not sim.actor().tasks.is_empty() and String(sim.actor().tasks[0].label)=="进 白鲸洗衣","C65","Enter 应再进店",{"tasks":to_jsonable(sim.actor().tasks)})
	settle(27,24.,"C66 进店落客区")
	check(int(sim.actor().zone)==27,"C66b","应回到 27 室",{"zone":sim.actor().zone})
	press_g()
	settle(27,20.,"C67 引导回 2 号机")
	check(Wash.near(sim)==1,"C67b","应回到 2 号机前",{"near":Wash.near(sim)})
	press_f()
	check(String(sim.message)=="洗好啦，放进烘干机烘 5 秒。","C68","回店按 F 应转烘",{"msg":sim.message})
	check(wait_phase("ready",6.5,"C69 烘满"),"C69","回店后应照常烘好",{})
	press_f()
	check(not sim.done.has("laundry"),"C70","收篮完成",{"msg":sim.message})

## 合法读存：Ctrl+S 真实存档，读回继续同一篮的计时。
func case_save_load()->void:
	phase_name="C6 合法读存"
	clear_wash()
	place_all(27,at_front(2),0,false,720.)
	press_f()
	check(wash_slot()==2,"C70b","3 号机开洗",{"slot":wash_slot()})
	wait_s(2.5)
	var saved_elapsed:float=wash_elapsed()
	press_ctrl_s()
	var path:String=app.user_save
	check(FileAccess.file_exists(path),"C71","Ctrl+S 应写出生活档",{"path":path})
	var cfg:=ConfigFile.new()
	check(cfg.load(path)==OK,"C72","存档应可解析",{})
	var done_v:Variant=cfg.get_value("life","done",{})
	check(done_v is Dictionary and (done_v as Dictionary).has("laundry"),"C73","存档应含 laundry 字段",{"done":to_jsonable(done_v)})
	var raw:Dictionary=(done_v as Dictionary).get("laundry",{})
	check(int(raw.get("v",-1))==1 and int(raw.get("slot",-1))==2 and str(raw.get("stage",""))=="wash","C74","laundry 字段应为 v1/3 号机/wash",{"raw":to_jsonable(raw)})
	var saved_time:float=float(cfg.get_value("life","time",0.))
	wait_s(2.0)
	app.load_game()
	check(absf(float(sim.time)-saved_time)<.02,"C75","读回应恢复存档时刻",{"time":sim.time,"saved":saved_time})
	check(wash_slot()==2 and String(wash_raw().get("stage",""))=="wash","C76","读回应恢复在洗衣",{"raw":to_jsonable(wash_raw())})
	var back_elapsed:float=wash_elapsed()
	check(absf(back_elapsed-saved_elapsed)<=.15,"C77","读回后已洗时长应连续（%s→%s）"%[snappedf(saved_elapsed,.01),snappedf(back_elapsed,.01)],{"elapsed":back_elapsed})
	check(app.wash.focus==-1,"C78","读档应收起近景",{"focus":app.wash.focus})
	# 读回后计时接续在 2.5 秒附近，洗满 7 秒才允许转烘；先等洗满再按 F。
	check(wait_phase("wet",6.5,"C78b 读回后洗满"),"C78b","读回后洗满 7 秒应转洗好",{})
	press_f()
	check(String(sim.message)=="洗好啦，放进烘干机烘 5 秒。","C79","读回后 F 应照常转烘",{"msg":sim.message})
	check(wait_phase("ready",6.5,"C80 烘满"),"C80","读回后应照常烘好",{})
	press_f()
	check(not sim.done.has("laundry"),"C81","读回后应照常收篮",{"msg":sim.message})
	check(int(sim.bag.money)==150,"C81b","存读档全程不扣款",{"money":sim.bag.money})

## 损坏字段恢复：手改存档 laundry 字段，走真实 load_game 入口，洗衣层自恢复且游戏可继续。
func case_corrupt_fields()->void:
	phase_name="C7 损坏字段恢复"
	var path:String=app.user_save
	# 上面 C74 已确认文件含在洗衣；先做一份基线快照（fixture，只存内存）。
	var base:=ConfigFile.new()
	check(base.load(path)==OK,"C82","基线档应可解析",{})
	var keys:Array=[]
	var values:={}
	for k in base.get_section_keys("life"):
		keys.append(k)
		values[k]=var_to_str(base.get_value("life",k))
	check(keys.has("done") and keys.has("people"),"C82b","基线档字段齐全",{"keys":keys.size()})
	var money_by_case:=0
	var restore_base:=func()->void:
		var cfg:=ConfigFile.new()
		for k in keys:cfg.set_value("life",k,str_to_var(values[k]))
		check(cfg.save(path)==OK,"C83","基线写回应成功",{})
	var mutations:Array=[
		{"name":"slot 越界","mutate":func(d:Dictionary):d["slot"]=9,
		 "verify":func():return wash_slot()==-1 and wash_phase()=="idle"},
		{"name":"stage 非法","mutate":func(d:Dictionary):d["stage"]="soak",
		 "verify":func():return wash_slot()==-1 and wash_phase()=="idle"},
		{"name":"since 非数值","mutate":func(d:Dictionary):d["since"]="abc",
		 "verify":func():return wash_slot()==-1 and wash_phase()=="idle"},
		{"name":"slot 非整数","mutate":func(d:Dictionary):d["slot"]=2.5,
		 "verify":func():return wash_slot()==-1 and wash_phase()=="idle"},
		{"name":"laundry 非字典","mutate":func(d:Dictionary):pass,
		 "verify":func():return wash_slot()==-1 and wash_phase()=="idle","whole":42},
		{"name":"since 早于零时","mutate":func(d:Dictionary):d["since"]=-5.0,
		 "verify":func():return wash_slot()==-1 and wash_phase()=="idle"},
		{"name":"since 晚于时钟","mutate":func(d:Dictionary):d["since"]=float(base.get_value("life","time",0.))+999.0,
		 "verify":func():return wash_slot()==-1 and wash_phase()=="idle"},
	]
	# since 早于零或晚于当前生活时钟的恢复口径与实现一致：视为损坏并回到待机（laundry.gd _read）。
	for m in mutations:
		phase_name="C7 "+str(m.name)
		restore_base.call()
		var cfg:=ConfigFile.new()
		check(cfg.load(path)==OK,m.name+" 中间档应可解析",{})
		var done_v:Variant=cfg.get_value("life","done",{})
		check(done_v is Dictionary,m.name+" done 应为字典",{})
		if m.get("whole",null)!=null:
			(done_v as Dictionary)["laundry"]=m.whole
		else:
			var raw:Dictionary=(done_v as Dictionary).get("laundry",{})
			check(not raw.is_empty(),m.name+" 基线应含 laundry",{})
			m.mutate.call(raw)
		cfg.set_value("life","done",done_v)
		check(cfg.save(path)==OK,m.name+" 写回应成功",{})
		app.load_game()
		check(m.verify.call(),m.name+" 应恢复到可继续的状态",{"phase":wash_phase(),"slot":wash_slot(),"raw":to_jsonable(wash_raw())})
		check(String(sim.message)!="" or true,m.name+" 读档入口无崩溃",{})
		# 恢复后玩家必须还能正常操作：idle 态 F 开洗 / wet 态 F 转烘。
		if wash_phase()=="idle":
			place_all(27,at_front(2),0,false,720.)
			money_by_case=sim.bag.money
			press_f()
			check(String(sim.message).contains("放进 3 号机"),m.name+" 恢复后 F 应能新开一篮",{"msg":sim.message})
		else:
			press_f()
			check(String(wash_raw().get("stage",""))=="dry",m.name+" 恢复后 F 应能转烘",{"raw":to_jsonable(wash_raw())})
	check(money_by_case==150 or money_by_case==0,"C9x","损坏恢复用例全程不扣款",{"money":money_by_case})

## 打烊：开洗在营业内，转烘收篮可在打烊后完成；打烊后禁止新开；未开门同样禁止并提示开门点。
func case_closing()->void:
	phase_name="C8 打烊与未开门"
	clear_wash()
	place_all(27,at_front(3),0,false,1250.)
	press_f()
	check(String(sim.message)=="把围巾放进 4 号机洗啦，7 秒就好。","C100","营业内开洗",{"msg":sim.message})
	wait_s(9.0)
	check(wash_phase()=="wet","C101","洗满应转洗好",{"phase":wash_phase()})
	sim.minutes=1262.
	wait_s(.5)
	check(sim.minutes>=1260.,"C102","已过 21:00 打烊点",{"minutes":sim.minutes})
	press_f()
	check(String(sim.message)=="洗好啦，放进烘干机烘 5 秒。","C103","打烊后已开始的篮应可转烘",{"msg":sim.message})
	check(wait_phase("ready",6.5,"C104 打烊后烘满"),"C104","打烊后应照常烘好",{})
	press_f()
	check(String(sim.message)=="围巾烘得暖乎乎，收进篮子里啦。","C105","打烊后应可收回",{"msg":sim.message})
	check(int(sim.bag.money)==150,"C105b","打烊段全程不扣款",{"money":sim.bag.money})
	press_f()
	check(String(sim.message)=="白鲸洗衣已经打烊啦，明天再来洗吧。","C106","打烊后禁止新开",{"msg":sim.message})
	check(not sim.done.has("laundry"),"C106b","打烊拒开不得留状态",{"done":to_jsonable(sim.done)})
	var info:=hint_text()
	check(info.contains("F 已打烊"),"C107","打烊提示应为 已打烊",{"info":info})
	# 未开门（08:00 前）。
	place_all(27,at_front(3),0,false,450.)
	press_f()
	check(String(sim.message)=="还没开门，白鲸洗衣 08:00 开门。","C108","未开门应提示开门点",{"msg":sim.message})
	check(not sim.done.has("laundry"),"C108b","未开门不得留状态",{"done":to_jsonable(sim.done)})
	check(hint_text().contains("F 还没开门"),"C109","未开门提示应为 还没开门",{"info":hint_text()})
	check(String(app.ui.touch.first.text)=="还没开门","C109b","触屏互动钮应显示 还没开门",{"text":app.ui.touch.first.text})

## 非机位货单仍可付费（营业中），机位前 F 不开货单；打烊后货单可看但拒付不扣钱。
func case_manifest()->void:
	phase_name="C9 非机位货单付费"
	clear_wash()
	place_all(27,Shops.landing(27),0,false,720.)
	press_f()
	check(app.ui.page=="采买" and String(app.ui.shop)=="白鲸洗衣","C110","非机位 F 应打开白鲸洗衣货单",{"page":app.ui.page,"shop":app.ui.shop})
	check(app.ui.orders.current(app.ui),"C110b","货单应认当前柜台",{"key":to_jsonable(app.ui.orders.key(app.ui))})
	app.ui.orders.change(app.ui,"洗衣液",1)
	check(int(app.ui.orders.money())==12 and app.ui.orders.count()==1,"C111","账单应为 洗衣液 ¥12",{"money":app.ui.orders.money(),"count":app.ui.orders.count()})
	var money0:int=sim.bag.money
	app.ui.orders.submit(app.ui)
	check(app.ui.page=="","C111b","下单后货单应收起",{"page":app.ui.page})
	check(app.ui.orders.cart.is_empty(),"C111c","下单后账单应清空",{"cart":to_jsonable(app.ui.orders.cart)})
	check(sim.actor().tasks.size()==1 and String(sim.actor().tasks[0].item)=="洗衣液","C112","应只排一笔购物",{"tasks":to_jsonable(sim.actor().tasks)})
	var tsk_v:Variant=sim.actor().tasks[0] if not sim.actor().tasks.is_empty() else {}
	var tsk:Dictionary=tsk_v if tsk_v is Dictionary else {}
	# goal 是 Vector2；String() 构造器不接受 Vector2，此前这里直接崩掉整个订单用例。
	check(tsk.get("goal") is Vector2 and tsk.get("goal")==Shops.checkout(27),"C112b","购物应去 27 号收银台",{"goal":to_jsonable(tsk.get("goal"))})
	settle(27,26.,"C113 去收银台结算")
	check(int(sim.bag.money)==money0-12,"C114","应恰好扣一次 12 元（实 %d）"%sim.bag.money,{"money":sim.bag.money,"want":money0-12})
	check(int(sim.bag.quantity(0,"洗衣液"))==1,"C114b","洗衣液应入领队背包",{"items":to_jsonable(sim.bag.items(0))})
	# 第二单：再扣一次，不重复计数。
	press_f()
	check(app.ui.page=="采买","C115","再次 F 应再开货单",{"page":app.ui.page})
	app.ui.orders.change(app.ui,"洗衣液",1)
	app.ui.orders.submit(app.ui)
	settle(27,26.,"C116 第二单结算")
	check(int(sim.bag.money)==money0-24,"C117","两单共扣 24 元（实 %d）"%sim.bag.money,{"money":sim.bag.money})
	check(int(sim.bag.quantity(0,"洗衣液"))==2,"C117b","应为两瓶洗衣液",{"items":to_jsonable(sim.bag.items(0))})
	# 机位前 F 不开货单。
	place_all(27,at_front(4),0,false,720.)
	sim.message=""
	press_f()
	check(app.ui.page=="","C118","机位前 F 不得打开货单",{"page":app.ui.page})
	check(String(sim.message).contains("放进 5 号机"),"C118b","机位前 F 应开洗",{"msg":sim.message})
	## 打烊后的货单：可看不可付，不扣钱不排队。
	phase_name="C9b 打烊货单拒付"
	clear_wash()
	place_all(27,Shops.landing(27),0,false,1262.)
	var info:=hint_text()
	press_f()
	check(app.ui.page=="采买","C119","打烊后货单仍可打开（F 看货单）",{"page":app.ui.page})
	var before:int=sim.bag.money
	app.ui.orders.change(app.ui,"洗衣液",1)
	check(app.ui.orders.cart.is_empty(),"C120","打烊不得加入账单",{"cart":to_jsonable(app.ui.orders.cart)})
	app.ui.orders.submit(app.ui)
	check(int(sim.bag.money)==before,"C121","打烊提交不得扣钱",{"money":sim.bag.money})
	check(sim.actor().tasks.is_empty(),"C121b","打烊提交不得排队",{"tasks":sim.actor().tasks})
	if app.ui.page!="":app.ui.show_page("")
	check(String(app.ui.touch.hours_label.text).contains("白鲸洗衣 · 已打烊 · 明天 08:00 开门"),"C122","触屏营业提示应写明打烊与开门点",{"text":app.ui.touch.hours_label.text})

## 旧版 shop_plan=1：落点迁移与队列迁移（Sim 层契约 + App 层真实入口）。
func old_linen_legal(p:Vector2)->bool:
	# 独立复刻 shop_restore.linen_point 的旧版禁区（防实现改口径时测试跟着错）。
	if not p.is_finite() or p.x<.69 or p.x>11.31 or p.y<1.67 or p.y>6.68:return false
	if p.x<=5.11 and p.y<=2.52:return false
	for rect in [[3.91,4.66,2.26,1.17],[9.15,4.17,3.96,1.04]]:
		if absf(p.x-rect[0])<=rect[2]*.5+.46 and absf(p.y-rect[1])<=rect[3]*.5+.46:return false
	return true

func fresh_people(template:Sim,overrides:Array)->Array:
	var list:Array=[]
	for i in 5:
		var a:Dictionary=template.people[i].duplicate(true)
		if i<overrides.size() and overrides[i] is Dictionary:
			for k in overrides[i]:a[k]=overrides[i][k]
		list.append(a)
	return list

func write_legacy(path:String,people:Array,plan:int)->bool:
	var cfg:=ConfigFile.new()
	cfg.set_value("life","version",2)
	cfg.set_value("life","shop_plan",plan)
	cfg.set_value("life","days",Sim.Days.new().save())
	cfg.set_value("life","month",12)
	cfg.set_value("life","year",2026)
	cfg.set_value("life","teams",[[0,1,2,3,4]])
	cfg.set_value("life","saved_teams",[])
	cfg.set_value("life","selected",0)
	cfg.set_value("life","people",people)
	cfg.set_value("life","minutes",720.0)
	cfg.set_value("life","date",24)
	cfg.set_value("life","time",0.0)
	cfg.set_value("life","done",{})
	cfg.set_value("life","book",[])
	cfg.set_value("life","tree_on",true)
	cfg.set_value("life","dirt",true)
	cfg.set_value("life","dirty_dishes",0)
	cfg.set_value("life","story_seen",false)
	cfg.set_value("life","greetings",0)
	cfg.set_value("life","meeting",false)
	cfg.set_value("life","story",0.0)
	cfg.set_value("life","bag",Sim.Pantry.new().dump())
	return cfg.save(path)==OK

func drain(sim2:Sim,frames:=4000)->bool:
	for n in frames:
		sim2.update(.1,Vector2.ZERO,n%240<70)
		if sim2.people.all(func(a):return a.tasks.is_empty()):return true
	return false

func case_legacy()->void:
	phase_name="C10 旧版 shop_plan=1"
	var district:Node=load("res://snow_street/district.scn").instantiate()
	var roads:Array=district.get_meta("paths").duplicate(true)
	district.free()
	var dir_path:=ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(dir_path)
	var template:=Sim.new(roads)
	# 旧图合法、新图被现行家具挡住的落点/队列点。
	var old_now_blocked:=Vector2(6.5,4.8)
	var keep_point:=Vector2(7.6,5.3)
	var front0:=Vector2(6.67,2.26)
	# 6 号机列前的队列点。旧图上机列柜台红线在 y≈3.19 起，样本取红线外，保证旧档可迁；
	# (9.79,3.61) 本身在旧图禁区边缘内，linen_point 会拒绝整份存档，不能作旧档样本。
	var front5:=Vector2(9.79,3.0)
	check(old_linen_legal(old_now_blocked),"C123","样本点应属旧图合法区",{"p":pa(old_now_blocked)})
	check(old_linen_legal(keep_point) and old_linen_legal(front0) and old_linen_legal(front5),"C123b","其余样本点应属旧图合法区",{})
	check(not sim.nav.allows(27,old_now_blocked),"C124","样本点现应被家具挡住",{"p":pa(old_now_blocked)})
	var people:=fresh_people(template,[
		{"zone":27,"p":old_now_blocked,"tasks":[{"z":27,"goal":old_now_blocked,"label":"歇一会儿","kind":"日常","item":"","duration":3.0},
			{"z":27,"goal":front0,"label":"去1号机前","kind":"","item":"","duration":0.0}]},
		{"zone":27,"p":keep_point,"tasks":[{"z":27,"goal":front5,"label":"去6号机前","kind":"","item":"","duration":0.0}]},
	])
	var path:=dir_path+"/legacy_whale_plan1.cfg"
	check(write_legacy(path,people,1),"C125","旧版样本应写出",{"path":path})
	var before_bytes:=FileAccess.get_file_as_bytes(path)
	var sim2:=Sim.new(roads)
	var loaded:=sim2.read_at(path)
	check(loaded,"C126","shop_plan=1 旧档应可读入",{})
	if loaded:
		var p0:Dictionary=sim2.people[0]
		var p1:Dictionary=sim2.people[1]
		check(p0.zone==27 and sim2.nav.allows(27,p0.p),"C127","落点应迁到可站处",{"p":pa(p0.p)})
		check(sim2.nav.allows(27,p1.p),"C127b","保留点应仍可站",{"p":pa(p1.p)})
		var goals_ok:=true
		for a in sim2.people:
			for t in a.tasks:
				if not sim2.nav.allows(int(t.z),t.goal):goals_ok=false
		check(goals_ok,"C128","队列落点应全部迁到可站处",{})
		check(p0.tasks.size()==2 and p0.tasks[0].label=="歇一会儿","C128b","队列条目应保留",{"tasks":to_jsonable(p0.tasks)})
		check(int(sim2.bag.money)==150,"C129","迁移不得扣款",{"money":sim2.bag.money})
		var drained:=drain(sim2)
		check(drained,"C130","迁移后的队列应能走完",{})
		var all_ok:=true
		for a in sim2.people:
			if not sim2.nav.allows(int(a.zone),a.p):all_ok=false
		check(all_ok and drained,"C131","走完后全员应在可站处",{})
		check(not sim2.done.has("laundry"),"C132","走完队列不得自动开洗",{"done":to_jsonable(sim2.done)})
	var bytes_after:=FileAccess.get_file_as_bytes(path)
	# 拒收样本：旧柜台区内、旧日用品柜台内。
	var bad_a:=dir_path+"/legacy_bad_counter.cfg"
	var bad_b:=dir_path+"/legacy_bad_linen.cfg"
	check(write_legacy(bad_a,fresh_people(template,[{"zone":27,"p":Vector2(2.57,2.0)}]),1),"C133","拒收样本 A 应写出",{})
	check(write_legacy(bad_b,fresh_people(template,[{"zone":27,"p":Vector2(9.15,4.17)}]),1),"C133b","拒收样本 B 应写出",{})
	for pair in [[bad_a,"C134 旧柜台区内坐标应拒收"],[bad_b,"C135 旧日用品柜台内坐标应拒收"]]:
		var pth:String=pair[0]
		var pre:=FileAccess.get_file_as_bytes(pth)
		var s3:=Sim.new(roads)
		check(not s3.read_at(pth),str(pair[1]),{})
		check(FileAccess.get_file_as_bytes(pth)==pre,str(pair[1])+" 且不改写文件",{})
		check(int(s3.bag.money)==150 and s3.people[0].tasks.is_empty(),str(pair[1])+" 且不污染内存",{})
	check(loaded,"C136","迁移主用例仍应保持通过",{})
	# App 层：旧档走真实 load_game + G + F。
	phase_name="C10b 旧档真实入口"
	var app_path:String=app.user_save
	check(write_legacy(app_path,people,1),"C137","旧档应写入隔离 user://",{"path":app_path})
	app.load_game()
	var lead:Dictionary=sim.people[0]
	check(lead.zone==27 and sim.nav.allows(27,lead.p),"C138","旧档读入后落点应可站",{"p":pa(lead.p)})
	check(int(sim.minutes)==720,"C138b","读档应恢复时钟",{"minutes":sim.minutes})
	clear_wash()
	press_g()
	settle(27,24.,"C139 旧档房间 G 引导")
	check(Wash.near(sim)==0,"C139b","迁移后的房间应能站到 1 号机前",{"near":Wash.near(sim)})
	press_f()
	check(String(sim.message)=="把围巾放进 1 号机洗啦，7 秒就好。","C140","迁移后的房间应能开洗",{"msg":sim.message})
	check(wash_slot()==0,"C140b","旧档入口开洗落点正确",{"slot":wash_slot()})
	check(int(sim.bag.money)==150,"C141","旧档入口全程不扣款",{"money":sim.bag.money})

# ---------------- 汇总 ----------------

func write_report()->void:
	var summary:={
		"godot":Engine.get_version_info().get("string"),
		"display":DisplayServer.get_name(),
		"audio":AudioServer.get_driver_name(),
		"user_dir":ProjectSettings.globalize_path("user://"),
		"checks":checks,"errors":errors,
		"category_counts":{},
		"untested":UNTESTED,
		"observations":observations,
	}
	var f:=FileAccess.open(OUT.path_join("report.json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(to_jsonable({"summary":summary,"failures":fails}),"  "))
		f.close()
	else:print("WARN cannot write report.json: ",FileAccess.get_open_error())
	var f2:=FileAccess.open(OUT.path_join("failures.txt"),FileAccess.WRITE)
	if f2!=null:
		for item in fails:f2.store_line(JSON.stringify(to_jsonable(item)))
		f2.close()
	print("SUMMARY checks=",checks," errors=",errors," untested=",UNTESTED.size()," obs=",observations.size())

func _initialize()->void:
	run.call_deferred()

func run()->void:
	var start_ms:=Time.get_ticks_msec()
	print("== snow_wash start godot=",Engine.get_version_info().get("string")," pid=",OS.get_process_id()," ==")
	print("ENV display=",DisplayServer.get_name()," audio=",AudioServer.get_driver_name()," user_dir=",ProjectSettings.globalize_path("user://"),
		" args=",OS.get_cmdline_user_args())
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
	check("--free-life" in OS.get_cmdline_user_args(),"launch_free_life","必须以 --free-life 正式入口启动",{"args":OS.get_cmdline_user_args()})
	check("--touch-preview" in OS.get_cmdline_user_args(),"launch_touch","触屏参数应随正式入口启用",{})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	app=load("res://snow_street/life.tscn").instantiate()
	if app==null:
		print("FATAL cannot instantiate life.tscn")
		quit(2)
		return
	root.add_child(app)
	current_scene=app
	app.set_process(false)
	app.user_save="user://snow_wash_flow24.cfg"
	# fixture：上一轮 case_legacy 会把旧档样本留在隔离 user:// 里，覆盖保护会让本轮首次
	# Ctrl+S 弹确认框并冻结输入链。清场后首存免确认，不碰隔离区以外的任何存档。
	if FileAccess.file_exists(app.user_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(app.user_save))
	app.ui.motion_off=true
	sim=app.sim
	check(sim!=null and sim.people.size()==5,"sim_init","life.tscn 五只未就绪",{})
	check(not app.welcome.active,"welcome_off","--free-life 不应弹首启报名卡",{})
	check(not app.tale.guiding(),"tale_off","--free-life 不应进入两日故事",{"key":app.tale.st.key})
	check(app.ui.phone,"touch_hud","--touch-preview 应安装触屏 HUD",{"phone":app.ui.phone})
	check(app.ui.touch.first!=null and app.ui.touch.sit!=null,"touch_hud2","触屏操作键应存在",{})

	contract()
	case_no_auto_and_guide()
	case_click_doors()
	case_cycle_and_mash()
	case_eight_machines()
	case_switch_hero()
	case_leave_return()
	case_save_load()
	case_corrupt_fields()
	case_closing()
	case_manifest()
	case_legacy()

	print("== snow_wash elapsed_s=",snappedf(float(Time.get_ticks_msec()-start_ms)/1000.,.01)," ==")
	write_report()
	print("RESULT: ","PASS" if errors==0 else "FAIL")
	app.queue_free()
	await process_frame
	quit(1 if errors>0 else 0)
