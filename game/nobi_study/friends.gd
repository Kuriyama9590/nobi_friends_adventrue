extends "res://nobi_study/studio.gd"

const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const RATIO:=[1.,1.,1.,.75,.58]
const PLACES:=[-1.305,-.525,.255,.975,1.545]
var models:Array[Node3D]=[]
var pads:Array[Node3D]=[]
var tabs:Array[Button]=[]
var selected:=-1
var bibi_new:=false
var bibi_round:ArrayMesh
var bibi_soft:=false
var soft_head:ArrayMesh
var soft_button:Button
const BibiShape=preload("res://nobi_study/bibi_round.gd")
@export var holiday_opening:=false
var favorites:Array[Button]=[]
const Cuddle=preload("res://nobi_study/rabbit_cuddle.gd")
const Lift=preload("res://nobi_study/rabbit_lift.gd")
const PAIR_NAMES=["贴贴","拥抱","举高高","叠高高"]
const PAIR_DURATION=Lift.DURATION
const LIFT_VIEW=.36
const PAIRS=[Vector2i(0,1),Vector2i(0,2),Vector2i(1,2),Vector2i(1,0),Vector2i(2,0),Vector2i(2,1)]
var pair_index:=-1
var pair_a:=0
var pair_b:=1
var pair_entry:Button
var pair_tools:Array[Button]=[]
var timeline:HSlider
var before_pair:={}
var hidden_clothes:Array[Node3D]=[]

func _ui() -> void:
	models.append(rabbit)
	pads.append(pad)
	for i in range(1,5):
		var doll:Node3D
		if i==4:
			doll=preload("res://nobi_study/yesbi.gd").new()
		else:
			doll=Rabbit.new()
			doll.hero=HEROES[i]
		doll.name=HEROES[i]
		add_child(doll)
		models.append(doll)
		var base:=pad.duplicate() as Node3D
		add_child(base)
		pads.append(base)
	super._ui()
	title.text="五小只"
	title.add_theme_font_size_override("font_size",32)
	title.position=Vector2(32,24)
	version_label.visible=false
	info.text="双击单看或返回    拖动旋转    滚轮缩放    ← → 转 45°    R 复位"
	info.position=Vector2(36,91)
	for i in 6:
		var b:=Button.new()
		b.position=Vector2(177+116*i,26)
		b.size=Vector2(106,48)
		b.text="全员" if i==0 else HEROES[i-1]
		b.focus_mode=Control.FOCUS_NONE
		b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size",20)
		b.pressed.connect(select_hero.bind(i-1))
		hud.add_child(b)
		tabs.append(b)
		b.tooltip_text="F%d  ·  %s"%[i+1,b.text]
	controls[8].position=Vector2(883,26)
	controls[8].size=Vector2(118,48)
	controls[9].position=Vector2(1009,26)
	controls[9].size=Vector2(136,48)
	controls[7].position=Vector2(1154,26)
	controls[7].size=Vector2(94,48)
	_setup_closet()
	_setup_pairs()
	soft_button=_chip("圆颊试样  G",32,135,155,44)
	soft_button.pressed.connect(_toggle_soft)
	set_bibi_new(true)
	if holiday_opening:dress(0,6)
	_styles()

func set_bibi_new(on:bool) -> void:
	_set_bibi_head(on,false)

func set_bibi_soft(on:bool) -> void:
	_set_bibi_head(true,on)

func _toggle_soft() -> void:
	set_bibi_soft(not bibi_soft)

func _set_bibi_head(on:bool,soft:bool) -> void:
	if bibi_new==on and bibi_soft==soft:return
	var original_head:ArrayMesh=load("res://nobi_study/bibi_head.res")
	if on and not bibi_round:
		bibi_round=BibiShape.build(original_head)
	if soft and not soft_head:
		soft_head=BibiShape.build(original_head,true)
	var skull:MeshInstance3D=models[2].parts.head.get_child(0)
	skull.mesh=soft_head if soft else (bibi_round if on else original_head)
	models[2].surface.set_shader_parameter("soft_bibi",soft)
	models[2].surface.set_shader_parameter("round_bibi",on)
	models[2].outline.set_shader_parameter("round_bibi",on)
	bibi_new=on
	bibi_soft=soft
	_styles()
	present()

func select_hero(i:int) -> void:
	if i< -1 or i>=models.size():return
	leave_pair()
	selected=i
	if i!=0:rabbit.previous=false
	if selected<0:
		indoors=false
		compare=false
	else:
		original.set_hero(HEROES[i])
	zoom=1.
	_styles()
	present()

func _styles() -> void:
	super._styles()
	if tabs.is_empty():return
	for i in tabs.size():
		var button:=tabs[i]
		var on:bool=selected==i-1
		var bgstyle:=controls[0].get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		bgstyle.bg_color=Color("ffe0a2") if on else Color("16383bea")
		button.add_theme_stylebox_override("normal",bgstyle)
		for state in ["pressed","hover"]:button.add_theme_stylebox_override(state,controls[0].get_theme_stylebox("hover"))
		button.add_theme_color_override("font_color",Color("55362c") if on else Color("fff5d8"))
		for state in ["font_pressed_color","font_hover_color"]:button.add_theme_color_override(state,Color("55362c"))
	controls[8].text="左视  L"
	controls[9].text=("看 11 版  V" if rabbit.previous else "看 10 版  V") if selected==0 else "背面  V"
	if selected==2:controls[9].text="看 17 版  V" if bibi_new else "看 18 版  V"
	if soft_button:
		soft_button.visible=selected==2 and pair_index<0
		soft_button.text="看 18 版  G" if bibi_soft else "圆颊试样  G"
		_paint_chip(soft_button,bibi_soft,true)
	controls[5].text="返回" if compare else "画稿对照"
	tags[0].text="分层画稿"
	info.visible=not compare
	for tag in tags:tag.position.y=109.
	for label in [title,info,tags[0],tags[1]]:
		label.add_theme_color_override("font_outline_color",Color("14302fd0"))
		label.add_theme_constant_override("outline_size",5)
	controls[5].visible=selected>=0
	controls[6].visible=selected>=0
	for i in 4:controls[i].hide()
	for i in [4,5,6]:
		controls[i].position=Vector2(865+(i-4)*133,664)
		controls[i].size=Vector2(127,45)
	controls[4].position.x=1118 if selected<0 else 865
	for b in favorites:b.visible=selected<0
	_refresh_panel()
	if pair_entry:_pair_controls()

func _act(i:int) -> void:
	if pair_index>=0:
		if i==8 or i==9:
			yaw=-PI/2. if i==8 else (0. if is_equal_approx(yaw,PI) else PI)
			auto_spin=false
			_styles()
			present()
			return
		if i not in [4,7]:return
	if i==3:
		expression((face_index+1)%Gestures.FACES.size())
		return
	if i==8:face_index=0
	if i==9 and selected==2:
		set_bibi_new(not bibi_new)
		return
	if i==9 and selected!=0:
		yaw=0. if is_equal_approx(yaw,PI) else PI
		auto_spin=false
		_styles()
		present()
		return
	if selected<0 and i in [5,6]:return
	super._act(i)

func _unhandled_input(event:InputEvent) -> void:
	if pair_index>=0:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_ESCAPE:leave_pair()
				KEY_1,KEY_2,KEY_3,KEY_4:pair_action(event.keycode-KEY_1)
				KEY_TAB:cycle_pair()
				KEY_R:
					auto_spin=false
					zoom=1.
					yaw=LIFT_VIEW if pair_index==2 else 0.
					elevation=.08
					_styles()
					present()
				KEY_COMMA,KEY_PERIOD:
					var step:=1. if event.keycode==KEY_PERIOD else -1.
					_seek_pair(fposmod(clock+step/24.,PAIR_DURATION))
				KEY_F1,KEY_F2,KEY_F3,KEY_F4,KEY_F5,KEY_F6:select_hero(event.keycode-KEY_F1-1)
				_:super._unhandled_input(event)
			return
		super._unhandled_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if selected==2 and event.keycode==KEY_G:
			_toggle_soft()
			return
		if event.keycode>=KEY_1 and event.keycode<=KEY_8:
			action(event.keycode-KEY_1)
			return
		if event.keycode==KEY_E:
			_act(3)
			return
	if event is InputEventMouseButton and event.double_click and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if selected>=0:
			select_hero(-1)
		else:
			var p:=camera.project_position(event.position,4.)
			for i in models.size():
				if absf(p.x-PLACES[i])<.38*RATIO[i] and p.y>=-.03 and p.y<.86*RATIO[i]:
					select_hero(i)
					break
		dragging=false
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode>=KEY_F1 and event.keycode<=KEY_F6:
		select_hero(event.keycode-KEY_F1-1)
		return
	super._unhandled_input(event)

func present() -> void:
	if models.size()!=5:return
	if pair_index>=0:
		_present_pair()
		return
	var group:=selected<0
	var center:=Vector3(5.83,.024,2.68) if indoors else Vector3.ZERO
	room.visible=indoors
	bg.visible=not indoors
	set_piece.visible=not indoors
	set_piece.scale=Vector3(2.66 if group else (1.53 if compare else 1.),1.,1.)
	room.night.environment.background_mode=Environment.BG_COLOR if indoors else Environment.BG_CANVAS
	room.night.environment.background_canvas_max_layer=-1
	paper.visible=compare
	for label in tags:label.visible=compare
	camera.size=(2.38 if group else (2.04 if compare else 1.55))*zoom
	camera.rotation.x=-elevation
	rail_hint.visible=not compare
	var tall:bool=not group and (looks[selected].y or right_hats[selected] or motion=="hop")
	if tall:camera.size*=1.16 if motion!="hop" else 1.24
	camera.position=center+Vector3.UP*(.4 if group else (.409 if tall else .383))+camera.basis.z*(2.15 if indoors else 4.)
	for i in models.size():
		var model:=models[i]
		var base:=pads[i]
		model.visible=group or selected==i
		base.visible=model.visible
		if not model.visible:continue
		var ratio:float=RATIO[i] if group else 1.
		model.scale=Vector3.ONE*SCALE*ratio
		model.position=center+Vector3.RIGHT*(PLACES[i] if group else (.455 if compare else 0.))
		model.rotation.y=yaw
		var cel:=pose_actor(model)
		var jump:=maxf(0.,minf(model.parts.left_foot.position.y,model.parts.right_foot.position.y)-11.)
		base.scale=Vector3.ONE*ratio
		base.get_child(0).scale=Vector3.ONE*.71*lerpf(1.,.64,smoothstep(0.,34.,jump))
		base.position=model.position
		base.rotation.y=yaw
		base.get_child(0).position=Vector3.UP*.001
		for j in 2:
			var shade:=base.get_child(1+j) as Node3D
			shade.visible=i!=4 and jump<2.
			if i!=4:
				var foot:Vector3=model.parts[["left_foot","right_foot"][j]].position*SCALE
				shade.position=Vector3(foot.x,.002,foot.z)
		var ref_shadow:=base.get_child(3) as Node3D
		ref_shadow.visible=compare
		if compare:
			_update_reference(center,cel if face_index<6 and cel not in ["love","wink"] else "smile")
			ref_shadow.global_position=paper.position+Vector3.UP*.001

func _setup_pairs() -> void:
	pair_entry=_chip("互动",764,664,88,45)
	pair_entry.tooltip_text="Nobi、Bobo 和 Bibi 的双兔动作"
	pair_entry.pressed.connect(pair_action.bind(0))
	_paint_chip(pair_entry,false,true)
	for i in 4:
		var b:=_chip(PAIR_NAMES[i],122.+153.*i,718,144,54)
		b.pressed.connect(pair_action.bind(i))
		pair_tools.append(b)
	var partners:=_chip("换搭档",770,718,129,54)
	partners.pressed.connect(cycle_pair)
	var swap:=_chip("换位置",908,718,122,54)
	swap.pressed.connect(_swap_pair)
	var back:=_chip("返回  Esc",1039,718,132,54)
	back.pressed.connect(leave_pair)
	pair_tools.append_array([partners,swap,back])
	timeline=HSlider.new()
	timeline.position=Vector2(122,665)
	timeline.size=Vector2(952,40)
	timeline.focus_mode=Control.FOCUS_NONE
	timeline.max_value=PAIR_DURATION
	timeline.step=.001
	timeline.tooltip_text="拖动查看动作，逗号和句号逐帧，空格继续"
	for style in ["slider","grabber_area","grabber_area_highlight"]:
		var bar:=StyleBoxFlat.new()
		bar.bg_color=Color("183a3aeb" if style=="slider" else "ffdc94")
		bar.content_margin_top=4.
		bar.content_margin_bottom=4.
		bar.set_corner_radius_all(4)
		timeline.add_theme_stylebox_override(style,bar)
	timeline.value_changed.connect(_seek_pair)
	hud.add_child(timeline)

func _pair_controls() -> void:
	var active:=pair_index>=0
	pair_entry.visible=not active
	for b in rail:b.visible=not active
	for i in pair_tools.size():
		pair_tools[i].visible=active
		if active:_paint_chip(pair_tools[i],pair_index==i,i>=4)
	timeline.visible=active
	if not active:
		info.text="双击单看或返回    拖动旋转    滚轮缩放    ← → 转 45°    R 复位"
		return
	for b in picker+favorites+[controls[5],controls[6]]:b.hide()
	for b in tabs:_paint_chip(b,false,true)
	controls[9].text="背面  V"
	controls[4].position.x=1090
	info.text="拖动旋转    滚轮缩放    空格暂停    逗号 / 句号逐帧"
	var text:String=["%s 和 %s 贴贴","%s 和 %s 拥抱","%s 举起 %s","%s 在下，%s 在上"][pair_index]
	rail_hint.text=text%[HEROES[pair_a],HEROES[pair_b]]+"     /     原造型"

func pair_action(index:int) -> void:
	if index<0 or index>=PAIR_NAMES.size():return
	if pair_index<0:
		for key in ["paused","clock","yaw","elevation","zoom","compare","indoors","auto_spin"]:
			before_pair[key]=get(key)
		before_pair.previous=rabbit.previous
		rabbit.previous=false
		if selected in [0,1,2]:
			if pair_b==selected:pair_b=pair_a
			pair_a=selected
		for i in 3:
			for joint in [models[i].parts.head,models[i].parts.body]:
				for obj in joint.get_children():
					if obj.name in Wardrobe.PLACE and obj.visible:
						hidden_clothes.append(obj)
						obj.hide()
		compare=false
		indoors=false
		auto_spin=false
		yaw=0.
		zoom=1.
		elevation=.08
	# 举高高从斜前方看，给下方兔子的眼睛留出空间。手动旋转后保留观察角度。
	if is_equal_approx(yaw,LIFT_VIEW if pair_index==2 else 0.) and not auto_spin:
		yaw=LIFT_VIEW if index==2 else 0.
	pair_index=index
	clock=0.
	paused=false
	_styles()
	present()

func cycle_pair() -> void:
	if pair_index<0:return
	var next:Vector2i=PAIRS[(PAIRS.find(Vector2i(pair_a,pair_b))+1)%PAIRS.size()]
	pair_a=next.x
	pair_b=next.y
	_styles()
	present()

func _swap_pair() -> void:
	var first:=pair_a
	pair_a=pair_b
	pair_b=first
	_styles()
	present()

func _seek_pair(seconds:float) -> void:
	if pair_index<0:return
	clock=minf(seconds,PAIR_DURATION-.0001)
	if not paused:
		paused=true
		_styles()
	present()

func leave_pair() -> void:
	if pair_index<0:return
	pair_index=-1
	for obj in hidden_clothes:obj.show()
	hidden_clothes.clear()
	rabbit.previous=before_pair.previous
	before_pair.erase("previous")
	for key in before_pair:set(key,before_pair[key])
	before_pair.clear()
	for i in 3:_contact(models[i],Vector4.ZERO)
	_styles()
	present()

func _contact(actor:Node3D,plane:Vector4) -> void:
	for mat in [actor.surface,actor.outline]:
		mat.set_shader_parameter("cheek_plane",plane)

func _present_pair() -> void:
	var t:=fmod(clock,PAIR_DURATION)
	timeline.set_value_no_signal(t)
	var frames:Array
	if pair_index<2:
		frames=Cuddle.sample(pair_index==1,t)
	else:
		frames=Lift.sample("lift" if pair_index==2 else "stack",t)
	room.hide()
	room.night.environment.background_mode=Environment.BG_CANVAS
	bg.show()
	set_piece.show()
	set_piece.scale=Vector3(1.42,1.,1.42)
	paper.hide()
	for label in tags:label.hide()
	rail_hint.show()
	camera.rotation.x=-elevation
	camera.size=[1.51,1.51,2.08,2.94][pair_index]*zoom
	camera.position=Vector3.UP*[.315,.315,.53,.78][pair_index]+camera.basis.z*4.
	var spin:=Basis(Vector3.UP,yaw)
	# 托举和叠坐的重心偏向一侧。镜头平移，转台和脚下的阴影仍共用同一个原点。
	if pair_index>=2:
		var center:Vector3=(frames[0].pos+frames[1].pos)*.5
		center.y=0.
		camera.position+=spin*center*SCALE*.72
	for i in models.size():
		var shown:=i==pair_a or i==pair_b
		var actor:=models[i]
		var base:=pads[i]
		actor.visible=shown
		base.visible=shown
		if not shown:continue
		var frame:Dictionary=frames[0 if i==pair_a else 1]
		actor.transform=Transform3D(Basis(Vector3.UP,yaw+frame.yaw).scaled(Vector3.ONE*SCALE),spin*frame.pos*SCALE)
		# 呼吸和耳尖摆动在动作循环的接缝处也要衔接。
		actor.animate(frame.pose,frame.cel,t*3.2/PAIR_DURATION,false)
		if i==2 and bibi_new and pair_index==1 and i==pair_b:
			BibiShape.turn_ear(actor,t)
		var plane:=Vector4.ZERO
		if pair_index<2:
			# 转台旋转不改变两颊中间的接触面。把头的转角和纵深缩放一起计入。
			var head:Transform3D=actor.parts.head.transform
			var normal:=Basis(Vector3.UP,-frame.yaw)*(Vector3.RIGHT if i==pair_a else Vector3.LEFT)
			var axis:=head.basis.transposed()*normal
			plane=Vector4(axis.x,axis.y,axis.z,head.origin.dot(normal)-absf(frame.pos.x)+.3)
		_contact(actor,plane)
		base.position=Vector3(actor.position.x,0.,actor.position.z)
		base.rotation.y=yaw+frame.yaw
		base.scale=Vector3.ONE
		base.get_child(0).scale=Vector3.ONE*lerpf(.71,.32,smoothstep(0.,125.,frame.pos.y))
		base.get_child(0).position=Vector3.UP*.001
		base.get_child(3).hide()
		for j in 2:
			var foot:Vector3=actor.parts[["left_foot","right_foot"][j]].position
			var shade:=base.get_child(1+j) as Node3D
			shade.visible=frame.pos.y+foot.y<13.
			shade.position=Vector3(foot.x*SCALE,.002,foot.z*SCALE)

const Gestures=preload("res://nobi_study/gestures.gd")
const Wardrobe=preload("res://nobi_study/wardrobe.gd")
const HATS=["不戴","圣诞帽","鹿角","精灵帽","毛线帽","蝴蝶结","冬青铃","雪花"]
const PAGES=["套装","上衣","左耳","围巾","下装","右耳","动作","表情"]
const PICKS=[
	["原造型","圣诞礼服","小驯鹿","森林精灵","雪地漫步","炉边冬日","节日合照"],
	["不穿","红绒衣","驯鹿衫","精灵衣","羽绒服","雪纹毛衣"],
	HATS,["不戴","红格纹","松针绿","奶油黄"],
	["不穿","藏蓝裤","栗色裤","红绒裙","格纹裙"],HATS,Gestures.NAMES,Gestures.WORDS]
var wardrobe:=Wardrobe.new()
var looks:Array[Vector3i]=[]
var bottoms:Array[int]=[]
var right_hats:Array[int]=[]
var face_index:=0
var page:=0
var picker:Array[Button]=[]
var rail:Array[Button]=[]
var rail_hint:Label

func _setup_closet() -> void:
	for i in HEROES.size():
		looks.append(Vector3i.ZERO)
		bottoms.append(0)
		right_hats.append(0)
	for i in [6,7,0,1,4,3,2,5]:
		var b:=_chip(PAGES[i],20.+93.*rail.size(),664,87,45)
		b.pressed.connect(open_page.bind(i))
		rail.append(b)
	for i in 2:
		var b:=_chip("保存搭配" if i==0 else "穿回搭配",865+i*126,664,119,45)
		b.pressed.connect(save_looks if i==0 else restore_looks)
		_paint_chip(b,false,true)
		favorites.append(b)
	for i in 11:
		var b:=_chip("",0.,723,108,53)
		b.pressed.connect(_choose.bind(i))
		picker.append(b)
	rail_hint=_text("",574.,91.,676,17)
	rail_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	rail_hint.add_theme_color_override("font_color",Color("ffedcc"))
	rail_hint.add_theme_color_override("font_outline_color",Color("123336"))
	rail_hint.add_theme_constant_override("outline_size",4)
	open_page(0)

func _chip(caption:String,x:float,y:float,w:float,h:float) -> Button:
	var b:=Button.new()
	b.text=caption
	b.position=Vector2(x,y)
	b.size=Vector2(w,h)
	b.add_theme_font_size_override("font_size",19)
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	hud.add_child(b)
	return b

func _paint_chip(b:Button,on:bool,header:bool) -> void:
	var style:=StyleBoxFlat.new()
	style.set_corner_radius_all(13)
	style.bg_color=Color("ffe1a1") if on else Color("173d3eeb" if header else "254e51f7")
	style.set_border_width_all(1)
	style.border_color=Color("ffedc64d")
	b.add_theme_stylebox_override("normal",style)
	b.add_theme_color_override("font_color",Color("542e29") if on else Color("fff4d9"))
	for state in ["hover","pressed"]:
		b.add_theme_stylebox_override(state,controls[0].get_theme_stylebox("hover"))
		b.add_theme_color_override("font_"+state+"_color",Color("512e28"))

func open_page(index:int) -> void:
	page=index
	_refresh_panel()

func _choose(index:int) -> void:
	match page:
		6:action(index)
		7:expression(index)
		_:dress(page,index)

func _refresh_panel() -> void:
	if not rail_hint:return
	var buttons:Array=PICKS[page]
	var chosen:=-1
	if page==6:chosen=Gestures.IDS.find(motion)
	elif page==7:chosen=face_index
	else:
		for i in models.size():
			if selected!=-1 and selected!=i:continue
			var val:=_current(i,page)
			if i==0 or selected!=-1:chosen=val
			elif val!=chosen:chosen=-1
	for b in rail:_paint_chip(b,b.text==PAGES[page],true)
	if page==0 and selected<0:
		var mixed:=true
		for i in HEROES.size():
			if _current(i,0)!=[1,4,3,2,5][i]:mixed=false
		if mixed:chosen=6
	var count:=buttons.size()-int(page==0 and selected>=0)
	var width:=minf(170.,floorf(1246./count)-7.)
	for i in picker.size():
		var b:=picker[i]
		b.visible=i<buttons.size() and not (page==0 and selected>=0 and i==6)
		if not b.visible:continue
		b.text=buttons[i]
		b.position.x=640.+(i-count*.5)*(width+7.)+3.5
		b.size.x=width
		_paint_chip(b,chosen==i,false)
	var target:String="全员" if selected<0 else HEROES[selected]
	if selected==2:target+=" 圆颊" if bibi_soft else (" 18 版" if bibi_new else " 17 版")
	var note:="左右按正面画面区分，可以各戴一件" if page in [2,5] else "可分别选上衣、下装、围巾和两侧头饰"
	if page==6 or page==7:note="动作与表情可自由组合"
	rail_hint.text=target+"    /    "+Gestures.NAMES[Gestures.IDS.find(motion)]+"    ·    "+Gestures.WORDS[face_index]+"        "+note

func _outfit(i:int,id:int) -> Array:
	if id==6:return _outfit(i,[1,4,3,2,5][i])
	var female:=i in [0,2,3]
	# 上衣、画面左侧、围巾、下装、画面右侧。
	match id:
		1:return [1,1,0,3 if female else 1,5 if female else 0]
		2:return [2,2,1,4 if female else 2,2]
		3:return [3,3,0,4 if female else 2,6 if female else 0]
		4:return [4,4,3 if female else 1,1,7]
		5:return [5,5 if female else 4,0,3 if female else 1,7 if female else 0]
	return [0,0,0,0,0]

func _current(i:int,slot:int) -> int:
	var values:=[looks[i].x,looks[i].y,looks[i].z,bottoms[i],right_hats[i]]
	if slot>0:return values[slot-1]
	for j in PICKS[0].size():
		if values==_outfit(i,j):return j
	return -1

func dress(slot:int,id:int) -> void:
	if slot<0 or slot>5 or id<0 or id>=PICKS[slot].size():return
	for i in models.size():
		if selected>=0 and selected!=i:continue
		var values:=_outfit(i,id) if not slot else [looks[i].x,looks[i].y,looks[i].z,bottoms[i],right_hats[i]]
		if slot:values[slot-1]=id
		_wear(i,values)
	_refresh_panel()
	present()

func _wear(i:int,values:Array) -> void:
	for part in range(1,6):
		var value:=int(values[part-1])
		if value==_current(i,part):continue
		wardrobe.change(models[i],part,value)
		if part==4:bottoms[i]=value
		elif part==5:right_hats[i]=value
		else:looks[i][part-1]=value

func action(index:int) -> void:
	if index<0 or index>=Gestures.IDS.size():return
	leave_pair()
	motion=Gestures.IDS[index]
	clock=0.
	paused=false
	_styles()
	present()

func expression(index:int) -> void:
	if index<0 or index>=Gestures.FACES.size():return
	face_index=index
	mood=0
	_refresh_panel()
	present()

func _pose_cel() -> String:
	if not face_index and mood>0:return MOODS[mood]
	return Gestures.face(motion,clock,face_index)

func pose_actor(actor:Node3D) -> String:
	var cel:=_pose_cel()
	if motion in ["idle","walk","wave"]:
		super.pose_actor(actor)
	else:
		actor.animate(Gestures.sample(motion,clock,actor.hero=="Yesbi"),cel,clock,false)
	var i:=models.find(actor)
	if i>=0 and (looks[i].y or looks[i].z or right_hats[i]):wardrobe.follow(actor,clock,motion)
	if i>=0 and actor.hero!="Yesbi":
		if looks[i].x or bottoms[i]:
			actor.parts.tail.position.z-=11. if bottoms[i] else 6.
		if bottoms[i]:
			for foot in ["left_foot","right_foot"]:
				actor.parts[foot].position.z+=11.
		if looks[i].x or looks[i].z:
			for s in [-1,1]:
				var joint:Node3D=actor.parts["left_hand" if s<0 else "right_hand"]
				joint.position.x+=s*6.*(1.-smoothstep(24.,56.,joint.position.z))
	return cel

# 仅在玩家点击保存时写入，独立于小屋存档。读回前完整验证所有槽位。
const FAVORITE="user://winter_dressing_v1.json"
func save_looks() -> void:
	var data:={}
	for i in HEROES.size():
		data[HEROES[i]]=[looks[i].x,looks[i].y,looks[i].z,bottoms[i],right_hats[i]]
	var stream:=FileAccess.open(FAVORITE,FileAccess.WRITE)
	if stream:
		stream.store_string(JSON.stringify(data))
		stream.flush()
		var ok:=stream.get_error()==OK
		stream.close()
		if ok:
			rail_hint.text="已保存五小只的搭配"
			return
	rail_hint.text="保存失败，请检查本地可用空间"

func restore_looks() -> void:
	if not FileAccess.file_exists(FAVORITE):
		rail_hint.text="还没有保存过搭配"
		return
	var data=JSON.parse_string(FileAccess.get_file_as_string(FAVORITE))
	rail_hint.text="搭配记录不完整，保留当前穿搭"
	if not data is Dictionary:return
	for key in HEROES:
		var row=data.get(key)
		if not row is Array or row.size()!=5:return
		for j in 5:
			var value=row[j]
			if not (value is float or value is int) or value<0 or value>=PICKS[j+1].size() or value!=int(value):return
	for i in HEROES.size():
		_wear(i,data[HEROES[i]])
	_refresh_panel()
	rail_hint.text="已穿回五小只的搭配"
	present()
