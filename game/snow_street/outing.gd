extends RefCounted
## 午饭后的「约好了」。试衣和借车都只在演出里，商店结账另走原来的柜台。
const BOOKMARK:="outing_page"
const SKIP_HOLD_MS:=450
const Lines=preload("res://snow_street/outing_lines.gd")
const Note=preload("res://snow_street/outing_note.gd")
const View=preload("res://snow_street/outing_stage.gd")
const Talk=preload("res://snow_street/conversation.gd")
const Letters=preload("res://snow_street/journal_letters.gd")
var view:=View.new()
var g
var active:=false
var opened:=false
var replay:=false
var note:={}
var scene:=-1
var line:=0
var age:=0.
var elapsed:=0.
var rows:=[]
var voice:Array=[]
var layer:CanvasLayer
var root:Control
var card:PanelContainer
var controls:HBoxContainer
var speaker:Label
var words:Label
var _subtitle:=preload("res://snow_street/subtitle_flow.gd").new()
var _touch:=-1
var _last_touch:=-1000
var _caption_down:=Vector2.INF
var _pending_line:=false
var _skip_down:=-1
var _skip_page:=Vector2i(-1,-1)
var banner:Label
var heading:PanelContainer
var actions:HBoxContainer
var skip:Button
var end_text:=""
var saved_visible:=true
var resume:=[]
var buttons:Array[Button]=[]

func setup(game)->void:
	g=game

func reset()->void:
	if active:leave()
	resume=_saved_page()
	end_text=""
	opened=false

# 书签只记录第一次赴约时正在看的那一句。两家店的决定仍以原来的便条为准。
func _saved_page()->Array:
	var saved:Variant=g.sim.done.get(BOOKMARK)
	if not saved is Array or saved.size()!=2 or not saved[0] is int or not saved[1] is int:return []
	var id:int=saved[0]
	var at:int=saved[1]
	var n:=Note.load_note(g.sim)
	if id not in [0,1,2] or n.kept or not g.sim.days.purse.unlocked:return []
	var both:bool=n.outfit>=0 and n.car>=0
	if id==2:
		if not both or at<0 or at>=Lines.TICKETS.size():return []
	else:
		var choice:int=n.outfit if id==0 else n.car
		if choice>=0:
			if both and n.first==id or at<5:return []
		elif n.first==id:return []
		if at<0 or at>=Lines.lines(id,choice).size():return []
	return [id,at,n]

func _toggle()->void:
	opened=not opened
	g.ui.rebuild()
	g.ui.content.get_parent().scroll_vertical=0

func invitation(ui)->void:
	var n:=Note.load_note(g.sim)
	if not opened:
		var title:="再逛一次南街" if n.kept else "下午一起逛两家店    ·    8 枚"
		if not resume.is_empty() or n.first>=0 and not n.kept:title="接着逛南街    ·    最后一节给谁坐"
		# 独立醒目的邀请入口：购物袋贴纸 + 原邀请按钮 + 小金星
		var row:HBoxContainer=ui.bar(ui.content)
		row.add_theme_constant_override("separation",8)
		Letters.icon(row,2,Vector2(44,44) if ui.phone else Vector2(40,40))
		var invite_btn:Button=ui.button(row,title,_toggle,false,17)
		invite_btn.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		Letters.icon(row,3,Vector2(18,18))
		return
	var row:HBoxContainer=ui.bar(ui.content)
	row.add_theme_constant_override("separation",8)
	var head:Label=Letters.label(row,ui,"最后一节给谁坐",22,"933c39",true)
	head.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var close_btn:Button=ui.button(row,"合上便条",_toggle)
	close_btn.size_flags_horizontal=Control.SIZE_SHRINK_END
	# 点开像两张各自独立的逛街小纸条，分贴两色和纸胶带与同伴圆贴
	var pair:=HBoxContainer.new()
	pair.add_theme_constant_override("separation",12 if not ui.phone else 10)
	pair.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui.content.add_child(pair)
	var slips:Array=[
		_outing_slip(ui,pair,0,"fff8ea","e3cfa8","Bibi　Nobi，来帮我挡一下镜子。谁也不许偷看呀！",[2,0],n.outfit>=0),
		_outing_slip(ui,pair,1,"eef5f3","bdd6cf","Banban　Bobo 说只买一节车厢。你猜他能忍住吗？",[3,1],n.car>=0)
	]
	if not resume.is_empty():
		ui.button(ui.content,"接着看    ·    "+Lines.SIGN[resume[0]],enter.bind(int(resume[0])),true,18)
	elif n.kept or n.first<0:
		ui.button(slips[0],"跟 Nobi 和 Bibi 试衣服",enter.bind(0),true,18)
		ui.button(slips[1],"跟 Bobo 和 Banban 挑玩具",enter.bind(1),true,18)
	elif n.outfit<0 or n.car<0:
		var next:int=0 if n.outfit<0 else 1
		ui.button(slips[next],"再去"+Lines.SIGN[next],enter.bind(next),true,18)
	else:
		ui.button(ui.content,"去看最后一节车厢",enter.bind(2),true,18)
	if end_text!="":
		var erow:HBoxContainer=ui.bar(ui.content)
		erow.add_theme_constant_override("separation",6)
		Letters.icon(erow,3,Vector2(20,20))
		Letters.label(erow,ui,end_text,18,"226154",true)
	var hrow:HBoxContainer=ui.bar(ui.content)
	hrow.add_theme_constant_override("separation",6)
	Letters.icon(hrow,1,Vector2(22,22))
	Letters.label(hrow,ui,"两家都能逛，试穿免费。"+("便条已经贴好啦。" if n.kept else "第一次贴好便条能得 8 枚萝卜币。"),16,"38695d")
	if n.kept:
		row=ui.bar(ui.content)
		row.add_theme_constant_override("separation",6)
		ui.button(row,"去买冬装",g.fitting.visit.bind(0))
		ui.button(row,"去咔嗒玩具屋",ui.visit_shop.bind(25))

func _outing_slip(ui,parent:Node,_shop:int,bg:String,border:String,text:String,heroes:Array,done:bool)->VBoxContainer:
	var card:PanelContainer=Letters.paper_card(
		parent,bg,border,
		Vector4(13,17,12,12) if not ui.phone else Vector4(14,20,13,14),0)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	card.size_flags_vertical=Control.SIZE_FILL
	Letters.add_tape(card,2+_shop)
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",6 if not ui.phone else 8)
	card.add_child(col)
	var top:=HBoxContainer.new()
	top.add_theme_constant_override("separation",-6)
	col.add_child(top)
	Letters.face(top,heroes[0],36.0 if ui.phone else 32.0)
	Letters.face(top,heroes[1],36.0 if ui.phone else 32.0)
	var sp:=Control.new()
	sp.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sp.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	Letters.icon(top,4 if done else 3,Vector2(24,24) if done else Vector2(18,18))
	Letters.label(col,ui,text,15,"4a372c")
	return col

func enter(id:int)->void:
	if active or id not in [0,1,2] or not g.sim.days.purse.unlocked:return
	if g.eve.active or g.welcome.active or g.fitting.active or g.after.echo.active or g.arcade.active or g.tale.guiding() or g.confirming_save() or g.album_viewing():return
	var n:=Note.load_note(g.sim)
	var at:=0
	replay=n.kept
	if replay:n={"first":-1,"car":-1,"outfit":-1,"kept":false}
	if not resume.is_empty():
		id=resume[0]
		at=resume[1]
		if replay:n=resume[2].duplicate()
	elif n.outfit>=0 and n.car>=0:id=2
	elif n.first>=0:id=1-n.first
	elif id==2:return
	active=true
	note=n
	end_text=""
	saved_visible=g.ui.visible
	g.interrupt_moment()
	g.held.clear()
	g.clear_gesture()
	g.pointing=false
	g.navigating=false
	g.ui.hide()
	g.chatter.silence()
	g.chatter.last_id=-1
	elapsed=0.
	view.start(g)
	_mount()
	_turn(id,at)

func choosing()->bool:
	return scene!=2 and line==4 and _choice()<0

func _choice()->int:
	return int(note.outfit if scene==0 else note.car)

func cancel_input()->void:
	_touch=-1
	_caption_down=Vector2.INF
	_skip_down=-1
	_skip_page=Vector2i(-1,-1)

func _turn(id:int,at:int)->void:
	cancel_input()
	var switched:=id!=scene
	scene=id
	rows=Lines.lines(scene,_choice())
	line=clampi(at,0,rows.size()-1)
	age=0.
	voice=rows[line]
	_pending_line=true
	if switched:view.shop(scene)
	_refresh()
	frame(.0)

func pick(choice:int)->void:
	if not active or not choosing() or choice not in [0,1]:return
	if replay:
		if note.first<0:note.first=scene
		note["outfit" if scene==0 else "car"]=choice
	else:
		if not Note.pick(g.sim,scene,choice):
			end_text="没能把选择记进手帐，先看看原来的存档吧。"
			resume=[]
			leave(false)
			return
		note=Note.load_note(g.sim)
	_turn(scene,line+1)

func advance_dialogue()->void:
	if not active or _subtitle.finish() or choosing():return
	if age<g.tale.TURN_GUARD:return
	next()

func _caption_input(e:InputEvent)->void:
	# 纸签本身也能翻句，但点击台词不会替玩家选衣服或车厢。
	if e is InputEventScreenDrag or e is InputEventMouseMotion:
		if _caption_down.distance_to(e.position)>18.:_caption_down=Vector2.INF
		return
	if e is InputEventScreenTouch:
		_last_touch=Time.get_ticks_msec()
		if e.canceled or (e.pressed and _touch>=0):
			_caption_down=Vector2.INF
			_touch=-1
			return
		if e.pressed:_touch=e.index
		elif e.index!=_touch:return
	elif e is InputEventMouseButton:
		if e.button_index!=MOUSE_BUTTON_LEFT or _touch>=0:return
		if e.device==InputEvent.DEVICE_ID_EMULATION and Time.get_ticks_msec()-_last_touch<180:return
	else:return
	if e.pressed:
		_caption_down=e.position
		return
	var small_move:=_caption_down.distance_to(e.position)<=(20. if _touch>=0 else 9.)
	_touch=-1
	_caption_down=Vector2.INF
	if small_move and Rect2(Vector2.ZERO,words.size).has_point(e.position):
		advance_dialogue()

func next()->void:
	if not active or choosing():return
	if line+1<rows.size():
		_turn(scene,line+1)
		return
	if scene!=2:
		_turn(2 if note.outfit>=0 and note.car>=0 else 1-scene,0)
		return
	if not replay:
		var added:=Note.collect(g.sim)
		if added>0:end_text="便条贴好啦，收下 %d 枚萝卜币。" % added
		elif Note.load_note(g.sim).kept:end_text="这张便条已经贴好啦。"
		else:
			end_text="钱包放不下这 %d 枚萝卜币，花掉一些再回来领吧。"%Note.REWARD \
					if not g.sim.days.Purse.can_credit(g.sim.bag.money,Note.REWARD) else "便条没有贴好，先把这一页留着吧。"
			leave()
			return
	else:end_text="小火车到站啦。"
	resume=[]
	leave(false)

func _skip_target()->int:
	return 4 if scene!=2 and _choice()<0 else rows.size()-1

func _begin_skip()->void:
	_skip_down=Time.get_ticks_msec()
	_skip_page=Vector2i(scene,line)

# 用按钮按下到松开的时长确认跨句跳读。目标已经是下一句时无需长按。
func _release_skip()->void:
	var down:=_skip_down
	_skip_down=-1
	if down<0 or _skip_page!=Vector2i(scene,line):return
	if _skip_target()>line+1 and Time.get_ticks_msec()-down<SKIP_HOLD_MS:return
	skip_to_choice()

func skip_to_choice()->void:
	if not active or choosing():return
	_turn(scene,_skip_target())

func leave(remember:=true)->void:
	if not active:return
	if remember:resume=[scene,line,note.duplicate()]
	if not replay:
		if remember:g.sim.done[BOOKMARK]=[scene,line]
		else:g.sim.done.erase(BOOKMARK)
	active=false
	scene=-1
	voice=[]
	g.chatter.silence()
	Talk.quiet(g)
	layer.hide()
	layer.queue_free()
	buttons.clear()
	view.finish()
	g.held.clear()
	g.clear_gesture()
	g.ui.visible=saved_visible
	g._update_view()
	g.ui.rebuild()
	g.ui.render()

func keypress(e:InputEventKey)->void:
	if not active or not e.pressed or e.echo:return
	match e.keycode:
		KEY_ESCAPE:leave()
		KEY_F,KEY_SPACE,KEY_ENTER,KEY_KP_ENTER:advance_dialogue()
		KEY_1,KEY_KP_1:pick(0)
		KEY_2,KEY_KP_2:pick(1)

func frame(dt:float)->void:
	if not active:return
	if _pending_line and words.is_visible_in_tree() and not g.snapping and not g.story_log.opened:
		_pending_line=false
		var title:String=Lines.SIGN[2] if scene==2 else Lines.SIGN[2]+" · "+Lines.SIGN[scene]
		g.sim.remember_line(title,speaker.text,words.text)
		# 快照与回顾停在同一句。重看只留实际出现的对白，不重写第一次赴约的书签。
		if not replay:g.sim.done[BOOKMARK]=[scene,line]
	if g.music.focused:
		age+=dt
		elapsed+=dt
		_subtitle.tick(dt)
	view.paint(self,dt)
	Talk.paint(g)

func _mount()->void:
	var ui=g.ui
	layer=CanvasLayer.new()
	layer.layer=19
	g.add_child(layer)
	root=Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_STOP
	heading=PanelContainer.new()
	root.add_child(heading)
	heading.add_theme_stylebox_override("panel",ui.style("244941f5",16))
	banner=ui.label(heading,"",18,"fff4df")
	actions=ui.bar(root)
	actions.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	actions.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	actions.offset_top=15
	_skip_down=-1
	skip=ui.button(actions,"长按跳到选择",_release_skip)
	skip.button_down.connect(_begin_skip)
	ui.button(actions,"回手帐" if ui.phone else "回手帐    Esc",leave,true)
	card=PanelContainer.new()
	root.add_child(card)
	card.add_theme_stylebox_override("panel",ui.style("fff4dffd",21))
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	card.grow_vertical=Control.GROW_DIRECTION_BEGIN
	card.offset_bottom=-25.
	var column:=VBoxContainer.new()
	card.add_child(column)
	column.add_theme_constant_override("separation",6)
	speaker=ui.label(column,"",17,"a43c39")
	speaker.add_theme_font_override("font",ui.bold)
	words=ui.label(column,"",22,"593527")
	words.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	words.mouse_filter=Control.MOUSE_FILTER_STOP
	words.gui_input.connect(_caption_input)
	controls=ui.bar(column)
	root.resized.connect(_layout)
	_layout()

func _layout()->void:
	if not active:return
	var pad:float=g.ui.touch.pad if g.ui.phone else 20.
	var top:float=maxf(15.,g.ui.touch.safe_top+8.) if g.ui.phone else 15.
	var bottom:float=maxf(25.,g.ui.touch.safe_bottom+10.) if g.ui.phone else 25.
	heading.position=Vector2(pad,top)
	actions.offset_right=-pad
	actions.offset_top=top
	if g.ui.phone:
		for b in actions.get_children()+controls.get_children():
			if b is Button:b.custom_minimum_size.y=68.
	var half:=minf(376.,root.size.x*.5-pad)
	card.offset_left=-half
	card.offset_right=half
	card.offset_top=-bottom
	card.offset_bottom=-bottom

func _refresh()->void:
	var goal:String=["互相挑一套衣服","给小火车挑车厢","看看谁坐在车尾"][scene]
	if choosing():goal="选谁先换好出来" if scene==0 else "选一节车厢"
	elif scene==0 and _choice()>=0:goal="照照镜子，看合不合身"
	elif scene==1 and _choice()>=0:goal="试试小火车能不能跑"
	elif scene==2 and line>=3:goal="带 Yesbi 一起坐小火车"
	banner.text=(Lines.SIGN[scene] if scene<2 else "咔嗒玩具屋")+"   ·   "+goal
	speaker.text=g.sim.HEROES[voice[0]]
	words.text=voice[2]
	_subtitle.show_line(words,words.text,speaker.text,g.ui.motion_off)
	for child in controls.get_children():
		controls.remove_child(child)
		child.queue_free()
	buttons.clear()
	skip.visible=not choosing() and line!=rows.size()-1
	skip.text="跳到选择" if scene<2 and _choice()<0 else "跳到末句"
	if _skip_target()>line+1:skip.text="长按"+skip.text
	if choosing():
		for i in 2:
			var prefix:="" if g.ui.phone else str(1+i)+"    "
			buttons.append(g.ui.button(controls,prefix+Lines.PICKS[scene][i],pick.bind(i),true,18))
	else:
		var title:="下一句" if g.ui.phone else "下一句    F"
		if line==rows.size()-1:
			if scene==2:title="回手帐" if replay else "把便条贴进手帐"
			elif note.outfit>=0 and note.car>=0:title="去看最后一节"
			else:title="再去"+Lines.SIGN[1-scene]
		buttons.append(g.ui.button(controls,title,advance_dialogue,true,18))
	_layout()
