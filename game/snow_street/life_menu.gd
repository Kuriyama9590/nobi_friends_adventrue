extends CanvasLayer
const Sim=preload("res://snow_street/life_state.gd")
const Art=preload("res://snow_street/life_art.gd")
const PAGES=["出发","编队","待办","衣橱","背包","采买","生活","时光"]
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
var regular:=SystemFont.new()
var bold:=SystemFont.new()
var ribbon:Paper
var page_motion:Tween
var visible_page:=""
var portrait:Array=[]
var tabs:Array=[]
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
var prompt:Button
var placement:=-1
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
	sync_tray()

func sync_tray()->void:
	tray.visible=expanded
	compact.visible=not expanded and page==""
	bottom.position.y=653 if expanded else 740


func style(color:String,pad:=10)->StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=Color(color)
	box.set_corner_radius_all(3)
	box.content_margin_left=pad
	box.content_margin_right=pad
	box.content_margin_top=7
	box.content_margin_bottom=7
	box.border_color=Color("946d4929")
	box.border_width_bottom=1
	return box

func label(parent:Node,text:String,size:=16,color:="532f2b")->Label:
	var l:=Label.new()
	l.text=text
	l.add_theme_font_override("font",regular)
	l.add_theme_font_size_override("font_size",maxi(size,23) if phone and page in ["手帐","采买","房间布置"] else size)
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
	if phone and (parent==content or content.is_ancestor_of(parent)):
		b.mouse_filter=Control.MOUSE_FILTER_PASS
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",bold if active else regular)
	b.add_theme_font_size_override("font_size",maxi(24,size) if phone and page in ["手帐","采买","房间布置"] else size)
	if phone and page in ["手帐","采买","房间布置"]:b.custom_minimum_size.y=74
	b.add_theme_color_override("font_color",Color(Paper.PAPER if active else Paper.INK))
	b.add_theme_color_override("font_hover_color",Color("79292e"))
	b.add_theme_color_override("font_pressed_color",Color(Paper.PAPER))
	b.add_theme_stylebox_override("normal",style("244941ed" if active else "ebdcc385"))
	b.add_theme_stylebox_override("hover",style("e7cda8"))
	b.add_theme_stylebox_override("pressed",style(Paper.PLUM))
	b.mouse_entered.connect(func():spring(b,1.008))
	b.mouse_exited.connect(func():spring(b,1.))
	b.button_down.connect(func():spring(b,.99,0.,.077))
	b.button_up.connect(func():spring(b,1.))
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
	if role=="tab":tabs.append(patch)
	elif role=="cast":portrait.append(patch)
	return b

func bar(parent:Node)->HBoxContainer:
	var l:=HBoxContainer.new()
	l.add_theme_constant_override("separation",6)
	parent.add_child(l)
	return l

func setup(app:Node)->void:
	game=app
	sim=app.sim
	Paper.prepare()
	regular.font_names=PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"])
	regular.fallbacks=[preload("res://snow_street/diary/ChillRoundF.res"),preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")]
	bold.font_names=regular.font_names
	bold.fallbacks=regular.fallbacks.duplicate()
	bold.font_weight=700
	compact=button(self,"≡   菜单   M",toggle_menu,true,15)
	compact.position=Vector2(20,17)
	compact.tooltip_text="队伍、出发、镜头与存档    ·    M"
	invite_button=button(self,"",func():open_mail("心愿" if sim.time<8. else "相约"),false,15)
	invite_button.position=Vector2(20,63)
	invite_button.add_theme_stylebox_override("normal",style("fff5e5ea"))
	compact.add_theme_stylebox_override("normal",style("18312edb",15))
	invite_button.hide()
	prompt=button(self,"",answer_moment,true,17)
	prompt.position=Vector2(495,657)
	prompt.custom_minimum_size=Vector2(290,42)
	prompt.hide()
	speaker=PanelContainer.new()
	speaker.add_theme_stylebox_override("panel",style("fff4db",14))
	speaker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(speaker)
	words=label(speaker,"",17)
	words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	speaker.hide()
	tray.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(tray)
	var top:=bar(tray)
	top.position=Vector2(20,15)
	top.alignment=BoxContainer.ALIGNMENT_CENTER
	var banner:=Control.new()
	banner.custom_minimum_size=Vector2(205,46)
	top.add_child(banner)
	ribbon=Paper.new().mount(banner,"ribbon",regular,bold)
	clock_label=label(top,"",16,Paper.PAPER)
	clock_label.add_theme_font_override("font",bold)
	clock_label.add_theme_stylebox_override("normal",style(Paper.PINE))
	clock_label.custom_minimum_size.x=226
	pause_button=button(top,"暂停",game.pause_game,false,15)
	button(top,"保存",game.save_game,false,15)
	button(top,"继续上次",game.load_game,false,15)
	var view:=bar(tray)
	view.position=Vector2(760,18)
	button(view,"俯看 V",func():game.bird=not game.bird,false,15)
	button(view,"－",game.lift.bind(-.25))
	height=label(view,"",15,Paper.PAPER)
	height.add_theme_stylebox_override("normal",style(Paper.PINE))
	height.custom_minimum_size.x=88
	slider.min_value=.48
	slider.max_value=10.
	slider.step=.01
	slider.custom_minimum_size.x=132
	slider.focus_mode=Control.FOCUS_NONE
	slider.scrollable=false
	slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	slider.add_theme_stylebox_override("slider",style(Paper.PINE,5))
	slider.add_theme_stylebox_override("grabber_area",style(Paper.HONEY,5))
	slider.add_theme_stylebox_override("grabber_area_highlight",style("f8cc6d",5))
	slider.value_changed.connect(game.slide_height)
	view.add_child(slider)
	button(view,"＋",game.lift.bind(.25))
	button(view,"复位 R",game.reset_camera,false,15)
	button(view,"H",hide)
	var cast:=VBoxContainer.new()
	cast.position=Vector2(18,106)
	cast.add_theme_constant_override("separation",6)
	tray.add_child(cast)
	for i in 5:
		var b:=stamp(cast,"cast",i,func():game.set_hero(i),Vector2(205,65))
		roster.append(b)
	var quick:=bar(cast)
	button(quick,"全员集合",func():sim.gather();rebuild(),true,15)
	button(quick,"停止本队",func():sim.cancel();rebuild(),false,15)
	post=button(cast,"冬日手帐  ·  J",open_mail.bind("心愿"),true)
	tip=button(cast,"街坊来信",open_mail.bind("委托"),false,14)
	button(cast,"冬日小铺   /   家居与新衣",open_mail.bind("家居"),false,14)
	var shelf:=Control.new()
	tray.add_child(shelf)
	shelf.position=Vector2(249,702)
	shelf.size=Vector2(782,86)
	Paper.new().mount(shelf,"shelf",regular,bold)
	var dock:=bar(shelf)
	dock.position=Vector2(26,11)
	dock.add_theme_constant_override("separation",10)
	for j in PAGES.size():
		var b:=stamp(dock,"tab",j,show_page.bind(PAGES[j]),Vector2(82,64))
		b.tooltip_text=PAGES[j]
		tools.append(b)
	button(cast,"收起菜单    M",toggle_menu,true,14)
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
	current.add_theme_stylebox_override("normal",spacer)
	var hint:Paper=Paper.new().mount(current,"hint",regular,bold)
	hint.show_behind_parent=true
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
	var close:=button(head,"收起",show_page.bind(""),false,14)
	close.name="Close"
	close.size_flags_horizontal=Control.SIZE_SHRINK_END
	close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if phone:
		close.custom_minimum_size=Vector2(103,78)
		close.add_theme_font_size_override("font_size",24)
	var sc:=ScrollContainer.new()
	sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical=Control.SIZE_EXPAND_FILL
	sc.get_v_scroll_bar().add_theme_stylebox_override("grabber",style("ce8653",3))
	sc.get_v_scroll_bar().add_theme_stylebox_override("scroll",style("ffedca",3))
	box.add_child(sc)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",7)
	sc.add_child(content)
	orders.attach(box,sc)
	if phone:touch.install(self)
	panel.hide()
	notice_label=label(self,"",22 if phone else 18,Paper.PAPER)
	notice_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	notice_label.add_theme_font_override("font",bold)
	notice_label.add_theme_font_size_override("font_size",22 if phone else 18)
	notice_label.add_theme_stylebox_override("normal",style("203d38f2",16))
	notice_label.hide()
	sync_tray()
	rebuild()
	visibility_changed.connect(_on_menu_visibility_changed)
	tree_exiting.connect(_cleanup_album_viewer)

func scene_clock()->String:
	if sim.story>0. and sim.days.night.ending:
		return "23:59" if 16.-sim.story<4.7 else "00:00"
	return sim.clock_text()

func render()->void:
	if expanded and not phone:
		var slot:=PAGES.find("采买")
		var title:="去店铺" if local_counter()=="" else "采买"
		tabs[slot].refresh(false,title)
		tools[slot].tooltip_text=title
	var i:=sim.selected
	var a:=sim.actor()
	ribbon.refresh(false,"平安夜" if sim.date==24 and sim.month==12 else "圣诞节" if sim.date==25 and sim.month==12 else "冬日")
	post.text=sim.days.promise(sim) if sim.days.wishes else "冬日手帐   ·   J"
	post.tooltip_text="今晚的约定   ·   按 J 打开手帐"
	if sim.days.purse.unlocked:
		post.text=("收到回信" if sim.days.purse.ready else "约好了")+"   ·   %d 枚萝卜币"%sim.days.purse.coins
		post.tooltip_text="按 J 读便条，找伙伴玩或去试衣。"
	elif sim.days.tale.active():post.text="接着过圣诞   ·   J"
	tip.text="街坊来信  ·  %d 封可接"%free_letters()
	clock_label.text="%02d/%02d   %s   %d×   ¥ %d"%[sim.month,sim.date,sim.clock_text(),sim.pace,sim.bag.money]
	compact.text="≡   %s   ·   %s   M"%[scene_clock() if sim.pace>0 else "已暂停","菜单" if page=="" else "切换"]
	pause_button.text="继续" if sim.pace==0 else "暂停"
	height.text="鸟瞰" if game.bird else "俯角 %.0f°"%rad_to_deg(game.map_pitch) if game.oblique else "%.2f 米"%game.height_m
	slider.set_value_no_signal(remap(game.map_pitch,.36,1.33,.48,10.) if game.oblique else game.height_m)
	for j in 5:
		var f:Dictionary=sim.people[j]
		var t:=sim.team(j)
		var k:=sim.teams.find(t)
		var tag:="独行" if t.size()==1 else str(k+1)+"队"+("★" if t[0]==j else "")
		var desc:String=Sim.area_name(f.zone)+" · "+sim.current(j)
		portrait[j].refresh(j==i,Sim.HEROES[j],desc.left(8)+("…" if desc.length()>8 else ""),tag)
		roster[j].tooltip_text=Sim.HEROES[j]+"  "+desc
	if previous_hero!=i:
		previous_hero=i
		if not motion_off:
			portrait[i].scale=Vector2(.92,.92)
			spring(portrait[i],1.,0.,.24)
	var n:=sim.days.night
	if n.active>=0 and sim.selected in n.pair() and n.playing() and not n.answer:
		post.text=n.card()[6]+"   ·   F"
	var simple:=page=="" and not expanded
	invite_button.visible=simple and (n.suggest(sim) or (sim.time<8. and n.show_card and sim.days.wishes and sim.days.visits==0 and a.tasks.is_empty() and sim.story<=0. and not sim.meeting))
	if invite_button.visible:
		invite_button.text=("Bibi 的小纸条" if phone else "Bibi 的小纸条   ·   J") if sim.time<8. else Sim.HEROES[n.card()[0]]+" 想约你去"+n.card()[2]+"  ›"
		invite_button.size=Vector2.ZERO
	prompt.hide()
	speaker.hide()
	var info:="拖动转镜与升降   ·   Shift 画路线   ·   G 开关点地   ·   F 互动" if expanded else ""
	if game.near_name!="":info=game.near_name+"    ·    F 互动"
	if game.north.available(game.near_name):info=game.near_name+("    ·    F 坐下烤火" if game.near_name=="雪灯夜市" else "    ·    F 靠近看看")
	if game.north.active!="":info=game.north.active+"    ·    P 留影    ·    F 返回"
	if game.arcade.near_lamp():info="雪花小夜灯    ·    F 开关"
	if game.near_name in ["练习鼓","双鼓舞台","选曲台"]:info="雪夜合奏    ·    F 选搭档与开演"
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
	if a.zone==0 and Sim.Plan.Walk.machine_at(a.p)>=0:info="自动贩卖机    ·    F 选饮料"
	elif a.zone==0 and Sim.Plan.Shops.nearby(a.p)>=0 and game.north.active=="" and not game.by_window():
		info=entry+("    ·    G 露天入座 / 起身" if Sim.Plan.Shops.nearby(a.p)==Sim.Plan.Shops.DINER else "    ·    F 外带")
	elif a.zone==0 and game.north.stall(a.p,game.CART_X)!="":info+="    ·    Enter 点单"
	var shut_shop:=closed_counter()
	if not phone and shut_shop!="" and not expanded and page=="" and not sim.meeting and n.active<0 and not game.snapping:
		info=closed_shop_text(shut_shop,false)
	if sim.days.tracking:
		info="留影  ·  "+sim.days.postcard(sim)+("    /    按 P 拍照" if sim.days.in_frame(sim) else "    /    在手帐查看地点")
	if a.tasks.size():
		info=Sim.HEROES[i]+"   ·   "+sim.current(i)
		if expanded:info+="    ·    剩余 %d 项    ·    WASD 接管"%a.tasks.size()
	if sim.story>0 and sim.days.shared!="":info=Sim.Days.Ledger.caption(sim.days.last_moment)
	elif sim.story>0:info="平安夜    ·    "+("嘘，快到零点啦" if sim.story>7. else "圣诞快乐！" if sim.story>3. else "明年也一起过吧")
	if sim.story<=0 and n.active>=0 and i in n.pair():
		if n.playing():
			var reply:=n.elapsed>3.5 or n.answer
			var who:int=n.card()[1 if reply else 0]
			if simple:
				speech(who,n.card()[5 if reply else 4])
				if not n.answer:offer_action(("" if phone else "F    ")+n.card()[6])
			info="按 P 留影    ·    "+n.card()[2]
		elif a.busy==n.WAIT:info="等另一位伙伴来  ·  J 查看邀约"
	if sim.story>0 and n.ending:
		var t:=16.-sim.story
		clock_label.text="围炉   %s   %d×   ¥ %d"%[scene_clock(),sim.pace,sim.bag.money]
		var line:=0 if t<2.2 else 1 if t<4.7 else 2 if t<6.9 else 3 if t<9.5 else 4 if t<12.3 else 5
		var dialogue:=["今天还来得及抱一下吗？","来得及。","先松一下。","刚才那个是昨天的。","圣诞快乐！","下一位。"]
		if simple:
			speech([0,1,0,0,0,4][line],dialogue[line])
			if t>5. and t<9.5 and not n.closer:offer_action("再抱紧一点" if phone else "F    再抱紧一点")
			if n.closer and line==4:speech(1,"阿嚏！……乐。")
		info="平安夜  ·  23:59" if t<4.7 else "圣诞节  ·  00:00"+("" if phone else "     P 留影    Esc 离开")
	elif sim.story<=0 and sim.time<8. and entry=="" and a.tasks.is_empty() and not sim.meeting:
		info="WASD 走动    ·    拖动转镜    ·    J 读小纸条    ·    M 菜单"
	var flash_on:=not n.ending and not n.playing() and Time.get_ticks_msec()*.001<sim.flash_until
	if flash_on:info=sim.message
	var fitting_spot:int=game.fitting.nearby()
	if fitting_spot>=0 and not flash_on:info=game.fitting.hint(fitting_spot)
	var episode:String=game.eve.nearby()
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
	if simple and not game.snapping and game.yard.nearby() and a.tasks.is_empty():
		offer_action(("" if phone else "F    ")+game.yard.label())
		if not flash_on:info="后院长椅   ·   和大家一起玩雪"
	var hours_hint:=""
	if phone and shut_shop!="" and not expanded and page=="" and not sim.meeting and n.active<0 and not n.ending and not game.snapping and sim.story<=0. and a.tasks.is_empty() and not sim.days.tracking and Time.get_ticks_msec()*.001>=sim.flash_until:
		hours_hint=closed_shop_text(shut_shop,true)
	bottom.visible=info!="" and page==""
	if displayed!=info:
		displayed=info
		current.text=info
		if not motion_off:
			if hint_motion:hint_motion.kill()
			current.modulate.a=.42
			hint_motion=current.create_tween()
			hint_motion.tween_property(current,"modulate:a",1.,.18)
	if page=="手帐" and section_name=="留影" and is_instance_valid(snow_hint):
		var now:=sim.days.snow_card(sim.minutes)
		snow_hint.text="户外加拍    "+sim.days.SNOW_CARDS[now]+"\n约 %d 分钟后雪势变化，随时可自由拍照"%ceili(15.-fmod(sim.minutes,15.))
	if page in ["背包","待办","生活","时光","采买","手帐","房间布置"] and not (page=="手帐" and section_name=="留影"):
		var new_sig:=str([sim.days.wave,sim.people.map(func(f):return f.tasks.size()),a.tasks.size(),a.zone,sim.dirty_dishes,sim.bag.money,sim.bag.items(7),sim.book.size(),sim.pace,int(sim.minutes/60),sim.done.get("folded",false),a.busy,sim.is_bedtime()])
		if page=="采买":
			var counter:=local_counter()
			if orders.owner.is_empty() or orders.key(self)!=orders.owner or counter=="":
				orders.reset()
				sig=""
			new_sig+=str([sim.selected,counter,game.art.diners,game.art.meal.since,Meal.available(sim.bag,game.art.diners.keys(),counter),sim.bag.items(i)])
		if page=="时光":new_sig+=game.stats.status()
		if page=="手帐":new_sig+=str(sim.bag.items(i))+str(sim.bag.items(5))+str(sim.bag.items(6))
		if page=="生活":
			for m in 5:new_sig+="1" if sim.nearby(i,m) else "0"
		if sig!=new_sig and not refreshing:
			sig=new_sig
			refreshing=true
			rebuild.call_deferred()

	if phone:
		touch.refresh(self,shut_shop,hours_hint)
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
		if fitting_spot>=0 or episode!="" or game.keepsake.nearby() or game.tale.dawn.near:
			touch.actions.reset_size()
			touch.actions.position.x=touch.right-touch.actions.size.x
	sync_notice(flash_on)
	game.eve.invite.refresh(game,episode)
	game.tale.render(self)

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
	for c in [compact,invite_button,prompt,speaker,bottom,badge]:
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

func show_page(name:String)->void:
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
	page="" if name==page else name
	if page=="房间布置":
		game.display_home.room=sim.selected
		game.display_home.slot=sim.selected*2
	origin=sim.selected
	dest=5
	append=false
	content.get_parent().scroll_vertical=0
	rebuild()

func header(text:String)->void:
	label(content,text,14,"35665b").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func rebuild()->void:
	album_layout+=1
	if page!="手帐" or section_name!="平安夜":showing_eve_notes=false
	if page!="" or expanded:game.eve.invite.refresh(game,"")
	if page=="采买" and local_counter()=="":
		orders.reset()
		page=""
	if page!="":expanded=false
	if page=="手帐" and section_name=="布置" and sim.story>0.:
		section_name="心愿"
	sync_tray()
	refreshing=false
	var id:=sim.selected
	var a:=sim.actor()
	for j in PAGES.size():
		var on:bool=PAGES[j]==page
		tabs[j].refresh(on,PAGES[j])
		if tabs[j].get_meta("on",false)!=on:
			tabs[j].set_meta("on",on)
			var lift:Tween=tabs[j].get_meta("lift") if tabs[j].has_meta("lift") else null
			if lift:lift.kill()
			lift=tabs[j].create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tabs[j].set_meta("lift",lift)
			lift.tween_property(tabs[j],"position:y",-7. if on else 0.,.0 if motion_off else .21)
	var illustrated:=page in ["手帐","采买","房间布置"]
	var left:=739. if page in ["采买","房间布置"] else (140. if illustrated else 884.)
	if phone and page!="":
		panel.scale=Vector2.ONE if illustrated else Vector2(1.22,1.22)
		left=42. if page=="手帐" else touch.right-(728. if illustrated else 464.)
		if page==visible_page:panel.position.x=left
	journal_shade.visible=page=="手帐"
	if journal_shade.visible:
		journal_shade.position=-offset
		journal_shade.size=get_viewport().get_visible_rect().size
	var binding:=panel.get_node_or_null("JournalBinding") as Control
	if binding:binding.visible=page=="手帐" or page=="" and visible_page=="手帐"
	if page!=visible_page:
		if page!="":Folio.reset_frame(self)
		if page_motion:page_motion.kill()
		page_motion=panel.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if page=="":
			page_motion.tween_property(panel,"position:x",942.,.0 if motion_off else .14)
			page_motion.tween_property(panel,"modulate:a",0.,.0 if motion_off else .13)
			page_motion.chain().tween_callback(panel.hide)
		else:
			panel.show()
			panel.position.x=left+(48. if visible_page=="" else 17.)
			panel.modulate.a=.12 if visible_page=="" else .7
			page_motion.tween_property(panel,"position:x",left,.0 if motion_off else .23)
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
	badge.add_theme_font_override("font",display_font if illustrated else bold)
	panel.position.y=56. if page=="手帐" else (34. if illustrated else 80.)
	panel.size=Vector2(517,730) if page in ["采买","房间布置"] else (Vector2(1000,676) if illustrated else Vector2(372,566))
	if phone:
		panel.position.y=22. if illustrated else 48.
		panel.size=Vector2(728,752) if page in ["采买","房间布置"] else (Vector2(1196,752) if illustrated else Vector2(380,566))
		index_page.custom_minimum_size.x=310
	panel.add_theme_stylebox_override("panel",edge)
	book.show_behind_parent=not illustrated
	badge.add_theme_font_size_override("font_size",(34 if phone else 24) if illustrated else 20)
	badge.add_theme_color_override("font_color",Color(Paper.PAPER))
	badge.text=page+"   ·   "+Sim.HEROES[id]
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
			letterhead.texture=MenuArt.scene("")
			# 「房间布置」按钮打开独立面板，手帐里的同名内部页实际是纪念架。
			badge.text="纪念架" if section_name=="布置" else Journal.TABS.get(section_name,section_name)
			notebook()
			Folio.finish_page(self)
		"出发":
			button(content,"追加到待办末尾" if append else "直接出发   ·   点击改为追加",func():append=not append;rebuild(),append)
			row=bar(content)
			for which in 2:button(row,game.fitting.PLACE[which],game.fitting.visit.bind(which),true,16)
			button(row,Sim.AREAS[25],visit_shop.bind(25),true,16)
			row=bar(content)
			var quick_stops:=["电玩城广场","电玩城","双鼓舞台"] if a.zone not in [4,5] else ["电玩城广场","双鼓舞台","下楼" if a.zone==5 else "上楼"]
			for spot in quick_stops:
				button(row,spot,travel.bind(spot),true,15)
			for zone in ([4,5,0,1,2,3] if a.zone in [4,5] else [1,2,3,0,4,5]):
				header(Sim.AREAS[zone])
				var n:=0
				for place in Sim.Plan.PLACES:
					if Sim.Plan.PLACES[place][0]!=zone or place in quick_stops:continue
					if n%3==0:row=bar(content)
					n+=1
					button(row,place,travel.bind(place),false,15)
			header("进店逛逛    ·    进门后点「出店」返回" if phone else "进店逛逛    ·    进门后按 Enter 返回")
			for room in range(Sim.Plan.Shops.FIRST,Sim.AREAS.size()):
				if room%3==0:row=bar(content)
				var name_on_door:String=Sim.AREAS[room]
				button(row,name_on_door+(" · 露天" if room==Sim.Plan.Shops.DINER else ""),visit_shop.bind(room),false,14)
		"编队":
			header("点击下方成员加入或离开当前队")
			for j in 5:
				if j==id:continue
				row=bar(content)
				var same:bool=j in sim.team(id)
				button(row,Sim.HEROES[j]+("  ·  离队" if same else "  ＋  入队"),team_change.bind(j,same))
				button(row,"领队",func():sim.lead(j);rebuild())
			row=bar(content)
			button(row,"我来带队",func():sim.lead(id);rebuild())
			button(row,"单独行动",func():sim.detach(id);rebuild())
			row=bar(content)
			button(row,"各自行动",func():sim.choose_preset(0);rebuild())
			button(row,"两双一单",func():sim.choose_preset(1);rebuild())
			button(content,"自由活动  ·  "+("已开启" if a.auto else "未开启"),func():a.auto=not a.auto;rebuild(),a.auto)
			header("开启后，未操控的独行伙伴会自己找事做")
			row=bar(content)
			button(row,"记住编队",func():sim.saved_teams=sim.teams.duplicate(true);rebuild())
			if sim.saved_teams.size():button(row,"恢复编队",func():sim.choose_preset(2);rebuild())
			for t in sim.teams:
				var names:=[]
				for m in t:names.append(Sim.HEROES[m])
				label(content,"   ›   ".join(names),15)
		"待办":
			header("只调整当前角色    ·    最多 24 项")
			button(content,"清空个人待办",func():sim.clear(id);rebuild())
			if a.tasks.is_empty():label(content,"现在有空，想去哪里呢？")
			for j in a.tasks.size():
				row=bar(content)
				label(row,"%02d  %s"%[j+1,Sim.Days.Ledger.caption(a.tasks[j].label).left(10)],15)
				if j:button(row,"↑",shift_job.bind(j,-1))
				if j+1<a.tasks.size():button(row,"↓",shift_job.bind(j,1))
				button(row,"删",shift_job.bind(j,0))
		"衣橱":
			row=bar(content)
			button(row,"去服装店",game.fitting.visit.bind(0),false,15)
			button(row,"卧室试衣间",game.fitting.visit.bind(1),false,15)
			var designs=game.art.Wardrobe.Designs
			button(content,"日常   ·   "+designs.title(22,id),try_on.bind(12),a.look==12,16)
			if sim.days.has_look(11,id):
				button(content,"平安夜   ·   "+designs.title(21,id),try_on.bind(11),a.look==11,16)
			if sim.days.has_look(10,id):
				button(content,"专属冬装   ·   "+game.fitting.NAMES[id],try_on.bind(10),a.look==10,16)
			row=bar(content)
			button(row,"记住全家",favorite.bind(true),false,14)
			if sim.days.favorite.size():button(row,"穿回收藏",favorite.bind(false),false,14)
			button(row,"全队同款",func():
				if sim.team(id).any(func(j):return not sim.days.has_look(a.look,j)):
					notice("每只的冬装都不一样，等这一队都有了再一起穿吧。")
					return
				for j in sim.team(id):sim.people[j].look=a.look
				sim.say("已给本队换装"),true,14)
			var shown:=0
			for j in Art.OUTFITS.size():
				if j<7 and not sim.days.has_look(j,id):continue
				if shown%2==0:row=bar(content)
				shown+=1
				var pick:=stamp(row,"look",j,try_on.bind(j),Vector2(148,68))
				var price:="" if sim.days.has_look(j) else "¥ "+str(Sim.Days.Ledger.PRICES[Sim.Days.CLOTHES[j-7]])
				pick.get_child(0).refresh((preview if preview!=-1 else a.look)==j,Art.OUTFITS[j],str(id),price)
				pick.tooltip_text="试穿  ·  确认后才会扣款" if price!="" else "点击换装"
			if preview>=7 and preview<10:
				var key:String=Sim.Days.CLOTHES[preview-7]
				var pay:=button(content,"买下"+Art.OUTFITS[preview]+"    ¥ "+str(Sim.Days.Ledger.PRICES[key]),confirm_look.bind(key),true)
				content.move_child(pay,1)
			header("泡澡时收起衣服，出浴后自动穿回")
		"背包":inventory()
		"采买":orders.build(self)
		"房间布置":game.display_home.build(self)
		"生活":activities()
		"时光":journal()
var preview:=-1
func visit_shop(room:int)->void:
	if room==Sim.Plan.Shops.DINER:
		sim.order(0,Sim.Plan.Shops.street(room),Sim.AREAS[room],append)
	elif Sim.Plan.Shops.interior(room):
		sim.order(room,Sim.Plan.Shops.landing(room),"进 "+Sim.AREAS[room],append)
	else:return
	if not append:show_page("")

func travel(spot:String)->void:
	# 从家里出发，按南口、灯笼广场、北口的顺序经过市场。玩家已画的路线不插点。
	var a:=sim.actor()
	var through_market:bool=not append and spot in ["电玩城广场","电玩城","双鼓舞台"] and (a.zone in [1,2,3] or (a.zone==0 and a.p.y>17. and a.p.x> -48.))
	if through_market:
		sim.visit("商店街")
		sim.visit("灯笼广场",true)
		sim.order(0,Vector2(-49,-37.5),"北口",true)
	sim.visit(spot,append or through_market)
	if not append:show_page("")
	sim.say("前往 "+spot+(("，到了点「互动」" if phone else "，到达后按 F 互动") if spot in ["电玩城广场","双鼓舞台","抓娃娃","练习鼓","气垫球","合影亭","兑换台","选曲台","观景窗","静雪花园","街角歇脚处"] else ""))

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
	letterhead.texture=MenuArt.scene(shop)
	var paper:=style("fff9ec",20)
	paper.set_corner_radius_all(2)
	paper.border_color=ink
	paper.set_border_width_all(0)
	paper.border_width_top=4
	paper.content_margin_top=12
	paper.content_margin_bottom=19
	if page=="手帐":
		paper.content_margin_left=34
		paper.content_margin_right=38
		paper.content_margin_top=27
		paper.border_width_top=0
	paper.shadow_size=8
	paper.shadow_color=Color("30172640")
	panel.add_theme_stylebox_override("panel",paper)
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
		sim.say("余额不足，没扣钱")
		return
	if a.zone==0:
		if sim.bag.buy(sim.selected,item,counter):
			sim.note(counter+" · "+item+" 已放进背包    ¥ "+str(sim.bag.money))
			if not batch:show_page("")
		else:sim.say(sim.bag.error)
		return
	var cashier:=Sim.Plan.Shops.checkout(a.zone)
	if game.art.diners.get(sim.selected,-1.)>=0.:cashier=a.p
	sim.order(a.zone,cashier,"购物 · "+item,true,"购物",item,1.1,true)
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
	header("查看    ·    身边的伙伴可以互相递东西")
	for j in 8:
		if j%4==0:row=bar(content)
		button(row,BOXES[j],func():origin=j;rebuild(),origin==j,14)
	header("转交到")
	for j in 8:
		if j%4==0:row=bar(content)
		button(row,BOXES[j],func():dest=j;rebuild(),dest==j,14)
	var box:=sim.bag.items(origin)
	header(BOXES[origin]+"   →   "+BOXES[dest])
	for item in box:
		row=bar(content)
		label(row,item+" × "+str(box[item]),15)
		button(row,"转交",transfer.bind(item,false))
		if Catalog.is_food(item):button(row,"吃",transfer.bind(item,true))
	if box.is_empty():label(content,"空空的")
	row=bar(content)
	for place in ["冰箱","餐桌"]:button(row,"去"+place,func():sim.visit(place))

func task(place:String,kind:String,seconds:float,item:="",solo:=true)->void:
	sim.visit(place,true,kind,item,seconds,solo)
	sim.say("已安排  ·  "+kind+item)
	if kind=="泡澡":page=""
	rebuild()

func bed_action()->void:
	if sim.actor().busy=="睡觉":
		for i in 5:
			if sim.people[i].busy=="睡觉":sim.complete(i)
	else:sim.sleep_together()
	page=""
	rebuild()

func switch_bed()->void:
	if sim.is_bedtime():return
	sim.done.shared_bed=not sim.done.get("shared_bed",true)
	rebuild()

func activities()->void:
	if sim.days.purse.unlocked and game.near_name=="厨房":
		button(content,"木勺、锅盖和小碗    ·    一起玩",game.after.go.bind(3),true,17)
	row=bar(content)
	var sleeping:bool=sim.actor().busy=="睡觉"
	var together:=button(row,"一起起床" if sleeping else "五只一起睡",bed_action,true)
	together.disabled=not sleeping and sim.is_bedtime()
	button(row,"换成分床" if sim.done.get("shared_bed",true) else "拼成大通铺",switch_bed).disabled=sim.is_bedtime()
	header("点选追加到个人待办    ·    完成后放上餐桌")
	for food in Sim.Pantry.RECIPES:
		var list:=[]
		for k in Sim.Pantry.RECIPES[food]:list.append(k+"×"+str(Sim.Pantry.RECIPES[food][k]))
		button(content,"做"+food+"    "+" ".join(list),task.bind("厨房","烹饪",5.,food,true),false,14)
	for food in sim.bag.items(7):
		var drink:bool=food in ["胡萝卜浓汤","热可可","草莓牛奶"]
		button(content,("去餐桌喝" if drink else "去餐桌吃")+food,task.bind("餐桌","吃饭",5.6 if drink else 3.,food,true))
	row=bar(content)
	button(row,"扫地" if sim.dirt else "再扫一遍",task.bind("客厅","扫地",4.))
	button(row,"洗碗  ×"+str(sim.dirty_dishes),task.bind("厨房","洗碗",3.))
	button(row,"树灯",task.bind("圣诞树","点树灯",.7))
	row=bar(content)
	button(row,"双人浴缸",bath.bind(false))
	button(row,"一起泡温泉",bath.bind(true))
	button(content,"去后院"+game.yard.label(),game.yard.visit)
	row=bar(content)
	button(row,"玩小火车",task.bind("游戏室","玩小火车",5.))
	button(row,"拉铃祈愿",task.bind("听雪亭","拉铃",1.))
	var quilt:="铺被子" if sim.done.get("folded",false) else "叠被子"
	button(content,quilt,task.bind("卧室",quilt,3.)).disabled=sim.is_bedtime()
	header("身边的伙伴")
	for j in 5:
		if j==sim.selected or not sim.nearby(j,sim.selected):continue
		row=bar(content)
		label(row,Sim.HEROES[j],15)
		button(row,"击掌",high_five.bind(j))
		button(row,"送礼",give.bind(j))
	button(content,"平安夜  ·  一起回家",game.celebrate)

func give(j:int)->void:
	if sim.bag.items(sim.selected).is_empty():
		sim.say("先在随身包里放件礼物")
		return
	sim.order(sim.actor().zone,sim.actor().p,"送礼",false,"送礼",str(j),1.5,true)

func high_five(j:int)->void:
	var a:=sim.actor()
	var b:Dictionary=sim.people[j]
	var axis:Vector2=(b.p-a.p).normalized()
	var p:Vector2=a.p+axis*.82
	if not sim.nav.allows(a.zone,p) or not sim.nav.clear(a.zone,a.p,p):
		sim.say("换个宽敞点的地方吧")
		return
	sim.clear(j)
	sim.clear(sim.selected)
	b.face=atan2(-axis.x,-axis.y)
	a.face=b.face+PI
	sim.queue(j,b.zone,p,"击掌","击掌","",2.)
	sim.queue(sim.selected,a.zone,a.p,"击掌","击掌","",2.6)
	page=""
	rebuild()

func bath(spring:bool,everyone:=false)->void:
	var place:="温泉" if spring else "浴室"
	var group:Array=range(5) if everyone else sim.team(sim.selected).duplicate()
	group.erase(sim.selected)
	group.push_front(sim.selected)
	if everyone and spring and game.tale.guiding() and game.tale.st.key=="spring":group=[2,3,4,1,0]
	var target:Array=Sim.Plan.PLACES[place]
	for rank in mini(group.size(),5 if spring else 2):
		var p:=Vector2(12.82,[-5.03,-6.12,-7.21,-3.94,-2.85][rank]) if spring else Vector2(17.05+rank*1.55,4.54)
		if sim.people[group[rank]].tasks.size()>=24:continue
		sim.queue(group[rank],target[0],p,"泡澡 · "+place,"泡澡",place,14.)
		sim.people[group[rank]].tasks.back().seat=rank
	sim.say("已安排本队泡温泉" if spring else "浴缸留给当前角色和一位队友")
	page=""
	rebuild()

func journal()->void:
	var privacy:String=game.stats.status()
	button(content,("玩家 ID" if game.stats.local_id.is_empty() else game.stats.local_id)+"   ·   "+privacy,game.welcome.open)
	row=bar(content)
	button(row,"背景音乐  "+("开" if game.music.enabled else "关"),game.toggle_sound.bind(true),game.music.enabled)
	button(row,"互动音效  "+("开" if game.eve.audio else "关"),game.toggle_sound.bind(false),game.eve.audio)
	if phone:row=bar(content)
	button(row,"说话声  "+("开" if game.chatter.enabled else "关"),game.toggle_chatter,game.chatter.enabled)
	if game.autosave.active:
		header("故事进度会自动保存在这台设备上" if game.autosave.error.is_empty() else game.autosave.error)
		row=bar(content)
		button(row,"手动保存",game.save_game)
		button(row,"读手动存档",game.load_game.bind(true)).disabled=not FileAccess.file_exists(game.user_save)
	header("游戏时钟    ·    不影响设备时间")
	row=bar(content)
	for speed in [0.,1.,2.,4.]:
		button(row,"暂停" if speed==0 else "%d×"%speed,func():sim.pace=speed;rebuild(),sim.pace==speed)
	row=bar(content)
	for hour in [9,18,21,23]:
		button(row,"%02d:%02d"%[hour,59 if hour==23 else 0],func():sim.minutes=hour*60.+(59. if hour==23 else 0.);rebuild(),false,14)
	button(content,"平安夜  ·  一起回家",game.celebrate)
	button(content,"记住跟随镜头",game.remember_view)
	if phone:
		button(content,"街景 / 斜俯视",game.toggle_view)
		header("在空地上点一下就能走过去，拖动手指可以画出路线。")
		header("轻点伙伴就能换人。想摸摸它，按住再轻轻揉一揉。")
		header("打开菜单，点「俯看」看清周围，点「复位」回到跟随镜头。")
	else:
		button(content,"点地走动  ·  "+("已开" if game.allow_ground else "已关")+"    G",game.toggle_ground)
		button(content,"街景 / 斜俯视    C",game.toggle_view)
		header("右拖转镜调俯角，左键上拖升高，滚轮拉近")
		header("Shift 拖画路线    按住右键滚轮升降")
	button(content,"界面动效  ·  "+("精简" if motion_off else "柔和"),func():motion_off=not motion_off;rebuild())
	header("今天的小事")
	for entry in sim.book:label(content,Sim.Days.Ledger.caption(entry),14)
	if not phone:
		header("1–5 切人    Q / E 转镜    B 背包    H 隐藏")
		header("Z / X 升降    V 俯看    Ctrl + S 存档")
		button(content,"切到自由看景  ·  请先保存",func():get_tree().change_scene_to_file("res://snow_street/street.tscn"))

func toggle_wishes()->void:
	sim.days.wishes=not sim.days.wishes
	rebuild()

func notebook()->void:
	var d:=sim.days
	Journal.tabs(self)
	if sim.arcade.has("stub") and section_name not in ["心愿","接着过圣诞","约好了"]:
		label(content,"雪夜合奏   ⁕   "+str(sim.arcade.stub)+"    ·    "+str(sim.arcade.get("tickets",0))+" 张券",14,"823442")
	match section_name:
		"约好了":game.after.build(self)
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
			if d.tracking:button(row,"收起提示",func():d.tracking=false;rebuild(),false,14)
			var collected:=d.snow_collection()
			snow_hint=label(content,"",14)
			header("雪景 "+str(collected.size())+" / 4")
			for j in d.SNOW_CARDS.size():label(content,("✓  " if j in collected else "○  ")+d.SNOW_CARDS[j],14)
			if not d.photos.is_empty():
				photo_ix=clampi(photo_ix,0,d.photos.size()-1)
				var pic:Dictionary=d.photos[photo_ix]
				var frame:=TextureRect.new()
				frame.custom_minimum_size=Vector2(305,189)
				frame.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
				frame.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				frame.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				content.add_child(frame)
				var path:String=game.photo_path(pic.id)
				var tex:ImageTexture=AlbumView.cached_photo_texture(path)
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
	label(content,"今晚请"+Sim.Days.Ledger.name_of(d.guest)+"来吃饭",19,"8d3b36")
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
		var action:String="买齐再做    ¥"+str(plan.cost) if plan.cost else "准备"+plan.dish
		if plan.dish=="热可可":action="带回热可可    ¥5" if plan.cost else "把热可可端上桌"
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
	game.set_hero(sim.days.stamps%5)
	sim.days.start_photo(sim,phone)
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
	button(content,"布置房间与玩偶",show_page.bind("房间布置"),true)
	var n:=sim.days.night
	if sim.actor().zone!=1:
		button(content,"去客厅看布置",view_shelf,true)
	header("选一件纪念品，再按从左到右的位置挂好")
	if placement>=0 and n.counts[placement]==0:placement=-1
	if placement>=0:
		label(content,"正在摆放  ·  "+n.CARDS[placement][3],17)
		row=bar(content)
		for j in 5:button(row,str(j+1),place_charm.bind(j),n.slots[j]==placement)
		button(row,"收起",place_charm.bind(-1),false,14)
		header("位置已占用时交换，两件都会保留")
	for j in n.CARDS.size():
		var c:Array=n.CARDS[j]
		var slot:=n.slots.find(j)
		if n.counts[j]>0:
			button(content,("第 %d 格"%(slot+1) if slot>=0 else "收藏中")+"    "+c[3]+"    ×"+str(n.counts[j]),pick_charm.bind(j),placement==j,15)
		else:
			button(content,"去"+c[2]+"    ·    "+c[3],pick_trip.bind(j),false,14).disabled=n.active>=0
	button(content,"按编号摆前五件",reset_charms)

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
	placement=id
	section("布置")

func place_charm(spot:int)->void:
	sim.days.night.arrange(placement,spot)
	rebuild()

func reset_charms()->void:
	var n:=sim.days.night
	n.slots.fill(-1)
	for j in n.CARDS.size():
		if n.counts[j]>0 and n.slots.has(-1):n.arrange(j,n.slots.find(-1))
	rebuild()

func open_mail(to:String)->void:
	if to=="心愿":to=game.after.first()
	section_name=to
	if page=="手帐":section(to)
	else:show_page("手帐")
