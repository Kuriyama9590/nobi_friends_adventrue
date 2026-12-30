extends CanvasLayer
## 先选礼物，再核对行程。弹出期间由主场景暂停模拟，不改变玩家选择的倍速。
var game
var _before:Dictionary={}
var _panel:CenterContainer
var _revision:=0
var _touch:=-1
var _held_button:Button
var _press:=Vector2.ZERO
var _scroll:ScrollContainer
var _scroll_from:=0
var _sliding:=false

func _init()->void:
	layer=24
	hide()

func _snapshot()->Dictionary:
	var s=game.sim
	return {"family":s.days.get_instance_id(),"selected":s.selected,"people":s.people.duplicate(true),
		"teams":s.teams.duplicate(true),"bag":s.bag.dump(),"pace":s.pace,"guest":s.days.guest,
		"date":[s.year,s.month,s.date,s.minutes],"night":s.days.night.active,"meeting":s.meeting,
		"story":s.story,"mode":[s.days.tale.key,s.days.tale.away],"packs":s.days.kitchen.packs.duplicate(true),
		"manual":s.manual,"history":s.history.duplicate(true),"page":game.ui.page}

func dismiss()->void:
	_revision+=1
	hide()
	if is_instance_valid(_panel):
		_panel.hide()
		_panel.queue_free()
	_panel=null
	_scroll=null
	_before={}
	_touch=-1
	_held_button=null
	if is_instance_valid(game):
		game.held.clear()
		game.clear_gesture()
		game.navigating=false
		game.pointing=false

func _accept(version:int,action:Callable)->void:
	if not visible or version!=_revision:return
	var fresh:bool=_before==_snapshot()
	dismiss()
	if not fresh:
		game.sim.say("伙伴的行程或物品变了，请重新查看")
		return
	if action.is_valid():action.call()

func _open(title:String,detail:String)->VBoxContainer:
	dismiss()
	_before=_snapshot()
	var ui=game.ui
	_panel=CenterContainer.new()
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	shade.color=Color("231b29a8")
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_panel.add_child(shade)
	shade.set_as_top_level(false)
	shade.custom_minimum_size=get_viewport().get_visible_rect().size
	var card:=PanelContainer.new()
	card.add_theme_stylebox_override("panel",ui.style("fff5df",28))
	card.custom_minimum_size.x=710.
	_panel.add_child(card)
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",14)
	card.add_child(box)
	ui.label(box,title,31,"823442")
	var line:Label=ui.label(box,detail,23,"35665b")
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_scroll=ScrollContainer.new()
	_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size.y=306.
	box.add_child(_scroll)
	var list:=VBoxContainer.new()
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",12)
	_scroll.add_child(list)
	show()
	return list

func _choice(parent:Control,words:String,action:Callable,primary:=false)->Button:
	var b:Button=game.ui.button(parent,words,action,primary,24)
	b.custom_minimum_size.y=72.
	return b

func choose_gift(to:int,action:Callable)->void:
	if visible:return
	var s=game.sim
	var items:Dictionary=s.bag.items(s.selected)
	if items.is_empty():
		s.say("先在随身包里放件礼物")
		return
	var list:=_open("给 "+s.HEROES[to]+" 挑一件礼物",s.HEROES[s.selected]+" 的随身包　·　送出一件，交到对方手上才扣除")
	for key:String in items:
		_choice(list,"%s    × %d"%[key,items[key]],_accept.bind(_revision,action.bind(to,key)))
	_choice(_scroll.get_parent(),"取消送礼",dismiss)

func ask(title:String,group:Array,action:Callable,regroup:=false)->void:
	if visible:return
	var s=game.sim
	if s.meeting or s.story>0. or group.any(func(i):return s.people[i].stair>=0.):
		s.say("先等伙伴站稳、忙完眼前这件事吧")
		return
	# 改动一人的睡觉或赴约会连带改变其他人的待办，不能只列出发起者。
	if s.is_bedtime() and group.size()<5 and group.any(func(i):return s.people[i].tasks.any(func(t):return t.kind=="睡觉")):
		s.say("大家约好了一起睡，等起床后再安排吧")
		return
	if s.days.night.active>=0:
		var pair:Array=s.days.night.pair()
		if (pair[0] in group)!=(pair[1] in group):
			s.say("还有伙伴在等这次赴约，先在手帐里处理吧")
			return
	if not s.has_route(group) and not regroup:
		action.call()
		return
	var detail:="大家会合成一队，取消下面的行程。随身便当保留。" if regroup else "将替换下面的行程。其他伙伴照原计划走。"
	if group.size()==5 and not regroup:detail="五只一起回家，下面的行程会停下。已买的食材留在包里。"
	var list:=_open(title,detail)
	for i in group:
		var person:Dictionary=s.people[i]
		var tasks:Array=person.tasks
		var line:Label=game.ui.label(list,s.HEROES[i]+("　·　空闲" if tasks.is_empty() else "　·　%d 件待办"%tasks.size()),24,"823442")
		line.add_theme_font_override("font",game.ui.bold)
		if tasks.is_empty():continue
		var steps:=PackedStringArray()
		for n in tasks.size():
			var label:String=tasks[n].label
			if tasks[n].kind=="街坊委托":label=s.Days.Ledger.caption(label)
			steps.append("%d. %s"%[n+1,label])
		var names:Label=game.ui.label(list,"　→　".join(steps),22)
		names.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var controls:HBoxContainer=game.ui.bar(_scroll.get_parent())
	_choice(controls,"保留原行程",dismiss,true)
	_choice(controls,"更改行程",_accept.bind(_revision,action))

func _hit(b:Control,pt:Vector2)->bool:
	return b.is_visible_in_tree() and Rect2(Vector2.ZERO,b.size).has_point(b.get_global_transform_with_canvas().affine_inverse()*pt)

func intercept(event:InputEvent)->bool:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode in [KEY_BACK,KEY_ESCAPE]:dismiss()
		return true
	if event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION:return true
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch>=0:return true
			_touch=event.index
			_press=event.position
			_scroll_from=_scroll.scroll_vertical
			_sliding=false
			_held_button=null
			for b:Button in _panel.find_children("*","Button",true,false):
				if not b.disabled and _hit(b,_press) and (not _scroll.is_ancestor_of(b) or _hit(_scroll,_press)):
					_held_button=b
					break
		elif event.index==_touch:
			var b:=_held_button
			_touch=-1
			_held_button=null
			if not event.canceled and not _sliding and is_instance_valid(b) and not b.disabled and _hit(b,event.position):
				b.pressed.emit()
		return true
	if event is InputEventScreenDrag:
		if event.index==_touch and _hit(_scroll,_press):
			var delta:float=_press.y-event.position.y
			if absf(delta)>22.:_sliding=true
			if _sliding:_scroll.scroll_vertical=_scroll_from+roundi(delta)
		return true
	return false
