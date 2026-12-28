extends CanvasLayer
## 关灯后只推进这卷短片。主故事、重看、读档复位各有出口。
const View=preload("res://snow_street/sleigh_view.gd")
const LENGTH:=View.Flight.END
const HOLD_MS:=650
const IDLE:=-3
const KEYBOARD:=-2
const MOUSE:=-1
var game
var active:=false
var replay:=false
var paused:=false
var elapsed:=0.
var guard:=0.
var sky:View
var bells:=preload("res://snow_street/sleigh_chimes.gd").new()
var skip:Button
var hold:Button
var leave:Button
var ribbon:Control
var shade:ColorRect
var prior_visible:=true
var progress:ColorRect
var _pointer:=IDLE
var _key:=KEY_NONE
var _down_at:=0

func setup(g)->void:
	game=g
	name="QuietDelivery"
	layer=12
	hide()
	g.add_child(self)
	add_child(bells)

func button(title:String,call:Callable)->Button:
	var b:=Button.new()
	b.text=title
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",game.ui.regular)
	b.add_theme_font_size_override("font_size",25 if game.ui.phone else 16)
	for state in ["normal","hover","pressed","disabled","hover_pressed"]:
		var style:=StyleBoxFlat.new()
		style.bg_color=Color("17233b",.88 if state=="normal" else .97)
		style.set_corner_radius_all(18)
		style.set_content_margin_all(9.)
		style.content_margin_left=17.
		style.content_margin_right=17.
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_"+("" if state=="normal" else state+"_")+"color",Color("ffefd6"))
	if call.is_valid():b.pressed.connect(call)
	ribbon.add_child(b)
	return b

func install()->void:
	sky=View.new()
	game.add_child(sky)
	sky.install(game)
	shade=ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	shade.color=Color("0b1228",0.)
	ribbon=Control.new()
	add_child(ribbon)
	ribbon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ribbon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	skip=button("按住跳到天亮",Callable())
	progress=ColorRect.new()
	progress.mouse_filter=Control.MOUSE_FILTER_IGNORE
	progress.color=Color("ffdb87")
	progress.hide()
	skip.add_child(progress)
	hold=button("暂停",freeze)
	leave=button("回小屋",back)
	ribbon.resized.connect(layout)
	layout()

func layout()->void:
	var gap:=16. if game.ui.phone else 13.
	var pad:float=maxf(gap,game.ui.touch.pad) if game.ui.phone else gap
	var top:float=maxf(gap,game.ui.touch.safe_top+8.) if game.ui.phone else gap
	for b in [leave,hold,skip]:
		b.reset_size()
		b.size.y=maxf(b.size.y,72. if game.ui.phone else 42.)
		if game.ui.phone:b.size.x=maxf(102.,b.size.x)
	skip.position=Vector2(ribbon.size.x-skip.size.x-pad,top)
	hold.position=Vector2(skip.position.x-hold.size.x-gap,top)
	leave.position=Vector2(pad,top)
	progress.position=Vector2(15.,skip.size.y-10.)

func watch()->void:
	if active or not game.sim.done.get("tale_melody",false):return
	game.ui.show_page("")
	play(true)

func play(again:=false)->void:
	if active:return
	active=true
	paused=false
	replay=again
	guard=0.
	game.held.clear()
	game.clear_gesture()
	game.pointing=false
	game.navigating=false
	prior_visible=game.ui.visible
	game.ui.hide()
	var last:Variant=game.sim.done.get("tale_flight",0)
	elapsed=0. if again or not last is int else clampf(last*.01,0.,LENGTH-.05)
	if not again:
		game.sim.done.tale_flight=roundi(elapsed*100.)
		game.tale.wait_for="sleigh"
	if not sky:install()
	cancel_hold()
	leave.text="返回" if again else "回小屋"
	hold.text="暂停"
	layout()
	show()
	sky.begin(again)
	draw_moment()

func draw_moment()->void:
	var soft:bool=game.ui.motion_off
	sky.pose(elapsed,soft)
	var a:=1.-smoothstep(0.,.52,elapsed)
	a=maxf(a,smoothstep(LENGTH-.69,LENGTH,elapsed))
	if not soft:
		for cut:float in [3.2,19.7,22.35,View.Flight.HOME]:
			a=maxf(a,.64*(1.-smoothstep(0.,.34,absf(elapsed-cut))))
		# 窗台、烟囱、整队起飞之间只轻轻压暗几个画格，保留雪夜的底色。
		for cut:float in [View.Flight.PARCEL,View.Flight.ROOFTOP]:
			a=maxf(a,.35*(1.-smoothstep(0.,.21,absf(elapsed-cut))))
	shade.color=Color("0b1228",a)
	ribbon.modulate.a=1. if paused or game.ui.phone or _pointer!=IDLE else (.9 if soft else .72+.2*(1.-smoothstep(1.,3.,guard)))
	for b in [leave,hold,skip]:
		if b.is_hovered():ribbon.modulate.a=1.

func step(dt:float)->void:
	if not active:return
	if _pointer!=IDLE:
		var ratio:=clampf((Time.get_ticks_msec()-_down_at)/float(HOLD_MS),0.,1.)
		progress.size=Vector2((skip.size.x-30.)*ratio,4.)
		if ratio>=1.:skip.text="松开结束重看" if replay else "松开跳到天亮"
	if paused:return
	guard+=dt
	var before:=elapsed
	elapsed+=dt
	if elapsed>=LENGTH:
		finish(true)
		return
	if not replay:game.sim.done.tale_flight=roundi(elapsed*100.)
	bells.sound(before,elapsed,game.eve.audio)
	draw_moment()

func freeze()->void:
	if not active:return
	cancel_hold()
	paused=not paused
	hold.text="继续" if paused else "暂停"
	bells.freeze(paused)
	layout()
	draw_moment()

func forward()->void:
	if active and guard>.58:finish(true)

func cancel_hold()->void:
	_pointer=IDLE
	_key=KEY_NONE
	progress.hide()
	skip.text="按住结束重看" if replay else "按住跳到天亮"

func _press(id:int)->void:
	_pointer=id
	_down_at=Time.get_ticks_msec()
	progress.size=Vector2.ZERO
	progress.show()

func _release()->void:
	var ready:=_pointer!=IDLE and Time.get_ticks_msec()-_down_at>=HOLD_MS
	cancel_hold()
	if ready:finish(true)

# 只接管跳过键，暂停、返回仍用普通按钮。按住后移出、第二根手指或系统取消都要重新按。
func skip_input(e:InputEvent)->bool:
	if not active:return false
	if e is InputEventMouse and e.device==InputEvent.DEVICE_ID_EMULATION:return false
	var touch:=e is InputEventScreenTouch or e is InputEventScreenDrag
	if not touch and not e is InputEventMouse:return false
	var id:int=e.index if touch else MOUSE
	var inside:=skip.get_global_rect().has_point(e.position)
	if e is InputEventScreenDrag or e is InputEventMouseMotion:
		if id!=_pointer:return false
		if not inside or (e is InputEventMouseMotion and (e.button_mask&MOUSE_BUTTON_MASK_LEFT)==0):cancel_hold()
		return true
	if e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT:return false
	if e.is_canceled():
		if id==_pointer:cancel_hold()
		return inside
	if e.is_pressed():
		if _pointer!=IDLE:
			cancel_hold()
			return true
		if inside:_press(id)
		return inside
	if id!=_pointer:return false
	if inside:_release()
	else:cancel_hold()
	return true

func back()->void:
	if active:finish(false)

func keypress(e:InputEventKey)->void:
	if not active or e.echo:return
	if not e.pressed:
		if _pointer==KEYBOARD and _key==e.keycode:_release()
		return
	if e.ctrl_pressed:
		if e.keycode==KEY_S and not replay:game.save_game()
		return
	match e.keycode:
		KEY_ENTER,KEY_KP_ENTER,KEY_F,KEY_1:
			if paused:freeze()
			elif _pointer==IDLE:
				_press(KEYBOARD)
				_key=e.keycode
		KEY_SPACE:freeze()
		KEY_ESCAPE,KEY_BACK:back()

func stop()->void:
	if not active:return
	cancel_hold()
	active=false
	sky.stop()
	bells.stop()
	hide()
	game.held.clear()
	game.clear_gesture()
	game.ui.visible=prior_visible
	game.tracked=Vector3.INF
	if not replay:game.last_zone=-1

func finish(done:bool)->void:
	stop()
	if replay:
		game._update_view()
		game.ui.render()
		return
	# 飞行时生活时钟停住了。只结清睡前这一次，留下玩家自己的排队行程。
	for i in game.sim.people.size():
		var person:Dictionary=game.sim.people[i]
		if person.tasks.is_empty() or person.busy!="睡觉":continue
		var task:Dictionary=person.tasks[0]
		if task.kind=="睡觉" and task.get("tale_pose","")=="quilt":game.sim.complete(i)
	if not done:
		game.tale.leave()
		return
	game.sim.done.erase("tale_flight")
	game.sim.done.tale_visit=true
	game.tale.wait_for=""
	game.tale.next()
	game._update_view()
	game.ui.render()
