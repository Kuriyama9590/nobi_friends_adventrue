extends RefCounted
## 仅雪灯街坊触屏模式使用宽屏画布，退出场景时恢复其他入口的设置。
var actions:HBoxContainer
var drawer:PanelContainer
var first:Button
var door:Button
var sit:Button
var shop_button:Button
var names:=[]
var original_aspect:int
var left:=0.
var right:=1280.
var window:Window

func install(ui)->void:
	actions=HBoxContainer.new()
	drawer=PanelContainer.new()
	window=ui.get_window()
	original_aspect=window.content_scale_aspect
	window.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	ui.tree_exiting.connect(restore)
	ui.add_child(actions)
	actions.add_theme_constant_override("separation",14)
	var game=ui.game
	first=key(ui,actions,"互动",game.interact)
	door=key(ui,actions,"进店",game.shop_door)
	sit=key(ui,actions,"入座",game.shop_sit)
	ui.add_child(drawer)
	drawer.add_theme_stylebox_override("panel",ui.style("fff9effc",23))
	var col:=VBoxContainer.new()
	drawer.add_child(col)
	col.add_theme_constant_override("separation",12)
	var bar:=ui.bar(col) as HBoxContainer
	ui.label(bar,"雪灯街坊",30)
	key(ui,bar,"冬日手帐",ui.open_mail.bind("心愿"))
	key(ui,bar,"保存",game.save_game)
	key(ui,bar,"继续上次",game.load_game)
	key(ui,bar,"收起",ui.toggle_menu)
	var team:=ui.bar(col) as HBoxContainer
	for i in 5:
		var b:=key(ui,team,ui.Sim.HEROES[i],pick.bind(ui,i))
		var pic:=AtlasTexture.new()
		pic.atlas=ui.Paper.FACE
		pic.region=Rect2(i*192,0,192,192)
		b.icon=pic
		b.expand_icon=true
		b.add_theme_constant_override("icon_max_width",61)
		names.append(b)
	var grid:=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",11)
	grid.add_theme_constant_override("v_separation",12)
	col.add_child(grid)
	for i in ui.PAGES.size():
		var b:=key(ui,grid,ui.PAGES[i],ui.show_page.bind(ui.PAGES[i]))
		b.custom_minimum_size=Vector2(244,112)
		b.icon=ui.Paper.pictures[i]
		b.expand_icon=true
		b.add_theme_constant_override("icon_max_width",68)
		b.add_theme_constant_override("h_separation",14)
		if ui.PAGES[i]=="采买":shop_button=b
	var shortcuts:=ui.bar(col) as HBoxContainer
	key(ui,shortcuts,"全员集合",ui.sim.gather)
	key(ui,shortcuts,"停止本队",ui.sim.cancel)
	key(ui,shortcuts,"暂停 / 继续",game.pause_game)
	key(ui,shortcuts,"俯看",func():game.bird=not game.bird)
	key(ui,shortcuts,"复位",game.reset_camera)
	drawer.position=Vector2(105,98)
	for b in [ui.compact,ui.invite_button]:
		b.custom_minimum_size.y=82
		b.add_theme_font_size_override("font_size",26)
	ui.invite_button.position.y=115
	ui.get_viewport().size_changed.connect(layout.bind(ui))
	layout(ui)

func restore()->void:
	if is_instance_valid(window):window.content_scale_aspect=original_aspect

func layout(ui)->void:
	var size:Vector2=ui.get_viewport().get_visible_rect().size
	ui.offset=(size-Vector2(1280,800))*.5
	var pad:=38.
	if OS.has_feature("mobile"):
		var safe:=DisplayServer.get_display_safe_area()
		var viewport:=DisplayServer.screen_get_size()
		pad=maxf(pad,maxi(safe.position.x,viewport.x-safe.end.x)*size.x/maxf(1.,viewport.x)+12.)
	left=pad-ui.offset.x
	right=size.x-pad-ui.offset.x
	ui.compact.position.x=left
	ui.invite_button.position.x=left
	if ui.page!="":ui.rebuild()

func key(ui,parent:Node,title:String,fn:Callable)->Button:
	var b:Button=ui.button(parent,title,fn,parent==actions,26)
	b.custom_minimum_size=Vector2(136,88)
	return b

func pick(ui,i:int)->void:
	ui.game.set_hero(i)
	ui.toggle_menu()

func refresh(ui)->void:
	var g=ui.game
	var a:Dictionary=ui.sim.actor()
	var inside:bool=a.zone>=ui.Sim.Plan.Shops.FIRST
	var nearby:bool=a.zone==0 and ui.Sim.Plan.Shops.nearby(a.p)>=0
	var cart:bool=a.zone==0 and g.north.stall(a.p,g.CART_X)!="" and not nearby
	var closeup:bool=g.north.active!=""
	var terrace:bool=g.dining_id()==ui.Sim.Plan.Shops.DINER
	var seated:bool=g.art.table_zone==a.zone and g.art.diners.has(ui.sim.selected)
	ui.tray.hide()
	drawer.visible=ui.expanded
	if is_instance_valid(shop_button):
		shop_button.text="采买" if ui.local_counter()!="" else "去店铺"
		shop_button.tooltip_text="" if ui.local_counter()!="" else "没有可点单的位置，打开店铺导航"
	ui.compact.visible=not ui.expanded and ui.page==""
	ui.compact.text="  ☰   "+ui.sim.clock_text()+"    菜单  "
	ui.bottom.visible=ui.page=="" and not ui.expanded and (ui.sim.story>0. or Time.get_ticks_msec()*.001<ui.sim.flash_until)
	ui.bottom.position.y=123. if inside else 578.
	if inside:ui.invite_button.hide()
	actions.visible=ui.page=="" and not ui.expanded and ui.sim.story<=0.
	door.visible=not closeup and (inside or (nearby and not terrace) or cart)
	door.text="小摊点单" if cart else ("进店" if nearby else "出店")
	sit.visible=not closeup and (seated or g.can_sit())
	sit.text="起身" if seated else "入座"
	first.visible=closeup or inside or nearby or g.near_name!="" or ui.local_counter()!="" or g.arcade.near_lamp()
	first.text="返回" if closeup else ("点单 / 分享" if seated else "点单") if inside or terrace else ("看橱窗" if g.by_window() else "外带") if nearby else ("选饮料" if ui.local_counter()==ui.Catalog.VENDING_NAME else "互动")
	actions.reset_size()
	actions.position=Vector2(right-actions.size.x,670)
	for i in names.size():names[i].modulate=Color.WHITE if i==ui.sim.selected else Color("cdc8bf")
