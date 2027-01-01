extends "res://snow_street/kitchen_mat.gd"
## 第三步的可选接力。画板只拥有这一勺，离开、失焦或换页都不会触碰食材。
enum Step { READY, PASSING, SPILLED, HELD }
const ARRIVE:=.60
const LAST:=2.10
const NONE:=-2
const MOUSE:=-1
const Faces=preload("res://snow_street/badges.res")
var step:=Step.READY
var elapsed:=0.
var assisted:=false
var scoop:=true
var _k
var _revision:int
var _chef:int
var _mate:int
var _pointer:=NONE
var _start:Vector2
var _from:Vector2
var _armed:=false
var _tip:Label
var _go:Button
var _confirm:Button
var _assist:Button
var _swap:Button
var _input_lock:=false
var wipe:=0.

static func available(sim,chef:int,mate:int)->bool:
	if chef==mate or mate not in range(5) or chef!=sim.selected or not sim.nearby(chef,mate):return false
	for i in [chef,mate]:
		var a:Dictionary=sim.people[i]
		if a.busy!="" or a.moving or a.stair>=0. or a.bath_wait or not a.tasks.is_empty():return false
	return true

func setup(k)->void:
	name="KitchenRelay"
	_k=k
	_chef=k._sim.selected
	_mate=k.helper
	_revision=k._pantry_revision
	recipe=k.draft.duplicate(true)
	method=recipe.method
	finish=recipe.finish
	clip_contents=true
	custom_minimum_size.y=216. if k._ui.phone else 164.
	mouse_filter=Control.MOUSE_FILTER_PASS
	_tip=k._label("",TEAL)
	_tip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	k._ui.content.add_child(self)
	_go=k._button(k._ui.content,"",_action,true)
	var row:HFlowContainer=k._flow()
	_swap=k._button(row,"",_switch)
	_assist=k._button(row,"帮我托稳",_help)
	_confirm=k._button(k._ui.content,"确认出锅，取用食材",_serve,true)
	_refresh()

func _current()->bool:
	return is_inside_tree() and is_visible_in_tree() and _k.screen=="合做" and _k.stage==2 \
		and _k.drawer=="接力" and _k.stock.current(_k,_revision) and _k.helper==_mate \
		and _k._sim.selected==_chef and recipe==_k.draft and _k.baked<0

func _check()->bool:
	if not _current() or _input_lock or _k._sim.pace<=0.:return false
	if not available(_k._sim,_chef,_mate) or not _k._book.at_counter(_k._sim):
		_k._go("合做","先到厨房等伙伴空下来。食材还在，可以重新选搭档。")
		return false
	return true

func _refresh()->void:
	_pointer=NONE
	_armed=false
	var mate:String=_k._sim.HEROES[_mate]
	_swap.text="换我接碗" if scoop else "换我舀汤"
	_swap.disabled=step!=Step.READY
	_assist.disabled=step==Step.HELD or assisted
	_assist.text="一起擦干，帮我托稳" if step==Step.SPILLED else "帮我托稳"
	_go.disabled=false
	_confirm.visible=step==Step.HELD
	match step:
		Step.READY:
			_tip.text=("%s 接碗。点亮起的锅，洒了也不扣料。" if scoop else "%s 舀汤。先点碗示意，再等碗边亮起。")%mate
			_go.text="我来舀汤" if scoop else "准备接碗"
		Step.PASSING:
			if scoop or assisted:
				_tip.text=mate+" 在配合你，慢慢来。"
				_go.text="一起托稳…"
				_go.disabled=true
			else:
				_tip.text="点亮起的碗，接住这一勺！" if elapsed>=ARRIVE else "等勺子靠近小碗…"
				_go.text="接住这一勺"
				_go.disabled=elapsed<ARRIVE
		Step.SPILLED:
			_tip.text="桌上溅了几滴。"+mate+" 过来一起擦，食材没少。"
			_go.text="一起擦干，再来一次"
		Step.HELD:
			_tip.text="接稳啦！"+mate+" 和你一起把汤盛好了。"
			_go.text="这一勺接稳了"
			_go.disabled=true
	set_process(step in [Step.PASSING,Step.HELD] or wipe>0.)
	queue_redraw()

func _pass(helped:bool)->void:
	wipe=0.
	assisted=helped
	step=Step.PASSING
	elapsed=0.
	_refresh()

func _switch()->void:
	if step!=Step.READY or not _check():return
	scoop=not scoop
	_refresh()

func _help()->void:
	if step==Step.HELD or assisted or not _check():return
	if step==Step.PASSING:
		assisted=true
		_refresh()
	else:
		var clean:=step==Step.SPILLED or wipe>0.
		var left:=wipe if wipe>0. else .55
		_pass(true)
		if clean:wipe=left

func _action()->void:
	if not _check():return
	match step:
		Step.READY:_pass(false)
		Step.PASSING:
			if not scoop and elapsed>=ARRIVE and not assisted:
				step=Step.HELD
				_refresh()
		Step.SPILLED:
			wipe=.55
			step=Step.READY
			elapsed=0.
			_refresh()

func _serve()->void:
	if step!=Step.HELD or not _check():return
	_input_lock=true
	_k._make({"ladle":_chef if scoop else _mate,"helped":assisted})

func _process(delta:float)->void:
	if not _current() or not available(_k._sim,_chef,_mate) or not _k._book.at_counter(_k._sim):
		_stop()
		return
	if _k._sim.pace<=0.:return
	if wipe>0.:
		wipe=maxf(0.,wipe-delta)
		if wipe==0. and step!=Step.PASSING:set_process(false)
		queue_redraw()
		return
	if step!=Step.PASSING:return
	var previous:=elapsed
	elapsed+=minf(delta,.1)
	if (scoop or assisted) and elapsed>=ARRIVE+.30:
		step=Step.HELD
		_refresh()
	elif elapsed>=LAST:
		step=Step.SPILLED
		_refresh()
	elif previous<ARRIVE and elapsed>=ARRIVE:_refresh()
	else:queue_redraw()

func _stop()->void:
	_pointer=NONE
	_armed=false
	if wipe>0.:
		wipe=0.
		set_process(false)
		queue_redraw()
	if step not in [Step.PASSING,Step.HELD] or _input_lock:return
	step=Step.READY
	assisted=false
	elapsed=0.
	set_process(false)
	if is_instance_valid(_tip) and is_instance_valid(_go) and is_inside_tree():_refresh()

func _notification(what:int)->void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		_stop()

func _target()->Vector2:
	if step==Step.READY:return SOURCE if scoop else DEST
	if step==Step.SPILLED:return Vector2(189.,92.)
	if step==Step.PASSING and not scoop and not assisted and elapsed>=ARRIVE:return DEST
	return Vector2.INF

func _gui_input(event:InputEvent)->void:
	if event.device==InputEvent.DEVICE_ID_EMULATION or _input_lock:return
	var mouse:=event is InputEventMouseButton
	if mouse and event.button_index!=MOUSE_BUTTON_LEFT:return
	if event is InputEventScreenDrag or event is InputEventMouseMotion:
		var moving:int=event.index if event is InputEventScreenDrag else MOUSE
		if moving==_pointer and event.position.distance_to(_start)>28.*_zoom():_armed=false
		return
	if not mouse and not event is InputEventScreenTouch:return
	var id:int=MOUSE if mouse else event.index
	if event.canceled:
		if id==_pointer:_pointer=NONE
		return
	var p:Vector2=(event.position-size*.5)/_zoom()+WORK_SIZE*.5
	if event.pressed:
		if _pointer!=NONE or p.distance_to(_target())>61.:return
		_pointer=id
		_start=event.position
		_from=_target()
		_armed=true
	elif id==_pointer:
		_pointer=NONE
		if _armed and _from==_target() and p.distance_to(_from)<=63. and event.position.distance_to(_start)<=28.*_zoom():
			_action()
	else:return
	if is_inside_tree():accept_event()

func _draw()->void:
	_canvas()
	_cloth()
	# 头像与餐具固定配对，换分工时一起换边。手指落在餐具上时仍能看到搭档。
	var taking:=step==Step.HELD or (step==Step.PASSING and elapsed>=ARRIVE)
	var wiping:=step==Step.SPILLED or wipe>0.
	_portrait(_chef if scoop else _mate,Vector2(25,28),not taking or wiping)
	_portrait(_mate if scoop else _chef,Vector2(335,28),taking or wiping)
	if step==Step.HELD:
		placed=1
		_finish_board()
		return
	_liquid_pot(SOURCE,48.,0.)
	_plate(DEST,51.)
	var t:=smoothstep(0.,ARRIVE+.16,elapsed)
	var pos:=SOURCE.lerp(DEST,t)-Vector2(0.,sin(t*PI)*25.)
	if wiping:
		for drop:Vector2 in [Vector2(177,84),Vector2(194,96),Vector2(201,78)]:
			if wipe>0. and drop.x<210.-wipe*72.:continue
			_disc(drop,6.,"e98838")
			_disc(drop-Vector2(1,1),3.5,"ffc75d")
		_ladle(Vector2(175.,51.) if step==Step.SPILLED else SOURCE,false)
	elif step==Step.READY:_ladle(SOURCE,false)
	else:
		_canvas(pos,1.,-1.35*t)
		_ladle(Vector2.ZERO,true)
		_canvas()
	var target:=_target()
	if target.is_finite():
		var radius:=34. if step==Step.SPILLED else 58.
		_rim(target,radius,TEAL,3.2)
		if step==Step.PASSING:
			var fraction:=clampf((elapsed-ARRIVE)/(LAST-ARRIVE),0.,1.)
			draw_arc(DEST,radius,-PI*.5,TAU*(1.-fraction)-PI*.5,52,Color("ffd267"),5.,true)

func _portrait(who:int,at:Vector2,active:bool)->void:
	var radius:=24. if active else 21.
	_disc(at,radius,"fdf8e9")
	_rim(at,radius,TEAL if active else "d4b690",2. if active else 1.)
	var rect:=Rect2(at-Vector2.ONE*(radius-1.),Vector2.ONE*(radius-1.)*2.)
	draw_texture_rect_region(Faces,rect,Rect2(who*192,0,192,192))
