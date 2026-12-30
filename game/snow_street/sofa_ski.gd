extends CanvasLayer
## 电视小游戏独占输入。退出不挪动客厅中的角色或镜头。
const Faces=preload("res://snow_street/badges.res")
const Run=preload("res://snow_street/sofa_ski_run.gd")
const Preview=preload("res://snow_street/ski_preview.gd")
const HOME:=Rect2(38,26,182,78)
const PAUSE:=Rect2(1070,26,168,78)
const GO:=Rect2(445,605,390,97)
const CARDS:=[Rect2(265,252,350,252),Rect2(665,252,350,252)]
var run:=Run.new()
var board:=Control.new()
var stage:="choose"
var hero:=1
var finger:=-1
var game
var mask:int
var font:Font
var scale_ui:=1.
var margin:=Vector2.ZERO
var styles:Dictionary={}
var preview:Preview
var hud_hidden:=false

func _init()->void:
	hide()
	layer=95
	add_child(board)
	board.mouse_filter=Control.MOUSE_FILTER_IGNORE
	board.draw.connect(_paint)

func open(app)->void:
	game=app
	game.interrupt_moment()
	game.held.clear()
	game.clear_gesture()
	game.pointing=false
	game.navigating=false
	game.ui.show_page("")
	game.ui.hide()
	mask=game.camera.cull_mask
	game.camera.cull_mask=0
	font=game.ui.bold
	stage="choose"
	finger=-1
	run.reset()
	show()
	_layout()
	board.queue_redraw()

func _layout()->void:
	var size:=get_viewport().get_visible_rect().size
	scale_ui=minf(size.x/1280.,size.y/800.)
	margin=(size-Vector2(1280,800)*scale_ui)*.5
	board.position=margin
	board.scale=Vector2.ONE*scale_ui
	board.size=Vector2(1280,800)

func leave()->void:
	hide()
	hud_hidden=false
	if preview:
		preview.queue_free()
		preview=null
	finger=-1
	game.camera.cull_mask=mask
	game.ui.show()
	game.clear_gesture()
	game.held.clear()
	game.ui.render()

func freeze()->void:
	if stage=="running":
		stage="pause"
		run.release()
		finger=-1
		board.queue_redraw()

func back()->void:
	if stage=="running":freeze()
	else:leave()

func advance(dt:float)->void:
	_layout()
	if stage=="running":
		var step:=minf(dt,.1)
		run.step(step,finger!=-1)
		preview.sample(run,step,game.ui.motion_off)
		if run.state!="playing":
			stage=run.state
			finger=-1
	board.queue_redraw()

func _go()->void:
	if stage!="pause":
		run.reset()
		if not preview:
			preview=Preview.new()
			add_child(preview)
			preview.setup(hero)
		preview.restart(run)
	stage="running"
	finger=-1
	board.queue_redraw()

func command(e:InputEvent)->void:
	var id:=-2
	var down:=false
	var p:=Vector2.ZERO
	if e is InputEventKey or e is InputEventJoypadButton:
		var key:=0
		if e is InputEventKey:
			if e.echo:return
			key=e.keycode
		else:
			key={JOY_BUTTON_A:KEY_SPACE,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_START:KEY_P,JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT}.get(e.button_index,0)
		if e.pressed:
			if key==KEY_ESCAPE:
				back()
				return
			if key==KEY_P:
				if stage=="pause":_go()
				else:freeze()
				return
			if key in [KEY_LEFT,KEY_RIGHT] and stage=="choose":
				hero=0 if key==KEY_LEFT else 1
				return
		if not key in [KEY_ENTER,KEY_SPACE,KEY_UP]:return
		id=-3
		p=GO.get_center()
		down=e.pressed
	elif e is InputEventScreenTouch:
		id=e.index
		down=e.pressed and not e.canceled
		p=(e.position-margin)/scale_ui
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.device!=InputEvent.DEVICE_ID_EMULATION:
		down=e.pressed
		p=(e.position-margin)/scale_ui
	else:return
	if not down:
		if id==finger:
			run.release()
			finger=-1
		return
	if HOME.has_point(p):
		leave()
		return
	if PAUSE.has_point(p) and stage=="running":
		freeze()
		return
	if stage=="running":
		if finger==-1:
			finger=id
			if run.press():preview.sample(run,0.,game.ui.motion_off)
	elif GO.has_point(p):_go()
	elif stage=="choose":
		for i in 2:
			if CARDS[i].has_point(p):hero=i

func _text(s:String,x:float,y:float,px:int,color:=Color.WHITE)->void:
	board.draw_string(font,Vector2(x-font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _pill(rect:Rect2,color:Color,s:="",px:=28)->void:
	if not styles.has(color):
		var style:=StyleBoxFlat.new()
		style.bg_color=color
		style.set_corner_radius_all(24)
		styles[color]=style
	board.draw_style_box(styles[color],rect)
	if s!="":_text(s,rect.get_center().x,rect.get_center().y+px*.34,px)

func _face(id:int,p:Vector2,w:float)->void:
	board.draw_texture_rect_region(Faces,Rect2(p-Vector2.ONE*w*.5,Vector2.ONE*w),Rect2(id*192,0,192,192))

func _peak(x:float,y:float,w:float,h:float,color:Color)->void:
	board.draw_colored_polygon(PackedVector2Array([Vector2(x-w,y),Vector2(x,y-h),Vector2(x+w,y)]),color)

func _ground(x:float)->float:
	var dx:=(x-306.)/20.
	return 497.+dx*2.4+15.*(run._snow_height(run.distance+dx)-run._snow_height(run.distance)-dx*.16)

func _paint()->void:
	var ink:=Color("14334d")
	var gold:=Color("ffd88f")
	var berry:=Color("c4484b") if hero==1 else Color("238066")
	var pad:=ceili(margin.x/(scale_ui*20.))+1
	var left:=-20.*pad
	var right:=1280.-left
	board.draw_rect(Rect2(left,-800,right-left,2400),Color("234e75"))
	board.draw_circle(Vector2(946,185),58,gold)
	for i in 87:
		board.draw_circle(Vector2(left+fposmod(i*321.4-run.distance*.48,right-left),fposmod(i*157.1,393)),1.4+i%3*.58,Color("cfedfa"))
	for i in range(floori(left/281.)-1,ceili(right/281.)+2):
		var x:=i*281.-fposmod(run.distance*1.7,281.)
		var h:=215.+65.*sin((i+floorf(run.distance*1.7/281.))*2.1)
		_peak(x,550,320,h+96,Color("49799b"))
		_peak(x,550-h*.62,118,96.+.38*h,Color("b5dbea"))
	for i in range(floori(left/104.)-1,ceili(right/104.)+2):
		var x:=i*104.-fposmod(run.distance*6.,104.)
		var y:=_ground(x)+12
		_peak(x,y,68,173,Color("1d5561"))
		_peak(x,y-63,51,122,Color("a6dbde"))
	var snow:=PackedVector2Array([Vector2(left,1600)])
	for i in range(-pad,65+pad):snow.append(Vector2(i*20,_ground(i*20)))
	snow.append(Vector2(right,1600))
	board.draw_colored_polygon(snow,Color("e0f3fa"))
	if stage=="choose":
		_pill(Rect2(178,86,924,654),Color("112f49ef"))
		_text("雪夜下山",640,173,53,gold)
		_text("选一位朋友，赶在雪浪前滑完 900 米",640,221,25)
		for i in 2:
			_pill(CARDS[i],berry if i==hero else Color("35546d"))
			_face(i,CARDS[i].get_center()-Vector2(0,28),143)
			var check:="   √" if OS.has_feature("web") else "   ✓"
			_text(["Nobi","Bobo"][i]+(check if i==hero else ""),CARDS[i].get_center().x,477,34)
		_text("点一下起跳，按住空翻，松手回正。看见红旗就准备跳！",640,566,25)
		_pill(GO,berry,"出发  ›",33)
	else:
		for hazard in run.obstacles:
			var x:float=306.+(hazard.x-run.distance)*20.
			if x<left-70 or x>right+100:continue
			var y:=_ground(x)
			board.draw_line(Vector2(x-22,y),Vector2(x-22,y-103),ink,5.)
			board.draw_colored_polygon(PackedVector2Array([Vector2(x-22,y-103),Vector2(x-67,y-86),Vector2(x-22,y-71)]),Color("ee5756"))
			if hazard.kind=="log":
				_pill(Rect2(x-31,y-31,72,35),Color("99503a"))
				board.draw_circle(Vector2(x+23,y-14),12,Color("efb570"))
			else:_peak(x,y+3,29,45,Color("526582"))
		for i in 8:board.draw_circle(Vector2(run.danger*240.-i*24,465.-i*23),63.+i*9.,Color("f8ffff"))
		if preview:preview.paint(board,berry)
		if hud_hidden:return
		_pill(Rect2(256,26,775,78),ink)
		_text("%d / 900 米    ·    空翻 %d    ·    雪浪 %d%%"%[mini(900,int(run.distance)),run.flips,roundi(run.danger*100)],643,76,29,gold)
		if stage=="running":
			_pill(PAUSE,ink,"暂停")
			_text("碰到了！" if run.hit>0 else "轻触起跳     ·     长按空翻",640,735,32,ink)
		else:
			_pill(Rect2(348,209,584,312),ink)
			_text({"pause":"歇一会儿","won":"到家啦！","lost":"被雪浪追上了"}[stage],640,337,48,gold)
			_text("%d 米    ·    %d 次空翻"%[mini(900,int(run.distance)),run.flips],640,420,29)
			_pill(GO,berry,"继续滑" if stage=="pause" else "再来一次",32)
	_pill(HOME,ink,"回客厅")
