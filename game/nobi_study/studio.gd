extends Node3D

const Cast=preload("res://nobi_study/friend_models.gd")
const Rabbit=Cast.Rabbit
const Room=preload("res://nobi_study/studio_room/room.gd")
const Original=preload("res://actor/actor.tscn")
const GROUP=preload("res://mill_3d/friends.gd")
const MOODS=["smile","beam","wow","laugh","sleep"]
const WORDS=["微笑","眯眼笑","惊讶","大笑","打盹"]
const SCALE=Cast.STUDIO_UNIT
var rabbit:=Cast.make(0)
var camera:=Camera3D.new()
var room:=Room.new()
var set_piece:=Node3D.new()
var hud:=CanvasLayer.new()
var original:=Original.instantiate()
var paper:=Sprite3D.new()
var pad:=Node3D.new()
var shadows: Array[MeshInstance3D]=[]
var clock:=0.
var yaw:float=0.
var elevation:=.038
var max_elevation:=.62
var zoom:=1.
var auto_spin:=false
var motion:="idle"
var mood:=0
var compare:=false
var indoors:=false
var paused:=false
var dragging:=false
var controls: Array[Button]=[]
var tags: Array[Label]=[]
var version_label:Label
var title:Label
var info:Label
var backdrop:=ColorRect.new()
var bg:=CanvasLayer.new()

func _ready() -> void:
	get_viewport().msaa_2d=Viewport.MSAA_DISABLED
	get_viewport().msaa_3d=Viewport.MSAA_4X
	room.house=preload("res://nobi_study/studio_room/hearth.gd").new()
	room.data=room.house.area()
	add_child(room)
	add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.make_current()
	add_child(set_piece)
	add_child(rabbit)
	rabbit.scale=Vector3.ONE*SCALE
	_original()
	_stage()
	_ui()
	present()

func _original() -> void:
	var board:=SubViewport.new()
	board.size=GROUP.CANVAS*3
	board.transparent_bg=true
	board.disable_3d=true
	board.msaa_2d=Viewport.MSAA_4X
	board.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	add_child(board)
	original.position=GROUP.FOOT*3.
	original.scale=Vector2.ONE*3.
	board.add_child(original)
	paper.texture=board.get_texture()
	paper.offset.y=(GROUP.FOOT.y-GROUP.CANVAS.y*.5)*3.
	paper.pixel_size=SCALE/3.
	paper.shaded=false
	paper.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paper)

func _disk(radius:float,base:float,depth:float,color:String) -> void:
	var shape:=CylinderMesh.new()
	shape.height=depth
	shape.top_radius=radius
	shape.bottom_radius=radius
	shape.radial_segments=144
	var obj:=room.item(shape,Vector3(0,base-.5*depth,0),color,set_piece)
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _stage() -> void:
	add_child(bg)
	bg.layer=-10
	bg.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader:=Shader.new()
	shader.code="""shader_type canvas_item;
	void fragment(){
		vec2 uv=UV;
		float glow=max(0.,1.-length((uv-vec2(.5,.52))*vec2(1.58,1.12)));
		vec3 c=mix(vec3(.08,.24,.245),vec3(.24,.46,.437),uv.y);
		c+=vec3(.25,.22,.18)*glow;
		COLOR=vec4(c,1.);
	}"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	backdrop.material=mat
	var stars:=Node2D.new()
	bg.add_child(stars)
	stars.draw.connect(_stars.bind(stars))
	_disk(.692,-.002,.026,"ffefd3")
	_disk(.695,-.026,.008,"edb05e")
	_disk(.69,-.034,.063,"b83440")
	_disk(.691,-.096,.008,"efb561")
	_disk(.67,-.103,.022,"503333")
	for i in 88:
		var angle:=TAU*i/88.
		var center:=Vector3(sin(angle)*.691,-.064,cos(angle)*.691)
		var stripe:=room.box(center,Vector3(.023 if i%4 else .018,.004 if i%4 else .018,.002),"+ffd793",0.,set_piece)
		stripe.rotation.y=angle
		stripe.rotation.z=0. if i%4 else PI/4.
	add_child(pad)
	var template:=GROUP.new()
	var shade:=template._shadow_mesh()
	template.free()
	for i in 4:
		var shadow:=MeshInstance3D.new()
		shadow.mesh=shade
		shadow.scale=Vector3.ONE*([.71,.23,.23,.71][i] as float)
		shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shadows.append(shadow)
		pad.add_child(shadow)

func _stars(node:Node2D) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=2412
	for i in 104:
		var p:=Vector2(rng.randf_range(0,1280),rng.randf_range(0,800))
		if p.x>346 and p.x<934: continue
		var c:=Color("ffefc4",rng.randf_range(.16,.57))
		if i%7:
			node.draw_circle(p,rng.randf_range(.8,2.5),c,true,-1,true)
		else:
			var w:=rng.randf_range(4,9)
			var points:=PackedVector2Array()
			for j in 8:
				points.append(p+Vector2.from_angle(TAU*j/8.)*Vector2(1,1.32)*w*(.32 if j%2 else 1.))
			node.draw_colored_polygon(points,c)

func _text(words:String,x:float,y:float,width:float,size:int) -> Label:
	var label:=Label.new()
	hud.add_child(label)
	label.text=words
	label.position=Vector2(x,y)
	label.size=Vector2(width,40)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",Color("fff5d8"))
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return label

func _button(index:int,words:String,x:int,y:int,w:int) -> void:
	var b:=Button.new()
	b.position=Vector2(x,y)
	b.size=Vector2(w,52)
	b.text=words
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",20)
	b.pressed.connect(_act.bind(index))
	hud.add_child(b)
	controls.append(b)

func _ui() -> void:
	add_child(hud)
	title=_text("Nobi",36,19,128,42)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	version_label=_text("",176,33,150,21)
	version_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	info=_text("拖动旋转    滚轮缩放    ← → 转 45°    R 复位",39,82,504,17)
	info.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	_button(0,"待机",197,714,100)
	_button(1,"走路",307,714,100)
	_button(2,"招手",417,714,100)
	_button(3,"表情",527,714,163)
	_button(4,"转一圈",700,714,128)
	_button(5,"原画对照",838,714,134)
	_button(6,"小屋",982,714,100)
	_button(7,"暂停",1140,30,104)
	_button(8,"左视图  L",771,30,150)
	_button(9,"背面  V",932,30,194)
	tags.append(_text("原画",261,102,200,22))
	tags.append(_text("立体",819,102,200,22))
	_styles()

func _styles() -> void:
	controls[3].text="表情 · "+WORDS[mood]
	controls[4].text="停止旋转" if auto_spin else "自动旋转"
	controls[6].text="展台" if indoors else "小屋"
	controls[7].text="继续" if paused else "暂停"
	version_label.text="定稿"
	controls[9].text="正面  V" if is_equal_approx(yaw,PI) else "背面  V"
	for i in controls.size():
		var on:bool=[motion=="idle",motion=="walk",motion=="wave",false,auto_spin,compare,indoors,paused,false,is_equal_approx(yaw,PI)][i]
		var style:=StyleBoxFlat.new()
		style.set_corner_radius_all(18)
		style.bg_color=Color("ffe0a2") if on else Color("153736ed")
		style.set_border_width_all(1)
		style.border_color=Color("ffedc641")
		style.shadow_size=4
		style.shadow_color=Color("15262d29")
		var hover:=style.duplicate() as StyleBoxFlat
		hover.bg_color=Color("ffeac1")
		var b:=controls[i]
		b.add_theme_stylebox_override("normal",style)
		b.add_theme_stylebox_override("hover",hover)
		b.add_theme_stylebox_override("pressed",hover)
		b.add_theme_color_override("font_color",Color("563734") if on else Color("fff6df"))
		for prop in ["font_hover_color","font_pressed_color"]: b.add_theme_color_override(prop,Color("563734"))

func _act(i:int) -> void:
	match i:
		0,1,2:
			motion=["idle","walk","wave"][i]
			clock=0.
			paused=false
		3: mood=(mood+1)%MOODS.size()
		4:
			auto_spin=not auto_spin
			paused=false
		5:
			compare=not compare
			yaw=0.
			elevation=.045
			zoom=1.
			auto_spin=false
		6: indoors=not indoors
		7: paused=not paused
		8:
			yaw=-PI/2.
			elevation=.025
			auto_spin=false
			compare=false
			indoors=false
			motion="idle"
			mood=0
			clock=0.
			paused=true
			zoom=.88
		9:
			yaw=0. if is_equal_approx(yaw,PI) else PI
			auto_spin=false
	_styles()
	present()

func _unhandled_input(event:InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT: dragging=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(.9 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.11),.56,1.32)
	if event is InputEventMouseMotion and dragging:
		if not event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			dragging=false
			return
		auto_spin=false
		yaw+=event.relative.x*.009
		elevation=clampf(elevation+event.relative.y*.004,.025,max_elevation)
		_styles()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1,KEY_2,KEY_3: _act(event.keycode-KEY_1)
			KEY_LEFT,KEY_RIGHT:
				yaw=snappedf(yaw,PI/4.)+(PI/4. if event.keycode==KEY_RIGHT else -PI/4.)
				auto_spin=false
				elevation=.038
				_styles()
				present()
			KEY_SPACE: _act(7)
			KEY_C: _act(5)
			KEY_L: _act(8)
			KEY_V: _act(9)
			KEY_R:
				yaw=0.
				auto_spin=false
				elevation=.038
				zoom=1.
				_styles()
			KEY_ESCAPE: get_tree().quit()

func _process(delta:float) -> void:
	if not paused:
		clock+=delta
		if auto_spin: yaw+=delta*.85
		if indoors: room.tick(clock,delta,true)
	present()

func present() -> void:
	var center:=Vector3(5.83,.024,2.68) if indoors else Vector3.ZERO
	room.visible=indoors
	bg.visible=not indoors
	set_piece.visible=not indoors
	set_piece.scale=Vector3(1.53 if compare else 1.,1.,1.)
	room.night.environment.background_mode=Environment.BG_COLOR if indoors else Environment.BG_CANVAS
	room.night.environment.background_canvas_max_layer=-1
	paper.visible=compare
	for label in tags: label.visible=compare
	rabbit.position=center+Vector3.RIGHT*(.455 if compare else 0.)
	rabbit.rotation.y=yaw
	camera.size=(2.08 if compare else 1.61)*zoom
	camera.rotation.x=-elevation
	camera.position=center+Vector3.UP*.385+camera.basis.z*(2.15 if indoors else 4.)
	pose_actor(rabbit)
	_update_reference(center,rabbit.ink.cel)
	pad.position=rabbit.position
	pad.rotation.y=yaw
	shadows[0].position=Vector3(0,.001,0)
	shadows[3].visible=compare
	shadows[3].global_position=paper.position+Vector3.UP*.001
	for i in 2:
		var foot:Vector3=rabbit.parts[["left_foot","right_foot"][i]].position*SCALE
		shadows[i+1].position=Vector3(foot.x,.002,foot.z)

func _pose_cel() -> String:
	var cel:String=MOODS[mood]
	if mood==0:
		if motion=="wave" and fmod(clock,2.4)>.5 and fmod(clock,2.4)<1.86:cel="beam"
		elif fmod(clock,3.2)>2.44 and fmod(clock,3.2)<2.56:cel="blink"
	return cel

func pose_actor(actor:Node3D) -> String:
	var cel:=_pose_cel()
	var pose:Dictionary={}
	if motion=="walk":
		# 对侧手脚一起向前。半周期换脚，支撑脚始终落地。
		var step:=TAU*clock/.8
		for side in [-1.,1.]:
			var key: String="left" if side<0. else "right"
			var swing:float=side*sin(step)
			var lift:float=maxf(0.,side*cos(step))
			pose[key+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-swing*.22*lift),Vector3(0,7.*lift,swing*15.))
			pose[key+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(0,absf(swing)*2.,-swing*14.))
		var bob:=Vector3(1.25*sin(step),2.8*pow(cos(step),2.),0)
		for part in ["body","tail","head"]:
			pose[part]=Transform3D(Basis(Vector3.BACK,.02*sin(step)),bob)
	elif motion=="wave":
		var lift:=smoothstep(.18,.57,fmod(clock,2.4))*(1.-smoothstep(1.72,2.14,fmod(clock,2.4)))
		pose["right_hand"]=Transform3D(Basis.IDENTITY,Vector3(5.*sin(14.*clock),32.+3.*cos(14.*clock),45.)*lift)
		pose["head"]=Transform3D(Basis(Vector3.BACK,.058*lift),Vector3.UP*lift*2.)
	actor.animate(pose,cel,clock,motion=="walk")
	return cel

func _update_reference(center:Vector3,cel:String) -> void:
	if compare:
		var angle:=roundf(yaw/(PI/4.))*PI/4.
		var look:=Vector2(roundf(sin(angle)),roundf(cos(angle)))
		original.sample("walk" if motion=="walk" else "idle",fmod(clock/(.8 if motion=="walk" else 3.2),1.),false,false,false,look)
		original.head.get_node("Face").set_cel(cel)
		paper.position=center+Vector3.LEFT*.455
		paper.rotation.x=-elevation
