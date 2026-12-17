extends Node3D

## 脚印在院子里移动。训练场骨架在独立透明画布上采样，镜头绕行时只改变看的方向。
const Actor = preload("res://actor/actor.gd")
const Friend = preload("res://actor/actor.tscn")
const Yard = preload("res://world/yard.gd")
const METRES_PER_PIXEL := 1.35 / 211.0
# 钓台起跳时骨架也会抬高，给头顶留出空间，脚底仍距下缘 30 像素。
const CANVAS := Vector2i(288,384)
const FOOT := Vector2(CANVAS.x*.5,CANVAS.y-30.)
const SPOTS := [Vector2.ZERO,Vector2(-1.53,.49),Vector2(1.44,-.76),
	Vector2(-3.13,-.47),Vector2(2.91,.15)]
# 初次进院，队伍沿门前小路散开，左右两边的同伴略朝向中间。
const LOOK := [Vector2(.34,1.),Vector2(1.,.5),Vector2(-.57,1.),
	Vector2(1.,.56),Vector2(-1.,.21)]
var _headings := PackedVector2Array()

var leader := Vector3.ZERO
var _actors: Array[Actor] = []
var _feet: Array[Node3D] = []
var _points := PackedVector2Array()
var _steps := PackedFloat32Array()
var _bounds: Rect2
var _elapsed := 0.0
var _still := 1.0
var lit := true
var _cards: Array[Sprite3D]=[]
var _silhouettes: Array[Sprite3D]=[]
var _coats: Array[ShaderMaterial]=[]
var _pads: Array[MeshInstance3D]=[]


func build(mill: bool) -> void:
	_bounds = Rect2(-8,6.3,14.6,4.3) if mill else Rect2(-6,4.9,12,4.1)
	leader = Vector3(.8,0,7.3 if mill else 6.)
	if _actors.is_empty():
		var shadow := _shadow_mesh()
		for i in Actor.HEROES.size():
			_add_friend(i,shadow)
	_elapsed = 0.
	_still = 1.
	for i in _actors.size():
		_steps[i] = 0.
		_headings[i] = LOOK[i]
		_points[i] = Vector2(leader.x,leader.z)+SPOTS[i]
		_place(i)


func _add_friend(i: int,shadow: PlaneMesh) -> void:
	var foot := Node3D.new()
	foot.name = Actor.HEROES[i]
	add_child(foot)
	_feet.append(foot)
	_points.append(Vector2.ZERO)
	_steps.append(0.)
	_headings.append(LOOK[i])
	var board := SubViewport.new()
	board.size = CANVAS
	board.disable_3d = true
	board.transparent_bg = true
	board.msaa_2d = Viewport.MSAA_2X
	board.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	foot.add_child(board)
	var actor: Actor = Friend.instantiate()
	actor.set_hero(Actor.HEROES[i])
	actor.position = FOOT
	board.add_child(actor)
	_actors.append(actor)
	var card := Sprite3D.new()
	card.texture = board.get_texture()
	card.pixel_size = METRES_PER_PIXEL*Yard.RATIO[i]
	card.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	card.shaded = false
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 精灵的局部 Y 向上，骨架的脚底距画布下沿还留了跑步用的空白。
	card.offset.y = FOOT.y-CANVAS.y*.5
	card.position.y = .012
	foot.add_child(card)
	var coat:=ShaderMaterial.new()
	coat.shader=preload("res://mill_3d/fur.gdshader")
	coat.set_shader_parameter("drawing",board.get_texture())
	coat.set_shader_parameter("fruit",actor.hero=="Yesbi")
	card.material_override=coat
	_cards.append(card)
	_coats.append(coat)
	# 只有背光投影用这一张竖直的剪影。照明方向与取景方向彼此独立。
	var shape:=Sprite3D.new()
	shape.texture=card.texture
	shape.offset=card.offset
	shape.pixel_size=card.pixel_size
	shape.alpha_cut=SpriteBase3D.ALPHA_CUT_DISCARD
	shape.alpha_scissor_threshold=.43
	shape.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	foot.add_child(shape)
	_silhouettes.append(shape)
	var patch := MeshInstance3D.new()
	patch.mesh = shadow
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.position.y = .011
	patch.scale = Vector3.ONE*Yard.RATIO[i]
	foot.add_child(patch)
	_pads.append(patch)


func blend(enabled:bool) -> void:
	lit=enabled
	for i in _cards.size():
		_cards[i].material_override=_coats[i] if lit else null
		_silhouettes[i].visible=lit


func face_view(yaw:float,tilt:float,sun:Vector3) -> void:
	var light:=Vector3(sun.x,0.,sun.z).normalized()
	for i in _cards.size():
		_coats[i].set_shader_parameter("sunlight",light)
		var card:=_cards[i]
		card.rotation=Vector3(-maxf(0.,tilt-.81),yaw,0.)
		card.scale.y=1./cos(minf(.81,tilt))
		_silhouettes[i].rotation.y=atan2(light.x,light.z)
		_silhouettes[i].position=-light*.081
		_silhouettes[i].scale.x=.91


func _shadow_mesh() -> PlaneMesh:
	var ramp := Gradient.new()
	ramp.offsets = [0.,.34,.68,1.]
	ramp.colors = [Color("3c2735ba"),Color("42273896"),Color("4a294539"),Color("311f1c00")]
	var fade := GradientTexture2D.new()
	fade.gradient = ramp
	fade.width = 96
	fade.height = 96
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(.5,.5)
	fade.fill_to = Vector2(1,.5)
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_texture = fade
	ink.render_priority = -2
	var patch := PlaneMesh.new()
	patch.size = Vector2(1.42,.93)
	patch.material = ink
	return patch


func _place(i: int) -> void:
	_feet[i].position = Vector3(_points[i].x,0.,_points[i].y)


func advance(delta: float,motion: Vector2,running: bool,yaw: float) -> void:
	if _actors.is_empty() or not is_node_ready(): return
	_elapsed += delta
	var speed := 3.95 if running else 2.05
	var old := _points.duplicate()
	_points[0] = (old[0]+motion.limit_length()*speed*delta).clamp(_bounds.position,_bounds.end)
	_still = _still+delta if old[0].is_equal_approx(_points[0]) else 0.
	var follow := 1.-smoothstep(.35,.9,_still)
	for i in range(1,_points.size()):
		var target: Vector2 = _points[0]+SPOTS[i]
		target = target.clamp(_bounds.position,_bounds.end)
		var next := old[i].lerp(target,follow*(1.-exp(-delta*(6.8-i*.65))))
		_points[i] = old[i].move_toward(next,speed*1.35*delta)
	if _still<1.:
		for _pass_index in 6:
			for i in range(1,_points.size()):
				for j in i: _give_way(i,j)
	for i in _actors.size():
		_points[i] = old[i].move_toward(_points[i],speed*2.2*delta)
		_place(i)
		var travel:=_points[i]-old[i]
		if travel.length()>.0005: _headings[i]=travel.normalized()
		_animate(i,travel.rotated(yaw),running and _still==0.,yaw)
		var actor:=_actors[i]
		_coats[i].set_shader_parameter("head",actor.head.global_position)
		_coats[i].set_shader_parameter("belly",actor.body.global_position)
		var lift:=maxf(0.,FOOT.y-actor.body.global_position.y-45.)
		_pads[i].scale=Vector3.ONE*Yard.RATIO[i]*(1.+.004*lift)
		_pads[i].transparency=clampf(lift*.025,0.,.72)
	leader = _feet[0].position


func _give_way(i: int,j: int) -> void:
	# 靠墙时沿着墙边让开。伙伴互让半步，领队的脚底只由玩家控制。
	var gap := .67*(Yard.RATIO[i]+Yard.RATIO[j])
	var away := _points[i]-_points[j]
	var overlap := gap-away.length()
	if overlap<=.0001: return
	if away.is_zero_approx(): away = SPOTS[i]
	var direction := away.normalized()
	var free := _points[i]+direction*overlap
	if free!=free.clamp(_bounds.position,_bounds.end):
		var along := direction.sign()
		var inside := (_bounds.get_center()-_points[i]).sign()
		if absf(direction.x)>.707:
			along = Vector2(0,along.y if along.y!=0 else inside.y)
		else:
			along = Vector2(along.x if along.x!=0 else inside.x,0)
		direction = (direction+along*.6).normalized()
	var offset := direction*overlap*(.55 if j else 1.)
	_points[i] = (_points[i]+offset).clamp(_bounds.position,_bounds.end)
	if j: _points[j] = (_points[j]-offset).clamp(_bounds.position,_bounds.end)


func _animate(i: int,step: Vector2,running: bool,yaw: float) -> void:
	var actor := _actors[i]
	if step.length() < .0005:
		var heading:=_headings[i].rotated(yaw)
		var face:=Vector2.from_angle(roundf(heading.angle()/(PI*.25))*PI*.25).round()
		actor.sample("idle",fposmod(_elapsed*.49+i*.13,1.),false,false,false,face)
		return
	# 保留河岸版八向转身的余量，走斜线时不在相邻两个方向间切换。
	var face := step.sign()
	if absf(step.y)<absf(step.x)*(.50 if actor.facing.y==0 else .34):
		face.y = 0.
	elif absf(step.x)<absf(step.y)*(.50 if actor.facing.x==0 else .34):
		face.x = 0.
	var stride := Actor.Gait.length_per_cycle(actor.hero,running)*METRES_PER_PIXEL*Yard.RATIO[i]
	_steps[i] = fposmod(_steps[i]+step.length()/stride,1.)
	actor.sample("run" if running else "walk",_steps[i],false,false,false,face)
