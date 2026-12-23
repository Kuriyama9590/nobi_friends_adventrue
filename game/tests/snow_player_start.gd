extends SceneTree
## 正式首启报名卡集成回归 · snow_player_start（GLM 独立单）
## 主测 game/snow_street/player_card.gd + welcome.gd 在真实 life.tscn 首启链路里的行为：
## 首启默认未勾、换一个、输入/非法/重复 Enter、按键遮断与开局剧情、未同意或无地址不联网、
## 再次设置与取消、勾选后离线不传、撤回、二次进入与读档无关、详情页与横屏窄屏布局、Esc/取消策略。
## 与 snow_share_choice.gd（数据层字段与持久化）互补，不重复其断言；该文件由主会话维护，本单不改。
## 门禁：仅 --headless --audio-driver Dummy，且 user:// 落在工程 game/builds/verify/evening23/ 隔离 APPDATA。
## 全程不监听端口、不创建 HTTPRequest、不调用 send_now()/tick()，绝不联网、不接触真实账号；
## 回环地址仅按 playtest.gd 的隔离注入约定拼字符串（OS.has_feature("editor") + evening23 目录），断网环境同样可跑。
## 运行（仓库根 PowerShell，后台静音，APPDATA 与日志全隔离）：
##   $work="$PWD\game\builds\verify\evening23\snow-card24-check"
##   New-Item -ItemType Directory -Force "$work\appdata","$work\logs" | Out-Null
##   $env:APPDATA="$work\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\logs\snow_player_start.log" --script res://tests/snow_player_start.gd

const PT:=preload("res://snow_street/playtest.gd")
const LIFE:="res://snow_street/life.tscn"
const LOOPBACK_PORT:=48210
const LOOPBACK_URL:="http://127.0.0.1:%d/v1/playtest"%LOOPBACK_PORT
const ID16:="bbbbbbbbbbbbbbbb"

var checks:=0
var bad:=0
var app=null
var slot:=""
var untested:Array[String]=[]


func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	var ud:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()
	if base.ends_with("/"):base=base.substr(0,base.length()-1)
	if not ud.begins_with(base+"/") or not ud.contains("evening23/"):
		printerr("ABORT: user:// 未落在 game/builds/verify/evening23/ 隔离目录，拒绝运行：",OS.get_user_data_dir())
		quit(2)
		return
	slot="user://snow_player_start_slot_%d.cfg"%OS.get_process_id()
	print("隔离 user:// = ",ud)
	print("环境: godot=",Engine.get_version_info().string," editor=",OS.has_feature("editor")," pid=",OS.get_process_id()," slot=",slot)
	run.call_deferred()


func check(ok:bool,label:String,detail:="")->bool:
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",label,"" if detail=="" else "  实际: "+detail)
	return ok


func section(title:String)->void:
	print("── ",title)


func frames(n:int)->void:
	for i in n:await process_frame


func key(code:Key,down:bool,ctrl:=false)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	e.ctrl_pressed=ctrl
	root.push_input(e,true)


func tap(code:Key,ctrl:=false)->void:
	key(code,true,ctrl)
	key(code,false,ctrl)


func type_char(ch:String)->void:
	# 仅设 unicode、不带 keycode（仓库既有真实打字模式，见 tests/preview.gd）。
	var e:=InputEventKey.new()
	e.unicode=ch.unicode_at(0)
	e.pressed=true
	root.push_input(e,true)
	e.pressed=false
	root.push_input(e,true)


func uclick(c:Control)->void:
	# 真实鼠标路径：按下与抬起是不同事件，都走 viewport.push_input。
	var at:Vector2=c.get_global_transform_with_canvas()*(c.size*.5)
	var mv:=InputEventMouseMotion.new()
	mv.position=at
	mv.global_position=at
	root.push_input(mv,true)
	var dn:=InputEventMouseButton.new()
	dn.button_index=MOUSE_BUTTON_LEFT
	dn.pressed=true
	dn.position=at
	dn.global_position=at
	dn.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(dn,true)
	var up:=InputEventMouseButton.new()
	up.button_index=MOUSE_BUTTON_LEFT
	up.pressed=false
	up.position=at
	up.global_position=at
	root.push_input(up,true)
	await frames(2)


func btn(parent:Node,text:String)->Button:
	for b in parent.find_children("*","Button",true,false):
		if b is Button and not b.is_queued_for_deletion() and b.is_visible_in_tree() and b.text==text:
			return b
	return null


func btn_any(parent:Node,fragment:String)->Button:
	for b in parent.find_children("*","Button",true,false):
		if b is Button and not b.is_queued_for_deletion() and b.is_visible_in_tree() and b.text.contains(fragment):
			return b
	return null


func lbl(parent:Node,fragment:String)->Label:
	for l in parent.find_children("*","Label",true,false):
		if l is Label and not l.is_queued_for_deletion() and l.is_visible_in_tree() and l.text.contains(fragment):
			return l
	return null


func card():
	## 当前活动报名卡面板（player_card 实例），无卡时为 null。
	if app==null or not is_instance_valid(app) or not ("welcome" in app):
		return null
	if not app.welcome.active:
		return null
	return app.welcome.panel


func submit_enter()->void:
	# 聚焦输入框后按真实回车提交；卡片已关时为空操作。
	var c=card()
	if c==null:return
	c.edit.grab_focus()
	await frames(1)
	tap(KEY_ENTER)
	await frames(2)


func wipe()->void:
	for p in [PT.PLAYER,PT.METRICS,PT.STOPPED,PT.PLAYER+".new",PT.METRICS+".new"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func prefs_text()->String:
	return FileAccess.get_file_as_string(PT.PLAYER) if FileAccess.file_exists(PT.PLAYER) else ""


func boot()->void:
	# 走引擎换场景链路：与真实首启一致（引擎在入树前就设好 current_scene，
	# life._ready 里 regular_start 为真，tale.begin 与 welcome.setup 按正式顺序执行）。
	var err:Error=change_scene_to_packed(load(LIFE))
	if err!=OK:
		printerr("ABORT: change_scene_to_packed 失败：",str(err))
		quit(3)
		return
	for i in 8:
		await process_frame
		if current_scene!=null:break
	if current_scene==null:
		printerr("ABORT: 换场景后没有 current_scene")
		quit(3)
		return
	app=current_scene
	app.set_process(false)
	app.user_save=slot
	app.ui.motion_off=true
	app.art.moments.delay=9999.
	app.tick(0.)
	app._update_view()
	app.ui.render()
	await frames(2)


func shutdown()->void:
	if app==null:return
	app.queue_free()
	await frames(3)
	current_scene=null
	app=null


func bail()->void:
	print("Snow player start: ",checks," checks, ",bad," failed（中途放弃）")
	quit(1)


func run()->void:
	wipe()
	section("A1 · 正式首启弹出报名卡，默认未勾选")
	await boot()
	var c=card()
	if not check(c!=null,"首启自动弹出报名卡（welcome.active）"):
		await shutdown()
		bail()
		return
	check(app.welcome.first,"首启标记 first=true")
	check(app.stats.ask and not app.stats.allowed and app.stats.local_id=="" and app.stats.endpoint=="","首启统计：待询问、未同意、无 ID、无地址")
	check(PT.valid_name(c.edit.text),"预填建议 ID 合法："+c.edit.text)
	check(not c.opt.button_pressed,"勾选框默认未勾选")
	check(not c.opt.disabled and c.opt.text=="我愿意上传游玩数据","勾选框可用且文案未变")
	check(c.enter.text=="进屋吧" and lbl(c,"冬日报名卡")!=null,"首启按钮与标签文案")
	check(not c.cancel.is_visible_in_tree(),"首启不显示取消按钮（无原选择可保留）")
	check(lbl(c,"当前是离线试玩")!=null,"无地址时明示离线不上传")
	check(lbl(c,"保留 30 天")==null,"离线态不显示联网保留说明")
	check(c.warning.text=="","初始无警告")
	check(app.ui.visible==false and app.welcome.saved_ui==true,"弹卡期间主界面隐藏并记录原状态")
	check(app.stats.request==null and app.find_children("*","HTTPRequest",true,false).is_empty(),"弹卡无网络对象")

	section("A2 · 弹卡期间按键遮断，开局剧情冻结")
	var shown_id:String=c.edit.text
	var story_line:int=app.sim.days.tale.line
	var story_timer:float=app.tale.timer
	var minutes:float=app.sim.minutes
	for code in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_M,KEY_J,KEY_B,KEY_H,KEY_P,KEY_F,KEY_C,KEY_V,KEY_1,KEY_3]:
		tap(code)
	check(app.held.is_empty(),"走动与界面按键不入 held")
	check(card()!=null and card().edit.text==shown_id,"按键未漏进输入框")
	tap(KEY_S,true)
	check(app.held.is_empty() and not app.confirming_save() and app.save_prompt==null,"弹卡期间 Ctrl+S 不触发存档确认")
	tap(KEY_ESCAPE)
	check(card()!=null,"首启 Esc 不关闭报名卡（保留原选择策略）")
	check(app.ui.visible==false,"Esc 之后主界面仍隐藏")
	for i in 3:app._process(0.08)
	check(app.sim.days.tale.line==story_line and app.tale.timer==story_timer,"卡片期间开局剧情冻结（不翻行不走计时）")
	check(app.sim.minutes==minutes,"卡片期间游戏时钟不走")
	check(app.held.is_empty() and not metrics_exist(),"遮断期间无按键无统计落盘")

	section("A3 · 换一个随机昵称")
	var id1:String=card().edit.text
	await uclick(card().dice)
	var id2:String=card().edit.text
	check(id2!=id1 and PT.valid_name(id2),"换一个给出不同合法昵称："+id2)
	await uclick(card().dice)
	var id3:String=card().edit.text
	check(id3!=id2 and PT.valid_name(id3),"再换仍不同且合法："+id3)
	check(card().warning.text=="","换一个会清空警告")

	section("A4 · 非法输入回车被拦下")
	await uclick(card().edit)
	if not check(card()!=null and card().edit.has_focus(),"点击输入框获得焦点"):
		bail()
		return
	card().edit.select_all()
	type_char("A")
	await frames(1)
	if not check(card()!=null and card().edit.text=="A","真实键入替换选中内容（建议 ID 被换掉，实际「%s」）"%[card().edit.text if card()!=null else "卡已关"]):
		bail()
		return
	await submit_enter()
	if not check(card()!=null and "2 到 16" in card().warning.text,"单字回车被拦下并提示"):
		bail()
		return
	if not check(not FileAccess.file_exists(PT.PLAYER),"非法提交不写偏好"):
		bail()
		return
	card().edit.text="a b"
	await submit_enter()
	if not check(card()!=null and "2 到 16" in card().warning.text,"带空格 ID 被拦下"):
		bail()
		return
	card().edit.text="😊"
	await submit_enter()
	if not check(card()!=null and "2 到 16" in card().warning.text,"表情 ID 被拦下"):
		bail()
		return
	await submit_enter()
	if not check(card()!=null and "2 到 16" in card().warning.text,"同一非法内容重复回车仍被拦下"):
		bail()
		return
	check(not FileAccess.file_exists(PT.PLAYER) and not metrics_exist(),"非法阶段无任何落盘")
	check(app.stats.request==null,"非法路径无网络对象")

	section("A5 · 输入 16 字上限并成功进屋")
	card().edit.select_all()
	for i in 20:type_char("b")
	await frames(1)
	if not check(card()!=null and card().edit.text.length()==16,"输入框截到 max_length=16（实际 %d）"%[card().edit.text.length() if card()!=null else -1]):
		bail()
		return
	await submit_enter()
	if not check(card()==null and not app.welcome.active,"提交成功关闭报名卡"):
		bail()
		return
	check(app.stats.local_id==ID16,"16 字 ID 已保存")
	check(not app.stats.allowed and not app.stats.ask,"未勾选保存为不同意，且不再询问")
	var prefs1:String=prefs_text()

	section("A6 · 进屋后开局剧情继续，重复回车不再提交")
	tap(KEY_ENTER)
	await frames(2)
	check(app.stats.local_id==ID16 and prefs_text()==prefs1,"卡片关闭后重复回车是空操作（ID 与偏好不变）")
	check(app.ui.visible==true,"关闭卡片恢复主界面")
	check(app.welcome.panel==null,"面板已释放")
	check(app.sim.days.tale.key=="paper" and app.tale.talking,"开局剧情处于第一章且正在说话")
	check(app.tale.paper.is_visible_in_tree(),"剧情信纸可见")
	var t0:float=app.tale.timer
	for i in 3:app._process(0.08)
	check(app.tale.timer<t0 or app.sim.days.tale.line>0,"剧情随时间推进（计时 %.2f→%.2f）"%[t0,app.tale.timer])
	check(not metrics_exist() and app.stats.summary.is_empty(),"不同意时无统计累计")
	var f:=ConfigFile.new()
	check(f.load(PT.PLAYER)==OK and f.get_value("player","id","")==ID16 and f.get_value("player","share",null)==false,"偏好记录 ID 与不同意")
	check(f.get_value("player","notice",0)==1 and f.get_value("player","receiver","")=="","偏好记录通知版本与空接收地址")
	check(not app.stats.enabled() and app.stats.status()=="未开启上传","不同意状态文案")
	check(app.stats.request==null and app.find_children("*","HTTPRequest",true,false).is_empty(),"首启全流程零网络对象")

	section("A7 · 时光入口再次设置：Esc 与取消都保留原选择")
	app.ui.show_page("时光")
	await frames(1)
	var entry:=btn_any(app.ui,ID16)
	if not check(entry!=null,"时光页出现「玩家 ID · 状态」入口"):
		await shutdown()
		bail()
		return
	await uclick(entry)
	c=card()
	check(c!=null,"时光入口弹出修改名片")
	check(lbl(c,"修改名片")!=null and c.enter.text=="保存","修改模式文案（标签/保存）")
	check(c.cancel.is_visible_in_tree(),"修改模式显示取消按钮")
	check(c.edit.text==ID16 and not c.opt.button_pressed,"修改名片如实回显当前 ID 与未同意")
	tap(KEY_ESCAPE)
	await frames(2)
	check(card()==null,"修改名片 Esc 关闭")
	check(prefs_text()==prefs1,"Esc 取消不改偏好")
	check(app.ui.visible and app.ui.page=="时光","关闭后回到时光页")
	await reopen_journal_entry()
	c=card()
	if check(c!=null,"可再次打开修改名片"):
		await uclick(c.cancel)
		check(card()==null and prefs_text()==prefs1,"取消按钮同样不改偏好")
		check(app.ui.visible==true,"取消后恢复主界面")

	section("A8 · 修改 ID 并保存")
	await reopen_journal_entry()
	c=card()
	if not check(c!=null,"第三次打开修改名片"):
		await shutdown()
		bail()
		return
	c.edit.text="bobo_02"
	await uclick(c.enter)
	check(card()==null,"保存关闭名片")
	check(app.stats.local_id=="bobo_02","新 ID 生效")
	f=ConfigFile.new()
	check(f.load(PT.PLAYER)==OK and f.get_value("player","id","")=="bobo_02","偏好写入新 ID")

	section("A9 · 勾选同意（离线）：只存偏好，不联网不建统计")
	await reopen_journal_entry()
	c=card()
	if not check(c!=null,"同意前打开修改名片"):
		await shutdown()
		bail()
		return
	check(not c.opt.button_pressed,"回显仍为未勾")
	await uclick(c.opt)
	check(c.opt.button_pressed,"点击勾选框可以勾上")
	await uclick(c.enter)
	check(card()==null,"同意保存关闭名片")
	check(not app.stats.enabled(),"离线勾选不启用统计（无地址永不启用）")
	check(app.stats.status()=="离线，未上传","状态文案明示离线未上传")
	check(not metrics_exist(),"离线勾选不建统计文件")
	check(app.stats.request==null and app.find_children("*","HTTPRequest",true,false).is_empty(),"同意也不创建网络对象")
	f=ConfigFile.new()
	check(f.load(PT.PLAYER)==OK and f.get_value("player","share",null)==true and f.get_value("player","receiver","")=="","偏好记录同意且接收地址为空")

	section("A10 · 撤回：取消勾选保存即停用（含非法输入回退旧 ID）")
	await reopen_journal_entry()
	c=card()
	if not check(c!=null,"撤回前打开修改名片"):
		await shutdown()
		bail()
		return
	check(c.opt.button_pressed,"撤回前如实回显已同意")
	await uclick(c.opt)
	check(not c.opt.button_pressed,"点击取消勾选")
	c.edit.text="a b"
	await uclick(c.enter)
	check(card()==null,"撤回保存关闭名片（非法输入回退为已存 ID，不弹警告）")
	check(app.stats.local_id=="bobo_02","非法输入回退旧 ID，未误存「a b」")
	check(not app.stats.allowed and not app.stats.enabled(),"撤回后关闭同意与统计")
	check(not FileAccess.file_exists(PT.STOPPED),"撤回成功路径清理停用守卫（仅在写入中断时才留存）")
	check(not metrics_exist(),"撤回后无统计文件")
	f=ConfigFile.new()
	check(f.load(PT.PLAYER)==OK and f.get_value("player","share",null)==false and f.get_value("player","receiver","")=="","撤回清空接收地址与同意")
	check(app.stats.request==null,"撤回全程无网络对象")

	section("A11 · 存档与读档不触碰 ID 与分享选择")
	app.ui.show_page("")
	await frames(1)
	var prefs2:String=prefs_text()
	app.save_game()
	await frames(2)
	check(not app.confirming_save() and FileAccess.file_exists(slot),"首次存档一步写入临时槽位")
	check(app.ui.notice_text=="进度已保存到本机","保存反馈文案")
	app.save_game()
	await frames(1)
	check(not app.confirming_save(),"已存未外改再存不弹确认")
	app.load_game()
	await frames(2)
	check(app.ui.notice_text=="已继续上次的生活进度","读档反馈文案")
	check(app.stats.local_id=="bobo_02" and not app.stats.allowed and not app.stats.ask,"读档后 ID 与撤回选择不变")
	check(prefs_text()==prefs2,"读档不改写偏好文件")
	check(not app.welcome.active,"读档不弹报名卡")
	var save_text:String=FileAccess.get_file_as_string(slot)
	check(not save_text.contains("bobo_02") and not save_text.contains("winter_player") and not save_text.contains("playtest"),"游戏存档不含报名数据")
	check(app.stats.request==null,"存读档无网络对象")

	section("A12 · 二次进入不弹卡，选择持久")
	await shutdown()
	await boot()
	check(not app.welcome.active,"二次正式启动不再弹卡")
	check(app.stats.local_id=="bobo_02" and not app.stats.allowed and not app.stats.ask,"ID 与撤回选择持久")
	check(not FileAccess.file_exists(PT.STOPPED),"二次进入无残留停用守卫")
	check(not metrics_exist() and app.stats.request==null,"二次进入无统计无网络")
	app.ui.show_page("时光")
	await frames(1)
	entry=btn_any(app.ui,"bobo_02")
	check(entry!=null,"时光入口显示已保存 ID")
	await uclick(entry)
	c=card()
	check(c!=null and c.edit.text=="bobo_02" and not c.opt.button_pressed,"再次设置入口预填正确")
	tap(KEY_ESCAPE)
	await frames(2)
	check(card()==null,"Esc 收起二次名片")
	check(prefs_text()==prefs2,"二次入口 Esc 不改偏好")

	section("A13 · 数据说明详情页换页")
	await reopen_journal_entry()
	c=card()
	if not check(c!=null,"详情页检查前打开名片"):
		await shutdown()
		bail()
		return
	var ib:=btn(c,"i")
	if check(ib!=null,"右上角 i 按钮在"):
		await uclick(ib)
		check(lbl(c,"会传什么，不传什么")!=null,"详情页标题出现")
		check(not c.edit.is_visible_in_tree() and not c.opt.is_visible_in_tree() and not c.enter.is_visible_in_tree(),"详情页隐藏主表单")
		check(lbl(c,"不传你取的「玩家 ID」")!=null,"详情页声明不传玩家 ID")
		var back:=btn(c,"返回")
		if check(back!=null,"详情页有返回按钮"):
			await uclick(back)
			check(lbl(c,"会传什么，不传什么")==null and c.edit.is_visible_in_tree(),"返回主表单")

	section("A14 · 常规与横屏窄屏布局")
	var vs:Vector2=root.get_visible_rect().size
	check(vs==Vector2(1280,800),"默认视口 1280×800（实测 %s）"%str(vs))
	var paper:Control=c._paper
	var local:=Rect2(Vector2.ZERO,paper.size)
	var paper_canvas:Rect2=paper.get_global_transform_with_canvas()*local
	check(root.get_visible_rect().encloses(paper_canvas.grow(14.0)),"卡片连同标签胶带落在视口内")
	var bad_ctl:=""
	for n:Control in [c.edit,c.dice,c.opt,c.enter,c.cancel]:
		# 控件 rect 是纸面局部坐标；出屏判定换算到画布坐标。
		var in_paper:bool=local.encloses(Rect2(n.position,n.size))
		var on_screen:bool=root.get_visible_rect().encloses(n.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,n.size))
		if not (in_paper and on_screen and n.is_visible_in_tree()):
			bad_ctl+="  %s local=%s in_paper=%s on_screen=%s vis=%s"%[n.name,str(n.position),str(in_paper),str(on_screen),str(n.is_visible_in_tree())]
	check(bad_ctl=="","常规布局关键控件可见、落在纸面内且不出屏（paper=%s%s）"%[str(paper_canvas),bad_ctl])
	check(absf(c.dice.position.x-(c.edit.position.x+c.edit.size.x+10.0))<1.6,"常规布局：换一个紧邻输入框右侧")
	check(c.cancel.position.x+c.cancel.size.x<=c.enter.position.x+0.5,"取消在保存左侧不重叠")
	check(lbl(c,"2–16 字")==null and lbl(c,"只留本机 · 不用真名")!=null,"常规布局用长格式提示")
	root.content_scale_size=Vector2i(854,480)
	await frames(3)
	var narrow:Vector2=root.get_visible_rect().size
	if narrow!=Vector2(854,480):
		untested.append("横屏窄屏布局不可模拟：headless 下 content_scale_size 未改变可见矩形（实测 %s）"%str(narrow))
	else:
		c=card()
		paper=c._paper
		local=Rect2(Vector2.ZERO,paper.size)
		paper_canvas=paper.get_global_transform_with_canvas()*local
		check(root.get_visible_rect().encloses(paper_canvas.grow(12.0)),"窄屏卡片仍完整落在视口内")
		bad_ctl=""
		for n:Control in [c.edit,c.dice,c.opt,c.enter,c.cancel]:
			var in_paper:bool=local.encloses(Rect2(n.position,n.size))
			var on_screen:bool=root.get_visible_rect().encloses(n.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,n.size))
			if not (in_paper and on_screen and n.is_visible_in_tree()):
				bad_ctl+="  %s local=%s in_paper=%s on_screen=%s vis=%s"%[n.name,str(n.position),str(in_paper),str(on_screen),str(n.is_visible_in_tree())]
		check(bad_ctl=="","窄屏关键控件可见、落在纸面内且不出屏（paper=%s%s）"%[str(paper_canvas),bad_ctl])
		check(absf(c.dice.position.x-(c.edit.position.x+c.edit.size.x+8.0))<1.6,"窄屏双栏：换一个仍紧邻输入框")
		check(lbl(c,"2–16 字")!=null,"窄屏切换为短格式提示")
		check(c.opt.position.y<c.enter.position.y,"窄屏勾选在保存按钮上方")
	root.content_scale_size=Vector2i(1280,800)
	await frames(3)
	check(root.get_visible_rect().size==Vector2(1280,800),"恢复默认视口")
	c=card()
	var hint_bad:=""
	if c!=null:
		if lbl(c,"2–16 字")!=null:hint_bad+=" 仍显示短提示"
		if lbl(c,"只留本机 · 不用真名")==null:hint_bad+=" 缺长版 id 提示（id 提示文案=%s）"%_hint_text(c)
	check(hint_bad=="","恢复常规布局%s"%hint_bad)
	tap(KEY_ESCAPE)
	await frames(2)
	check(card()==null,"布局检查后收卡")
	app.ui.show_page("")
	await frames(1)
	await shutdown()

	section("B1 · 隔离回环注入：在线卡片与同意（断网环境，仅拼地址不发送）")
	if not OS.has_feature("editor"):
		untested.append("回环注入分支需 editor 特性，本进程 OS.has_feature(\"editor\")=false，在线卡片未测")
	else:
		wipe()
		await boot()
		c=card()
		if check(c!=null,"注入前首启仍弹卡"):
			check(lbl(c,"当前是离线试玩")!=null,"注入前仍按离线明示")
			c.edit.text="online_01"
			await uclick(c.enter)
			check(card()==null and app.stats.local_id=="online_01","注入前先按离线保存 ID")
		check(PT.local_test(LOOPBACK_PORT)==LOOPBACK_URL,"回环地址构造符合 playtest 约定")
		app.stats.setup(app,LOOPBACK_PORT)
		if app.stats.endpoint!=LOOPBACK_URL:
			untested.append("回环注入未生效（editor=%s），在线分支未测"%str(OS.has_feature("editor")))
		else:
			check(app.stats.local_id=="online_01" and not app.stats.allowed,"注入重载后保留离线保存的 ID 与不同意")
			app.welcome.open()
			await frames(1)
			c=card()
			if check(c!=null,"在线态可打开名片"):
				check(lbl(c,"保留 30 天")!=null,"有地址时明示保留期")
				check(lbl(c,"当前是离线试玩")==null,"在线态不再显示离线文案")
				check(not c.opt.button_pressed,"在线同意同样默认未勾选")
				await uclick(c.opt)
				await uclick(c.enter)
				check(card()==null,"同意保存关闭名片")
				check(app.stats.enabled(),"同意后统计启用（仅本地累计）")
				check(app.stats.summary.opens==1,"本地开幕计数 1")
				check(app.stats.summary.step==1,"进屋即记第一章进度")
				check(app.stats.request==null and app.find_children("*","HTTPRequest",true,false).is_empty(),"同意也不创建任何网络对象")
				f=ConfigFile.new()
				check(f.load(PT.PLAYER)==OK and f.get_value("player","receiver","")==LOOPBACK_URL,"偏好绑定回环接收地址")
				var grant:String=f.get_value("player","grant","")
				check(PT.valid_code(grant),"授权编号为合法 32 位十六进制")

			section("B2 · 失焦本地保存与撤回清理")
			app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			await frames(1)
			check(FileAccess.file_exists(PT.METRICS),"失焦触发本地统计保存")
			check(app.stats.summary.seq==1,"本地序号 1")
			var mtext:=FileAccess.get_file_as_string(PT.METRICS)
			check(not mtext.contains("online_01"),"统计文件不含玩家 ID")
			check(app.stats.request==null,"本地保存不产生网络")
			app.welcome.open()
			await frames(1)
			c=card()
			if check(c!=null,"撤回前可再开名片"):
				check(c.opt.button_pressed,"撤回前如实回显已同意")
				await uclick(c.opt)
				check(not c.opt.button_pressed,"点击取消勾选")
				await uclick(c.enter)
				check(card()==null,"撤回保存关闭名片")
			check(not FileAccess.file_exists(PT.METRICS),"撤回即删本地统计")
			check(not FileAccess.file_exists(PT.STOPPED),"撤回成功路径清理停用守卫")
			check(not app.stats.enabled() and app.stats.status()=="未开启上传","撤回后统计关闭")
			f=ConfigFile.new()
			check(f.load(PT.PLAYER)==OK and f.get_value("player","share",null)==false and f.get_value("player","receiver","")=="" and f.get_value("player","grant","")=="","撤回清空接收地址与授权编号")
			check(app.stats.request==null,"撤回全程无网络")
			await shutdown()
			check(not FileAccess.file_exists(PT.METRICS),"退出后统计保持已删")

	section("Z · 全局收尾")
	check(PT.SERVICE=="","正式 SERVICE 常量仍为空（本构建不联网）")
	check(PT.PATH=="/v1/playtest","接收路径未变")
	check(PT.VERSION==1 and PT.BUILD=="winter1","版本与构建标记未变")
	if FileAccess.file_exists(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
	summary()
	quit(1 if bad else 0)


func reopen_journal_entry()->void:
	## 从时光页再次打开「玩家 ID」入口（真实按钮路径）。
	if card()!=null:
		tap(KEY_ESCAPE)
		await frames(2)
	if app.ui.page!="时光":
		app.ui.show_page("时光")
		await frames(1)
	var entry:=btn_any(app.ui,app.stats.local_id if app.stats.local_id!="" else "玩家 ID")
	if entry!=null:
		await uclick(entry)
	await frames(1)


func metrics_exist()->bool:
	return FileAccess.file_exists(PT.METRICS)


func _hint_text(c)->String:
	## 诊断用：把卡片上可见的格式提示拼出来。
	var out:=""
	for l in c.find_children("*","Label",true,false):
		if l is Label and l.is_visible_in_tree() and l.text.begins_with("2–16"):
			out+=l.text+";"
		if l is Label and l.is_visible_in_tree() and l.text.begins_with("只留本机"):
			out+=l.text+";"
	return out


func summary()->void:
	var line:="Snow player start: %d checks, %d failures"%[checks,bad]
	print(line)
	for item in untested:
		print("UNTESTED ",item)
	if bad>0:
		print("存在疑似真缺陷：失败用例保留，未放宽。")
		print("疑似缺陷 · player_card.gd _layout_regular：窄屏→常规切换后 _id_hint 仍是窄屏文案「只留本机」，未还原「只留本机 · 不用真名」；复现见 A14 末段（854×480 再还原 1280×800）。生产桌面 stretch=canvas_items+keep 视口固定，两布局不会同会话切换，影响有限，请主会话复核。")
	var f:=FileAccess.open("user://snow_player_start_result.txt",FileAccess.WRITE)
	if f:
		f.store_line("%s · %s"%[Time.get_datetime_string_from_system(),line])
		f.store_line("user:// = %s"%OS.get_user_data_dir())
		f.store_line("槽位 = %s（已删）"%slot)
		for item in untested:
			f.store_line("UNTESTED "+item)
		if bad>0:
			f.store_line("疑似缺陷 · player_card.gd _layout_regular：窄屏→常规切换后 _id_hint 未还原长版文案「只留本机 · 不用真名」（A14 末段复现）。")
		f.close()
