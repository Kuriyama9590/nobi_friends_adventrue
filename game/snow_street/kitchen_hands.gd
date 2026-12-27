extends "res://snow_street/kitchen_ingredients.gd"
## 现有「一起动手」里的可操作案板。只记录本次备菜手势，确认出锅仍走厨房账本。
const NONE:=-2
const MOUSE:=-1
var _pointer:=NONE
var _start:=Vector2.ZERO
var _previous:=Vector2.ZERO
var _path_length:=0.
var _last_direction:=Vector2.ZERO
var _arc:=0.
var _initial:=0.
var _touch_until:=0
var _state:Dictionary
var _note:Label
var _accepted:Callable
var _sealed:=false

static func available(dish:String)->bool:
	# 这几道菜有专门的手势，其他配方用通用案板。
	return dish in ["胡萝卜浓汤","草莓牛奶","姜饼","手工小饼干"]

func setup(plan:Dictionary,step:int,state:Dictionary,phone:bool,note:Label,accepted:Callable)->void:
	name="KitchenHands"
	recipe=plan.duplicate(true)
	method=plan.method
	finish=plan.finish
	course=step
	_state=state
	_note=note
	_accepted=accepted
	clip_contents=true
	custom_minimum_size.y=238. if phone else 158.
	mouse_filter=Control.MOUSE_FILTER_PASS
	_restore()

func _restore()->void:
	_pointer=NONE
	bits=_state.get("bits",0)
	stirred=_state.get("stirred",0.)
	placed=_state.get("placed",0)
	lifted=_state.get("lifted",false)
	cursor=SOURCE+Vector2(16,-19) if lifted else Vector2.INF
	spoon_angle=_state.get("angle",-PI*.5)
	_explain()
	queue_redraw()

func _draw()->void:
	_canvas()
	_cloth()
	if course==2:_finish_board()
	elif _mix():_mixing()
	else:
		_board()
		if method=="煮汤":_carrot()
		else:_dough_or_fruit()

func _mix()->bool:
	return course==1 and method!="压模"

func _transfer_step()->bool:
	return course==2

func _enough()->bool:
	if course==2:return placed>=(3 if method=="压模" else 1)
	if _mix():return stirred>=.999
	return bits==7

func _explain()->void:
	if not is_instance_valid(_note):return
	var msg:=""
	if course==2:
		if _enough():
			msg="摆好啦！确认后才用料。"
		elif lifted:
			msg="点亮圈，放到右边的小碟里。" if method=="压模" else ("点亮圈，把汤倒进小碗。" if method=="煮汤" else "点亮圈，倒进杯子。")
		elif method=="压模":
			msg="把饼干从烤盘挪到小碟　%d / 3"%placed
		elif method=="煮汤":
			msg="从锅里舀一勺，拖进右边的小碗。"
		else:msg="从左拖到右，倒入草莓牛奶。"
	elif _mix():
		msg=("沿锅边转一圈" if method=="煮汤" else "转一圈打匀")+"，也能点四下　%d / 4"%mini(4,int(stirred*4.))
	else:
		var what:="按一按三个面团" if course==0 else "点一块，压出"+finish
		if method=="煮汤":what="点虚线，或沿虚线切开"
		if method=="搅打":what="点一下，把草莓切开"
		what+="　%d / 3"%((bits&1)+((bits>>1)&1)+((bits>>2)&1))
		msg=what
	_note.text=msg

func _local(p:Vector2)->Vector2:
	return (p-size*.5)/_zoom()+WORK_SIZE*.5

func _hit(p:Vector2)->int:
	for i in 3:
		var v:=p-station(i)
		if method=="煮汤":
			if absf(v.x)<=23. and absf(v.y)<=46.:return i
		elif v.length()<=40.:return i
	return -1

func _down(id:int,p:Vector2)->bool:
	if _pointer!=NONE or _sealed or _enough():return false
	if _transfer_step():
		if p.distance_to(SOURCE)>64. and not (lifted and p.distance_to(DEST)<=64.):return false
		lifted=true
		cursor=p
	elif _mix():
		var delta:=p-MIX_AT
		if delta.length()>67. and not Rect2(262,12,50,112).has_point(p):return false
		_last_direction=delta if delta.length()>=12. and delta.length()<=67. else Vector2.ZERO
		if _last_direction!=Vector2.ZERO:spoon_angle=delta.angle()
		_arc=0.
		_initial=stirred
	else:
		var i:=_hit(p)
		if i<0:return false
		bits|=1<<i
	_pointer=id
	_start=p
	_previous=p
	_path_length=0.
	_explain()
	queue_redraw()
	return true

func _move(p:Vector2)->void:
	_path_length+=p.distance_to(_previous)
	_previous=p
	if _transfer_step():
		cursor=p
	elif _mix():
		var direction:=p-MIX_AT
		if direction.length()>=12. and direction.length()<=79.:
			if _last_direction!=Vector2.ZERO:
				var turn:=_last_direction.angle_to(direction)
				if absf(turn)<PI*.77:_arc+=turn
			_last_direction=direction
			spoon_angle=direction.angle()
			stirred=clampf(_initial+absf(_arc)/TAU,0.,1.)
			if stirred>=.985:stirred=1.
		else:_last_direction=Vector2.ZERO
	else:
		var which:=_hit(p)
		if which>=0:bits|=1<<which
	_explain()
	queue_redraw()

func _release(p:Vector2)->void:
	if not Rect2(Vector2.ZERO,WORK_SIZE).has_point(p):
		_restore()
		return
	_move(p)
	_pointer=NONE
	if _transfer_step():
		if p.distance_to(DEST)<=64.:
			placed+=1
			lifted=false
		elif p.distance_to(SOURCE)<=64. and p.distance_to(_start)<8.:
			lifted=not bool(_state.get("lifted",false))
			cursor=SOURCE+Vector2(16,-19)
		else:lifted=false
	elif _mix() and _path_length<7.:
		stirred=minf(1.,_initial+.25)
		spoon_angle=-PI*.5+stirred*TAU
	_state.merge({"bits":bits,"stirred":stirred,"angle":spoon_angle,"placed":placed,"lifted":lifted},true)
	_explain()
	queue_redraw()
	if _enough():
		_sealed=true
		_accepted.call()

func _gui_input(event:InputEvent)->void:
	if event.device==InputEvent.DEVICE_ID_EMULATION:return
	if event is InputEventScreenTouch:
		_touch_until=Time.get_ticks_msec()+360
		if event.canceled:
			if _pointer==event.index:_restore()
		elif event.pressed:
			if not _down(event.index,_local(event.position)):return
		elif _pointer==event.index:
			_release(_local(event.position))
		else:return
	elif event is InputEventScreenDrag and _pointer==event.index:
		_move(_local(event.position))
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.canceled and _pointer==MOUSE:_restore()
		elif event.pressed:
			if Time.get_ticks_msec()<_touch_until or not _down(MOUSE,_local(event.position)):return
		elif _pointer==MOUSE:_release(_local(event.position))
		else:return
	elif event is InputEventMouseMotion and _pointer==MOUSE:
		if event.button_mask&MOUSE_BUTTON_MASK_LEFT:_move(_local(event.position))
		else:_restore()
	else:return
	if is_inside_tree():accept_event()

func _notification(what:int)->void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_EXIT_TREE] and _pointer!=NONE:
		_restore()
