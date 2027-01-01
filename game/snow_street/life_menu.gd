extends CanvasLayer
const Sim=preload("res://snow_street/life_state.gd")
const Art=preload("res://snow_street/life_art.gd")
const Breakfast=preload("res://snow_street/breakfast.gd")
const FOLDED_GOAL:="已收起，可以从「生活」接着做。"
const PAGES=["出发","编队","待办","衣橱","背包","采买","生活","时光"]
const WIDE_PAGES=["时光","衣橱","编队","待办","背包","出发","生活","采买","房间布置","家庭日记","家庭厨房","后院菜园","伙伴心情","河畔时光","小家的日常","共同回忆","周末集市","手工台","家居布置","家门信箱","家庭游戏","青岚常客","冬日日历","小家音乐会","电视机","雪地寻脚印","客厅照片墙"]
var wall_menu:=preload("res://snow_street/photo_wall_menu.gd").new()
var concert_menu:=preload("res://snow_street/family_concert_menu.gd").new()
var household:=preload("res://snow_street/household_pages.gd").new()
var pockets:=preload("res://snow_street/family_pockets.gd").new()
var daily:=preload("res://snow_street/daily_pages.gd").new()
var calendar_menu:=preload("res://snow_street/family_calendar_menu.gd").new()
var tea_menu:=preload("res://snow_street/tea_neighbours_menu.gd").new()
var games_menu:=preload("res://snow_street/home_games_menu.gd").new()
var mail_menu:=preload("res://snow_street/family_mail_menu.gd").new()
var bonds_menu:=preload("res://snow_street/family_bonds_menu.gd").new()
var market_menu:=preload("res://snow_street/weekend_market_menu.gd").new()
var craft_menu:=preload("res://snow_street/family_craft_menu.gd").new()
var furniture_menu:=preload("res://snow_street/family_furniture_menu.gd").new()
var river_menu:=preload("res://snow_street/river_menu.gd").new()
var habits_menu:=preload("res://snow_street/friend_habits_menu.gd").new()
var family_pages:=preload("res://snow_street/family_pages.gd").new()
var garden_menu:=preload("res://snow_street/patch_garden_menu.gd").new()
var kitchen_menu:=preload("res://snow_street/kitchen_menu.gd").new()
const BOXES=["Nobi","Bobo","Bibi","Banban","Yesbi","公共包","冰箱","餐桌"]
var game
var phone:=OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or "--touch-preview" in OS.get_cmdline_user_args()
var touch:=preload("res://snow_street/touch_hud.gd").new()
var sim:Sim
var page:=""
var shop:="便利店"
var origin:=0
var dest:=5
var roster:=[]
var tools:=[]
const MenuArt=preload("res://snow_street/menu_art.gd")
var orders:=preload("res://snow_street/order_sheet.gd").new()
const Meal=preload("res://snow_street/shared_meal.gd")
const Journal=preload("res://snow_street/journal_page.gd")
const Entries=preload("res://snow_street/journal_entries.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const Warm=preload("res://snow_street/ui/warm_ui.gd")
const WarmIcon=preload("res://snow_street/ui/warm_icons.gd")
var journal_shade:=ColorRect.new()
const AlbumView=preload("res://snow_street/album_view.gd")
var index_page:=VBoxContainer.new()
var letterhead:=TextureRect.new()
var display_font:Font=Folio.Marker
var book:Paper
var edge:StyleBoxEmpty
var panel:=PanelContainer.new()
var content:=VBoxContainer.new()
var badge:Label
var current:Label
var height:Label
var slider:=HSlider.new()
var pause_button:Button
var sig:=""
var refreshing:=false
var preset:=0
var clock_label:Label
var row:HBoxContainer
var append:=false

const Paper=preload("res://snow_street/winter_paper.gd")
var regular:Font=preload("res://snow_street/winter_fonts.gd").face()
var bold:Font=preload("res://snow_street/winter_fonts.gd").face(true)
var drawer:=preload("res://snow_street/daily_drawer.gd").new()
var page_motion:Tween
var visible_page:=""
var section_name:="心愿"
var showing_eve_notes:=false
var snow_hint:Label
var photo_ix:=0
var album_viewer:CanvasLayer
var album_scroll_saved:=0
var album_layout:=0
var album_return_page:=""
var album_return_section:=""
var post:Button
var tip:Button
var last_offer:=""
var hint_motion:Tween
var motion_off:=false
var displayed:=""
var previous_hero:=-1
var expanded:=false
var compact:Button
var tray:=Control.new()
var bottom:=CenterContainer.new()
var invite_button:Button
var fold_goal:Button
var _goal_snapshot:Array=[]
var prompt:Button
var placement:=-1
var shelf:=preload("res://snow_street/winter_shelf.gd").new()
var speaker:PanelContainer
var words:Label
var _subtitle:=preload("res://snow_street/subtitle_flow.gd").new()
var speech_id:=-1
var speech_text:=""
var notice_label:Label
var notice_text:=""
var notice_until:=0.

func toggle_menu()->void:
	if album_view_open():close_album_view(false)
	game.interrupt_moment()
	show()
	if page!="":show_page("")
	expanded=not expanded
	if expanded:drawer.open()
	sync_tray()

func sync_tray()->void:
	tray.visible=expanded
	drawer.drawer.visible=expanded
	compact.visible=not expanded and page==""
	bottom.position.y=653 if expanded else 740
	# 点开侧页时就交还操作区，不能等下一次场景刷新才让出右下角。
	if expanded or page!="":
		bottom.hide()
		prompt.hide()
		invite_button.hide()
		fold_goal.hide()
		if phone and is_instance_valid(touch.actions):
			touch.actions.hide()
			if "touch_walk" in game:game.touch_walk.frame(game)


func style(color:String,pad:=10)->StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=Color(color)
	box.set_corner_radius_all(18)
	box.content_margin_left=pad
	box.content_margin_right=pad
	box.content_margin_top=8
	box.content_margin_bottom=8
	box.corner_detail=14
	box.anti_aliasing=true
	var bg:=Color(color)
	if bg.a>0.5:
		box.border_color=Color("946d4926")
		box.border_width_bottom=2
	return box

func label(parent:Node,text:String,size:=16,color:="532f2b")->Label:
	var l:=Label.new()
	l.text=text
	l.add_theme_font_override("font",regular)
	var pt:=size
	if phone and (page=="手帐" or page in WIDE_PAGES):
		pt=maxi(size,23)
	elif size>=16:
		pt=maxi(size,18) if size<=16 else size+1
	l.add_theme_font_size_override("font_size",pt)
	l.add_theme_color_override("font_color",Color(color))
	parent.add_child(l)
	return l

func spring(node:Control,zoom:float,angle:=0.,seconds:=.17):
	if motion_off:return
	var old:Tween=node.get_meta("tween") if node.has_meta("tween") else null
	if old and old.is_valid():old.kill()
	node.pivot_offset=node.size*.5
	var anim:=node.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	node.set_meta("tween",anim)
	anim.tween_property(node,"scale",Vector2.ONE*zoom,seconds)
	anim.tween_property(node,"rotation",angle,seconds)

func button(parent:Node,text:String,fn:Callable,active:=false,size:=16)->Button:
	var b:=Button.new()
	b.text=text
	# 让从纸签和整行按钮上开始的滑动也能交给上层滚动框，轻点仍由按钮处理。
	if phone and parent!=self and (content==parent or (content!=null and content.is_ancestor_of(parent))):
		b.mouse_filter=Control.MOUSE_FILTER_PASS
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",bold if active else regular)
	b.add_theme_font_size_override("font_size",maxi(25,size+2) if phone and (page=="手帐" or page in WIDE_PAGES) else (maxi(21,size+3) if size<=18 else size+2))
	b.custom_minimum_size.y=58 if phone else 46
	if phone and (page=="手帐" or page in WIDE_PAGES):b.custom_minimum_size.y=76
	b.add_theme_color_override("font_color",Color(Paper.PAPER if active else Paper.INK))
	b.add_theme_color_override("font_hover_color",Color("79292e"))
	b.add_theme_color_override("font_pressed_color",Color(Paper.PAPER))
	var kind:="primary" if active else Warm.infer_kind(text,false)
	Warm.dress_button(b,kind,b.get_theme_font_size("font_size"),b.custom_minimum_size.y,phone)
	b.mouse_entered.connect(func():spring(b,1.008))
	b.mouse_exited.connect(func():spring(b,1.))
	b.button_down.connect(func():spring(b,.99,0.,.077))
	b.button_up.connect(func():spring(b,1.))
	if drawer.guard and (panel.is_ancestor_of(parent) or tray.is_ancestor_of(parent) or (parent==self and fn==toggle_menu)):
		drawer.guard.bind_button(b,fn)
	else:
		b.pressed.connect(fn)
	if page=="手帐":Folio.dress(b,active,phone,size)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b

func stamp(parent:Node,role:String,index:int,fn:Callable,dimensions:Vector2)->Button:
	var b:=button(parent,"",fn)
	b.custom_minimum_size=dimensions
	for k in ["normal","hover","pressed","focus"]:b.add_theme_stylebox_override(k,StyleBoxEmpty.new())
	var patch:Paper=Paper.new().mount(b,role,regular,bold,index)
	return b

func bar(parent:Node)->HBoxContainer:
	var l:=HBoxContainer.new()
	l.add_theme_constant_override("separation",10)
	parent.add_child(l)
	return l

func setup(app:Node)->void:
	game=app
	sim=app.sim
	drawer.guard=drawer.TouchGuard.new()
	add_child(drawer.guard)
	Paper.prepare()
	compact=button(self,"≡   菜单   M",toggle_menu,true,15)
	compact.position=Vector2(20,17)
	compact.tooltip_text="队伍、出发、镜头与存档"+("" if phone else "    ·    M")
	Warm.dress_button(compact,"hud",22 if phone else 19,64 if phone else 44,phone)
	invite_button=button(self,"",_open_invitation,false,15)
	invite_button.position=Vector2(20,75)
	Warm.dress_button(invite_button,"gold",22 if phone else 18,58 if phone else 42,phone)
	invite_button.hide()
	fold_goal=button(self,"收起",_fold_goal,false,22 if phone else 15)
	fold_goal.name="FoldBreakfast"
	fold_goal.custom_minimum_size=Vector2(92,82) if phone else Vector2(62,36)
	Warm.dress_button(fold_goal,"exit",22 if phone else 17,82 if phone else 40,phone)
	fold_goal.hide()
	prompt=button(self,"",answer_moment,true,17)
	prompt.position=Vector2(495,657)
	prompt.custom_minimum_size=Vector2(290,42)
	Warm.dress_button(prompt,"primary",25 if phone else 21,62 if phone else 48,phone)
	prompt.hide()
	speaker=PanelContainer.new()
	speaker.add_theme_stylebox_override("panel",Warm.box("speaker"))
	speaker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(speaker)
	words=label(speaker,"",17)
	words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	speaker.hide()
	tray.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(tray)
	drawer.install(self)
	add_child(bottom)
	bottom.position=Vector2(0,653)
	bottom.size=Vector2(1280,38)
	bottom.mouse_filter=Control.MOUSE_FILTER_IGNORE
	current=label(bottom,"",15,Paper.PAPER)
	current.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var spacer:=StyleBoxEmpty.new()
	spacer.content_margin_left=30
	spacer.content_margin_right=30
	spacer.content_margin_top=7
	spacer.content_margin_bottom=7
	current.add_theme_stylebox_override("normal",Warm.box("hint"))
	current.add_theme_font_size_override("font_size",21 if phone else 17)
	panel.position=Vector2(884,80)
	panel.size=Vector2(372,566)
	edge=StyleBoxEmpty.new()
	edge.content_margin_left=24
	edge.content_margin_right=19
	edge.content_margin_top=15
	edge.content_margin_bottom=25
	panel.add_theme_stylebox_override("panel",edge)
	journal_shade.color=Color("211b2275")
	journal_shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	journal_shade.hide()
	add_child(journal_shade)
	add_child(panel)
	panel.resized.connect(_place_panel)
	book=Paper.new().mount(panel,"book",regular,bold)
	book.show_behind_parent=true
	var spread:=bar(panel)
	spread.name="Spread"
	spread.add_theme_constant_override("separation",30)
	spread.add_child(index_page)
	index_page.custom_minimum_size.x=240
	index_page.add_theme_constant_override("separation",9)
	var box:=VBoxContainer.new()
	box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation",13)
	spread.add_child(box)
	var head:=bar(box)
	book.title_row=head
	head.resized.connect(book.queue_redraw)
	head.custom_minimum_size.y=39
	head.add_child(letterhead)
	letterhead.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	letterhead.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	letterhead.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	letterhead.custom_minimum_size=Vector2(108,88)
	letterhead.self_modulate=Color("fff9ec")
	badge=label(head,"",20,Paper.PAPER)
	badge.add_theme_font_override("font",bold)
	badge.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	badge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	badge.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var remind:=button(head,"",toggle_wishes,false,15)
	remind.name="Remind"
	remind.size_flags_horizontal=Control.SIZE_SHRINK_END
	remind.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	daily.mount(self,head)
	var close:=button(head,"收起",show_page.bind(""),false,14)
	close.name="Close"
	close.size_flags_horizontal=Control.SIZE_SHRINK_END
	close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if phone:
		close.custom_minimum_size=Vector2(103,78)
		close.add_theme_font_size_override("font_size",24)
	var sc:=ScrollContainer.new()
	if phone:sc.scroll_deadzone=maxi(sc.scroll_deadzone,drawer.guard.SLOP)
	sc.gui_input.connect(drawer.guard.track.bind(sc))
	sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical=Control.SIZE_EXPAND_FILL
	sc.get_v_scroll_bar().add_theme_stylebox_override("grabber",style("ce8653",3))
	sc.get_v_scroll_bar().add_theme_stylebox_override("scroll",style("ffedca",3))
	Warm.dress_scroll(sc)
	box.add_child(sc)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",12)
	sc.add_child(content)
	orders.attach(box,sc)
	if phone:touch.install(self)
	panel.hide()
	notice_label=label(self,"",22 if phone else 18,Paper.PAPER)
	notice_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	notice_label.add_theme_font_override("font",bold)
	notice_label.add_theme_font_size_override("font_size",22 if phone else 18)
	notice_label.add_theme_stylebox_override("normal",Warm.box("notice"))
	notice_label.hide()
	sync_tray()
	rebuild()
	visibility_changed.connect(_on_menu_visibility_changed)
	tree_exiting.connect(_cleanup_album_viewer)

func _open_invitation()->void:
	if not invite_button.is_visible_in_tree() or expanded or page!="":return
	if Breakfast.status(sim)=="active":
		show_page("生活")
	else:open_mail("心愿" if sim.time<8. else "相约")

func _fold_goal()->void:
	if not fold_goal.is_visible_in_tree() or expanded or page!="" or Breakfast.status(sim)!="active":return
	Breakfast.set_goal(sim,"folded")
	invite_button.hide()
	fold_goal.hide()
	notice(FOLDED_GOAL)

func _show_goal(simple:bool)->void:
	if Breakfast.status(sim)!="active":
		fold_goal.hide()
		return
	var a:=sim.actor()
	var show_it:bool=simple and not panel.visible and not game.welcome.active and not game.snapping and a.zone in [1,2,3] \
		and a.tasks.is_empty() and not sim.meeting and sim.story<=0. and sim.days.night.active<0 and not sim.is_bedtime() \
		and not sim.days.games.active() and not sim.days.furniture.reading.active() and sim.days.bonds.action.is_empty() \
		and sim.days.duet.action=="" and not sim.days.tracking and Time.get_ticks_msec()*.001>=sim.flash_until
	invite_button.visible=show_it
	fold_goal.visible=show_it
	if not show_it:return
	var mark:=[sim.days.get_instance_id(),sim.selected,Breakfast.stamp(sim)]
	if _goal_snapshot!=mark:
		_goal_snapshot=mark
		var goal:=Breakfast.focus(sim)
		invite_button.text=goal.line+"  ›"
		invite_button.tooltip_text=goal.detail+"，点这里打开「生活」"
		invite_button.reset_size()
	fold_goal.position=invite_button.position+Vector2(invite_button.size.x+8.,0.)

func scene_clock()->String:
	if sim.story>0. and sim.days.night.ending:
		return "23:59" if 16.-sim.story<4.7 else "00:00"
	return sim.clock_text()

func render()->void:
	if expanded:drawer.refresh()
	var i:=sim.selected
	var a:=sim.actor()
	compact.text="≡   %s   ·   %s   M"%[scene_clock() if sim.pace>0 else "已暂停","菜单" if page=="" else "切换"]
	var n:=sim.days.night
	var simple:=page=="" and not expanded
	# 按压跨帧时不能先隐藏再显示同一个按钮，否则松手不再触发 pressed。
	if Breakfast.status(sim)!="active":
		invite_button.visible=simple and Breakfast.status(sim)=="" and (n.suggest(sim) or (not sim.days.daily_home() and sim.time<8. and n.show_card and sim.days.wishes and sim.days.visits==0 and a.tasks.is_empty() and sim.story<=0. and not sim.meeting))
		if invite_button.visible:
			_goal_snapshot=[]
			invite_button.tooltip_text=""
			invite_button.text=("Bibi 的小纸条" if phone else "Bibi 的小纸条   ·   J") if sim.time<8. else Sim.HEROES[n.card()[0]]+" 想约你去"+n.card()[2]+"  ›"
			invite_button.size=Vector2.ZERO
	prompt.hide()
	speaker.hide()
	var info:="拖动转镜与升降   ·   Shift 画路线   ·   G 开关点地   ·   F 互动" if expanded else ""
	if game.near_name!="":info=game.near_name+"    ·    F 互动"
	if game.arcade.near_lamp():info="雪花小夜灯    ·    F 开关"
	if game.near_name=="练习鼓":info="雪夜合奏    ·    F 练习"
	elif game.near_name in ["双鼓舞台","选曲台"]:info="双鼓合奏    ·    F 选曲、找搭档"
	if game.near_name=="街角歇脚处":info="街角歇脚处    ·    F 买热可可或合影"
	if game.near_name in ["合影亭","静雪花园"]:info=game.near_name+"    ·    F 和附近的伙伴合影"
	if a.zone>=4 and game.near_name=="电玩城":info="F 走回广场    ·    出发  /  选机台或楼层"
	var entry:=Sim.Plan.Shops.action(a.zone,a.p)
	if entry!="" and game.north.active=="":
		if a.zone>=Sim.Plan.Shops.FIRST:
			info=Sim.area_name(a.zone)+"    ·    "+entry
			if a.zone==Sim.Plan.Shops.LAUNDRY:
				info="白鲸洗衣    ·    F "+game.wash.hint(sim)+"    ·    G "+game.wash.walk_text(sim)+"    ·    Enter 出店"
			elif Sim.Plan.Shops.cashier(a.zone)!="":info+="    ·    F 点单"
			if Sim.Plan.Shops.has_table(a.zone):info+="    ·    G 入座 / 起身"
		elif game.near_name=="":info=entry
		else:info+="    ·    "+entry
	var market_here:bool=game.north.active=="" and Sim.Days.Market.shortcut(sim)
	var street_hint:=""
	if a.zone==0:
		if Sim.Plan.Walk.machine_at(a.p)>=0:info="自动贩卖机    ·    F 选饮料"
		else:
			var room:=Sim.Plan.Shops.nearby(a.p)
			street_hint=game.north.street_hint(game,room,entry,phone,market_here)
			if street_hint!="":info=street_hint
			elif room>=0:info=entry+"    ·    F 外带"
	var shut_shop:=closed_counter()
	if not phone and shut_shop!="" and not expanded and page=="" and not sim.meeting and n.active<0 and not game.snapping:
		info=closed_shop_text(shut_shop,false)
	if sim.days.tracking:
		var how:="菜单 → 拍照" if phone else "按 P 拍照"
		info="留影  ·  "+sim.days.postcard(sim)+("    /    "+how if sim.days.in_frame(sim) else "    /    在手帐查看地点")
	if a.tasks.size():
		info=Sim.HEROES[i]+"   ·   "+sim.current(i)
		if expanded:info+="    ·    剩余 %d 项    ·    WASD 接管"%a.tasks.size()
	if sim.story>0 and (sim.days.shared!="" or sim.days.daily_home()):info=Sim.Days.Ledger.caption(sim.days.last_moment)
	elif sim.story>0:info="平安夜    ·    "+("嘘，快到零点啦" if sim.story>7. else "圣诞快乐！" if sim.story>3. else "明年也一起过吧")
	if sim.story<=0 and n.active>=0 and i in n.pair():
		if n.playing():
			var reply:=n.elapsed>3.5 or n.answer
			var who:int=n.card()[1 if reply else 0]
			if simple:
				speech(who,n.card()[5 if reply else 4])
				if not n.answer:offer_action(("" if phone else "F    ")+n.card()[6])
			info=("菜单 → 拍照" if phone else "按 P 留影")+"    ·    "+n.card()[2]
		elif a.busy==n.WAIT:info="等另一位伙伴来  ·  J 查看邀约"
	if sim.story>0 and n.ending:
		var t:=16.-sim.story
		if expanded:drawer.show_clock("围炉   %s   %d×"%[scene_clock(),sim.pace])
		var line:=0 if t<2.2 else 1 if t<4.7 else 2 if t<6.9 else 3 if t<9.5 else 4 if t<12.3 else 5
		var dialogue:=["今天还来得及抱一下吗？","来得及。","先松一下。","刚才那个是昨天的。","圣诞快乐！","下一位。"]
		if simple:
			speech([0,1,0,0,0,4][line],dialogue[line])
			if t>5. and t<9.5 and not n.closer:offer_action("再抱紧一点" if phone else "F    再抱紧一点")
			if n.closer and line==4:speech(1,"阿嚏！……乐。")
		info="平安夜  ·  23:59" if t<4.7 else "圣诞节  ·  00:00"+("" if phone else "     P 留影    Esc 离开")
	elif sim.story<=0 and sim.time<8. and entry=="" and street_hint=="" and a.tasks.is_empty() and not sim.meeting and not sim.days.daily_home():
		info="WASD 走动    ·    拖动转镜    ·    J 读小纸条    ·    M 菜单"
	var flash_on:=not n.ending and not n.playing() and Time.get_ticks_msec()*.001<sim.flash_until
	if flash_on:info=sim.message
	var fitting_spot:int=game.fitting.nearby()
	if fitting_spot>=0 and not flash_on:info=game.fitting.hint(fitting_spot)
	var episode:String=game.eve.nearby()
	var last_beat:bool=sim.days.duet.state=="invited" and sim.days.duet.action=="invite" and sim.days.duet.at_home(sim)
	if last_beat:episode=""
	if fitting_spot>=0:episode=""
	if game.tale.dawn.near:
		episode=""
		if not flash_on:
			var fire=game.tale.dawn.hearth
			info="窗台上的八音盒    ·    F 拧半圈星星"
			if fire.near:info="F 放回去    ·    走开也可以" if fire.spin>=0. else "壁炉上的雪景球    ·    F 摇一摇"
	if game.keepsake.nearby():
		episode=""
		if not flash_on:info="Banban 的小相册    ·    F 翻开看看"
	if episode!="" and simple and not game.snapping:
		if not phone:offer_action("F    "+Journal.Eve.TITLES[episode])
		if not flash_on:info="手帐里可以连着玩五段" if phone else "按 J 打开手帐，连着玩五段"
	var yard_here:bool=simple and not game.snapping and game.yard.nearby() and a.tasks.is_empty() and not game.yard.walking
	if yard_here:
		offer_action(("" if phone else "F    ")+game.yard.label())
		if not flash_on:info="前院雪地   ·   和大家一起玩雪"
	var home_cook:bool=game.near_name=="厨房" and episode=="" and (not sim.days.tale.active() or sim.days.tale.away)
	var home_action:=""
	if a.zone==1 and episode=="" and (not sim.days.tale.active() or sim.days.tale.away):
		home_action={"冰箱":"查看食材","餐桌":"用餐"}.get(game.near_name,"")
		if game.near_name=="客厅照片墙":home_action="照片墙"
		if sim.days.daily_home():
			home_action={"沙发":"坐下","客厅":"读绘本","圣诞树":"关树灯" if sim.tree_on else "开树灯"}.get(game.near_name,home_action)
	if home_action!="" and simple and not game.snapping and not phone and a.tasks.is_empty():
		offer_action("F    "+home_action)
	var corner:String=game.lounge.LABELS.get(game.near_name,"") if episode=="" else ""
	if corner!="" and simple and not phone and not game.snapping:
		offer_action("F    "+corner)
	var water_action:="泼水" if Sim.Swim.wet(a) else "去游泳"
	var at_bank:bool=Sim.Days.River.on_bank(a) and sim.days.river.active(sim)
	var at_park:bool=Sim.Days.River.at_shelter(a) and sim.days.river.active(sim)
	if (at_bank or at_park) and simple and not game.snapping and a.tasks.is_empty():
		offer_action(("" if phone else "F    ")+(sim.days.river.line_action() if at_bank else "河畔野餐"))
	var garden_here:bool=Sim.Days.Garden.near(a) and sim.days.purse.unlocked
	# 拔萝卜和举尺子都在画面下沿。给踮起的脚尖留空，收工就恢复原来的位置。
	var gardening:bool=garden_here and simple and not game.snapping and game.garden_art.working(sim)
	if not phone:
		prompt.position.y=74. if gardening else 657.
		bottom.position.y=18. if gardening else (653. if expanded else 740.)
	var mail_here:=Sim.Days.Mail.near(sim)
	if mail_here and simple and not game.snapping and a.tasks.is_empty():
		offer_action(("" if phone else "F    ")+"家门信箱")
	if market_here and simple and not game.snapping and a.tasks.is_empty():
		offer_action(("" if phone else "F    ")+"周末集市")
	if garden_here and simple and not phone and not game.snapping and a.tasks.is_empty():
		offer_action("F    照料菜园")
	if gardening and game.garden_art.posing(sim) and not flash_on:
		info="把镜头放低看看    ·    "+("菜单 → 拍照" if phone else "P 拍照")
	if Sim.Swim.near_bay(a) and simple and not game.snapping and a.tasks.is_empty():
		offer_action(("" if phone else "F    ")+water_action)
	if home_cook and simple and not game.snapping and a.tasks.is_empty():
		offer_action(("" if phone else "F    ")+"家庭厨房")
	if last_beat and simple and not game.snapping:
		offer_action(("" if phone else "F    ")+"接上最后一拍")
	var hours_hint:=""
	if phone and (shut_shop!="" or street_hint!="") and simple and not sim.meeting and n.active<0 and not n.ending and not game.snapping and sim.story<=0. and a.tasks.is_empty() and not sim.days.tracking and Time.get_ticks_msec()*.001>=sim.flash_until:
		if shut_shop!="":hours_hint=closed_shop_text(shut_shop,true)
		elif game.north.active=="" and info==street_hint:hours_hint=street_hint
	bottom.visible=info!="" and page=="" and not expanded
	# 近身动作已有明确的 F 主按钮（如「F 家庭厨房」）时，底部不再重复一遍「厨房 · F 互动」。
	if prompt.visible and info!="" and game.near_name!="" and game.near_name in info and not flash_on and not sim.days.tracking:
		bottom.visible=false
	if displayed!=info:
		displayed=info
		current.text=info
		if not motion_off:
			if hint_motion:hint_motion.kill()
			current.modulate.a=.42
			hint_motion=current.create_tween()
			hint_motion.tween_property(current,"modulate:a",1.,.18)
	if page=="生活":daily.refresh_clock()
	if page=="冬日日历":calendar_menu.refresh_clock()
	if page=="手帐" and section_name=="留影" and is_instance_valid(snow_hint):
		var now:=sim.days.snow_card(sim.minutes)
		snow_hint.text="户外加拍    "+sim.days.SNOW_CARDS[now]+"\n约 %d 分钟后雪势变化，随时可自由拍照"%ceili(15.-fmod(sim.minutes,15.))
	if page=="家庭厨房" and not refreshing and kitchen_menu.next_morning():
		refreshing=true
		rebuild.call_deferred()
	elif page=="手工台" and not refreshing and craft_menu.album_day_changed():
		refreshing=true
		rebuild.call_deferred()
	elif page=="生活" and daily.life_tab=="今天":
		if not refreshing and daily.today_changed():
			refreshing=true
			rebuild.call_deferred()
	elif page in ["背包","待办","生活","时光","采买","手帐","房间布置"] and not (page=="手帐" and section_name=="留影"):
		var new_sig:=str([sim.days.wave,sim.people.map(func(f):return f.tasks.size()),a.tasks.size(),a.zone,sim.dirty_dishes,sim.bag.money,sim.bag.items(7),sim.book.size(),sim.pace,int(sim.minutes/60),sim.done.get("folded",false),a.busy,sim.is_bedtime()])
		if page=="采买":
			var counter:=local_counter()
			if orders.owner.is_empty() or orders.key(self)!=orders.owner or counter=="":
				orders.reset()
				sig=""
			new_sig+=str([sim.selected,counter,game.art.diners,game.art.meal.since,Meal.available(sim.bag,game.art.diners.keys(),counter),sim.bag.items(i)])
		if page=="背包":new_sig+=str([sim.selected,sim.bag.items(origin),sim.arcade.get("tickets",0)])
		if page=="时光":new_sig+=game.stats.status()
		if page=="手帐":new_sig+=str(sim.bag.items(i))+str(sim.bag.items(5))+str(sim.bag.items(6))
		if page=="生活":
			if daily.life_tab=="家务":new_sig+=str([sim.selected,sim.dirt,sim.people.map(func(f):return [f.busy,f.bath_wait])])
			for m in 5:new_sig+="1" if sim.nearby(i,m) else "0"
		if sig!=new_sig and not refreshing:
			sig=new_sig
			refreshing=true
			rebuild.call_deferred()

	if phone:
		touch.refresh(self,shut_shop,hours_hint,"菜单 → 拍照" in info)
		if street_hint!="" and game.north.active=="" and not market_here:
			var look:String=game.north.look_action(game.near_name)
			if look!="":touch.first.text=look
		if corner!="":
			touch.first.show()
			touch.first.text=corner
		if Sim.Swim.near_bay(a):
			touch.first.show()
			touch.first.text=water_action
		if home_cook:touch.first.text="做饭"
		if home_action!="":
			touch.first.show()
			touch.first.text=home_action
		if at_bank or at_park:
			touch.first.show()
			touch.first.text=("提竿" if sim.days.river.biting() else "收竿" if sim.days.river.fisher>=0 else "岸钓") if at_bank else "野餐"
		if garden_here:
			touch.first.show()
			touch.first.text="看菜园"
			if gardening:
				# 在菜单旁边借同一行，给尺尖留出空间。长文或安全区变窄时再另起一行。
				bottom.position.y=compact.position.y+(compact.size.y-bottom.size.y)*.5
				if (bottom.size.x-current.get_combined_minimum_size().x)*.5<compact.position.x+compact.size.x+12.:
					bottom.position.y=compact.position.y+compact.size.y+12.
		if market_here:
			touch.first.show()
			touch.first.text="摆摊"
		if mail_here:
			touch.first.show()
			touch.first.text="收信"
		if fitting_spot>=0:
			touch.first.show()
			touch.first.text=game.fitting.hint(fitting_spot,true)
			touch.door.visible=fitting_spot==2
		if episode!="":
			touch.first.show()
			touch.first.text=game.eve.invite.TEXT[episode]
		if game.keepsake.nearby():
			touch.first.show()
			touch.first.text="翻小相册"
		if game.tale.dawn.near:
			touch.first.show()
			var fire=game.tale.dawn.hearth
			touch.first.text="拧八音盒"
			if fire.near:touch.first.text="放回去" if fire.spin>=0. else "摇雪景球"
		if yard_here:
			touch.first.show()
			touch.first.text=game.yard.label()
		if last_beat:
			touch.first.show()
			touch.first.text="接拍"
		touch.place_actions(self)
	_show_goal(simple)
	sync_notice(flash_on)
	game.eve.invite.refresh(game,episode)
	game.tale.render(self)
	habits_menu.hud(self)
	bonds_menu.hud(self)
	mail_menu.hud(self)
	games_menu.hud(self)
	if is_instance_valid(habits_menu.shortcut) and habits_menu.shortcut.visible and is_instance_valid(bonds_menu.shortcut):
		bonds_menu.shortcut.hide()
	# 剧情与触控布局可能在本帧先显示再隐藏邀约，只看最终可见的界面。
	sim.days.habits.idle.check_hud(game)

# 保存/读档/拍照反馈转发：原样走 sim.say 保留文案与 3.2 秒 flash，另存显式标记供遮挡时补提示。
func notice(text:String)->void:
	sim.say(text)
	notice_text=text
	notice_until=sim.flash_until

func sync_notice(flash_on:bool)->void:
	if album_view_open():
		if is_instance_valid(notice_label) and notice_label.visible:notice_label.hide()
		return
	if not is_instance_valid(notice_label):return
	var now:=Time.get_ticks_msec()*.001
	var on:bool=now<notice_until and sim.flash_until==notice_until and sim.message==notice_text and notice_text!="" and visible and not game.snapping
	if on and bottom.visible and flash_on and current.text==notice_text:on=false
	if not on:
		if notice_label.visible:notice_label.hide()
		return
	if notice_label.text!=notice_text:notice_label.text=notice_text
	if notice_label.size!=notice_label.get_combined_minimum_size():notice_label.size=notice_label.get_combined_minimum_size()
	var p:=notice_pos(notice_label.size)
	if p==Vector2.INF:
		if notice_label.visible:notice_label.hide()
		return
	if notice_label.position!=p:notice_label.position=p
	if not notice_label.visible:notice_label.show()

func notice_blockers()->Array:
	var out:=[]
	var xf:Transform2D=Transform2D(0,notice_label.position)*notice_label.get_global_transform().affine_inverse()
	for c in [compact,invite_button,fold_goal,prompt,speaker,bottom,badge]:
		if is_instance_valid(c) and c.is_visible_in_tree():out.append(xf*c.get_global_rect())
	if phone:
		for c in [touch.actions,touch.drawer,touch.hours_label]:
			if is_instance_valid(c) and c.is_visible_in_tree():out.append(xf*c.get_global_rect())
	if panel.is_visible_in_tree():
		if is_instance_valid(letterhead) and letterhead.is_visible_in_tree():out.append(xf*letterhead.get_global_rect())
		for b in panel.find_children("*","BaseButton",true,false):
			if b.is_visible_in_tree():out.append(xf*b.get_global_rect())
	if tray.visible:
		for c in tray.get_children():
			if c is Control and c.visible:out.append(xf*c.get_global_rect())
	if is_instance_valid(slider) and slider.is_visible_in_tree():out.append(xf*slider.get_global_rect())
	return out

func notice_pos(ls:Vector2)->Vector2:
	var vs:Vector2=get_viewport().get_visible_rect().size
	var screen_local:=Rect2(Vector2(8,8)-offset,vs-Vector2(16,16))
	return pick_notice_pos(ls,screen_local,notice_blockers(),vs.x*.5-offset.x)

func pick_notice_pos(ls:Vector2,screen_local:Rect2,blocks:Array,cx:float)->Vector2:
	var pts:Array[Vector2]=[]
	for y in [10.,64.,600.,112.,162.,646.,208.,256.]:pts.append(Vector2(cx-ls.x*.5,y))
	for y in [10.,64.,600.,112.,162.]:
		pts.append(Vector2(cx-ls.x*.5-260.,y))
		pts.append(Vector2(cx-ls.x*.5+260.,y))
	for p in pts:
		if not screen_local.encloses(Rect2(p,ls)):continue
		var r:=Rect2(p,ls)
		var hit:=false
		for b in blocks:
			if r.intersects(b):hit=true;break
		if not hit:return p
	return Vector2.INF

func free_letters()->int:
	var n:=3
	for a in sim.people:
		for job in a.tasks:
			if job.kind=="街坊委托":n-=1
	return maxi(0,n)

func show_page(name:String,diary_date:=0)->void:
	if page=="小家音乐会":concert_menu.leave()
	if page=="电视机":game.lounge.close_tv(self)
	if name=="生活" and notice_text==FOLDED_GOAL:
		if sim.message==notice_text and sim.flash_until==notice_until:
			sim.flash_until=0.
		notice_text=""
		notice_label.hide()
	if name!="" and game.tale.guiding():game.tale.leave()
	if name=="手帐" and section_name=="心愿":section_name=game.after.first()
	if album_view_open():close_album_view(false)
	if game.workshop.active:game.workshop.close()
	game.interrupt_moment()
	# 没有柜台、店门、摊车或贩卖机位置时不打开通用采买页，改为前往店铺导航。
	if name=="采买" and local_counter()=="":
		sim.say("先走近店门、摊车或自动贩卖机再点单")
		if page=="出发":return
		name="出发"
	game.held.clear()
	game.pointing=false
	game.navigating=false
	preview=-1
	orders.reset()
	var target:="" if name==page else name
	var prior:Dictionary=daily.navigate(self,page,target,diary_date)
	page=target
	if page=="客厅照片墙":wall_menu.reset()
	if page=="背包" and prior.is_empty():pockets.reset()
	if page=="家庭日记" and prior.is_empty():
		family_pages.reset()
		if diary_date>0:family_pages.key=diary_date
		if not daily.trail.is_empty() and daily.trail.back().has("wall_photo"):
			var pinned:String=daily.trail.back().wall_photo
			if pinned in sim.days.diary.pages.get(diary_date,{}).get("photos",[]):family_pages.photo=pinned
	if page=="房间布置":
		game.display_home.room=sim.selected
		game.display_home.slot=sim.selected*2
	origin=prior.get("origin",sim.selected)
	dest=prior.get("dest",5)
	append=prior.get("append",false)
	content.get_parent().scroll_vertical=0
	rebuild()
	if prior.get("scroll",0)>0:daily.restore_scroll(page,prior.scroll)

func header(text:String)->void:
	label(content,text,14,"35665b").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _finish_close(previous:String)->void:
	if page!="":return
	panel.hide()
	drawer.guard.transition(false)
	# 采买页收起后就可以释放商品图集。保留退场动画，快速切到别页时不清新内容。
	if previous=="采买":
		orders.clear_children(content)
		letterhead.texture=null

func rebuild()->void:
	album_layout+=1
	_apply_panel_visuals.call_deferred()
	if sim.days.daily_home() and section_name in ["平安夜","接着过圣诞"]:
		section_name=game.after.first()
	if page!="手帐" or section_name!="平安夜":showing_eve_notes=false
	if page!="" or expanded:game.eve.invite.refresh(game,"")
	if page=="采买" and local_counter()=="":
		orders.reset()
		page=""
	if page!="":expanded=false
	if page=="手帐" and section_name=="布置" and sim.story>0.:
		section_name="心愿"
	daily.heading(page)
	sync_tray()
	refreshing=false
	var id:=sim.selected
	var a:=sim.actor()
	var illustrated:=(page=="手帐" or page in WIDE_PAGES)
	panel.scale=Vector2.ONE
	if page=="手帐":panel.position.x=42. if phone else 140.
	journal_shade.visible=page=="手帐"
	if journal_shade.visible:
		journal_shade.position=-offset
		journal_shade.size=get_viewport().get_visible_rect().size
	var binding:=panel.get_node_or_null("JournalBinding") as Control
	if binding:binding.visible=page=="手帐" or page=="" and visible_page=="手帐"
	if page!=visible_page:
		drawer.guard.transition(page=="")
		if page!="":Folio.reset_frame(self)
		if page_motion:page_motion.kill()
		if page=="" and motion_off:
			page_motion=null
			panel.position.x=942.
			panel.modulate.a=0.
			_finish_close(visible_page)
		else:
			page_motion=panel.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if page=="":
				page_motion.tween_property(panel,"position:x",942.,.14)
				page_motion.tween_property(panel,"modulate:a",0.,.13)
				page_motion.chain().tween_callback(_finish_close.bind(visible_page))
			else:
				panel.show()
				# 页签和滚动栏都会改变最终宽度，淡入期间也只由实际尺寸决定横坐标。
				panel.modulate.a=.12 if visible_page=="" else .7
				page_motion.tween_property(panel,"modulate:a",1.,.0 if motion_off else .17)
		visible_page=page
	if page=="":return
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	index_page.visible=page=="手帐"
	var reminder:=panel.find_child("Remind",true,false) as Button
	reminder.visible=page=="手帐" and section_name=="心愿"
	reminder.text="提醒已开" if sim.days.wishes else "提醒已关"
	reminder.add_theme_font_size_override("font_size",23 if phone else 16)
	reminder.add_theme_stylebox_override("normal",style("00000000"))
	reminder.add_theme_color_override("font_color",Color("236458" if sim.days.wishes else "847869"))
	reminder.custom_minimum_size.y=78 if phone else 45
	panel.get_node("Spread").add_theme_constant_override("separation",60 if page=="手帐" else 0)
	orders.filters.visible=page=="采买"
	orders.footer.visible=page=="采买"
	book.kind="book"
	book.visible=not illustrated
	book.queue_redraw()
	letterhead.visible=page=="采买"
	if not letterhead.visible:letterhead.texture=null
	badge.add_theme_font_override("font",display_font if illustrated else bold)
	panel.position.y=56. if page=="手帐" else (34. if illustrated else 80.)
	panel.size=Vector2(517,730) if page in WIDE_PAGES else (Vector2(1000,676) if illustrated else Vector2(372,566))
	if phone:
		panel.position.y=22. if illustrated else 48.
		panel.size=Vector2(728,752) if page in WIDE_PAGES else (Vector2(1196,752) if illustrated else Vector2(380,566))
		index_page.custom_minimum_size.x=310
	panel.add_theme_stylebox_override("panel",edge)
	book.show_behind_parent=not illustrated
	badge.add_theme_font_size_override("font_size",(34 if phone else 24) if illustrated else 20)
	badge.add_theme_color_override("font_color",Color(Paper.PAPER))
	badge.text=page+"   ·   "+Sim.HEROES[id]
	if page in ["饮料冰箱","零食台"]:
		badge.text=page
	book.title_row.custom_minimum_size.y=39 if illustrated else (88 if phone else 46)
	if not illustrated:
		badge.add_theme_font_override("font",Folio.Marker)
		badge.add_theme_font_size_override("font_size",26 if phone else 22)
		var inset:=StyleBoxEmpty.new()
		inset.content_margin_left=19.
		badge.add_theme_stylebox_override("normal",inset)
		var close:Button=book.title_row.get_node("Close")
		Folio.dress(close,false,phone,23 if phone else 16)
		close.custom_minimum_size=Vector2(103,78) if phone else Vector2(70,36)
	else:badge.remove_theme_stylebox_override("normal")
	match page:
		"手帐":
			dress_page("203e35")
			# 「房间布置」按钮打开独立面板，手帐里的同名内部页实际是纪念架。
			badge.text="纪念架" if section_name=="布置" else Journal.TABS.get(section_name,section_name)
			notebook()
			Folio.finish_page(self)
		"出发":daily.travel(self)
		"编队":daily.party(self)
		"待办":daily.jobs(self)
		"衣橱":household.wardrobe(self)
		"背包":inventory()
		"采买":orders.build(self)
		"房间布置":game.display_home.build(self)
		"家庭日记":family_pages.page(self)
		"小家的日常":daily_hub()
		"家门信箱":mail_menu.page(self)
		"冬日日历":calendar_menu.page(self)
		"青岚常客":
			dress_page("386052")
			tea_menu.page(self)
		"家庭游戏":
			dress_page("804739")
			games_menu.page(self)
		"小家音乐会":
			dress_page("804739")
			concert_menu.page(self)
		"电视机":
			dress_page("5d4d72")
			game.lounge.page(self)
		"雪地寻脚印":
			dress_page("386671")
			game.tracks.page(self)
		"共同回忆":bonds_menu.page(self)
		"客厅照片墙":
			dress_page("275e53")
			wall_menu.page(self)
		"手工台":
			var from_market:bool=not daily.trail.is_empty() and daily.trail.back().page=="周末集市"
			craft_menu.page(self,show_page.bind("周末集市") if from_market else Callable())
		"周末集市":
			dress_page("83472f")
			market_menu.page(self)
		"家居布置":
			dress_page("5d4d72")
			if game.near_name=="沙发" and not sim.days.furniture.reading.active():_bookmark_link()
			furniture_menu.page(self)
		"河畔时光":river_menu.page(self)
		"伙伴心情":
			habits_menu.page(self)
		"后院菜园":
			dress_page("315945")
			garden_menu.page(self)
		"家庭厨房":
			dress_page("6e4937")
			if kitchen_menu.screen in ["冰箱","餐桌"] and kitchen_menu.drawer=="":_bookmark_link()
			kitchen_menu.page(self)
		"零食台","饮料冰箱":
			game.lounge.page(self)
			# 刚从宽厨房页回来时，旧标题的最小宽度要等容器重新排版才会释放。
			_fit_corner.call_deferred(page)
		"生活":activities()
		"时光":journal()
	# 内页可能在读档或换柜台时复位，使用实际构建好的页面计算返回目标。
	if page in ["家庭厨房","家庭游戏","采买"]:daily.heading(page)
	_apply_panel_visuals()

func _place_panel()->void:
	if page=="" or page=="手帐" or not panel.is_inside_tree():return
	# CanvasLayer 在宽屏上居中，panel.position 是层内坐标，不能直接赋视口坐标。
	var vs:=get_viewport().get_visible_rect().size
	var safe:=maxf(26.,touch.pad) if phone and touch!=null else 24.
	var top:=maxf(16.,touch.safe_top) if phone and touch!=null else 16.
	var bottom:=maxf(16.,touch.safe_bottom) if phone and touch!=null else 16.
	var pos:=Vector2(maxf(safe,vs.x-safe-panel.size.x),top+maxf(0.,vs.y-top-bottom-panel.size.y)*.5)
	panel.position=get_final_transform().affine_inverse()*pos

func _is_short_page() -> bool:
	if page == "" or page == "手帐" or page == "采买":
		return false
	if page not in WIDE_PAGES:
		return true
	if page in ["背包", "出发", "生活", "待办", "时光"]:
		return true
	return false

func _apply_panel_visuals() -> void:
	if not is_inside_tree() or panel == null:
		return
	Warm.dress_scroll(content.get_parent() as ScrollContainer)
	var tent_view := page == "家庭游戏" and daily.game_tab == "帐篷"
	var short_view := _is_short_page()
	var face_tex: Texture2D = load("res://snow_street/badges.res")
	var hero_names: Array = Sim.HEROES
	for node in content.find_children("*", "Button", true, false):
		var b := node as Button
		if b == null:
			continue
		if b.name in ["FridgeMagnet"]:
			continue
		var txt := b.text.strip_edges()
		if b.name in ["PageBack", "TentIconBtn"] or txt == "" or b.name.begins_with("Puzzle"):
			continue
		var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
		var cur_bg := sb.bg_color if sb != null else Color.TRANSPARENT
		if page == "采买":
			var cur_r: int = sb.get_corner_radius(0) if sb != null else 0
			if b.get_parent() == orders.filters:
				var k := "tab_on" if (cur_bg.v < 0.65 and cur_bg.a > 0.6) else "tab_off"
				Warm.dress_button(b, k, 21 if phone else 18, 54 if phone else 40, phone)
			elif b == orders.checkout:
				Warm.dress_button(b, "primary" if not b.disabled else "exit", 24 if phone else 20, 64 if phone else 50, phone)
			elif b == orders.total:
				Warm.dress_button(b, "secondary" if not b.disabled else "tab_off", 22 if phone else 18, 64 if phone else 50, phone)
			elif b.has_meta("product") or txt in ["−", "＋", "+", "-"]:
				var is_add := txt in ["＋", "+"] or b.has_meta("product")
				Warm.dress_button(b, "primary" if is_add else "secondary", 25 if phone else 20, 52 if phone else 44, phone)
				b.custom_minimum_size.x = 62.0 if phone else 46.0
			elif cur_r < 16:
				Warm.dress_button(b, "secondary", maxi(b.get_theme_font_size("font_size"), 21 if phone else 18), 58 if phone else 46, phone)
			continue
		var is_green := cur_bg.g > cur_bg.r * 1.22 and cur_bg.a > 0.5 and cur_bg.v < 0.9
		var is_primary_fill := cur_bg.a > 0.85 and (cur_bg == Warm.APRICOT or cur_bg == Warm.PINE)
		var kind := "primary" if (is_green or is_primary_fill) else Warm.infer_kind(txt, false)
		if b.name.begins_with("Tent_"):
			var key_name := b.name.substr(5)
			if key_name.begins_with("turn") or key_name.begins_with("read") or key_name.begins_with("book") or key_name.begins_with("build") or key_name.begins_with("preview"):
				kind = "primary"
			elif key_name.begins_with("sleep") or key_name.begins_with("nap"):
				kind = "sky"
			elif key_name.begins_with("view"):
				kind = "gold"
			elif key_name.begins_with("leave"):
				kind = "exit"
			elif key_name.begins_with("send"):
				kind = "berry"
			elif key_name.begins_with("group") or key_name.begins_with("outside") or key_name.begins_with("watch"):
				kind = "secondary"
			elif key_name.begins_with("partner"):
				kind = "primary" if key_name == "partner" + str(t_partner_safe()) and t_partner_safe() != sim.selected else "mint"
			if txt in hero_names:
				var hi := hero_names.find(txt)
				if hi >= 0 and face_tex != null and b.icon == null:
					var at := AtlasTexture.new()
					at.atlas = face_tex
					at.region = Rect2(hi * 192, 0, 192, 192)
					b.icon = at
					b.expand_icon = false
					b.add_theme_constant_override("icon_max_width", 30 if not phone else 36)
					b.add_theme_constant_override("h_separation", 8)
					b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				Warm.dress_button(b, kind, 20 if not phone else 23, 48 if not phone else 66, phone)
				if b.icon != null:
					for st in ["normal", "hover", "pressed", "disabled"]:
						var cs := b.get_theme_stylebox(st)
						if cs is StyleBoxFlat:
							var cp := (cs as StyleBoxFlat).duplicate() as StyleBoxFlat
							cp.content_margin_left = 12
							cp.content_margin_right = 10
							b.add_theme_stylebox_override(st, cp)
				continue
			Warm.dress_button(b, kind, 21 if not phone else 24, 50 if not phone else 68, phone)
		elif short_view or kind != "secondary":
			if sb != null and (short_view or sb.get_corner_radius(0) < 18):
				# 横排在布局前就使用最终字号，避免复刷时短暂把相邻按钮撑进彼此热区。
				var point:=maxi(b.get_theme_font_size("font_size"),25 if phone else 20)
				var row:=b.get_parent() as HBoxContainer
				if short_view and row!=null and row.get_parent()==content and b.icon==null and b.get_child_count()==0:
					point=(20 if phone else 18) if row.get_child_count()<=3 else (18 if phone else 16)
				Warm.dress_button(b,kind,point,70 if phone else 50,phone)
		elif sb != null and sb.get_corner_radius(0) < 5:
			Warm.dress_button(b, kind, maxi(b.get_theme_font_size("font_size"), 24 if phone else 19), 72 if phone else 52, phone)
		elif sb != null and sb.get_corner_radius(0) < 18:
			for st in ["normal", "hover", "pressed", "disabled"]:
				var dup := b.get_theme_stylebox(st)
				if dup is StyleBoxFlat:
					var copy := (dup as StyleBoxFlat).duplicate() as StyleBoxFlat
					copy.set_corner_radius_all(20)
					b.add_theme_stylebox_override(st, copy)
	if tent_view or short_view:
		_style_status_labels()
	for node in content.find_children("*", "Label", true, false):
		var l := node as Label
		if l == null or l.has_meta("warm_label_tuned") or l.name == "Summary" or l.get_parent() != content:
			continue
		l.set_meta("warm_label_tuned", true)
		var pt := l.get_theme_font_size("font_size")
		if pt < 18 and l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			l.add_theme_font_size_override("font_size", 20 if phone else 18)
	var head: HBoxContainer = book.title_row
	if head != null:
		head.add_theme_constant_override("separation", 10)
		if page != "手帐":
			book.title_row.custom_minimum_size.y = maxf(book.title_row.custom_minimum_size.y, 56.0 if phone else 46.0)
	var close_btn := panel.find_child("Close", true, false) as Button
	if close_btn != null:
		Warm.dress_button(close_btn, "exit", 24 if phone else 19, 62 if phone else 44, phone)
		close_btn.custom_minimum_size.x = maxf(close_btn.custom_minimum_size.x, 92.0 if phone else 86.0)
	var remind_btn := panel.find_child("Remind", true, false) as Button
	if remind_btn != null and remind_btn.visible:
		Warm.dress_button(remind_btn, "tab_on" if sim.days.wishes else "tab_off", 21 if phone else 17, 54 if phone else 38, phone)
	var back_btn := panel.find_child("PageBack", true, false) as Button
	if back_btn != null and back_btn.visible:
		for st in ["normal", "hover", "pressed"]:
			var sb := back_btn.get_theme_stylebox(st)
			if sb is StyleBoxFlat:
				(sb as StyleBoxFlat).set_corner_radius_all(999)
	_sync_row_button_margins()
	if page == "采买":
		pass
	elif page != "手帐":
		var paper_box := Warm.box("card").duplicate() as StyleBoxFlat
		paper_box.content_margin_left = 22
		paper_box.content_margin_right = 22
		paper_box.content_margin_top = 18
		paper_box.content_margin_bottom = 20
		panel.add_theme_stylebox_override("panel", paper_box)
		panel.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if page == "":
		return
	# 宽页与短页统一以真实逻辑视口右安全边定位，避免 left=739 加上撑宽后的面板越界。
	var vs_rect: Vector2 = get_viewport().get_visible_rect().size
	if _is_short_page():
		var base_w := (492.0 if page == "背包" else 480.0) if phone else 500.0
		_fit_short_rows(base_w - 48.0)
		panel.scale = Vector2.ONE
		panel.custom_minimum_size = Vector2.ZERO
		var sc := content.get_parent() as ScrollContainer
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.custom_minimum_size.x = 0.0
		panel.reset_size()
		panel.size.x = minf(base_w, vs_rect.x - 48.0)
		var max_h: float = minf(vs_rect.y - 32.0, (vs_rect.y * 0.85) if phone else (vs_rect.y - 68.0))
		panel.size.y = clampf(content.get_combined_minimum_size().y + 124.0, 210.0, max_h)
		panel.custom_minimum_size = Vector2.ZERO
		_place_panel()
		_sync_row_button_margins()
	elif page in WIDE_PAGES and not tent_view:
		panel.custom_minimum_size=Vector2.ZERO
		var wide:=minf(560. if phone else 517.,vs_rect.x-76.)
		_fit_tab_rows(wide-48.)
		# 宽页正文滚动，标题、收起与采买结账区留在可视区。
		panel.size=Vector2(wide,vs_rect.y-48.)
		_sync_row_button_margins()
		_place_panel()
	elif page == "家庭游戏" and daily.game_tab == "帐篷":
		panel.scale = Vector2.ONE
		panel.custom_minimum_size = Vector2.ZERO
		var vs: Vector2 = get_viewport().get_visible_rect().size
		var tw:=minf(490. if phone else 468.,vs.x-76.)
		_fit_short_rows(tw - 48.0)
		if phone:
			# 触屏紧凑行高：触控热区仍 >= 56 逻辑像素（854×480 下约 34 物理像素宽，间距清楚）。
			for node in content.find_children("*", "Button", true, false):
				var tb := node as Button
				if tb != null and not tb.name.begins_with("Tent_send"):
					if tb.custom_minimum_size.y > 60.0:
						tb.custom_minimum_size.y = 58.0
					elif tb.custom_minimum_size.y > 58.0:
						tb.custom_minimum_size.y = 56.0
			content.add_theme_constant_override("separation", 9)
		var sc_t := content.get_parent() as ScrollContainer
		sc_t.custom_minimum_size.x = 0.0
		panel.reset_size()
		var min_h := content.get_combined_minimum_size().y + (148. if phone else 128.)
		var max_th := minf(vs.y - 32.0, vs.y * 0.91)
		panel.size = Vector2(tw, clampf(min_h, 250.0, max_th))
		panel.custom_minimum_size = Vector2.ZERO
		_sync_row_button_margins()
		_place_panel()

func _sync_row_button_margins() -> void:
	for node in content.find_children("*", "Button", true, false):
		var b := node as Button
		if b == null or not b.is_visible_in_tree():
			continue
		# 有图标或右侧 Summary 的行按钮，重算左右内边距，防止文字压图标或被 Summary 盖住。
		var margins := Warm.icon_margins(b)
		# 仅对自定义绘制的行按钮（非 b.icon 垂直头像卡）按像素重算 left。
		var custom_left := -1.0
		var summary_right := 0.0
		for ch in b.get_children():
			if not (ch is Control) or not (ch as Control).visible:
				continue
			var c := ch as Control
			if c.name in ["DailyIcon", "DishIcon"]:
				custom_left = maxf(custom_left, c.position.x + c.size.x + (16.0 if phone else 18.0))
			elif c.name == "Summary" and c is Label:
				var sum_l := c as Label
				var right_margin := -c.offset_right if c.anchor_right > 0.99 else (b.size.x - (c.position.x + c.size.x))
				summary_right = maxf(summary_right, sum_l.get_combined_minimum_size().x + maxf(18.0, right_margin) + 12.0)
		if custom_left >= 0.0 or summary_right > 0.0 or b.icon != null:
			for st in ["normal", "hover", "pressed", "disabled"]:
				var sb := b.get_theme_stylebox(st)
				if sb is StyleBoxFlat:
					var cp := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
					if custom_left >= 0.0:
						cp.content_margin_left = custom_left
						if b.get_theme_font_size("font_size") <= 20 and b.get_theme_stylebox("normal") != null:
							cp.content_margin_right = summary_right if summary_right > 0.0 else 20.0
						else:
							cp.content_margin_right = maxf(cp.content_margin_right, summary_right)
					elif summary_right > 0.0 and custom_left < 0.0:
						# 短页纯文字按钮如果有 Summary 需要居中，左内距给足右侧对称空间
						if summary_right > 45.0:
							cp.content_margin_right = summary_right
					b.add_theme_stylebox_override(st, cp)

func _fit_short_rows(avail_w: float) -> void:
	_fit_tab_rows(avail_w)
	for row in content.get_children():
		if not (row is HBoxContainer):
			continue
		var hb := row as HBoxContainer
		hb.add_theme_constant_override("separation", 8)
		var kids := hb.get_children().filter(func(n): return n is Button and (n as Button).is_visible_in_tree())
		if kids.is_empty():
			continue
		var is_tabs := true
		for k in kids:
			if not is_tab_button(k as Button):
				is_tabs = false
				break
		var pt := (20 if phone else 18) if kids.size() <= 3 else (18 if phone else 16)
		for b in kids:
			var btn := b as Button
			btn.clip_text = false
			btn.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			# 带手绘图标的按钮必须保留「图标宽 + 内距」左边距，否则文字压在图标上。
			var icon_right := -1.0
			for ch in btn.get_children():
				if ch is Control and (ch as Control).visible and ch.name in ["DailyIcon", "DishIcon"]:
					icon_right = maxf(icon_right, (ch as Control).position.x + (ch as Control).size.x)
			for st in ["normal", "hover", "pressed", "disabled"]:
				var s := btn.get_theme_stylebox(st)
				if s is StyleBoxFlat:
					var dup := (s as StyleBoxFlat).duplicate() as StyleBoxFlat
					if icon_right >= 0.0:
						dup.content_margin_left = icon_right + 16.0
					if icon_right < 0.0 and not is_tabs:
						dup.content_margin_left = 18.0
					btn.add_theme_stylebox_override(st, dup)
			if is_tabs or icon_right < 0.0:
				btn.add_theme_font_size_override("font_size", pt)
			btn.custom_minimum_size.x = 0.0
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func is_tab_button(b: Button) -> bool:
	var s := b.get_theme_stylebox("normal") as StyleBoxFlat
	if s == null:
		return false
	var r := s.get_corner_radius(0)
	return r >= 999 or (b.get_parent() is HBoxContainer and b.get_theme_font_size("font_size") <= 24 and b.custom_minimum_size.y <= 68 and b.icon == null and b.get_child_count() == 0)

func _fit_tab_rows(avail_w: float) -> void:
	for row in content.get_children():
		if not (row is HBoxContainer):
			continue
		var hb := row as HBoxContainer
		var kids := hb.get_children().filter(func(n): return n is Button and (n as Button).is_visible_in_tree())
		if kids.size() < 4:
			continue
		# 4 个以上的页签行：用紧凑圆角 20 胶囊，收紧左右内边距，消除最小宽度撑破面板。
		var pt := 19 if phone else 16
		var ml := 8 if kids.size() >= 6 else 12
		for b in kids:
			var btn := b as Button
			var sb := btn.get_theme_stylebox("normal") as StyleBoxFlat
			var is_on := sb != null and sb.bg_color.v < 0.65 and sb.bg_color.a > 0.6
			Warm.dress_button(btn, "tab_on" if is_on else "tab_off", pt, 54 if phone else 40, phone)
			for st in ["normal", "hover", "pressed", "disabled"]:
				var s := btn.get_theme_stylebox(st)
				if s is StyleBoxFlat:
					var dup := (s as StyleBoxFlat).duplicate() as StyleBoxFlat
					dup.set_corner_radius_all(20)
					dup.content_margin_left = ml
					dup.content_margin_right = ml
					btn.add_theme_stylebox_override(st, dup)
			hb.add_theme_constant_override("separation", 6 if kids.size() >= 6 else 8)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.size_flags_stretch_ratio = 1.0

func t_partner_safe() -> int:
	return sim.days.games.tent.partner if sim != null else -1

func _style_status_labels() -> void:
	# 短页内边距放大到 26/28，留白更均衡；标题与选人分区用不同色块与图标。
	for st in ["normal"]:
		var psb := panel.get_theme_stylebox(st)
		if psb is StyleBoxFlat:
			var cp := (psb as StyleBoxFlat).duplicate() as StyleBoxFlat
			cp.content_margin_left = 24
			cp.content_margin_right = 24
			cp.content_margin_top = 20
			cp.content_margin_bottom = 22
			panel.add_theme_stylebox_override(st, cp)
	content.add_theme_constant_override("separation", 14)
	for child in content.get_children():
		if child is Label:
			var l := child as Label
			var t := l.text.strip_edges()
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if l.get_child_count() == 0 and (l.get_node_or_null("WarmIconOverlay") == null):
				if t.begins_with("客厅里的小帐篷") or t == "选一位搭档":
					var is_pick := t == "选一位搭档"
					l.add_theme_font_override("font", Warm.title_font())
					l.add_theme_font_size_override("font_size", (25 if not is_pick else 23) if not phone else (30 if not is_pick else 27))
					l.add_theme_color_override("font_color", Warm.INK_WARM if is_pick else Warm.PINE_DEEP)
					l.add_theme_stylebox_override("normal", Warm.make_box(Warm.APRICOT_SOFT if is_pick else Warm.PINE_SOFT, Color(0, 0, 0, 0), 18, 0, 58, 12))
					var wi := WarmIcon.attach_overlay(l, "people" if is_pick else "tent", 42.0 if not phone else 46.0, 10.0, Warm.APRICOT)
					wi.anchor_top = 0.0
					wi.anchor_bottom = 0.0
					wi.offset_left = 10.0
					wi.offset_right = 52.0 if not phone else 56.0
					wi.offset_top = 8.0
					wi.offset_bottom = 50.0 if not phone else 54.0
					l.custom_minimum_size.y = maxf(l.custom_minimum_size.y, 58.0 if not phone else 66.0)
				elif t.begins_with("被窝里") or t.begins_with("帘内") or t.begins_with("隔布") or t.begins_with("正在小睡"):
					l.add_theme_font_override("font", Warm.title_font())
					l.add_theme_font_size_override("font_size", 21 if not phone else 25)
					l.add_theme_color_override("font_color", Warm.INK_WARM if t.begins_with("被窝里") else Warm.PINE_DEEP)
					l.add_theme_stylebox_override("normal", Warm.make_box(Warm.GOLD_SOFT if t.begins_with("被窝里") else Warm.MINT, Color(0, 0, 0, 0), 16, 0, 16, 8))
					l.custom_minimum_size.y = maxf(l.custom_minimum_size.y, 44.0 if not phone else 52.0)
				elif t == "单独离开":
					l.add_theme_font_override("font", Warm.round_font())
					l.add_theme_font_size_override("font_size", 17 if not phone else 21)
					l.add_theme_color_override("font_color", Warm.MUTED)
					l.custom_minimum_size.y = 32.0 if not phone else 40.0

func system_back()->bool:
	if album_view_open():
		close_album_view()
		return true
	if page!="":
		drawer.guard.transition(false)
		if not daily.return_one():show_page("")
		return true
	if expanded:
		drawer.guard.transition(false)
		if drawer.options.visible:drawer.open()
		else:toggle_menu()
		return true
	if not visible:
		show()
		return true
	return false

func _bookmark_link()->void:
	var lost:=sim.days.habits.lost
	if lost.active() and not lost.paused and sim.selected==lost.finder and lost.place(sim)!="":
		button(content,"继续找雪兔书签",show_page.bind("伙伴心情"))

func _fit_corner(expected:String)->void:
	if page==expected:
		panel.size=Vector2(380 if phone else 372,566)

var preview:=-1
func visit_shop(room:int)->void:
	if room==Sim.Plan.Shops.DINER:
		sim.order(0,Sim.Plan.Shops.street(room),Sim.AREAS[room],append)
	elif Sim.Plan.Shops.interior(room):
		sim.order(room,Sim.Plan.Shops.landing(room),"进 "+Sim.AREAS[room],append)
	else:return
	if not append:show_page("")

func travel(spot:String)->void:
	if spot in ["一楼电梯","二楼电梯"] and not append:
		ride_lift(spot)
		return
	# 从家里出发，按南口、灯笼广场、北口的顺序经过市场。玩家已画的路线不插点。
	var a:=sim.actor()
	var through_market:bool=not append and spot in ["电玩城广场","电玩城","双鼓舞台"] and (a.zone in [1,2,3] or (a.zone==0 and a.p.y>17. and a.p.x> -48.))
	if through_market:
		sim.visit("商店街")
		sim.visit("灯笼广场",true)
		sim.order(0,Vector2(-49,-37.5),"北口",true)
	if not sim.visit(spot,append or through_market):return
	if append:
		sim.say("%s 已排在本队待办末尾"%spot)
		return
	if not append:show_page("")
	sim.say("前往 "+spot+(("，到了点「互动」" if phone else "，到达后按 F 互动") if spot in ["电玩城广场","双鼓舞台","抓娃娃","练习鼓","气垫球","合影亭","兑换台","选曲台","观景窗","静雪花园","街角歇脚处"] else ""))

func ride_lift(spot:String)->void:
	game.routes.ask("本队现在去"+spot+"？",sim.team(sim.selected).duplicate(),_ride.bind(spot))

func _ride(spot:String)->void:
	var loc:Array=Sim.Plan.PLACES[spot]
	if not sim.nav.allows(loc[0],Vector2(loc[1],loc[2])):
		sim.say("电梯出口暂时没有落脚处")
		return
	for i in sim.team(sim.selected):sim.clear(i)
	if sim.visit(spot):
		if page!="":show_page("")
		sim.say("前往 "+spot)

func confirm_look(key:String)->void:
	if sim.days.buy(sim,key):
		game.stats.wear(7+Sim.Days.CLOTHES.find(key),sim.selected,true)
		preview=-1
	rebuild()

func try_on(which:int)->void:
	if which not in range(13):return
	if (which<7 or which==11) and not sim.days.has_look(which,sim.selected):return
	if which==10 and not sim.days.has_look(10,sim.selected):
		notice("到南街的口袋裁缝铺试试看吧。")
		return
	game.stats.wear(which,sim.selected)
	if sim.days.has_look(which,sim.selected):
		preview=-1
		sim.actor().look=which
	else:
		preview=which
		sim.say("正在试穿，按下购买才会扣款")
	if not motion_off:game.art.twirl(sim.selected)
	rebuild()

func shift_job(j:int,change:int)->void:
	sim.relocate(j,change)
	rebuild()

func team_change(j:int,same:bool)->void:
	if same:sim.detach(j)
	else:sim.join(j)
	rebuild()

const Catalog=Sim.Pantry.Catalog

func dress_page(tint:String)->void:
	var ink:=Color(tint)
	if page=="采买":letterhead.texture=MenuArt.scene(shop)
	var paper:=Warm.box("card").duplicate() as StyleBoxFlat
	paper.content_margin_left=22 if phone else 20
	paper.content_margin_right=22 if phone else 20
	paper.content_margin_top=16
	paper.content_margin_bottom=20
	if page=="手帐":
		paper.content_margin_left=34
		paper.content_margin_right=38
		paper.content_margin_top=27
	panel.add_theme_stylebox_override("panel",paper)
	var chip_col:=Warm.PINE_SOFT
	match Warm.card_kind_for_color(tint):
		"sky":chip_col=Warm.SKY
		"berry":chip_col=Warm.BERRY_SOFT
		"pine":chip_col=Warm.MINT
		"warm":chip_col=Warm.APRICOT_SOFT
	if page!="手帐" and page!="采买":
		badge.add_theme_stylebox_override("normal",Warm.make_box(chip_col,Color(0,0,0,0),16,0,16,7))
		badge.add_theme_color_override("font_color",ink.darkened(0.14) if ink.v>0.3 else ink)
	else:
		badge.add_theme_color_override("font_color",ink)
	book.visible=true
	book.kind="diary" if page=="手帐" else "letter"
	book.queue_redraw()

# 仅显示用：当前 F 会打开货单且未开门的店名；橱窗看景、近景、摊车、贩卖机与可入座柜台不替换。
func closed_counter()->String:
	var a:=sim.actor()
	if game.north.active!="" or game.can_sit():return ""
	if a.zone==Sim.Plan.Shops.LAUNDRY and game.wash.Wash.near(sim)>=0:return ""
	var shop:=""
	if a.zone>=Sim.Plan.Shops.FIRST and Sim.Plan.Shops.interior(a.zone):
		shop=Sim.Plan.Shops.cashier(a.zone)
	elif a.zone==0 and Sim.Plan.Walk.machine_at(a.p)<0 and game.north.stall(a.p,game.CART_X)=="":
		var id:int=Sim.Plan.Shops.nearby(a.p)
		if id>=0 and not game.by_window():shop=Sim.Plan.Shops.cashier(id)
	if shop=="" or sim.open(shop):return ""
	return shop

func closed_shop_text(shop:String,short_form:=false)->String:
	var hours:=Catalog.hours(shop)
	if hours.size()<2 or sim.open(shop):return ""
	var before_open:bool=sim.minutes<float(hours[0])*60.
	var status:="未开门" if before_open else "已打烊"
	var day_word:="今天" if before_open else "明天"
	var open_h:int=hours[0]
	if short_form:return "%s · %s · %s %02d:00 开门"%[shop,status,day_word,open_h]
	var a:=sim.actor()
	var door:=""
	if Sim.Plan.Shops.interior(a.zone) or (a.zone==0 and Sim.Plan.Shops.nearby(a.p)!=Sim.Plan.Shops.DINER):
		door=Sim.Plan.Shops.action(a.zone,a.p)
	var line:="%s    ·    %s    ·    %s %02d:00 开门"%[shop,status,day_word,open_h]
	if door!="":line+="    ·    "+door
	return line+"    ·    F 看货单"

func local_counter()->String:
	var a:=sim.actor()
	if sim.story>0. or sim.meeting:return ""
	if a.zone>=Sim.Plan.Shops.FIRST:return Sim.Plan.Shops.cashier(a.zone)
	if a.zone!=0:return ""
	if game.north.active!="":return ""
	if Sim.Plan.Walk.machine_at(a.p)>=0:return Catalog.VENDING_NAME
	var room:=Sim.Plan.Shops.nearby(a.p)
	if room>=0:return "" if game.by_window() else Sim.Plan.Shops.cashier(room)
	var cart:int=game.north.STALLS.find(game.north.stall(a.p,game.CART_X))
	return Catalog.CART_NAMES[cart] if cart>=0 else ""

func share(item:String)->void:
	var art=game.art
	if art.table_zone!=sim.actor().zone or not art.ready_to_share(sim.selected):return
	var source:=local_counter()
	if page!="采买" or not orders.current(self) or not game.can_sit() or not Catalog.can_serve(source,item):return
	if not Meal.share(sim.bag,art.diners.keys(),item,source):
		sim.say("这份已经吃完了")
		rebuild()
		return
	art.serve(item)
	sim.note("大家分着吃了"+item+"，真好吃！")
	show_page("")

func purchase(item:String,source:="",batch:=false)->void:
	var a:=sim.actor()
	var counter:=local_counter()
	# 只认当前确实在店内、店门前、摊车或贩卖机旁的柜台；远程与旧位置不扣款。
	if counter=="":
		sim.say("这里不能点单，请走到店里、店门口、摊车或贩卖机前")
		return
	if source=="":source=counter
	if source!=counter or not Catalog.sells(counter,item):
		sim.say("这里买不到"+item)
		return
	if not sim.open(counter):
		var h:=Catalog.hours(counter)
		if h.size()>=2 and sim.minutes<float(h[0])*60.:sim.say(counter+"未开门，今天 %02d:00 开门，没扣钱"%int(h[0]))
		elif h.size()>=2:sim.say(counter+"已打烊，明天 %02d:00 开门，没扣钱"%int(h[0]))
		else:sim.say(counter+"已打烊，没扣钱")
		return
	if sim.bag.money<Catalog.price(counter,item):
		sim.say("萝卜币不够，没有扣款。")
		return
	if a.zone==0:
		if sim.bag.buy(sim.selected,item,counter):
			sim.days.tea.bought(sim,sim.selected,counter,item)
			sim.note(counter+" · "+item+" 已放进背包    还剩 %d 枚萝卜币"%sim.bag.money)
			if not batch:show_page("")
		else:sim.say(sim.bag.error)
		return
	var cashier:=Sim.Plan.Shops.checkout(a.zone)
	if game.art.diners.get(sim.selected,-1.)>=0.:cashier=a.p
	if not sim.order(a.zone,cashier,"购物 · "+item,true,"购物",item,1.1,true):return
	sim.say("已安排 "+Sim.HEROES[sim.selected]+" 去"+counter+"买"+item)

func accessible(i:int)->bool:
	if i==5:return true
	if i<5:return sim.nearby(sim.selected,i)
	var a:=sim.actor()
	var target:Array=Sim.Plan.PLACES["冰箱" if i==6 else "餐桌"]
	return a.zone==1 and a.p.distance_to(Vector2(target[1],target[2]))<2.8

func transfer(item:String,consume:bool)->void:
	if not accessible(origin) or (not consume and not accessible(dest)):
		sim.say("先走近对应的伙伴、冰箱或餐桌")
		return
	var result:=sim.bag.eat(origin,item) if consume else sim.bag.transfer(origin,dest,item)
	if not result:sim.say(sim.bag.error)
	else:
		if consume and origin==7:sim.dirty_dishes+=1
		sim.note(("吃掉了 " if consume else "已转交 ")+item)
	rebuild()

func inventory()->void:
	pockets.show(self)

func task(place:String,kind:String,seconds:float,item:="",solo:=true)->void:
	if not sim.visit(place,true,kind,item,seconds,solo):
		if kind in Sim.Housework.CHORES:notice(sim.message)
		return
	sim.say("已安排  ·  "+kind+item+"  ·  "+Sim.HEROES[sim.selected]+" 第 %d 项"%sim.actor().tasks.size())
	if kind in Sim.Housework.CHORES:notice(sim.message)
	if kind=="泡澡":page=""
	rebuild()

func bed_action()->void:
	if sim.actor().busy=="睡觉":
		for i in 5:
			if sim.people[i].busy=="睡觉":sim.complete(i)
		notice("大家一起起床了")
	elif not sim.sleep_together():
		notice(sim.message)
		return
	page=""
	rebuild()

func switch_bed()->void:
	if sim.is_bedtime():return
	sim.done.shared_bed=not sim.done.get("shared_bed",true)
	rebuild()

func family_links()->void:
	var links:=bar(content)
	button(links,"家庭日记",show_page.bind("家庭日记"),true,17)
	if not sim.days.tale.active() or sim.days.tale.away:
		button(links,"家庭厨房",show_page.bind("家庭厨房"),true,17)
	if sim.days.purse.unlocked:
		button(links,"伙伴心情" if sim.days.habits.invite.is_empty() else "新邀请",show_page.bind("伙伴心情"),false,17)
		var unread:=sim.days.mail.unread(sim)
		button(content,"小家的日常    ·    "+("有 %d 件新信和包裹"%unread if unread>0 else "布置、手作和出游"),show_page.bind("小家的日常"),false,16)

func daily_hub()->void:
	daily.home(self)

func activities()->void:
	daily.life(self)
func give(j:int)->void:
	if not _together(j):return
	game.routes.choose_gift(j,_choose_gift)

func _together(j:int)->bool:
	if j not in range(5) or j==sim.selected or not sim.nearby(sim.selected,j) or sim.people[j].stair>=0. or sim.actor().stair>=0.:
		sim.say("先走到伙伴身边吧")
		return false
	return true

func _choose_gift(j:int,gift:String)->void:
	if not _together(j) or sim.bag.quantity(sim.selected,gift)<1:return
	game.routes.ask("送一份"+gift+"给 "+Sim.HEROES[j]+"？",[sim.selected],_give_item.bind(j,gift))

func _give_item(j:int,gift:String)->void:
	if not _together(j) or sim.bag.quantity(sim.selected,gift)<1:return
	if sim.order(sim.actor().zone,sim.actor().p,"送礼 · "+gift,false,"送礼",str(j),1.5,true):
		sim.actor().tasks[0].gift=gift
		if page!="":show_page("")

func high_five(j:int)->void:
	if not _together(j):return
	var a:=sim.actor()
	var b:Dictionary=sim.people[j]
	var axis:Vector2=(b.p-a.p).normalized()
	var p:Vector2=a.p+axis*.82
	if axis==Vector2.ZERO or not sim.nav.allows(a.zone,p) or not sim.nav.clear(a.zone,a.p,p) or not sim.nav.clear(b.zone,b.p,p):
		sim.say("换个宽敞点的地方吧")
		return
	game.routes.ask("和 "+Sim.HEROES[j]+" 击掌？",[sim.selected,j],_clap.bind(j,p,axis))

func _clap(j:int,p:Vector2,axis:Vector2)->void:
	var a:=sim.actor()
	var b:Dictionary=sim.people[j]
	sim.clear(j)
	sim.clear(sim.selected)
	b.face=atan2(-axis.x,-axis.y)
	a.face=b.face+PI
	var pair:="%d:%d:%s"%[sim.selected,j,str(sim.time)]
	sim.queue(j,b.zone,p,"击掌","击掌",pair,2.)
	sim.queue(sim.selected,a.zone,a.p,"击掌","击掌",pair,2.6)
	page=""
	rebuild()

func bath(spring:bool,everyone:=false)->void:
	var place:="温泉" if spring else "浴室"
	var group:Array=range(5) if everyone else sim.team(sim.selected).duplicate()
	group.erase(sim.selected)
	group.push_front(sim.selected)
	if everyone and spring and game.tale.guiding() and game.tale.st.key=="spring":group=[2,3,4,1,0]
	var target:Array=Sim.Plan.PLACES[place]
	group=group.slice(0,5 if spring else 2)
	if everyone:
		if not sim.room_for_tasks(group):return
	else:
		group=Sim.Housework.bath_group(sim,group,place)
		var why:=Sim.Housework.bath_blocked(sim,group,place)
		if why!="":
			notice(why)
			return
	for rank in group.size():
		var p:=Vector2(12.82,[-5.03,-6.12,-7.21,-3.94,-2.85][rank]) if spring else Art.Bath.landing(sim,group,rank)
		sim.queue(group[rank],target[0],p,"泡澡 · "+place,"泡澡",place,14.)
		sim.people[group[rank]].tasks.back().seat=rank
	sim.say("已安排本队泡温泉" if everyone and spring else Sim.Housework.bath_message(sim,group,place))
	page=""
	rebuild()

func journal()->void:
	household.clock(self)

func toggle_wishes()->void:
	sim.days.wishes=not sim.days.wishes
	rebuild()

func notebook()->void:
	var d:=sim.days
	Journal.tabs(self)
	if sim.arcade.has("stub") and section_name not in ["心愿","接着过圣诞","约好了"]:
		label(content,d.duet.stub_title()+"   ⁕   "+str(sim.arcade.stub)+"    ·    "+str(sim.arcade.get("tickets",0))+" 张券",14,"823442")
	match section_name:
		"约好了":
			family_links()
			game.after.build(self)
		"小相册":game.keepsake.page(self)
		"接着过圣诞":
			Folio.story(self)
		"相约":invitations()
		"布置":arrange_shelf()
		"心愿":Journal.dinner(self)
		"平安夜":Journal.evening(self)
		"朋友":Entries.visitors(self)
		"委托":Entries.errands(self)
		"家居":Entries.home(self)
		"留影":
			if sim.done.get("tale_melody",false):button(content,"窗台上的小屋   ·   再看圣诞老人送礼物",game.tale.sleigh.watch,true,17)
			if game.keepsake.installed():button(content,"翻翻 Banban 的小相册",game.keepsake.open,true,17)
			header("邀请   /   "+d.postcard(sim)+"   ·   已集星标 "+str(d.stamps))
			row=bar(content)
			button(row,"去拍这张",go_photo,true,15)
			button(row,"拍下此刻" if phone else "拍下此刻 P",game.take_photo,false,15)
			if d.tracking:button(row,"收起提示",func():d.tracking=false;d.release_pose();rebuild(),false,14)
			var collected:=d.snow_collection()
			snow_hint=label(content,"",14)
			header("雪景 "+str(collected.size())+" / 4")
			var collected_mark:="●  " if OS.has_feature("web") else "✓  "
			for j in d.SNOW_CARDS.size():label(content,(collected_mark if j in collected else "○  ")+d.SNOW_CARDS[j],14)
			if not d.photos.is_empty():
				photo_ix=clampi(photo_ix,0,d.photos.size()-1)
				var pic:Dictionary=d.photos[photo_ix]
				var frame:=TextureRect.new()
				frame.custom_minimum_size=Vector2(305,189)
				frame.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
				frame.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				frame.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				content.add_child(frame)
				var tex:ImageTexture=AlbumView.household_texture(game,pic.id)
				if tex:frame.texture=tex
				else:header("原图不可用，可翻看其他照片")
				_attach_thumb_opener(frame,tex,photo_ix)
				label(content,pic.label,14)
				if pic.has("snow"):label(content,"雪景    "+d.SNOW_CARDS[pic.snow],14)
				row=bar(content)
				var prev_b:=button(row,"上一张",photo_next.bind(-1))
				label(row,"%d / %d"%[photo_ix+1,d.photos.size()],15)
				var next_b:=button(row,"下一张",photo_next.bind(1))
				prev_b.disabled=d.photos.size()<=1
				next_b.disabled=d.photos.size()<=1
			else:
				Entries.Sheets.vignette(content,"camera",phone)
				Entries.centered(self,"这里还空着，先拍一张吧。")
			header("照片会写入本机相册，记得保存游戏进度")

func host_guest()->void:
	var d:=sim.days
	var plan:=d.supper_plan(sim)
	label(content,"请"+Sim.Days.Ledger.name_of(d.guest)+"来吃饭",19,"8d3b36")
	header("最爱"+plan.dish+"   ·   团聚只分一份")
	if plan.ready:
		header(plan.dish+"已经上桌，大家回来就开饭")
	elif plan.cook>=0:
		header(Sim.HEROES[plan.cook]+" 正在准备，等上桌再集合吧")
	else:
		var missing:=PackedStringArray()
		for item in plan.missing:
			var part:String=item+" × "+str(plan.missing.count(item))
			if part not in missing:missing.append(part)
		header("还缺  "+"、".join(missing) if plan.cost else "材料齐了，随时可以准备")
		var action:String="买齐再做    %d 枚萝卜币"%plan.cost if plan.cost else "准备"+plan.dish
		if plan.dish=="热可可":action="带回热可可    %d 枚萝卜币"%plan.cost if plan.cost else "把热可可端上桌"
		button(content,Sim.HEROES[sim.selected]+"  ·  "+action,func():d.prepare_guest(sim);rebuild(),true,15)
	row=bar(content)
	var join:="一起开饭" if plan.ready else "先喝"+d.warm(sim) if d.warm(sim)!="" else "空手团聚"
	button(row,join,game.celebrate,plan.ready,15)
	button(row,"取消邀请",invite_guest.bind(d.guest),false,15)
	header("现在集合会停下所有行程，包括备餐" if plan.cook>=0 else "集合会停下行程，已买的材料仍在包里")

func invite_guest(who:String)->void:
	var d:=sim.days
	if d.invite("" if d.guest==who else who):
		sim.say(Sim.Days.Ledger.name_of(who)+"答应来家里吃饭啦！" if d.guest!="" else "收起邀请函")
		content.get_parent().scroll_vertical=0
	rebuild()

func resume_tale()->void:
	show_page("")
	game.tale.resume()

func section(name:String)->void:
	if album_view_open():close_album_view(false)
	showing_eve_notes=false
	section_name=name
	content.get_parent().scroll_vertical=0
	rebuild()

func claim(token:String)->void:
	sim.days.accept(sim,token)
	rebuild()

func follow_order(i:int)->void:
	game.set_hero(i)
	show_page("待办")

func place_item(key:String)->void:
	sim.days.toggle(sim,key)
	rebuild()

func buy_item(key:String)->void:
	if sim.days.buy(sim,key) and key in Sim.Days.CLOTHES:
		if not motion_off:game.art.twirl(sim.selected)
	rebuild()

func play_item(key:String)->void:
	var action:Array=Sim.Days.USE[key]
	var p:Array=Sim.Plan.PLACES[action[0]]
	sim.order(p[0],Vector2(p[1],p[2]),action[1],true,"家居",key,1.4,true)
	show_page("")

func go_photo()->void:
	var who:int=sim.days.stamps%5
	if not sim.room_for_tasks([who]):
		notice(sim.message)
		return
	game.set_hero(who)
	if not sim.days.start_photo(sim,phone):
		notice(sim.message)
		return
	show_page("")

func photo_next(by:int)->void:
	if sim.days.photos.is_empty():
		photo_ix=0
		rebuild()
		return
	if sim.days.photos.size()<=1:return
	photo_ix=posmod(photo_ix+by,sim.days.photos.size())
	rebuild()

# 缩略图本身即大图入口；透明点击层不改变 TextureRect 的尺寸、拉伸与所在容器。
func _attach_thumb_opener(frame:TextureRect,tex:ImageTexture,at:int)->void:
	var open_btn:=Button.new()
	open_btn.name="PhotoThumbButton"
	open_btn.text=""
	open_btn.focus_mode=Control.FOCUS_NONE
	# 短点放大，拖动仍交给手帐的 ScrollContainer。
	open_btn.mouse_filter=Control.MOUSE_FILTER_PASS
	open_btn.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	open_btn.tooltip_text="点开大图" if phone else "点开大图  ·  ← → 翻页  ·  Esc 返回手帐"
	open_btn.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	open_btn.add_theme_stylebox_override("pressed",StyleBoxEmpty.new())
	open_btn.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	open_btn.add_theme_stylebox_override("hover",style("f3bc6230",0))
	open_btn.pressed.connect(open_album_view.bind(at))
	frame.add_child(open_btn)
	open_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tag:=Label.new()
	tag.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tag.text="看大图" if tex else "查看说明"
	tag.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tag.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	tag.add_theme_font_override("font",bold)
	tag.add_theme_font_size_override("font_size",20 if phone else 13)
	tag.add_theme_color_override("font_color",Color(Paper.PAPER))
	tag.add_theme_stylebox_override("normal",style("18312ee0",6))
	open_btn.add_child(tag)
	var place_tag:=func():
		if not is_instance_valid(tag) or not is_instance_valid(frame):return
		var ts:Vector2=tag.get_combined_minimum_size()
		var drawn_w:float=frame.size.x
		if tex!=null and tex.get_height()>0:drawn_w=minf(frame.size.x,frame.size.y*tex.get_width()/float(tex.get_height()))
		tag.position=Vector2(maxf(4.,frame.size.x*.5+drawn_w*.5-ts.x-10.),8.)
		tag.size=ts
	frame.resized.connect(place_tag)
	place_tag.call()

func album_view_open()->bool:
	return is_instance_valid(album_viewer) and album_viewer.is_open()

func open_album_view(at_index:=-1)->void:
	var photos:Array=sim.days.photos
	if photos.is_empty():return
	if album_view_open():
		photo_ix=clampi(photo_ix if at_index<0 else at_index,0,photos.size()-1)
		album_viewer.show_index(photo_ix,true)
		return
	photo_ix=clampi(photo_ix if at_index<0 else at_index,0,photos.size()-1)
	var sc:=content.get_parent() as ScrollContainer
	album_layout+=1
	album_scroll_saved=sc.scroll_vertical if sc!=null else 0
	album_return_page=page
	album_return_section=section_name
	_clear_album_input()
	if is_instance_valid(notice_label) and notice_label.visible:notice_label.hide()
	if not is_instance_valid(album_viewer):
		album_viewer=AlbumView.new()
		var host:Node=game if game is Node else self
		host.add_child(album_viewer)
		album_viewer.layer=maxi(layer+32,64)
		album_viewer.setup(self)
		album_viewer.close_requested.connect(close_album_view.bind(true))
		album_viewer.page_changed.connect(func(at:int):photo_ix=clampi(at,0,maxi(0,sim.days.photos.size()-1)))
	album_viewer.open_album(photo_ix)

func close_album_view(sync_selection:=true)->void:
	if not is_instance_valid(album_viewer) or not album_viewer.is_open():return
	var viewed:int=album_viewer.current_index()
	var n:int=sim.days.photos.size()
	if sync_selection:photo_ix=(clampi(viewed,0,n-1) if n>0 else 0)
	var restore_scroll:bool=sync_selection and page=="手帐" and section_name=="留影" and page==album_return_page and section_name==album_return_section and visible
	if restore_scroll:
		rebuild()
		# 先等缩略图和标题排完，再按新的内容高度恢复滚动位置。
		if album_scroll_saved>0:_restore_album_scroll(album_scroll_saved,album_layout)
	_clear_album_input()
	album_viewer.dismiss()

func _restore_album_scroll(scroll_pos:int,revision:int)->void:
	var sc:=content.get_parent() as ScrollContainer
	if not is_instance_valid(sc):return
	# 滚动条显隐会改变可用宽度，标题可能再次换行。首帧范围有时暂为零。
	var previous:=-1
	for attempt in 6:
		await get_tree().process_frame
		if revision!=album_layout or page!="手帐" or section_name!="留影" or not visible or album_view_open():return
		if not is_instance_valid(sc) or not is_inside_tree():return
		var bar:=sc.get_v_scroll_bar()
		var limit:=maxi(0,floori(bar.max_value-bar.page))
		if (limit>0 and limit==previous) or attempt==5:
			sc.scroll_vertical=mini(scroll_pos,limit)
			return
		previous=limit

func _clear_album_input()->void:
	if game==null:return
	if game.has_method("interrupt_moment"):game.interrupt_moment()
	if game.get("held") is Dictionary:game.held.clear()
	if game.get("pointing")!=null:game.pointing=false
	if game.get("navigating")!=null:game.navigating=false
	if game.has_method("clear_gesture"):game.clear_gesture()

func _on_menu_visibility_changed()->void:
	if not visible and album_view_open():close_album_view(false)

func _cleanup_album_viewer()->void:
	if is_instance_valid(album_viewer):
		album_viewer.dismiss()
		if not album_viewer.is_queued_for_deletion():album_viewer.queue_free()

func favorite(save_it:bool)->void:
	preview=-1
	if save_it:
		sim.days.favorite=sim.people.map(func(person):return person.look)
		sim.say("五只的搭配都记好啦")
	elif sim.days.favorite.size()==5:
		for i in 5:sim.people[i].look=sim.days.favorite[i]
		sim.say("已换回收藏的造型")
	rebuild()

func answer_moment()->void:
	game.interact()

func offer_action(text:String)->void:
	prompt.text=text
	prompt.show()

func tick_subtitle(dt:float)->void:
	if not speaker.is_visible_in_tree() or speech_id<0:
		_subtitle.finish()
		return
	_subtitle.show_line(words,words.text,Sim.HEROES[speech_id],motion_off,1.25)
	_subtitle.tick(dt)

func speech(id:int,text:String)->void:
	var m:Node3D=game.art.models[id]
	if not m.visible or game.camera.is_position_behind(m.position):return
	var p:Vector2=game.camera.unproject_position(m.position+Vector3.UP*1.32*Art.RATIO[id])
	if sim.days.night.ending and id==4:p.y=126.
	speech_id=id
	speech_text=text
	words.text=Sim.HEROES[id]+"   "+text
	speaker.size=Vector2.ZERO
	speaker.position=Vector2(clampf(p.x-speaker.size.x*.5,24.,1256.-speaker.size.x),clampf(p.y-speaker.size.y,76.,576.))
	speaker.show()

func prep_together()->void:
	if sim.days.night.prepare(sim,phone):
		show_page("")
		game.set_hero(4)

func invitations()->void:
	var n:=sim.days.night
	var c:=n.card()
	Folio.pair(self,c)
	header(c[4])
	if n.active<0:
		row=bar(content)
		button(row,"一起去",meet_pair,true)
		button(row,"换个约定",func():n.next_offer(sim);rebuild())
		button(row,"晚点再去",func():n.mute_until=sim.time+90.;show_page(""),false,14)
		header("只安排约定的两位，保留原编队和其他行程")
	else:
		for id in n.pair():
			button(content,Sim.HEROES[id]+"    "+sim.current(id),watch_friend.bind(id))
		button(content,"取消这次邀约",func():n.cancel(sim);rebuild())
	header("第一次赴约可得到「"+c[3]+"」")
	if n.last>=0:
		var souvenir:Array=n.CARDS[n.last]
		label(content,"上次在"+souvenir[2],17)
		header(souvenir[5])
	button(content,"布置房间与玩偶",show_page.bind("房间布置"))
	button(content,"查看纪念架",section.bind("布置"))
	button(content,"伙伴提醒  ·  "+("开" if n.show_card else "关"),func():n.show_card=not n.show_card;rebuild())

func watch_friend(id:int)->void:
	show_page("")
	game.set_hero(id)

func meet_pair()->void:
	if sim.days.night.join(sim):watch_friend(sim.days.night.card()[0])

func cycle_setting(key:String)->void:
	var n:=sim.days.night
	n.settings[key]=(n.settings[key]+1)%3
	if sim.actor().zone==1:sim.days.use(sim,key)
	rebuild()

func arrange_shelf()->void:
	shelf.page(self)

func view_shelf()->void:
	var a:=sim.actor()
	if a.tasks.size()>=24 or sim.meeting or sim.story>0.:
		sim.say("等手头的事忙完再去吧")
		return
	sim.visit("客厅",true,"","",0.,true)
	sim.say("到客厅后就能看到纪念架")
	rebuild()

func pick_trip(id:int)->void:
	if sim.days.night.active<0:
		sim.days.night.cursor=id
		section("相约")

func pick_charm(id:int)->void:
	shelf.pick(self,id)

func place_charm(spot:int)->void:
	shelf.place(self,spot)

func reset_charms()->void:
	shelf.auto_arrange(self)

func open_mail(to:String)->void:
	if to=="心愿":to=game.after.first()
	section_name=to
	if page=="手帐":section(to)
	else:show_page("手帐")
