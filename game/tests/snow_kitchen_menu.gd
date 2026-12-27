extends SceneTree
## 无窗口按钮流程。外框只提供生活菜单的公开方法，料理台控件、字体、绘制和交易使用真实脚本。
const Sim = preload("res://snow_street/life_state.gd")
const Menu = preload("res://snow_street/kitchen_menu.gd")
const Daily = preload("res://snow_street/daily_pages.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const R = Menu.Recipes
class PageHost extends ScrollContainer:
	var phone := false
	var content := VBoxContainer.new()
	var menu := Menu.new()
	var daily := Daily.new()
	var regular: Font = Folio.RoundFace
	var bold: Font = Folio.Marker
	var game := {"sim":Sim.new([])}
	var destination := ""
	var portable := false
	var page := "家庭厨房"
	func build(touch:bool) -> void:
		phone=touch
		size=Vector2(640,550) if touch else Vector2(420,540)
		horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		daily.ui=self
		daily.sim=game.sim
		content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		add_child(content)
		for i in 5:
			game.sim.people[i].zone=1
			game.sim.people[i].p=Vector2(14.55,2.05)+Vector2(.25*i,0)
		rebuild()
	func style(color:String,pad:=10) -> StyleBoxFlat:
		var box:=StyleBoxFlat.new()
		box.bg_color=Color(color)
		box.set_corner_radius_all(3)
		box.content_margin_left=pad
		box.content_margin_right=pad
		box.content_margin_top=7
		box.content_margin_bottom=7
		return box
	func button(parent:Node,words:String,action:Callable,_active:bool,size:=16) -> Button:
		var b := Button.new()
		b.text=words
		b.add_theme_font_override("font",bold if _active else regular)
		b.add_theme_font_size_override("font_size",size)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		parent.add_child(b)
		b.pressed.connect(action)
		return b
	func label(parent:Node,words:String,pt:int,color:String) -> Label:
		var l := Label.new()
		l.text=words
		l.add_theme_font_size_override("font_size",pt)
		l.add_theme_color_override("font_color",Color(color))
		parent.add_child(l)
		return l
	func bar(parent:Node) -> HBoxContainer:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",6)
		parent.add_child(row)
		return row
	func rebuild() -> void:
		for c in content.get_children():
			content.remove_child(c)
			c.queue_free()
		if portable:menu.packed_page(self)
		else:menu.page(self)
	func show_page(where:String) -> void:
		destination=where
	func visit_shop(room:int) -> void:
		destination=game.sim.AREAS[room]
	func travel(place:String) -> void:
		destination=place
	func find_button(prefix:String) -> Button:
		for child in content.find_children("*","BaseButton",true,false):
			var b:=child as Button
			if b!=null and is_instance_valid(b) and not b.is_queued_for_deletion() and b.is_visible_in_tree() and b.text.begins_with(prefix):return b
		return null
	func find_recipe(name:String) -> Button:
		for child in content.find_children("*","BaseButton",true,false):
			var b:=child as Button
			var summary:=b.get_node_or_null("Summary") as Label
			if b!=null and is_instance_valid(b) and not b.is_queued_for_deletion() and b.is_visible_in_tree() and b.text==name and summary!=null and (summary.text=="可以做" or summary.text.begins_with("缺 ")):return b
		return null
	func find_exact_button(words:String) -> Button:
		for child in content.find_children("*","BaseButton",true,false):
			var b:=child as Button
			if b!=null and is_instance_valid(b) and not b.is_queued_for_deletion() and b.is_visible_in_tree() and not b.disabled and b.text==words:return b
		return null

var checks := 0
var failed := 0
var ui:PageHost

func _initialize() -> void:
	_run.call_deferred()

func _check(value:bool,words:String) -> void:
	checks+=1
	if not value:
		failed+=1
		printerr("FAIL ",words)

func _layout() -> void:
	await process_frame
	await process_frame
	_check(ui.content.get_combined_minimum_size().x<=ui.size.x-10,"最小宽度 "+ui.menu.screen)
	for b in ui.content.find_children("*","Button",true,false):
		var right:float=b.get_global_rect().end.x-ui.global_position.x
		_check(right<=ui.size.x+1. and b.size.y>=(62 if ui.phone else 38),"按钮尺寸 "+b.text+" "+str(b.size)+" x="+str(right))
	for label in ui.content.find_children("*","Label",true,false):
		var right:float=label.get_global_rect().end.x-ui.global_position.x
		_check(right<=ui.size.x+1. and label.size.y>0,"文字在面板内 "+label.text)

func _click(prefix:String, exact:=false) -> void:
	var b := ui.find_exact_button(prefix) if exact else ui.find_button(prefix)
	_check(b!=null and not b.disabled,"可以点击「"+prefix+"」 @"+ui.menu.screen)
	if b==null or b.disabled:return
	ui.ensure_control_visible(b)
	await process_frame
	var point:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	var onscreen:bool=root.get_visible_rect().has_point(point)
	_check(onscreen,"按钮在屏内 "+prefix)
	if not onscreen:
		return
	for down in [true,false]:
		if ui.phone:
			var touch:=InputEventScreenTouch.new()
			touch.index=1
			touch.position=point
			touch.pressed=down
			root.push_input(touch,true)
		else:
			var click:=InputEventMouseButton.new()
			click.button_index=MOUSE_BUTTON_LEFT
			click.position=point
			click.global_position=point
			click.pressed=down
			root.push_input(click,true)
		await process_frame

func _ingredients(sim:Sim,items:Dictionary,shops:Dictionary={}) -> void:
	for key in items:
		for i in items[key]:
			if Menu.Catalog.KITCHEN_ORDER.has(key):_check(sim.days.kitchen.order(sim,key),"订购 "+key)
			elif shops.has(key):_check(sim.bag.buy(0,key,shops[key]),"购买 "+key)
			else:_check(sim.bag.buy(0,key),"购买 "+key)

func _touch(point:Vector2,down:bool) -> void:
	var touch:=InputEventScreenTouch.new()
	touch.index=0
	touch.position=point
	touch.pressed=down
	root.push_input(touch,true)

func _drag(from:Vector2,to:Vector2) -> void:
	var drag:=InputEventScreenDrag.new()
	drag.index=0
	drag.position=to
	drag.relative=to-from
	root.push_input(drag,true)

func _mouse(point:Vector2,down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.position=point
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	root.push_input(e,true)

func _studio() -> void:
	await _click("自由裱花")
	await _layout()
	var c:=ui.content.get_node("CakeStudio") as Menu.Cake
	var pad:Control=Control.new()
	pad.custom_minimum_size=Vector2(0,900.0)
	ui.content.add_child(pad)
	ui.content.move_child(pad,ui.content.get_children().find(c)+1)
	var scroller:ScrollContainer=ui.content.get_parent() as ScrollContainer
	await _layout()
	var start:=c.get_global_rect().get_center()
	var end:=start-Vector2(0,73)
	var before:=ui.scroll_vertical
	_check(ui.get_v_scroll_bar().max_value>ui.get_v_scroll_bar().page,"画布放在真实可滚动容器内")
	_touch(start,true)
	var simulated:=InputEventMouseButton.new()
	simulated.device=InputEvent.DEVICE_ID_EMULATION
	simulated.position=start
	simulated.button_index=MOUSE_BUTTON_LEFT
	simulated.pressed=true
	root.push_input(simulated,true)
	_drag(start,start-Vector2(0,25))
	_drag(start-Vector2(0,25),end)
	simulated.position=end
	simulated.pressed=false
	root.push_input(simulated,true)
	_touch(end,false)
	await process_frame
	_check(ui.scroll_vertical==before,"连续挤花不带动手帐")
	var plan:Dictionary=ui.menu.draft
	_check(plan.get("art",{}).get("marks",[]).size()>=6 and ui.menu.undo_steps.size()==1,"真实触控一笔多朵")
	if not plan.has("art"):
		await _click("完成裱花")
		return
	await _click("撤销")
	_check(plan.art.marks.is_empty(),"一笔撤销")
	await _click("展开  换工具")
	await _click("草莓")
	await _layout()
	_touch(start,true)
	_drag(start,end)
	_touch(end,false)
	_check(plan.art.marks.size()==1 and plan.art.marks[0].kind=="草莓" and plan.art.marks[0].y< -450,"水果松手落位")
	await _click("转动")
	await _click("展开  换工具")
	await _click("小牌")
	await _layout()
	var edit:=ui.content.find_children("*","LineEdit",true,false)[0] as LineEdit
	edit.text="来一块"
	edit.text_changed.emit(edit.text)
	_mouse(start+Vector2(41,0),true)
	_mouse(start+Vector2(41,0),false)
	_check(plan.art.marks.size()==2 and plan.art.marks[1].text=="来一块" and plan.art.marks[1].y<0,"鼠标小牌按转动后的坐标落位")
	await _click("展开  换工具")
	await _click("奶油花")
	await _layout()
	_mouse(start,true)
	var motion:=InputEventMouseMotion.new()
	motion.position=start+Vector2(66,0)
	motion.relative=Vector2(66,0)
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	_mouse(motion.position,false)
	_check(plan.art.marks.size()>6,"鼠标拖动连续挤花")
	var snapshot:=plan.duplicate(true)
	await _click("展开  套用模板")
	for template in ["花冠","爱心","星空"]:
		await _click(template+"模板")
		_check(R.valid(plan) and plan.art.marks.size()>=12,"可保存模板 "+template)
		await _click("撤销")
		_check(snapshot==plan,"撤销模板 "+template)
	await _click("清空")
	_check(plan.art.marks.is_empty() and plan.decor.is_empty(),"清除全部")
	await _click("撤销")
	_check(snapshot==plan,"恢复画面")
	await _layout()
	if not (is_instance_valid(pad) and pad.get_parent()!=null):
		pad=Control.new()
		pad.custom_minimum_size=Vector2(0,900.0)
		ui.content.add_child(pad)
		var cc:=ui.content.get_node("CakeStudio") as Menu.Cake
		if cc!=null:ui.content.move_child(pad,ui.content.get_children().find(cc)+1)
		await _layout()
	c=ui.content.get_node("CakeStudio") as Menu.Cake
	if c==null:
		_check(false,"重建后画布缺失")
	else:
		var view0:Rect2=root.get_visible_rect()
		var gutter:=Vector2(18.0,minf(c.get_global_rect().end.y+30.0,view0.end.y-30.0))
		_touch(gutter,true)
		_drag(gutter,gutter-Vector2(0,42))
		_drag(gutter-Vector2(0,42),gutter-Vector2(0,90))
		_touch(gutter-Vector2(0,90),false)
		await process_frame
		var scrolled:=false
		var y_top:float=c.get_global_rect().end.y+24.0
		var yy:float=y_top
		var spots:Array=[]
		while yy<=view0.end.y-24.0 and spots.size()<8:
			spots.append(Vector2(18.0,yy))
			spots.append(Vector2(view0.end.x-10.0,yy))
			yy+=60.0
		for spot:Vector2 in spots:
			if not view0.has_point(spot):continue
			_touch(spot,true)
			_drag(spot,spot-Vector2(0,42))
			_drag(spot-Vector2(0,42),spot-Vector2(0,90))
			_touch(spot-Vector2(0,90),false)
			await process_frame
			if ui.scroll_vertical>before:
				scrolled=true
				break
		_check(scrolled and plan==snapshot,"画布边缘仍然可滑动翻页")
	if is_instance_valid(pad):
		ui.content.remove_child(pad)
		pad.free()
	scroller.scroll_vertical=0
	await _layout()
	c=ui.content.get_node("CakeStudio") as Menu.Cake
	if c==null:
		_check(false,"恢复后画布缺失")
		return
	var view:Rect2=root.get_visible_rect()
	var canvas:Rect2=c.get_global_rect()
	_check(view.encloses(canvas.grow(-2.0)),"正常横屏画布完整可见")
	var done:Button=null
	for b in ui.content.find_children("*","Button",true,false):
		if b is Button and b.visible and b.text=="完成裱花":done=b
	if done==null:
		_check(false,"控制区完成按钮完整可见")
	else:
		_check(view.encloses(done.get_global_rect().grow(-2.0)),"控制区完成按钮完整可见")
	var rim:Vector2=canvas.position+Vector2(3.0,3.0)
	var keep_n:int=plan.art.marks.size()
	_touch(rim,true)
	_touch(rim,false)
	await process_frame
	_check(plan.art.marks.size()==keep_n and R.valid(plan),"摸盘沿不写歪数据")
	await _click("完成裱花")

func _board(kind:="KitchenHands") -> Node:
	for child in ui.content.find_children(kind,"Control",true,false):
		if is_instance_valid(child) and not child.is_queued_for_deletion():
			return child
	return null

func _wp(board:Node,work:Vector2) -> Vector2:
	return board.get_global_transform_with_canvas()*((work-board.WORK_SIZE*.5)*board._zoom()+board.size*.5)

func _press_work(board:Node,work:Vector2,down:bool) -> void:
	if ui.phone:
		var touch:=InputEventScreenTouch.new()
		touch.index=0
		touch.position=_wp(board,work)
		touch.pressed=down
		root.push_input(touch,true)
	else:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=_wp(board,work)
		click.pressed=down
		root.push_input(click,true)
	await process_frame
	await process_frame

func _finger_work(board:Node,work:Vector2,down:bool,index:int) -> void:
	var touch:=InputEventScreenTouch.new()
	touch.index=index
	touch.position=_wp(board,work)
	touch.pressed=down
	root.push_input(touch,true)
	await process_frame

func _move_work(board:Node,work:Vector2) -> void:
	if ui.phone:
		var drag:=InputEventScreenDrag.new()
		drag.index=0
		drag.position=_wp(board,work)
		drag.relative=Vector2(2,0)
		root.push_input(drag,true)
	else:
		var motion:=InputEventMouseMotion.new()
		motion.position=_wp(board,work)
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion,true)
	await process_frame

func _tap_work(board:Node,work:Vector2) -> void:
	await _press_work(board,work,true)
	await _press_work(board,work,false)

func _stroke_work(board:Node,points:Array) -> void:
	await _press_work(board,points[0],true)
	for i in range(1,points.size()):
		await _move_work(board,points[i])

func _glide_work(board:Node,points:Array) -> void:
	await _stroke_work(board,points)
	await _press_work(board,points[points.size()-1],false)

func _circle(center:Vector2,radius:float,steps:=12) -> Array:
	var pts:Array=[]
	for i in steps+1:
		pts.append(center+Vector2.RIGHT.rotated(TAU*i/steps)*radius)
	return pts

func _work_outside(board:Node) -> Vector2:
	var slack_x:float=board.size.x/board._zoom()-board.WORK_SIZE.x
	var slack_y:float=board.size.y/board._zoom()-board.WORK_SIZE.y
	if slack_x>2.:return Vector2(board.WORK_SIZE.x+slack_x*.5,70.)
	if slack_y>2.:return Vector2(180.,board.WORK_SIZE.y+slack_y*.5)
	return Vector2(-9.,70.)

func _stocks(sim:Sim,need:Dictionary) -> Dictionary:
	var out:={}
	for item in need:out[item]=sim.bag.kitchen_stock(sim.selected,item)
	return out

func _expect_deduction(sim:Sim,before:Dictionary,need:Dictionary,words:String) -> void:
	for item in need:
		var now:int=sim.bag.kitchen_stock(sim.selected,item)
		_check(int(before[item])-now==int(need[item]),words+" "+item)

func _pass_slice() -> Button:
	for child in ui.content.find_children("PassSlice","Button",true,false):
		var b:=child as Button
		if b!=null and is_instance_valid(b) and not b.is_queued_for_deletion() and b.is_visible_in_tree():return b
	return null

func _click_control(control:Control,words:String) -> void:
	_check(control!=null and is_instance_valid(control) and not control.is_queued_for_deletion() and not control.disabled,"可以点击「"+words+"」 @"+ui.menu.screen)
	if control==null or not is_instance_valid(control) or control.is_queued_for_deletion() or control.disabled:return
	ui.ensure_control_visible(control)
	await process_frame
	var point:Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	var onscreen:bool=root.get_visible_rect().has_point(point)
	_check(onscreen,"按钮在屏内 "+words)
	if not onscreen:return
	for down in [true,false]:
		if ui.phone:
			var touch:=InputEventScreenTouch.new()
			touch.index=1
			touch.position=point
			touch.pressed=down
			root.push_input(touch,true)
		else:
			var click:=InputEventMouseButton.new()
			click.button_index=MOUSE_BUTTON_LEFT
			click.position=point
			click.global_position=point
			click.pressed=down
			root.push_input(click,true)
		await process_frame

func _pass_slice_suite() -> void:
	var sim:Sim=ui.game.sim
	var k:=sim.days.kitchen
	var entry:Dictionary=k.entries[2]
	var bag_before:int=sim.bag.quantity(7,"可可夹心蛋糕")
	var left_before:int=k.left(2)
	var dirty_before:int=sim.dirty_dishes
	var used_before:int=int(entry.used)
	var tasted_before:Array=entry.tasted.duplicate(true)
	var diary_before:Dictionary=sim.days.diary.save()
	var habits_before:Dictionary=sim.days.habits.save()
	var bonds_before:Dictionary=sim.days.bonds.save()
	var mail_before:Dictionary=sim.days.mail.save()
	var wave_before:int=sim.days.wave
	var done_before:Dictionary=sim.done.duplicate(true)
	var message_before:String=sim.message
	var plate:=_pass_slice()
	_check(plate!=null and plate.is_visible_in_tree() and plate.tooltip_text=="分一块给身边的伙伴","小碟 PassSlice 真实按钮")
	await _click_control(plate,"PassSlice")
	await _layout()
	_check(ui.menu.drawer=="递蛋糕" and _has_label("这一块想给谁？") and ui.find_exact_button("先放回盘里")!=null,"PassSlice 打开选人")
	await _click("先放回盘里")
	await _layout()
	_check(ui.menu.drawer=="" and _pass_slice()!=null and sim.bag.quantity(7,"可可夹心蛋糕")==bag_before and k.left(2)==left_before and sim.dirty_dishes==dirty_before,"先放回盘里不改库存")
	await _click("手记")
	await _layout()
	await _click("可可夹心蛋糕")
	await _layout()
	plate=_pass_slice()
	_check(plate!=null and ui.menu.screen=="出锅","二次打开仍有 PassSlice")
	await _click_control(plate,"PassSlice 二次")
	await _layout()
	await _click("给 Bobo")
	await _layout()
	_check(int(entry.used)==used_before+1 and k.left(2)==left_before-1 and entry.tasted.has(1),"真实选人扣一块")
	_check(sim.bag.quantity(7,"可可夹心蛋糕")==bag_before and sim.dirty_dishes==dirty_before+1,"选人后上桌库存不变且记碗")
	plate=_pass_slice()
	_check(plate!=null,"剩余块仍有 PassSlice")
	await _click_control(plate,"PassSlice 重开")
	await _layout()
	_check(k.left(2)==left_before-1 and sim.dirty_dishes==dirty_before+1,"重开不重复扣")
	await _click_control(_pass_slice(),"PassSlice 重复")
	await _layout()
	_check(ui.menu.drawer=="" and k.left(2)==left_before-1 and sim.dirty_dishes==dirty_before+1,"重复点只收回选人")
	var actor:Dictionary=sim.actor()
	var zone_before:int=int(actor.zone)
	var position_before:Vector2=actor.p
	actor.zone=0
	actor.p=Vector2(99,99)
	plate=_pass_slice()
	await _click_control(plate,"离灶后旧 PassSlice")
	_check(k.left(2)==left_before-1 and sim.dirty_dishes==dirty_before+1,"离灶后旧按钮不多扣")
	actor.zone=zone_before
	actor.p=position_before
	ui.rebuild()
	await _layout()
	var attempts:=0
	while k.left(2)>0 and attempts<5:
		attempts+=1
		var remaining:int=k.left(2)
		plate=_pass_slice()
		_check(plate!=null,"可继续分食 %d 块"%remaining)
		if plate==null:break
		await _click_control(plate,"PassSlice 分食 %d"%remaining)
		await _layout()
		if remaining==2:await _click("给 Bibi")
		elif remaining==1:await _click("我来吃")
		else:await _click("给 Banban")
		await _layout()
		if k.left(2)>=remaining:
			_check(false,"分食一轮后份数未减 remaining=%d"%remaining)
			break
	_check(k.left(2)==0 and sim.bag.quantity(7,"可可夹心蛋糕")==bag_before and _pass_slice()==null,"吃完后 PassSlice 隐藏且库存独立")
	entry.used=used_before
	entry.tasted=tasted_before
	sim.dirty_dishes=dirty_before
	sim.days.diary.restore(diary_before)
	sim.days.habits.restore(habits_before)
	sim.days.bonds.restore(bonds_before)
	sim.days.mail.restore(mail_before)
	sim.days.wave=wave_before
	sim.done=done_before.duplicate(true)
	sim.message=message_before
	ui.rebuild()
	await _layout()
	_check(k.left(2)==left_before and sim.bag.quantity(7,"可可夹心蛋糕")==bag_before and _pass_slice()!=null,"专项还原旧夹具")

func _hands_suite() -> void:
	var sim:Sim=ui.game.sim
	var k:=sim.days.kitchen
	# —— 胡萝卜浓汤：煮汤三步全手势 ——
	var mark:int=k.entries.size()
	sim.bag.money=9999
	_ingredients(sim,R.SOUP)
	await _click("食谱")
	await _click("汤与炖菜")
	await _click("胡萝卜浓汤")
	await _click("一起动手")
	var board:=_board()
	_check(board!=null and board.get_parent()==ui.content,"合做页挂载真实案板")
	if board==null:return
	_check(board.method=="煮汤" and board.course==0 and board._pointer==-2,"案板切配初始状态")
	_check(board._note.text=="点虚线，或沿虚线切开　0 / 3","切配提示 "+board._note.text)
	await _press_work(board,Vector2(320,110),true)
	_check(board._pointer==-2 and board.bits==0,"虚线外按下不落刀")
	await _press_work(board,Vector2(320,110),false)
	if not ui.phone:
		var ghost:=InputEventMouseButton.new()
		ghost.device=InputEvent.DEVICE_ID_EMULATION
		ghost.button_index=MOUSE_BUTTON_LEFT
		ghost.position=_wp(board,Vector2(127,68))
		ghost.pressed=true
		root.push_input(ghost,true)
		ghost.pressed=false
		root.push_input(ghost,true)
		await process_frame
		_check(board.bits==0 and board._pointer==-2,"合成触摸镜像鼠标被忽略")
	await _press_work(board,Vector2(127,68),true)
	_check(board.bits==1 and board._pointer==(0 if ui.phone else -1),"第一刀点亮")
	if ui.phone:
		await _finger_work(board,Vector2(192,68),true,2)
		_check(board.bits==1 and board._pointer==0,"第二触点不抢占")
		await _finger_work(board,Vector2(192,68),false,2)
		_check(board.bits==1 and board._pointer==0,"第二触点松开无副作用")
	await _move_work(board,Vector2(192,68))
	await _move_work(board,Vector2(257,68))
	_check(board.bits==7,"沿线切三处")
	await _press_work(board,Vector2(257,68),false)
	_check(ui.menu.stage==1,"切配松手才换步")
	board=_board()
	_check(board!=null and board._note.text.begins_with("沿锅边转一圈"),"搅拌提示")
	if board==null:return
	var ring:=_circle(Vector2(171,68),40.,12)
	await _press_work(board,ring[0],true)
	for i in range(1,7):
		await _move_work(board,ring[i])
	_check(board._note.text.contains("2 / 4"),"半圈进度 "+board._note.text)
	for i in range(7,ring.size()):
		await _move_work(board,ring[i])
	await _press_work(board,ring[12],false)
	_check(ui.menu.stage==2,"搅一圈松手换步")
	board=_board()
	_check(board!=null and board.stirred==0. and board._note.text.begins_with("从锅里舀一勺"),"换步换新案板")
	if board==null:return
	var soup_stock:=_stocks(sim,R.SOUP)
	var soup_dump:=sim.bag.dump()
	var pending:int=k.entries.size()
	await _glide_work(board,[Vector2(98,68),Vector2(180,68),Vector2(264,68)])
	_check(k.entries.size()==pending and sim.bag.dump()==soup_dump,"汤未确认不扣")
	board=_board()
	_check(board!=null and board.placed==1 and board._enough() and ui.menu._handwork.get("done",false),"舀汤完成只预览")
	if board==null:return
	await _layout()
	_check(ui.find_exact_button("确认做好，取用食材")!=null and ui.find_button("舀一勺尝味")==null,"预览改为主动确认")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==pending+1,"浓汤入账")
	_expect_deduction(sim,soup_stock,R.SOUP,"浓汤扣料")
	if k.entries.size()>pending:_check(k.entries[pending].helper==-1,"自己来无搭档")
	_check(ui.find_exact_button("确认做好，取用食材")==null,"出锅后确认按钮消失")
	var dup:int=k.entries.size()
	ui.menu._make.call()
	_check(k.entries.size()==dup,"重复触发不再扣")
	await _click("返回厨房首页")
	_check(ui.menu.screen=="首页","回首页")
	# —— 草莓牛奶：搅打三步 + 板外恢复 + 点四下 + 缺料拒绝 + 代做 ——
	mark=k.entries.size()
	_ingredients(sim,R.BERRY)
	await _click("食谱")
	await _click("饮料")
	await _click("草莓牛奶")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board._note.text=="点一下，把草莓切开　0 / 3","草莓提示")
	if board==null:return
	await _press_work(board,Vector2(86,68),true)
	_check(board.bits==1,"草莓按下")
	var out:=_work_outside(board)
	_check(out.x>360. or out.y>140.,"板外点在案板坐标外")
	await _press_work(board,out,false)
	_check(board.bits==0 and board._pointer==-2,"松在板外整手恢复")
	await _tap_work(board,Vector2(86,68))
	_check(board.bits==1,"恢复后重新落刀")
	await _tap_work(board,Vector2(180,68))
	await _tap_work(board,Vector2(274,68))
	_check(ui.menu.stage==1,"三颗草莓换步")
	board=_board()
	if board==null:return
	await _tap_work(board,Vector2(287,32))
	await _tap_work(board,Vector2(287,56))
	_check(board._note.text.contains("2 / 4"),"点两下进度 "+board._note.text)
	await _tap_work(board,Vector2(287,80))
	await _tap_work(board,Vector2(287,104))
	_check(ui.menu.stage==2,"点四下换步")
	board=_board()
	if board==null:return
	var berry_stock:=_stocks(sim,R.BERRY)
	var berry_dump:=sim.bag.dump()
	await _glide_work(board,[Vector2(98,68),Vector2(264,68)])
	_check(k.entries.size()==mark and sim.bag.dump()==berry_dump,"倒奶未确认不扣")
	board=_board()
	_check(board!=null and board.placed==1,"牛奶入杯预览")
	if board==null:return
	_check(sim.bag.take_ingredients(sim.selected,R.BERRY,{}),"临时清空草莓牛奶")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark and ui.menu.screen=="料理台","缺料确认被拒回料理台")
	_check(ui.menu.message!="","提示缺料 "+ui.menu.message)
	_ingredients(sim,R.BERRY)
	await _click("配料与采买")
	await _click("回料理台    ·    确认配比")
	await _click("一起动手")
	await _click("展开  更换搭档")
	await _click("Bobo")
	await _click("分工好了")
	await _click("准备材料")
	await _click("打匀")
	await _click("交给Bobo收尾")
	var done_size:=k.entries.size()==mark+1
	_check(done_size,"搭档代做收尾入账")
	if done_size:_check(k.entries[mark].helper==1,"代做记账搭档")
	_expect_deduction(sim,berry_stock,R.BERRY,"草莓牛奶扣料")
	await _click("返回厨房首页")
	# —— 姜饼：压模三步 + 口感切换 + 跨页/取消/失焦 + 三块移碟 ——
	mark=k.entries.size()
	_ingredients(sim,R.GINGER)
	await _click("食谱")
	await _click("烘焙")
	await _click("姜饼")
	_check(Menu.Hands.available("手工小饼干") and Menu.Hands.available("姜饼"),"压模两道均可上手")
	_check(R.resolve(R.plan("压模",{"面粉":2,"鸡蛋":1})).dish=="手工小饼干","非菜单压模解析")
	_check(R.resolve(R.recipe("姜饼")).dish=="姜饼","菜单压模解析")
	await _click("展开  切换做法")
	await _click("小兔")
	_check(ui.menu.draft.finish=="小兔","口感切到小兔")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board.finish=="小兔" and board.method=="压模","案板跟随口感")
	if board==null:return
	_check(board._note.text=="按一按三个面团　0 / 3","揉面提示 "+board._note.text)
	await _tap_work(board,Vector2(86,68))
	_check(board.bits==1,"第一个面团按下")
	await _click("回料理台调整")
	_check(_board()==null,"离开合做案板卸载")
	await _click("配料与采买")
	await _click("回料理台    ·    确认配比")
	_check(ui.menu.screen=="料理台" and ui.menu.draft.finish=="小兔","配料往返配方保留")
	_check(k.entries.size()==mark,"往返不扣料")
	await _click("一起动手")
	board=_board()
	_check(board!=null and ui.menu.stage==0 and board.bits==0,"重新合做从头开始")
	if board==null:return
	await _press_work(board,Vector2(86,68),true)
	_check(board.bits==1,"失焦前已按面团")
	board.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await process_frame
	_check(board._pointer==-2 and board.bits==0,"窗口失焦恢复案板")
	for p in [Vector2(86,68),Vector2(180,68),Vector2(274,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==1,"揉面完成换步")
	board=_board()
	if board==null:return
	_check(board._note.text=="点一块，压出小兔　0 / 3","压模提示含口感 "+board._note.text)
	for p in [Vector2(86,68),Vector2(180,68),Vector2(274,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==2,"压模完成换步")
	board=_board()
	if board==null:return
	await _tap_work(board,Vector2(98,68))
	_check(board.lifted and board.placed==0,"第一次点按拿起饼干")
	await _tap_work(board,Vector2(98,68))
	_check(not board.lifted and board.placed==0,"松回原位放回")
	await _glide_work(board,[Vector2(98,68),Vector2(180,68),Vector2(264,68)])
	board=_board()
	_check(board!=null and board.placed==1,"第一块入碟")
	if board==null:return
	await _press_work(board,Vector2(98,68),true)
	_check(board.lifted,"第二块抬起")
	await _click("回料理台调整")
	_check(ui.menu.screen=="料理台" and k.entries.size()==mark,"中途取消不扣料")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board.placed==0 and ui.menu.stage==0,"取消后重进从头开始")
	if board==null:return
	for p in [Vector2(86,68),Vector2(180,68),Vector2(274,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==1,"重进揉面再完成")
	board=_board()
	if board==null:return
	for p in [Vector2(86,68),Vector2(180,68),Vector2(274,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==2,"重进压模再完成")
	board=_board()
	if board==null:return
	var ginger_stock:=_stocks(sim,R.GINGER)
	for j in 3:
		board=_board()
		if board==null:break
		await _press_work(board,Vector2(98,68),true)
		await _move_work(board,Vector2(180,68))
		await _press_work(board,Vector2(264,68),false)
	_check(ui.menu._handwork.get("done",false),"三块摆盘等确认")
	await _layout()
	_check(ui.find_exact_button("确认做好，取用食材")!=null,"姜饼等待主动确认")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"姜饼入账")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish=="姜饼","成品是姜饼")
	_expect_deduction(sim,ginger_stock,R.GINGER,"姜饼扣料")
	await _click("返回厨房首页")

func _oven_suite() -> void:
	var sim:Sim=ui.game.sim
	var k:=sim.days.kitchen
	# —— 圆形：点四下打发预览 → 倒入换新画板 → 旋钮拖拽/点按 → 点中心验熟 → 确认扣料 ——
	var mark:int=k.entries.size()
	sim.bag.money=9999
	_ingredients(sim,R.BASE)
	await _click("手作蛋糕")
	await _click("亲手烤胚")
	var board:=_board("KitchenOven")
	_check(board!=null and board.get_parent()==ui.content,"烤胚页挂载真实烤箱画板")
	if board==null:return
	_check(board.course==0 and ui.menu.stage==0,"打发为第一步")
	await _tap_work(board,Vector2(211,68))
	_check(board._note.text.contains("1 / 4"),"点一下打发进度 "+board._note.text)
	for j in range(1,4):
		await _tap_work(board,Vector2(211,68))
	_check(board._note.text=="打好了！挑个模具把面糊倒进去吧。","打发完成预览 "+board._note.text)
	_check(ui.menu.stage==0 and k.entries.size()==mark,"打发只预览不进不扣")
	await _press_work(board,Vector2(211,68),true)
	_check(board._pointer==-2,"打发完成后不再响应")
	var whip_id:int=board.get_instance_id()
	await _click("倒入圆形模具")
	_check(ui.menu.stage==1,"倒入进入烤炉步")
	board=_board("KitchenOven")
	_check(board!=null and board.get_instance_id()!=whip_id and board.course==1,"倒入后换新画板")
	if board==null:return
	_check(board._note.text=="转动旋钮选火候　·　中温烤透","烤炉提示 "+board._note.text)
	await _glide_work(board,[Vector2(266,38),Vector2(226,56)])
	_check(ui.menu.draft.bake.heat=="低温慢烤","左档低温慢烤")
	_check(ui.menu.stage==1,"改档停在烤炉步")
	board=_board("KitchenOven")
	_check(board!=null and board.heat_key()=="低温慢烤","画板档位跟随")
	if board==null:return
	await _click("高温快烤")
	_check(ui.menu.draft.bake.heat=="高温快烤","按钮改档")
	board=_board("KitchenOven")
	if board==null:return
	await _tap_work(board,Vector2(266,78))
	_check(ui.menu.draft.bake.heat=="低温慢烤","点按旋钮循环改档")
	board=_board("KitchenOven")
	if board==null:return
	await _press_work(board,Vector2(266,38),true)
	await _stroke_work(board,[Vector2(60,30)])
	await _press_work(board,Vector2(60,30),false)
	_check(ui.menu.draft.bake.heat=="低温慢烤","旋钮松开过远不改档")
	board=_board("KitchenOven")
	_check(board!=null and board._pointer==-2,"旋钮恢复指针")
	if board==null:return
	await _click("放进烤箱")
	_check(ui.menu.stage==2,"放进烤箱进入出炉步")
	board=_board("KitchenOven")
	_check(board!=null and board.course==2,"出炉画板")
	if board==null:return
	_check(board._note.text=="点一下蛋糕中心，或把竹签拖过来。","验熟提示 "+board._note.text)
	await _tap_work(board,Vector2(156,66))
	_check(board.placed==1 and board._note.text=="竹签干干净净，可以出炉啦！","点中心验熟 "+board._note.text)
	_check(ui.menu.stage==2 and k.entries.size()==mark,"验熟只预览不扣")
	await _press_work(board,Vector2(156,66),true)
	_check(board._pointer==-2,"验熟完成后不再响应")
	var oven_stock:=_stocks(sim,R.BASE)
	await _click("戴手套出炉")
	_check(k.entries.size()==mark+1,"烤胚入账")
	_expect_deduction(sim,oven_stock,R.BASE,"烤胚扣料")
	_check(R.resolve(k.entries[mark].plan).dish==R.BASE_NAME,"成品是基础蛋糕胚")
	_check(k.entries[mark].plan.bake.heat=="低温慢烤" and k.entries[mark].plan.bake.mix=="轻轻翻拌","档位与手法入账")
	await _click("返回厨房首页")
	# —— 方形：来回切换手法/模具 + 一圈打发 + 塌胚验熟 + 救杯 ——
	mark=k.entries.size()
	_ingredients(sim,R.BASE)
	_ingredients(sim,{"苹果":1})
	await _click("手作蛋糕")
	await _click("模具、夹心与装饰")
	await _click("方形")
	await _click("就这样")
	_check(ui.menu.draft.mold=="方形","方模已选")
	await _click("亲手烤胚")
	board=_board("KitchenOven")
	_check(board!=null and board.recipe.mold=="方形","画板跟随方模")
	if board==null:return
	await _tap_work(board,Vector2(211,68))
	_check(board._note.text.contains("1 / 4"),"方模先点一下打发")
	await _click("蛋白打发")
	board=_board("KitchenOven")
	_check(board!=null and board.stirred==0.,"换手法清空打发进度")
	if board==null:return
	await _click("轻轻翻拌")
	board=_board("KitchenOven")
	if board==null:return
	await _tap_work(board,Vector2(211,68))
	await _click("轻轻翻拌")
	board=_board("KitchenOven")
	_check(board!=null and board._note.text.contains("1 / 4"),"同手法重复点击保留进度")
	if board==null:return
	await _click("圆形")
	await _click("方形")
	board=_board("KitchenOven")
	_check(board!=null and board.recipe.mold=="方形" and board._note.text.contains("1 / 4"),"来回切模保留进度")
	if board==null:return
	var whip:=_circle(Vector2(171,68),40.,12)
	await _stroke_work(board,whip)
	await _press_work(board,whip[12],false)
	_check(board._note.text=="打好了！挑个模具把面糊倒进去吧。","转一圈打发完成")
	await _click("快速搅打")
	board=_board("KitchenOven")
	_check(board!=null and board.stirred==0. and board._note.text.contains("0 / 4"),"切快速搅打清空进度")
	if board==null:return
	for j in 4:
		await _tap_work(board,Vector2(211,68))
	_check(board._note.text=="大泡泡破掉了，放低一点炉温吧。","快速打发预览提示 "+board._note.text)
	await _click("倒入方形模具")
	board=_board("KitchenOven")
	_check(board!=null and board.course==1,"方模倒入新画板")
	if board==null:return
	await _glide_work(board,[Vector2(266,38),Vector2(306,56)])
	_check(ui.menu.draft.bake.heat=="高温快烤","右档高温快烤")
	board=_board("KitchenOven")
	if board==null:return
	var burn_stock:=_stocks(sim,R.BASE)
	await _click("放进烤箱")
	board=_board("KitchenOven")
	_check(board!=null and board.course==2,"塌胚出炉画板")
	if board==null:return
	await _press_work(board,Vector2(40,40),true)
	_check(board._pointer==-2,"烤盘外按下无效")
	var burn_dump:=sim.bag.dump()
	await _glide_work(board,[Vector2(257,78),Vector2(166,58)])
	_check(k.entries.size()==mark and sim.bag.dump()==burn_dump,"塌胚验熟只预览不扣")
	_check(board.placed==1 and board._note.text=="签子上沾了碎屑，留着做水果杯吧。","竹签拖到中心验熟 "+board._note.text)
	await _click("戴手套出炉")
	_check(k.entries.size()==mark+1,"塌胚入账")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish==R.SUNKEN,"成品是塌陷蛋糕胚")
	_expect_deduction(sim,burn_stock,R.BASE,"塌胚扣料")
	await _click("救成杯装甜点")
	await _click("我来吃")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish==R.CUP and k.left(mark)==0,"塌胚救成水果杯")
	await _click("返回厨房首页")

func _hints(want:bool) -> void:
	if ui.menu.hints!=want:
		await _click("看看提示" if want else "隐藏提示")
		await process_frame

func _has_label(words:String) -> bool:
	for node in ui.content.find_children("*","Label",true,false):
		var l:=node as Label
		if l!=null and l.text.contains(words):return true
	return false

func _home() -> void:
	if ui.menu.screen!="首页" and ui.find_button("返回厨房首页")!=null:
		await _click("返回厨房首页")
	_check(ui.menu.screen=="首页","回厨房首页 @"+ui.menu.screen)

func _fresh_draft(method:String) -> void:
	await _click("自由搭配")
	await process_frame
	if ui.find_button("展开  切换做法")!=null:
		await _click("展开  切换做法")
	await _click(method)
	await _click("清空配料")
	await process_frame

func _add_ingredient(key:String) -> void:
	if ui.menu.screen!="配料":
		await _click("配料与采买")
	var group:="其他"
	if key in R.VEGETABLES:group="蔬菜"
	elif key in R.FRUIT:group="水果"
	elif key in R.DRY:group="谷物"
	elif key in R.DAIRY:group="蛋奶"
	await _click("展开  切换食材")
	await _click(group)
	await _click(key)
	await _click("加一份")
	await _click("继续挑食材")

func _course_suite() -> void:
	var sim:Sim=ui.game.sim
	var k:=sim.days.kitchen
	sim.bag.money=9999
	await _home()
	await _click("自由搭配")
	await _hints(true)
	await _home()
	# —— 热柚子茶：热饮三步 + 失焦恢复 + 换口感 + 点四下 + 搭档收尾 ——
	var mark:int=k.entries.size()
	var drink:Dictionary=R.plan("热饮",{"柚子":1,"茶叶":1})
	_ingredients(sim,drink.items)
	await _click("食谱")
	await _click("饮料")
	await _click("热柚子茶")
	await _click("一起动手")
	var board:=_board()
	_check(board!=null and board.method=="热饮" and board.course==0 and board.hidden_dish==false,"热饮案板挂载且不盖锅")
	if board==null:return
	_check(board._note.text.begins_with("点一下或划过食材") and board._note.text.contains("柚子 × 1") and board._note.text.contains("0 / 2"),"备料提示 "+board._note.text)
	await _press_work(board,Vector2(141.5,68),true)
	_check(board.bits==1,"第一味按下")
	board.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await process_frame
	_check(board.bits==0 and board._pointer==-2,"失焦恢复备料")
	await _tap_work(board,Vector2(141.5,68))
	await _tap_work(board,Vector2(218.5,68))
	_check(ui.menu.stage==1,"两味备齐换步")
	board=_board()
	if board==null:return
	_check(board._note.text.contains("搅热饮") and board._note.text.contains("0 / 4"),"搅拌提示 "+board._note.text)
	await _tap_work(board,Vector2(287,32))
	await _tap_work(board,Vector2(287,56))
	_check(board._note.text.contains("2 / 4"),"点两下进度 "+board._note.text)
	await _click("慢煮")
	board=_board()
	_check(board!=null and board.finish=="慢煮" and ui.menu.stage==1,"换口感重建搅拌步")
	if board==null or board.finish!="慢煮":return
	_check(board.stirred>0.4 and board.stirred<0.6,"换口感保留搅拌进度 "+str(board.stirred))
	var more:=0
	while ui.menu.stage==1 and more<4:
		board=_board()
		if board==null or not is_instance_valid(board):break
		await _tap_work(board,Vector2(287,56))
		more+=1
	_check(ui.menu.stage==2,"点满四下换步")
	board=_board()
	if board==null:return
	_check(board._note.text.begins_with("从左拖到右，倒进杯子"),"装杯提示 "+board._note.text)
	_check(ui.find_exact_button("确认做好，取用食材")==null,"装杯前不出现确认")
	await _layout()
	_check(_has_label("家里的味道"),"提示模式有风味说明")
	var drink_stock:=_stocks(sim,drink.items)
	var drink_dump:=sim.bag.dump()
	await _press_work(board,Vector2(98,68),true)
	_check(board.lifted and board.placed==0,"先点左边拿起")
	await _press_work(board,Vector2(264,68),false)
	board=_board()
	if board==null:return
	_check(board.placed==1 and board._enough() and ui.menu._handwork.get("done",false),"再点右边入杯等确认")
	_check(k.entries.size()==mark and sim.bag.dump()==drink_dump,"装杯预览不扣")
	await _click("展开  更换搭档")
	await _click("Bobo")
	await _click("分工好了")
	board=_board()
	_check(board!=null and board.placed==1,"换搭档保留装盘进度")
	if board==null:return
	await _click("交给Bobo收尾")
	_check(k.entries.size()==mark+1,"搭档收尾入账")
	if k.entries.size()>mark:
		_check(k.entries[mark].helper==1,"柚子茶记搭档")
		_check(R.resolve(k.entries[mark].plan).dish=="热柚子茶","成品是热柚子茶")
	_expect_deduction(sim,drink_stock,drink.items,"柚子茶扣料")
	await _home()
	# —— 苹果汁：单味备料 + 板外恢复 + 搅打四下 + 果汁装杯 ——
	mark=k.entries.size()
	var juice:Dictionary=R.plan("搅打",{"苹果":1})
	_ingredients(sim,juice.items)
	await _click("食谱")
	await _click("饮料")
	await _click("苹果汁")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board._note.text.contains("苹果 × 1") and board._note.text.contains("0 / 1"),"单味提示 "+board._note.text)
	if board==null:return
	await _tap_work(board,Vector2(180,68))
	_check(ui.menu.stage==1,"单味备齐即换步")
	board=_board()
	if board==null:return
	for j in 4:
		await _tap_work(board,Vector2(287,56))
	_check(ui.menu.stage==2,"搅打四下换步")
	board=_board()
	if board==null:return
	var juice_stock:=_stocks(sim,juice.items)
	var juice_dump:=sim.bag.dump()
	await _press_work(board,Vector2(98,68),true)
	var out:=_work_outside(board)
	await _move_work(board,out)
	await _press_work(board,out,false)
	_check(board.placed==0 and not board.lifted and board._pointer==-2,"装杯松在板外恢复")
	await _glide_work(board,[Vector2(98,68),Vector2(264,68)])
	_check(k.entries.size()==mark and sim.bag.dump()==juice_dump,"果汁预览不扣")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"果汁入账")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish=="苹果汁","成品是苹果汁")
	_expect_deduction(sim,juice_stock,juice.items,"果汁扣料")
	await _home()
	# —— 海苔卷：拌装四味一排 + 一划点亮 + 中途改口感 + 两点装盘 ——
	mark=k.entries.size()
	var roll:Dictionary=R.plan("拌装",{"米饭":1,"海苔":1,"鸡蛋":1,"胡萝卜":1})
	_ingredients(sim,roll.items)
	await _click("食谱")
	await _click("便当小菜")
	await _click("海苔卷")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board._note.text.contains("0 / 4"),"四味备料提示 "+board._note.text)
	if board==null:return
	await _press_work(board,Vector2(64.5,68),true)
	await _move_work(board,Vector2(295.5,68))
	await _move_work(board,Vector2(295.5,68))
	await _press_work(board,Vector2(295.5,68),false)
	_check(ui.menu.stage==1,"划过备料松手换步")
	board=_board()
	if board==null:return
	_check(board._note.text.contains("拌匀"),"拌装搅拌提示 "+board._note.text)
	await _click("切丁")
	board=_board()
	_check(board!=null and board.finish=="切丁" and ui.menu.stage==1,"拌装中改口感")
	if board==null:return
	var ring:=_circle(Vector2(171,68),40.,12)
	await _stroke_work(board,ring)
	await _press_work(board,ring[12],false)
	_check(ui.menu.stage==2,"转一圈拌匀换步")
	board=_board()
	if board==null:return
	_check(board._note.text.begins_with("从左拖到右，装到盘里"),"装盘提示 "+board._note.text)
	var roll_stock:=_stocks(sim,roll.items)
	await _press_work(board,Vector2(98,68),true)
	var out2:=_work_outside(board)
	await _move_work(board,out2)
	await _press_work(board,out2,false)
	_check(board.placed==0 and not board.lifted,"装盘板外恢复")
	await _tap_work(board,Vector2(98,68))
	_check(board.lifted,"先点左边拿起")
	await _tap_work(board,Vector2(264,68))
	board=_board()
	if board==null:return
	_check(board.placed==1 and ui.menu._handwork.get("done",false),"再点右边装盘")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"海苔卷入账")
	if k.entries.size()>mark:
		_check(R.resolve(k.entries[mark].plan).dish=="海苔卷","成品是海苔卷")
		_check(k.entries[mark].plan.finish=="切丁","拌装口感入账")
	_expect_deduction(sim,roll_stock,roll.items,"海苔卷扣料")
	await _home()
	# —— 蛋包饭：煎炒锅铲两段 + 锅外无效 + 拖出恢复 + 换口感保留翻面 ——
	mark=k.entries.size()
	var fry:Dictionary=R.plan("煎炒",{"米饭":1,"鸡蛋":1,"番茄":1})
	_ingredients(sim,fry.items)
	await _click("食谱")
	await _click("家常饭菜")
	await _click("蛋包饭")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board.course==0,"煎炒备料步")
	if board==null:return
	for p in [Vector2(103,68),Vector2(180,68),Vector2(257,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==1,"三味切配换步")
	board=_board()
	if board==null:return
	_check(board.get("PAN_AT")!=null and board.method=="煎炒","第二步为煎炒锅")
	_check(board._note.text.contains("翻面") and board._note.text.contains("1 / 2"),"翻面提示 "+board._note.text)
	await _press_work(board,Vector2(40,20),true)
	_check(board._pointer==-2,"锅外按下无效")
	await _press_work(board,Vector2(163,70),true)
	_check(board._pointer!=-2,"锅内按下有效")
	var out3:=_work_outside(board)
	await _move_work(board,out3)
	await _press_work(board,out3,false)
	_check(board._phase==0 and board._pointer==-2,"翻面拖出板外恢复")
	board.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await process_frame
	await _tap_work(board,Vector2(163,70))
	_check(board._phase==1,"点锅翻面")
	_check(board._note.text.contains("2 / 2"),"翻面后提示 "+board._note.text)
	await _press_work(board,Vector2(197,94),true)
	await _move_work(board,Vector2(197,110))
	await _press_work(board,Vector2(197,110),false)
	_check(board._phase==1 and board._pointer==-2,"下压无效不铲起")
	await _click("卷起")
	board=_board()
	_check(board!=null and board._phase==1 and board.finish=="卷起","换口感保留翻面进度")
	if board==null or board._phase!=1:return
	await _press_work(board,Vector2(197,94),true)
	await _move_work(board,Vector2(197,60))
	await _press_work(board,Vector2(197,60),false)
	_check(ui.menu.stage==2,"铲起松手换步")
	board=_board()
	if board==null:return
	_check(board.get("PAN_AT")==null,"第三步回通用装盘")
	var fry_stock:=_stocks(sim,fry.items)
	var fry_dump:=sim.bag.dump()
	await _glide_work(board,[Vector2(98,68),Vector2(264,68)])
	_check(k.entries.size()==mark and sim.bag.dump()==fry_dump,"起锅预览不扣")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"蛋包饭入账")
	if k.entries.size()>mark:
		_check(R.resolve(k.entries[mark].plan).dish=="蛋包饭","成品是蛋包饭")
		_check(k.entries[mark].plan.finish=="卷起","煎炒口感入账")
	_expect_deduction(sim,fry_stock,fry.items,"蛋包饭扣料")
	await _home()
	# —— 咖喱饭：蒸煮盖锅拖拽 + 失焦 + 上提揭盖 ——
	mark=k.entries.size()
	var steam:Dictionary=R.plan("蒸煮",{"米饭":1,"咖喱块":1,"土豆":1})
	_ingredients(sim,steam.items,{"土豆":"田野集"})
	await _click("食谱")
	await _click("家常饭菜")
	await _click("咖喱饭")
	await _click("一起动手")
	board=_board()
	if board==null:return
	for p in [Vector2(103,68),Vector2(180,68),Vector2(257,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==1,"蒸煮备料换步")
	board=_board()
	if board==null:return
	_check(board.get("PAN_AT")!=null and board.method=="蒸煮","第二步为蒸锅")
	_check(board._note.text.contains("锅盖") and board._note.text.contains("1 / 2"),"盖锅提示 "+board._note.text)
	await _press_work(board,Vector2(40,20),true)
	_check(board._pointer==-2,"蒸锅外按下无效")
	await _press_work(board,Vector2(264,68),true)
	_check(board._pointer!=-2,"点住锅盖有效")
	board.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await process_frame
	_check(board._pointer==-2 and board._phase==0,"失焦松盖不进步")
	await _press_work(board,Vector2(264,68),true)
	await _move_work(board,Vector2(180,68))
	await _move_work(board,Vector2(98,68))
	await _press_work(board,Vector2(98,68),false)
	_check(board._phase==1,"拖盖到锅盖好")
	_check(board._note.text.contains("2 / 2"),"盖好后提示 "+board._note.text)
	await _press_work(board,Vector2(98,68),true)
	await _move_work(board,Vector2(98,30))
	await _press_work(board,Vector2(98,30),false)
	_check(ui.menu.stage==2,"揭盖换步")
	board=_board()
	if board==null:return
	var steam_stock:=_stocks(sim,steam.items)
	var steam_dump:=sim.bag.dump()
	await _glide_work(board,[Vector2(98,68),Vector2(264,68)])
	_check(k.entries.size()==mark and sim.bag.dump()==steam_dump,"揭盖预览不扣")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"咖喱饭入账")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish=="咖喱饭","成品是咖喱饭")
	_expect_deduction(sim,steam_stock,steam.items,"咖喱饭扣料")
	await _home()
	# —— 苹果派：烘烤烤盘入炉 + 两点出炉装盘 ——
	mark=k.entries.size()
	var pie:Dictionary=R.plan("烘烤",{"苹果":1,"面粉":1,"黄油":1})
	_ingredients(sim,pie.items)
	await _click("食谱")
	await _click("烘焙")
	await _click("苹果派")
	await _click("一起动手")
	board=_board()
	if board==null:return
	for p in [Vector2(103,68),Vector2(180,68),Vector2(257,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==1,"派备料换步")
	board=_board()
	if board==null:return
	_check(board._note.text.begins_with("把烤盘拖进右边的烤箱"),"送烤提示 "+board._note.text)
	var pie_dump:=sim.bag.dump()
	await _glide_work(board,[Vector2(98,68),Vector2(264,68)])
	_check(ui.menu.stage==2,"烤盘入炉换步")
	board=_board()
	if board==null:return
	_check(board._note.text.begins_with("从左拖到右，装到盘里"),"出炉装盘提示 "+board._note.text)
	await _tap_work(board,Vector2(98,68))
	await _tap_work(board,Vector2(264,68))
	board=_board()
	if board==null:return
	_check(board.placed==1 and ui.menu._handwork.get("done",false),"装盘等确认")
	_check(k.entries.size()==mark and sim.bag.dump()==pie_dump,"烘烤两步预览均不扣")
	var pie_stock:=_stocks(sim,pie.items)
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"苹果派入账")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish=="苹果派","成品是苹果派")
	_expect_deduction(sim,pie_stock,pie.items,"苹果派扣料")
	await _home()
	# —— 通用压模（黑暗料理）：揉三面团 + 三块移碟 ——
	mark=k.entries.size()
	var mold:Dictionary=R.plan("压模",{"鲜鱼":1,"面粉":1})
	_ingredients(sim,mold.items)
	await _fresh_draft("压模")
	await _add_ingredient("鲜鱼")
	await _add_ingredient("面粉")
	await _click("回料理台")
	await process_frame
	_check(R.resolve(ui.menu.draft).dish==R.DARK,"压模生鱼成黑暗料理")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board.course==0,"压模备料步")
	if board==null:return
	for p in [Vector2(141.5,68),Vector2(218.5,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==1,"两味备料换步")
	board=_board()
	if board==null:return
	_check(board._note.text.begins_with("点一块，压出"),"通用压模提示 "+board._note.text)
	for p in [Vector2(86,68),Vector2(180,68),Vector2(274,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==2,"三面团换步")
	board=_board()
	if board==null:return
	for j in 3:
		board=_board()
		if board==null:break
		await _tap_work(board,Vector2(98,68))
		await _tap_work(board,Vector2(264,68))
	_check(ui.menu._handwork.get("done",false),"三块移碟等确认")
	var mold_stock:=_stocks(sim,mold.items)
	var mold_dump:=sim.bag.dump()
	_check(k.entries.size()==mark and sim.bag.dump()==mold_dump,"压模预览不扣")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"通用压模入账")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish==R.DARK,"成品是黑暗料理")
	_expect_deduction(sim,mold_stock,mold.items,"通用压模扣料")
	await _home()
	# —— 黑暗料理：提示模式亮答案；隐藏提示盖锅不显示答案 ——
	mark=k.entries.size()
	var dark:Dictionary=R.plan("搅打",{"草莓":1,"鲜鱼":1})
	_ingredients(sim,dark.items)
	await _fresh_draft("搅打")
	await _add_ingredient("草莓")
	await _add_ingredient("鲜鱼")
	await _click("回料理台")
	await process_frame
	_check(R.resolve(ui.menu.draft).dish==R.DARK,"鱼甜相冲成黑暗料理")
	_check(_has_label("黑暗料理"),"提示模式亮菜名")
	_check(_has_label("鱼腥味"),"黑暗风味有提示")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board.hidden_dish==false,"提示开着不盖锅")
	if board==null:return
	for p in [Vector2(141.5,68),Vector2(218.5,68)]:
		await _tap_work(board,p)
	_check(ui.menu.stage==1,"黑暗备料换步")
	board=_board()
	if board==null:return
	for j in 4:
		await _tap_work(board,Vector2(287,56))
	_check(ui.menu.stage==2,"黑暗打匀换步")
	board=_board()
	if board==null:return
	_check(_has_label("鱼腥味"),"合做页保留黑暗提示")
	var dark_stock:=_stocks(sim,dark.items)
	var dark_dump:=sim.bag.dump()
	await _glide_work(board,[Vector2(98,68),Vector2(264,68)])
	board=_board()
	if board==null:return
	_check(board._note.text=="摆好啦！确认后才用料。","未隐藏装盘提示 "+board._note.text)
	_check(k.entries.size()==mark and sim.bag.dump()==dark_dump,"黑暗预览不扣")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"黑暗料理入账")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish==R.DARK,"成品是黑暗料理")
	_expect_deduction(sim,dark_stock,dark.items,"黑暗扣料")
	await _home()
	_ingredients(sim,dark.items)
	await _fresh_draft("搅打")
	await _add_ingredient("草莓")
	await _add_ingredient("鲜鱼")
	await _click("回料理台")
	await process_frame
	_check(ui.menu.draft.items.size()==2,"黑暗重配两味")
	await _click("隐藏提示")
	_check(_has_label("黑暗料理")==false and _has_label("开锅再揭晓"),"隐藏后不亮菜名")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board.hidden_dish==true,"隐藏提示盖锅")
	if board==null:return
	for p in [Vector2(141.5,68),Vector2(218.5,68)]:
		await _tap_work(board,p)
	board=_board()
	if board==null:return
	for j in 4:
		await _tap_work(board,Vector2(287,56))
	board=_board()
	if board==null:return
	_check(_has_label("鱼腥味")==false,"合做页不给答案")
	var dark_dump2:=sim.bag.dump()
	await _glide_work(board,[Vector2(98,68),Vector2(264,68)])
	board=_board()
	if board==null:return
	_check(board._note.text=="先盖好，开锅再揭晓。确认后才用料。","盖锅提示 "+board._note.text)
	_check(k.entries.size()==mark+1 and sim.bag.dump()==dark_dump2,"隐藏锅仍不扣")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+2,"黑暗第二锅入账")
	_expect_deduction(sim,dark_stock,dark.items,"黑暗二次扣料")
	await _home()
	await _click("自由搭配")
	await _hints(true)
	await _home()
	# —— 八味自由搭配：两排切配 + 斜划收齐 + 搅汤 + 舀碗 ——
	mark=k.entries.size()
	sim.bag.money=9999
	var big:Dictionary=R.plan("煮汤",{"胡萝卜":1,"玉米":1,"香菇":1,"白菜":1,"番茄":1,"南瓜":1,"土豆":1,"牛奶":1})
	_ingredients(sim,big.items,{"土豆":"田野集","香菇":"田野集","白菜":"田野集"})
	await _fresh_draft("煮汤")
	for key:String in big.items:
		await _add_ingredient(key)
	await _click("回料理台")
	await process_frame
	_check(ui.menu.draft.items.size()==8,"自由搭配收满八味")
	await _click("一起动手")
	board=_board()
	_check(board!=null and board.course==0,"八味案板挂载")
	if board==null:return
	_check(board._note.text.contains("0 / 8"),"八味提示 "+board._note.text)
	await _layout()
	await _press_work(board,Vector2(66,41),true)
	_check(board.bits==1,"上排第一味")
	await _move_work(board,Vector2(294,41))
	_check(board.bits==15,"划过收齐上排")
	_check(board._note.text.contains("4 / 8"),"半数进度 "+board._note.text)
	await _move_work(board,Vector2(294,94))
	await _move_work(board,Vector2(66,94))
	_check(board.bits==255,"斜划收齐下排")
	await _press_work(board,Vector2(66,94),false)
	_check(ui.menu.stage==1,"八味划齐换步")
	board=_board()
	if board==null:return
	_check(board._note.text.contains("搅汤"),"八味搅汤提示 "+board._note.text)
	var big_stock:=_stocks(sim,big.items)
	var big_dump:=sim.bag.dump()
	var ring2:=_circle(Vector2(171,68),40.,12)
	await _stroke_work(board,ring2)
	await _press_work(board,ring2[12],false)
	_check(ui.menu.stage==2,"八味搅汤换步")
	board=_board()
	if board==null:return
	_check(board._note.text.begins_with("从左拖到右，舀到碗里"),"舀碗提示 "+board._note.text)
	await _glide_work(board,[Vector2(98,68),Vector2(264,68)])
	_check(k.entries.size()==mark and sim.bag.dump()==big_dump,"八味预览不扣")
	await _click("确认做好，取用食材")
	_check(k.entries.size()==mark+1,"八味汤入账")
	if k.entries.size()>mark:_check(R.resolve(k.entries[mark].plan).dish=="田园杂蔬汤","按主料命名田园杂蔬汤")
	_expect_deduction(sim,big_stock,big.items,"八味汤扣料")
	await _home()
func _run() -> void:
	for touch in [false,true]:
		if touch==false:
			root.size=Vector2i(1280,800)
			await process_frame
		ui=PageHost.new()
		root.add_child(ui)
		ui.build(touch)
		var sim:Sim=ui.game.sim
		var k:=sim.days.kitchen
		var initial:=sim.bag.dump()
		await _layout()
		_check(ui.find_button("看看做法    ·    胡萝卜浓汤")!=null and ui.content.find_children("*","Button",true,false).size()<=6,"首页今日推荐与按钮上限")
		await _click("食谱")
		_check(ui.find_button("胡萝卜浓汤")==null,"分类之前不罗列菜谱")
		await _click("汤与炖菜")
		var soup:=ui.find_recipe("胡萝卜浓汤")
		var soup_summary:=soup.get_node_or_null("Summary") as Label
		_check(soup!=null and ui.find_recipe("煎蛋")==null,"只展示所选分类")
		_check(soup_summary!=null and (soup_summary.text=="可以做" or soup_summary.text.begins_with("缺 ")),"菜名旁有可以做或缺料 Summary")
		await _click("返回分类")
		await _click("只看能做的")
		await _click("胡萝卜浓汤")
		await _layout()
		await _click("一起动手")
		await _click("展开  更换搭档")
		await _click("Bobo")
		await _click("分工好了")
		await _click("切好配菜")
		await _click("沿锅边搅拌")
		_check(k.entries.is_empty() and sim.bag.dump()==initial,"最后确认前开关不扣料")
		await _click("回料理台调整")
		await _click("一起动手")
		await _click("交给Bobo")
		await _layout()
		_check(k.entries.size()==1 and k.entries[0].helper==1,"成功合做")
		await _click("展开  上桌")
		await _click("Bobo 尝尝")
		await _layout()
		_check(ui.menu.screen=="出锅" and ui.menu.drawer=="偏爱" and ui.find_exact_button("Bobo")!=null,"肯试味后自动展开偏爱")
		await _click("Bobo",true)
		await _layout()
		_check(k.favorites.get(1,-1)==0,"Bobo 偏爱记录成功")
		await _click("收起  记录最喜欢的做法与改良建议")
		await _layout()
		_check(ui.menu.drawer=="" and ui.find_exact_button("Bobo")==null,"偏爱可手动收起")
		await _click("展开  记录最喜欢的做法与改良建议")
		await _layout()
		_check(ui.menu.drawer=="偏爱" and ui.find_exact_button("Bobo")!=null,"偏爱可手动展开")
		await _click("一起吃")
		_check(k.left(0)==0 and sim.dirty_dishes==5,"按钮分完一餐")
		await _click("展开  取名")
		await _click("复做或改良")
		_check(ui.find_button("直接做好").disabled,"缺料时禁止复做")
		await _click("配料与采买")
		await _layout()
		await _click("胡萝卜 ×2")
		_check(ui.destination=="田野集","按缺口去店里")
		await _click("回料理台")
		await _click("返回厨房首页")
		await _click("自由搭配")
		await _click("展开  切换做法")
		await _click("搅打")
		var before_switch:=sim.bag.dump()
		await _click("返回厨房首页")
		await _click("继续配方")
		await _click("继续上次配方")
		_check(ui.menu.draft.method=="搅打" and sim.bag.dump()==before_switch,"切换后保留未完成配方且不扣料")
		await _click("配料与采买")
		await _click("展开  切换食材")
		await _click("其他")
		await _click("鲜鱼  ×0")
		await _click("加一份")
		await _click("继续挑食材")
		await _click("浓可可  ×0")
		await _click("加一份")
		await _click("继续挑食材")
		await _click("缺 浓可可")
		await _click("展开  切换食材")
		await _click("水果")
		await _click("草莓  ×0")
		await _click("加一份")
		await _click("继续挑食材")
		_ingredients(sim,{"草莓":1,"鲜鱼":1})
		await _click("回料理台")
		await _click("隐藏提示")
		await _click("直接做好")
		_check(k.entries.size()==2 and ui.find_button("上餐桌")==null and ui.find_button("一起吃")==null,"黑暗料理隔离")
		await _click("Bobo 尝尝")
		await _layout()
		_check(k.entries[1].tasted.is_empty() and ui.menu.drawer!="偏爱" and ui.find_exact_button("Bobo")==null,"拒绝试味不展开偏爱")
		await _click("收藏画片")
		await _click("展开  取名")
		await _click("取名")
		var line := ui.content.find_children("*","LineEdit",true,false)[0] as LineEdit
		line.text="雪夜冒泡的那一杯"
		await _click("记在配方上")
		_check(k.entries[1].title=="雪夜冒泡的那一杯","命名")
		await _click("展开  取名")
		await _click("翻画片")
		await _layout()
		await _click("回到这一页")
		await _click("保留记录")
		_ingredients(sim,R.BASE)
		await _click("返回厨房首页")
		await _click("手作蛋糕")
		await _click("模具、夹心与装饰")
		await _click("方形")
		await _click("就这样")
		await _click("直接做好")
		await _click("收藏画片")
		await _click("加夹心")
		await _click("展开  更换夹心")
		await _click("浓可可")
		await _click("展开  六格")
		await _click("莓果花环")
		await _click("撤销")
		await _click("＋苹果")
		await _click("转一格")
		await _layout()
		_check(ui.menu.draft.decor[0]=="苹果" and ui.menu.draft.mold=="方形","摆放撤销旋转")
		await _studio()
		_ingredients(sim,R.needs(ui.menu.draft,true))
		await _click("就这样")
		await _click("抹好奶油")
		await _click("收藏画片")
		await _click("切成五块")
		await _click("收藏画片")
		await _click("展开  取名")
		await _click("翻画片")
		await _layout()
		await _click("回到这一页")
		await _click("便当与留饭")
		await _click("换饭盒或留饭")
		await _click("兔耳盒")
		await _click("右格")
		await _click("装好这一份")
		_check(k.left(2)==4 and k.packs.size()==1,"便当占一格")
		await _click("回到可可夹心蛋糕")
		await _click("便当与留饭")
		await _click("换一位伙伴")
		await _click("Bobo")
		await _click("换饭盒或留饭")
		await _click("留饭")
		await _click("装好这一份")
		await _click("去看饭盒")
		await _layout()
		# 新版回执聚焦刚装好的盒子；先核对这条入口，再从页面链接回普通饭盒顺序。
		await _click("手记")
		await _layout()
		await _click("饭盒")
		await _layout()
		await _click("放回料理台")
		_check(k.left(2)==4,"取回第一份")
		await _click("手记")
		await _layout()
		await _click("可可夹心蛋糕")
		await _click("展开  上桌")
		await _click("上餐桌")
		_check(sim.bag.quantity(7,"可可夹心蛋糕")==1 and k.left(2)==3,"切片上桌")
		await _pass_slice_suite()
		await _click("返回厨房首页")
		await _click("回到生活")
		_check(ui.destination=="生活","返回")
		_ingredients(sim,{"鸡蛋":1,"面粉":1,"牛奶":1,"苹果":1})
		await _click("手作蛋糕")
		await _click("亲手烤胚")
		await _click("展开  更换搭档")
		await _click("Bibi")
		await _click("看烤箱")
		await _click("分工好了")
		await _click("快速搅打")
		await _click("倒入")
		await _click("高温快烤")
		await _click("放进烤箱")
		await _click("戴手套出炉")
		await _layout()
		_check(k.entries[3].helper==2 and k.entries[3].plan.bake.job=="看烤箱" and ui.find_button("上餐桌")==null,"手动烤胚和分工")
		await _click("救成杯装甜点")
		await _click("我来吃")
		_check(k.left(3)==0 and R.resolve(k.entries[3].plan).dish==R.CUP,"救回杯装甜点")
		sim.people[0].zone=0
		ui.rebuild()
		await _click("去厨房")
		_check(ui.destination=="厨房","出门后可导航回家")
		ui.portable=true
		sim.selected=1
		ui.rebuild()
		await _click("吃这一份")
		_check(k.packs.is_empty() and k.left(2)==3,"背包接入留饭")
		# === GLM-5.3 Flash 追加：案板手势与亲手烤胚（本轮授权范围） ===
		sim.selected=0
		ui.portable=false
		for i in 5:sim.people[i].zone=1
		ui.menu.screen="首页"
		ui.rebuild()
		await _layout()
		await _hands_suite()
		await _oven_suite()
		await _course_suite()
		ui.queue_free()
		await process_frame
	print("snow_kitchen_menu ",checks," checks, ",failed," failures")
	quit(int(failed>0))
