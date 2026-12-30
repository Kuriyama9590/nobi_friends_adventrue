extends RefCounted
## 手机端左下摇杆与右下按住跑步。视图只负责画，按下、拖动、松手和取消都在这里判定。
const VIEW_PATH:="res://snow_street/touch_walk_view.gd"
const DEADZONE:=.12
const MOUSE_SUPPRESS_MS:=145
const RELEASE_EPSILON:=2.
var view:Control
var stick_finger:=-1
var run_finger:=-1
var axis:=Vector2.ZERO
var running:=false
var enabled:=false
var _captured:={}
var _recent_releases:={}
var _mouse_down:=false
var _mouse_captured:=false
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
	if game.story_log.opened or Time.get_ticks_msec()<game.story_log.guard_until:return false
	if game.title.active or game.welcome.active:return false
	if game.yard.active or game.tale.sleigh.active or game.outing.active:return false
	if game.after.echo.active or game.fitting.active or game.eve.active:return false
	if game.arcade.active or game.workshop.active or game.skiing.visible:return false
	if game.north.active!="" or not game.ground_enabled():return false
	if game.sim.pace<=0.:return false
	return true

func _refresh_enabled(game)->void:
	var was_enabled:=enabled
	enabled=_available(game)
	if not enabled:
		if was_enabled and is_instance_valid(game):
			game.contact.cancel_pinch()
			# 保留仍按着的手指，直到抬手。恢复后不能从先前的按下位置继续转镜。
			if game.touch_drag and game.pointing:
				game.contact.cancel(game)
				game.contact.touch_id=-1
				game.pointing=false
				game.orbit_left=false
		_reset()

func frame(game,delta:=0.)->void:
	_refresh_enabled(game)
	running=enabled and run_finger>=0
	_sync(game)

func handle(game,event:InputEvent)->bool:
	if event is InputEventMouse:return _handle_mouse(game,event)
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):return false
	_refresh_enabled(game)
	if not enabled:
		_sync(game)
	if event is InputEventScreenTouch:
		var touch:=event as InputEventScreenTouch
		# 新按下可复用上次缺少释放事件的编号，重新按落点分配。
		var owned:=_captured.erase(touch.index)
		if touch.index==stick_finger:
			stick_finger=-1
			axis=Vector2.ZERO
		if touch.index==run_finger:
			run_finger=-1
			running=false
		if not touch.pressed or touch.canceled:
			if owned:
				var now:=Time.get_ticks_msec()
				# 平台可一直分配新编号，只保留可能紧跟模拟抬起事件的触点。
				for id in _recent_releases.keys():
					if now-_recent_releases[id][0]>=MOUSE_SUPPRESS_MS:_recent_releases.erase(id)
				_recent_releases[touch.index]=[now,touch.position]
				_sync(game)
			return owned
		_recent_releases.erase(touch.index)
		var disk:=_disk_at(game.ui,touch.position) if enabled else ""
		if disk=="":
			if owned:_sync(game)
			return false
		# 缺失抬起事件后，原先转镜的编号可能被摇杆或跑步键复用。
		if game.contact.fingers.erase(touch.index):
			game.finish_consumed_touch(touch.index)
			if game.contact.fingers.is_empty():game.contact.multiple=false
		# 同一圆盘的额外触点只占用事件，原手指松开后也不接管。
		if disk=="stick":
			if stick_finger<0:
				stick_finger=touch.index
				axis=_stick_axis(game,touch.position)
		elif disk=="run":
			if run_finger<0:
				run_finger=touch.index
				running=true
		_captured[touch.index]=true
		_sync(game)
		return true
	var drag:=event as InputEventScreenDrag
	if drag.index==stick_finger:
		axis=_stick_axis(game,drag.position)
		_sync(game)
	return _captured.has(drag.index)

func move_axis()->Vector2:
	if not enabled or stick_finger<0:return Vector2.ZERO
	var amount:=axis.length()
	if amount<=DEADZONE:return Vector2.ZERO
	var strength:=clampf((amount-DEADZONE)/(1.-DEADZONE),0.,1.)
	return axis/maxf(amount,.000001)*strength

func suppresses_mouse(event:InputEvent)->bool:
	if not event is InputEventMouse or event.device!=InputEvent.DEVICE_ID_EMULATION:return false
	if event is InputEventMouseMotion:return _mouse_captured
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return false
	if _mouse_down:return _mouse_captured
	# 新的按下始终重新做命中判断，延迟抬起只认同一位置。
	if event.pressed:return false
	var now:=Time.get_ticks_msec()
	for release in _recent_releases.values():
		if now-release[0]<MOUSE_SUPPRESS_MS and event.position.distance_to(release[1])<=RELEASE_EPSILON:
			return true
	return false

func _handle_mouse(game,event:InputEventMouse)->bool:
	if event.device!=InputEvent.DEVICE_ID_EMULATION:return false
	# 模拟鼠标可先于触屏到达，主触点编号也不固定。独立跟踪左键整次按压。
	if event is InputEventMouseMotion:return _mouse_captured
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return false
	if event.pressed and not event.canceled:
		_mouse_down=true
		_mouse_captured=_available(game) and _disk_at(game.ui,event.position)!=""
		return _mouse_captured
	var owned:=suppresses_mouse(event)
	_mouse_down=false
	_mouse_captured=false
	return owned

func cancel(game=null)->void:
	_captured.clear()
	_recent_releases.clear()
	_mouse_down=false
	_mouse_captured=false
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

func _disk_at(ui:Node,at:Vector2)->String:
	var stick:=_inside(view.stick_center,view.stick_radius,at)
	if not stick and not _inside(view.run_center,view.run_radius,at):return ""
	if _hits_ui(ui,at):return ""
	return "stick" if stick else "run"

func _hits_ui(ui:Node,at:Vector2)->bool:
	for node in ui.find_children("*","BaseButton",true,false):
		var button:=node as BaseButton
		if not button.is_visible_in_tree() or button.disabled or button.mouse_filter==Control.MOUSE_FILTER_IGNORE:continue
		var local:=button.get_global_transform_with_canvas().affine_inverse()*at
		if not Rect2(Vector2.ZERO,button.size).has_point(local):continue
		if button.has_method("_has_point") and not button.call("_has_point",local):continue
		return true
	return false
