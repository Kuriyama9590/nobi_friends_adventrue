extends RefCounted

## 推镜使用场景本身的世界坐标。逆放沿同一条曲线退回，保留玩家原有的缩放。
const House=preload("res://mill_town/landscape_house.gd")
const Plan=preload("res://mill_town/plan.gd")
const Meals=preload("res://mill_town/moments_meals.gd")
const VIEW:=Vector2(1280,800)
const CLOSE_ZOOM:={"13":3.1,"14":2.4,"15":2.8,"16":2.8,"20":3.1,"22":2.55,"23":3.15,"F1":2.65,"Y4":4.2,"Y2":3.2,"Y1":3.2,"Y5":3.2}
var local:=false
var phase:=0.0
var direction:=0
var aim:=Vector2.ZERO
var site: Node2D
var boat:=false
var _start:=Transform2D.IDENTITY
var _end_zoom:=4.2
var _center:=Vector2.ZERO
var _copy:=BackBufferCopy.new()
var _mix:=ColorRect.new()
var _effect:=ShaderMaterial.new()
var _hatch:=ColorRect.new()


func setup(overlay: CanvasLayer,parent: Node) -> void:
	_copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	_copy.z_index=-4090
	_copy.hide()
	overlay.add_child(_copy)
	_mix.z_index=4090
	_mix.size=VIEW
	_mix.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_effect.shader=preload("res://mill_town/focus_move.gdshader")
	_mix.material=_effect
	_mix.hide()
	overlay.add_child(_mix)
	# 登船时原河岸另有自己的世界光照和画布，在掀开帆布的一瞬换到甲板。
	var top:=CanvasLayer.new()
	top.layer=60
	parent.add_child(top)
	top.add_child(_hatch)
	_hatch.size=VIEW
	_hatch.color=Color("22464e")
	_hatch.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_hatch.hide()


func running() -> bool:
	return direction!=0


func begin(id: String,plan: Plan,land: Node2D,field: Node2D,leader: Vector2,voice: Vector2) -> void:
	phase=0
	direction=1
	_start=field.transform
	boat=id=="08"
	local=not boat and not (plan.places.has(id) and plan.places[id].kind=="入")
	site=land.get_node_or_null("Place_"+id)
	_center=Vector2(640,300)
	if site is House:
		if local:
			aim=site.interaction_point()
			_end_zoom=3.05
		else:
			aim=site.focus_point()
			_center=Vector2(640,515)
			_end_zoom=4.15
	elif boat:
		aim=site.position+Vector2(0,-24)
		_center=Vector2(640,364)
		_end_zoom=2.9
	elif id=="19":
		aim=site.position+Meals.MAT_AT
		_center=Meals.DISH+Vector2(0,76)
		_end_zoom=1./Meals.MAT_SCALE
	elif id=="21":
		# 岸边和台上都能收竿。给上扬的竿尖、浮子和原地站着的领队留出空间。
		var foot:=leader-site.position
		var top:=minf(-137,foot.y-62)
		var bottom:=maxf(66,foot.y+9)
		var left:=minf(-125,foot.x-32)
		var right:=maxf(212,foot.x+32)
		_end_zoom=minf(3.55,minf(610./(bottom-top),1220./(right-left)))
		aim=site.position+Vector2((left+right)*.5,(top+bottom)*.5)
		_center=Vector2(640,371)
	elif site:
		aim=site.local_focus()
		_end_zoom=CLOSE_ZOOM.get(id,4.1)
	else:
		aim=plan.waterside(id)+Vector2(-56 if id!="blue" else 56,-44)
		_end_zoom=3.1 if id=="boat" else 3.45
	if local and id not in ["19","21"]:
		# 把实际说话者的头顶、气泡和手边物件一起纳入取景框。
		var depth:=maxf(voice.y,leader.y)-aim.y
		var above:=maxf(94. if site is House else 282./_end_zoom,aim.y-voice.y+58.)
		var span:=maxf(absf(voice.x-aim.x),absf(leader.x-aim.x))
		_end_zoom=clampf(minf(642./(above+maxf(depth,60.)+15.),552./maxf(span,1.)),1.65,_end_zoom)
		_center.y=clampf(319.,maxf(18.+above*_end_zoom,118.+(aim.y-voice.y+58.)*_end_zoom),680.-depth*_end_zoom)
	_effect.set_shader_parameter("center",_center/VIEW)


func advance(dt: float) -> void:
	var duration:=1.18 if site is House or boat else .98
	if direction<0: duration*=.71
	phase=clampf(phase+direction*dt/duration,0,1)


func show_frame(field: Node2D,ui: Control,people: Node2D,party: Node2D) -> void:
	var push:=smoothstep(0,1.,phase)
	var pan:=smoothstep(0,.75,phase)
	var start_zoom:=_start.get_scale().x
	var magnify:=start_zoom*pow(_end_zoom/start_zoom,push)
	# 插值实物在屏幕上的位置，避免先放大地面再以高速追向目标。
	var tracking:=(_start*aim).lerp(_center,pan)
	field.scale=Vector2.ONE*magnify
	field.position=tracking-aim*magnify
	var keep:=1. if local else 1.0-smoothstep(.22,.56,phase)
	party.modulate.a=1.-smoothstep(.08,.34,phase) if site and site.key=="19" else keep
	people.modulate.a=keep
	if site is House: site.set_detail(smoothstep(.19,.58,phase))
	ui.field.visible=phase<.27
	ui.field.modulate.a=1.-smoothstep(0,.27,phase)
	ui.panel.modulate.a=smoothstep(.80,1.,phase)
	ui.panel.position.y=10*(1.-ui.panel.modulate.a)
	var dissolve:=smoothstep(.61,.98,phase)
	_copy.visible=not local and not boat and dissolve>0 and dissolve<1
	_mix.visible=_copy.visible
	if _mix.visible: _effect.set_shader_parameter("blend_in",dissolve)
	_hatch.visible=boat and phase>.54 and phase<1.
	if _hatch.visible:
		_hatch.modulate.a=smoothstep(.54,.78,phase)*(1.-smoothstep(.80,1.,phase))


func end(field: Node2D,ui: Control,people: Node2D,party: Node2D) -> void:
	direction=0
	if local and phase>=1.: return
	field.transform=_start
	_copy.hide()
	_mix.hide()
	_hatch.hide()
	party.modulate.a=1
	people.modulate.a=1
	ui.field.modulate.a=1
	ui.panel.modulate.a=1
	ui.panel.position.y=0
	if site is House: site.set_detail(0)
