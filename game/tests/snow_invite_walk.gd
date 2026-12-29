extends SceneTree
## GLM-5.3 Flash 独立 QA：接约赴约全链路回归，补 snow_afterword.gd 没有的情况。
## 覆盖：接约后途中按 J 推迟、推迟后重接与现场重玩、途中切人、途中改玩别的、
## 原队友行程不受牵连、忙时重接被拦、开局前后强行退出、途中与局中存读档、萝卜币总账不凭空发放。
##
## 已知缺陷（留给修复成员的失败原例，当前构建必红两条、退出码 1）：
##   1) afterword.gd:106-111 postpone() 不清 walking/destinations —— 推迟后 a.walking 原样保留。
##   2) afterword.gd:172-176 step() 自动进机台/厨房前不复核 purse.quest==id —— 推迟后到家仍自动开机台。
##   修在 postpone（清 walking）即可让两条全绿；若只在 step() 复核 quest，第 1) 条仍红，需两处一起处理。
## 基础用例（木勺三段、逐张翻页、正常赴约三连、领回信、背包上限）由 snow_afterword.gd 覆盖，此处不重复。
##
## 运行（APPDATA 与日志隔离在 game/builds/verify/evening23/snow-returnaudit23/，后台静音、无前台窗口）：
##   $work="$PWD\game\builds\verify\evening23\snow-returnaudit23"
##   New-Item -ItemType Directory -Force "$work\appdata","$work\logs" | Out-Null
##   $env:APPDATA="$work\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/snow_invite_walk.gd *> "$work\logs\invite_walk.log"
##   "EXIT=$LASTEXITCODE"
var g
var sim
var a
var p
var checks:=0
var failed:=0
const TEAMS:=[[4],[0,2],[1],[3]]

func balance_is(gain:int)->bool:
	var expected:int=sim.bag.INITIAL_MONEY+gain
	return sim.bag.money==expected and p.coins==expected

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify" in OS.get_user_data_dir().replace("\\","/"):
		printerr("ABORT: 请在后台隔离环境运行（--headless --audio-driver Dummy，APPDATA 指向 game/builds/verify/ 下的目录），当前 user:// = ",OS.get_user_data_dir())
		quit(2)
		return
	print("INVITE_WALK user:// = ",OS.get_user_data_dir())
	run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		print("FAIL ",what,"  ",sim.message)
		failed+=1

func push(text:String)->bool:
	for b in g.ui.content.find_children("*","Button",true,false):
		if b.visible and not b.disabled and text in b.text:
			b.pressed.emit()
			return true
	print("没有「",text,"」  ",g.ui.page,"/",g.ui.section_name)
	return false

## 输入走真实的 _unhandled_input：J 开手帐、Esc 合页、数字切人。
func tap(keycode:int)->void:
	if keycode==KEY_ESCAPE:check(g.ui.page!="","Esc 只在页面打开时按")
	var key:=InputEventKey.new()
	key.keycode=keycode
	key.pressed=true
	g._unhandled_input(key)
	g.held.clear()

func drive(frames:int)->void:
	for i in frames:g._process(.08)

func nobody_busy()->bool:
	for person in sim.people:
		if not person.tasks.is_empty() or person.busy!="" or person.stair>=0.:return false
	return true

## 安静期回归：驱动到全员歇下来并连续 calm 帧不做事；期间谁开了机台/厨房/试衣都算失守。
func wait_calm(max_frames:=3600,calm:=20)->bool:
	var still:=0
	for i in max_frames:
		g._process(.08)
		if g.arcade.active or a.echo.active or g.fitting.active:return false
		still=still+1 if nobody_busy() else 0
		if still>=calm:return true
	return false

func wait_open(max_frames:=3600)->bool:
	for i in max_frames:
		g._process(.08)
		if g.arcade.active or a.echo.active:return true
	return false

func card_title()->String:
	for l in g.ui.content.find_children("*","Label",true,false):
		if l.text in a.TITLE:return l.text
	return ""

func nav_card(title:String)->void:
	for i in 4:
		if card_title()==title:return
		if not push("上一张"):push("下一张")
		g.ui.render()
	check(card_title()==title,"手帐翻到「"+title+"」")

func book()->void:
	g.ui.open_mail("心愿")
	g.ui.render()
	check(g.ui.page=="手帐" and g.ui.section_name=="约好了","手帐打开在约好了")

func run()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://verify_invite_walk_%s.cfg"%Time.get_ticks_usec()
	sim=g.sim
	a=g.after
	p=a.purse
	g.tale.begin()
	g.tale.reset()
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=727.
	for i in 5:
		sim.clear(i)
		sim.people[i].p=g.tale.Routes.foot(sim,"walk",i)
		sim.people[i].zone=0
	sim.teams=TEAMS.duplicate(true)
	g.tale.complete()
	g._update_view()
	g.ui.render()
	await process_frame
	check(p.unlocked and balance_is(0) and p.quest==-1 and not p.ready and p.cleared==0 and p.owned==0,"散场后保留本金，不凭空发币")
	check(sim.teams==TEAMS,"开局分队保持原样")

	print("PHASE A  途中按 J 推迟（失败原例）")
	book()
	check(card_title()==a.TITLE[3],"未接约时先翻开木勺卡")
	nav_card(a.TITLE[0])
	check(push("约好啦，去找蜂蜜熊"),"接下蜂蜜熊的约")
	check(p.quest==0 and not p.ready and balance_is(0),"只接一条，不动账本")
	check(a.walking==0 and sim.selected==a.PARTY[0][0],"按便条由领队出发")
	check(sim.teams==TEAMS,"赴约不合并分队")
	check(sim.people[0].tasks.is_empty() and sim.people[1].tasks.is_empty() and sim.people[3].tasks.is_empty(),"没被约的伙伴保持原安排")
	drive(20)
	check(a.walking==0 and not sim.people[4].tasks.is_empty() and not sim.people[2].tasks.is_empty(),"两位正在途中")
	tap(KEY_J)
	check(g.ui.page=="手帐" and g.ui.section_name=="约好了","途中按 J 打开手帐的约好了")
	check(push("先放回去"),"途中可先把便条放回去")
	check(p.quest==-1 and not p.ready and balance_is(0),"推迟只放便条，不动萝卜币")
	check(a.walking==-1,"推迟后立即取消赴约行程（根因 afterword.gd:106-111 postpone 未清 walking）")
	check(card_title()==a.TITLE[1],"推迟后翻到下一张卡")
	tap(KEY_ESCAPE)
	check(g.ui.page=="","合上手帐")
	var fired:bool=not wait_calm()
	check(not fired,"推迟后走完全程也不得自动开机台（根因 afterword.gd:172-176 step 不复核 quest）")
	check(nobody_busy(),"推迟后全员各自安顿")
	if g.arcade.active:
		g.arcade.leave()
		print("已退出误开的机台，继续回归")
	check(p.quest==-1 and balance_is(0) and sim.teams==TEAMS,"推迟不扣币、不改分队")

	print("PHASE B  推迟后重接：现场重玩与开局前离开")
	book()
	nav_card(a.TITLE[0])
	check(push("约好啦，去找蜂蜜熊"),"推迟后可重新接约")
	check(p.quest==0 and a.walking==0,"重接仍只此一条，重新出发")
	check(wait_open(),"重接后走到机台开局")
	check(g.arcade.station=="抓娃娃" and g.arcade.machine_id==1,"站到蜂蜜熊机台前")
	g.arcade.leave()
	check(not g.arcade.active and g.ui.visible,"开局前可离开")
	check(p.quest==0 and not p.ready and balance_is(0),"没开局就不发币，便条保留")
	book()
	check(card_title()==a.TITLE[0],"保留的便条还在手帐")
	check(push("先放回去"),"没玩的约可再推迟")
	check(p.quest==-1 and a.walking==-1,"再次推迟生效")
	tap(KEY_ESCAPE)

	print("PHASE D  气垫球：途中切人、改玩别的、指名同伴、输赢都算")
	book()
	nav_card(a.TITLE[1])
	check(push("约好啦，去打气垫球"),"接下气垫球的约")
	check(p.quest==1 and a.walking==1 and sim.selected==0,"气垫球按便条由 Nobi 领队出发")
	check(sim.teams==TEAMS,"赴约不合并分队")
	drive(15)
	tap(KEY_3)
	check(sim.selected==2,"按 3 切到 Bibi")
	drive(3)
	check(a.walking==-1,"切人后不再自动开局")
	check(p.quest==1,"切人不放掉便条")
	tap(KEY_1)
	check(sim.selected==0,"切回 Nobi")
	check(wait_calm(),"切人后两位仍赴约，但现场不擅自开局")
	check(sim.people[1].zone==4,"被约的同伴走到气垫球桌")
	check(not g.arcade.active and balance_is(0) and sim.teams==TEAMS,"切人回归：账本与分队原样")
	# 改玩别的：先把领队点地去别处（与 direct() 同一引擎入口），走离球桌再接约制造在途状态。
	var rink:Vector2=Vector2(sim.Plan.PLACES[a.SPOT[1]][1],sim.Plan.PLACES[a.SPOT[1]][2])
	sim.order(4,Vector2(-49,-54),"路标")
	for i in 300:
		drive(1)
		if sim.people[0].tasks.is_empty():break
	check(sim.people[0].tasks.is_empty() and sim.people[0].p.distance_to(rink)>2.2,"领队改玩别的，走离气垫球桌")
	book()
	check(push("去打气垫球"),"领队走开后点便条仍可赴约")
	check(a.walking==1,"重新出发")
	# 手动推进的模拟帧不会播放 SceneTree 中的手帐退场动画。
	check(g.ui.panel.visible and not g.ground_enabled(),"手帐退场期间不接收移动")
	await create_timer(.25).timeout
	check(not g.ui.panel.visible and g.ground_enabled(),"手帐收起后恢复移动")
	drive(3)
	check(a.walking==1 and not sim.people[0].tasks.is_empty(),"Nobi 仍在途中")
	g.held[KEY_W]=true
	drive(3)
	g.held.clear()
	check(a.walking==-1,"途中自己走开，赴约即取消")
	check(sim.people[0].tasks.is_empty(),"领队改玩别的")
	check(sim.people[1].zone==4 and p.quest==1,"同伴留在桌边等候，便条未动")
	check(wait_calm(),"等再久也不擅自开局")
	book()
	check(push("去打气垫球"),"同伴到齐后再赴约")
	check(wait_open() and g.arcade.station=="气垫球","现场重玩气垫球")
	check(g.arcade.mode==1 and g.arcade.cast[g.arcade.partner]==1,"指名同伴同队对局")
	g.arcade.start()
	check(g.arcade.phase=="play","等到实际开局")
	g.arcade.finish(0,"输球也记一局")
	check(p.ready and balance_is(0),"输赢都算达成待交，输局不发币")
	g.arcade.finish(0,"重复回调")
	check(balance_is(0) and p.ready,"重复结算不补发")
	g.arcade.leave()
	book()
	check(push("把便条"),"贴便条领回信")
	check(balance_is(8) and p.quest==-1 and p.cleared==2,"只领一回 +8 枚")
	check(not p.accept(1),"领过的约不能再接")
	check(p.claim()==0,"重复交付被拒")
	tap(KEY_ESCAPE)
	check(sim.teams==TEAMS,"领奖不改分队")

	print("PHASE E  双鼓舞台：忙时重接被拦、到齐合奏")
	book()
	nav_card(a.TITLE[2])
	check(push("约好啦，去合奏一首"),"接下双鼓的约")
	check(p.quest==2 and a.walking==2 and sim.selected==3,"双鼓按便条由 Banban 领队出发")
	check(sim.teams==TEAMS,"赴约不合并分队")
	drive(12)
	tap(KEY_J)
	check(g.ui.page=="手帐","途中再开手帐")
	check(push("去合奏一首"),"正在赴约时再点一次")
	check("还在忙" in sim.message,"伙伴忙碌时被拦下")
	check(p.quest==2 and a.walking==2,"被拦不改现有行程与便条")
	tap(KEY_ESCAPE)
	check(g.ui.page=="","合上手帐继续赴约")
	check(wait_open() and g.arcade.station=="双鼓舞台","到齐后进入双鼓舞台")
	check(g.arcade.mode==1 and g.arcade.cast[g.arcade.partner]==4,"指名 Yesbi 同奏")
	g.arcade.leave()
	check(p.quest==2 and not p.ready and balance_is(8),"没演奏不发币，便条保留")
	book()
	check(push("先放回去"),"收尾先放回双鼓便条")
	check(p.quest==-1,"收尾放回生效")
	tap(KEY_ESCAPE)

	print("PHASE G  存读救回与机台前后强行退出")
	book()
	nav_card(a.TITLE[0])
	check(push("约好啦，去找蜂蜜熊"),"再接蜂蜜熊的约")
	check(a.walking==0,"出发")
	drive(15)
	check(a.walking==0,"仍在途中")
	check(sim.save_at(g.user_save),"途中存档")
	g.load_game()
	p=a.purse
	check(p.quest==0 and balance_is(8) and p.cleared==2,"读回便条与账本")
	check(a.walking==-1,"读档后不再自动赴约")
	check(g.ui.page=="" and sim.teams==TEAMS,"读档回到街面，分队原样")
	check(wait_calm(),"读档救回：走完剩余的路也不开机台")
	check(not g.arcade.active and p.quest==0,"读档后便条仍在")
	book()
	check(push("去找蜂蜜熊"),"读档后可继续赴约")
	check(wait_open() and g.arcade.station=="抓娃娃" and g.arcade.machine_id==1,"回到蜂蜜熊机台")
	g.arcade.start()
	drive(2)
	check(g.arcade.phase=="play","机台实际开局")
	check(sim.save_at(g.user_save),"局中存档")
	g.load_game()
	p=a.purse
	check(not g.arcade.active,"读档退出机台")
	check(p.quest==0 and balance_is(8) and not p.ready,"局中离开不发币、不放便条")
	book()
	check(push("去找蜂蜜熊"),"读档后再赴约")
	check(wait_open() and g.arcade.machine_id==1,"再回机台")
	g.arcade.start()
	g.arcade.leave()
	check(not g.arcade.active and balance_is(8) and p.quest==0,"开局即退也不发币")
	book()
	check(push("先放回去"),"收尾放回最后一条便条")
	check(p.quest==-1,"全部便条已放回")
	tap(KEY_ESCAPE)
	check(balance_is(8) and p.cleared==2 and p.quest==-1 and not p.ready and p.owned==0,"本金之外只多一次交付的奖励")
	check(sim.teams==TEAMS,"全部分队保持原样")
	check(not g.arcade.active and not a.echo.active and not g.fitting.active,"没有残留的玩法界面")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.user_save))
	g.queue_free()
	await process_frame
	await process_frame
	print("INVITE_WALK ",checks," checks ",failed," failures")
	quit(1 if failed else 0)
