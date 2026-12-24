extends CanvasLayer
## 关灯后只推进这卷短片。主故事、重看、读档复位各有出口。
const View=preload("res://snow_street/sleigh_view.gd")
const LENGTH:=View.Flight.END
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
	b.add_theme_font_size_override("font_size",20 if game.ui.phone else 16)
	for state in ["normal","hover","pressed","disabled","hover_pressed"]:
		var style:=StyleBoxFlat.new()
		style.bg_color=Color("17233b",.47 if state=="normal" else .74)
		style.set_corner_radius_all(18)
		style.set_content_margin_all(9.)
		style.content_margin_left=17.
		style.content_margin_right=17.
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_"+("" if state=="normal" else state+"_")+"color",Color("ffefd6"))
	b.pressed.connect(call)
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
	skip=button("跳到天亮",forward)
	hold=button("暂停",freeze)
	leave=button("回小屋",back)
	ribbon.resized.connect(layout)
	layout()

func layout()->void:
	var gap:=13.
	for b in [leave,hold,skip]:
		b.reset_size()
		b.size.y=maxf(b.size.y,49. if game.ui.phone else 37.)
	skip.position=Vector2(ribbon.size.x-skip.size.x-gap,gap)
	hold.position=Vector2(skip.position.x-hold.size.x-gap*.6,gap)
	leave.position=Vector2(gap,gap)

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
	skip.text="看完了" if again else "跳到天亮"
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
	ribbon.modulate.a=1. if paused else (.85 if soft else .46+.4*(1.-smoothstep(1.,3.,guard)))
	for b in [leave,hold,skip]:
		if b.is_hovered():ribbon.modulate.a=1.

func step(dt:float)->void:
	if not active or paused:return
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
	paused=not paused
	hold.text="继续" if paused else "暂停"
	bells.freeze(paused)
	layout()
	draw_moment()

func forward()->void:
	if active and guard>.58:finish(true)

func back()->void:
	if active:finish(false)

func keypress(e:InputEventKey)->void:
	if not active or not e.pressed or e.echo:return
	if e.ctrl_pressed:
		if e.keycode==KEY_S and not replay:game.save_game()
		return
	match e.keycode:
		KEY_ENTER,KEY_KP_ENTER,KEY_F,KEY_1:
			if paused:freeze()
			else:forward()
		KEY_SPACE:freeze()
		KEY_ESCAPE:back()

func stop()->void:
	if not active:return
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
