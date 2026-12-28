extends SceneTree
## 夜间开发自检用 builds/verify/night-story，保留原隔离渲染的两个截图入口。
var app
var sim
var panel
var failures:=0
var count:=0
var shot:=""

func _initialize()->void:
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").to_lower().trim_suffix("/")
	var base:=project.get_base_dir().path_join(".asset-local/story-log/")
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path()
	var isolated:="--isolated" in OS.get_cmdline_user_args()
	var folder:=OS.get_environment("APPDATA").replace("\\","/").simplify_path().to_lower().trim_suffix("/")+"/"
	var safe:=folder.begins_with(base) or folder.begins_with(project.path_join("builds/verify/night-story/")) or (isolated and folder.begins_with(project.path_join("builds/verify/")))
	var render:=DisplayServer.get_name()!="headless"
	if not safe or not user.to_lower().begins_with(folder) or AudioServer.get_driver_name()!="Dummy" or (render and not isolated):
		printerr("请使用隔离目录、Dummy 和后台验证入口")
		quit(2)
		return
	if render:shot=OS.get_environment("APPDATA").path_join("story.png")
	run.call_deferred()

func check(ok:bool,why:String)->void:
	count+=1
	print("PASS " if ok else "FAIL ",why)
	if not ok:failures+=1

func touch(p:Vector2,down:bool)->void:
	var e:=InputEventScreenTouch.new()
	e.index=2
	e.position=p
	e.pressed=down
	root.push_input(e,true)

func tap(button:Control)->void:
	var at:=button.get_global_transform_with_canvas()*(button.size*.5)
	touch(at,true)
	touch(at,false)

func mouse_button(button:Button,down:bool)->void:
	mouse_at(button.get_global_transform_with_canvas()*(button.size*.5),down)

func mouse_at(at:Vector2,down:bool)->void:
	var motion:=InputEventMouseMotion.new()
	motion.position=at
	motion.global_position=at
	motion.button_mask=0 if down else MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	var e:=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	root.push_input(e,true)

func click(p:Vector2,device:=0)->void:
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=p
		e.device=device
		e.pressed=down
		root.push_input(e,true)

func key(code:Key)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	root.push_input(e,true)

# 保护期用单调时钟，固定帧率下的场景计时可能比它快得多。
func wait_for_reopen()->void:
	var deadline:=Time.get_ticks_msec()+1500
	await process_frame
	while Time.get_ticks_msec()<panel.guard_until and Time.get_ticks_msec()<deadline:
		await process_frame
	check(Time.get_ticks_msec()>=panel.guard_until and panel.entry.is_visible_in_tree(),"保护到期且入口已恢复")

func yard_check()->void:
	var yard=app.yard
	var tale=app.tale
	tale.reset()
	tale.st.key="spring"
	tale.st.line=0
	tale.st.away=false
	tale.go_to(true)
	app._update_view()
	app.ui.render()
	var start:int=sim.story_log.size()
	tale.choose(true)
	check(yard.active and yard.story and sim.story_log.size()==start+1 and sim.story_log.back()==["围巾借你一晚","Yesbi","咱们的脚印刚好有五排。要不要给第六个朋友留个位置？"],"主线前院只收已出现的邀请")
	if not yard.active:return
	yard.advance()
	yard.frame(.05)
	await process_frame
	await process_frame
	var paper=yard.paper
	var box:Rect2=panel.entry.get_global_rect()
	var wish:Rect2=paper.get_global_transform_with_canvas()*paper._wish_rect
	check(panel.entry.is_visible_in_tree() and root.get_visible_rect().encloses(box) and paper.leave.visible and paper.extra.visible and wish.has_area() and not box.intersects(paper.leave.get_global_rect()) and not box.intersects(paper.extra.get_global_rect()) and not box.intersects(wish),"前院入口避开心愿、先回去和上一步")
	if shot!="":
		await RenderingServer.frame_post_draw
		var path:=shot.get_base_dir().path_join("story_entry.png")
		check(panel.entry.is_visible_in_tree() and not panel.opened and root.get_texture().get_image().save_png(path)==OK,"前院演出总览入口截图 "+path)
	key(KEY_SPACE)
	check(yard._gesture==yard.Gesture.PUSH and yard.meter>0.,"按住推球")
	var meter:float=yard.meter
	tap(panel.entry)
	check(paused and panel.opened and yard._gesture==yard.Gesture.NONE and yard._key==0 and yard._touches.is_empty(),"打开总览释放推球手势")
	var text:String=panel.words.get_parsed_text()
	check(text.contains("Bobo：拖着雪团滚，或者按住推。松手就停。") and not text.contains("轻一点呀，这个是脑袋！") and not text.contains("过绿线可拍实"),"只显示前院当前对白，不收心愿和下一步")
	key(KEY_ESCAPE)
	await wait_for_reopen()
	yard.frame(.5)
	check(yard.active and yard.meter==meter and sim.story_log.size()==start+2,"恢复后雪球不自行滚动")
	yard._grow(1.)
	yard.alternate()
	check(sim.story_log.size()==start+3 and sim.story_log.back()==["围巾借你一晚","Banban","轻一点呀，这个是脑袋！"],"进度重画不重复，下一步显示才入册")
	yard.back()
	yard.back()
	yard.advance()
	yard._grow(1.)
	yard.alternate()
	check(yard.phase==yard.Step.HEAD and sim.story_log.size()==start+3,"前院退回邀请再滚到小球，同一轮三句各留一次")
	yard.layer.hide()
	app.snapping=true
	await process_frame
	await process_frame
	check(not panel.entry.visible and not panel.available(),"合影期间隐藏前院入口")
	app.snapping=false
	yard.layer.show()
	yard.close()

func show_line(scene:String,index:int)->void:
	var t=app.tale
	t.reset()
	t.st.away=false
	t.st.auto_read=false
	t.st.key=scene
	t.st.line=index
	sim.done.erase("tale_cue")
	t.read()
	t.render(app.ui)

func held_turn_check()->void:
	var t=app.tale
	var button:Button=t.paper.primary
	app.ui.motion_off=true
	for use_touch in [false,true]:
		show_line("paper",2)
		t.toggle()
		t.render(app.ui)
		t.timer=.02
		var where:=button.get_global_transform_with_canvas()*(button.size*.5)
		if use_touch:touch(where,true)
		else:mouse_at(where,true)
		check(t._pressed_line=="paper:2","手还按着原来那句")
		t.step(.04)
		t.render(app.ui)
		await process_frame
		if use_touch:touch(where,false)
		else:mouse_at(where,false)
		await process_frame
		check(t.st.line==3 and t._pressed_line=="" and not button.is_pressed(),"自动换句时松开原位，不翻新句也不残留按键")
		t.toggle()
		t.render(app.ui)
		t.step(.31)
		if use_touch:tap(button)
		else:
			mouse_button(button,true)
			mouse_button(button,false)
		check(t.st.line==4,"保护期后第一下有效，无需额外再点")
	app.ui.motion_off=false

func turn_check()->void:
	var t=app.tale
	var ui=app.ui
	ui.motion_off=false
	show_line("paper",1)
	t.step(.36)
	key(KEY_F)
	check(t.st.line==1 and not t.paper.revealing_subtitle(),"正文未完时一击补全当句")
	key(KEY_ENTER)
	t.render(ui)
	check(t.st.line==2 and t.paper.revealing_subtitle(),"已显示完整的普通对白正常翻句")
	key(KEY_F)
	key(KEY_ENTER)
	check(t.st.line==2 and not t.paper.revealing_subtitle(),"连续按键最多补齐新句，不吞下一句")
	t.step(.29)
	tap(t.paper._text_label)
	check(t.st.line==2,"新句显示 290 毫秒仍防连击")
	t.step(.02)
	tap(t.paper._text_label)
	t.render(ui)
	check(t.st.line==3,"新句显示 310 毫秒后触摸正常翻页")
	t.paper.finish_subtitle()
	t.st.auto_read=true
	t.timer=.02
	t.step(.04)
	t.render(ui)
	check(t.st.line==4 and t.paper.revealing_subtitle(),"自动读换到下一句")
	key(KEY_F)
	key(KEY_F)
	check(t.st.line==4 and not t.paper.revealing_subtitle(),"自动换句紧接双击不会丢对白")
	ui.motion_off=true
	show_line("paper",1)
	t.step(.31)
	mouse_button(t.paper.primary,true)
	mouse_button(t.paper.primary,false)
	t.render(ui)
	mouse_button(t.paper.primary,true)
	mouse_button(t.paper.primary,false)
	check(t.st.line==2 and not t.paper.revealing_subtitle(),"少动效双击下一句只翻一次")
	t.step(.31)
	key(KEY_1)
	check(t.st.line==3,"少动效保护结束后按 1 翻一句")
	t.choose()
	t.choose()
	check(t.st.line==5,"内部 choose 连续推进不依赖墙钟")
	show_line("menu",5)
	t.st.auto_read=true
	t.timer=.02
	mouse_button(t.paper.primary,true)
	t.step(.04)
	t.render(ui)
	mouse_button(t.paper.primary,false)
	check(t.st.line==6 and t.action=="write","按下下一句、自动到达铅笔动作，松手不代写")
	key(KEY_F)
	check(t.st.line==6 and t.talking and sim.done.get("tale_cue")=="menu:6","动作键立即响应")
	show_line("sewing",1)
	key(KEY_2)
	check(sim.done.get("tale_red_thread",false) and t.talking,"第二选择立即响应")
	ui.motion_off=false
	show_line("sewing",6)
	t.choose()
	t.render(ui)
	t.paper.finish_subtitle()
	t.st.auto_read=true
	t.timer=.02
	t.step(.04)
	t.render(ui)
	key(KEY_F)
	key(KEY_F)
	check(t.st.key=="clock" and t.st.line==0 and t.talking and not t.paper.revealing_subtitle(),"自动读跨幕时双击也保留新一幕首句")
	t.st.auto_read=false
	t.st.key="scarf"
	t.st.line=0
	t.go_to(false)
	t.render(ui)
	var on_route:bool=t.moving and t.paper.primary.text=="直接过去"
	var recorded:int=sim.story_log.size()
	key(KEY_F)
	t.render(ui)
	check(on_route and not t.moving and t.action=="scene" and sim.story_log.size()==recorded+1 and sim.story_log.back()[2]==t.Book.CUES["scarf:0"][2],"直接过去仍一键到达，只记录到站对白")

func narration_check()->void:
	var t=app.tale
	var ui=app.ui
	var before:int=sim.story_log.size()
	show_line("menu",6)
	var menu:Array=sim.story_log.back()
	check(menu==["再来一碗 · 买菜单","旁白",t.Book.CUES["menu:6"][2]],"买菜单记录铅笔旁白，排除按钮文字")
	t.wait_for="blocked"
	t.render(ui)
	t.wait_for=""
	t.moving=true
	t.render(ui)
	t.st.away=true
	t.render(ui)
	check(sim.story_log.size()==before+1,"等候、路标、直接过去和继续菜单均不入册")
	show_line("morning",3)
	check(sim.story_log.back()==[t.Book.Pages.morning.title,"旁白",t.Book.CUES["morning:3"][2]],"圣诞靴旁白")
	show_line("lunch",14)
	check(sim.story_log.back()==["再来一碗 · 午饭","旁白",t.Book.CUES["lunch:14"][2]] and sim.story_log.back()[0]!=menu[0],"午饭海星旁白与买菜单同名场次分开")
	show_line("answer",3)
	t.choose()
	t.render(ui)
	check(sim.story_log.back()[1]=="旁白" and sim.story_log.back()[2]=="Banban 把鼓槌背到了身后。","鼓槌藏在身后的可见旁白")
	show_line("encore",0)
	key(KEY_F)
	t.step(.16)
	key(KEY_F)
	t.render(ui)
	check(t.beats.count==2 and sim.story_log.back()[1]=="旁白" and "抬起脚" in sim.story_log.back()[2],"连续敲鼓不受翻句保护影响，保留动作旁白")
	t.step(.16)
	key(KEY_F)
	t.step(.5)
	t.render(ui)
	check(sim.story_log.back()==["开饭啦","大家","来啦——！"],"齐声按大家入册")
	before=sim.story_log.size()
	ui.hide()
	show_line("lunch",1)
	check(sim.story_log.size()==before,"隐藏中的下一句不入册")
	ui.show()
	t.render(ui)
	check(sim.story_log.size()==before+1,"恢复显示才写入")
	var old=sim.snapshot()
	old.set_value("life","story_log",[
		["再来一碗","Banban",t.Book.Pages.menu.lines[0][1]],
		["再来一碗","Banban",t.Book.Pages.lunch.lines[0][1]],
		["再来一碗","Bibi","原稿旧句。"],["错误行"],[0,1,2],["未知","无效角色","无效"]])
	var reader=app.Sim.new(app.district.get_meta("paths"))
	check(old.save("user://same_name.cfg")==OK and reader.read_at("user://same_name.cfg") and reader.story_log.size()==3 and reader.story_log[0][0]==menu[0] and reader.story_log[1][0]=="再来一碗 · 午饭" and reader.story_log[2]==["再来一碗","Bibi","原稿旧句。"],"旧回顾按已存内容辨认场次，保留未知原文，忽略坏行")
	var saved:Array=sim.story_log.duplicate(true)
	check(sim.save_at("user://narration.cfg") and reader.read_at("user://narration.cfg") and reader.story_log==saved,"旁白、大家与场名完整存读")
	var people:Array=sim.people.duplicate(true)
	var teams:Array=sim.teams.duplicate(true)
	t.st.key="end"
	t.complete()
	check(sim.people==people and sim.teams==teams and "午饭后" in ui.notice_text and "生活" in ui.notice_text and "今天" in ui.notice_text and "手帐" in ui.notice_text,"饭后提示生活与手帐，不移动、不拆队")

func check_outing_entry()->void:
	await process_frame
	await process_frame
	var d=app.outing
	var rect:Rect2=panel.entry.get_global_rect()
	var actions:Rect2=d.actions.get_global_rect()
	var heading:Rect2=d.heading.get_global_rect()
	var screen:=root.get_visible_rect()
	var pad:float=app.ui.touch.pad if app.ui.phone else 0.
	check(panel.entry.is_visible_in_tree() and screen.encloses(rect) and rect.position.x>=screen.size.x*.5 and rect.position.y<screen.size.y*.25 and not rect.intersects(actions) and not rect.intersects(heading) and actions.end.x<=screen.end.x-pad+1.,"出游第 %d 幕右上角避开店名、跳读和回手帐"%(d.scene+1))
	if app.ui.phone:
		check(d.skip.size.y>=68. and d.buttons[0].size.y>=68.,"出游按钮保留触屏高度")
	if shot!="":
		d._subtitle.finish()
		await process_frame
		await RenderingServer.frame_post_draw
		var out:=shot.get_base_dir().path_join("outing_"+str(d.scene)+".png")
		check(root.get_texture().get_image().save_png(out)==OK,"出游实拍 "+out)

func check_outing()->void:
	var d=app.outing
	var ui=app.ui
	var first:int=sim.story_log.size()
	var coins:int=sim.days.purse.coins
	ui.show_page("手帐")
	ui.section("约好了")
	d._toggle()
	await process_frame
	await process_frame
	check(sim.story_log.size()==first and not panel.entry.visible,"约好了的邀请便条和菜单不入册")
	d.enter(0)
	check(d.active and sim.story_log.size()==first+1 and sim.story_log.back()==["最后一节给谁坐 · 口袋裁缝铺","Nobi",d.Lines.MIRROR[0][2]],"裁缝铺只收已显示的首句")
	if not d.active:return
	await check_outing_entry()
	d.frame(.09)
	var old_age:float=d.age
	d._begin_skip()
	tap(panel.entry)
	app._process(.08)
	key(KEY_2)
	key(KEY_F)
	check(panel.opened and paused and d.age==old_age and d.line==0 and d.note.outfit<0 and panel.words.get_parsed_text().contains("Nobi："+d.words.text),"出游回顾暂停对白、计时和选择")
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(d.active and not panel.opened and not paused and d.line==0,"返回仍在裁缝铺原句")
	d.skip.pressed.emit()
	check(d.line==0 and d._skip_down<0,"打开总览前按下的跳读已作废")
	await wait_for_reopen()
	mouse_button(d.skip,true)
	mouse_button(d.skip,false)
	check(d.line==0 and sim.story_log.size()==first+1,"误点跳到选择不越过多句")
	mouse_button(d.skip,true)
	var until:=Time.get_ticks_msec()+500
	while Time.get_ticks_msec()<until:await process_frame
	mouse_button(d.skip,false)
	check(d.choosing() and sim.story_log.size()==first+2 and sim.story_log.back()[2]==d.Lines.MIRROR[4][2],"长按到选择，跳过的三句不入册")
	if not d.choosing():
		d.leave()
		return
	key(KEY_2)
	check(d.line==5 and sim.story_log.back()==["最后一节给谁坐 · 口袋裁缝铺","Nobi",d.Lines.FIRST_B[0][2]],"只显示 Bibi 先出来的实际分支")
	d.next()
	var kept:Array=sim.story_log.duplicate(true)
	var slot:="user://outing-story.cfg"
	check(sim.save_at(slot),"出游中途保存对白和当前书签")
	d.next()
	d.leave()
	check(sim.read_at(slot) and sim.story_log==kept,"读档撤销保存后新增的台词")
	app.resume_loaded()
	d.enter(1)
	check(d.active and d.scene==0 and d.line==6 and d.note.outfit==1 and sim.story_log==kept,"存读重入从裁缝铺原句接续，不重复")
	d.skip_to_choice()
	d.next()
	await check_outing_entry()
	check(d.scene==1 and sim.story_log.back()==["最后一节给谁坐 · 咔嗒玩具屋","Banban",d.Lines.ENGINE[0][2]],"第二幕为咔嗒玩具屋")
	d.skip_to_choice()
	key(KEY_2)
	check(d.note.car==1 and sim.story_log.back()[2]==d.Lines.LAKE[0][2] and not sim.story_log.any(func(row):return row[2]==d.Lines.BERRY[0][2]),"蓝车厢实际分支不带出红车厢")
	d.skip_to_choice()
	d.next()
	await check_outing_entry()
	check(d.scene==2 and sim.story_log.back()==["最后一节给谁坐","Nobi",d.Lines.TICKETS[0][2]],"第三幕会合只记录当前台词")
	var before:int=sim.story_log.size()
	tap(d.skip)
	check(d.line==0 and sim.story_log.size()==before,"第三幕短按不跳到末句")
	d.next()
	d.next()
	var auto_path:="user://outing-auto.cfg"
	app.user_save=auto_path
	app.autosave.bind(auto_path,true)
	app.autosave.begin(app,false)
	kept=sim.story_log.duplicate(true)
	check(app.autosave.flush(app),"第三幕中途自动保存")
	d.next()
	d.leave()
	app.load_game()
	d.enter(0)
	check(d.scene==2 and d.line==2 and sim.story_log==kept and not sim.story_log.any(func(row):return row[2]==d.Lines.TICKETS[3][2]),"自动档接续第三幕，无回滚后文、无重复")
	d.next()
	check(sim.story_log.back()==["最后一节给谁坐","Yesbi",d.Lines.TICKETS[3][2]],"继续到车票这一句才出现 Yesbi")
	d.skip_to_choice()
	d.next()
	check(not d.active and not sim.done.has(d.BOOKMARK) and sim.days.purse.coins==coins+8,"贴好便条留回顾、撤书签、只领一次")
	d.enter(1)
	check(d.replay and d.scene==1 and sim.story_log.back()[2]==d.Lines.ENGINE[0][2],"重看可从玩具屋开始")
	d.skip_to_choice()
	d.pick(0)
	check(sim.story_log.back()[2]==d.Lines.BERRY[0][2] and not sim.done.has(d.BOOKMARK) and d.Note.load_note(sim).car==1 and sim.days.purse.coins==coins+8,"重看新分支只加实际台词，不重写原选择和奖励")
	d.leave()
	app.autosave.active=false

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	panel=app.story_log
	var tale=app.tale
	var eve=app.eve
	var ui=app.ui
	var slot:="user://story_log.cfg"
	app.user_save=slot
	await process_frame
	sim.remember_line("旧进度","Nobi","上次的对白")
	tale.begin()
	check(sim.story_log.is_empty(),"新故事清空上局且未渲染不入册")
	ui.render()
	await process_frame
	await process_frame
	check(panel.entry.visible and not panel.entry.get_global_rect().intersects(Rect2(tale.paper._chapter_rect.position+ui.offset,tale.paper._chapter_rect.size)),"右上入口避开章节")
	check(sim.story_log==[["餐桌边的铅笔","Bibi","Nobi，晚饭你那份也归我啦？"]],"只收当前角色和台词")
	ui.render()
	tale.toggle()
	ui.render()
	check(sim.story_log.size()==1,"重画和切换阅读模式不重复")
	tale.choose()
	ui.render()
	check(sim.story_log.size()==2 and sim.story_log[1][1]=="Nobi","误点下一句仍保留上一句")
	var before:float=tale.timer
	tap(panel.entry)
	await process_frame
	await process_frame
	check(paused and panel.opened and panel.words.get_parsed_text().contains("Bibi：Nobi，晚饭") and panel.words.get_parsed_text().contains("Nobi：啊？怎么就晚饭了") and not panel.words.get_parsed_text().contains("晚上想吃什么"),"触摸打开、按角色回看、不泄露后文")
	key(KEY_F)
	app._process(.08)
	check(tale.timer==before and tale.st.line==1,"暂停时按键和计时均不推进")
	tap(panel.close_button)
	click(tale.paper.primary.get_global_rect().get_center()+ui.offset,InputEvent.DEVICE_ID_EMULATION)
	key(KEY_F)
	check(not paused and not panel.opened and tale.st.line==1 and not tale.st.away,"关闭及模拟点击不穿透")
	await wait_for_reopen()
	check(sim.save_at(slot),"保存主线记录")
	var saved:Array=sim.story_log.duplicate(true)
	sim.story_log.clear()
	check(sim.read_at(slot) and sim.story_log==saved,"读档恢复原文")
	app.resume_loaded()
	check(sim.story_log==saved,"读档重绘不重复")
	var old=sim.snapshot()
	old.erase_section_key("life","story_log")
	check(old.save("user://old.cfg")==OK and sim.read_at("user://old.cfg") and sim.story_log.is_empty(),"旧档无记录且不串档")
	app.resume_loaded()
	check(sim.story_log.size()==1 and sim.story_log[0]==saved[1],"旧档仅收读回后实际展示的句子")
	for i in 5:
		tale.choose()
		ui.render()
	tale.leave()
	check(eve.start("photo"),"进入合影小演出")
	await process_frame
	await process_frame
	check(sim.story_log.back()==["往左一点","Banban","再挤一挤。"],"Eve 首句")
	var box:Rect2=panel.entry.get_global_rect()
	check(panel.entry.visible and root.get_visible_rect().encloses(box) and not box.intersects(eve.hud.areas["return"]) and not box.intersects(eve.hud.areas.pause) and not box.intersects(eve.hud._chapter_bg_rect),"近景入口避开标题、返回与暂停")
	if ui.phone:
		ui.touch.pad=90.
		ui.touch.safe_top=38.
		ui.touch.safe_bottom=39.
		eve.draw_hud()
		await process_frame
		await process_frame
		box=panel.entry.get_global_rect()
		check(eve.hud.areas.pause.end.x<=root.get_visible_rect().end.x-90. and eve.hud.areas.pause.position.y>=38. and box.position.y>=38. and not box.intersects(eve.hud.areas["return"]),"刘海避让同时作用于暂停、返回和回顾")
		check(eve.hud._slip_rect.end.y<=root.get_visible_rect().end.y-39.,"近景文字避让底部手势区")
		ui.touch.layout(ui)
		eve.draw_hud()
	var start:int=sim.story_log.size()
	eve.hud_hidden=true
	eve.story.change("frame")
	eve.draw_hud()
	eve.hud_hidden=false
	eve.note="已保存"
	eve.note_until=1.
	eve.draw_hud()
	check(sim.story_log.size()==start,"隐藏字幕和保存提示不入册")
	eve.note=""
	eve.draw_hud()
	eve.story.elapsed=2.5
	eve.draw_hud()
	eve.draw_hud()
	check(sim.story_log.size()==start+2 and sim.story_log.back()[2]=="这里吗？","同阶段接话按出现顺序入册")
	tap(panel.entry)
	for i in 4:await process_frame
	check(panel.opened and paused and panel.words.get_parsed_text().contains("Banban：这里吗？"),"小演出触屏打开回顾")
	if shot!="":
		await RenderingServer.frame_post_draw
		check(panel.opened and root.get_texture().get_image().save_png(shot)==OK,"打开演出总览并截图 "+shot)
	tap(panel.close_button)
	check(not panel.opened and not paused and eve.active,"关闭回顾，留在小演出")
	await wait_for_reopen()
	for i in 66:sim.remember_line("翻页试验","Bobo","第 %d 句"%i)
	# 已从模拟刘海切回普通横屏，重新取实际位置。
	click(panel.entry.get_global_rect().get_center())
	await process_frame
	await process_frame
	var bar:VScrollBar=panel.words.get_v_scroll_bar()
	check(panel.opened and bar.max_value>bar.page and bar.value>=bar.max_value-bar.page-2.,"鼠标打开长记录默认定位末句")
	var pos:Vector2=panel.words.get_global_rect().get_center()
	var at:float=bar.value
	touch(pos,true)
	var drag:=InputEventScreenDrag.new()
	drag.index=2
	drag.position=pos+Vector2(0,130)
	root.push_input(drag,true)
	touch(drag.position,false)
	check(bar.value<at-100.,"触屏下滑回看")
	app._process(.1)
	check(eve.story.clock==0. and eve.active,"回看期间近景时钟暂停")
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not panel.opened and not paused and not app.closing and eve.active,"安卓返回只关闭总览")
	await wait_for_reopen()
	eve.freeze(true)
	tap(panel.entry)
	check(panel.opened and paused and eve.paused,"安卓返回后可再次打开小演出回顾")
	key(KEY_ESCAPE)
	check(not panel.opened and eve.paused and eve.active,"Esc 后保留原有暂停")
	await wait_for_reopen()
	eve.leave()
	await yard_check()
	await held_turn_check()
	turn_check()
	narration_check()
	tale.reset()
	tale.st.key=""
	tale.st.line=0
	tale.st.away=false
	tale.begin_daily()
	check(sim.story_log.is_empty(),"新日常不继承圣诞记录")
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=0
		sim.people[i].p=app.yard.LANDING[i]
	app.yard.begin(false)
	check(sim.story_log==[["前院下雪啦","Yesbi","前院的雪还厚着呢！咱们堆个大雪人，凑成六个好不好？"]],"日常前院只显示本轮邀请")
	app.yard.close()
	app.yard.begin(false)
	app.yard.close()
	check(sim.story_log.size()==2 and sim.story_log[0]==sim.story_log[1],"前院重新进入，仍保留新一轮相同的邀请")
	var rows:Array=sim.story_log.duplicate(true)
	check(sim.save_at("user://rounds.cfg") and sim.read_at("user://rounds.cfg") and sim.story_log==rows,"两轮相同邀请存读后不丢失")
	app.resume_loaded()
	await check_outing()
	app.queue_free()
	await process_frame
	print("snow_story_log ",count," checks, ",failures," failures")
	quit(1 if failures else 0)
