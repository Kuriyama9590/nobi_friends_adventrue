extends RefCounted
## 单指拖动与鼠标共用一份手势。触摸生成的模拟鼠标不能触发第二次选择。
const IDLE:=-3
const MOUSE:=-2
var pointer:=IDLE
var target:=""
var phase:=""
var origin:=Vector2.ZERO
# 同一个动作也可能来自角色热点。只有按下时命中纸签，才保存按钮范围。
var button_rect:=Rect2()
var moved:=false
var age:=0.
var fingers:={}

func reset(st)->void:
	cancel(st)
	fingers.clear()

func cancel(st)->void:
	var story=st.story
	story.holding=false
	story.pending=""
	if story.phase=="ready":story.pull=0.
	if story.phase in ["follow","choose"]:story.slide=0.
	_end_pointer(st)
	moved=false
	age=0.

func _end_pointer(st)->void:
	if button_rect.has_area():
		if st.hud.has_method("show_press"):st.hud.show_press("")
		button_rect=Rect2()
	pointer=IDLE
	target=""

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
					if button_rect.has_area():cancel(st)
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
		st.game.contact.last_screen=Time.get_ticks_msec()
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
	# 五幕直接接收触摸，模拟鼠标即使延迟到下一拍也不能再点一次。
	if e.device==InputEvent.DEVICE_ID_EMULATION:return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.canceled:
			if pointer==MOUSE:cancel(st)
		elif e.pressed:press(st,MOUSE,e.position)
		else:release(st,MOUSE,e.position)
	elif e is InputEventMouseMotion and pointer==MOUSE:
		if e.button_mask&MOUSE_BUTTON_MASK_LEFT:travel(st,e.position)
		else:cancel(st)

func pick(st,pos:Vector2)->String:
	if not st.hud_hidden:
		for key in st.hud.areas:
			if st.paused and key not in ["return","pause"]:continue
			if st.hud.areas[key].has_point(pos):return key
	if st.paused:return ""
	var best:=""
	var dist:=INF
	var view:Vector2=st.get_viewport().get_visible_rect().size
	var radius:=maxf(22.,view.y*.064)
	var scale:float=view.y/st.game.camera.size
	var stars:bool=not st.hud_hidden and st.hud.has_method("star_at")
	for key in st.hot:
		# 角色刚入场时，三维投影可能尚在画外。屏内画出的金星同样接受按压。
		if stars:
			var star:Vector2=st.hud.star_at(key)
			var gap:=pos.distance_to(star)
			if gap<minf(radius,34.) and gap<dist:
				best=key
				dist=gap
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
		if not st.hud_hidden and st.hud.areas.has(hit) and st.hud.areas[hit].has_point(pos):
			button_rect=st.hud.areas[hit]
			if st.hud.has_method("show_press"):st.hud.show_press(hit)
		if target=="ear" and phase=="read":
			st.story.choose("ear")
			st.redraw()
		elif target not in ["return","pause","capture"]:
			st.story.holding=true

func step(st,dt:float)->void:
	if pointer==IDLE or st.paused:return
	age+=dt
	if target=="ear" and phase=="read" and age>=.24:st.story.keep_ear()

func travel(st,pos:Vector2)->void:
	if pointer==IDLE:return
	if button_rect.has_area():
		# 键内移动不蓄力、不换键。指尖允许少量边缘抖动，明确滑出后本次作废。
		var margin:=0. if pointer==MOUSE else minf(5.,button_rect.size.y*.08)
		# 托耳按下即起演，途中按钮会暂时消失。其他键重排后不可沿用旧坐标。
		var lifting:=target=="ear" and phase=="read"
		if st.hud_hidden or st.capturing or not button_rect.grow(margin).has_point(pos) \
				or (not lifting and st.hud.areas.get(target,Rect2())!=button_rect):
			cancel(st)
		return
	if st.paused:return
	var story=st.story
	var delta:=pos-origin
	var unit:float=st.get_viewport().get_visible_rect().size.y
	if delta.length()>maxf(7.,unit*.018):moved=true
	if target=="biscuit" and phase in ["follow","choose"]:
		story.slide=clampf(delta.x/(unit*.19),-1.,1.)
	elif target=="nobi" and phase=="ready":
		# 窄屏和有边缘手势的手机也能在屏内蓄满，常规机位仍沿用原拖程。
		var width:float=st.get_viewport().get_visible_rect().size.x
		var reach:=minf(unit*.32,maxf(unit*.075,width-origin.x-maxf(34.,unit*.055)))
		story.pull=clampf(delta.x/reach,0.,1.)

func release(st,id:int,pos:Vector2)->void:
	if id!=pointer:return
	travel(st,pos)
	if id!=pointer:return
	var choice:=target
	var story=st.story
	var should_drop:bool=age>=.24
	_end_pointer(st)
	story.holding=false
	if choice in ["return","pause"]:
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
	if choice=="capture":
		st.capture(false)
		return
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
