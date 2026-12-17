extends RefCounted

## 推镜使用场景本身的世界坐标。逆放沿同一条曲线退回，保留玩家原有的缩放。
const House=preload("res://mill_3d/town/landscape_house.gd")
const Plan=preload("res://mill_3d/town/plan.gd")
const Meals=preload("res://mill_3d/town/moments_meals.gd")
const VIEW:=Vector2(1280,800)
var local:=false
var phase:=0.0
var direction:=0
var aim:=Vector2.ZERO
var site: Node2D
var boat:=false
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
	_effect.shader=preload("res://mill_3d/town/focus_move.gdshader")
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


func begin(id: String,plan: Plan,land: Node2D) -> void:
	phase=0
	direction=1
	boat=id=="08"
	local=not boat and not (plan.places.has(id) and plan.places[id].kind=="入")
	site=land.get_node_or_null("Place_"+id)
	aim=plan.stop(id)
	if site is House: aim=site.interaction_point() if local else site.focus_point()
	elif id=="19": aim=site.position+Meals.MAT_AT
	elif site: aim=site.local_focus()
	_effect.set_shader_parameter("center",Vector2(.5,.644))


func advance(dt: float) -> void:
	var duration:=1.18 if site is House or boat else .98
	if direction<0: duration*=.71
	phase=clampf(phase+direction*dt/duration,0,1)


func show_frame(ui: Control,people: Node2D,party: Node2D) -> void:
	var keep:=1. if local else 1.0-smoothstep(.22,.56,phase)
	party.modulate.a=1.-smoothstep(.08,.34,phase) if site and site.key=="19" else keep
	people.modulate.a=keep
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


func end(ui: Control,people: Node2D,party: Node2D) -> void:
	direction=0
	if local and phase>=1.: return
	_copy.hide()
	_mix.hide()
	_hatch.hide()
	party.modulate.a=1
	people.modulate.a=1
	ui.field.modulate.a=1
	ui.panel.modulate.a=1
	ui.panel.position.y=0
