extends SceneTree
## 《等我敲完呀》剧情引导独立验收（GLM，只测不改产品）。参考 snow_tale_run.gd 的隔离入口，
## 读 tale_guide / tale / tale_state / tale_script / tale_stage / tale_errands / tale_ribbon /
## eve_stage / eve_story / eve_input，全部用真实舞台和纸签，无头静音单进程。
## 覆盖本单七个测项：
##   1 主线全部非 end 页、每行对话都有目标文案；STEPS 步骤与 CUES 落点一一对应；
##   2 开场五只集中围桌同框，脸不被左上菜单、章节标签和字幕纸签遮住；
##   3 同一时刻只显示一个目标，「轮到你啦」「选一个」「手动阅读」角标按状态出现与隐藏；
##   4 打开菜单页时字幕隐藏、剧情挂起；合上菜单显示「继续」，先逛逛 / Esc 离开后能回来；
##   5 menu:6 铅笔尖与笔杆三点的屏幕命中（可点带内、命中判定通过、不压菜单与字幕），
##     点铅笔写下「再来一碗」，墨迹写满，目标随行数推进到「看看还缺哪些食材」；
##   6 触屏布局下目标标签、铅笔命中点不压菜单，rest 继续按钮避开触屏操作区；
##   7 围巾近景演出的 TOUCH/NEAR 目标提示、键盘选择生效，演完主线自动翻到 market。
## 运行（仓库根目录 PowerShell，后台无窗无声；APPDATA 与日志隔离在 guide25glm 内）：
##   New-Item -ItemType Directory -Force 'game\builds\verify\evening23\guide25glm\appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game\builds\verify\evening23\guide25glm\appdata').Path
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_tale_guide.gd `
##     --log-file (Join-Path (Resolve-Path 'game\builds\verify\evening23\guide25glm').Path 'run.log') `
##     -- --free-life --isolated
## 退出码：0 全部通过；1 有失败（产品问题如实报告，不放宽条件）；2 环境不合。
## 不改产品代码；不联网、不碰 Git；隔离存档只落在 builds/verify/evening23/guide25glm/ 内。

const LIFE:=preload("res://snow_street/life.tscn")
const Guide:=preload("res://snow_street/tale_guide.gd")

var game
var tale
var sim
var checks:=0
var faults:=0

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not "--free-life" in flags or not "--isolated" in flags \
			or not "guide25glm" in OS.get_user_data_dir():
		quit(2)
		return
	go.call_deferred()

func check(ok:bool,title:String)->void:
	checks+=1
	if ok:return
	faults+=1
	printerr("FAIL ",title)

func ui_render()->void:
	game._update_view()
	game.ui.render()

func enter(key:String,line:int,serve:=false)->void:
	## 跳到主线某一页某一行（对齐 snow_bear_pages 的进场方式），走真实 go_to 与纸签渲染。
	tale.reset()
	if serve:sim.done.tale_served=true
	for i in 5:sim.clear(i)
	sim.meeting=false
	sim.story=0.
	sim.done.erase("tale_cue")
	game.art.leave_table()
	game.last_zone=-1
	tale.st.key=key
	tale.st.line=line
	tale.st.away=false
	tale.go_to(true)
	tale.st.auto_read=false
	ui_render()

func click(at:Vector2,down:bool)->InputEventMouseButton:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.position=at
	return e

func blocks()->Array:
	## 与纸签同一套「禁入」矩形：左上菜单（按产品保证留 6px）、章节标签、字幕纸签。
	var out:Array=[tale.paper.MENU_RECT.grow(6.)]
	for r in [tale.paper._chapter_rect,tale.paper._card_rect]:
		if (r as Rect2).size.x>0.:out.append(r)
	return out

func covered(local:Vector2)->String:
	for b in blocks():
		if (b as Rect2).has_point(local):return str(b)
	return ""

func go()->void:
	game=LIFE.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	game.user_save="user://tale_guide_%d.cfg"%Time.get_ticks_usec()
	tale=game.tale
	sim=game.sim
	tale.begin()
	ui_render()
	print("SECTION 开场")
	opening()
	print("SECTION 步骤与角标")
	steps_badge()
	print("SECTION 全页引导清点")
	sweep()
	print("SECTION 铅笔命中与写下菜单")
	pencil()
	print("SECTION 菜单隐藏与离开继续")
	menu_resume()
	print("SECTION 触屏布局")
	touch_layout()
	print("SECTION 近景选择")
	episode_near()
	print("TALE_GUIDE ",checks," checks ",faults," failures")
	game.queue_free()
	await process_frame
	quit(1 if faults else 0)

func opening()->void:
	check(tale.st.key=="paper" and tale.st.line==0,"开场停在 paper:0")
	check(tale.action=="hello","开场等主人回应")
	check(tale.st.auto_read,"开场默认自动阅读")
	check(tale.paper.visible and tale.paper._mode=="talk","开场显示字幕纸签")
	check(tale.stage.current=="paper" and tale.stage.line==0,"开场舞台接入引导")
	var view:Vector2=root.get_visible_rect().size
	var off:Vector2=tale.paper.get_parent().offset
	var missed:=[]
	for i in 5:
		var m=game.art.models[i]
		check(m.visible,"开场五只都在围桌演出 %d"%i)
		var head:Vector3=m.position+Vector3.UP*(.64*game.art.RATIO[i])
		check(not game.camera.is_position_behind(head),"开场五只在镜头前 %d"%i)
		var at:Vector2=game.camera.unproject_position(head)
		check(at.x>=0. and at.y>=0. and at.x<view.x and at.y<view.y,"开场五只同框 %d %s"%[i,str(at)])
		var why:=covered(at-off)
		if why!="":missed.append("%d 被 %s 遮住"%[i,why])
	check(missed.is_empty(),"开场五只不被菜单字幕遮住 "+str(missed))
	check(tale.paper._chapter_label.visible and tale.paper._chapter_label.text=="和大家商量晚饭","开场单目标文案")
	check(tale.paper._chapter_rect.size.x>0.,"开场目标标签画出")
	check(tale.paper._date_label.visible and tale.paper._date_label.text=="12 月 24 日","开场日期角标")
	check(tale.paper._badge_label.visible and tale.paper._badge_label.text=="轮到你啦","开场「轮到你啦」角标")

func steps_badge()->void:
	enter("meal",8,true)
	check(tale.action=="bowl" and not tale.talking,"meal:8 等玩家分汤")
	check(tale.paper._chapter_label.text=="这碗汤怎么分","分汤步骤目标")
	check(tale.paper._badge_label.visible and tale.paper._badge_label.text=="选一个","分汤「选一个」角标")
	check(tale.paper._badge_rect.size.x>0.,"分汤角标画在标签里")
	check(Guide.objective(tale)=="这碗汤怎么分","STEPS 覆盖 meal:8 的进行中目标")

func sweep()->void:
	var order:Array=tale.st.ORDER
	var want:=[]
	for k in order:
		if k!="end":want.append(k)
	var extra:=Guide.GOALS.keys().filter(func(k):return not k in order)
	check(extra.is_empty(),"总目标表没有未知页 "+str(extra))
	var missing:=want.filter(func(k):return not Guide.GOALS.has(k))
	check(missing.is_empty(),"主线每页都有总目标 "+str(missing))
	tale.action=""
	tale.wait_for=""
	tale.moving=false
	var blank:=[]
	var lines:=0
	for k in want:
		var count:int=tale.Book.Pages[k].lines.size()
		for n in count:
			tale.st.key=k
			tale.st.line=n
			lines+=1
			if Guide.objective(tale)=="":blank.append("%s:%d"%[k,n])
	check(blank.is_empty(),"主线 %d 行都有引导 %s"%[lines,str(blank)])
	var step_bad:=[]
	for stamp:String in Guide.STEPS:
		var parts:=stamp.split(":")
		tale.st.key=parts[0]
		tale.st.line=parts[1].to_int()
		tale.action="probe"
		if Guide.objective(tale)!=Guide.STEPS[stamp]:step_bad.append(stamp)
		tale.action=""
	check(step_bad.is_empty(),"进行中的步骤显示对应进度 "+str(step_bad))
	tale.st.key="sewing"
	tale.st.line=6
	tale.action="fold"
	check("折" in Guide.objective(tale),"相册提示应与折页动作一致")
	tale.st.key="answer"
	tale.st.line=3
	tale.action="wait"
	check("Yesbi" in Guide.objective(tale),"第一轮应由 Yesbi 敲鼓")
	tale.wait_for="rhythm"
	check("Yesbi" in Guide.objective(tale),"等待节奏时仍由 Yesbi 敲鼓")
	tale.wait_for=""
	tale.action=""
	tale.st.key="walk"
	tale.st.line=0
	check("灶台" in Guide.objective(tale),"认桌后商量座位")
	tale.st.line=7
	check("点的菜" in Guide.objective(tale),"写单时不再找桌")
	tale.st.line=11
	tale.action="order"
	check("入座" in Guide.objective(tale),"确认点菜时提示入座")
	tale.wait_for="lunch"
	check(Guide.objective(tale)=="等大家坐好","扣款后不再催促入座")
	tale.wait_for=""
	tale.action=""
	var near_bad:=Guide.NEAR.keys().filter(func(k):return not tale.Book.EPISODES.has(k))
	check(near_bad.is_empty(),"近景总目标对应真实演出 "+str(near_bad))
	var touch_bad:=Guide.TOUCH.keys().filter(func(k):return not tale.Book.EPISODES.has(k.split("/")[0]))
	check(touch_bad.is_empty(),"近景分步提示对应真实演出 "+str(touch_bad))
	var cue_bad:=[]
	# CUES 允许停在末行之后再做（见 tale_script.gd 顶部说明），行号最大可等于行数。
	for stamp:String in tale.Book.CUES:
		var parts:=stamp.split(":")
		if not tale.Book.Pages.has(parts[0]) or parts[1].to_int()>tale.Book.Pages[parts[0]].lines.size():
			cue_bad.append(stamp)
	check(cue_bad.is_empty(),"进度提示都落在真实行上 "+str(cue_bad))
	var ch_bad:=[]
	for k in want:
		tale.st.key=k
		if tale.Book.chapter(tale.st)=="":ch_bad.append(k)
	check(ch_bad.is_empty(),"主线每页都有章节名 "+str(ch_bad))

func pencil()->void:
	enter("menu",6)
	check(tale.action=="write" and tale.current[0]==-1,"menu:6 等玩家点铅笔")
	check(tale.paper.primary.text=="写上「再来一碗」","主按钮提示写菜单")
	var pts:Array=tale.stage.targets
	check(pts.size()==4,"近景命中点=纸一张+铅笔三点，实得 %d"%pts.size())
	var view:Vector2=root.get_visible_rect().size
	var off:Vector2=tale.paper.get_parent().offset
	var menu:Rect2=tale.paper.MENU_RECT.grow(6.)
	var band:Rect2=Rect2(0,78,view.x,view.y*.78-78.)
	for j in range(1,4):
		var w:Vector3=pts[j]
		check(not game.camera.is_position_behind(w),"铅笔命中点在镜头前 %d"%j)
		var at:Vector2=game.camera.unproject_position(w)
		check(band.has_point(at),"铅笔命中点在可点带内 %d %s"%[j,str(at)])
		check(tale.stage.hit(at,tale),"铅笔尖和笔杆屏幕命中 %d"%j)
		check(not menu.has_point(at-off),"铅笔命中点不压菜单 %d"%j)
		check(not (tale.paper._card_rect.size.x>0. and tale.paper._card_rect.has_point(at-off)),"铅笔命中点不被字幕盖住 %d"%j)
	check(not tale.stage.hit(Vector2(60,40),tale),"点菜单区域不会误写")
	var tip:Vector2=game.camera.unproject_position(pts[1])
	tale.point(click(tip,true))
	tale.point(click(tip,false))
	check(sim.done.get("tale_cue","")=="menu:6","点铅笔写下了菜单这一行")
	check(tale.action=="" and tale.talking,"写完继续朗读")
	ui_render()
	check(tale.paper.primary.text=="下一句","朗读时主按钮变为下一句")
	check(tale.paper._badge_label.visible and tale.paper._badge_label.text=="手动阅读","手动阅读角标")
	var note:Node3D=tale.stage.props.cached.shopping_list
	tale.age=1.5
	game._update_view()
	var ink:float=note.get_node("Extra").get_instance_shader_parameter("written")
	check(ink>=.999,"菜单添行墨迹写满 %.3f"%ink)
	check(tale.paper._chapter_label.text=="一起写买菜单","写菜单时的页目标")
	var guard:=0
	while tale.st.line<8 and guard<24:
		tale.choose()
		guard+=1
	check(tale.st.line==8,"读完停在下一行")
	ui_render()
	check(tale.paper._chapter_label.text=="看看还缺哪些食材","读完菜单进入下一步进度")

func menu_resume()->void:
	check(tale.st.key=="menu" and tale.st.line==8,"接续检查从 menu:8 开始")
	check(tale.paper.visible and tale.paper._mode=="talk","朗读中显示字幕")
	game.ui.show_page("背包")
	ui_render()
	check(game.ui.page=="背包","背包页打开")
	check(not tale.paper.visible,"打开菜单时字幕隐藏")
	check(tale.st.away,"打开菜单时剧情先离开")
	check(not tale.visible(),"菜单打开时剧情输入挂起")
	game.ui.show_page("")
	ui_render()
	check(tale.paper.visible and tale.paper._mode=="rest","合上菜单先显示继续纸签")
	check(tale.paper.primary.text.begins_with("继续 · "),"继续按钮带着目标")
	check(not tale.paper._chapter_label.visible,"离开时不再显示目标标签")
	tale.paper.primary.pressed.emit()
	ui_render()
	check(not tale.st.away and tale.st.key=="menu" and tale.st.line==8,"继续回到原来一行")
	check(tale.paper.visible and tale.paper._mode=="talk","继续后恢复字幕")
	check(tale.paper._chapter_label.text=="看看还缺哪些食材","继续后目标保持")
	tale.paper.away.pressed.emit()
	ui_render()
	check(tale.st.away and tale.paper._mode=="rest","「先逛逛」离开")
	tale.choose()
	ui_render()
	check(not tale.st.away and tale.st.line==8,"「先逛逛」后能继续")
	check(tale.keypress(KEY_ESCAPE),"Esc 交给剧情")
	check(tale.st.away,"Esc 离开")
	tale.choose()
	ui_render()
	check(not tale.st.away and tale.st.line==8,"Esc 离开后能继续")

func touch_layout()->void:
	game.ui.phone=true
	game.ui.touch.install(game.ui)
	enter("menu",6)
	check(tale.paper._phone,"纸签进入触屏布局")
	check(tale.paper._chapter_rect.size.x>0.,"触屏布局仍显示目标标签")
	var menu:Rect2=tale.paper.MENU_RECT.grow(6.)
	check(not tale.paper._chapter_rect.intersects(menu),"触屏布局目标标签不压菜单")
	check(not tale.paper._card_rect.intersects(menu),"触屏布局字幕不压菜单")
	var off:Vector2=tale.paper.get_parent().offset
	for j in range(1,4):
		var at:Vector2=game.camera.unproject_position(tale.stage.targets[j])
		check(not menu.has_point(at-off),"触屏布局铅笔命中点不压菜单 %d"%j)
	tale.leave()
	ui_render()
	check(tale.paper._mode=="rest","触屏布局离开显示继续")
	var act=game.ui.touch.actions
	var act_on:bool=is_instance_valid(act) and act.visible
	check(act_on,"触屏操作区在离开时可见")
	if act_on:
		var area:Rect2=act.get_global_rect()
		check(not tale.paper.primary.get_global_rect().grow(6.).intersects(area),"继续按钮避开触屏操作区")
	tale.choose()
	ui_render()
	check(not tale.st.away,"触屏布局下继续回到剧情")
	game.ui.phone=false
	ui_render()
	check(not tale.paper._phone,"恢复桌面布局")

func episode_near()->void:
	enter("scarf",0)
	check(tale.action=="scene" and not tale.talking,"scarf:0 邀请近景")
	check(tale.paper.primary.text=="把围巾分给它","近景按钮文案")
	tale.choose()
	check(tale.episode=="scarf" and game.eve.active,"进入近景演出")
	ui_render()
	check(not tale.paper.visible,"近景时主线字幕隐藏")
	var story=game.eve.story
	var guard:=0
	while story.phase!="wait" and guard<80:
		game.eve.step(.08)
		guard+=1
	check(story.phase=="wait","近景走到等回应 %s"%story.phase)
	while story.u()<1.:
		game.eve.step(.08)
	check(story.waiting_for_choice() and story.result=="","满窗仍等待主线近景选择")
	var hud=game.eve.hud
	check(hud._title=="给 Bobo 留一圈","近景分步目标提示 %s"%hud._title)
	check(hud._cids==["tassel","bobo"],"近景选择项")
	check(hud._ctexts==["拆开一圈","让 Bobo 自己戴"],"近景选择文案")
	var press:=InputEventKey.new()
	press.keycode=KEY_F
	press.pressed=true
	game.eve.controls.command(game.eve,press)
	check(story.result=="shared" and story.phase=="unwrap","近景选择生效")
	check(hud._title=="和 Bobo 分一条围巾","选完回到近景总目标 %s"%hud._title)
	guard=0
	while game.eve.active and guard<320:
		game.eve.step(.08)
		guard+=1
	check(not game.eve.active,"近景演完自动退场")
	# 主线翻页有 0.42 秒转场：转场先收字幕，落点后恢复朗读；若改为走路则显示在路上纸条。
	guard=0
	if tale.cutting:
		ui_render()
		check(not tale.paper.visible,"翻页转场先收起字幕")
		while tale.cutting and guard<20:
			tale.step(.08)
			guard+=1
	elif tale.moving:
		check(tale.paper.visible and tale.paper._badge_label.text=="在路上","路上纸条与角标")
		tale.choose()
	check(not tale.cutting and not tale.moving and tale.wait_for=="","转场结束")
	ui_render()
	check(tale.st.key=="market" and tale.episode=="","近景后主线翻页")
	check(tale.paper.visible and tale.paper._mode=="talk","近景后字幕恢复")
	check(tale.paper._chapter_label.text=="在田野集挑胡萝卜","近景后目标更新")
