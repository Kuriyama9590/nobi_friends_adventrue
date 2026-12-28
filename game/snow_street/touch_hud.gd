extends RefCounted
## 仅雪灯街坊触屏模式使用宽屏画布，退出场景时恢复其他入口的设置。
var actions:HBoxContainer
var drawer:PanelContainer
var first:Button
var door:Button
var sit:Button
var shutter:Button
var shop_button:Button
var hours_label:Label
var pad:=38.
var safe_top:=0.
var safe_bottom:=0.
var original_aspect:int
var left:=0.
var right:=1280.
var window:Window

func install(ui)->void:
	actions=HBoxContainer.new()
	drawer=ui.drawer.drawer
	window=ui.get_window()
	original_aspect=window.content_scale_aspect
	window.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	ui.tree_exiting.connect(restore)
	ui.add_child(actions)
	actions.add_theme_constant_override("separation",14)
	var game=ui.game
	shutter=key(ui,actions,"拍照",game.take_photo)
	shutter.hide()
	first=key(ui,actions,"互动",game.interact)
	door=key(ui,actions,"进店",game.shop_door)
	sit=key(ui,actions,"入座",game.shop_sit)
	shop_button=ui.drawer.shop_button
	for b in [ui.compact,ui.invite_button]:
		b.custom_minimum_size.y=82
		b.add_theme_font_size_override("font_size",26)
	ui.invite_button.position.y=115
	hours_label=ui.label(ui,"",25,ui.Paper.PAPER)
	hours_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hours_label.add_theme_font_override("font",ui.bold)
	hours_label.add_theme_font_size_override("font_size",25)
	var gap:=StyleBoxEmpty.new()
	gap.content_margin_left=32
	gap.content_margin_right=32
	gap.content_margin_top=4
	gap.content_margin_bottom=4
	hours_label.add_theme_stylebox_override("normal",gap)
	var paper=ui.Paper.new().mount(hours_label,"hint",ui.regular,ui.bold)
	paper.show_behind_parent=true
	hours_label.hide()
	ui.get_viewport().size_changed.connect(layout.bind(ui))
	layout(ui)

func restore()->void:
	if is_instance_valid(window):window.content_scale_aspect=original_aspect

func layout(ui)->void:
	var size:Vector2=ui.get_viewport().get_visible_rect().size
	ui.offset=(size-Vector2(1280,800))*.5
	pad=38.
	safe_top=0.
	safe_bottom=0.
	if OS.has_feature("mobile"):
		var safe:=DisplayServer.get_display_safe_area()
		var viewport:=DisplayServer.screen_get_size()
		if safe.has_area() and viewport.x>0 and viewport.y>0:
			pad=maxf(pad,maxi(safe.position.x,viewport.x-safe.end.x)*size.x/viewport.x+12.)
			safe_top=maxf(0.,safe.position.y*size.y/viewport.y)
			safe_bottom=maxf(0.,(viewport.y-safe.end.y)*size.y/viewport.y)
	left=pad-ui.offset.x
	right=size.x-pad-ui.offset.x
	ui.compact.position=Vector2(left,maxf(17.,safe_top+8.-ui.offset.y))
	ui.invite_button.position=ui.compact.position+Vector2(0,98)
	place_hours(ui,size)
	if ui.page!="":ui.rebuild()

## 触屏营业提示与菜单同排：水平居中，空间不足时夹在菜单右缘与安全右缘之间，不碰菜单/邀请/操作键。
func hours_rect(size:Vector2,compact_pos:Vector2,compact_size:Vector2,label_size:Vector2)->Rect2:
	var offset:Vector2=(size-Vector2(1280,800))*.5
	var min_left:float=compact_pos.x+compact_size.x+20.
	var max_right:float=maxf(min_left+label_size.x,size.x-pad-offset.x)
	var center_x:float=size.x*.5-offset.x
	center_x=clampf(center_x,min_left+label_size.x*.5,max_right-label_size.x*.5)
	var center_y:float=compact_pos.y+compact_size.y*.5
	return Rect2(Vector2(center_x-label_size.x*.5,center_y-label_size.y*.5),label_size)

func place_hours(ui,size:Vector2)->void:
	if not is_instance_valid(hours_label):return
	var cs:Vector2=ui.compact.size
	if cs.x<=0. or cs.y<=0.:cs=ui.compact.get_combined_minimum_size()
	var ls:Vector2=hours_label.get_combined_minimum_size()
	var r:=hours_rect(size,ui.compact.position,cs,ls)
	if hours_label.position!=r.position:hours_label.position=r.position
	if hours_label.size!=r.size:hours_label.size=r.size

func key(ui,parent:Node,title:String,fn:Callable)->Button:
	var b:Button=ui.button(parent,title,fn,parent==actions,26)
	b.custom_minimum_size=Vector2(136,88)
	return b

func pick(ui,i:int)->void:
	ui.game.set_hero(i)
	ui.toggle_menu()

func refresh(ui,shut_shop:String,note:String)->void:
	var g=ui.game
	var a:Dictionary=ui.sim.actor()
	var inside:bool=a.zone>=ui.Sim.Plan.Shops.FIRST
	var nearby:bool=a.zone==0 and ui.Sim.Plan.Shops.nearby(a.p)>=0
	var cart:bool=a.zone==0 and g.north.stall(a.p,g.CART_X)!="" and not nearby
	var closeup:bool=g.north.active!=""
	var terrace:bool=g.dining_id()==ui.Sim.Plan.Shops.DINER
	var seated:bool=g.art.table_zone==a.zone and g.art.diners.has(ui.sim.selected)
	drawer.visible=ui.expanded
	if is_instance_valid(shop_button):
		shop_button.text="采买" if ui.local_counter()!="" else "去店铺"
		shop_button.tooltip_text="" if ui.local_counter()!="" else "没有可点单的位置，打开店铺导航"
	ui.compact.visible=not ui.expanded and ui.page==""
	ui.compact.text="  ☰   "+ui.scene_clock()+"    菜单  "
	ui.bottom.visible=ui.page=="" and not ui.expanded and (ui.sim.story>0. or Time.get_ticks_msec()*.001<ui.sim.flash_until)
	ui.bottom.position.y=123. if inside else 578.
	if is_instance_valid(hours_label):
		hours_label.visible=note!=""
		if hours_label.text!=note:
			hours_label.text=note
			place_hours(ui,ui.get_viewport().get_visible_rect().size)
	if inside:ui.invite_button.hide()
	actions.visible=ui.page=="" and not ui.expanded and ui.sim.story<=0.
	# 日常行走也能拍照。菜单、自动演出由外层收起整排操作键。
	shutter.visible=closeup or ui.sim.days.tracking or ui.sim.days.night.playing() or (not g.tale.guiding() and not ui.sim.meeting)
	door.visible=not closeup and (inside or (nearby and not terrace) or cart)
	door.text="小摊点单" if cart else ("进店" if nearby else "出店")
	var laundry:bool=a.zone==ui.Sim.Plan.Shops.LAUNDRY
	sit.visible=not closeup and (laundry or seated or g.can_sit())
	sit.text="起身" if seated else "入座"
	first.visible=closeup or inside or nearby or g.near_name!="" or ui.local_counter()!="" or g.arcade.near_lamp()
	if laundry:
		sit.text=g.wash.walk_text(ui.sim)
		first.text=g.wash.hint(ui.sim,true)
	elif shut_shop!="":first.text="看货单"
	else:first.text="返回" if closeup else ("点单 / 分享" if seated else "点单") if inside or terrace else ("看橱窗" if g.by_window() else "外带") if nearby else ("选饮料" if ui.local_counter()==ui.Catalog.VENDING_NAME else "互动")
	actions.reset_size()
	actions.position=Vector2(right-actions.size.x,minf(670.,ui.get_viewport().get_visible_rect().size.y-ui.offset.y-safe_bottom-actions.size.y-12.))
