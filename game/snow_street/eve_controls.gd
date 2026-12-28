extends RefCounted
## 单指拖动与鼠标共用一份手势。触摸生成的模拟鼠标不能触发第二次选择。
const IDLE:=-3
const MOUSE:=-2
var pointer:=IDLE
var target:=""
var phase:=""
var origin:=Vector2.ZERO
var moved:=false
var age:=0.
var fingers:={}
var touch_at:=-1

func reset(st)->void:
	cancel(st)
	fingers.clear()

func cancel(st)->void:
	var story=st.story
	story.holding=false
	story.pending=""
	if story.phase=="ready":story.pull=0.
	if story.phase=="follow":story.slide=0.
	pointer=IDLE
	target=""
	moved=false
	age=0.

func pause(st,freeze:bool)->void:
	reset(st)
	st.paused=freeze
	st.hud_hidden=false
	st.redraw()

func command(st,e:InputEvent)->void:
	if e is InputEventKey:
		if not e.pressed or e.echo or e.meta_pressed or e.alt_pressed:return
		if e.ctrl_pressed:
			if e.keycode==KEY_S:st.save_progress()
			return
		match e.keycode:
			KEY_ESCAPE,KEY_BACK:st.leave()
			KEY_SPACE:st.freeze(not st.paused)
			KEY_H:
				if not st.paused:
					st.hud_hidden=not st.hud_hidden
					st.redraw()
			KEY_1,KEY_F,KEY_ENTER,KEY_KP_ENTER,KEY_2,KEY_3,KEY_KP_3:
				if st.paused or pointer!=IDLE:return
				var choices:Array=st.story.choices()
				var which:=2 if e.keycode in [KEY_3,KEY_KP_3] else 1 if e.keycode==KEY_2 else 0
				if which<choices.size():
					var id:String=choices[which][0]
					if id=="biscuit":st.story.slide=.92
					response(st,id)
			KEY_P:
				if not st.paused:st.capture(false)
		return
	if e is InputEventScreenTouch:
		touch_at=Time.get_ticks_msec()
		st.game.contact.last_screen=touch_at
		if e.pressed and not e.canceled:
			fingers[e.index]=true
			if fingers.size()>1:
				cancel(st)
				return
			press(st,e.index,e.position)
		else:
			fingers.erase(e.index)
			if e.canceled:cancel(st)
			elif fingers.is_empty():release(st,e.index,e.position)
		return
	if e is InputEventScreenDrag:
		if pointer==e.index:travel(st,e.position)
		return
	if not e is InputEventMouse:return
	if e.device==InputEvent.DEVICE_ID_EMULATION and (not fingers.is_empty() or (touch_at>=0 and Time.get_ticks_msec()-touch_at<160)):return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:press(st,MOUSE,e.position)
		else:release(st,MOUSE,e.position)
	elif e is InputEventMouseMotion and pointer==MOUSE:
		if e.button_mask&MOUSE_BUTTON_MASK_LEFT:travel(st,e.position)
		else:cancel(st)

func pick(st,pos:Vector2)->String:
	if not st.hud_hidden:
		for key in st.hud.areas:
			if st.hud.areas[key].has_point(pos):return key
	if st.paused:return ""
	var best:=""
	var dist:=INF
	var view:Vector2=st.get_viewport().get_visible_rect().size
	var radius:=maxf(22.,view.y*.064)
	var scale:float=view.y/st.game.camera.size
	for key in st.hot:
		var d:float=pos.distance_to(st.hot[key])
		var r:=radius
		if key in ["nobi","bobo","banban","yesbi","reflection"]:
			r=maxf(r,scale*(.35 if key in ["nobi","bobo"] else .245))
		if key=="biscuit":r=maxf(.16*scale,r)
		if d<r and d<dist:
			best=key
			dist=d
	return best

func press(st,id:int,pos:Vector2)->void:
	if pointer!=IDLE or st.capturing:return
	var hit:=pick(st,pos)
	if not hit.is_empty():
		pointer=id
		origin=pos
		age=0.
		moved=false
		target=hit
		phase=st.story.phase
		if target=="ear" and phase=="read":
			st.story.choose("ear")
			st.redraw()
		elif target not in ["return","pause"]:
			st.story.holding=true

func step(st,dt:float)->void:
	if pointer==IDLE or st.paused:return
	age+=dt
	if target=="ear" and phase=="read" and age>=.24:st.story.keep_ear()

func travel(st,pos:Vector2)->void:
	if pointer==IDLE or st.paused:return
	var story=st.story
	var delta:=pos-origin
	var unit:float=st.get_viewport().get_visible_rect().size.y
	if delta.length()>maxf(7.,unit*.018):moved=true
	if target=="biscuit" and phase in ["follow","choose"]:
		story.slide=clampf(delta.x/(unit*.19),-1.,1.)
	elif target=="nobi" and phase=="ready":
		story.pull=clampf(delta.x/(unit*.32),0.,1.)

func release(st,id:int,pos:Vector2)->void:
	if id!=pointer:return
	travel(st,pos)
	var choice:=target
	var story=st.story
	var should_drop:bool=age>=.24
	pointer=IDLE
	target=""
	story.holding=false
	if choice in ["return","pause"]:
		if not moved and pick(st,pos)==choice:
			if choice=="return":st.leave()
			else:st.freeze(not st.paused)
		return
	if st.paused:return
	if choice=="ear" and phase=="read":
		if should_drop:
			# keep_ear 在 hold 阶段托住，松手立即接落耳。
			if story.phase=="hold":story.change("cover")
			else:story.release_ear()
		st.redraw()
		return
	if phase!=story.phase:return
	if choice=="biscuit" and phase=="choose":
		response(st,"bobo" if pos.x>=origin.x else "nobi")
		return
	if moved and choice not in ["biscuit","ear","tassel"] and not (phase=="ready" and choice=="nobi"):
		if phase=="choose" and choice=="nobi" and pos.x-origin.x>52.:
			response(st,"bobo")
		return
	response(st,choice)

func response(st,choice:String)->void:
	if st.story.choose(choice):st.redraw()
