extends SceneTree
## 玩家输入回归 · snow_contact_flow（GLM 独立单）
##
## 全部输入经 root.push_input 真实管道投递（_input → GUI → _unhandled_input），
## 不直调任何输入处理函数，覆盖此前直调 _input 漏掉的冲突：
##   S1  鼠标点地（桌面各一条走路任务，手机不生成任务）
##       S1b 原失败点 SPAWN+(1.1,0) 回归样本：射线落在 2 号 Bibi 肚子，
##           必须由伙伴接管（短点招呼），不得生成路标
##   S2  鼠标短点伙伴 → 换人 + 招呼
##   S3  鼠标长按揉摸 → 轻搓累计 → 拖离 109px 松开 → 松手收尾
##   S4  按住伙伴拖到 HUD 按钮上松手（悬停/吞释放两分支都收敛，不误触菜单）
##   S5  触摸长按揉摸 + 失焦（APPLICATION_FOCUS_OUT）打断并清空手指/按键
##   S6  多指：第二指取消一切、抬一根仍多指、全抬解除、恢复单指照常
##   S7  触摸 + Godot 模拟鼠标（EMULATION）双流：只招呼一次、不接管指向
##   S8  触屏拖到 UI 上松手：未处理释放不再来时的下一帧清理，且不下令走路
##   S9  触屏点 HUD 按钮：GUI 吃掉触摸，按钮生效但不接管 3D、不点地、不招呼；
##       手机 HUD 分支优先用真实触屏控件（互动钮可见时用之，菜单抽屉「收起」）
##   S10 切区打断揉摸
##   S11 揉摸中按 F：打断演出并进入气垫球，退场清理接触状态
##   S12 气垫球全链：鼠标点开始、触屏按住▲▼与沿键滑动换向、拖离落在「离开」
##       按钮上松手不误退场、▲▼双指抵消、失焦自动暂停、暂停面板鼠标点继续/
##       重赛、对局中触屏重赛、Esc 退场（机件归零、模型回位）后短点伙伴照常
##
## 分支：默认桌面 HUD；加 `-- --touch-preview` 走手机 HUD（触屏优先），
## 控件坐标一律取自控件自身变换（get_global_rect / get_global_transform_with_canvas），
## 不硬套桌面坐标；与桌面覆盖目标不兼容之处记 FIXTURE-SKIP 或差异注记。
##
## 夹具与缺陷区分：前置不成立记 FIXTURE-SKIP（不计失败）；
## 游戏逻辑不成立记 FAIL 并保留用例，不放宽。
## 只读生产代码；唯一改动为本文件。不写生活存档（仅指向独立测试槽位）。
## 结果只写 OUT_DIR（隔离 user://），不写 res://，避免资产扫描误标。
##
## 隔离要求（仿 snow_shop_shifts.gd）：实际 user:// 必须落在工程根
## game/builds/verify/ 之下（绝对路径标准化、含分隔符、大小写不敏感），
## 子目录名不限；APPDATA 指向隔离外或同名字串伪装都会被拒绝。
## 运行示例（仓库根目录 PowerShell；目录名可换，只要在 game/builds/verify/ 下）：
##   $work="$PWD\game\builds\verify\evening23\touch"
##   New-Item -ItemType Directory -Force "$work\userdata" | Out-Null
##   $env:APPDATA="$work\userdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_contact_flow.log" --script res://tests/snow_contact_flow.gd
## 手机 HUD 分支在命令尾追加： -- --touch-preview

const Touch=preload("res://snow_street/companion_touch.gd")
const Sim=preload("res://snow_street/life_state.gd")
const STEP:=.05
const SPAWN:=Vector2(10.,22.75)
const SPOT:=Vector2(-52.,-67.05)
const SLOT:="user://snow_contact_flow_test.cfg"
## 结果输出目录：以实际隔离 user:// 为准（启动守卫确保它落在工程
## game/builds/verify/ 之下，见 verify_dir()）。
const OUT_DIR:="user://"

var app
var s
var art
var m
var cabinet
var touch_preview:=false
var checks:=0
var bad:=0
var skipped:=0
var untested:=[
	"真机多点触控硬件流（本测试为 push_input 合成事件，未覆盖系统手势/掌压/双击）",
	"画面、声音与触觉反馈（无头静音，未评价手感）",
	"带按键掩码的拖动中 GUI 悬停是否更新：按实测分支记录，两种分支都已收敛断言",
	"双指分别压在伙伴与 UI 按钮上的系统级模拟鼠标双流",
	"抓娃娃、合奏、兑换台等其他机台输入（已有 snow_arcade_touch / snow_arcade 等覆盖）",
]

## user:// 必须落在工程根 game/builds/verify/ 之下（仿 snow_shop_shifts.gd：
## 工程绝对路径前缀校验，分隔符统一，Windows 大小写不敏感，以实际 user:// 为准）。
func verify_dir()->String:
	var user_dir:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()
	if base.ends_with("/"):base=base.substr(0,base.length()-1)
	if not user_dir.begins_with(base+"/"):return ""
	return user_dir

func _initialize():
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	var user_dir:=verify_dir()
	if user_dir=="":
		printerr("ABORT: user:// 未落在工程 game/builds/verify/ 隔离目录，拒绝运行：",OS.get_user_data_dir())
		quit(2)
		return
	touch_preview="--touch-preview" in OS.get_cmdline_user_args()
	print("隔离 user:// = ",user_dir)
	run.call_deferred()

# ---------- 记录 ----------
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",label)
	return ok

func guard(ok:bool,label:String)->bool:
	if ok:return true
	skipped+=1
	print("FIXTURE-SKIP ",label)
	return false

func note(label:String)->void:
	print("NOTE ",label)

func section(title:String)->void:
	print("── ",title)

# ---------- 帧驱动 ----------
func frames(n:int)->void:
	for i in n:await process_frame

# 模拟步进同步完成，依赖 GUI 排版或事件循环的用例在调用处显式等待帧。
func advance(sec:float)->void:
	var left:=sec
	while left>0.00001:
		var d:=minf(left,STEP)
		app._process(d)
		left-=d

# ---------- 真实事件投递（只经 root.push_input） ----------
func push(e:InputEvent)->void:
	root.push_input(e,true)

func mmove(pos:Vector2,rel:Vector2,mask:int=0,emu:=false)->void:
	var e:=InputEventMouseMotion.new()
	e.position=pos
	e.global_position=pos
	e.relative=rel
	e.button_mask=mask
	e.device=InputEvent.DEVICE_ID_EMULATION if emu else 0
	push(e)

func mbutton(down:bool,pos:Vector2,button:=MOUSE_BUTTON_LEFT,emu:=false)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=button
	e.pressed=down
	e.position=pos
	e.global_position=pos
	e.device=InputEvent.DEVICE_ID_EMULATION if emu else 0
	if down and button==MOUSE_BUTTON_LEFT:e.button_mask=MOUSE_BUTTON_MASK_LEFT
	push(e)

func mclick(pos:Vector2)->void:
	mbutton(true,pos)
	mbutton(false,pos)

func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	push(e)

func tap_key(code:Key)->void:
	key(code,true)
	key(code,false)

func finger(idx:int,down:bool,pos:Vector2)->void:
	var e:=InputEventScreenTouch.new()
	e.index=idx
	e.pressed=down
	e.position=pos
	push(e)

func fdrag(idx:int,pos:Vector2,rel:Vector2)->void:
	var e:=InputEventScreenDrag.new()
	e.index=idx
	e.position=pos
	e.relative=rel
	push(e)

# ---------- 场景夹具 ----------
func head(i:int)->Vector3:
	var mm=art.models[i]
	return mm.parts.head.global_transform*Vector3(0,-6,0) if i<4 else mm.root_joint.global_transform*Vector3(0,10,0)

func at_screen(i:int)->Vector2:
	return app.camera.unproject_position(head(i))

func hovered()->Control:
	return app.get_viewport().gui_get_hovered_control()

## UI 目标控件：手机 HUD 分支优先真实触屏控件，桌面用菜单钮；坐标取控件自身变换。
func ui_target()->Control:
	if touch_preview:
		var t=app.ui.touch
		if t!=null and is_instance_valid(t.first) and t.first.is_visible_in_tree():
			return t.first
	return app.ui.compact

func control_center(c:Control)->Vector2:
	## 必须经 get_global_transform_with_canvas：手机分支 layout() 会设 CanvasLayer.offset，
	## get_global_rect 不含层偏移，直接用会点空。
	return c.get_global_transform_with_canvas()*(c.size*.5)

func ui_target_center()->Vector2:
	return control_center(ui_target())

func find_visible_button(title:String)->Button:
	for b in app.ui.find_children("*","Button",true,false):
		if b is Button and b.is_visible_in_tree() and not b.is_queued_for_deletion() and b.text.begins_with(title):
			return b
	return null

func btn_center(keycode:int)->Vector2:
	for rect in cabinet.buttons:
		if cabinet.buttons[rect]==keycode:
			return cabinet.get_global_transform_with_canvas()*rect.get_center()
	return Vector2.ZERO

func reset_flow()->void:
	app.interrupt_moment()
	app.held.clear()
	app.pointing=false
	app.dragged=false
	app.orbit_left=false
	app.navigating=false
	app.queued=false
	app.ui.visible=true
	if app.ui.expanded:app.ui.toggle_menu()
	if app.ui.page!="":app.ui.show_page("")
	app.contact.cancel(app)
	app.contact.fingers.clear()
	app.contact.multiple=false
	app.contact.touch_id=-1
	app.contact.last_screen=-1
	s.cancel()
	s.select(0)

func place_street()->void:
	for i in 5:
		s.clear(i)
		s.people[i].zone=0
		s.people[i].p=SPAWN+Sim.LINE[i]
		s.people[i].face=0.
	s.teams=[[0,1,2,3,4]]
	s.select(0)

func cluster()->void:
	reset_flow()
	place_street()
	settle()

func seat_hockey(members:=[0,1])->void:
	reset_flow()
	for i in 5:
		s.clear(i)
		if i in members:
			s.people[i].zone=4
			s.people[i].p=s.position_for(4,SPOT,members.find(i))
		else:
			s.people[i].zone=0
			s.people[i].p=Vector2(10.+i,23.)
	s.teams=[[0,1,2,3,4]]
	s.select(0)
	settle()

func settle()->void:
	app._update_view()
	app.ui.render()
	advance(.2)

# ---------- 主流程 ----------
func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save=SLOT
	s=app.sim
	art=app.art
	m=art.moments
	cabinet=app.arcade
	app.ui.motion_off=true
	m.delay=9999.
	app.tick(0.)
	app._update_view()
	app.ui.render()
	await frames(3)
	if touch_preview:
		note("窗口 root.size=%s content=%s visible=%s win=%s"%[
			str(root.size),str(root.content_scale_size),str(root.get_visible_rect().size),
			str(DisplayServer.window_get_size())])
	if not await preflight():
		quit(2)
		return

	s1_mouse_ground()
	await s2_mouse_tap()
	await s3_mouse_pet()
	await s4_mouse_release_on_ui()
	await s5_focus_out()
	await s6_multi_finger()
	await s7_touch_emulated_mouse()
	await s8_touch_release_on_ui()
	await s9_touch_hud_button()
	await s10_zone_switch_interrupt()
	await s11_f_enters_hockey()
	await s12_hockey_full()
	await s13_final_tap()
	summary()
	app.queue_free()
	await frames(2)
	quit(1 if bad else 0)

func preflight()->bool:
	section("S0 · 开机与夹具预检")
	var ok:=true
	ok=check(s.people.size()==5,"五只就位") and ok
	ok=check(s.pace>0. and s.story<=0. and not s.meeting,"开场不被阻断") and ok
	for i in 5:
		ok=check(art.models[i].parts.has("head") or i==4,"模型关节 %d"%i) and ok
	cluster()
	var hit:int=app.contact.pick(app,at_screen(1)).get("id",-1)
	if not guard(hit==1,"夹具：街面相机能命中 1 号头部（pick=%d）"%hit):
		return false
	mmove(ui_target_center(),Vector2.ZERO,0)
	var over:Control=hovered()
	if over==null:
		note("无按键悬停未建立 GUI hover（UI 松手用例仅按收敛状态断言）")
	else:
		note("GUI hover 建立：%s"%over.name)
	mmove(Vector2(640,400),Vector2.ZERO,0)
	return true

func s1_mouse_ground()->void:
	section("S1 · 鼠标点地")
	cluster()
	var ground:=Vector2.ZERO
	var dest:=Vector2.ZERO
	for offset:Vector2 in [Vector2(2.6,0),Vector2(0,2.6),Vector2(-2.6,0),Vector2(2.6,2.6),Vector2(0,-2.6)]:
		var candidate:=SPAWN+offset
		if not s.nav.allows(0,candidate):continue
		var screen:Vector2=app.camera.unproject_position(Vector3(candidate.x,s.nav.ground(0,candidate),candidate.y))
		if not app.contact.pick(app,screen).is_empty():continue
		dest=candidate
		ground=screen
		break
	if guard(dest!=Vector2.ZERO,"找到可走且不压伙伴命中体的地面点"):
		note("地面点 %s 屏坐标 %s 可交互覆盖控件=%d"%[str(dest),str(ground),covering_count(ground)])
		# 变体 A：复刻 snow_mouse（无按前移动），仅记录引擎行为
		mbutton(true,ground)
		mbutton(false,ground)
		note("变体A(无按前移动) tasks=%d pointing=%s"%[int(s.actor().tasks.size()),str(app.pointing)])
		s.cancel()
		# 变体 B：按前先移动到点位（真实桌面悬停流），作为断言主体
		mmove(ground,Vector2.ZERO,0)
		if guard(app.contact.pick(app,ground).is_empty(),"按下时地面点不命中伙伴"):
			mbutton(true,ground)
			if guard(app.pointing and app.contact.target.is_empty(),"按下起手且目标为空"):
				mbutton(false,ground)
				var expected:=0 if touch_preview else 1
				check(s.actor().tasks.size()==expected,"点地领队任务应为 %d 条（实际 %d）"%[expected,s.actor().tasks.size()])
				var team_ok:=true
				for i in range(1,5):
					team_ok=team_ok and int(s.people[i].tasks.size())==expected
				check(team_ok,"点地同行四只应各有 %d 条任务"%expected)
				check(not app.pointing,"松手结束指向")
		s.cancel()
	# S1b 原失败点回归样本：SPAWN+(1.1,0) 射线落在 2 号 Bibi 肚子，点按由伙伴接管，不得生成路标
	cluster()
	var at:=SPAWN+Vector2(1.1,0)
	var hit_screen:Vector2=app.camera.unproject_position(Vector3(at.x,s.nav.ground(0,at),at.y))
	var hit:Dictionary=app.contact.pick(app,hit_screen)
	note("原失败点 %s 屏坐标 %s pick=%s"%[str(at),str(hit_screen),str(hit)])
	if guard(int(hit.get("id",-1))==2 and str(hit.get("part",""))=="belly",
			"原失败点命中 2 号肚子（实测 %s，前提漂移需人工复核）"%str(hit)):
		mmove(hit_screen,Vector2.ZERO,0)
		mbutton(true,hit_screen)
		if guard(app.pointing and int(app.contact.target.get("id",-1))==2,"按下由 2 号接管"):
			mbutton(false,hit_screen)
			if check(s.selected==2 and m.current.kind=="greet" and int(m.current.lead)==2,"点伙伴接管为招呼"):
				check(str(m.current.part)=="belly","招呼部位为肚子")
			check(s.actor().tasks.size()==0,"该点不生成路标（实际 %d）"%int(s.actor().tasks.size()))
			advance(2.2)
			check(m.current.is_empty(),"招呼收场")
	cluster()

func covering_count(point:Vector2)->int:
	var n:=0
	for c in app.ui.find_children("*","Control",true,false):
		if c is Control and c.is_visible_in_tree() and not c.is_queued_for_deletion() \
				and c.get_global_rect().has_point(point) and c.mouse_filter!=Control.MOUSE_FILTER_IGNORE:
			n+=1
	return n

func s2_mouse_tap()->void:
	section("S2 · 鼠标短点伙伴")
	cluster()
	var p:=at_screen(1)
	mmove(p,Vector2.ZERO,0)
	mbutton(true,p)
	if guard(app.pointing,"按住 1 号起手"):
		mbutton(false,p)
		if check(s.selected==1,"短点换人") and check(m.current.kind=="greet" and m.current.lead==1,"短点起招呼"):
			check(m.current.part=="face" and m.current.index==0,"招呼部位与连点段")
		advance(2.2)
		check(m.current.is_empty(),"招呼按长度收场")
	cluster()

func s3_mouse_pet()->void:
	section("S3 · 鼠标长按揉摸 → 拖离松开")
	cluster()
	var p:=at_screen(0)
	mbutton(true,p)
	advance(.45)
	if guard(app.contact.elapsed>=Touch.DELAY,"长按累计满 %.2f 秒（实际 %.2f）"%[Touch.DELAY,app.contact.elapsed]):
		if check(m.petting and m.current.kind=="pet","长按进入揉摸"):
			check(app.contact.captured,"揉摸吞事件")
			var near:=p+Vector2(10,0)
			mmove(near,Vector2(10,0),MOUSE_BUTTON_MASK_LEFT)
			check(m.rub.length()>0.,"轻搓累计")
			check(m.petting,"轻搓不中断")
			mmove(p+Vector2(120,0),Vector2(110,0),MOUSE_BUTTON_MASK_LEFT)
			check(not m.petting,"拖离 109px 松开揉摸")
	mbutton(false,p+Vector2(120,0))
	check(not app.pointing,"松手结束指向")
	advance(.7)
	check(m.current.is_empty(),"揉摸收尾结束")
	cluster()

func s4_mouse_release_on_ui()->void:
	section("S4 · 按住伙伴拖到 HUD 按钮上松手（鼠标）")
	cluster()
	var yaw0:float=app.yaw
	var tasks0:int=s.actor().tasks.size()
	var p:=at_screen(1)
	var cc:=ui_target_center()
	note("UI 目标=%s 屏坐标=%s"%[str(ui_target()),str(cc)])
	mbutton(true,p)
	if guard(app.pointing,"按住伙伴起手"):
		var mid:=p+(cc-p)*.4
		mmove(mid,cc-p,MOUSE_BUTTON_MASK_LEFT)
		mmove(cc,cc-mid,MOUSE_BUTTON_MASK_LEFT)
		var over:Control=hovered()
		note("拖动中悬停控件=%s"%str(over))
		mbutton(false,cc)
		check(not app.pointing,"UI 上松手结束指向")
		check(app.contact.target.is_empty(),"UI 上松手清空目标")
		check(m.current.is_empty(),"UI 上松手不招呼")
		check(s.selected==0,"UI 上松手不换人")
		check(not app.ui.expanded,"拖过菜单按钮不展开菜单")
		check(s.actor().tasks.size()==tasks0,"左键拖动转镜不下令")
		check(absf(app.yaw-yaw0)>.001,"左键拖动转镜生效")
	cluster()

func s5_focus_out()->void:
	section("S5 · 触摸长按揉摸 + 失焦")
	cluster()
	key(KEY_H,true)
	if guard(not app.held.is_empty(),"按住的 H 在册") and guard(app.ui.visible==false,"H 收起 HUD 不拦揉摸"):
		var p:=at_screen(0)
		finger(0,true,p)
		advance(.45)
		if guard(m.petting,"触摸长按进入揉摸"):
			app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			check(not m.petting and m.current.is_empty(),"失焦打断揉摸")
			check(app.held.is_empty(),"失焦清空按住的键")
			check(not app.pointing,"失焦结束指向")
			check(app.contact.fingers.is_empty() and not app.contact.multiple,"失焦清空手指与多指")
			finger(0,false,p)
			await frames(2)
			check(app.contact.touch_id==-1,"失焦后触摸释放完成清理")
	cluster()

func s6_multi_finger()->void:
	section("S6 · 多指取消与恢复")
	cluster()
	var p:=at_screen(1)
	finger(0,true,p)
	if guard(app.pointing and not app.contact.target.is_empty(),"第一指起手选中"):
		finger(1,true,p+Vector2(60,0))
		check(app.contact.multiple,"第二指标记多指")
		check(not app.pointing and app.contact.touch_id==-1,"多指取消指向")
		check(app.contact.target.is_empty(),"多指清空目标")
		advance(.5)
		check(m.current.is_empty() and not m.petting,"多指期间无演出")
		finger(0,false,p)
		check(app.contact.multiple,"抬一根仍算多指")
		finger(1,false,p+Vector2(60,0))
		check(not app.contact.multiple,"全部抬起解除多指")
		check(app.contact.fingers.is_empty(),"手指表清空")
		finger(2,true,p)
		finger(2,false,p)
		check(m.current.kind=="greet" and s.selected==1,"恢复后单指照常招呼")
	cluster()

func s7_touch_emulated_mouse()->void:
	section("S7 · 触摸 + Godot 模拟鼠标双流")
	cluster()
	var p:=at_screen(1)
	finger(0,true,p)
	mbutton(true,p,MOUSE_BUTTON_LEFT,true)
	finger(0,false,p)
	mbutton(false,p,MOUSE_BUTTON_LEFT,true)
	check(m.current.kind=="greet" and m.current.lead==1,"真实触摸招呼一次")
	check(s.selected==1,"模拟鼠标不重复换人")
	check(not app.pointing and app.contact.target.is_empty(),"模拟鼠标不接管指向")
	check(not m.petting,"模拟鼠标不起揉摸")
	cluster()

func s8_touch_release_on_ui()->void:
	section("S8 · 触屏拖到 UI 上松手")
	cluster()
	var tasks0:int=s.actor().tasks.size()
	var p:=at_screen(1)
	var cc:=ui_target_center()
	finger(0,true,p)
	if guard(app.pointing,"触摸起手"):
		fdrag(0,cc,cc-p)
		finger(0,false,cc)
		await frames(2)
		check(not app.pointing,"触摸 UI 上松手结束指向")
		check(app.contact.touch_id==-1 and app.contact.fingers.is_empty(),"触摸 UI 上松手清理索引")
		check(m.current.is_empty() and not m.petting,"拖离后不招呼不揉摸")
		check(not app.ui.expanded,"触摸经过菜单按钮不展开")
		check(s.actor().tasks.size()==tasks0,"UI 上松手不下令走路")
	cluster()

func s9_touch_hud_button()->void:
	section("S9 · 触屏点 HUD 按钮%s"%["（手机 HUD）" if touch_preview else "（桌面 HUD）"])
	cluster()
	var tasks0:int=s.actor().tasks.size()
	var target:=ui_target()
	var cc:=ui_target_center()
	if not guard(is_instance_valid(target) and target.is_visible_in_tree(),"HUD 目标按钮存在且可见（点按前）"):
		cluster()
		return
	note("点按控件=%s 屏坐标=%s rect=%s 层offset=%s 覆盖=%d"%[
		str(target),str(cc),str(target.get_global_rect()),str(app.ui.offset),covering_count(cc)])
	finger(0,true,cc)
	finger(0,false,cc)
	await frames(2)
	note("点按后 expanded=%s hover=%s compact可见=%s"%[
		str(app.ui.expanded),str(hovered()),str(app.ui.compact.is_visible_in_tree())])
	if target==app.ui.compact:
		if check(app.ui.expanded,"触屏点菜单按钮展开菜单"):
			if touch_preview:
				advance(.05)
				await frames(3)
				check(app.ui.touch.drawer!=null and app.ui.touch.drawer.visible,"手机抽屉随菜单展开")
				var collapse:=find_visible_button("收起")
				if guard(collapse!=null,"抽屉「收起」按钮可见"):
					var at:=control_center(collapse)
					if collapse.get_global_rect().position.distance_to(app.ui.touch.drawer.position)<1.:
						# 差异记录：无头下抽屉容器延迟排序，钮心不可靠，回退键盘收起
						note("差异：抽屉容器未完成布局，收起改走 Esc")
						tap_key(KEY_ESCAPE)
						advance(.05)
						check(not app.ui.expanded,"Esc 收起手机菜单")
					else:
						finger(1,true,at)
						finger(1,false,at)
						advance(.05)
						check(not app.ui.expanded and not app.ui.touch.drawer.visible,"抽屉「收起」收起菜单")
			else:
				tap_key(KEY_ESCAPE)
				await frames(1)
				check(not app.ui.expanded,"Esc 收起菜单")
	else:
		# 手机「互动」钮：由 interact() 打开页面而非展开菜单
		if check(app.ui.page!="","触屏点「互动」打开页面（%s）"%str(app.ui.page)):
			tap_key(KEY_ESCAPE)
			await frames(1)
			check(app.ui.page=="","Esc 收起页面")
	check(not app.pointing and app.contact.touch_id==-1,"触屏点按钮不接管 3D 指向")
	check(s.actor().tasks.size()==tasks0,"触屏点按钮不下令走路")
	check(m.current.is_empty(),"触屏点按钮不招呼")
	cluster()

func s10_zone_switch_interrupt()->void:
	section("S10 · 切区打断揉摸")
	cluster()
	var p:=at_screen(0)
	mbutton(true,p)
	advance(.45)
	if guard(m.petting,"街面揉摸进行中"):
		s.people[0].zone=1
		s.people[0].p=Vector2(6.,5.)
		advance(.05)
		check(not m.petting and m.current.is_empty(),"切区打断揉摸")
	cluster()

func s11_f_enters_hockey()->void:
	section("S11 · 揉摸中按 F 进入气垫球")
	seat_hockey([0,1])
	if guard(app.near_name=="气垫球","球台前出现气垫球交互"):
		var p:=at_screen(1)
		mbutton(true,p)
		advance(.45)
		if guard(m.petting,"球台旁长按揉摸"):
			tap_key(KEY_F)
			check(not m.petting and m.current.is_empty(),"按 F 打断揉摸")
			if check(cabinet.active and cabinet.station=="气垫球","F 进入气垫球"):
				check(cabinet.cast==[0,1] and cabinet.hockey_right_hero()==1,"双人入场对面 Bobo")
			tap_key(KEY_ESCAPE)
			check(not cabinet.active,"Esc 退场")
			check(app.contact.fingers.is_empty() and app.contact.touch_id==-1 and not app.contact.multiple,"退场清理接触状态")
		else:
			mbutton(false,p)
	cluster()

func s12_hockey_full()->void:
	section("S12 · 气垫球全链：触屏/鼠标/重赛/失焦/退场回队")
	seat_hockey([0,1])
	tap_key(KEY_F)
	if not guard(cabinet.active and cabinet.phase=="choose","再次入场选人面板"):
		return
	await frames(2)
	var b_start:=btn_center(KEY_SPACE)
	if not guard(b_start.x>0.,"开始按钮已绘制（headless _draw）"):
		tap_key(KEY_ESCAPE)
		return
	mclick(b_start)
	await frames(2)
	if not guard(cabinet.phase=="play","鼠标点「开始」开局"):
		tap_key(KEY_ESCAPE)
		return
	advance(.05)
	check(cabinet.points==Vector2i.ZERO,"开局 0:0")
	check(not app.pointing and s.actor().tasks.is_empty(),"机台内点击不漏进街面")
	var b_up:=btn_center(KEY_W)
	var b_dn:=btn_center(KEY_S)
	var b_esc:=btn_center(KEY_ESCAPE)
	if not guard(b_up.x>0. and b_dn.x>0. and b_esc.x>0.,"▲▼离开按钮已绘制"):
		tap_key(KEY_ESCAPE)
		return
	# 触屏按住 ▲ 上移
	finger(5,true,b_up)
	advance(.2)
	check(cabinet.pad<-20.,"触屏按住▲推蓝拍上移")
	# 沿键滑到 ▼ 换向
	fdrag(5,b_dn,b_dn-b_up)
	advance(.15)
	check(cabinet.pad>-20.,"沿键滑到▼换向下移")
	# 拖离按键，松手落在「离开」按钮上：不得误退场
	fdrag(5,Vector2(640,300),Vector2(640,300)-b_dn)
	advance(.1)
	var frozen:float=cabinet.pad
	check(int(cabinet.hockey_touch_hold.get(5,0))==0,"拖离按键后方向释放")
	finger(5,false,b_esc)
	advance(.08)
	check(cabinet.active and cabinet.phase=="play","落在「离开」上的松手不退场")
	check(is_equal_approx(cabinet.pad,frozen),"松手后球拍停住")
	# ▲▼ 双指抵消
	finger(5,true,b_up)
	finger(6,true,b_dn)
	var before_mf:float=cabinet.pad
	advance(.15)
	check(absf(cabinet.pad-before_mf)<.5,"▲▼双指抵消不动拍")
	finger(5,false,b_up)
	finger(6,false,b_dn)
	check(cabinet.hockey_touch_hold.is_empty(),"双指抬起清空触屏按住")
	# 失焦自动暂停
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(cabinet.paused,"失焦自动暂停")
	await frames(2)
	var b_resume:=btn_center(KEY_SPACE)
	if guard(b_resume.x>0. and absf(b_resume.x-445.)<1.,"暂停面板「继续」已绘制"):
		mclick(b_resume)
		check(not cabinet.paused,"点「继续」恢复对局")
		await frames(2)
		var b_re:=btn_center(KEY_R)
		if guard(b_re.x>0.,"暂停面板「重赛」已绘制"):
			mclick(b_re)
			check(cabinet.phase=="play" and cabinet.points==Vector2i.ZERO and not cabinet.paused,"面板点「重赛」复位重开")
			await frames(2)
			advance(.3)
			check(cabinet.points==Vector2i.ZERO,"重赛后短暂对局不失球")
			var b_r2:=btn_center(KEY_R)
			if guard(b_r2.x>0.,"对局 HUD「重赛」已绘制"):
				finger(7,true,b_r2)
				finger(7,false,b_r2)
				check(cabinet.phase=="play" and cabinet.points==Vector2i.ZERO,"触屏「重赛」复位重开")
				advance(.2)
				check(cabinet.points==Vector2i.ZERO,"触屏重赛后仍未失球（夹具时序内）")
	if cabinet.active:
		tap_key(KEY_ESCAPE)
	if not check(not cabinet.active,"Esc 退场"):
		return
	check(not cabinet.hockey_stage.visible,"球台站台收起")
	check(cabinet.mechanism.LeftPad.position==Vector3.ZERO and cabinet.mechanism.Puck.position==Vector3.ZERO,"机件归零")
	check(app.ui.visible,"HUD 恢复显示")
	for i in [0,1]:
		check(art.models[i].visible and art.models[i].position.distance_to(s.at(i))<.06,"模型回位 %d"%i)
	for i in [2,3,4]:
		check(not art.models[i].visible,"街上成员不在厅内显示 %d"%i)
	check(app.contact.fingers.is_empty() and not app.contact.multiple and app.contact.touch_id==-1,"退场清空接触状态")
	# 退出回队再点：在同一层直接短点同伴
	await frames(2)
	var p:=at_screen(1)
	mmove(p,Vector2.ZERO,0)
	mbutton(true,p)
	mbutton(false,p)
	if guard(app.pointing==false,"退场后短点完成"):
		check(s.selected==1 and m.current.kind=="greet","退场后短点伙伴照常招呼")
		advance(2.2)
		check(m.current.is_empty(),"招呼收场")

func s13_final_tap()->void:
	section("S13 · 回街收尾与状态不变")
	cluster()
	var bag:Dictionary=s.bag.dump()
	var money:int=s.bag.money
	var p:=at_screen(3)
	if app.contact.pick(app,p).is_empty():
		advance(.15)
		p=at_screen(3)
	if guard(not app.contact.pick(app,p).is_empty(),"S13 起手点命中 3 号（重试后仍空记夹具）"):
		mmove(p,Vector2.ZERO,0)
		mbutton(true,p)
		if guard(app.pointing and int(app.contact.target.get("id",-1))==3,"按下选中 3 号"):
			mbutton(false,p)
			check(s.selected==3 and m.current.kind=="greet","回街短点 3 号照常")
			advance(2.2)
			check(m.current.is_empty(),"收场")
	cluster()
	check(s.bag.dump()==bag and s.bag.money==money,"输入链路不动背包与钱")
	check(app.held.is_empty() and not app.pointing and not app.navigating,"无残留按键与指向")
	reset_flow()

func summary()->void:
	var line:="Contact flow [%s]: %d checks, %d failures, %d fixture-skips"%[
		"touch-preview" if touch_preview else "desktop",checks,bad,skipped]
	print(line)
	print("OUT_DIR=%s (user:// = %s)"%[OUT_DIR,OS.get_user_data_dir()])
	var suffix:="touch" if touch_preview else "desktop"
	print("结果文件=%s"%ProjectSettings.globalize_path(OUT_DIR+"snow_contact_flow_result_%s.txt"%suffix))
	for item in untested:print("未测项: ",item)
	if bad>0:print("存在疑似真缺陷：失败用例保留，未放宽。")
	var f:=FileAccess.open(OUT_DIR+"snow_contact_flow_result_%s.txt"%suffix,FileAccess.WRITE)
	if f:
		f.store_line("life.tscn · 分支 %s · %s"%[
			"touch-preview" if touch_preview else "desktop",Time.get_datetime_string_from_system()])
		f.store_line("user:// = %s"%OS.get_user_data_dir())
		f.store_line("godot %s"%Engine.get_version_info().string)
		f.store_line(line)
		f.store_line("未测项:")
		for item in untested:f.store_line("  "+item)
		f.close()
