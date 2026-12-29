extends SceneTree
## 独立复核新作坊交易与交互（复核人 GLM-5.3 Flash；实现由主会话负责，本文件只新增测试，不改功能与判据）。
##
## 覆盖对象：game/snow_street/{life.gd, life_menu.gd, order_sheet.gd, workshop.gd, craft_round.gd}。
## 从 life.tscn 实例化走真实 _ready，全部在隔离后台运行。
##
## 运行（仓库根目录 PowerShell；APPDATA 指向仓库内 game/builds/verify/ 下任一自用隔离目录，绝不触碰玩家存档）：
##   New-Item -ItemType Directory -Force game/builds/verify/<自用目录>/appdata | Out-Null
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/<自用目录>/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_workshop.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/<自用目录>').Path 'run.log')
##
## 隔离口径：user:// 必须落在工程 game/builds/verify/ 之下（globalize_path 完整根＋路径分隔符判断），
## 脚本自身只写 user:// 目录。测试存档档名每轮唯一（main/p15_night/p15_day 后缀进程号与时间戳），
## 同一隔离 APPDATA 第二轮不命中上一轮遗留档，不触发存档覆盖确认框。报告固定写 user://snow_workshop_report.json，
## 即 $env:APPDATA\Godot\app_userdata\五小只的训练场\snow_workshop_report.json，各隔离 APPDATA 各自一份互不覆写。
## 例：game/builds/verify/counter-test23/appdata（旧目录，命令保持可跑）与
##     game/builds/verify/evening23/read/appdata（本单当前目录）均可直接运行。
##
## 判据口径（与实现注释契约一致）：
## - 试做台是「点单页上方的临时试做台」，原页与未结算订单保持原位；试做全程不扣款、不改库存、不排队。
## - 「加入点单」并入原点单笺（按数量合并）；「确认下单」走原结算规则
##   （order_sheet.submit → life_menu.purchase → 购物任务完成时 pantry.buy 扣款一次；打烊/缺钱拒收）。
## - 仅五家（田野集/红果篮=称重，麦穗巷=蛋糕，松风茶屋/青岚茶行=沏茶）在店内且营业时可用；
##   街面、别店、非营业一律拒开；打烊关台提示「试做没有扣款」。
## - 点单笺只持有未结算选择：换店、换人、离开页面、读档即清空；并入受 24 份、余额、待办限额约束。
##
## 输入通道全部走真实事件（root.push_input）：键盘（数字/空格/回车/方向/Z/Esc）、
## 鼠标按下-释放-右键-拖离、InputEventScreenTouch/ScreenDrag 单指与多指、
## 失焦（NOTIFICATION_APPLICATION_FOCUS_OUT）、触摸后的模拟鼠标吞没（companion_touch.simulated）。
## GUI 控件（亲手试试签、商品＋、确认下单）在控件全局坐标真实点击。
##
## 已知未测（详见结尾报告与 report.json）：真机触屏硬件与多指手势细节、渲染插画与外观（headless 无画面）、
## 手机布局（phone 分支）、窗口缩放 fit、arcade 打开时的互斥、街面摊车与贩卖机组合页、存档跨版本迁移、
## P15 昼夜读档的实际画面观感（headless 只能断言 dusk 数值、镜头参数与店员节点可见性）。

const Sim=preload("res://snow_street/life_state.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Round=preload("res://snow_street/craft_round.gd")

const DT:=0.05
const BASE_MINUTES:=660.0
## 测试档名每轮唯一（进程号与时间戳）：同一隔离 APPDATA 第二轮不会命中上一轮遗留存档，
## 不触发 life.gd 的存档覆盖确认框（save_guard 拦「已存在且非本会话写入」的档）；历史文件保留不删。
## P15 系列的夜/昼档与 P15c 的 keeper 对照（p15c_profile_alive）引用同一 p15_night_save，保持本轮一致。
var save_tag:="%d_%d"%[OS.get_process_id(),int(Time.get_unix_time_from_system()*1000000.)]
var main_save:="user://snow_workshop_test_save_%s.cfg"%save_tag
var p15_night_save:="user://snow_workshop_p15_night_%s.cfg"%save_tag
var p15_day_save:="user://snow_workshop_p15_day_%s.cfg"%save_tag
const Z_GREEN:=7    # 青岚茶行 tea
const Z_WAGASHI:=8  # 月兔堂（无试做台对照）
const Z_BAKERY:=10  # 麦穗巷 cake
const Z_FIELD:=16   # 田野集 scale
const Z_FRUIT:=17   # 红果篮 scale
const Z_PINE:=21    # 松风茶屋 tea
const Z_BOBA:=28    # 鹿角奶茶（非试做台；P15 昼夜读档场景用，营业 9–22 点）
const STATION_ZONES:={"田野集":Z_FIELD,"红果篮":Z_FRUIT,"麦穗巷":Z_BAKERY,"松风茶屋":Z_PINE,"青岚茶行":Z_GREEN}
const STATION_KINDS:={"田野集":"scale","红果篮":"scale","麦穗巷":"cake","松风茶屋":"tea","青岚茶行":"tea"}
const VERIFY_ROOT:="res://builds/verify"

var app
var sim:Sim
var ui
var sheet
var ws
var checks:=0
var errors:=0
var failures:=[]
var untested:=[]
var phase:="init"

func _initialize()->void:
	run.call_deferred()

func ok(cond:bool,cat:String,label:String,data:Variant=null)->bool:
	checks+=1
	if cond:return true
	errors+=1
	var entry:={"cat":cat,"phase":phase,"label":label}
	if data!=null:entry["data"]=str(data)
	if failures.size()<2000:failures.append(entry)
	if failures.size()<=12:print("FAIL [",cat,"] ",phase," | ",label," | ",str(data))
	return false

func skip_untested(item:String,reason:String)->void:
	untested.append({"item":item,"reason":reason,"phase":phase})
	print("UNTESTED ",phase," | ",item," | ",reason)

# ---------------- 输入通道 ----------------

func send_key(k:int,down:bool,echo:=false)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	e.echo=echo
	root.push_input(e,true)

func tap_key(k:int)->void:
	send_key(k,true)
	step(1)
	send_key(k,false)
	step(1)

func mouse_motion(pos:Vector2,mask:=0)->void:
	var e:=InputEventMouseMotion.new()
	e.position=pos
	e.global_position=pos
	e.button_mask=mask
	e.relative=Vector2.ZERO
	root.push_input(e,true)

func mouse_button(pos:Vector2,down:bool,button:=MOUSE_BUTTON_LEFT,canceled:=false,emulated:=false)->void:
	var e:=InputEventMouseButton.new()
	e.position=pos
	e.global_position=pos
	e.button_index=button
	e.pressed=down
	e.canceled=canceled
	e.device=InputEvent.DEVICE_ID_EMULATION if emulated else 0
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down and button==MOUSE_BUTTON_LEFT else 0
	root.push_input(e,true)

func right_click(pos:Vector2)->void:
	mouse_motion(pos)
	mouse_button(pos,true,MOUSE_BUTTON_RIGHT)
	step(1)
	mouse_button(pos,false,MOUSE_BUTTON_RIGHT)
	step(1)

func touch_pos(pos:Vector2,index:int,down:bool)->void:
	var e:=InputEventScreenTouch.new()
	e.position=pos
	e.index=index
	e.pressed=down
	root.push_input(e,true)

func touch_at(key:String,index:int,down:bool)->bool:
	var pos:=ws_point(key)
	if pos==Vector2.INF:
		ok(false,"ws_hit",phase+" 试做台按键缺失 "+key,{})
		return false
	touch_pos(pos,index,down)
	return true

func touch_drag(index:int,pos:Vector2,rel:Vector2)->void:
	var e:=InputEventScreenDrag.new()
	e.position=pos
	e.index=index
	e.relative=rel
	root.push_input(e,true)

func frames(n:int)->void:
	for i in n:await process_frame

func step(n:int=1)->void:
	for i in n:app._process(DT)

# ---------------- GUI 控件真实点击 ----------------

## 真实点击 GUI 控件：先等一帧让容器排序与补间落位，再取最新控件引用。
## supply 为无参 Callable，返回当下应点击的控件（可为 null）。
func tap_node(supply:Callable,label:String)->bool:
	await frames(1)
	var node:Control=supply.call()
	if node==null or not is_instance_valid(node) or not node.is_visible_in_tree():
		ok(false,"gui_node",phase+" 控件不可点 "+label,{})
		return false
	var pos:Vector2=node.get_global_transform_with_canvas()*(node.size*0.5)
	ok(node.size.x>4.0 and node.size.y>4.0,"gui_layout",phase+" 控件布局尺寸异常 "+label,{"size":node.size})
	mouse_motion(pos)
	await frames(1)
	mouse_button(pos,true)
	await frames(1)
	mouse_button(pos,false)
	await frames(1)
	ok(not app.pointing,"gui_point_leak",phase+" 点击后地面指向未复位 "+label,{})
	return true

func find_chip()->Control:
	for c in sheet.filters.get_children():
		if c is Button and c.has_meta("workshop_entry"):return c
	return null

func _find_meta(node:Node,meta:String,value:String)->Control:
	if node is Button and node.has_meta(meta) and str(node.get_meta(meta))==value:return node
	for c in node.get_children():
		var r:=_find_meta(c,meta,value)
		if r!=null:return r
	return null

func find_add(item:String)->Control:
	return _find_meta(ui.content,"product",item)

# ---------------- 试做台画布按键 ----------------

func ws_point(key:String)->Vector2:
	if not ws.buttons.has(key):return Vector2.INF
	var t:Transform2D=ws.page.get_global_transform()
	return t*(ws.buttons[key] as Rect2).get_center()

func ws_click(key:String,hold_steps:int=0)->bool:
	var pos:=ws_point(key)
	if pos==Vector2.INF or ws.hit(pos)!=key:
		ok(false,"ws_hit",phase+" 试做台按键命中异常 "+key,{})
		return false
	mouse_motion(pos)
	step(1)
	mouse_button(pos,true)
	step(1)
	for i in hold_steps:app._process(DT)
	mouse_button(pos,false)
	step(1)
	return true

# ---------------- 夹具与流程辅助 ----------------

func walkable_near(z:int,p:Vector2)->Vector2:
	if sim.nav.allows(z,p):return p
	for rr:float in [0.5,1.0,1.5,2.0,2.6,3.2,4.0]:
		for k in 24:
			var q:Vector2=p+Vector2.RIGHT.rotated(TAU*float(k)/24.0)*rr
			if sim.nav.allows(z,q) and sim.nav.clear(z,p,q):return q
	return p

func reset_stage(z:int,center:Vector2,leader:int,money:int,minutes:float)->void:
	app.held.clear()
	if ws.active:ws.close()
	if ui.page!="":ui.show_page("")
	ui.page=""
	ui.panel.hide()
	sim.pace=1.0
	sim.story=0.0
	sim.meeting=false
	sim.minutes=minutes
	sim.date=24
	sim.selected=leader
	sim.history.clear()
	sim.manual=false
	sim.flash_until=0.0
	sim.bag.money=money
	var base:=walkable_near(z,center)
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=z
		a.p=base if i==leader else walkable_near(z,sim.position_for(z,base,i))
		a.moving=false
		a.waiting=false
		a.stair=-1.0
	app._update_view(0.0)
	ui.render()

func open_page(label:String,shop:String)->bool:
	tap_key(KEY_F)
	await frames(2)
	if not ok(ui.page=="采买" and ui.shop==shop,"page_open",label+" F 应打开本店采买页",{"page":ui.page,"shop":ui.shop,"want":shop}):
		return false
	ok(sheet.current(ui),"sheet_current",label+" 点单笺应认当前柜台",{})
	return true

func open_ws(label:String,shop:String)->bool:
	var chip:=find_chip()
	if chip==null:
		ok(false,"ws_chip",label+" 应出现「亲手试试」入口",{"shop":shop,"page":ui.page})
		return false
	var tasks_before:int=sim.actor().tasks.size()
	var money_before:int=sim.bag.money
	if not await tap_node(find_chip,label+" 亲手试试签"):
		return false
	var opened:bool=ws.active and ws.round_data.shop==shop
	if not ok(opened,"ws_open",label+" 点击入口应打开试做台",{"active":ws.active,"round_shop":ws.round_data.shop,"want":shop,"diag":ws_diag(shop)}):
		return false
	ok(ws.valid(),"ws_valid",label+" 打开后应处于有效态",{})
	ok(sim.actor().tasks.size()==tasks_before,"ws_no_task",label+" 开台不排队",{"tasks":sim.actor().tasks.size(),"before":tasks_before})
	ok(sim.bag.money==money_before,"ws_no_deduct",label+" 开台不扣款",{"money":sim.bag.money})
	return true

## 开台失败时的拒开原因诊断（只读，用于报告定位）。
func ws_diag(shop:String)->Dictionary:
	var chip:=find_chip()
	return {
		"chip_valid":chip!=null and is_instance_valid(chip),
		"chip_rect":(chip.get_global_rect() if chip!=null and is_instance_valid(chip) else Rect2()),
		"ui_shop":ui.shop,
		"counter":ui.local_counter(),
		"current":sheet.current(ui),
		"key_eq_owner":sheet.key(ui)==sheet.owner,
		"owner":sheet.owner,
		"key":sheet.key(ui),
		"zone":sim.actor().zone,
		"shop_open":sim.open(ui.shop),
		"minutes":sim.minutes,
		"arcade":bool(app.arcade.active),
		"ws_active":ws.active,
	}

func same_cart(a:Dictionary,b:Dictionary)->bool:
	if a.size()!=b.size():return false
	for k in a:
		if not b.has(k) or int(a[k])!=int(b[k]):return false
	return true

func assert_cart(expect:Dictionary,label:String,cat:="cart")->void:
	ok(same_cart(sheet.cart,expect),cat,label,{"cart":sheet.cart,"want":expect})

func sheet_count(bundle:Dictionary)->int:
	var n:=0
	for item in bundle:n+=int(bundle[item])
	return n

func total_count(counts:Array)->int:
	var n:=0
	for c in counts:n+=int(c)
	return n

func scale_solution()->Array:
	var target:int=int(ws.round_data.s.target)
	var w:Array=ws.round_data.weights
	var best:={}
	best[0]={"n":0,"c":[0,0,0]}
	for sum in range(1,target+1):
		for i in 3:
			var rest:int=sum-int(w[i])
			if rest<0 or not best.has(rest):continue
			var prev:Dictionary=best[rest]
			if int(prev.n)+1>6:continue
			if not best.has(sum) or int(best[sum].n)>int(prev.n)+1:
				var c:Array=(prev.c as Array).duplicate()
				c[i]=int(c[i])+1
				best[sum]={"n":int(prev.n)+1,"c":c}
	if not best.has(target):return []
	return best[target].c

## 称重：按最少份数精确配平（目标由实现按种子构造，必可解；解出后逐个真实按键上秤）。
func solve_scale()->bool:
	var target:int=int(ws.round_data.s.target)
	var sol:Array=scale_solution()
	if not ok(not sol.is_empty(),"scale_solvable",phase+" 目标应可精确配平（≤6 份）",{"target":target,"weights":ws.round_data.weights}):
		return false
	ok(total_count(sol)<=6,"scale_within_limit",phase+" 配平份数应≤6",{"sol":sol})
	for i in 3:
		for k in int(sol[i]):tap_key(KEY_1+i)
	return true

## 称重（鼠标版）：点商品按钮上秤。
func solve_scale_by_clicks()->bool:
	if not ok(not scale_solution().is_empty(),"mouse_solvable",phase+" 目标可精确配平",{"target":ws.round_data.s.target}):
		return false
	var sol:Array=scale_solution()
	for i in 3:
		for k in int(sol[i]):
			if not ws_click("item%d"%i):return false
	return true

## 蛋糕：在当前光标角落点（先选对配料再空格装饰）。
func cake_place_current()->void:
	var c:int=int(ws.round_data.s.cursor)
	var want:int=int(ws.round_data.wants[c])
	if want>=0 and int(ws.round_data.pick)!=want:
		tap_key(KEY_1+want)
	send_key(KEY_SPACE,true)
	step(1)
	send_key(KEY_SPACE,false)
	step(1)

## 沏茶：按住注水到目标窗口附近再松手（至少按住 3 帧，避免触发「点击加一小勺」）。
func hold_pour(mode:String)->bool:
	var target:float=float(ws.round_data.s.target)
	if mode=="key":send_key(KEY_SPACE,true)
	else:touch_at("pour",0,true)
	var steps:=0
	while steps<800 and (float(ws.round_data.s.amount)<target-0.02 or steps<3):
		app._process(DT)
		steps+=1
	if mode=="key":send_key(KEY_SPACE,false)
	else:touch_at("pour",0,false)
	app._process(DT)
	# 松手补勺可能越过目标：超窗时用真实「舀出一勺」回调一格。
	if not ws.round_data.ready() and float(ws.round_data.s.amount)>target:
		ws_click("less")
	ok(steps<800,"pour_progress",phase+" 注水应在限时内逼近目标",{"steps":steps,"amount":ws.round_data.s.amount,"target":target})
	return ws.round_data.ready()

func user_dir_is_isolated()->bool:
	var ud:String=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var root:String=ProjectSettings.globalize_path(VERIFY_ROOT).replace("\\","/").to_lower()
	return ud.begins_with(root+"/")

## 当前店内店员节点（P15 昼夜读档断言用；房间未显示时返回 null）。
func shop_clerk()->Node3D:
	var room:Node3D=app.art.current_room
	if room==null or not is_instance_valid(room):return null
	return room.get_node_or_null("Clerk") as Node3D

func run()->void:
	print("== snow_workshop start godot=",Engine.get_version_info().get("string")," pid=",OS.get_process_id()," ==")
	print("ENV display=",DisplayServer.get_name()," audio=",AudioServer.get_driver_name()," user_dir=",ProjectSettings.globalize_path("user://"))
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		print("FATAL require headless + Dummy audio")
		quit(2)
		return
	if not user_dir_is_isolated():
		print("FATAL user:// 不在工程 game/builds/verify/ 隔离根之下；中止以保护玩家存档")
		quit(2)
		return
	app=load("res://snow_street/life.tscn").instantiate()
	if app==null:
		print("FATAL cannot instantiate life.tscn")
		quit(2)
		return
	root.add_child(app)
	current_scene=app
	app.set_process(false)
	app.user_save=main_save
	app.ui.motion_off=true
	# 看门狗：脚本运行时错误中止 run() 时强制退出，避免进程挂起。
	var watchdog:=create_timer(420.0)
	watchdog.timeout.connect(func():
		print("FATAL watchdog timeout（run 中止或循环异常），强制退出以保护后台")
		quit(3))
	sim=app.sim
	ui=app.ui
	sheet=ui.orders
	ws=app.workshop

	# P0 环境与结构
	phase="P0 环境"
	ok(sim!=null and sim.people.size()==5,"sim_init","五只就位",{})
	ok(ws!=null and is_instance_valid(ws) and ws.has_method("open"),"ws_node","workshop 节点接入 life",{})
	ok(sheet!=null and sheet.has_method("add_bundle") and sheet.has_method("payment_issue"),"sheet_node","点单笺接入",{})
	ok(app.arcade!=null and not bool(app.arcade.active),"arcade_off","电玩未激活",{})
	ok(int(sim.bag.money)==150,"money_init","初始钱包 150",{"money":sim.bag.money})

	# P1 可用性审计：五家可用，其余一律不可用
	phase="P1 可用性"
	for shop in STATION_KINDS:
		ok(ws.available(shop),"available_yes",shop+" 应可用",{})
		ok(String(Round.STATIONS[shop][0])==String(STATION_KINDS[shop]),"station_kind",shop+" 玩法类型",{"kind":Round.STATIONS[shop][0]})
	var others:=[] as Array
	for shop in Catalog.SHOPS.keys():
		if not STATION_KINDS.has(shop):others.append(shop)
	others+=Catalog.CART_NAMES
	others.append(Catalog.VENDING_NAME)
	for shop in Catalog.LEGACY_HOURS.keys():
		if not STATION_KINDS.has(shop):others.append(shop)
	others.append("")
	others.append("不存在小店")
	var wrong_avail:=[]
	for shop in others:
		if ws.available(shop):wrong_avail.append(shop)
	ok(wrong_avail.is_empty(),"available_no","非试做台店一律不可用",{"wrong":wrong_avail,"checked":others.size()})
	ok(Round.STATIONS.size()==5,"station_count","试做台恰为五家",{"count":Round.STATIONS.size()})

	# P2 街面拒开（田野集门口）
	phase="P2 街面拒开"
	reset_stage(0,Shops.street(Z_FIELD),0,150,BASE_MINUTES)
	if ok(Shops.nearby(sim.actor().p)==Z_FIELD,"street_prompt","门口应在本店触发盒内",{"nearby":Shops.nearby(sim.actor().p)}):
		if await open_page("街面","田野集"):
			ok(find_chip()==null,"street_chip","街面不得出现亲手试试入口",{})
			sheet.open_workshop(ui)
			step(1)
			ok(not ws.active,"street_open_refused","街面经入口拒开",{})
			ws.open(app,"田野集")
			ok(not ws.active,"street_open_direct","街面直接拒开",{})
			ws.open(app,"红果篮")
			ok(not ws.active,"wrong_shop_refused","店名不符拒开",{})
			tap_key(KEY_ESCAPE)
			step(1)
			ok(ui.page=="","page_closed","Esc 收页",{"page":ui.page})

	# P3 月兔堂无试做台（非五家店内对照）
	phase="P3 对照店"
	reset_stage(Z_WAGASHI,Shops.checkout(Z_WAGASHI),0,150,BASE_MINUTES)
	if await open_page("月兔堂","月兔堂"):
		ok(find_chip()==null,"no_chip_other","非试做台店无入口",{})

	# P4 五店入口审计：店内营业时入口出现并可开台，Esc 关台回原页
	phase="P4 五店入口"
	for shop in STATION_KINDS:
		var z:int=int(STATION_ZONES[shop])
		reset_stage(z,Shops.checkout(z),0,150,BASE_MINUTES)
		if not await open_page(shop,shop):continue
		var chip:=find_chip()
		if not ok(chip!=null,"station_chip",shop+" 店内应有亲手试试入口",{}):continue
		if not await tap_node(find_chip,shop+" 入口"):continue
		if not ok(ws.active and ws.round_data.shop==shop,"station_open",shop+" 开台",{"kind":ws.round_data.kind}):continue
		ok(ws.round_data.kind==String(STATION_KINDS[shop]),"station_round_kind",shop+" 轮次类型",{"kind":ws.round_data.kind})
		var m4:int=sim.bag.money
		tap_key(KEY_ESCAPE)
		step(1)
		ok(not ws.active,"esc_close",shop+" Esc 关台",{})
		ok(ui.page=="采买" and ui.shop==shop,"esc_keep_page",shop+" 关台后回点单页",{"page":ui.page,"shop":ui.shop})
		ok(sim.bag.money==m4,"esc_no_deduct",shop+" 关台不动钱",{"money":sim.bag.money})
		ok(sheet.cart.is_empty(),"esc_clean",shop+" 页面重开点单笺为空",{"cart":sheet.cart})

	# P5 田野集：键盘称重 + 原单保留 + 试做不扣款 + 加入原点单 + 撤回
	phase="P5 田野集键盘称重"
	reset_stage(Z_FIELD,Shops.checkout(Z_FIELD),0,150,BASE_MINUTES)
	if await open_page("田野集","田野集"):
		var gui_ok:=await tap_node(func():return find_add("胡萝卜"),"＋胡萝卜")
		if gui_ok:gui_ok=await tap_node(func():return find_add("白菜"),"＋白菜")
		if gui_ok:
			assert_cart({"胡萝卜":1,"白菜":1},"已有订单就位")
			var m5:int=sim.bag.money
			var t5:int=sim.actor().tasks.size()
			if await open_ws("田野集","田野集"):
				ok(same_cart(sheet.cart,{"胡萝卜":1,"白菜":1}),"order_kept","开台后原单原位",{"cart":sheet.cart})
				ok(sim.bag.money==m5,"trial_free_open","开台不扣款",{"money":sim.bag.money})
				if solve_scale():
					ok(ws.round_data.ready(),"scale_ready","键盘称重达标",{"total":ws.round_data.s.total,"target":ws.round_data.s.target})
					tap_key(KEY_1)
					step(1)
					ok(not ws.round_data.ready() and str(ws.round_data.tip()).contains("重了"),"over_hint","超重提示",{"tip":ws.round_data.tip()})
					tap_key(KEY_Z)
					step(1)
					ok(ws.round_data.ready(),"undo_ready","Z 撤回后恢复达标",{"counts":ws.round_data.s.counts})
					var bundle:Dictionary=ws.round_data.bundle()
					ok(same_cart(sheet.cart,{"胡萝卜":1,"白菜":1}),"sheet_before_add","加入前原单不变",{"cart":sheet.cart})
					tap_key(KEY_ENTER)
					step(1)
					ok(not ws.active,"add_closes","加入点单后回原页",{"active":ws.active})
					ok(sim.bag.money==m5,"add_no_deduct","加入点单不扣款",{"money":sim.bag.money})
					ok(sim.actor().tasks.size()==t5,"add_no_task","加入点单不排队",{"tasks":sim.actor().tasks.size()})
					ok(str(sim.message).contains("点单笺"),"add_message","提示并入点单笺",{"msg":sim.message})
					var expect5:Dictionary={"胡萝卜":1,"白菜":1}
					for item in bundle:expect5[item]=int(expect5.get(item,0))+int(bundle[item])
					assert_cart(expect5,"加入原点单（数量合并，按实际配平解）")
					var bundle_cost:int=0
					for item in bundle:bundle_cost+=Catalog.price("田野集",item)*int(bundle[item])
					ok(bundle_cost>0 and sheet.money()==7+bundle_cost,"add_total","合计按原价合并",{"money":sheet.money(),"bundle_cost":bundle_cost})
		else:
			skip_untested("P5 商品＋真实点击","未找到商品行按钮或点击失败")

	# P6 田野集：打烊关台不扣款，恢复营业入口回归
	phase="P6 打烊关台"
	if ui.page=="采买" and ui.shop=="田野集":
		var m6:int=sim.bag.money
		var cart6:Dictionary=sheet.cart.duplicate()
		if await open_ws("田野集","田野集"):
			tap_key(KEY_1)
			step(1)
			sim.minutes=1150.0
			ui.render()
			step(2)
			ok(not ws.active,"closing_close","打烊自动关台",{"active":ws.active})
			ok(str(sim.message).contains("打烊") and str(sim.message).contains("没有扣款"),"closing_message","打烊提示",{"msg":sim.message})
			ok(sim.bag.money==m6,"closing_no_deduct","打烊关台不扣款",{"money":sim.bag.money})
			assert_cart(cart6,"打烊关台保留原单")
			ui.render()
			await frames(2)
			ok(find_chip()==null,"closing_chip_gone","打烊后入口消失",{})
			sim.minutes=BASE_MINUTES
			ui.render()
			await frames(2)
			ok(find_chip()!=null,"reopened_chip","恢复营业后入口回归",{})
	else:
		skip_untested("P6 打烊关台","P5 未停在田野集点单页")

	# P7 田野集：24 份限额（超限拒入、削单后恰好并入）
	phase="P7 份数限额"
	ui.show_page("")
	await frames(1)
	ui.show_page("采买")
	await frames(2)
	if ok(ui.page=="采买" and ui.shop=="田野集" and sheet.cart.is_empty(),"p7_fresh","取得空白点单页",{"page":ui.page,"shop":ui.shop,"cart":sheet.cart}):
		var m7:int=sim.bag.money
		for i in 23:sheet.change(ui,"胡萝卜",1)
		ok(sheet.count()==23,"fill_23","垫到 23 份",{"count":sheet.count()})
		if await open_ws("田野集","田野集") and solve_scale():
			var n7:int=sheet_count(ws.round_data.bundle())
			ok(23+n7>24,"limit_case","应构造超限场景",{"n":23+n7})
			ok(str(ws.offer_error).contains("最多 24 份"),"limit_offer_error","达标后并单预检报超限",{"error":ws.offer_error})
			tap_key(KEY_ENTER)
			step(1)
			ok(ws.active,"limit_refuse_open","超限拒入不关台",{"active":ws.active})
			ok(str(ws.hint).contains("最多 24 份"),"limit_hint","拒入提示",{"hint":ws.hint})
			ok(sheet.count()==23,"limit_cart_keep","拒入不改原单",{"count":sheet.count()})
			ok(sim.bag.money==m7,"limit_no_deduct","拒入不扣款",{"money":sim.bag.money})
			tap_key(KEY_ESCAPE)
			step(1)
			ok(not ws.active,"limit_esc_close","Esc 收台",{})
		if await open_ws("田野集","田野集") and solve_scale():
			var n8:int=sheet_count(ws.round_data.bundle())
			var excess:int=sheet.count()+n8-24
			for i in maxi(excess,0):sheet.change(ui,"胡萝卜",-1)
			ok(sheet.count()+n8<=24,"within_case","构造恰好合规场景",{"count":sheet.count(),"n":n8})
			var before8:int=sheet.count()
			tap_key(KEY_ENTER)
			step(1)
			ok(not ws.active,"within_accept","合规并入并回页",{"active":ws.active})
			ok(sheet.count()==before8+n8,"within_count","合并后总份数",{"count":sheet.count()})
			ok(sheet.count()<=24,"within_cap","总份数不超 24",{"count":sheet.count()})
			ok(sim.bag.money==m7,"within_no_deduct","并入不扣款",{"money":sim.bag.money})
	else:
		skip_untested("P7 份数限额","未能在田野集取得空白点单页")

	# P7b 松风茶屋：待办限额（个人待办 24 项时拒入，清出余量后并入）
	phase="P7b 待办限额"
	reset_stage(Z_PINE,Shops.checkout(Z_PINE),0,150,BASE_MINUTES)
	if await open_page("松风茶屋","松风茶屋"):
		var a7b:Dictionary=sim.actor()
		for i in 24:
			a7b.tasks.append({"z":Z_PINE,"goal":Shops.checkout(Z_PINE),"label":"垫数 %d"%i,"kind":"","item":"","duration":9999.0})
		step(4)
		if ok(sim.actor().tasks.size()==24,"pad_tasks","垫满 24 项待办",{"tasks":sim.actor().tasks.size()}):
			if await open_ws("松风茶屋","松风茶屋"):
				if hold_pour("key"):
					ok(ws.round_data.ready(),"todo_ready","先做好试做",{})
					tap_key(KEY_ENTER)
					step(1)
					ok(ws.active,"todo_refuse_open","待办已满拒入不关台",{"active":ws.active})
					ok(str(ws.hint).contains("待办已满"),"todo_hint","拒入提示",{"hint":ws.hint})
					ok(sheet.cart.is_empty(),"todo_cart_keep","拒入不改点单笺",{"cart":sheet.cart})
					ok(sim.bag.money==150,"todo_no_deduct","拒入不扣款",{"money":sim.bag.money})
					# 清出 2 项余量（22+1=23≤24），方向键逐勺刷新并单预检后并入
					var tasks:Dictionary=sim.actor()
					tasks.tasks.remove_at(tasks.tasks.size()-1)
					tasks.tasks.remove_at(tasks.tasks.size()-1)
					ok(sim.actor().tasks.size()==22,"trim_tasks","削到 22 项",{"tasks":sim.actor().tasks.size()})
					tap_key(KEY_LEFT)
					tap_key(KEY_RIGHT)
					ok(not str(ws.offer_error).contains("待办已满"),"todo_cleared","有余量后放行",{"error":ws.offer_error})
					var steep7b:int=int(ws.round_data.steep)
					tap_key(KEY_ENTER)
					step(1)
					ok(not ws.active,"todo_accept","余量内并入",{"active":ws.active})
					assert_cart({String(ws.round_data.s.items[steep7b]):1},"待办限额解除后并入所选茶品","todo_accept_cart")
					ok(sim.bag.money==150,"todo_accept_no_deduct","并入不扣款",{"money":sim.bag.money})
				else:
					skip_untested("P7b 待办限额主体","注水未达标")
		else:
			skip_untested("P7b 待办限额","垫任务不稳定")
	else:
		skip_untested("P7b 待办限额","未能在松风茶屋开页")

	# P8 麦穗巷：蛋糕键盘（落点/点名/撤回/达标）
	phase="P8 麦穗巷蛋糕"
	reset_stage(Z_BAKERY,Shops.checkout(Z_BAKERY),0,150,BASE_MINUTES)
	if await open_page("麦穗巷","麦穗巷") and await open_ws("麦穗巷","麦穗巷"):
		ok(ws.round_data.kind=="cake","cake_kind","轮次为蛋糕",{})
		var wants:Array=ws.round_data.wants
		var wrong_spot:=-1
		for i in 5:
			if int(wants[i])>=0:
				wrong_spot=i
				break
		if wrong_spot>=0:
			var cur:int=int(ws.round_data.s.cursor)
			var rights:int=(wrong_spot-cur+5)%5
			for i in rights:tap_key(KEY_RIGHT)
			ok(int(ws.round_data.s.cursor)==wrong_spot,"cursor_move","方向键挪光标",{"cursor":ws.round_data.s.cursor,"want":wrong_spot})
			tap_key(KEY_1+(int(wants[wrong_spot])+1)%3)
			step(1)
			send_key(KEY_SPACE,true)
			step(1)
			send_key(KEY_SPACE,false)
			step(1)
			ok(int(ws.round_data.s.toppings[wrong_spot])!=int(wants[wrong_spot]),"wrong_place","点名角放错成立",{"toppings":ws.round_data.s.toppings})
			ok(not ws.round_data.ready(),"wrong_not_ready","放错不得达标",{})
			ok(str(ws.round_data.tip()).contains("要"),"want_tip","点名提示",{"tip":ws.round_data.tip()})
			tap_key(KEY_Z)
			step(1)
			ok(int(ws.round_data.s.toppings[wrong_spot])==-1 and int(ws.round_data.s.cursor)==wrong_spot,"undo_restore","撤回恢复空位与光标",{"toppings":ws.round_data.s.toppings,"cursor":ws.round_data.s.cursor})
		# 正常装饰：第一角落点后撤回核对，再补齐到达标
		var spot0:int=int(ws.round_data.s.cursor)
		cake_place_current()
		ok(int(ws.round_data.s.toppings[spot0])>=0,"first_place","第一角落点",{"spot":spot0,"toppings":ws.round_data.s.toppings})
		tap_key(KEY_Z)
		step(1)
		ok(int(ws.round_data.s.toppings[spot0])==-1 and int(ws.round_data.s.cursor)==spot0,"undo_first_spot","撤回第一步",{"toppings":ws.round_data.s.toppings,"cursor":ws.round_data.s.cursor})
		var guard8:=0
		while not ws.round_data.ready() and guard8<8:
			guard8+=1
			cake_place_current()
		ok(ws.round_data.ready(),"cake_ready","五角齐且点名满足",{"toppings":ws.round_data.s.toppings,"wants":ws.round_data.wants})
		ok(str(ws.round_data.progress_text()).contains("五角"),"cake_progress","进度文案",{"text":ws.round_data.progress_text()})
		var m8:int=sim.bag.money
		tap_key(KEY_ENTER)
		step(1)
		ok(not ws.active and same_cart(sheet.cart,{"草莓夹心蛋糕":1}),"cake_add","蛋糕并入点单",{"cart":sheet.cart,"active":ws.active})
		ok(sim.bag.money==m8,"cake_no_deduct","试做与并入不扣款",{"money":sim.bag.money})
	else:
		skip_untested("P8 蛋糕键盘","未能在麦穗巷开台")

	# P9 麦穗巷：余额不足（含原单合计）与恢复
	phase="P9 余额不足"
	if ui.page=="采买" and ui.shop=="麦穗巷" and same_cart(sheet.cart,{"草莓夹心蛋糕":1}):
		var m9:int=sim.bag.money
		sim.bag.money=31
		if await open_ws("麦穗巷","麦穗巷"):
			var guard9:=0
			while not ws.round_data.ready() and guard9<8:
				guard9+=1
				cake_place_current()
			ok(ws.round_data.ready(),"poor_ready","先做好试做",{})
			ok(str(ws.offer_error).contains("萝卜币不足"),"poor_offer_error","原单+试做超余额",{"error":ws.offer_error,"sheet_money":sheet.money()})
			tap_key(KEY_ENTER)
			step(1)
			ok(ws.active,"poor_refuse_open","余额不足拒入不关台",{"active":ws.active})
			ok(str(ws.hint).contains("萝卜币不足"),"poor_hint","拒入提示",{"hint":ws.hint})
			assert_cart({"草莓夹心蛋糕":1},"拒入不改原单","poor_cart_keep")
			ok(sim.bag.money==31,"poor_no_deduct","拒入不扣款",{"money":sim.bag.money})
			sim.bag.money=100
			ui.render()
			tap_key(KEY_1)
			step(1)
			ok(not str(ws.offer_error).contains("萝卜币不足"),"poor_cleared","补足余额后放行",{"error":ws.offer_error})
			tap_key(KEY_ENTER)
			step(1)
			ok(not ws.active and same_cart(sheet.cart,{"草莓夹心蛋糕":2}),"poor_recovered","恢复后并入",{"cart":sheet.cart})
			ok(sim.bag.money==100,"poor_still_free","并入仍不扣款",{"money":sim.bag.money})
		sim.bag.money=m9
	else:
		skip_untested("P9 余额不足","P8 结果不符")

	# P10 红果篮：鼠标称重 + 撤回按钮 + 加入按钮 + 换一道 + 右键关台
	phase="P10 红果篮鼠标"
	reset_stage(Z_FRUIT,Shops.checkout(Z_FRUIT),0,150,BASE_MINUTES)
	if await open_page("红果篮","红果篮") and await open_ws("红果篮","红果篮"):
		ok(ws.round_data.kind=="scale","fruit_kind","轮次为称重",{})
		if solve_scale_by_clicks():
			ok(ws.round_data.ready(),"mouse_ready","鼠标称重达标",{"total":ws.round_data.s.total,"target":ws.round_data.s.target})
			var counts_before:Array=(ws.round_data.s.counts as Array).duplicate()
			if ws_click("undo"):
				var counts_after:Array=(ws.round_data.s.counts as Array).duplicate()
				ok(total_count(counts_after)==total_count(counts_before)-1,"undo_button","撤回按钮减一份",{"before":counts_before,"after":counts_after})
				var undone:=-1
				for i in 3:
					if int(counts_before[i])-int(counts_after[i])==1:undone=i
				ok(undone>=0,"undo_last_item","撤回撤销最后一份",{"undone":undone})
				if ws_click("item%d"%undone):
					ok(ws.round_data.ready(),"redo_ready","补回后达标",{"counts":ws.round_data.s.counts})
			else:
				skip_untested("撤回按钮点击","命中失败")
			var m10:int=sim.bag.money
			if ws_click("order"):
				ok(not ws.active,"order_button_closes","加入按钮并入并回页",{"active":ws.active})
				ok(sim.bag.money==m10,"order_button_free","并入不扣款",{"money":sim.bag.money})
			else:
				skip_untested("加入点单按钮点击","命中失败")
		# 换一道 + 右键关台
		if await open_ws("红果篮","红果篮"):
			var seq_before:int=int(ws.sequence.get("红果篮",0))
			if ws_click("again"):
				ok(int(ws.sequence.get("红果篮",0))==seq_before+1,"again_sequence","换一道推进轮次",{"seq":ws.sequence.get("红果篮",0)})
				ok(total_count(ws.round_data.moves)==0 and not ws.round_data.ready(),"again_fresh","换一道重开一轮",{"moves":ws.round_data.moves})
			else:
				skip_untested("换一道按钮点击","命中失败")
			right_click(ws_point("order"))
			ok(not ws.active,"right_click_close","右键关台",{"active":ws.active})
	else:
		skip_untested("P10 鼠标称重","未能在红果篮开台")

	# P11 松风茶屋：键盘注水 + 边界钳制 + 失焦 + 回显/错配按键
	phase="P11 松风茶屋注水"
	reset_stage(Z_PINE,Shops.checkout(Z_PINE),0,150,BASE_MINUTES)
	if await open_page("松风茶屋","松风茶屋") and await open_ws("松风茶屋","松风茶屋"):
		ok(ws.round_data.kind=="tea","pine_kind","轮次为沏茶",{})
		var steep:int=int(ws.round_data.steep)
		if hold_pour("key"):
			ok(ws.round_data.ready(),"tea_ready","键盘注水停线达标",{"amount":ws.round_data.s.amount,"target":ws.round_data.s.target})
			ok(str(ws.round_data.tip()).contains("金线"),"tea_tip","达标提示",{"tip":ws.round_data.tip()})
			# 按住期间失焦：停止注水、清按压与按键，不破坏达标态
			send_key(KEY_SPACE,true)
			step(1)
			ok(bool(ws.round_data.s.pouring),"pouring_on","按住注水生效",{})
			app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			step(1)
			ok(not bool(ws.round_data.s.pouring),"focus_stops_pour","失焦停止注水",{})
			ok(int(ws.pointer)==int(ws.NONE) and str(ws.pressed).is_empty(),"focus_clear_press","失焦清空按压",{"pointer":ws.pointer})
			ok(app.held.is_empty(),"focus_clear_held","失焦清空按键",{})
			send_key(KEY_SPACE,false)
			step(1)
			ok(ws.round_data.ready(),"focus_keep_ready","失焦不破坏达标态",{"amount":ws.round_data.s.amount})
			# 边界：逐勺加满 100% / 舀空 0%
			for i in 40:tap_key(KEY_RIGHT)
			ok(absf(float(ws.round_data.s.amount)-1.0)<0.0001,"pour_max","注水钳制在 100%",{"amount":ws.round_data.s.amount})
			ok(str(ws.round_data.tip()).contains("多了一点"),"pour_over_tip","超量提示",{"tip":ws.round_data.tip()})
			for i in 40:tap_key(KEY_LEFT)
			ok(absf(float(ws.round_data.s.amount))<0.0001,"pour_min","舀出钳制在 0%",{"amount":ws.round_data.s.amount})
			# 重新注水到线；回显与无按压松键不得改动
			if hold_pour("key"):
				var a_before:float=float(ws.round_data.s.amount)
				send_key(KEY_SPACE,true,true)
				step(1)
				ok(not bool(ws.round_data.s.pouring) and absf(float(ws.round_data.s.amount)-a_before)<0.0001,"echo_ignored","长按回显忽略",{"amount":ws.round_data.s.amount})
				send_key(KEY_SPACE,false)
				step(1)
				ok(absf(float(ws.round_data.s.amount)-a_before)<0.0001,"stray_up_ignored","无按压松键忽略",{"amount":ws.round_data.s.amount})
				var m11:int=sim.bag.money
				tap_key(KEY_ENTER)
				step(1)
				ok(not ws.active,"tea_add","茶并入点单",{"active":ws.active})
				assert_cart({String(ws.round_data.s.items[steep]):1},"并入的是所选茶品一份","tea_bundle")
				ok(sim.bag.money==m11,"tea_no_deduct","并入不扣款",{"money":sim.bag.money})
			else:
				skip_untested("P11 复注水","二次注水未达标")
		else:
			skip_untested("P11 注水主体","首次注水未达标")
	else:
		skip_untested("P11 主体","未能在松风茶屋开台")

	# P12 青岚茶行：屏触注水 + 多指 + 模拟鼠标吞没 + 失焦 + 拖动取消
	phase="P12 青岚茶行屏触"
	reset_stage(Z_GREEN,Shops.checkout(Z_GREEN),0,150,BASE_MINUTES)
	if await open_page("青岚茶行","青岚茶行") and await open_ws("青岚茶行","青岚茶行"):
		ok(ws.round_data.kind=="tea","green_kind","轮次为沏茶",{})
		var steep12:int=int(ws.round_data.steep)
		# 1) 单指按住注水到线
		touch_at("pour",0,true)
		step(1)
		ok(bool(ws.round_data.s.pouring) and int(ws.pointer)==0,"touch_pour_down","屏触按住注水",{"pointer":ws.pointer})
		var target12:float=float(ws.round_data.s.target)
		var t12:=0
		while t12<800 and float(ws.round_data.s.amount)<target12-0.02:
			app._process(DT)
			t12+=1
		touch_at("pour",0,false)
		step(1)
		ok(ws.round_data.ready(),"touch_ready","屏触注水达标",{"amount":ws.round_data.s.amount})
		# 2) 触摸后模拟鼠标被吞没；真实鼠标才生效
		var a12:float=float(ws.round_data.s.amount)
		mouse_button(ws_point("less"),true,MOUSE_BUTTON_LEFT,false,true)
		step(1)
		mouse_button(ws_point("less"),false,MOUSE_BUTTON_LEFT,false,true)
		step(1)
		ok(absf(float(ws.round_data.s.amount)-a12)<0.0001,"emu_swallowed","触摸后模拟鼠标吞没",{"amount":ws.round_data.s.amount})
		if ws_click("less"):
			ok(absf(float(ws.round_data.s.amount)-(a12-0.05))<0.0001,"real_less","真实鼠标舀出一勺",{"amount":ws.round_data.s.amount})
		if ws_click("more"):
			ok(ws.round_data.ready(),"back_ready","补回达标",{"amount":ws.round_data.s.amount})
		# 3) 多指：第二指按下立即取消按压
		touch_at("pour",0,true)
		step(1)
		ok(bool(ws.round_data.s.pouring),"multi_pouring","多指前注水中",{})
		touch_pos(ws_point("order"),1,true)
		step(1)
		ok(not bool(ws.round_data.s.pouring) and int(ws.pointer)==int(ws.NONE),"multi_cancel","多指取消按压",{"pouring":ws.round_data.s.pouring,"pointer":ws.pointer})
		var a12b:float=float(ws.round_data.s.amount)
		touch_at("pour",0,false)
		touch_pos(ws_point("order"),1,false)
		step(2)
		ok(absf(float(ws.round_data.s.amount)-a12b)<0.0001,"multi_no_leak","多指泄漏不改动",{"amount":ws.round_data.s.amount})
		ok(app.contact.fingers.is_empty() and not bool(app.contact.multiple),"multi_state_clean","触点状态清空",{})
		# 4) 失焦（触点按压中）
		touch_at("pour",3,true)
		step(1)
		ok(bool(ws.round_data.s.pouring),"focus3_pouring","失焦前注水中",{})
		app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		step(1)
		ok(not bool(ws.round_data.s.pouring) and int(ws.pointer)==int(ws.NONE),"focus_touch_cancel","失焦取消触点按压",{})
		touch_at("pour",3,false)
		step(1)
		ok(not bool(ws.round_data.s.pouring),"focus_up_ignored","失焦后的松指忽略",{})
		# 5) 拖动取消：按住「添一小勺」拖离再松指
		var a12c:float=float(ws.round_data.s.amount)
		touch_pos(ws_point("more"),4,true)
		step(1)
		touch_drag(4,ws_point("order"),Vector2(-200,100))
		step(1)
		ok(int(ws.pointer)==int(ws.NONE),"drag_cancel","拖离取消按压",{"pointer":ws.pointer})
		touch_pos(ws_point("order"),4,false)
		step(1)
		ok(absf(float(ws.round_data.s.amount)-a12c)<0.0001,"drag_no_act","拖离后松指不生效",{"amount":ws.round_data.s.amount})
		# 6) 最后注水到线并入单
		if hold_pour("touch"):
			var m12:int=sim.bag.money
			tap_key(KEY_ENTER)
			step(1)
			ok(not ws.active,"touch_add","屏触流程并入点单",{"active":ws.active})
			assert_cart({String(ws.round_data.s.items[steep12]):1},"屏触流程并入所选茶品","touch_bundle")
			ok(sim.bag.money==m12,"touch_no_deduct","并入不扣款",{"money":sim.bag.money})
		else:
			skip_untested("P12 复注水","二次注水未达标")
	else:
		skip_untested("P12 主体","未能在青岚茶行开台")

	# P13 换人关台（数字键归轮次；换人走 set_hero 路径）
	phase="P13 换人关台"
	if ui.page=="采买" and ui.shop=="青岚茶行":
		if await open_ws("青岚茶行","青岚茶行"):
			var sel13:int=int(sim.selected)
			tap_key(KEY_2)
			step(1)
			ok(int(sim.selected)==sel13,"num_key_captive","试做中数字键归轮次不换人",{"selected":sim.selected})
			app.set_hero(1)
			step(2)
			ok(not ws.active,"hero_switch_close","换人关台",{"active":ws.active})
			ok(sim.bag.money==150,"hero_no_deduct","换人关台不扣款",{"money":sim.bag.money})
			ok(sheet.cart.is_empty(),"hero_cart_cleared","换人清空点单笺（契约）",{"cart":sheet.cart})
			ok(sim.actor().tasks.is_empty(),"hero_no_task","换人关台不排队",{})
			app.set_hero(0)
			step(1)
	else:
		skip_untested("P13 换人关台","P12 未停在青岚茶行页")

	# P14 换店关台（换柜台后笺随店清空）
	phase="P14 换店关台"
	if ui.page=="采买" and ui.shop=="青岚茶行":
		sheet.change(ui,"茶叶",1)
		if await open_ws("青岚茶行","青岚茶行"):
			send_key(KEY_SPACE,true)
			step(2)
			send_key(KEY_SPACE,false)
			step(1)
			var m14:int=sim.bag.money
			# 夹具：整队移到松风茶屋（等同走店换店），下一帧 valid() 失败关台
			var base14:=walkable_near(Z_PINE,Shops.checkout(Z_PINE))
			for i in 5:
				sim.clear(i)
				sim.people[i].zone=Z_PINE
				sim.people[i].p=base14 if i==0 else walkable_near(Z_PINE,sim.position_for(Z_PINE,base14,i))
			ui.render()
			step(2)
			await frames(2)
			ok(not ws.active,"shop_switch_close","换店关台",{"active":ws.active})
			ok(ui.shop=="松风茶屋","shop_switch_page","页随柜台改挂新店",{"shop":ui.shop})
			ok(sheet.cart.is_empty(),"shop_switch_cart_cleared","换店清空点单笺（契约）",{"cart":sheet.cart})
			ok(sim.bag.money==m14,"shop_switch_no_deduct","换店关台不扣款",{"money":sim.bag.money})
			ui.render()
			await frames(2)
			ok(find_chip()!=null,"switch_chip_pine","新店试做入口出现",{})
	else:
		skip_untested("P14 换店关台","P13 未停在青岚茶行页")

	# P15 读档关台（存档先行，读档丢弃试做与点单）
	phase="P15 读档关台"
	reset_stage(Z_PINE,Shops.checkout(Z_PINE),0,150,BASE_MINUTES)
	if await open_page("松风茶屋","松风茶屋"):
		sheet.change(ui,"茶叶",1)
		assert_cart({"茶叶":1},"存档前点单就位","save_cart")
		app.save_game()
		step(1)
		var saved_path:String=ProjectSettings.globalize_path(app.user_save)
		ok(FileAccess.file_exists(saved_path),"save_written","测试存档已写入隔离目录",{"path":saved_path})
		if await open_ws("松风茶屋","松风茶屋"):
			send_key(KEY_SPACE,true)
			step(3)
			var a15:float=float(ws.round_data.s.amount)
			ok(a15>0.0,"load_partial","试做半途",{"amount":a15})
			var m15:int=sim.bag.money
			app.load_game()
			step(1)
			ok(not ws.active,"load_close","读档关台",{"active":ws.active})
			ok(ui.page=="","load_page_closed","读档收页",{"page":ui.page})
			ok(sim.bag.money==m15,"load_money","读档还原余额",{"money":sim.bag.money})
			ok(not bool(ws.round_data.s.pouring),"load_round_discarded","半途试做不延续",{"pouring":ws.round_data.s.pouring})
			tap_key(KEY_F)
			await frames(2)
			ok(ui.page=="采买" and sheet.cart.is_empty(),"load_cart_empty","读档后点单笺为空",{"cart":sheet.cart,"page":ui.page})
	else:
		skip_untested("P15 读档关台","未能在松风茶屋开页")

	# P15a 店内深夜存→白天点单加商品→读回：第一帧夜色、镜头复位、店员与真实时钟、
	# 界面状态、未重新打开前购物车（契约口径与 builds/verify/evening23/resume.gd 复现脚本一致）。
	phase="P15a 深夜存白天读"
	reset_stage(Z_BOBA,Shops.checkout(Z_BOBA),0,150,1410.0)
	app.user_save=p15_night_save
	app.dusk=-1.
	app._update_view(0.)
	var clerk_save:=shop_clerk()
	ok(clerk_save!=null and not clerk_save.visible,"p15a_night_clerk","存档前深夜店员应已下班",{"visible":clerk_save!=null and clerk_save.visible})
	app.save_game()
	var saved_minutes:float=sim.minutes
	var saved_time:float=sim.time
	step(1)
	var night_path:String=ProjectSettings.globalize_path(app.user_save)
	if ok(FileAccess.file_exists(night_path),"p15a_save_written","深夜存档已写入隔离目录",{"path":night_path}):
		# 白天改写现场：正午恢复营业，真实点单加一杯，夜色与收镜随页面切到白天
		sim.minutes=720.0
		app.dusk=-1.
		app._update_view(0.)
		if await open_page("鹿角奶茶","鹿角奶茶"):
			sheet.change(ui,"鹿角奶茶",1)
			app._update_view(0.)
			ui.render()
			var clerk_day:=shop_clerk()
			var day_ready:bool=true
			day_ready=ok(absf(sim.minutes-720.0)<0.2,"p15a_day_clock","读档前真实时钟在白天",{"minutes":sim.minutes}) and day_ready
			day_ready=ok(clerk_day!=null and clerk_day.visible,"p15a_day_clerk","白天店员在岗",{"visible":clerk_day!=null and clerk_day.visible}) and day_ready
			day_ready=ok(app.dusk<0.005,"p15a_day_dusk","白天现场夜色为 0",{"dusk":app.dusk}) and day_ready
			day_ready=ok(absf(app.order_zoom-1.0)<0.0001,"p15a_day_zoom","点单页收镜就位",{"zoom":app.order_zoom}) and day_ready
			day_ready=ok(sheet.count()==1 and same_cart(sheet.cart,{"鹿角奶茶":1}),"p15a_day_cart","白天点单加商品就位",{"cart":sheet.cart}) and day_ready
			if ok(day_ready,"p15a_day_stage","读档前白天现场就绪",{}):
				app.ui.motion_off=false   # 真实玩家动效：第一帧断言不得依赖 motion_off 直达
				app.load_game()
				ok(absf(sim.minutes-saved_minutes)<0.001,"p15a_clock_restore","读档还原深夜真实时钟",{"minutes":sim.minutes,"want":saved_minutes})
				ok(sim.time==saved_time,"p15a_time_restore","读档还原动画时钟",{"time":sim.time,"want":saved_time})
				step(1)   # 第一帧：只跑一帧 _process，未重新打开任何界面
				ok(app.dusk>0.995,"p15a_first_dusk","第一帧夜色恢复深夜",{"dusk":app.dusk})
				ok(app.order_zoom==0.0,"p15a_first_zoom","第一帧镜头复位",{"zoom":app.order_zoom})
				var clerk_load:=shop_clerk()
				ok(clerk_load!=null and not clerk_load.visible,"p15a_first_clerk","第一帧店员随还原时钟下班",{"visible":clerk_load!=null and clerk_load.visible})
				ok(ui.page=="","p15a_first_page","读档收页",{"page":ui.page})
				ok(not ws.active,"p15a_first_ws","读档不残留试做台",{"active":ws.active})
				ok(app.held.is_empty(),"p15a_first_held","读档清空按键",{"held":app.held})
				ok(sheet.count()==0 and sheet.cart.is_empty(),"p15a_first_cart","未重新打开前购物车已清空",{"cart":sheet.cart,"count":sheet.count()})
				tap_key(KEY_F)
				await frames(2)
				ok(ui.page=="采买" and sheet.cart.is_empty(),"p15a_reopen_cart","重开页面点单笺仍为空",{"cart":sheet.cart,"page":ui.page})
				app.ui.motion_off=true
		else:
			skip_untested("P15a 深夜存白天读","未能在鹿角奶茶打开白天点单页")
	else:
		skip_untested("P15a 深夜存白天读","深夜存档未写入")

	# P15b 反向：白天存→深夜读回白天（夜色、镜头、店员、时钟、购物车同步回白天）
	phase="P15b 白天存深夜读"
	reset_stage(Z_BOBA,Shops.checkout(Z_BOBA),0,150,720.0)
	app.user_save=p15_day_save
	app.dusk=-1.
	app._update_view(0.)
	if await open_page("鹿角奶茶","鹿角奶茶"):
		sheet.change(ui,"鹿角奶茶",1)   # 打烊后 change 拒加，须趁营业挂单
		app._update_view(0.)
		ui.render()
		if ok(sheet.count()==1 and same_cart(sheet.cart,{"鹿角奶茶":1}),"p15b_save_cart","白天存档前点单就位",{"cart":sheet.cart}):
			app.save_game()
			var saved_minutes_b:float=sim.minutes
			step(1)
			var day_path:String=ProjectSettings.globalize_path(app.user_save)
			if ok(FileAccess.file_exists(day_path),"p15b_save_written","白天存档已写入隔离目录",{"path":day_path}):
				# 切到深夜：夜色沉到底、店员下班、点单仍挂着（打烊只拒结算不清笺）
				sim.minutes=1410.0
				app.dusk=-1.
				app._update_view(0.)
				ui.render()
				var clerk_night_b:=shop_clerk()
				var night_ready:bool=true
				night_ready=ok(app.dusk>0.995,"p15b_night_dusk","读档前夜色已深夜",{"dusk":app.dusk}) and night_ready
				night_ready=ok(clerk_night_b!=null and not clerk_night_b.visible,"p15b_night_clerk","深夜店员已下班",{"visible":clerk_night_b!=null and clerk_night_b.visible}) and night_ready
				night_ready=ok(sheet.count()==1,"p15b_night_cart","深夜仍持未结算点单",{"count":sheet.count()}) and night_ready
				if ok(night_ready,"p15b_night_stage","读档前深夜现场就绪",{}):
					app.ui.motion_off=false
					app.load_game()
					ok(absf(sim.minutes-saved_minutes_b)<0.001,"p15b_clock_restore","读档还原白天真实时钟",{"minutes":sim.minutes,"want":saved_minutes_b})
					step(1)   # 第一帧
					ok(app.dusk<0.005,"p15b_first_dusk","第一帧夜色回到白天",{"dusk":app.dusk})
					ok(app.order_zoom==0.0,"p15b_first_zoom","第一帧镜头复位",{"zoom":app.order_zoom})
					var clerk_day_b:=shop_clerk()
					ok(clerk_day_b!=null and clerk_day_b.visible,"p15b_first_clerk","第一帧店员随还原时钟在岗",{"visible":clerk_day_b!=null and clerk_day_b.visible})
					ok(ui.page=="","p15b_first_page","读档收页",{"page":ui.page})
					ok(sheet.count()==0 and sheet.cart.is_empty(),"p15b_first_cart","未重新打开前购物车已清空",{"cart":sheet.cart,"count":sheet.count()})
					app.ui.motion_off=true
			else:
				skip_untested("P15b 白天存深夜读","白天存档未写入")
		else:
			skip_untested("P15b 白天存深夜读","未能就位点单")
	else:
		skip_untested("P15b 白天存深夜读","未能在鹿角奶茶开页")

	# P15c 选无存档与损坏存档的隔离位置读档失败：保留试做与点单、钱与时钟，
	# 不产生新档；既有档内容测前测后逐字节比对不变。
	phase="P15c 读档失败保留现场"
	reset_stage(Z_PINE,Shops.checkout(Z_PINE),0,150,BASE_MINUTES)
	if await open_page("松风茶屋","松风茶屋"):
		sheet.change(ui,"茶叶",1)
		if await open_ws("松风茶屋","松风茶屋"):
			send_key(KEY_SPACE,true)
			step(3)
			send_key(KEY_SPACE,false)
			step(1)
			# 本次专属临时名（进程号＋毫秒），只找不存在的名字，不删除任何既有文件
			var miss_save:="user://snow_workshop_p15_missing_%d_%d.cfg"%[OS.get_process_id(),Time.get_ticks_msec()]
			var miss_path:String=ProjectSettings.globalize_path(miss_save)
			var miss_try:=0
			while FileAccess.file_exists(miss_path) and miss_try<8:
				miss_try+=1
				miss_save="user://snow_workshop_p15_missing_%d_%d.cfg"%[OS.get_process_id(),Time.get_ticks_msec()+miss_try]
				miss_path=ProjectSettings.globalize_path(miss_save)
			var a15c:float=float(ws.round_data.s.amount)
			var m15c:int=sim.bag.money
			var clock15c:float=sim.minutes
			var cart15c:Dictionary=sheet.cart.duplicate()
			var keeper_path:String=ProjectSettings.globalize_path(p15_night_save)
			ok(a15c>0.0 and ws.active and sheet.count()==1,"p15c_fixture","试做半途且点单就位",{"amount":a15c,"count":sheet.count()})
			ok(FileAccess.file_exists(keeper_path),"p15c_profile_alive","既有用户档仍在",{})
			if ok(not FileAccess.file_exists(miss_path),"p15c_target_missing","目标位置无存档",{"path":miss_path}):
				var keeper_before:=FileAccess.get_file_as_bytes(keeper_path)
				app.user_save=miss_save
				app.load_game()
				var keeper_after:=FileAccess.get_file_as_bytes(keeper_path)
				ok(keeper_before.size()>0 and keeper_after==keeper_before,"p15c_profile_bytes","失败不改既有用户档内容",{"bytes":keeper_after.size()})
				ok(ws.active,"p15c_ws_kept","失败不关台",{"active":ws.active})
				ok(ui.page=="采买","p15c_page_kept","失败不收页",{"page":ui.page})
				ok(absf(float(ws.round_data.s.amount)-a15c)<0.0001,"p15c_round_kept","失败保留半途试做",{"amount":ws.round_data.s.amount})
				ok(sim.bag.money==m15c,"p15c_money_kept","失败不改钱",{"money":sim.bag.money,"want":m15c})
				ok(sim.minutes==clock15c,"p15c_clock_kept","失败不改时钟",{"minutes":sim.minutes,"want":clock15c})
				ok(same_cart(sheet.cart,cart15c),"p15c_cart_kept","失败不改点单",{"cart":sheet.cart,"want":cart15c})
				ok(str(sim.message).contains("没有可用的生活存档"),"p15c_message","失败提示",{"msg":sim.message})
				ok(not FileAccess.file_exists(miss_path),"p15c_no_file","失败不产生存档文件",{})
				# 损坏存档同样保留现场
				var corrupt_save:="user://snow_workshop_p15_corrupt_%d.cfg"%[OS.get_process_id()]
				var cf:=FileAccess.open(corrupt_save,FileAccess.WRITE)
				if ok(cf!=null,"p15c_corrupt_sample","损坏存档样本已写入隔离目录",{"path":ProjectSettings.globalize_path(corrupt_save)}):
					cf.store_string("not a config file")
					cf.close()
					app.user_save=corrupt_save
					app.load_game()
					ok(ws.active and ui.page=="采买","p15c_corrupt_refused","损坏读档失败不关台不收页",{"active":ws.active,"page":ui.page})
					ok(absf(float(ws.round_data.s.amount)-a15c)<0.0001,"p15c_corrupt_round","损坏读档保留半途试做",{"amount":ws.round_data.s.amount})
					ok(sim.bag.money==m15c and sim.minutes==clock15c and same_cart(sheet.cart,cart15c),"p15c_corrupt_state","损坏读档保留钱、时钟与点单",{"money":sim.bag.money,"minutes":sim.minutes,"cart":sheet.cart})
					ok(str(sim.message).contains("没有可用的生活存档"),"p15c_corrupt_msg","损坏读档失败提示",{"msg":sim.message})
				app.user_save=main_save
				tap_key(KEY_ESCAPE)
				step(1)
				ok(not ws.active and ui.page=="采买" and same_cart(sheet.cart,cart15c),"p15c_esc_after","失败后试做台仍可正常收台",{"active":ws.active,"cart":sheet.cart})
	else:
		skip_untested("P15c 读档失败保留现场","未能在松风茶屋开页")

	# P16 确认结算走原规则（GUI ＋ 与确认下单，原路购物任务扣款一次，拒重复结算）
	phase="P16 原规则结算"
	reset_stage(Z_PINE,Shops.checkout(Z_PINE),0,1000,BASE_MINUTES)
	if await open_page("松风茶屋","松风茶屋"):
		var tea_add:=find_add("茶叶")
		var gui16:=tea_add!=null
		if gui16:gui16=await tap_node(func():return find_add("茶叶"),"＋茶叶")
		if gui16:gui16=await tap_node(func():return find_add("松风茶点"),"＋松风茶点")
		if gui16:
			if await open_ws("松风茶屋","松风茶屋"):
				var steep16:int=int(ws.round_data.steep)
				var tea_item:String=String(ws.round_data.s.items[steep16])
				if hold_pour("key"):
					tap_key(KEY_ENTER)
					step(1)
					var expect_total:int=4+9+Catalog.price("松风茶屋",tea_item)
					ok(same_cart(sheet.cart,{"茶叶":1,"松风茶点":1,tea_item:1}),"settle_cart","点单笺三笔",{"cart":sheet.cart})
					ok(sheet.money()==expect_total,"settle_total","笺面合计",{"money":sheet.money(),"want":expect_total})
					var m16:int=sim.bag.money
					if await tap_node(func():return sheet.checkout,"确认下单"):
						ok(ui.page=="","submit_closes","结算收页",{"page":ui.page})
						ok(sim.bag.money==m16,"submit_no_instant_deduct","店内结算先排队不即时扣款",{"money":sim.bag.money})
						var units:int=sim.actor().tasks.size()
						if ok(units==3,"submit_tasks","每件一单原路购物",{"tasks":units}):
							var guard16:=0
							while guard16<2400 and not (sim.actor().tasks.is_empty() and str(sim.actor().busy).is_empty()):
								app._process(DT)
								guard16+=1
							ok(guard16<2400,"settle_walk","购物任务限时完成",{"guard":guard16})
							ok(sim.bag.money==m16-expect_total,"settle_deduct_once","扣款一次且金额正确",{"money":sim.bag.money,"want":m16-expect_total})
							var bag_now:Dictionary=sim.bag.items(0)
							ok(int(bag_now.get("茶叶",0))==1 and int(bag_now.get("松风茶点",0))==1 and int(bag_now.get(tea_item,0))==1,"settle_bag","货物入包",{"bag":bag_now})
					else:
						skip_untested("P16 确认下单点击","按钮不可点")
					# 拒重复结算：空笺 submit 无副作用
					var m16b:int=sim.bag.money
					var tasks_b:int=sim.actor().tasks.size()
					sheet.submit(ui)
					step(1)
					ok(sim.bag.money==m16b and sim.actor().tasks.size()==tasks_b,"resubmit_refused","空笺重复结算拒绝",{"money":sim.bag.money})
				else:
					skip_untested("P16 注水","未达标")
		else:
			skip_untested("P16 GUI ＋ 点击","未找到商品按钮")
	else:
		skip_untested("P16 主体","未能在松风茶屋开页")

	# P17 确认结算打烊反例（提交在营业内、完成前打烊 → 不扣款无货）
	phase="P17 打烊结算反例"
	reset_stage(Z_FIELD,Shops.checkout(Z_FIELD),0,150,BASE_MINUTES)
	if await open_page("田野集","田野集"):
		sheet.change(ui,"胡萝卜",1)
		sheet.change(ui,"胡萝卜",1)
		if await open_ws("田野集","田野集") and solve_scale():
			tap_key(KEY_ENTER)
			step(1)
			var m17:int=sim.bag.money
			if await tap_node(func():return sheet.checkout,"确认下单"):
				ok(sim.actor().tasks.size()>0,"closing_tasks","先按营业规则排队",{"tasks":sim.actor().tasks.size()})
				sim.minutes=1150.0
				var guard17:=0
				while guard17<2400 and not (sim.actor().tasks.is_empty() and str(sim.actor().busy).is_empty()):
					app._process(DT)
					guard17+=1
				ok(guard17<2400,"closing_settle_walk","打烊任务限时收尾",{"guard":guard17})
				ok(sim.bag.money==m17,"closing_settle_no_deduct","打烊不扣款",{"money":sim.bag.money,"want":m17})
				var bag17:Dictionary=sim.bag.items(0)
				ok(int(bag17.get("胡萝卜",0))==0 and int(bag17.get("白菜",0))==0 and int(bag17.get("香菇",0))==0,"closing_no_goods","无货入包",{"bag":bag17})
				ok(str(sim.message).contains("打烊"),"closing_settle_msg","打烊提示",{"msg":sim.message})
			else:
				skip_untested("P17 确认下单点击","按钮不可点")
	else:
		skip_untested("P17 主体","未能在田野集开页")
	sim.minutes=BASE_MINUTES

	# P18 拒重复加入：第二指针按压/释放被拒；拖离取消不误加
	phase="P18 拒重复输入"
	reset_stage(Z_FIELD,Shops.checkout(Z_FIELD),0,150,BASE_MINUTES)
	if await open_page("田野集","田野集") and await open_ws("田野集","田野集"):
		var p_item0:=ws_point("item0")
		mouse_motion(p_item0)
		step(1)
		mouse_button(p_item0,true)
		step(1)
		ok(int(ws.pointer)==int(ws.MOUSE) and str(ws.pressed)=="item0","press_held","鼠标按压保持",{"pointer":ws.pointer,"pressed":ws.pressed})
		var p_order:=ws_point("order")
		touch_pos(p_order,0,true)
		step(1)
		ok(int(ws.pointer)==int(ws.MOUSE) and str(ws.pressed)=="item0","dup_press_refused","第二指针按压被拒",{"pointer":ws.pointer,"pressed":ws.pressed})
		touch_pos(p_order,0,false)
		step(1)
		ok(int(ws.pointer)==int(ws.MOUSE),"dup_release_refused","异指释放被拒",{"pointer":ws.pointer})
		mouse_button(p_item0,false)
		step(1)
		ok(int(ws.round_data.s.counts[0])==1 and int(ws.round_data.s.counts[1])==0,"single_add","只加入一次",{"counts":ws.round_data.s.counts})
		# 拖离取消：按住 item1 拖到 item2 上松开
		var p_item1:=ws_point("item1")
		mouse_motion(p_item1)
		mouse_button(p_item1,true)
		step(1)
		mouse_motion(ws_point("item2"))
		step(1)
		ok(str(ws.pressed).is_empty() and int(ws.pointer)==int(ws.NONE),"mouse_drag_cancel","鼠标拖离取消",{"pressed":ws.pressed})
		mouse_button(ws_point("item2"),false)
		step(1)
		ok(int(ws.round_data.s.counts[0])==1 and int(ws.round_data.s.counts[1])==0 and int(ws.round_data.s.counts[2])==0,"drag_no_double","拖离不重复加入",{"counts":ws.round_data.s.counts})
		var m18:int=sim.bag.money
		tap_key(KEY_ESCAPE)
		step(1)
		ok(not ws.active and sim.bag.money==m18,"p18_clean","关台干净",{"money":sim.bag.money})
	else:
		skip_untested("P18 主体","未能在田野集开台")

	# 汇总
	phase="汇总"
	ui.show_page("")
	print("== snow_workshop done checks=",checks," errors=",errors," untested=",untested.size()," ==")
	var report:={
		"godot":Engine.get_version_info().get("string"),
		"display":DisplayServer.get_name(),
		"audio":AudioServer.get_driver_name(),
		"user_dir":ProjectSettings.globalize_path("user://"),
		"checks":checks,
		"errors":errors,
		"untested":untested,
		"failures":failures,
	}
	var report_path:="user://snow_workshop_report.json"
	var f:=FileAccess.open(report_path,FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(report,"  "))
		f.close()
		print("REPORT ",ProjectSettings.globalize_path(report_path))
	for u in untested:print("UNTESTED_FINAL ",u.item," | ",u.reason)
	quit(1 if errors>0 else 0)
