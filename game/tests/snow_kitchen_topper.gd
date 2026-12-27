extends SceneTree
## 雪人牌（把前院的雪人插到蛋糕上）独立验收。无窗口、静音、隔离用户目录。
## 覆盖：Recipes.valid 门控与 180 上限、Cake.snow_serving、裱花台插牌/挪牌/
## 摘牌/撤销/清空/转动、换装不改旧牌、旧胚加饰与复做扣料、贴冰箱与存读坏档、
## 圆/方模 PassSlice 分食与便当撤回、数量钱粮守恒。真实渲染另由图形岗负责。
const Sim = preload("res://snow_street/life_state.gd")
const Menu = preload("res://snow_street/kitchen_menu.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const R = Menu.Recipes
const Cake = Menu.Cake
const Wishes = R.Wishes
const Book = Menu.Book

class PageHost extends ScrollContainer:
	var phone := false
	var content := VBoxContainer.new()
	var menu := Menu.new()
	var game := {"sim":Sim.new([])}
	var page := "家庭厨房"
	var destination := ""
	func build(touch:bool) -> void:
		phone=touch
		size=Vector2(640,550) if touch else Vector2(420,540)
		horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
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
		b.add_theme_font_override("font",Folio.Marker if _active else Folio.RoundFace)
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
		menu.page(self)
	func find_button(prefix:String) -> Button:
		for child in content.find_children("*","BaseButton",true,false):
			var b:=child as Button
			if b!=null and is_instance_valid(b) and not b.is_queued_for_deletion() and b.is_visible_in_tree() and b.text.begins_with(prefix):return b
		return null
	func find_exact_button(words:String) -> Button:
		for child in content.find_children("*","BaseButton",true,false):
			var b:=child as Button
			if b!=null and is_instance_valid(b) and not b.is_queued_for_deletion() and b.is_visible_in_tree() and not b.disabled and b.text==words:return b
		return null
	func show_page(where:String) -> void:
		destination=where
	func visit_shop(room:int) -> void:
		destination=game.sim.AREAS[room]
	func travel(place:String) -> void:
		destination=place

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

func _click(prefix:String, exact:=false) -> void:
	var b := ui.find_exact_button(prefix) if exact else ui.find_button(prefix)
	_check(b!=null and not b.disabled,"可以点击「"+prefix+"」 @"+ui.menu.screen)
	if b==null or b.disabled:
		return
	ui.ensure_control_visible(b)
	await process_frame
	var point:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	if not root.get_visible_rect().has_point(point):
		_check(false,"按钮在屏内 "+prefix)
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

func _click_control(control:Control,words:String) -> void:
	_check(control!=null and is_instance_valid(control) and not control.is_queued_for_deletion(),"可以点击 "+words)
	if control==null or not is_instance_valid(control) or control.is_queued_for_deletion():return
	ui.ensure_control_visible(control)
	await process_frame
	var point:Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	if not root.get_visible_rect().has_point(point):
		_check(false,"按钮在屏内 "+words)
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

func _touch_at(index:int,point:Vector2,down:bool) -> void:
	var touch:=InputEventScreenTouch.new()
	touch.index=index
	touch.position=point
	touch.pressed=down
	root.push_input(touch,true)

func _touch(point:Vector2,down:bool) -> void:
	_touch_at(0,point,down)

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

func _has_label(words:String) -> bool:
	for child in ui.content.find_children("*","Label",true,false):
		var l:=child as Label
		if l!=null and l.text.contains(words):return true
	return false

func _expect_label(words:String) -> void:
	_check(_has_label(words),"页面出现文字「"+words+"」 @"+ui.menu.screen)

func _pass_slice() -> Button:
	for child in ui.content.find_children("PassSlice","Button",true,false):
		var b:=child as Button
		if b!=null and is_instance_valid(b) and not b.is_queued_for_deletion() and b.is_visible_in_tree():return b
	return null

func _ingredients(sim:Sim,items:Dictionary) -> void:
	sim.bag.money=9999
	for key in items:
		if Menu.Catalog.KITCHEN_ORDER.has(key):_check(sim.days.kitchen.order(sim,key),"订购 "+key)
		else:_check(sim.bag.buy(0,key),"购买 "+key)

func _stocks(sim:Sim,need:Dictionary) -> Dictionary:
	var out:={}
	for item in need:out[item]=sim.bag.kitchen_stock(sim.selected,item)
	return out

func _expect_deduction(sim:Sim,before:Dictionary,need:Dictionary,words:String) -> void:
	for item in need:
		var now:int=sim.bag.kitchen_stock(sim.selected,item)
		_check(int(before[item])-now==int(need[item]),words+" "+item)

func _sign_mark(x:int,y:int,snow:Array) -> Dictionary:
	return {"kind":R.SNOW_SIGN,"x":x,"y":y,"text":"","snow":snow}

func _plain_mark(kind:String,x:int,y:int,text:="") -> Dictionary:
	return {"kind":kind,"x":x,"y":y,"text":text}

func _cake(mold:String,filling:String,art=null,decor:Array=[]) -> Dictionary:
	var p:Dictionary=R.plan("烘烤",R.BASE)
	p.mold=mold
	p.filling=filling
	p.decor=decor
	if art!=null:p.art=art
	return p

func _yard(scarf:int,face:int,hat:int,bare:=false) -> Dictionary:
	var rec:Dictionary={"v":1,"scarf":scarf,"face":face,"hat":hat,"memory":0,"rounds":6}
	if bare:
		rec.bare=true
		rec.memory=-1
	return rec

func _canvas() -> Menu.Cake:
	return ui.content.get_node_or_null("CakeStudio") as Menu.Cake

func _marks() -> Array:
	return ui.menu.draft.get("art",{}).get("marks",[])

func _center() -> Vector2:
	var c:=_canvas()
	return c.get_global_rect().get_center()

# —— 数据层：Recipes.valid 与 needs ——
func _suite_rules() -> void:
	var look:Array=[1,2,3]
	var good:Dictionary=_cake("圆形","浓可可",{"turn":0,"marks":[_sign_mark(0,-700,look)]})
	_check(R.valid(good),"合法雪人牌配方")
	_check(good.size()==7,"带画配方七个键")
	var two:Dictionary=good.duplicate(true)
	two.art.marks.append(_sign_mark(100,100,look))
	_check(not R.valid(two),"一枚 plan 只许一枚雪人牌")
	var four:Dictionary=good.duplicate(true)
	four.art.marks[0].erase("snow")
	_check(not R.valid(four),"雪人牌必须带 snow 五键")
	for bad:Variant in [[],[1,2],[1,2,3,4],[4,2,3],[1,3,3],[1,2,-2],[1,2,4],[1,2.0,3],["1",2,3]]:
		var wrong:Dictionary=good.duplicate(true)
		wrong.art.marks[0].snow=bad
		_check(not R.valid(wrong),"非法装扮被拒 "+str(bad))
	for hat:int in [0,1,2,3,-1]:
		var okay:Dictionary=good.duplicate(true)
		okay.art.marks[0].snow=[2,1,hat]
		_check(R.valid(okay),"帽子 "+str(hat)+" 合法")
	var extra:Dictionary=good.duplicate(true)
	extra.art.marks[0].extra=1
	_check(not R.valid(extra),"雪人牌第六个键被拒")
	var flower5:Dictionary=good.duplicate(true)
	flower5.art.marks[0]={"kind":"奶油花","x":0,"y":-700,"text":"","snow":look}
	_check(not R.valid(flower5),"非雪人牌多键被拒")
	var missing_text:Dictionary=good.duplicate(true)
	missing_text.art.marks[0]={"kind":"草莓","x":0,"y":-700}
	_check(not R.valid(missing_text),"四键缺 text 被拒")
	for words:String in ["","一二三四五六七","a\nb","a\tb","a\rb"]:
		var tag:Dictionary=good.duplicate(true)
		tag.art.marks[0]={"kind":"小牌","x":0,"y":-700,"text":words}
		_check(not R.valid(tag),"小牌文字被拒「"+words+"」")
	var tag_ok:Dictionary=good.duplicate(true)
	tag_ok.art.marks[0]={"kind":"小牌","x":0,"y":-700,"text":"一二三四五六"}
	_check(R.valid(tag_ok),"六字小牌合法")
	var snow_words:Dictionary=good.duplicate(true)
	snow_words.art.marks[0].text="想你"
	_check(not R.valid(snow_words),"雪人牌不许带字")
	var noisy:Dictionary=good.duplicate(true)
	noisy.art.marks[0]={"kind":"草莓","x":0,"y":-700,"text":"你好"}
	_check(not R.valid(noisy),"水果装饰不许带字")
	for spot:Variant in [[931,0],[929,131]]:
		var out_circle:Dictionary=good.duplicate(true)
		out_circle.art.marks[0].x=spot[0]
		out_circle.art.marks[0].y=spot[1]
		_check(not R.valid(out_circle),"圆模边界外被拒 "+str(spot))
	var edge:Dictionary=good.duplicate(true)
	edge.art.marks[0].x=930
	edge.art.marks[0].y=0
	_check(R.valid(edge),"圆模边界 930 合法")
	for spot:Variant in [[776,0],[0,776],[776,776]]:
		var out_square:Dictionary=_cake("方形","浓可可",{"turn":0,"marks":[_sign_mark(spot[0],spot[1],look)]})
		_check(not R.valid(out_square),"方模边界外被拒 "+str(spot))
	_check(R.valid(_cake("方形","浓可可",{"turn":0,"marks":[_sign_mark(775,775,look)]})),"方模边界 775 合法")
	var full:Dictionary=good.duplicate(true)
	for i in 179:full.art.marks.append(_plain_mark("奶油花",400-i%20,300-i/20))
	_check(full.art.marks.size()==180 and R.valid(full),"恰好 180 笔合法")
	full.art.marks.append(_plain_mark("奶油花",0,0))
	_check(not R.valid(full),"181 笔被拒")
	for turn:Variant in [24,-1,0.0]:
		var turned:Dictionary=good.duplicate(true)
		turned.art.turn=turn
		_check(not R.valid(turned),"非法 turn 被拒 "+str(turn))
	var fat:Dictionary=good.duplicate(true)
	fat.art.extra=1
	_check(not R.valid(fat),"画板多余键被拒")
	var thin:Dictionary=good.duplicate(true)
	thin.art.erase("marks")
	_check(not R.valid(thin),"画板缺 marks 被拒")
	var soup:Dictionary=R.recipe("胡萝卜浓汤")
	soup.art={"turn":0,"marks":[]}
	_check(not R.valid(soup),"非蛋糕不许带画")
	var naked:Dictionary=R.plan("烘烤",R.BASE)
	naked.art={"turn":0,"marks":[]}
	_check(not R.valid(naked),"无夹心不许裱花")
	var bad_item:Dictionary=R.plan("煮汤",{"胡萝卜":7})
	_check(not R.valid(bad_item),"原料份数越界被拒")
	var only_filling:Dictionary=_cake("圆形","浓可可")
	_check(R.valid(only_filling) and only_filling.size()==6,"无画配方六个键")
	# needs：雪人牌不吃料
	var base_need:Dictionary=R.needs(only_filling,true)
	var with_sign:Dictionary=R.needs(good,true)
	_check(base_need==with_sign,"雪人牌不计入 needs")
	var strawberries:Dictionary=good.duplicate(true)
	for i in 6:strawberries.art.marks.append(_plain_mark("草莓",-100*i,200))
	_check(R.needs(strawberries,true).get("草莓",0)==1,"六颗草莓记一份")
	strawberries.art.marks.append(_plain_mark("草莓",700,0))
	_check(R.needs(strawberries,true).get("草莓",0)==2,"第七颗草莓再记一份")
	var cocoa:Dictionary=good.duplicate(true)
	cocoa.art.marks.append(_plain_mark("可可花",0,200))
	_check(R.needs(cocoa,true).get("浓可可",0)==2,"可可花加浓可可")
	_check(R.needs(strawberries,false).has("牛奶"),"整份计价含胚料")

# —— Cake 静态数学 ——
func _suite_math() -> void:
	var no_art:Dictionary=R.plan("烘烤",R.BASE)
	_check(Cake.sign_index(no_art)==-1 and Cake.snow_serving(no_art)==-1,"无画无牌")
	var marks:Array=[_plain_mark("草莓",0,-700),_sign_mark(200,0,[1,2,3]),_plain_mark("奶油花",100,100)]
	var plan:Dictionary=_cake("圆形","浓可可",{"turn":0,"marks":marks})
	_check(Cake.sign_index(plan)==1,"牌位下标")
	_check(Cake.snow_serving(plan)==posmod(roundi(0.0*5.0/TAU),5),"圆模右侧 0 号块")
	var top:Dictionary=_cake("圆形","浓可可",{"turn":0,"marks":[_sign_mark(0,-900,[1,2,3])]})
	_check(Cake.snow_serving(top)==4,"圆模顶部 4 号块")
	var bottom:Dictionary=_cake("圆形","浓可可",{"turn":0,"marks":[_sign_mark(0,900,[1,2,3])]})
	_check(Cake.snow_serving(bottom)==1,"圆模底部 1 号块")
	_check(Cake.snow_serving(_cake("方形","浓可可",{"turn":0,"marks":[_sign_mark(775,0,[1,2,3])]}))==0,"方模右缘 0 号块")
	_check(Cake.snow_serving(_cake("方形","浓可可",{"turn":0,"marks":[_sign_mark(-775,0,[1,2,3])]}))==4,"方模左缘 4 号块")
	_check(Cake.snow_serving(_cake("方形","浓可可",{"turn":0,"marks":[_sign_mark(52,0,[1,2,3])]}))==2,"方模第 2 条")
	_check(Cake.snow_serving(_cake("方形","浓可可",{"turn":0,"marks":[_sign_mark(-530,0,[1,2,3])]}))==4,"方模第 5 条")

# —— 裱花台门控与插牌 ——
func _suite_gate() -> void:
	var sim:Sim=ui.game.sim
	sim.done.erase("yard_snow")
	await _click("手作蛋糕")
	_check(ui.menu.screen=="料理台" and R.is_base(ui.menu.draft),"手作蛋糕进料理台")
	await _click("模具、夹心与装饰")
	await _click("浓可可")
	await _click("自由裱花")
	await _layout()
	_check(_canvas()!=null,"裱花台挂载真实画布")
	if _canvas()==null:return
	await _click("展开  换工具")
	_check(ui.find_button("雪人牌")==null,"未完成院子雪人时不显示雪人牌")
	_check(ui.menu.brush=="奶油花","无装扮回落奶油花")
	sim.done["yard_snow"]=_yard(1,2,3)
	ui.rebuild()
	await _layout()
	if ui.find_button("雪人牌")==null:
		await _click("展开  换工具")
	var snow_btn:=ui.find_button("雪人牌")
	_check(snow_btn!=null,"完成院子雪人后出现雪人牌")
	if snow_btn==null:return
	_check(snow_btn.get_child_count()>0,"雪人牌按钮带装扮图示")
	await _click("雪人牌")
	_check(ui.menu.brush==R.SNOW_SIGN,"选雪人牌工具")
	await _layout()
	_expect_label("按住看位置，松手把雪人插上")
	_check(ui.find_button("摘下雪人牌")==null,"无牌时摘下链接隐藏")
	var c:=_canvas()
	var center:=c.get_global_rect().get_center()
	# 第二触点不抢占
	_touch(center,true)
	_touch_at(1,center+Vector2(60,0),true)
	await process_frame
	_touch_at(1,center+Vector2(60,0),false)
	await process_frame
	_check(ui.menu.draft.is_empty() or not ui.menu.draft.has("art") or ui.menu.draft.get("art",{}).get("marks",[]).is_empty(),"第二触点不落牌")
	_touch(center+Vector2(0,-73),false)
	await process_frame
	var marks:Array=ui.menu.draft.art.marks
	_check(marks.size()==1 and marks[0].kind==R.SNOW_SIGN,"松手落一枚雪人牌")
	_check(marks.size()==1 and marks[0].snow==Wishes.current(sim),"落牌用院子装扮")
	_check(ui.menu.undo_steps.size()==1,"首次落牌记撤销")
	var old:Dictionary=marks[0].duplicate(true)
	# 挪位仍一枚
	_touch(center+Vector2(40,-40),true)
	_touch(center+Vector2(40,-40),false)
	await process_frame
	var moved:Dictionary=marks[0].duplicate(true)
	_check(marks.size()==1 and moved!=old,"挪位换位置")
	_check(marks.size()==1 and marks[0].snow==old.snow,"挪位不改装扮")
	_check(ui.menu.undo_steps.size()==2,"挪位记撤销")
	# 同位同内容不重复
	var steps:int=ui.menu.undo_steps.size()
	_touch(center+Vector2(40,-40),true)
	_touch(center+Vector2(40,-40),false)
	await process_frame
	_check(ui.menu.undo_steps.size()==steps and marks.size()==1,"同位重放不重复")
	# 按在内松在外、按在外都不落
	_touch(center,true)
	_touch(center+Vector2(180,0),false)
	await process_frame
	_check(marks.size()==1 and marks[0]==moved,"松在盘外不落牌")
	_touch(center+Vector2(180,0),true)
	_touch(center+Vector2(180,0),false)
	await process_frame
	_check(marks.size()==1 and marks[0]==moved,"盘外按下松开不落牌")
	# 摘下与撤销
	await _click("摘下雪人牌")
	_check(marks.is_empty() and ui.menu.undo_steps.size()==steps+1,"摘下雪人牌")
	_check(ui.find_button("摘下雪人牌")==null,"摘下后链接隐藏")
	await _click("撤销")
	_check(_marks().size()==1 and _marks()[0].snow==old.snow,"撤销找回原牌")
	await _click("撤销")
	_check(_marks().size()==1 and _marks()[0]==old,"撤销回到首落位")
	await _click("撤销")
	_check(_marks().is_empty() and ui.menu.undo_steps.is_empty(),"空撤销无副作用")
	# 与奶油花共存、清空、转动
	_touch(center,true)
	_touch(center,false)
	await process_frame
	_check(_marks().size()==1,"落牌共存准备")
	await _click("展开  换工具")
	await _click("奶油花")
	await _layout()
	c=_canvas()
	center=c.get_global_rect().get_center()
	_touch(center,true)
	_drag(center,center+Vector2(0,30))
	_drag(center+Vector2(0,30),center+Vector2(0,60))
	_touch(center+Vector2(0,60),false)
	await process_frame
	_check(_marks().size()>=3,"拖动连续挤花")
	var snap:Dictionary=ui.menu.draft.duplicate(true)
	await _click("展开  套用模板")
	await _click("清空")
	_check(marks.is_empty() and ui.menu.draft.decor.is_empty(),"清空画与装饰")
	await _click("撤销")
	_check(ui.menu.draft==snap,"撤销恢复画面")
	await _click("转动")
	_check(ui.menu.draft.art.turn==(snap.art.turn+1)%24,"转动一格")
	for i in 23:
		await _click("转动")
	_check(ui.menu.draft.art.turn==snap.art.turn,"转动 24 次回绕")
	# 小牌对照（鼠标落位，六字截断）
	await _click("展开  换工具")
	await _click("小牌")
	await _layout()
	var edit:LineEdit=ui.content.find_children("*","LineEdit",true,false)[0] as LineEdit
	edit.text="一二三四五六七"
	edit.text_changed.emit(edit.text)
	c=_canvas()
	var spot:Vector2=c.get_global_rect().get_center()+Vector2(-41,0)
	_mouse(spot,true)
	_mouse(spot,false)
	await process_frame
	var tags:Array=ui.menu.draft.art.marks.filter(func(m):return m.kind=="小牌")
	_check(tags.size()==1 and tags[0].text.length()==6,"小牌六字截断落位")
	# 180 上限：挪牌放行，其他工具拒新笔
	var count:int=ui.menu.draft.art.marks.size()
	for i in 180-count:
		ui.menu.draft.art.marks.append(_plain_mark("奶油花",400-(i%20)*30,-200+(i/20)*30))
	ui.rebuild()
	await _layout()
	_check(ui.menu.draft.art.marks.size()==180,"补满 180 笔")
	var full:int=ui.menu.draft.art.marks.size()
	await _click("展开  换工具")
	await _click("雪人牌")
	await _layout()
	c=_canvas()
	center=c.get_global_rect().get_center()
	_touch(center,true)
	_touch(center+Vector2(40,0),false)
	await process_frame
	_check(ui.menu.draft.art.marks.size()==full,"满笔仍可挪雪人牌")
	_expect_label("180 / 180")
	await _click("展开  换工具")
	await _click("奶油花")
	await _layout()
	_expect_label("已满，先撤销一笔")
	c=_canvas()
	center=c.get_global_rect().get_center()
	_touch(center,true)
	_touch(center+Vector2(30,0),false)
	await process_frame
	_check(ui.menu.draft.art.marks.size()==full,"满笔拒新花")
	# 清场：无画浓可可胚，留给换装组
	ui.menu.draft=R.plan("烘烤",R.BASE)
	ui.menu.draft.filling="浓可可"
	ui.menu.undo_steps.clear()
	sim.done.erase("yard_snow")
	ui.rebuild()
	await _layout()

# —— 换装不改已插的牌 ——
func _suite_look_change() -> void:
	var sim:Sim=ui.game.sim
	sim.done["yard_snow"]=_yard(1,2,3)
	ui.rebuild()
	await _layout()
	await _click("展开  换工具")
	await _click("雪人牌")
	await _layout()
	var c:=_canvas()
	var center:=c.get_global_rect().get_center()
	_touch(center,true)
	_touch(center,false)
	await process_frame
	var marks:Array=ui.menu.draft.art.marks
	_check(marks.size()==1 and marks[0].snow==[1,2,3],"落牌取院子装扮")
	sim.done["yard_snow"]=_yard(0,1,0)
	_touch(center+Vector2(0,-150),true)
	_touch(center+Vector2(0,-150),false)
	await process_frame
	_check(marks.size()==1 and marks[0].snow==[1,2,3],"换装后挪牌保旧装扮")
	ui.rebuild()
	await _layout()
	_touch(center,true)
	_touch(center,false)
	await process_frame
	_check(marks.size()==1 and marks[0].snow==[1,2,3],"重开裱花台仍保旧装扮")
	await _click("摘下雪人牌")
	_touch(center,true)
	_touch(center,false)
	await process_frame
	_check(marks.size()==1 and marks[0].snow==[0,1,0],"摘下重插取新装扮")
	sim.done["yard_snow"]=_yard(2,0,0,true)
	ui.rebuild()
	await _layout()
	_touch(center+Vector2(0,-70),true)
	_touch(center+Vector2(0,-70),false)
	await process_frame
	_check(marks.size()==1 and marks[0].snow==[0,1,0],"不戴帽的院子不改旧牌")
	await _click("摘下雪人牌")
	_touch(center,true)
	_touch(center,false)
	await process_frame
	_check(marks.size()==1 and marks[0].snow==[2,0,-1],"裸雪人牌 hat=-1")
	_check(R.valid(ui.menu.draft),"裸牌配方可保存")
	sim.done.erase("yard_snow")
	ui.rebuild()
	await _layout()
	await _click("展开  换工具")
	_check(ui.find_button("雪人牌")!=null,"院子清空后旧牌工具仍在")
	_check(ui.menu.brush==R.SNOW_SIGN,"旧牌在时保持雪人牌工具")
	await _click("完成裱花")
	await _click("就这样")
	await _layout()
	_check(ui.menu.screen=="料理台","换装组收在料理台")

# —— 旧胚加饰、复做与扣料 ——
func _suite_decorate() -> void:
	var sim:Sim=ui.game.sim
	var k:Book=sim.days.kitchen
	sim.done["yard_snow"]=_yard(0,1,0)
	var bag_before:Dictionary=sim.bag.dump()
	var diary_before:Dictionary=sim.days.diary.save()
	_ingredients(sim,R.BASE)
	await _click("返回厨房首页")
	await _click("手作蛋糕")
	await _click("直接做好")
	var e1:int=k.entries.size()-1
	_check(e1>=0 and R.resolve(k.entries[e1].plan).dish==R.BASE_NAME,"烤出基础胚")
	var after_cook:Dictionary=sim.bag.dump()
	await _click("加夹心，摆装饰")
	_check(ui.menu.baked==e1 and ui.menu.screen=="装饰","加夹心进入装饰")
	await _click("自由裱花")
	await _layout()
	await _click("展开  换工具")
	await _click("雪人牌")
	await _layout()
	var c:=_canvas()
	var center:=c.get_global_rect().get_center()
	_touch(center,true)
	_touch(center,false)
	await process_frame
	var marks:Array=ui.menu.draft.art.marks
	_check(marks.size()==1 and marks[0].snow==[0,1,0],"装饰台落牌用院子装扮")
	sim.done["yard_snow"]=_yard(3,2,1)
	_touch(center+Vector2(0,-150),true)
	_touch(center+Vector2(0,-150),false)
	await process_frame
	_check(marks.size()==1 and marks[0].snow==[0,1,0],"装饰台挪牌不改装扮")
	await _click("完成裱花")
	var post_buy:Dictionary=sim.bag.dump()
	_ingredients(sim,{"奶油":1,"草莓":1})
	post_buy=sim.bag.dump()
	await _click("就这样")
	await _layout()
	_check(sim.bag.dump()==post_buy,"未确认装饰不扣料")
	var stock:Dictionary=_stocks(sim,R.needs(ui.menu.draft,true))
	diary_before=sim.days.diary.save()
	await _click("抹好奶油")
	await _layout()
	_check(ui.menu.screen=="出锅","装饰完成回成品")
	_expect_deduction(sim,stock,R.needs(k.entries[e1].plan,true),"旧胚加饰扣料")
	_check(k.entries[e1].plan.art.marks.size()==1 and k.entries[e1].plan.art.marks[0].kind==R.SNOW_SIGN,"成品保留雪人牌")
	_check(k.entries[e1].plan.art.marks[0].snow==[0,1,0],"成品牌装扮不变")
	_check(sim.days.diary.save()!=diary_before,"装饰写进日记")
	_check(sim.message.contains("抹好了奶油"),"装饰日记回执")
	# 复做：挪牌保装、摘牌换装、整份直做
	await _click("展开  取名")
	await _click("复做或改良")
	_check(R.is_base(ui.menu.draft) and Cake.sign_index(ui.menu.draft)==0,"复做带原画")
	_ingredients(sim,R.BASE)
	await _click("模具、夹心与装饰")
	await _click("自由裱花")
	await _layout()
	await _click("展开  换工具")
	await _click("雪人牌")
	await _layout()
	c=_canvas()
	center=c.get_global_rect().get_center()
	_touch(center+Vector2(0,-70),true)
	_touch(center+Vector2(0,-70),false)
	await process_frame
	marks=ui.menu.draft.art.marks
	_check(marks.size()==1 and marks[0].snow==[0,1,0],"复做挪牌保旧装")
	await _click("摘下雪人牌")
	c=_canvas()
	var zone:float=c._scale_factor()
	var art_p:Vector2=Vector2.RIGHT.rotated(TAU*140.0/360.0)*60.0
	var drop_at:Vector2=c.get_global_rect().position+c._center()+art_p.rotated(c._angle())*zone/10.0
	_touch(drop_at,true)
	_touch(drop_at,false)
	await process_frame
	_check(_marks().size()==1 and _marks()[0].snow==[3,2,1],"摘牌重插取当日装扮")
	await _click("完成裱花")
	_ingredients(sim,{"奶油":1,"草莓":1})
	await _click("就这样")
	var fresh_need:Dictionary=R.needs(ui.menu.draft,false)
	stock=_stocks(sim,fresh_need)
	diary_before=sim.days.diary.save()
	await _click("直接做好")
	await _layout()
	_check(ui.menu.screen=="出锅","整份直做回成品")
	var e2:int=k.entries.size()-1
	_check(e2>e1,"第二只蛋糕入账")
	_expect_deduction(sim,stock,fresh_need,"整份直做扣料")
	_check(k.entries[e2].plan.art.marks.size()==1 and k.entries[e2].plan.art.marks[0].snow==[3,2,1],"新成品带当日牌")
	_check(sim.days.diary.save()!=diary_before,"开锅写进日记")

# —— 圆模 PassSlice 分食 ——
func _suite_share_circle() -> void:
	var sim:Sim=ui.game.sim
	var k:Book=sim.days.kitchen
	var e2:int=k.entries.size()-1
	var bag_before:Dictionary=sim.bag.dump()
	var dirty_before:int=sim.dirty_dishes
	var diary_before:Dictionary=sim.days.diary.save()
	await _click("切成五块")
	await _layout()
	_check(k.entries[e2].cut and k.left(e2)==5,"切成五块")
	var plate:=_pass_slice()
	_check(plate!=null and plate.tooltip_text=="分一块给身边的伙伴","初始提示普通分块")
	await _click_control(plate,"PassSlice 首次")
	await _layout()
	_check(ui.menu.drawer=="递蛋糕" and _has_label("第一块想给谁？"),"选人页出现")
	await _click("先放回盘里")
	await _layout()
	_check(k.left(e2)==5 and sim.dirty_dishes==dirty_before and sim.bag.dump()==bag_before,"先放回盘里不改数")
	plate=_pass_slice()
	await _click_control(plate,"PassSlice 重开")
	await _layout()
	await _click("给 Bobo")
	await _layout()
	_check(k.left(e2)==4 and k.entries[e2].used==1 and k.entries[e2].tasted.has(1),"分出第一块")
	_check(Cake.snow_serving(k.entries[e2].plan)==2,"圆模牌在 2 号块")
	plate=_pass_slice()
	_check(plate!=null and plate.tooltip_text=="分一块给身边的伙伴","牌前提示普通")
	await _click_control(plate,"PassSlice 牌前普通块")
	await _layout()
	_check(_has_label("这一块想给谁？"),"普通块选人问句")
	await _click("给 Bibi")
	await _layout()
	_check(k.left(e2)==3 and k.entries[e2].tasted.has(2),"普通块分给 Bibi")
	plate=_pass_slice()
	_check(plate!=null and plate.tooltip_text=="把有雪人牌的这块分给谁？","雪人块提示替换")
	await _click_control(plate,"PassSlice 雪人块")
	await _layout()
	_check(_has_label("这块插着小雪人，想给谁？"),"雪人块选人问句")
	await _click("给 Banban")
	await _layout()
	_check(k.left(e2)==2 and k.entries[e2].tasted.has(3),"雪人块分给 Banban")
	for who:String in ["给 Yesbi","我来吃"]:
		plate=_pass_slice()
		_check(plate!=null and plate.tooltip_text=="分一块给身边的伙伴","余块提示恢复 "+who)
		await _click_control(plate,"PassSlice "+who)
		await _layout()
		await _click(who)
		await _layout()
	_check(k.left(e2)==0 and _pass_slice()==null,"盘空后 PassSlice 隐藏")
	_check(k.entries[e2].used==5 and k.entries[e2].tasted.size()==5,"五块五人")
	_check(sim.bag.dump()==bag_before,"分食不动随身包")
	_check(sim.dirty_dishes==dirty_before+5,"每块记一只碗")
	_check(sim.days.diary.save()!=diary_before,"分食写进日记")

# —— 方模雪人块 + 便当撤回 ——
func _suite_square_pack() -> void:
	var sim:Sim=ui.game.sim
	var k:Book=sim.days.kitchen
	_ingredients(sim,R.BASE)
	await _click("返回厨房首页")
	await _click("手作蛋糕")
	await _click("模具、夹心与装饰")
	await _click("方形")
	await _click("就这样")
	await _click("直接做好")
	var e3:int=k.entries.size()-1
	_check(e3>=0 and k.entries[e3].plan.mold=="方形","方形胚入账")
	await _click("加夹心，摆装饰")
	await _click("展开  更换夹心")
	await _click("浓可可")
	await _click("自由裱花")
	await _layout()
	await _click("展开  换工具")
	await _click("雪人牌")
	await _layout()
	var c:=_canvas()
	var center:=c.get_global_rect().get_center()
	var zoom:float=c._scale_factor()
	var right_edge:Vector2=center+Vector2(774.0*zoom/10.0,0)
	_touch(right_edge,true)
	_touch(right_edge,false)
	await process_frame
	var marks:Array=ui.menu.draft.art.marks
	_check(marks.size()==1 and marks[0].x>=770,"方模右缘插牌")
	await _click("完成裱花")
	_ingredients(sim,{"奶油":1,"浓可可":1})
	await _click("就这样")
	var stock:Dictionary=_stocks(sim,R.needs(ui.menu.draft,true))
	await _click("抹好奶油")
	await _layout()
	_expect_deduction(sim,stock,R.needs(k.entries[e3].plan,true),"方模装饰扣料")
	_check(Cake.snow_serving(k.entries[e3].plan)==0,"方模牌在 0 号块")
	await _click("切成五块")
	await _layout()
	var bag_before:Dictionary=sim.bag.dump()
	var dirty_before:int=sim.dirty_dishes
	var plate:=_pass_slice()
	_check(plate!=null and plate.tooltip_text=="把有雪人牌的这块分给谁？","方模首块即雪人块")
	await _click_control(plate,"PassSlice 方模雪人块")
	await _layout()
	_check(_has_label("这块插着小雪人，想给谁？"),"方模雪人问句")
	await _click("给 Bobo")
	await _layout()
	_check(k.left(e3)==4 and k.entries[e3].tasted.has(1),"雪人块给出")
	plate=_pass_slice()
	_check(plate!=null and plate.tooltip_text=="分一块给身边的伙伴","后续恢复普通提示")
	# 便当撤回
	await _click("便当与留饭")
	await _click("换饭盒或留饭")
	await _click("竹编盒")
	await _click("主格")
	await _click("装好这一份")
	await _layout()
	_check(k.packs.size()==1 and k.left(e3)==3,"装盒占一块")
	await _click("去看饭盒")
	await _layout()
	await _click("放回料理台")
	await _layout()
	_check(k.packs.is_empty() and k.left(e3)==4,"便当撤回料理台")
	await _click("手记")
	await _layout()
	await _click("可可夹心蛋糕")
	await _layout()
	for who:String in ["给 Bibi","给 Banban","给 Yesbi","我来吃"]:
		plate=_pass_slice()
		_check(plate!=null,"可继续分块 "+who)
		await _click_control(plate,"PassSlice "+who)
		await _layout()
		await _click(who)
		await _layout()
	_check(k.left(e3)==0 and _pass_slice()==null,"方模盘空")
	_check(sim.bag.dump()==bag_before,"方模分食不动包")
	_check(sim.dirty_dishes==dirty_before+5,"方模五碗")

# —— 贴冰箱、存读与坏档 ——
func _suite_fridge_archive() -> void:
	var sim:Sim=ui.game.sim
	var k:Book=sim.days.kitchen
	_ingredients(sim,R.BASE)
	await _click("返回厨房首页")
	await _click("手作蛋糕")
	await _click("直接做好")
	var e4:int=k.entries.size()-1
	_check(e4>=0,"备用Plain胚")
	await _click("手记")
	await _layout()
	await _click("可可夹心蛋糕")
	await _layout()
	await _click("展开  取名")
	await _click("复做或改良")
	_check(Cake.sign_index(ui.menu.draft)>=0,"复做带牌草稿")
	var bag_before:Dictionary=sim.bag.dump()
	await _click("贴冰箱")
	await _layout()
	_check(not k.fridge.is_empty() and k.fridge.plan==ui.menu.draft,"磁贴贴上冰箱")
	_check(ui.menu.message.contains("贴好了"),"贴冰箱回执")
	_check(sim.bag.dump()==bag_before,"贴冰箱不扣料")
	await _click("返回厨房首页")
	await _layout()
	await _click("从冰箱贴接着做")
	_check(ui.menu.draft==k.fridge.plan,"冰箱贴续做")
	await _click("模具、夹心与装饰")
	await _click("自由裱花")
	await _layout()
	await _click("展开  换工具")
	await _click("雪人牌")
	await _layout()
	var c:=_canvas()
	var center:=c.get_global_rect().get_center()
	var marks:Array=ui.menu.draft.art.marks
	_touch(center,true)
	_touch(center,false)
	await process_frame
	_check(marks.size()==1,"续做挪牌仍一枚")
	await _click("撤销")
	await _layout()
	await _click("完成裱花")
	await _click("就这样")
	await _click("取下来")
	await _layout()
	_expect_label("把冰箱上的纸条取下来吗")
	await _click("取下冰箱贴")
	await _layout()
	_check(k.fridge.is_empty() and not ui.menu.draft.is_empty(),"取下后配方还在")
	_check(k.pin_plan(sim,ui.menu.draft,-1,false,k.fridge),"再贴一次供存档")
	var good:Dictionary=k.save()
	_check(k.restore(good),"合法存档读回")
	_check(k.fridge==good.fridge and k.entries==good.entries,"读回内容一致")
	for name:String in ["画板 turn 越界","两枚雪人牌","snow 缺键","snow 非整数","装饰多键","小牌超长","胚带画","版本号","冰箱贴坏配方","冰箱贴越界胚","冰箱贴多键"]:
		var bad:Dictionary=good.duplicate(true)
		match name:
			"画板 turn 越界":bad.entries[0].plan.art.turn=24
			"两枚雪人牌":bad.entries[0].plan.art.marks.append(bad.entries[0].plan.art.marks[0].duplicate(true))
			"snow 缺键":bad.entries[0].plan.art.marks[0].snow=[0,1]
			"snow 非整数":bad.entries[0].plan.art.marks[0].snow=["a",1,2]
			"装饰多键":bad.entries[0].plan.art.marks[0].extra=1
			"小牌超长":bad.entries[0].plan.art.marks[0]={"kind":"小牌","x":0,"y":-700,"text":"一二三四五六七"}
			"胚带画":bad.entries[e4].plan.art={"turn":0,"marks":[]}
			"版本号":bad.version=2
			"冰箱贴坏配方":bad.fridge.plan={}
			"冰箱贴越界胚":bad.fridge.base=99
			"冰箱贴多键":bad.fridge.who2=1
		var ok:bool=k.restore(bad)
		_check(not ok and k.error!="","坏档拒绝 "+name)
		_check(k.entries==good.entries and k.fridge==good.fridge,"拒绝后原账不变 "+name)
	_check(k.restore(good),"坏档后仍可读回好档")
	# decorate 拒绝坏画且先拒后扣
	_ingredients(sim,{"奶油":1,"浓可可":1})
	var stock:Dictionary=_stocks(sim,{"奶油":1,"浓可可":1})
	var bad_plan:Dictionary=_cake("圆形","浓可可",{"turn":0,"marks":[_sign_mark(0,-700,[0,1,0]),_sign_mark(100,0,[0,1,0])]})
	_check(not k.decorate(sim,e4,bad_plan),"decorate 拒两枚牌")
	_check(_stocks(sim,{"奶油":1,"浓可可":1})==stock,"拒绝不扣料")
	var fine_plan:Dictionary=_cake("圆形","浓可可",{"turn":0,"marks":[_sign_mark(0,-700,[0,1,0])]})
	_check(k.decorate(sim,e4,fine_plan),"decorate 接受单枚牌")
	_expect_deduction(sim,stock,{"奶油":1,"浓可可":1},"decorate 扣料")
	_check(k.entries[e4].plan.art.marks[0].kind==R.SNOW_SIGN,"decorate 后带牌")
	_check(k.restore(k.save()),"收尾读回")

func _run() -> void:
	_suite_rules()
	_suite_math()
	for touch in [false,true]:
		if not touch:
			root.size=Vector2i(1280,800)
			await process_frame
		ui=PageHost.new()
		root.add_child(ui)
		ui.build(touch)
		await _layout()
		await _suite_gate()
		await _suite_look_change()
		await _suite_decorate()
		await _suite_share_circle()
		await _suite_square_pack()
		if not touch:
			await _suite_fridge_archive()
		ui.queue_free()
		await process_frame
	print("snow_kitchen_topper ",checks," checks, ",failed," failures")
	quit(int(failed>0))
