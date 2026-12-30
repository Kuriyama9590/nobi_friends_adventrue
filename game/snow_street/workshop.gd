extends CanvasLayer
## 点单页上方的临时试做台。原页和未结算的订单保持原位。
const Round=preload("res://snow_street/craft_round.gd")
const Ink=preload("res://snow_street/craft_art.gd")
const Menu=preload("res://snow_street/menu_art.gd")
const FACES=preload("res://snow_street/badges.res")
const STAGE:=Vector2(1280,800)
const ART_ORIGIN:=Vector2(82,188)
const NONE:=-100
const MOUSE:=-1
const KEYBOARD:=-2
const TEXT:=Color("533529")
const SOFT:=Color("815b43")
const PAPER:=Color("fff5dd")
const HONEY:=Color("edbd76")
var active:=false
var page:=Control.new()
var curtain:=ColorRect.new()
var art:=Control.new()
var round_data:=Round.new()
var game
var order_owner:=[]
var sequence:={}
var elapsed:=0.
var redraw_at:=0.
var fx:=0.
var choice:=""
var hover:=""
var hint:=""
var pointer:=NONE
var pressed:=""
var tone:Color
var silent:=false
var clock:=0.
var pulse:=0.
var buttons:={}
var held_time:=0.
var offer_error:=""
var ready_stamp:=false

func _ready()->void:
	layer=11
	hide()
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.color=Color("231818b5")
	curtain.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(page)
	page.size=STAGE
	page.mouse_filter=Control.MOUSE_FILTER_IGNORE
	page.draw.connect(paint)
	page.add_child(art)
	art.size=Vector2(600,400)
	art.position=ART_ORIGIN
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	art.draw.connect(paint_art)
	get_viewport().size_changed.connect(fit)
	fit()

func fit()->void:
	if not is_inside_tree():return
	var size:=get_viewport().get_visible_rect().size
	var k:=minf(size.x/STAGE.x,size.y/STAGE.y)
	page.scale=Vector2.ONE*k
	page.position=(size-STAGE*k)*.5

func available(shop:String)->bool:
	return Round.STATIONS.has(shop)

func activity(shop:String)->String:
	if not available(shop):return ""
	var station:Array=Round.STATIONS[shop]
	match station[0]:
		"cake":return "装饰"+station[2][0]
		"tea":return "沏茶"
	return station[1]

func valid()->bool:
	if not active or not is_instance_valid(game) or game.arcade.active:return false
	var ui=game.ui
	return ui.shop==round_data.shop and ui.orders.owner==order_owner and ui.orders.current(ui) and game.Shops.interior(game.sim.actor().zone) and game.sim.open(ui.shop)

func open(app,shop:String)->void:
	if active or not available(shop) or app.arcade.active:return
	if not app.Shops.interior(app.sim.actor().zone) or not app.sim.open(shop):return
	if app.ui.shop!=shop or not app.ui.orders.current(app.ui):return
	game=app
	order_owner=app.ui.orders.owner.duplicate()
	game.held.clear()
	game.interrupt_moment()
	game.navigating=false
	var focus:=get_viewport().gui_get_focus_owner()
	if focus:focus.release_focus()
	active=true
	elapsed=0.
	clock=0.
	silent=game.ui.motion_off
	tone=Color(Menu.accent(shop))
	fit()
	new_round(shop)
	show()
	tick(0.)

func new_round(shop:String)->void:
	cancel_press()
	var index:=int(sequence.get(shop,0))
	round_data.begin(shop,index+game.sim.date+game.sim.selected)
	sequence[shop]=index+1
	hover=""
	choice=""
	hint=""
	fx=0.
	pulse=0.
	ready_stamp=false
	layout()
	refresh()

func close()->void:
	cancel_press()
	active=false
	hide()
	order_owner.clear()
	hover=""
	hint=""

func cancel_press()->void:
	pointer=NONE
	pressed=""
	held_time=0.
	if round_data.kind=="tea":round_data.s.pouring=false
	if active:refresh()

func refresh()->void:
	var now:=round_data.ready()
	if now and not ready_stamp:pulse=.36
	ready_stamp=now
	offer_error=""
	if now and active:
		var sheet=game.ui.orders
		offer_error=sheet.payment_issue(game.ui,sheet.with_bundle(round_data.bundle()))
	art.queue_redraw()
	page.queue_redraw()

func tick(dt:float)->void:
	if not active:return
	if not valid():
		var shut:bool=not game.sim.open(round_data.shop)
		close()
		if shut:game.sim.say("店铺已经打烊，试做没有扣款")
		return
	elapsed+=dt
	var enter:=1. if silent else smoothstep(0.,.20,elapsed)
	page.modulate.a=.24+.76*enter
	curtain.color.a=.7*enter
	if pointer!=NONE:held_time+=dt
	if round_data.kind=="tea" and round_data.s.pouring:
		round_data.pour(minf(.12,dt)*.318)
		refresh()
	if silent:return
	clock+=dt
	var animating:=fx>0. or pulse>0.
	fx=maxf(fx-dt,0.)
	pulse=maxf(pulse-dt,0.)
	# 试做插画用独立画布。没在交互时以 18 帧刷新细微摆动。
	if clock>=redraw_at:
		redraw_at=clock+1./18.
		art.queue_redraw()
		if fx>0. or pulse>0. or elapsed<.3:page.queue_redraw()
	if animating:page.queue_redraw()

func layout()->void:
	buttons={"back":Rect2(966,84,202,72),"again":Rect2(104,621,178,79),
		"order":Rect2(744,611,422,92)}
	if round_data.kind=="tea":
		buttons["pour"]=Rect2(745,282,421,99)
		buttons["less"]=Rect2(745,405,203,82)
		buttons["more"]=Rect2(963,405,203,82)
	else:
		for j in 3:buttons["item%d"%j]=Rect2(743,265+j*86,424,76)
		buttons["undo"]=Rect2(304,621,174,79)
		if round_data.kind=="cake":
			for i in 5:buttons["spot%d"%i]=Rect2(ART_ORIGIN+round_data.s.spots[i]-Vector2(48,44),Vector2(96,88))

func hit(pos:Vector2)->String:
	var p:Vector2=page.get_global_transform().affine_inverse()*pos
	for key in buttons:
		if buttons[key].has_point(p):return key
	return ""

func begin_press(id:int,key:String)->void:
	if pointer!=NONE or key.is_empty():return
	pointer=id
	held_time=0.
	pressed=key
	if key=="pour":round_data.s.pouring=true
	hint=""
	refresh()

func release(id:int,key:String,cancel:=false)->void:
	if pointer!=id:return
	var picked:=pressed
	var held:=held_time
	cancel_press()
	if cancel or picked!=key:return
	if key=="pour":
		# 点击时也能添一小勺，不需连续按压。
		if held<.105:round_data.pour(.05-held*.318)
		refresh()
		return
	act(key)

func act(key:String)->void:
	if not valid():
		close()
		return
	var r:=round_data
	choice=key
	hint=""
	fx=.19 if not silent else 0.
	match key:
		"back":close()
		"again":new_round(r.shop)
		"undo":r.undo()
		"more":r.pour(.05)
		"less":r.pour(-.05)
		"order":
			if r.ready():
				if game.ui.orders.add_bundle(game.ui,r.bundle()):
					var buyer:String=game.sim.HEROES[order_owner[0]]
					close()
					game.sim.say("已加入 "+buyer+" 的点单笺，确认下单后取货时付款")
					return
				hint=game.ui.orders.payment_issue(game.ui,game.ui.orders.with_bundle(r.bundle()))
			else:hint=r.tip()
		_:
			if key.begins_with("item"):
				var index:=key.right(1).to_int()
				if r.kind=="cake":r.pick=index
				elif r.kind=="scale":r.add(index)
			elif key.begins_with("spot"):r.top(key.right(1).to_int())
	if active:refresh()

func command(e:InputEvent)->void:
	if not valid():
		close()
		return
	if e is InputEventKey:
		if e.echo:return
		if e.keycode==KEY_SPACE and round_data.kind=="tea":
			if e.pressed:begin_press(KEYBOARD,"pour")
			else:release(KEYBOARD,"pour")
			return
		if not e.pressed:return
		if e.keycode in [KEY_ESCAPE,KEY_BACK]:
			close()
			return
		if pointer!=NONE:return
		match e.keycode:
			KEY_ENTER,KEY_KP_ENTER:act("order")
			KEY_BACKSPACE,KEY_Z:act("less" if round_data.kind=="tea" else "undo")
			KEY_R:act("again")
			KEY_1,KEY_2,KEY_3:act("item%d"%(e.keycode-KEY_1))
			KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN:
				var by:=-1 if e.keycode in [KEY_LEFT,KEY_DOWN] else 1
				if round_data.kind=="cake":
					round_data.s.cursor=posmod(round_data.s.cursor+by,5)
					refresh()
				elif round_data.kind=="tea":act("more" if by>0 else "less")
			KEY_SPACE:if round_data.kind=="cake":act("spot%d"%round_data.s.cursor)
	elif e is InputEventScreenTouch:
		if e.canceled or game.contact.multiple:
			cancel_press()
		elif e.pressed:begin_press(e.index,hit(e.position))
		else:release(e.index,hit(e.position))
	elif e is InputEventScreenDrag:
		if e.index==pointer and hit(e.position)!=pressed:cancel_press()
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:close()
		elif e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed:begin_press(MOUSE,hit(e.position))
			else:release(MOUSE,hit(e.position),e.canceled)
	elif e is InputEventMouseMotion:
		var next:=hit(e.position)
		if pointer==MOUSE and next!=pressed:cancel_press()
		if hover!=next:
			hover=next
			page.queue_redraw()

func paint_art()->void:
	if not active:return
	Ink.paint(art,round_data.kind,round_data.s,0. if silent else clock)
	if round_data.kind!="cake":return
	# 席卡和配料点一一对应。落下正确的点缀时，伙伴探头表示喜欢。
	var points:=[Vector2(211,43),Vector2(537,99),Vector2(479,302),Vector2(130,303),Vector2(63,98)]
	for i in 5:
		var at:Vector2=points[i]
		var target:Vector2=round_data.s.spots[i]
		var wants:int=round_data.wants[i]
		var topping:int=round_data.s.toppings[i]
		var correct:=topping>=0 and (wants<0 or wants==topping)
		if correct and choice=="spot%d"%i:at.y-=sin(fx*PI/.19)*7.
		var color:=Color("42715b") if correct else (Color("ad3c47") if topping>=0 else tone)
		var size:=33. if round_data.s.cursor==i else 28.
		art.draw_line(at,target+(at-target).normalized()*32.,Color(color,.77),2.,true)
		art.draw_circle(at,size+2.,color,true,-1,true)
		art.draw_circle(at,size,PAPER,true,-1,true)
		art.draw_texture_rect_region(FACES,Rect2(at-Vector2.ONE*size,Vector2.ONE*size*2.),Rect2(i*192,0,192,192))
		if correct:
			var check:=at+Vector2(21,20)
			art.draw_circle(check,12.,color,true,-1,true)
			art.draw_polyline(PackedVector2Array([check+Vector2(-6,0),check+Vector2(-1,5),check+Vector2(7,-5)]),PAPER,3.,true)
		elif wants>=0:
			var badge:=at+Vector2(22,19)
			art.draw_circle(badge,14.,PAPER,true,-1,true)
			art.draw_circle(badge,11.,Color(["bf3747","514782","568746"][wants]),true,-1,true)
			art.draw_circle(badge+Vector2(-3,-4),2.5,Color.WHITE)

func tile(rect:Rect2,color:Color,radius:=9,edge:=Color.TRANSPARENT,width:=0)->void:
	var style:=StyleBoxFlat.new()
	style.set_corner_radius_all(radius)
	style.bg_color=color
	style.border_color=edge
	style.set_border_width_all(width)
	page.draw_style_box(style,rect)

func line(text:String,x:float,y:float,w:float,size:int,color:Color,bold:=false,center:=true)->void:
	var font:Font=game.ui.bold if bold else game.ui.regular
	while size>16 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>w:size-=1
	page.draw_string(font,Vector2(x,y),text,HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT,w,size,color)

func button(key:String,title:String,primary:=false,ok:=true,font_size:=26)->void:
	var area:Rect2=buttons[key]
	var down:=pressed==key
	var selected:=primary or down
	var fill:=tone if selected else Color("f6e4c5")
	var ink:=PAPER if selected else TEXT
	if not ok:
		fill=Color("e8d9bf")
		ink=Color("826951")
	elif hover==key and not down:fill=fill.lightened(.1) if selected else Color("ffedcb")
	if down:area.position.y+=3.
	elif ok:
		if choice==key and fx>0.:area.position.y-=sin(fx*PI/.19)*3.
		tile(Rect2(area.position+Vector2(0,4),area.size),tone.darkened(.24) if selected else Color("c59f6d"),10)
	tile(area,fill,10,Color(tone,.38) if ok else Color("d0b792"),1)
	line(title,area.position.x+11,area.get_center().y+font_size*.33,area.size.x-22,font_size,ink,true)

func paint()->void:
	if not active:return
	var r:=round_data
	var box:=Rect2(54,51,1172,694)
	tile(Rect2(box.position+Vector2(2,15),box.size),Color("250f116e"),22)
	tile(box.grow(6),tone.darkened(.18),24)
	tile(box,Color("f9ebcd"),17,Color("cb955c"),3)
	tile(box.grow(-11),Color("fff4df"),10,Color("debb87"),2)
	for j in 18:
		var y:=194+j*22
		page.draw_line(Vector2(736,y),Vector2(1180,y),Color("ce9f6825"),1.)
	page.draw_line(Vector2(702,184),Vector2(702,708),Color("d4a668"),2.)
	page.draw_line(Vector2(707,184),Vector2(707,708),Color("f0d5a5"),2.)
	tile(Rect2(94,82,197,80),tone,5)
	tile(Rect2(100,88,185,68),Color.TRANSPARENT,3,Color(HONEY,.9),2)
	line(r.shop,103,133,179,30,PAPER,true)
	page.draw_string(game.ui.display_font,Vector2(321,137),r.title,HORIZONTAL_ALIGNMENT_LEFT,452,46,tone)
	for i in 62:page.draw_line(Vector2(95+17*i,176),Vector2(105+17*i,176),Color("bc9158"),1.5)
	button("back","返回点单")
	button("again","换一道")
	if r.kind!="tea":button("undo","撤回一步",false,not r.moves.is_empty(),24)
	var status:=r.progress_text()
	line(status,724,238,459,31,tone,true)
	if r.kind=="tea":
		button("pour","正在注水  ·  松手停" if r.s.pouring else "按住注水",true,true,30)
		button("less","舀出一勺",false,r.s.amount>.0,25)
		button("more","添一小勺",false,r.s.amount<1.,25)
	else:
		for i in 3:
			var key:="item%d"%i
			var pos:Vector2=buttons[key].get_center()
			if r.kind=="scale":
				var item:String=r.s.items[i]
				button(key,"%s    %d 克     × %d"%[item,r.weights[i],r.s.counts[i]],false,r.filled()<6,25)
				page.draw_texture_rect(Menu.image(item),Rect2(pos.x-197,pos.y-28,56,56),false)
			else:
				button(key,Round.TOPPINGS[i]+"    × "+str(r.s.toppings.count(i)),i==r.pick)
				var swatch:=Color(["bf3747","514782","568746"][i])
				page.draw_circle(pos+Vector2(-152,0),19.,PAPER)
				page.draw_circle(pos+Vector2(-152,0),15.5,swatch)
				page.draw_circle(pos+Vector2(-157,-6),4.,Color("fff5ddbc"))
	var tip:=hint if not hint.is_empty() else r.tip()
	if not offer_error.is_empty():tip=offer_error+"，可返回点单调整"
	line(tip,729,563,456,23,SOFT if offer_error.is_empty() else Color("ae332b"))
	var go:=r.ready() and offer_error.is_empty()
	if pulse>0. and not silent and go:
		tile(buttons.order.grow(6.+(.36-pulse)*15.),Color(tone,.35*pulse/.36),14)
	button("order","加入点单  %d 枚萝卜币"%r.addition() if r.ready() else "试做好再加入点单",true,go,28)
	line(game.sim.HEROES[order_owner[0]]+" 取货时付款",478,670,217,24,SOFT)
	if not game.ui.phone:
		var keys:={"cake":"1–3 选配料     ← → 选位置     空格装饰","scale":"1–3 放食材     Z 撤回     回车加入点单","tea":"按住空格注水     ← → 逐勺调节"}
		line(keys[r.kind],104,607,563,19,SOFT)
	elif r.kind=="cake":line("选好配料，再点蛋糕上的位置",100,606,557,22,SOFT)
