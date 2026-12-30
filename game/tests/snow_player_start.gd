extends SceneTree
## 正式首启报名卡集成回归 · snow_player_start（GLM 独立单）
## 主测 game/snow_street/player_card.gd + welcome.gd 在真实 life.tscn 首启链路里的行为。
## 新设计（标题层先行）：首启与已登记回访都先进独立标题层 title.active，此时 welcome.active=false、
## tale.guiding()=false，开局剧情冻结、时钟不走、输入不穿透；title.panel.start（Button）点下才进原流程——
## 首次弹登记，已有偏好不再弹卡。有自动档时要再确认一次才能重开，继续按钮恢复保存进度。
## 其余断言：首启默认未勾、换一个、输入/非法/重复 Enter、按键遮断与开局剧情、未同意或无地址不联网、
## 再次设置与取消、勾选后离线不传、撤回、二次进入与读档无关、详情页与横屏窄屏布局、Esc/取消策略。
## 与 snow_share_choice.gd（数据层字段与持久化）互补，不重复其断言；该文件由主会话维护，本单不改。
## 门禁：仅 --headless --audio-driver Dummy，且 user:// 落在工程 game/builds/verify/evening23/ 隔离 APPDATA。
## 全程不监听端口、不创建 HTTPRequest、不调用 send_now()/tick()，绝不联网、不接触真实账号；
## 回环地址仅按 playtest.gd 的隔离注入约定拼字符串（OS.has_feature("editor") + evening23 目录），断网环境同样可跑。
## 运行（仓库根 PowerShell，后台静音，APPDATA 与日志全隔离，本单使用独立目录 title-check）：
##   $work="$PWD\game\builds\verify\evening23\title-check"
##   New-Item -ItemType Directory -Force "$work\appdata","$work\logs" | Out-Null
##   $env:APPDATA="$work\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\logs\snow_player_start.log" --script res://tests/snow_player_start.gd

const PT:=preload("res://snow_street/playtest.gd")
const Checkpoint:=preload("res://snow_street/winter_checkpoint.gd")
const LIFE:="res://snow_street/life.tscn"
const LOOPBACK_PORT:=48210
const LOOPBACK_URL:="http://127.0.0.1:%d/v1/playtest"%LOOPBACK_PORT
const ID16:="bbbbbbbbbbbbbbbb"
const SAVE_PATH:="user://winter_life_1.cfg" ## life.gd 的 SAVE 默认档位：标题层「继续」的可见与恢复依据，全程留在隔离 APPDATA。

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
	# 封面在 _ready 时已经选好槽。正式链路从显示到读写都用同一个隔离槽。
	slot=SAVE_PATH
	for p:String in [slot,PT.PLAYER,PT.METRICS,PT.STOPPED]+Array(Checkpoint.paths_for(slot)):
		if FileAccess.file_exists(p):
			printerr("ABORT: 请使用空的 evening23 隔离目录，已有原件保留。")
			quit(2)
			return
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
	if not check(is_instance_valid(c) and c.is_visible_in_tree(),"鼠标落点对应现有可见控件"):return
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


func journal_entry()->Button:
	## 时光页身份入口。长 ID 的按钮文本改为「玩家 ID」，完整 ID 与状态仍必须在 tooltip。
	var identity:String=app.stats.local_id if app.stats.local_id!="" else "玩家 ID"
	var title:String="玩家 ID" if identity.length()>(7 if app.ui.phone else 9) else identity
	var b:=btn(app.ui,title)
	var expected:String=identity+"　·　"+app.stats.status()
	if b==null or b.tooltip_text!=expected:return null
	return b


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


func title_layer():
	## 新设计的独立标题层实例；未实现或未激活时为 null（按约定不做旧链路兼容，缺了就如实报失败）。
	if app==null or not is_instance_valid(app) or not ("title" in app):
		return null
	var t=app.title
	if t==null or not ("active" in t) or not t.active:
		return null
	return t


func title_start()->Button:
	## 标题层「开始」按钮（title.panel.start），点下进入原流程。
	var t=title_layer()
	if t==null or not ("panel" in t) or t.panel==null or not ("start" in t.panel):
		return null
	var b:Variant=t.panel.start
	return b if b is Button else null


func title_resume()->Button:
	## 标题层「继续」按钮（title.panel.resume），仅有存档才显示。
	var t=title_layer()
	if t==null or not ("panel" in t) or t.panel==null or not ("resume" in t.panel):
		return null
	var b:Variant=t.panel.resume
	return b if b is Button else null


func press_start()->void:
	## 点真实按钮，防止按钮信号可用、位置却跑到画面外。
	var b:=title_start()
	if b==null:
		return
	await uclick(b)
	await frames(2)


func saved_files()->Dictionary:
	var result:={}
	for p:String in [slot]+Array(Checkpoint.paths_for(slot)):
		if FileAccess.file_exists(p):result[p]=FileAccess.get_sha256(p)
	return result


func keep_autos(stage:String)->bool:
	# 主动分出「只有手动档」的子例，保留本组自己生成的自动档副本，避免坏手动档回退到健康自动档。
	for p:String in Checkpoint.paths_for(slot):
		if not FileAccess.file_exists(p):continue
		var kept:=p+"."+stage+".bak"
		var digest:=FileAccess.get_sha256(p)
		if not check(not FileAccess.file_exists(kept) and DirAccess.rename_absolute(
				ProjectSettings.globalize_path(p),ProjectSettings.globalize_path(kept))==OK
				and FileAccess.get_sha256(kept)==digest,stage+" 原样保留本组自动档"):return false
	return true


func submit_enter()->void:
	# 聚焦输入框后按真实回车提交；卡片已关时为空操作。
	var c=card()
	if c==null:return
	c.edit.grab_focus()
	await frames(1)
	tap(KEY_ENTER)
	await frames(2)


func wipe()->void:
	for p in [PT.PLAYER,PT.METRICS,PT.STOPPED,PT.PLAYER+".new",PT.METRICS+".new",SAVE_PATH]:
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
	check(app.user_save==slot and app.autosave.slot==slot,"标题、手动存档与自动档绑定同一隔离槽")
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


func check_registration_frame(c)->void:
	var vp:=root.get_visible_rect()
	var paper:Control=c._paper
	var bounds:Rect2=paper.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,paper.size)
	var cam:Camera3D=app.camera
	var inset:=vp.grow(-3.)
	for i in 5:
		var actor:Node3D=app.art.models[i]
		var head:=actor.global_position+Vector3.UP*(.28 if i==4 else .73)
		var pt:=cam.unproject_position(head)
		var visible:=actor.is_visible_in_tree() and not cam.is_position_behind(head)
		check(visible and inset.has_point(pt) and pt.x>bounds.end.x+2., "登记卡旁能看见角色 %d 的脸，画幅 %s" % [i,str(vp.size)], "投影 %s，纸张 %s"%[pt,bounds])

func run()->void:
	wipe()
	section("A1 · 正式首启先进标题层，点开始弹报名卡，默认未勾选")
	await boot()
	if not check(title_layer()!=null,"首启先进独立标题层（title.active）"):
		untested.append("新标题层未实现或未激活（title.active=false）：首启链路进不去，全单中止待实现就绪后实测")
		print("ABORT: 标题层未就绪（app.title 未实现或 active=false），按约定交付待实测")
		await shutdown()
		bail()
		return
	check(app.welcome.active==false,"标题层期间报名卡未弹出（welcome.active=false）")
	check(app.tale.guiding()==false,"标题层期间开局剧情未接管（tale.guiding()=false）")
	check(app.stats.ask and not app.stats.allowed and app.stats.local_id=="" and app.stats.endpoint=="","标题层期间统计：待询问、未同意、无 ID、无地址")
	check(not FileAccess.file_exists(PT.PLAYER),"进标题层前未写偏好")
	check(app.stats.request==null and app.find_children("*","HTTPRequest",true,false).is_empty(),"标题层无网络对象")
	check(title_resume()==null or not title_resume().is_visible_in_tree(),"无存档时标题层不显示继续按钮")
	if not check(title_start()!=null and title_start().is_visible_in_tree(),"标题层提供可见的开始按钮（start 为 Button）"):
		untested.append("标题层开始按钮缺失：原报名卡链路进不去，全单中止")
		print("ABORT: title.panel.start 缺失或不可见，按约定交付待实测")
		await shutdown()
		bail()
		return
	var first_rect:Rect2=title_start().get_global_rect()
	var exit_rect:Rect2=app.title.panel.quit_button.get_global_rect()
	check(first_rect.position.x>8. and first_rect.position.y>100. and first_rect.size.x>=140. and first_rect.size.y>=38.,"无存档时开始按钮有独立一行")
	check(first_rect.end.y<exit_rect.position.y and root.get_visible_rect().encloses(exit_rect),"开始和退出不重叠且在屏幕内")
	check(not app.eve.active and not app.eve.capturing,"封面没有启动合影演出")
	# 标题页检查：不进剧情、时间不走、输入不穿透。
	var title_line:int=app.sim.days.tale.line
	var title_timer:float=app.tale.timer
	var title_minutes:float=app.sim.minutes
	for code in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_M,KEY_J,KEY_B,KEY_H,KEY_P,KEY_F,KEY_C,KEY_V,KEY_1,KEY_3]:
		tap(code)
	check(app.held.is_empty() and app.ui.page=="","标题页按键不穿透（不入 held、不换页）")
	check(app.welcome.active==false,"标题页按键不弹报名卡")
	for i in 3:app._process(0.08)
	check(app.sim.days.tale.line==title_line and app.tale.timer==title_timer,"标题页开局剧情冻结（不翻行不走计时）")
	check(app.sim.minutes==title_minutes,"标题页游戏时钟不走")
	check(app.tale.guiding()==false,"手动推进后剧情仍未接管")
	check(not metrics_exist(),"标题页无统计落盘")
	# 点「开始」进入原流程：首启弹登记卡。
	await press_start()
	var c=card()
	if not check(c!=null,"点开始后首启弹出报名卡（welcome.active）"):
		await shutdown()
		bail()
		return
	check(app.welcome.first,"首启标记 first=true")
	check(not app.welcome.first_view.is_empty(),"首启记录进屋后的镜头")
	check_registration_frame(c)
	root.content_scale_size=Vector2i(854,480)
	await frames(4)
	check_registration_frame(c)
	root.content_scale_size=Vector2i(1280,800)
	await frames(4)
	check_registration_frame(c)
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
	check(app.welcome.first_view.is_empty(),"进屋时释放登记页镜头")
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
	var entry:=journal_entry()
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

	section("A12 · 二次进入先回标题层，确认重开后进主线，选择持久")
	await shutdown()
	await boot()
	check(not app.welcome.active,"二次正式启动不再弹卡")
	check(prefs_text()==prefs2 and app.stats.owner==null,"封面保留原偏好，不启动统计会话")
	check(not FileAccess.file_exists(PT.STOPPED),"二次进入无残留停用守卫")
	check(not metrics_exist() and app.stats.request==null,"二次进入无统计无网络")
	if not check(title_layer()!=null,"回访先进独立标题层（title.active）"):
		untested.append("A12 回访标题层未激活，点开始分支跳过")
	elif not check(title_start()!=null and title_start().is_visible_in_tree(),"回访标题层提供可见开始按钮（start 为 Button）"):
		untested.append("A12 开始按钮缺失，点开始分支跳过")
	else:
		check(app.tale.guiding()==false,"回访标题层期间开局剧情未接管")
		check(title_resume()!=null and title_resume().is_visible_in_tree(),"有存档时标题层显示继续按钮（resume 为 Button）")
		check(title_resume().get_global_rect().end.y<title_start().get_global_rect().position.y,"继续和重新开始各有一行")
		check(title_resume().has_focus(),"有存档时聚焦继续上次")
		var previous:=saved_files()
		check(app.autosave.has_auto() and previous.has(slot),"第一次离开时手动和自动档都在")
		await press_start()
		check(title_layer()!=null and app.title.confirming_restart and title_start().text=="确定重新开始"
				and title_resume().has_focus(),"第一下只询问，焦点退回继续按钮")
		check(saved_files()==previous and prefs_text()==prefs2 and not app.tale.guiding()
				and not app.welcome.active and app.stats.owner==null,"未确认时不动存档和偏好，不提前登记或开场")
		await press_start()
		check(title_layer()==null,"点开始后标题层退场")
		check(not app.welcome.active,"已有偏好点开始直接开始主线，不弹报名卡")
		check(app.stats.local_id=="bobo_02" and not app.stats.allowed and not app.stats.ask,"ID 与撤回选择持久")
		check(app.tale.guiding(),"主线接管（tale.guiding()）")
		check(app.ui.visible==true,"点开始后主界面可见")
		check(app.sim.days.tale.key=="paper","回访直接进入主线章节")
	app.ui.show_page("时光")
	await frames(1)
	entry=journal_entry()
	if not check(entry!=null,"时光入口显示已保存 ID"):
		await shutdown()
		bail()
		return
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

	section("A12b · 标题层继续按钮：仅有存档才显示，点下恢复保存进度")
	await boot()
	if not check(title_layer()!=null,"恢复存档前进独立标题层（title.active）"):
		untested.append("A12b 回访标题层未激活，继续按钮分支未测")
	elif not check(title_start()!=null and title_start().is_visible_in_tree(),"A12b 标题层开始按钮可见"):
		untested.append("A12b 开始按钮缺失，继续按钮分支未测")
	elif not check(title_resume()!=null and title_resume().is_visible_in_tree(),"有存档时标题层显示继续按钮（resume 为 Button）"):
		untested.append("A12b 继续按钮缺失或不可见（槽位存档存在=%s）"%str(FileAccess.file_exists(slot)))
	else:
		await uclick(title_resume())
		await frames(2)
		check(title_layer()==null,"点继续后标题层退场")
		check(not app.welcome.active,"继续恢复不弹报名卡")
		check(app.ui.notice_text=="已继续上次的生活进度","继续恢复存档（读档反馈文案）")
		check(app.tale.st.away and not app.tale.guiding(),"先逛逛存档读回仍是自由活动")
		check(app.stats.local_id=="bobo_02" and not app.stats.allowed and not app.stats.ask,"恢复后 ID 与撤回选择不变")
	check(not metrics_exist() and app.stats.request==null,"继续分支无统计无网络")
	await shutdown()

	section("A12c · 剧情中途和损坏的存档")
	if not keep_autos("manual"):
		bail()
		return
	await boot()
	if check(title_start()!=null,"能从封面开始一段新故事"):
		title_start().grab_focus()
		tap(KEY_ENTER)
		await frames(2)
		check(title_layer()==null and app.tale.guiding(),"回车只进入主线")
		check(app.tale.action=="hello","回车没有穿透到故事的第一个回应")
		check(app.sim.save_at(slot),"写入主线中的独立测试存档")
	await shutdown()
	await boot()
	if check(title_resume()!=null and title_resume().is_visible_in_tree(),"继续可见"):
		await uclick(title_resume())
		await frames(2)
		check(app.tale.guiding() and app.tale.st.key=="paper","剧情中的存档恢复后主线接管")
		check(app.ui.visible and not app.eve.active and not app.welcome.active,"首页不残留合影演出或登记卡")
	await shutdown()
	if not keep_autos("corrupt"):
		bail()
		return
	await boot()
	if check(title_resume()!=null,"坏档仍能看到继续入口"):
		var damaged:=FileAccess.open(slot,FileAccess.WRITE)
		damaged.store_string("[life]\nversion=99\n")
		damaged.close()
		var digest:=FileAccess.get_sha256(slot)
		await uclick(title_resume())
		await frames(2)
		check(title_layer()!=null and not app.tale.guiding(),"坏档留在封面")
		check(title_layer()!=null and not app.title.panel.warning.text.is_empty(),"有明确读档反馈")
		check(digest==FileAccess.get_sha256(slot),"未改动损坏的原档")
		await press_start()
		check(title_layer()!=null and not app.tale.guiding() and digest==FileAccess.get_sha256(slot),
				"封面打开后档案被外部改写，不能把变动当成已确认")
		await shutdown()
		await boot()
		await press_start()
		check(app.tale.guiding() and digest==FileAccess.get_sha256(slot),"开始新故事不会覆盖损坏的档")
	await shutdown()

	section("A12d · 真实触屏路径")
	if not keep_autos("touch"):
		bail()
		return
	await boot()
	if check(title_start()!=null,"封面触摸入口可用"):
		var touch_at:Vector2=title_start().get_global_transform_with_canvas()*(title_start().size*.5)
		for down in [true,false]:
			var drag:=InputEventScreenTouch.new()
			drag.index=0
			drag.pressed=down
			drag.position=touch_at if down else Vector2(3.,3.)
			root.push_input(drag,true)
		check(title_layer()!=null,"从按钮滑到空白处松开，不误入故事")
		for down in [true,false]:
			var touch:=InputEventScreenTouch.new()
			touch.index=0
			touch.position=touch_at
			touch.pressed=down
			root.push_input(touch,true)
			await frames(2)
			if down:check(title_layer()!=null,"触摸按下未松开前保留封面")
		check(title_layer()==null and app.tale.guiding() and app.tale.action=="hello","触屏松开进入，不穿透到回应")
	await shutdown()

	section("B1 · 隔离回环注入：在线卡片与同意（断网环境，仅拼地址不发送）")
	if not OS.has_feature("editor"):
		untested.append("回环注入分支需 editor 特性，本进程 OS.has_feature(\"editor\")=false，在线卡片未测")
	else:
		if not keep_autos("offline"):
			bail()
			return
		wipe()
		await boot()
		if not check(title_layer()!=null,"注入前首启先进标题层（title.active）"):
			untested.append("B1 注入前标题层未激活")
		check(app.welcome.active==false,"注入前标题层不弹报名卡")
		await press_start()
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
	var entry:=journal_entry()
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
	var f:=FileAccess.open("user://snow_player_start_result.txt",FileAccess.WRITE)
	if f:
		f.store_line("%s · %s"%[Time.get_datetime_string_from_system(),line])
		f.store_line("user:// = %s"%OS.get_user_data_dir())
		f.store_line("槽位 = %s（已删）"%slot)
		for item in untested:
			f.store_line("UNTESTED "+item)
		f.close()
