extends "res://tests/tent_state.gd"
## --missing-tent 只验证缺件降级。正式流程缺件即失败，截图只用于隔离桌面。
func find_button(key:String)->Button:
	for b:Button in g.ui.content.find_children("*","Button",true,false):
		if (b.text==key or b.name=="Tent_"+key) and not b.is_queued_for_deletion():return b
	return null

func tap(key:String)->bool:
	var b:=find_button(key)
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"可点 "+key):
		print("PAGE ",g.ui.page," ",g.ui.content.find_children("*","Button",true,false).map(func(x):return x.text))
		return false
	b.pressed.emit()
	g._process(.06)
	print("TAP ",key," phase=",t.phase," tab=",g.ui.daily.game_tab)
	return true

func proof(label:String)->void:
	if "--proof" not in OS.get_cmdline_user_args():return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("user://"+label+".png")==OK,label)

func run()->void:
	setup()
	g.ui.show_page("家庭游戏")
	g._process(.06)
	if not tap("帐篷") or not tap("go-1"):
		finish()
		return
	for i in 500:
		g._process(.06)
		if s.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	check(g.ui.page=="" and t.can_open(s) and not t.preview and not t.built(),"家庭游戏导航只抵达客厅")
	var daily=g.art.moments.autonomous
	var pool:Array=daily.list(g,0.).filter(func(a):return a.kind=="bobo_kitchen")
	check(pool.size()==1 and daily.begin_staged(g,pool[0]) and daily.active(),"先启动 Bobo 厨房行程")
	var hud:Button=g.ui.games_menu.shortcut
	print("HUD ",hud.text," visible=",hud.visible," near=",g.near_name)
	if not check(hud.is_visible_in_tree() and hud.text=="搭帐篷","近身按钮"):
		finish()
		return
	hud.pressed.emit()
	g._process(.06)
	check(g.ui.page=="家庭游戏" and g.ui.daily.game_tab==Tent.TAB and not daily.active() and s.people[1].tasks.is_empty(),"近身同页并收回自主行程")
	if "--missing-tent" in OS.get_cmdline_user_args():
		var labels:Array=g.ui.content.find_children("*","Label",true,false).map(func(x):return x.text)
		print("MISSING ASSET ",labels)
		check(not g.tent_view.available() and find_button("preview-1")==null and "暂时找不到帐篷模型。" in labels,"缺件不开放搭建")
		check(not t.built() and s.nav.allows(1,Tent.CENTER),"无隐形新占地")
		# 已搭好的异机存档仍可拆，不能用缺件分支代表正式模型交互。
		t.preview=true
		check(t.pitch(s) and s.save_at(SLOT) and s.read_at(SLOT),"已搭建存档缺件可加载")
		t=s.days.games.tent
		g._process(.06)
		check(not is_instance_valid(g.tent_view.root) and t.built(),"未实例化缺失资产")
		var old_owner:int=t.get_instance_id()
		var old_revision:int=t.revision
		check(t.start(s,1,true,false),"模拟已有搭档的跨机存档")
		wait_phase("rest")
		check(s.save_at(SLOT) and s.read_at(SLOT),"异机读回帘外状态")
		t=s.days.games.tent
		g._process(.06)
		check(t.phase=="rest" and find_button("push-1")==null and find_button("view-1")==null and g.tent_view._zoom==0.,"缺件禁递物和推镜")
		tap("leave-1")
		wait_phase("")
		check(t.built() and not t.active() and t.near(s),"外侧退出后仍可操作")
		g.ui.games_menu.tent_menu.apply("remove",-1,old_owner,old_revision)
		check(t.built(),"前档按钮不能拆新档")
		check(t.start(s,1,false,true),"恢复帘内状态")
		wait_phase("rest")
		g.ui.show_page("")
		wait_phase("")
		check(not t.active() and not daily.active() and t.built(),"帘内关页退出")
		var previous:int=t.built_on
		s.minutes=1439.99
		g._process(.06)
		check(t.today(s)>previous and hud.visible,"换日后入口")
		hud.pressed.emit()
		g._process(.06)
		tap("keep-1")
		check(t.built_on==t.today(s) and find_button("keep-1")==null and s.save_at(SLOT) and s.read_at(SLOT),"次日保留并落盘")
		t=s.days.games.tent
		g._process(.06)
		check(t.built() and t.built_on==t.today(s),"次日保留重读")
		tap("remove-1")
		check(not t.built() and s.nav.allows(1,Tent.CENTER),"缺件可拆除")
		finish()
		return
	if not check(g.tent_view.available(),"正式模型已导入"):
		finish()
		return
	tap("preview-1")
	check(t.preview and not t.built() and g.tent_view.root.visible and s.nav.allows(1,Tent.CENTER),"预览不占地")
	await proof("preview")
	tap("cancel-1")
	check(not t.preview and not g.tent_view.root.visible,"取消预览")
	tap("preview-1")
	tap("build-1")
	check(t.built() and g.tent_view.curtains.size()==2,"整顶模型和左右帘")
	tap("partner1")
	tap("book-1")
	wait_phase("rest")
	check(t.inside==0 and g.tent_view.book.visible and not daily.active(),"帘内读书")
	await proof("read")
	tap("turn-1")
	for i in 7:g._process(.06)
	await proof("turn")
	wait_phase("rest")
	tap("sleep-1")
	check(t.sleeping and not g.tent_view.book.visible,"帘内小睡")
	await proof("nap")
	tap("leave-1")
	wait_phase("")
	tap("partner1")
	tap("outside-1")
	wait_phase("rest")
	tap("push-1")
	for i in 7:g._process(.06)
	await proof("push")
	wait_phase("rest")
	check(t.cushion and t.outside==0 and g.tent_view.pillow.visible,"帘外递物")
	tap("sleep-1")
	await proof("watch")
	tap("view-1")
	for i in 10:g._process(.06)
	await proof("detail")
	g.ui.show_page("")
	wait_phase("")
	check(not g.tent_view.close and g.tent_view._zoom==0. and not daily.active(),"关页退镜")
	await proof("return")
	finish()
