extends Node
## 只接管菜单命中的按压。仍由 Godot 派发 button_down / pressed / button_up 和滚动。
const SLOP:=10
var closing:=false
var _finger:=-1
var _target:Control
var _start:Vector2
var _cancelled:=false
var _blocked:Dictionary[int,bool]={}
var _blocked_mouse:=false

func bind_button(button:Button,action:Callable)->void:
	button.gui_input.connect(track.bind(button))
	button.pressed.connect(func():
		# 旧页在退场时仍可见，同页重建时旧行也要到帧尾才释放。
		if not closing and button.is_visible_in_tree() and not button.disabled:
			action.call())

func track(event:InputEvent,control:Control)->void:
	if event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION:
		control.accept_event()
		return
	if event is InputEventScreenDrag and event.index==_finger and control==_target and control is Button and not _cancelled:
		# 只修正按钮收到的局部坐标，保留 relative 给滚动框。按下仍要命中原键。
		event.position=event.position.clamp(Vector2.ZERO,control.size-Vector2.ONE)
		return
	if not event is InputEventScreenTouch or not event.pressed or event.canceled:return
	# 从按钮冒泡到滚动框时保留最初命中的按钮。
	if _finger!=-1:return
	_finger=event.index
	_target=control
	_start=control.get_global_transform_with_canvas()*event.position
	_cancelled=false

func transition(leaving:bool)->void:
	closing=leaving
	if _finger!=-1:_cancelled=true

func _notification(what:int)->void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if is_instance_valid(_target) and _target is BaseButton:
			_target.notification(Control.NOTIFICATION_SCROLL_BEGIN)
		# 已交给 GUI 的触点仍需发取消，避免遮罩收到从后台补来的松手。
		if _finger!=-1:_blocked[_finger]=false
		_target=null
		_finger=-1
		_blocked_mouse=false

func _input(event:InputEvent)->void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:_blocked_mouse=closing
			var blocked:=_blocked_mouse
			if not event.pressed:_blocked_mouse=false
			if blocked:
				get_viewport().set_input_as_handled()
				return
		if closing:
			if event.pressed:get_viewport().set_input_as_handled()
			else:event.canceled=true
		return
	if event is InputEventMouseMotion:
		if closing or _blocked_mouse:get_viewport().set_input_as_handled()
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):return
	var id:int=event.index
	var touch:=event as InputEventScreenTouch
	if touch and touch.pressed and not touch.canceled:
		# 新按下可以复用系统未补发抬起的编号。被拦的第二指永不递补。
		_blocked.erase(id)
		if _finger==id:
			_finger=-1
			_target=null
		if closing or _finger!=-1:_blocked[id]=true
	if _blocked.has(id):
		var swallowed:bool=_blocked[id]
		if touch and not touch.pressed:_blocked.erase(id)
		if swallowed or not touch:get_viewport().set_input_as_handled()
		else:touch.canceled=true
		return
	if id!=_finger:
		if closing:
			if touch:touch.canceled=true
			else:get_viewport().set_input_as_handled()
		return
	if not is_instance_valid(_target) or not _target.is_visible_in_tree():
		_cancelled=true
	elif _target is Button:
		var local:Vector2=_target.get_global_transform_with_canvas().affine_inverse()*event.position
		if not Rect2(Vector2.ZERO,_target.size).grow(SLOP).has_point(local):_cancelled=true
	elif _target is ColorRect and event.position.distance_to(_start)>SLOP:
		_cancelled=true
	# 不能吞掉交给过 GUI 的抬起，否则滚动框和场景还会认为手指未松开。
	if touch and not touch.pressed:
		if _cancelled:touch.canceled=true
		_finger=-1
		_target=null
