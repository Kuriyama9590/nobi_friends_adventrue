extends Node2D

## 同一个叶片从枝头飘落。落地时受脚步扰动，入水时把冲量交给水面，随后随流速漂移。
const Paths = preload("res://old_boat/footpaths.gd")
const Bank = Paths.Bank
const Skiff = preload("res://old_boat/skiff.gd")
const Palette := [Color("b6b446"),Color("deb34e"),Color("aec454"),Color("f1cf76"),Color("c08238")]
const MOUTH := Vector2(1851,2008)
const MAX_WAVES := 12
const INTERVAL := 1.0/30

class Leaf:
	var at := Vector2.ZERO
	var speed := Vector2.ZERO
	var z := 0.0
	var lift := 0.0
	var age := 0.0
	var spin := 0.0
	var angle := 0.0
	var afloat := false
	var dye: Color
	var size := 1.0


var water: ShaderMaterial
var hull := Transform2D.IDENTITY
var _leaves: Array[Leaf] = []
var _waves := PackedVector4Array()
var _seeds := PackedVector2Array()
var _clock := 0.0
var _accum := 0.0
var _random := RandomNumberGenerator.new()
var _visible := Rect2()
var _previous := Vector2.INF
var _splash_wait := 0.0
var _flow := 0.0
var _flow_time := 0.0
var _spray := 0.0
var _air := Node2D.new()


func setup(plants: Array[Node2D]) -> void:
	_random.seed = 4183
	for tree in plants: _seeds.append(tree.position)
	_air.draw.connect(_draw_air)
	_air.z_index = 3195
	add_child(_air)
	for i in 112:
		var item := Leaf.new()
		_drop(item,i)
		item.z *= _random.randf()
		_leaves.append(item)


func _drop(item: Leaf, i: int) -> void:
	# 一部分从河畔与湖边飘入画面，另一些从实际树冠落下。
	var y := _random.randf_range(112,2930)
	if i%4 == 0:
		item.at = Vector2(Bank.bank_x(y)+_random.randf_range(-95,100),y)
	elif i%7 == 0:
		item.at = Bank.LAKE+Vector2.from_angle(y)*Bank.RADII*0.84
	else:
		item.at = _seeds[_random.randi_range(0,_seeds.size()-1)]+Vector2(_random.randf_range(-85,85),-8)
	item.z = _random.randf_range(116,215)
	item.speed = Vector2(_random.randf_range(3,31),9)
	item.lift = -24
	item.age = 0
	item.afloat = false
	item.angle = y
	item.spin = _random.randf_range(-3.3,3.3)
	item.dye = Palette[i%Palette.size()]
	item.size = _random.randf_range(0.61,1.23)


func wet(p: Vector2) -> bool:
	if p.x < 0: return ((p-Bank.LAKE)/Bank.RADII).length_squared() < 1
	if Paths.NORTH.has_point(p) or Paths.SOUTH.has_point(p): return false
	var local := hull.affine_inverse()*p
	if Rect2(-295,-128,593,280).has_point(local) or Skiff.BOARDING.has_point(local): return false
	return p.x > Bank.bank_x(p.y) and p.x < Bank.east_x(p.y)


func ripple(at: Vector2,strength := 1.0) -> void:
	if not wet(at): return
	if _waves.size() >= MAX_WAVES: _waves.remove_at(0)
	_waves.append(Vector4(at.x,at.y,0,strength))


func advance(delta: float,party,area: Rect2,sluice: bool) -> void:
	visible = not party.indoor
	if party.indoor:
		_previous = Vector2.INF
		return
	_accum += delta
	if _accum < INTERVAL: return
	_visible = area.grow(250)
	var dt := minf(_accum,0.08)
	_accum = 0.0
	_clock += dt
	_splash_wait -= dt
	_flow = move_toward(_flow,float(sluice),dt*1.65)
	_flow_time += _flow*dt
	_spray -= dt
	if _flow > 0.12 and _spray < 0:
		_spray = 0.24
		ripple(MOUTH+Vector2(_random.randf_range(0,35),_random.randf_range(-8,8)),_flow*0.95)
	var lead: Vector2 = party.leader.position
	if _previous.is_finite() and lead.distance_to(_previous) > 0.5 and _splash_wait <= 0:
		for side in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
			var at: Vector2 = lead+side*49
			if wet(at):
				ripple(at,0.47)
				_splash_wait = 0.34
				break
	_previous = lead
	for i in _leaves.size():
		var leaf := _leaves[i]
		if not _visible.has_point(leaf.at):
			leaf.age += dt
		else:
			_move_leaf(leaf,dt,party)
		if leaf.age > 13: _drop(leaf,i)
	_update_water(dt)
	queue_redraw()
	_air.queue_redraw()


func _move_leaf(leaf: Leaf,dt: float,party) -> void:
	leaf.age += dt
	var phase := 1.2*_clock-leaf.at.dot(Vector2(0.006,0.002))
	if leaf.z > 0:
		var wind := Vector2(24,10)*(1+0.74*sin(phase))+Vector2(24*cos(leaf.angle),14*sin(leaf.angle))
		leaf.speed = leaf.speed.lerp(wind,1-exp(-dt*3.4))
		leaf.lift += (-108-2.9*leaf.lift+26*sin(leaf.angle*2))*dt
		leaf.angle += (leaf.spin+0.73*sin(phase))*dt
		leaf.z = maxf(0,leaf.z+leaf.lift*dt)
		leaf.at += leaf.speed*dt
		if leaf.z <= 0:
			leaf.afloat = wet(leaf.at)
			if leaf.afloat: ripple(leaf.at,0.55*leaf.size)
	elif leaf.afloat:
		var flow := Vector2(5.2,1.4) if leaf.at.x < 0 else Vector2(1.6,18)
		var jet := 1.0-smoothstep(16,375,leaf.at.distance_to(MOUTH))
		flow += Vector2(28,83)*jet*_flow
		leaf.speed = leaf.speed.lerp(flow+Vector2(3*sin(phase),1.1*cos(phase)),1-exp(-dt*2.4))
		leaf.angle += (0.35*sin(phase)+jet*_flow*2.6)*dt
		leaf.at += leaf.speed*dt
		leaf.afloat = wet(leaf.at)
	elif party.walking:
		for actor in party.actors:
			var gap: Vector2 = leaf.at-actor.position
			if gap.length_squared() < 42*42:
				leaf.speed = gap.normalized()*67
				leaf.lift = 61
				leaf.z = 1
				break


func _update_water(dt: float) -> void:
	for j in range(_waves.size()-1,-1,-1):
		var wave := _waves[j]
		wave.z += dt
		if wave.z > 1.95: _waves.remove_at(j)
		else: _waves[j] = wave
	if water:
		water.set_shader_parameter("gate_time",_flow_time)
		water.set_shader_parameter("gate",_flow)
		water.set_shader_parameter("wave_count",_waves.size())
		if not _waves.is_empty():
			var data := _waves.duplicate()
			data.resize(MAX_WAVES)
			water.set_shader_parameter("impulses",data)


func _draw() -> void:
	for leaf in _leaves:
		if not _visible.has_point(leaf.at): continue
		if leaf.z <= 0:
			_paint(self,leaf)
		else:
			var p := leaf.at+Vector2(0.31,0.09)*leaf.z
			draw_line(p-Vector2(4,0),p+Vector2(4,0),Color(0.13,0.17,0.09,0.18),3,true)


func _draw_air() -> void:
	for leaf in _leaves:
		if leaf.z > 0 and _visible.has_point(leaf.at): _paint(_air,leaf)


func _paint(layer: Node2D,leaf: Leaf) -> void:
	var turn := 0.62 if leaf.z <= 0 else 0.16+absf(sin(leaf.angle*1.36))*0.84
	layer.draw_set_transform(leaf.at-Vector2(0,leaf.z),leaf.angle,Vector2(1,turn)*leaf.size)
	var shade := leaf.dye
	shade.a = smoothstep(0,0.4,leaf.age)*(1.0-smoothstep(10,13,leaf.age))
	layer.draw_colored_polygon([Vector2(-7,0),Vector2(-2,-3),Vector2(4,-2),Vector2(9,0),Vector2(1,4),Vector2(-4,3)],shade)
	layer.draw_line(Vector2(-8,1),Vector2(6,0),shade.darkened(0.4),1.1,true)
	layer.draw_set_transform(Vector2.ZERO)
