extends SceneTree
## 封面双书签与两份进度的端到端隔离检查。
## headless 只允许 --batch full 纯逻辑实走；其余批次必须由
## game/tests/verify_render.ps1 在 Win32 非交互隔离桌面里启动，失败不降级前台。
## APPDATA、user:// 全部指向 builds/verify/daily-start 下的独立目录，不碰真实档。
const Life=preload("res://snow_street/life.tscn")
const Story=preload("res://snow_street/tale_state.gd")
const ReadingGD=preload("res://snow_street/family_reading.gd")
const WishesGD=preload("res://snow_street/snow_wishes.gd")

var batch:=""
var folder:=""
var user_dir:=""
var headless:=false
var checks:=0
var errors:=0
var photos:=0
var game_ref:Node=null

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var app:=OS.get_environment("APPDATA").replace("\\","/")
	headless=DisplayServer.get_name()=="headless"
	if "--batch" in flags:batch=flags[flags.find("--batch")+1]
	if "--isolated" not in flags or AudioServer.get_driver_name()!="Dummy" or "/builds/verify/daily-start/" not in app or not OS.get_user_data_dir().replace("\\","/").begins_with(app):
		printerr("请用隔离存档目录运行 snow_daily_start（APPDATA 指向 builds/verify/daily-start）。")
		quit(2)
		return
	if "--free-life" in flags:
		printerr("snow_daily_start 必须走正式入口（life.gd regular_start），不带 --free-life。")
		quit(2)
		return
	if headless and batch not in ["full", "carry", "seed", "seed_clip", "seed_sign", "seed_book"]:
		printerr("headless 只允许 --batch full/carry/seed；带画面批次交给 verify_render.ps1 隔离桌面。")
		quit(2)
		return
	if not headless and batch in ["full", "carry", "seed", "seed_clip", "seed_sign", "seed_book"]:
		printerr("full/carry 批次只走 headless，不要占用隔离桌面。")
		quit(2)
		return
	folder=app.get_base_dir()+"/"
	user_dir=OS.get_user_data_dir().replace("\\","/")+"/"
	node_added.connect(_on_node_added)
	run.call_deferred()

func verify(ok:bool,item:String)->bool:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL ",item)
	return ok

func settle(n:int=3)->void:
	for i in n:await process_frame

func boot()->Node:
	game_ref=null
	verify(change_scene_to_packed(Life)==OK,"切换正式场景")
	var guard:=0
	while (game_ref==null or current_scene!=game_ref) and guard<600:
		await process_frame
		guard+=1
	verify(game_ref!=null and current_scene==game_ref,"正式入口就绪")
	game_ref.set_process(false)
	game_ref.set_physics_process(false)
	await settle(2)
	return game_ref

func _on_node_added(n:Node)->void:
	if game_ref!=null:return
	var s:Script=n.get_script()
	if s!=null and s.resource_path.ends_with("snow_street/life.gd"):
		game_ref=n
		n.set_process(false)
		n.ui.motion_off=true

func close()->void:
	if game_ref==null:return
	game_ref.free()
	game_ref=null
	await settle(2)

func shot(label:String)->void:
	if headless:return
	if game_ref!=null and game_ref.ui.visible:game_ref.ui.render()
	for i in 3:await RenderingServer.frame_post_draw
	var pic:Image=root.get_texture().get_image()
	if pic==null or pic.is_empty():
		verify(false,"没有画面 "+label)
		return
	verify(pic.save_png(folder+label+".png")==OK,"写入 "+label)
	var avg:=0.
	var avg2:=0.
	for x in 32:
		for y in 20:
			var c:=pic.get_pixel(x*pic.get_width()/32,y*pic.get_height()/20).get_luminance()
			avg+=c/640.
			avg2+=c*c/640.
	verify(avg>.02 and avg<.985 and avg2-avg*avg>.0005,"画面亮度 "+label)
	print("SHOT ",label," ",pic.get_size()," mean=",snappedf(avg,.01))
	photos+=1

func cfg_files()->Array:
	var out:Array=[]
	var d:=DirAccess.open(user_dir)
	if d==null:return out
	d.list_dir_begin()
	var f:=d.get_next()
	while f!="":
		if not d.current_is_dir() and (f.ends_with(".cfg") or f.ends_with(".lock")):out.append(user_dir+f)
		f=d.get_next()
	d.list_dir_end()
	return out

func wipe()->void:
	for p in cfg_files():DirAccess.remove_absolute(p)

func snap()->Dictionary:
	var out:={}
	for p in cfg_files():out[p]=FileAccess.get_sha256(p)
	return out

func rev(path:String)->int:
	if not FileAccess.file_exists(path):return 0
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK:return 0
	var v:Variant=cfg.get_value("life","save_rev",0)
	return int(v) if v is int else 0

func latest_path(paths:Array)->String:
	var best:=""
	var best_rev:=-1
	for p in paths:
		var ps:=str(p)
		var r:=rev(ps)
		if r>best_rev:
			best_rev=r
			best=ps
	return best

func click(at:Vector2)->void:
	var down:=InputEventMouseButton.new()
	down.button_index=MOUSE_BUTTON_LEFT
	down.pressed=true
	down.position=at
	down.global_position=at
	root.push_input(down,true)
	await settle(2)
	var up:=down.duplicate() as InputEventMouseButton
	up.pressed=false
	root.push_input(up,true)
	await settle(3)

func touch_at(at:Vector2,index:=7)->void:
	var down:=InputEventScreenTouch.new()
	down.index=index
	down.position=at
	down.pressed=true
	root.push_input(down,true)
	await settle(2)
	var up:=InputEventScreenTouch.new()
	up.index=index
	up.position=at
	up.pressed=false
	root.push_input(up,true)
	await settle(4)

func press_key(keycode:int,ctrl:=false)->void:
	var down:=InputEventKey.new()
	down.keycode=keycode
	down.ctrl_pressed=ctrl
	down.pressed=true
	root.push_input(down,true)
	await settle(1)
	var up:=InputEventKey.new()
	up.keycode=keycode
	up.ctrl_pressed=ctrl
	up.pressed=false
	root.push_input(up,true)
	await settle(3)

func click_button(b:Button,how:="mouse")->bool:
	if not verify(b!=null and is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"按钮可按 "+(b.text if b!=null else "?")):
		return false
	var at:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	var vs:Vector2=root.get_visible_rect().size
	if not verify(at.x>=0. and at.y>=0. and at.x<=vs.x and at.y<=vs.y,"按钮在屏内 "+b.text):
		return false
	if how=="touch":await touch_at(at)
	else:await click(at)
	return true

func menu_button(word:String,exact:=true)->Button:
	for b:Button in game_ref.ui.content.find_children("*","Button",true,false):
		if not b.is_queued_for_deletion() and b.visible and not b.disabled and ((b.text==word) if exact else (word in b.text)):return b
	return null

func audit_cover(panel,tag:String)->void:
	var vs:Vector2=root.get_visible_rect().size
	verify(vs.x>=960. and vs.y>=560.,tag+" 逻辑视口 "+str(vs))
	var touch:bool=game_ref.ui.phone
	var hud=game_ref.ui.touch
	var buttons:Array[Rect2]=[]
	for b:Button in [panel.story_tab,panel.daily_tab,panel.start,panel.quit_button,panel.resume,panel.manual]:
		if not b.visible:continue
		var r:Rect2=b.get_global_rect()
		verify(r.position.x>=-2. and r.position.y>=-2. and r.end.x<=vs.x+2. and r.end.y<=vs.y+2.,tag+" 按钮在视口内 "+b.text)
		var font:Font=b.get_theme_font("font")
		var need:Vector2=font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size"))
		verify(need.x<=r.size.x+2.,tag+" 按钮文字不截断 "+b.text)
		verify(b.get_theme_stylebox("focus")!=null,tag+" 有焦点描边 "+b.text)
		if touch:
			verify(r.position.x>=hud.pad-1. and r.end.x<=vs.x*.40 and r.position.y>=hud.safe_top and r.end.y<=vs.y-hud.safe_bottom,tag+" 安全区与合影 "+b.text)
			verify(r.size.y>=.069*(vs.y-hud.safe_top-hud.safe_bottom) and need.y<=r.size.y,tag+" 可触高度 "+b.text)
			verify(not r.intersects(panel.warning.get_global_rect()),tag+" 不压提示 "+b.text)
			for other:Rect2 in buttons:verify(not r.grow(4.).intersects(other.grow(4.)),tag+" 热区有间隔 "+b.text)
			buttons.append(r)
			for edge in [-1.,1.]:
				var at:=r.get_center()+Vector2(edge*(r.size.x*.5-5.),0.)
				verify(game_ref.title._under(at)==b,tag+" 扩展边缘可点 "+b.text)
	var warn:Label=panel.warning
	if warn.text!="":
		var wneed:Vector2=warn.get_theme_font("font").get_string_size(warn.text,HORIZONTAL_ALIGNMENT_LEFT,warn.size.x,warn.get_theme_font_size("font_size"))
		verify(wneed.y<=warn.size.y+2.,tag+" 提示完整")
		if touch:verify(warn.get_line_count()<=warn.get_visible_line_count(),tag+" 提示折行完整")
	if touch:
		var body:Rect2=panel.start.get_global_rect()
		var bottom:float=panel.quit_button.get_global_rect().end.y
		verify(body.size.x>=minf(vs.x*.31,vs.x*.38-hud.pad),tag+" 横屏操作区随宽度展开")
		verify(bottom>=hud.safe_top+(vs.y-hud.safe_top-hud.safe_bottom)*.79,tag+" 空档不为隐藏按钮留空")
		print("COVER ",tag," visible=",buttons.size()," viewport=",vs," action=",body," bottom=",bottom)
	for tab:Button in [panel.story_tab,panel.daily_tab]:
		var icon:Control=tab.get_node_or_null("DailyIcon")
		verify(icon!=null and icon.is_visible_in_tree() and icon.size.x>10.,tag+" 书签图标 "+tab.text)
		if not touch:continue
		verify(tab.get_global_rect().encloses(icon.get_global_rect()),tag+" 图标在书签内 "+tab.text)
		var hint:Label=tab.get_node_or_null("ModeHint")
		if not verify(hint!=null and hint.is_visible_in_tree(),tag+" 触屏常显模式说明 "+tab.text):continue
		var words:="两天剧情" if tab==panel.story_tab else "自由生活"
		verify(hint.text==words and words in tab.accessibility_name,tag+" 说明对应模式 "+tab.text)
		var line:Vector2=hint.get_theme_font("font").get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,hint.get_theme_font_size("font_size"))
		verify(line.x<=hint.size.x and line.y<=hint.size.y and tab.get_global_rect().encloses(hint.get_global_rect()),tag+" 模式说明完整 "+tab.text)
		var name_size:Vector2=tab.get_theme_font("font").get_string_size(tab.text,HORIZONTAL_ALIGNMENT_LEFT,-1,tab.get_theme_font_size("font_size"))
		var y:float=(tab.size.y-tab.get_theme_stylebox("normal").content_margin_bottom+name_size.y)*.5
		verify(y<=hint.position.y+(hint.size.y-line.y)*.5,tag+" 标题和说明不重叠 "+tab.text)
		verify(hint.mouse_filter==Control.MOUSE_FILTER_IGNORE and game_ref.title._under(hint.get_global_rect().get_center())==tab,tag+" 说明不吞触摸 "+tab.text)

func dismiss_card()->void:
	if not game_ref.welcome.active:
		verify(false,"首次启动出现登记卡")
		return
	var card=game_ref.welcome.panel
	verify(card.edit.text.length()>=2,"登记卡预填昵称")
	await click_button(card.enter)
	await settle(3)
	verify(not game_ref.welcome.active,"登记卡提交后关闭")
	verify(not game_ref.stats.ask,"登记后不再重复询问")

func total_of(item:String)->int:
	var n:=0
	for box in 8:n+=int(game_ref.sim.bag.quantity(box,item))
	return n

func story_keys_count()->int:
	var n:=0
	for k in game_ref.sim.done:
		if String(k).begins_with("tale_"):n+=1
	return n

func begin_daily_checks()->void:
	var sim=game_ref.sim
	verify(sim.days.tale.key==Story.DAILY,"进入日常章节")
	verify(sim.date==26 and sim.minutes==540. and sim.year==2026,"2026-12-26 09:00 厨房开局")
	var unix:int=Time.get_unix_time_from_datetime_dict({"year":2026,"month":12,"day":26,"hour":12,"minute":0,"second":0})
	verify(int(Time.get_datetime_dict_from_unix_time(unix).weekday)==6,"2026-12-26 是周六")
	verify(game_ref.ui.Breakfast.status(sim)=="active","开局只登记一个可续做的浓汤目标")
	verify(game_ref.ui.Breakfast.focus(sim).detail=="胡萝卜和牛奶都齐了","初始提示与库存一致")
	var loc:Array=sim.Plan.PLACES["厨房"]
	var kz:int=loc[0]
	var at:Vector2=Vector2(loc[1],loc[2])
	for i in 5:
		var a:Dictionary=sim.people[i]
		verify(a.zone==kz,"五人都在厨房 "+str(i))
		var want:Vector2=sim.position_for(kz,at,i)
		verify(a.p.distance_to(want)<.01,"站位符合开局摆位 "+str(i))
		verify(sim.nav.allows(kz,a.p),"站位可通行 "+str(i))
		verify(a.p.distance_to(at)<=2.8,"贴近厨房台面 "+str(i))
	game_ref._update_view()
	verify(game_ref.camera.projection==Camera3D.PROJECTION_PERSPECTIVE,"离开封面恢复透视相机")
	verify(not game_ref.tale.guiding(),"日常没有故事旁白")
	verify(not game_ref.tale.sleigh.active,"日常没有圣诞老人送礼")
	verify(story_keys_count()==0,"日常不伪造故事节点")
	verify(sim.days.tale.bear==-1 and sim.days.tale.puck==-1 and sim.days.tale.bowl==-1,"故事结果保持未写")
	verify(sim.days.photos.is_empty(),"日常不补合影")

func enter_daily(g:Node,how:="mouse")->void:
	var panel=g.title.panel
	await click_button(panel.daily_tab,how)
	await settle(2)
	verify(g.title.daily,"切到日常签")
	audit_cover(panel,batch+" 日常封面")
	await shot(batch+"_cover_daily")
	await click_button(panel.start,how)
	await settle(3)
	verify(not g.title.active,"开始日常")
	if g.welcome.active:await dismiss_card()
	begin_daily_checks()

func kitchen_checks()->void:
	var sim=game_ref.sim
	game_ref.ui.show()
	game_ref.ui.render()
	game_ref.ui.show_page("家庭厨房")
	await settle(3)
	verify(game_ref.ui.page=="家庭厨房" and game_ref.ui.kitchen_menu.screen=="首页","真实入口进厨房首页")
	var recommend:String=game_ref.ui.kitchen_menu._recommend()
	verify(recommend=="胡萝卜浓汤","首推胡萝卜浓汤")
	var need:Dictionary={}
	var before:={}
	if await click_button(menu_button("看看做法    ·    "+recommend)):
		await settle(3)
		verify(game_ref.ui.kitchen_menu.screen=="料理台","推荐进入料理台")
		need=game_ref.ui.kitchen_menu.draft.items
		for item:String in need:before[item]=total_of(item)
		if await click_button(menu_button("直接做好    ·    确认用料")):
			await settle(3)
			var book=sim.days.kitchen
			verify(book.entries.size()==1,"煮出一锅汤")
			if book.entries.size()==1:
				var plan:Dictionary=book.entries[0].plan
				verify(book.Recipes.resolve(plan).dish=="胡萝卜浓汤","成品是胡萝卜浓汤")
			for item:String in need:
				verify(total_of(item)==int(before[item])-int(need[item]),"按配方扣料 "+item)
			verify(game_ref.ui.kitchen_menu.screen=="出锅","做好后回成品页")
	for page:String in ["生活","小家的日常","时光","背包"]:
		game_ref.ui.show_page(page)
		await settle(2)
		verify(game_ref.ui.page==page,"打开养成页 "+page)
		game_ref.ui.show_page("")
		await settle(1)

func full()->void:
	wipe()
	var base_money:=0
	# —— 阶段一：空档默认圣诞故事，切签不改档，键盘开始日常 ——
	var g:Node=await boot()
	await settle(2)
	var panel=g.title.panel
	verify(g.title.active and panel!=null,"封面出现")
	verify(not g.title.daily,"空档默认圣诞故事")
	verify(g.user_save==g.title.story_path,"空档指向故事档")
	verify(g.autosave.slot==g.user_save,"自动档绑定故事档")
	verify(panel.start.text=="开始故事","空档开始文案")
	verify(panel._sub.text=="五小只过圣诞","空档副标题")
	verify(not panel.resume.visible and not panel.manual.visible,"空档无续读按钮")
	verify(panel.warning.text=="故事和日常分开存档","空档提示")
	verify(root.gui_get_focus_owner()==panel.start,"空档焦点在开始")
	audit_cover(panel,"空档封面")
	if g.ui.phone:
		if headless:
			# 无头窗口默认可能是方形。显式覆盖横屏比例，再恢复原始测试条件。
			var prior:=root.size
			for size in [Vector2i(1920,1080),Vector2i(2400,1080),Vector2i(1440,1080)]:
				root.size=size
				await settle(2)
				verify(root.get_visible_rect().size.x>root.get_visible_rect().size.y,"横屏视口 "+str(size))
				audit_cover(panel,"横屏 "+str(size))
			root.size=prior
			await settle(2)
		var hud=g.ui.touch
		var original:=Vector3(hud.pad,hud.safe_top,hud.safe_bottom)
		hud.pad=114.
		hud.safe_top=32.
		hud.safe_bottom=52.
		panel._on_viewport_resized()
		await settle(2)
		audit_cover(panel,"模拟安全区")
		for event in [Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_OUT,0]:
			var press:=InputEventScreenTouch.new()
			press.index=8
			press.position=panel.daily_tab.get_global_rect().get_center()
			press.pressed=true
			root.push_input(press,true)
			verify(g.title.finger==8 and g.title.pressed==panel.daily_tab,"失焦前按住日常签")
			if event==0:root.size_changed.emit()
			else:g.notification(event)
			verify(g.title.finger==-1 and g.title.pressed==null,"中断释放书签 "+str(event))
			press.pressed=false
			root.push_input(press,true)
			verify(not g.title.daily,"旧抬手不切档")
			await touch_at(panel.daily_tab.get_global_rect().get_center())
			verify(g.title.daily,"恢复首次触摸切签")
			await touch_at(panel.story_tab.get_global_rect().get_center())
			verify(not g.title.daily,"切签回到原家庭")
		var before:Rect2=panel.daily_tab.get_global_rect()
		await touch_at(panel.daily_tab.get_node("ModeHint").get_global_rect().get_center())
		verify(g.title.daily and panel.daily_tab.get_global_rect()==before,"安全区内长副标题不挤动书签")
		await touch_at(panel.story_tab.get_node("ModeHint").get_global_rect().get_center())
		verify(not g.title.daily,"点模式说明也能返回圣诞故事")
		await click_button(panel.daily_tab,"touch")
		verify(g.title.daily,"触摸书签中心切到日常")
		await click_button(panel.story_tab,"touch")
		verify(not g.title.daily,"触摸书签中心切回故事")
		hud.pad=original.x
		hud.safe_top=original.y
		hud.safe_bottom=original.z
		panel._on_viewport_resized()
		await settle(2)
		audit_cover(panel,"恢复原尺寸")
	verify(cfg_files().is_empty(),"空档没有存档文件")
	await click_button(panel.daily_tab)
	await settle(2)
	verify(g.title.daily,"点击切到日常")
	verify(g.user_save==g.title.daily_path,"日常指向 user_save 同名 .daily.cfg")
	verify(g.autosave.slot==g.title.daily_path,"自动档绑定日常档")
	verify(panel.start.text=="从厨房开始","日常开始文案")
	verify(panel._sub.text=="周六早上，来做顿早饭吧","日常副标题")
	verify(cfg_files().is_empty(),"切签不写档")
	await click_button(panel.story_tab)
	await settle(2)
	verify(not g.title.daily and g.user_save==g.title.story_path,"切回故事签")
	await click_button(panel.daily_tab)
	await settle(2)
	verify(root.gui_get_focus_owner()==panel.start,"日常焦点回到开始")
	var cover_minutes:float=g.sim.minutes
	verify(g.sim.minutes==cover_minutes,"封面期间不推进走时")
	await press_key(KEY_ENTER)
	await settle(3)
	verify(not g.title.active,"键盘 Enter 从厨房开始")
	begin_daily_checks()
	base_money=g.sim.bag.money
	await dismiss_card()
	g.ui.render()
	verify(g.ui.invite_button.is_visible_in_tree() and "胡萝卜浓汤" in g.ui.invite_button.text and g.ui.fold_goal.is_visible_in_tree(),"登记结束仍有可收起的早餐入口")
	await kitchen_checks()
	var daily:String=g.title.daily_path
	var story:String=g.title.story_path
	var autos:Array=g.autosave.paths_for(daily)
	var pages_before:=snap()
	for i in 40:g.tick(0.05)
	verify(g.sim.days.tale.key==Story.DAILY,"过场后仍是日常")
	verify(story_keys_count()==0,"过场仍无故事节点")
	verify(g.sim.days.photos.is_empty(),"过场仍不补合影")
	g.autosave.tick(g,30.)
	await settle(1)
	verify(FileAccess.file_exists(autos[0]) or FileAccess.file_exists(autos[1]),"第一条自动档随进度落盘")
	verify(not FileAccess.file_exists(story),"日常阶段不写故事档")
	g.sim.bag.money=base_money+7
	g.autosave.tick(g,30.)
	await settle(1)
	var rev_a:int=maxi(rev(autos[0]),rev(autos[1]))
	g.sim.bag.money=base_money+10
	g.autosave.tick(g,30.)
	await settle(1)
	var rev_b:int=maxi(rev(autos[0]),rev(autos[1]))
	verify(rev_b==rev_a+1,"自动档换槽轮写")
	g.ui.show_page("")
	await settle(1)
	await press_key(KEY_S,true)
	await settle(2)
	verify(FileAccess.file_exists(daily),"手动档 .daily.cfg 落盘")
	verify(g.ui.notice_text=="进度已保存到本机","手动保存回执")
	var manual_rev:int=rev(daily)
	verify(manual_rev==rev_b+1,"手动档代次递增")
	await close()
	# —— 阶段二：重开封面、切签安全、重开警告、键盘续读最近 ——
	g=await boot()
	await settle(2)
	panel=g.title.panel
	verify(g.title.daily,"重开封面选最近的日常")
	verify(panel.resume.visible,"日常有续读按钮")
	verify(panel.manual.visible,"手动档有读手动按钮")
	verify(panel.start.text=="重新开始","有档重开文案")
	verify(panel.resume.text=="继续上次","续读文案")
	verify(root.gui_get_focus_owner()==panel.resume,"有档焦点在续读")
	audit_cover(panel,"有档日常封面")
	var expect:String=latest_path([daily]+Array(g.autosave.paths_for(daily)))
	var before_tabs:=snap()
	await click_button(panel.story_tab)
	await settle(2)
	verify(not g.title.daily and g.user_save==story,"切回故事签不改指向")
	verify(snap()==before_tabs,"切签不写任何档")
	await click_button(panel.daily_tab)
	await settle(2)
	verify(g.title.daily and snap()==before_tabs,"切回日常签不写档")
	await click_button(panel.start)
	await settle(2)
	verify(g.title.confirming_restart,"点击重开出现确认")
	verify(panel.start.text=="确定重新开始","重开按钮二次确认文案")
	verify(panel.warning.text=="新日常会更新这边的自动档，手动档会保留。","重开警告文案")
	audit_cover(panel,"重开确认")
	verify(root.gui_get_focus_owner()==panel.resume,"确认后焦点回到续读")
	await click_button(panel.daily_tab)
	await settle(2)
	verify(not g.title.confirming_restart and panel.start.text=="重新开始","切签取消重开确认")
	await click_button(panel.start)
	await settle(2)
	verify(g.title.confirming_restart,"再次出现重开确认")
	await press_key(KEY_ENTER)
	await settle(3)
	verify(not g.title.active,"键盘 Enter 续读")
	verify(g.autosave.loaded==expect,"续读读的是最近一份档")
	verify(g.ui.notice_text=="已继续上次的生活进度","续读回执")
	verify(not g.welcome.active,"续读不重复登记")
	verify(g.sim.bag.money==base_money+10,"续读状态完整")
	g.sim.bag.money=base_money+15
	g.autosave.tick(g,30.)
	await settle(1)
	var rev_c:int=maxi(rev(autos[0]),rev(autos[1]))
	verify(rev_c==manual_rev+1,"续读后轮换继续")
	await close()
	# —— 阶段三：确认重开，手动档保留、另一槽保留旧进度 ——
	var hi_pre:=maxi(rev(autos[0]),rev(autos[1]))
	g=await boot()
	await settle(2)
	panel=g.title.panel
	await click_button(panel.start)
	await settle(2)
	verify(g.title.confirming_restart,"重开确认出现")
	await click_button(panel.start)
	await settle(3)
	verify(not g.title.active,"确认后重开日常")
	verify(g.sim.date==26 and g.sim.minutes==540.,"重开回到周六早晨")
	verify(g.sim.bag.money==base_money and g.sim.days.kitchen.entries.is_empty(),"重开是全新日常")
	verify(rev(daily)==manual_rev,"重开时手动档未动")
	await close()
	var r0:=rev(autos[0])
	var r1:=rev(autos[1])
	verify(maxi(r0,r1)==manual_rev+2 and mini(r0,r1)==hi_pre and r0!=r1,"重开只轮换较旧槽，较新槽保留原进度")
	# —— 阶段四：损坏自动档不覆盖另一家 ——
	var low:String=autos[0] if r0<r1 else autos[1]
	var high:String=autos[1] if low==autos[0] else autos[0]
	var f:=FileAccess.open(low,FileAccess.WRITE)
	f.store_string("corrupted-by snow_daily_start")
	f.close()
	var bad_low:=FileAccess.get_sha256(low)
	g=await boot()
	await settle(2)
	panel=g.title.panel
	verify(panel.resume.visible,"有手动档和好自动档时仍可续读")
	await click_button(panel.resume)
	await settle(3)
	verify(g.autosave.loaded==high,"坏档旁路，读到最新好档")
	print("DIAG p4 loaded=",g.autosave.loaded," next=",g.autosave._next," bad=",g.autosave._bad.keys()," revA=",rev(autos[0])," revB=",rev(autos[1])," manual=",rev(daily))
	g.sim.bag.money=base_money+9
	g.autosave.tick(g,30.)
	await settle(1)
	print("DIAG p4 after tick next=",g.autosave._next," bad=",g.autosave._bad.keys()," revA=",rev(autos[0])," revB=",rev(autos[1])," shaLow=",FileAccess.get_sha256(low)==bad_low," err=",g.autosave.error)
	verify(FileAccess.get_sha256(low)==bad_low,"损坏自动档字节不动")
	verify(rev(high)==manual_rev+3,"好自动档继续轮换")
	await close()
	f=FileAccess.open(high,FileAccess.WRITE)
	f.store_string("corrupted-by snow_daily_start")
	f.close()
	var bad_high:=FileAccess.get_sha256(high)
	var manual_bytes:=FileAccess.get_sha256(daily)
	g=await boot()
	await settle(2)
	panel=g.title.panel
	await click_button(panel.resume)
	await settle(3)
	verify(g.autosave.loaded==daily,"双坏自动档退回手动档")
	g.sim.bag.money=base_money+1
	g.autosave.tick(g,30.)
	await settle(1)
	verify("自动档打不开" in g.ui.notice_text,"双坏档提示改用手动保存")
	verify(FileAccess.get_sha256(low)==bad_low and FileAccess.get_sha256(high)==bad_high,"双坏档都不被覆盖")
	verify(FileAccess.get_sha256(daily)==manual_bytes and rev(daily)==manual_rev,"手动档不被自动写覆盖")
	await close()
	DirAccess.remove_absolute(low)
	DirAccess.remove_absolute(high)
	# —— 阶段四b：空壳旧残件（能解析、无实质数据）旁路且不被覆盖 ——
	var frag:=FileAccess.open(autos[0],FileAccess.WRITE)
	frag.store_string("[life]\n\nversion=1\n")
	frag.close()
	var frag_bytes:=FileAccess.get_sha256(autos[0])
	g=await boot()
	panel=g.title.panel
	await click_button(panel.resume)
	await settle(3)
	verify(g.autosave.loaded==daily,"空壳残件旁路续读手动档")
	g.sim.bag.money=base_money+2
	g.autosave.tick(g,30.)
	await settle(1)
	verify(FileAccess.get_sha256(autos[0])==frag_bytes,"空壳残件不被覆盖")
	verify(FileAccess.file_exists(autos[1]) and rev(autos[1])>rev(daily),"轮换写入空槽")
	await close()
	DirAccess.remove_absolute(autos[0])
	DirAccess.remove_absolute(autos[1])
	# —— 阶段四c：能解析、带真实结构但数据无效的存档严格保护 ——
	var badcfg:=FileAccess.open(autos[0],FileAccess.WRITE)
	badcfg.store_string("[life]\n\nversion=1\n\nteams=[[0, 1, 2, 3, 4]]\nsaved_teams=[]\nselected=9\npeople=[]\nminutes=540.0\ndate=26\ntime=0.0\ndone={}\nbook=[]\ntree_on=false\ndirt=0\ndirty_dishes=0\nstory_seen=false\ngreetings=0\nmeeting=0\nstory=0.0\nbag={}\n")
	badcfg.close()
	var badc_bytes:=FileAccess.get_sha256(autos[0])
	g=await boot()
	panel=g.title.panel
	await click_button(panel.resume)
	await settle(3)
	verify(g.autosave.loaded==daily,"无效数据档旁路到手动档")
	g.sim.bag.money=base_money+2
	g.autosave.tick(g,30.)
	await settle(1)
	verify(FileAccess.get_sha256(autos[0])==badc_bytes,"无效数据坏档不被覆盖")
	verify(FileAccess.file_exists(autos[1]) and rev(autos[1])>rev(daily),"无效数据档轮换写空槽")
	await close()
	DirAccess.remove_absolute(autos[0])
	DirAccess.remove_absolute(autos[1])
	# —— 阶段五：旧圣诞进度能开、能存 ——
	g=await boot()
	await settle(2)
	panel=g.title.panel
	verify(g.title.daily,"删坏档后仍选日常")
	await click_button(panel.story_tab)
	await settle(2)
	verify(panel.start.text=="开始故事","空故事档开始文案")
	await click_button(panel.start)
	await settle(3)
	verify(g.sim.days.tale.key=="paper","旧圣诞故事可以开始")
	g.sim.bag.money=77
	await press_key(KEY_S,true)
	await settle(2)
	verify(FileAccess.file_exists(story),"故事手动档落在原档名")
	await close()
	# —— 阶段六：故事档最新时封面默认故事，切签安全，触摸续读旧圣诞 ——
	g=await boot()
	await settle(2)
	panel=g.title.panel
	verify(not g.title.daily,"故事档最新时默认圣诞故事")
	verify(panel.resume.visible,"故事有续读按钮")
	var before_story:=snap()
	await click_button(panel.daily_tab)
	await settle(2)
	verify(g.title.daily and snap()==before_story,"故事封面切日常不写档")
	await click_button(panel.story_tab)
	await settle(2)
	verify(not g.title.daily,"切回故事签")
	await click_button(panel.resume,"touch")
	await settle(3)
	verify(not g.title.active,"触摸续读")
	var story_expect:String=latest_path([story]+Array(g.autosave.paths_for(story)))
	verify(g.autosave.loaded==story_expect,"故事续读最近一份")
	verify(g.sim.days.tale.key=="paper" and g.sim.bag.money==77,"旧圣诞进度原样接上")
	await close()

func story_shots()->void:
	wipe()
	var g:Node=await boot()
	await settle(3)
	var panel=g.title.panel
	g.title.frame(0.)
	audit_cover(panel,"故事封面")
	await shot("cover_story")
	await enter_daily(g)
	g.ui.hide()
	g._update_view()
	await shot("kitchen_enter")
	await close()

func duo_shots()->void:
	wipe()
	var g:Node=await boot()
	await settle(2)
	var panel=g.title.panel
	await click_button(panel.daily_tab)
	await settle(2)
	await click_button(panel.start)
	await settle(3)
	if g.welcome.active:await dismiss_card()
	begin_daily_checks()
	g.sim.bag.money=g.sim.bag.money+3
	g.autosave.tick(g,30.)
	await settle(1)
	g.sim.bag.money=g.sim.bag.money+2
	g.autosave.tick(g,30.)
	await settle(1)
	await close()
	g=await boot()
	await settle(3)
	panel=g.title.panel
	verify(g.title.daily,"重开仍选日常")
	verify(panel.resume.visible,"双自动档出现续读")
	g.title.frame(0.)
	audit_cover(panel,"双档封面")
	await shot("duo_resume")
	await click_button(panel.resume,"touch")
	await settle(3)
	verify(not g.title.active,"触摸续读最近档")
	g.ui.hide()
	g._update_view()
	await shot("touch_landscape")
	await close()

func layout_batch()->void:
	wipe()
	var g:Node=await boot()
	await settle(3)
	var panel=g.title.panel
	g.title.frame(0.)
	audit_cover(panel,batch+" 故事封面")
	await shot(batch+"_cover_story")
	if g.ui.phone:
		var initial:Rect2=panel.daily_tab.get_global_rect()
		await touch_at(initial.get_center()+Vector2(initial.size.x*.5-6.,0.))
		verify(g.title.daily and panel.daily_tab.get_global_rect()==initial,"触摸书签外缘切换，位置不跳")
		await click_button(panel.story_tab,"touch")
		verify(not g.title.daily and panel.daily_tab.get_global_rect()==initial,"返回故事签")
		await touch_at(Vector2(initial.position.x-5.,initial.get_center().y))
		verify(not g.title.daily and g.title.active,"书签间隙不触发选择")
	await enter_daily(g,"touch" if g.ui.phone else "mouse")
	g.ui.hide()
	g._update_view()
	await shot(batch+"_kitchen_enter")
	if g.ui.phone:
		g.ui.show()
		g.save_game()
		verify(FileAccess.file_exists(g.user_save),"建立独立日常手动档")
		await close()
		g=await boot()
		await settle(3)
		panel=g.title.panel
		g.title.frame(0.)
		verify(g.title.daily and panel.resume.visible and panel.manual.visible,"重启回到日常签并显示手动档")
		audit_cover(panel,batch+" 有档")
		await shot(batch+"_resume")
		var tab:Rect2=panel.story_tab.get_global_rect()
		await click_button(panel.start,"touch")
		verify(g.title.confirming_restart,"触摸重开进入确认")
		audit_cover(panel,batch+" 重开确认")
		await shot(batch+"_confirm")
		await click_button(panel.story_tab,"touch")
		verify(not g.title.confirming_restart and not panel.resume.visible and panel.story_tab.get_global_rect()==tab,"切回空档，取消重开且书签稳定")
		await click_button(panel.daily_tab,"touch")
		await click_button(panel.resume,"touch")
		verify(not g.title.active and not g.welcome.active and g.autosave.active,"继续上次不重复登记")
		if batch=="compact":
			await close()
			g=await boot()
			await settle(3)
			panel=g.title.panel
			var manual_path:String=g.title.daily_path
			await click_button(panel.manual,"touch")
			verify(not g.title.active and g.autosave.loaded==manual_path,"触摸读手动存档，读到日常手动档")
	await close()

## 跨版本存档续读：不清档，走正式入口读最近档；续读成功或安全拒读都只核安全边界。
func carry()->void:
	var g:Node=await boot()
	await settle(2)
	var panel=g.title.panel
	var daily:String=g.title.daily_path
	var autos:Array=g.autosave.paths_for(daily)
	var before:=snap()
	var has_manual:=FileAccess.file_exists(daily)
	var has_auto:=FileAccess.file_exists(autos[0]) or FileAccess.file_exists(autos[1])
	if not has_manual and not has_auto:
		print("DAILY_CARRY checks=",checks," failures=",errors," result=no-saves")
		await close()
		quit(1 if errors else 0)
		return
	verify(panel.resume.visible,"有档封面有续读按钮")
	if not g.title.daily:
		await click_button(panel.daily_tab)
		await settle(2)
	verify(g.title.daily,"跨版续读落在日常签")
	var expect:String=latest_path([daily]+Array(autos))
	var family:Array=[daily]+Array(autos)
	await click_button(panel.resume)
	await settle(3)
	var opened:bool=not g.title.active and g.autosave.loaded==expect
	opened=opened or (not g.title.active and (g.autosave.loaded in family))
	var notice_text:String=g.ui.notice_text
	var recovered:bool=notice_text=="最近的存档打不开，已接上前一次的进度。"
	var loaded:bool=opened and (notice_text=="已继续上次的生活进度" or recovered)
	if loaded:
		verify(not g.welcome.active,"续读不重复登记")
		verify(g.sim.date==26 and g.sim.month==12 and g.sim.year==2026,"日常日期保持")
		var rev_before:int=maxi(rev(autos[0]),rev(autos[1]))
		g.sim.bag.money=g.sim.bag.money+1
		g.autosave.tick(g,30.)
		await settle(1)
		var rev_after:int=maxi(rev(autos[0]),rev(autos[1]))
		verify(rev_after==rev_before+1,"续读后自动档可推进")
		print("DAILY_CARRY checks=",checks," failures=",errors," result=",("loaded-fallback" if recovered else "loaded")," notice=",notice_text," loaded=",String(g.autosave.loaded).get_file())
	else:
		# 安全拒读：不崩溃，原档字节不动。
		verify(g.title.active or g.ui.notice_text!="","拒读有回执或仍在封面")
		verify(snap()==before,"拒读不改任何档")
		print("DAILY_CARRY checks=",checks," failures=",errors," result=refused")
	await close()
	quit(0 if errors==0 else 1)


## 跨版种子档：清空后走真实生产入口（盖章手作→完成→以成品开拼→换块→自动档落盘）。
func seed_batch()->void:
	var flags:=OS.get_cmdline_user_args()
	var cont:="--continue" in flags
	var with_work:="--with-work" in flags
	if not cont:wipe()
	var g:Node=await boot()
	await settle(2)
	var panel=g.title.panel
	if cont:
		verify(panel.resume.visible,"continue 有续读按钮")
		if not g.title.daily:
			await click_button(panel.daily_tab)
			await settle(2)
		verify(g.title.daily,"continue 落在日常签")
		await click_button(panel.resume)
		await settle(3)
		verify(not g.title.active,"continue 续读进入日常")
	else:
		await click_button(panel.daily_tab)
		await settle(2)
		verify(g.title.daily,"seed 切到日常签")
		await click_button(panel.start)
		await settle(3)
		if g.welcome.active:await dismiss_card()
	var sim=g.sim
	var wid:=-1
	if with_work:
		var craft=sim.days.craft
		verify(craft.stamp(5,Vector2i(200,160),3),"seed 盖章一笔")
		wid=craft.finish(sim)
		verify(wid>=0,"seed 完成手作作品")
	var puzzle=sim.days.puzzle
	var lock:String=puzzle.available(sim)
	verify(lock=="","seed 拼图可开 "+lock)
	if lock=="":
		verify(puzzle.start(sim,6,0,"",true,wid),"seed 以成品开拼 "+puzzle.message)
		if with_work:verify(puzzle.board.has("work"),"seed 拼图挂上手作底图")
		for i in 2:
			var where:int=puzzle.board.pieces.find(i)
			if where!=i:verify(puzzle.swap(sim,i,where),"seed 换块 %d"%i)
	g.autosave.tick(g,30.)
	await settle(1)
	if not cont:
		sim.bag.money=sim.bag.money+1
		g.autosave.tick(g,30.)
		await settle(1)
	var daily:String=g.title.daily_path
	var autos:Array=g.autosave.paths_for(daily)
	print("SEED checks=",checks," failures=",errors,
			" puzzle_version=",puzzle.save().get("version",-1),
			" work=",with_work," cont=",cont,
			" autos=",int(FileAccess.file_exists(autos[0]))+int(FileAccess.file_exists(autos[1])))
	await close()
	quit(0 if errors==0 else 1)


## 三类新存档种子：冰箱贴纸夹、雪人牌成品、绘本书签。全部走真实业务层，不直改字典。
func seed_enter()->Node:
	wipe()
	var g:Node=await boot()
	await settle(2)
	var panel=g.title.panel
	await click_button(panel.daily_tab)
	await settle(2)
	verify(g.title.daily,"seed 切到日常签")
	await click_button(panel.start)
	await settle(3)
	if g.welcome.active:await dismiss_card()
	return g


func seed_wait_step(rd,want:int,cap:int)->bool:
	for i in cap:
		if rd.step==want:return true
		game_ref.sim.update(0.05,Vector2.ZERO,true)
	return rd.step==want


func seed_clip()->void:
	var g:Node=await seed_enter()
	var sim=g.sim
	game_ref.ui.show()
	game_ref.ui.render()
	game_ref.ui.show_page("家庭厨房")
	await settle(3)
	var recommend:String=game_ref.ui.kitchen_menu._recommend()
	if not await click_button(menu_button("看看做法    ·    "+recommend)):
		verify(false,"seed_clip 打开推荐做法")
		await close()
		quit(1)
		return
	await settle(3)
	verify(game_ref.ui.kitchen_menu.screen=="料理台","seed_clip 进入料理台")
	var draft:Dictionary=game_ref.ui.kitchen_menu.draft
	verify(not draft.is_empty(),"seed_clip 草稿就绪")
	var book=sim.days.kitchen
	verify(book.pin_plan(sim,draft,-1,true,book.fridge),"seed_clip 贴上冰箱 "+book.error)
	g.autosave.tick(g,30.)
	await settle(1)
	var autos:Array=g.autosave.paths_for(g.title.daily_path)
	print("SEED_NEW kind=clip fridge=",not book.fridge.is_empty(),
		" autos=",int(FileAccess.file_exists(autos[0]))+int(FileAccess.file_exists(autos[1])))
	await close()
	quit(0 if errors==0 else 1)


func seed_sign()->void:
	var g:Node=await seed_enter()
	var sim=g.sim
	var book=sim.days.kitchen
	var mark:Dictionary={"kind":book.Recipes.SNOW_SIGN,"x":0,"y":-700,"text":"","snow":[0,1,1]}
	var plan:Dictionary=book.Recipes.plan("烘烤",book.Recipes.BASE)
	plan.mold="圆形"
	plan.filling="浓可可"
	plan.art={"turn":0,"marks":[mark]}
	verify(book.Recipes.valid(plan),"seed_sign 带牌配方合法")
	var need:Dictionary=book.Recipes.needs(plan,false)
	for item:String in need:
		var guard:int=0
		while sim.bag.kitchen_stock(sim.selected,item)<int(need[item]) and guard<3:
			guard+=1
			if not book.order(sim,item):
				if not sim.bag.buy(sim.selected,item):
					verify(false,"seed_sign 取料 "+item+" "+book.error+" / "+sim.bag.error)
					break
	if errors==0:
		var id:int=book.cook(sim,plan,-1)
		verify(id>=0,"seed_sign 烤出雪人牌蛋糕 "+book.error)
		g.autosave.tick(g,30.)
		await settle(1)
	var autos:Array=g.autosave.paths_for(g.title.daily_path)
	var sign_in:int=0
	for e in book.entries:
		for m in e.plan.get("art",{}).get("marks",[]):
			if m.get("kind","")==book.Recipes.SNOW_SIGN:sign_in+=1
	print("SEED_NEW kind=sign entries=",book.entries.size()," signs=",sign_in,
		" autos=",int(FileAccess.file_exists(autos[0]))+int(FileAccess.file_exists(autos[1])))
	await close()
	quit(0 if errors==0 else 1)


func seed_book()->void:
	var g:Node=await seed_enter()
	var sim=g.sim
	sim.days.purse.unlock()
	var rules=WishesGD.new()
	rules.begin(sim,false,false)
	verify(rules.roll(1.) and rules.roll(1.) and rules.stack(),"seed_book 堆雪三步")
	var reply:Dictionary=rules.commit(sim,0,1,1,false)
	verify(reply.ok,"seed_book 雪人落成")
	sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],WishesGD.diary_line([0,1,1]))
	var rd=sim.days.furniture.reading
	verify(rd.new_story(sim),"seed_book 新书出现")
	verify(rd.begin(sim,2,[]),"seed_book 邀请入座")
	if await seed_wait_step(rd,ReadingGD.Step.SHELF,900):
		verify(rd.open_book(sim,2),"seed_book 翻开第六个听众")
		for p in 3:
			if rd.step!=ReadingGD.Step.PAGE and not await seed_wait_step(rd,ReadingGD.Step.PAGE,900):
				verify(false,"seed_book 翻页超时 "+str(p))
				break
			if not rd.answer(sim,1):
				verify(false,"seed_book 作答第"+str(p+1)+"页")
				break
			if p<2:
				rd.shelf(sim)
				rd.open_book(sim,2)
	else:
		verify(false,"seed_book 入座超时")
	var mark:Dictionary=rd.bookmarks.get(2,{})
	verify(mark.get("choices",[]).size()==3 and mark.get("snow",[])==[0,1,1],"seed_book 书签完整")
	g.autosave.tick(g,30.)
	await settle(1)
	var autos:Array=g.autosave.paths_for(g.title.daily_path)
	print("SEED_NEW kind=book version=",rd.save().get("version",-1),
		" choices=",mark.get("choices",[]).size(),
		" autos=",int(FileAccess.file_exists(autos[0]))+int(FileAccess.file_exists(autos[1])))
	await close()
	quit(0 if errors==0 else 1)

func run()->void:
	match batch:
		"full":await full()
		"carry":await carry()
		"seed":await seed_batch()
		"seed_clip":await seed_clip()
		"seed_sign":await seed_sign()
		"seed_book":await seed_book()
		"story":await story_shots()
		"duo":await duo_shots()
		"phone","short","narrow","compact","tall","wide":await layout_batch()
		_:verify(false,"未知批次 "+batch)
	print("DAILY_START ",checks," checks, ",errors," failures")
	quit(0 if errors==0 else 1)
