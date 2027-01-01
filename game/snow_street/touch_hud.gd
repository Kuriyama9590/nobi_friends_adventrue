extends RefCounted
## 仅雪灯街坊触屏模式使用宽屏画布，退出场景时恢复其他入口的设置。
const GAP:=18.

## 保留完整的 Button.text 给场景、读屏和测试，长动作分两行画在同一个圆内。
class ActionKey extends Button:
	var primary:=false

	func _has_point(point:Vector2)->bool:
		return point.distance_squared_to(size*.5)<=pow(minf(size.x,size.y)*.5,2)

	func _draw()->void:
		var c:=size*.5
		var r:=minf(c.x,c.y)
		if r<10.:return
		var down:=is_pressed()
		var ink:=Color("fff8e7") if primary else Color("254c42")
		var bg:=Color("245c4f") if primary else Color("fff4d8")
		draw_circle(c+Vector2(0,3),r*.97,Color("17241d55"),true,-1.,true)
		draw_circle(c,r,Color("fff6e2"),true,-1.,true)
		draw_arc(c,r-2.5,0.,TAU,64,Color("b57a28"),3.,true)
		draw_circle(c,r*(.825 if down else .874),bg.darkened(.14) if down else bg,true,-1.,true)
		draw_arc(c,r*(.742 if down else .79),0.,TAU,64,Color(ink,.36),1.4,true)
		var font:=get_theme_font("font")
		var words:=text.strip_edges()
		var rows:=PackedStringArray([words])
		if " / " in words:
			rows=words.split(" / ",false)
		elif words.length()>3:
			var cut:=ceili(words.length()*.5)
			rows=PackedStringArray([words.left(cut),words.substr(cut)])
		var points:=roundi(r*(.445 if rows.size()>1 else .48))
		for line in rows:
			while points>14 and font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x>r*1.37:
				points-=1
		var shift:=2. if down else 0.
		if rows.size()==1:
			var mark:=c+Vector2(0,-r*.36+shift)
			var gold:=Color("f8d07b") if primary else Color("ab6f31")
			for axis in [Vector2.RIGHT,Vector2.DOWN]:
				draw_line(mark-axis*8.,mark+axis*8.,gold,3.,true)
			draw_circle(mark,4.,gold,true,-1.,true)
		var baseline:=(font.get_ascent(points)-font.get_descent(points))*.5
		for i in rows.size():
			var row_y:=r*.178 if rows.size()==1 else (float(i)-.5)*points*1.1
			draw_string(font,Vector2(0,roundf(c.y+row_y+baseline+shift)),rows[i],HORIZONTAL_ALIGNMENT_CENTER,size.x,points,ink)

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
var action_shift:=Vector2.ZERO

func install(ui)->void:
	actions=HBoxContainer.new()
	drawer=ui.drawer.drawer
	window=ui.get_window()
	original_aspect=window.content_scale_aspect
	window.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	ui.tree_exiting.connect(restore)
	ui.add_child(actions)
	actions.mouse_filter=Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation",int(GAP))
	var game=ui.game
	shutter=ui.drawer.photo_button
	door=key(ui,actions,"进店",game.shop_door)
	sit=key(ui,actions,"入座",game.shop_sit)
	# 互动键固定在右手拇指下，进出店、入座等临时操作只向左展开。
	first=key(ui,actions,"互动",game.interact,true)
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
	if OS.has_feature("web"):
		var page:=JavaScriptBridge.get_interface("WinterWeb")
		if page!=null:
			var edge=page.insets()
			pad=maxf(pad,float(edge.side)*size.x+12.)
			safe_top=maxf(0.,float(edge.top)*size.y)
			safe_bottom=maxf(0.,float(edge.bottom)*size.y)
	elif OS.has_feature("mobile"):
		var safe:=DisplayServer.get_display_safe_area()
		var viewport:=DisplayServer.screen_get_size()
		if safe.has_area() and viewport.x>0 and viewport.y>0:
			pad=maxf(pad,maxi(safe.position.x,viewport.x-safe.end.x)*size.x/viewport.x+12.)
			safe_top=maxf(0.,safe.position.y*size.y/viewport.y)
			safe_bottom=maxf(0.,(viewport.y-safe.end.y)*size.y/viewport.y)
	left=pad-ui.offset.x
	right=size.x-pad-ui.offset.x
	ui.compact.position=Vector2(left,maxf(17.,safe_top+8.-ui.offset.y))
	ui.invite_button.position=ui.compact.position+Vector2(0,ui.compact.size.y+12.0)
	place_hours(ui,size)
	place_actions(ui)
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

func key(ui,parent:Node,title:String,fn:Callable,primary:=false)->Button:
	var b:=ActionKey.new()
	b.primary=primary
	b.text=title
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.clip_text=true
	b.add_theme_font_override("font",ui.bold)
	for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for color in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color","font_disabled_color","font_outline_color"]:
		b.add_theme_color_override(color,Color.TRANSPARENT)
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func pick(ui,i:int)->void:
	ui.game.set_hero(i)
	ui.toggle_menu()

func refresh(ui,shut_shop:String,note:String,photo_hint:=false)->void:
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
	ui.compact.text="  ≡   "+(ui.scene_clock() if ui.sim.pace>0. else "已暂停")+"    菜单  "
	var flash:bool=Time.get_ticks_msec()*.001<ui.sim.flash_until
	ui.bottom.visible=ui.page=="" and not ui.expanded and (photo_hint or ui.sim.story>0. or flash)
	# 保存和购物等短提示留在菜单下方，不压住跟随镜头里的伙伴或双手操作区。
	ui.bottom.position.y=maxf(123.,ui.compact.position.y+ui.compact.size.y+12.) if inside or photo_hint or (flash and ui.sim.story<=0.) else 578.
	if is_instance_valid(hours_label):
		hours_label.visible=note!=""
		if hours_label.text!=note:
			hours_label.text=note
			place_hours(ui,ui.get_viewport().get_visible_rect().size)
	if inside:ui.invite_button.hide()
	actions.visible=ui.page=="" and not ui.expanded and ui.sim.story<=0.
	door.visible=not closeup and (inside or (nearby and not terrace) or cart)
	door.text="小摊点单" if cart else ("进店" if nearby else "出店")
	var laundry:bool=a.zone==ui.Sim.Plan.Shops.LAUNDRY
	sit.visible=not closeup and (laundry or seated or g.can_sit())
	sit.text="起身" if seated else "入座"
	# 空地也保留互动键，和键盘 F 一样可打开生活页。
	first.show()
	if laundry:
		sit.text=g.wash.walk_text(ui.sim)
		first.text=g.wash.hint(ui.sim,true)
	elif shut_shop!="":first.text="看货单"
	else:first.text="返回" if closeup else ("点单 / 分享" if seated else "点单") if inside or terrace else ("看橱窗" if g.by_window() else "外带") if nearby else ("选饮料" if ui.local_counter()==ui.Catalog.VENDING_NAME else "互动")

func action_radius(canvas:Vector2)->float:
	return clampf(roundf(minf(canvas.x,canvas.y)*.07),52.,60.)

func run_position(canvas:Vector2)->Vector2:
	var radius:=action_radius(canvas)
	var side:=maxf(pad+radius+14.,minf(canvas.x*.115,canvas.y*.26))
	var y:=minf(canvas.y*.76,canvas.y-safe_bottom-radius-24.)
	return Vector2(canvas.x-side,maxf(safe_top+radius+12.,y)).round()

func place_actions(ui)->void:
	# 两只常用圆键共享圆心高度和半径，店铺临时操作从互动键向左展开。
	var canvas:Vector2=ui.get_viewport().get_visible_rect().size
	var radius:=action_radius(canvas)
	var diameter:=Vector2.ONE*radius*2.
	for b in [first,door,sit]:
		if b.custom_minimum_size!=diameter:b.custom_minimum_size=diameter
	actions.reset_size()
	actions.position=run_position(canvas)+action_shift-Vector2(radius+GAP+actions.size.x,radius)-ui.offset
