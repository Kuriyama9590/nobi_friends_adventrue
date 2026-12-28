extends RefCounted
## 手机端左下摇杆与右下按住跑步。视图只负责画，按下、拖动、松手和取消都在这里判定。
const VIEW_PATH:="res://snow_street/touch_walk_view.gd"
const DEADZONE:=.12
const MOUSE_SUPPRESS_MS:=145
var view:Control
var stick_finger:=-1
var run_finger:=-1
var axis:=Vector2.ZERO
var running:=false
var enabled:=false
var last_touch_ms:=-1000000
var _installed:=false

func install(game)->void:
	if _installed or not is_instance_valid(game) or not game.ui.phone:return
	var source:Script=load(VIEW_PATH)
	if source==null:return
	var made=source.new()
	if not made is Control:return
	view=made
	view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	game.ui.add_child(view)
	if view.has_method("setup"):view.setup(game.ui)
	_installed=true
	frame(game,0.)

func _available(game)->bool:
	if not _installed or not is_instance_valid(view) or not is_instance_valid(game):return false
	var ui=game.ui
	if not is_instance_valid(ui) or not ui.phone or not ui.visible:return false
	if ui.page!="" or ui.expanded:return false
	if game.confirming_save() or game.album_viewing() or game.snapping or game.stop_motion:return false
	if game.story_log.opened or game.title.active or game.welcome.active:return false
	if game.yard.active or game.tale.sleigh.active or game.outing.active:return false
	if game.after.echo.active or game.fitting.active or game.eve.active:return false
	if game.arcade.active or game.workshop.active or game.skiing.visible:return false
	if game.north.active!="" or not game.ground_enabled():return false
	if game.sim.pace<=0.:return false
	return true

func frame(game,delta:=0.)->void:
	enabled=_available(game)
	if not enabled:
		_reset()
	running=enabled and run_finger>=0
	_sync(game)

func handle(game,event:InputEvent)->bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):return false
	enabled=_available(game)
	if not enabled:
		_reset()
		_sync(game)
		return false
	if event is InputEventScreenTouch:
		var touch:=event as InputEventScreenTouch
		if not touch.pressed or touch.canceled:
			var owned:=false
			if touch.index==stick_finger:
				stick_finger=-1
				axis=Vector2.ZERO
				owned=true
			if touch.index==run_finger:
				run_finger=-1
				owned=true
			if owned:
				last_touch_ms=Time.get_ticks_msec()
				running=run_finger>=0
				_sync(game)
			return owned
		if touch.index==stick_finger or touch.index==run_finger:return true
		if _hits_ui(game.ui,touch.position):return false
		if stick_finger<0 and _inside(view.stick_center,view.stick_radius,touch.position):
			stick_finger=touch.index
			axis=_stick_axis(game,touch.position)
			last_touch_ms=Time.get_ticks_msec()
			_sync(game)
			return true
		if run_finger<0 and _inside(view.run_center,view.run_radius,touch.position):
			run_finger=touch.index
			running=true
			last_touch_ms=Time.get_ticks_msec()
			_sync(game)
			return true
		return false
	var drag:=event as InputEventScreenDrag
	if drag.index==stick_finger:
		axis=_stick_axis(game,drag.position)
		last_touch_ms=Time.get_ticks_msec()
		_sync(game)
		return true
	if drag.index==run_finger:
		last_touch_ms=Time.get_ticks_msec()
		return true
	return false

func move_axis()->Vector2:
	if not enabled or stick_finger<0:return Vector2.ZERO
	var amount:=axis.length()
	if amount<=DEADZONE:return Vector2.ZERO
	var strength:=clampf((amount-DEADZONE)/(1.-DEADZONE),0.,1.)
	return axis/maxf(amount,.000001)*strength

func suppresses_mouse(event:InputEvent)->bool:
	if not event is InputEventMouse or event.device!=InputEvent.DEVICE_ID_EMULATION:return false
	return stick_finger>=0 or run_finger>=0 or Time.get_ticks_msec()-last_touch_ms<MOUSE_SUPPRESS_MS

func cancel(game=null)->void:
	_reset()
	enabled=false
	_sync(game)

func sync_view(game)->void:
	_sync(game)

func _reset()->void:
	stick_finger=-1
	run_finger=-1
	axis=Vector2.ZERO
	running=false

func _sync(game)->void:
	if not _installed or not is_instance_valid(view) or not view.has_method("refresh") or not is_instance_valid(game):return
	view.refresh(game.ui,axis,running,enabled)

func _stick_axis(game,at:Vector2)->Vector2:
	var radius:float=view.stick_radius
	if radius<=0.:return Vector2.ZERO
	var delta:Vector2=at-view.stick_center
	if delta.length()>radius:delta=delta.normalized()*radius
	return delta/radius

func _inside(center:Vector2,radius:float,at:Vector2)->bool:
	return radius>0. and at.distance_to(center)<=radius

func _hits_ui(ui:Node,at:Vector2)->bool:
	for node in ui.find_children("*","BaseButton",true,false):
		var button:=node as BaseButton
		if not button.is_visible_in_tree() or button.disabled or button.mouse_filter==Control.MOUSE_FILTER_IGNORE:continue
		var box:Rect2=button.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,button.size)
		if box.has_point(at):return true
	return false
