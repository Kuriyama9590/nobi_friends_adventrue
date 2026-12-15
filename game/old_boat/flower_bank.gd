extends Node2D

## 苹果园西南的野花坡。花茎和草叶共用脚下压力，粉蝶会避让路过的伙伴。
const Party = preload("res://old_boat/party.gd")
const Meadow = preload("res://old_boat/meadow.gd")
const VIEW := Rect2(3540,2070,980,585)
const PETALS := [Color("fffce3"),Color("ffe385"),Color("f1bcdb"),Color("e5ddff")]
const WINGS := [Color("fffbd7"),Color("f6ac46"),Color("99d8f4")]
var _flight := Node2D.new()
var _flowers := PackedVector2Array()
var _butterflies := PackedVector2Array()
var _speeds := PackedVector2Array()
var _time := 0.0
var _resting := false


func seed_patch(meadow: Meadow) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 104833
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var roots := PackedVector2Array()
	var triangles := PackedInt32Array()
	for clump in 30:
		var center := Vector2(4060,2408)+Vector2.from_angle(clump*2.41)*Vector2(361,145)*sqrt(clump/30.0)
		var tint: Color = PETALS[clump%PETALS.size()]
		for j in rng.randi_range(10,25):
			var foot := center+Vector2(rng.randfn(0,38),rng.randfn(0,19))
			if not meadow.meadow_at(foot): continue
			var head := foot+Vector2(rng.randf_range(-9,9),-rng.randf_range(12,31))
			_flowers.append(head)
			var first := points.size()
			points.append_array([foot-Vector2.RIGHT,foot+Vector2.RIGHT,head-Vector2(0.6,0),head+Vector2(0.6,0)])
			colors.append_array([Color("486736"),Color("608336"),Color("9cb658"),Color("aec665")])
			triangles.append_array([first,first+1,first+2,first+2,first+1,first+3])
			var radius := rng.randf_range(3.0,8.1)
			var light := tint.darkened(rng.randf_range(0,0.14))
			# 外瓣与花芯共用扇心，侧面略微压扁。
			for ring in 2:
				var origin := points.size()
				points.append(head)
				colors.append(Color("e28729") if ring else light.darkened(0.26))
				for i in 12:
					var d := Vector2.from_angle(TAU*i/12+j)*Vector2(1,0.66)
					var r := 0.35 if ring else (1.0 if i%2 else 0.51)
					points.append(head+d*radius*r)
					colors.append(Color("ffd159") if ring else light)
					triangles.append_array([origin,origin+i+1,origin+(i+1)%12+1])
			for i in points.size()-first: roots.append(foot)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_TEX_UV] = roots
	data[Mesh.ARRAY_INDEX] = triangles
	var patch := MeshInstance2D.new()
	patch.mesh = ArrayMesh.new()
	patch.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	patch.material = meadow.wind_material()
	add_child(patch)
	_flight.z_index = 3194
	_flight.draw.connect(_flutter)
	add_child(_flight)
	for i in 14:
		_butterflies.append(_flowers[i*19%_flowers.size()]-Vector2(0,34))
		_speeds.append(Vector2.ZERO)


func advance(delta: float,party: Party,area: Rect2) -> void:
	visible = not party.indoor and area.intersects(VIEW)
	if not visible: return
	_time += delta
	_resting = party.still > 1.25 and VIEW.grow(-70).has_point(party.leader.position)
	for i in _butterflies.size():
		var t := _time+i*4.3
		var at := _butterflies[i]
		var home := _flowers[(i*19+int(t/4.3)*17)%_flowers.size()]
		var target := home+Vector2(31*sin(t*1.6),-30-20*cos(t*2.4))
		var perch := _resting and i == 0
		if perch:
			var yesbi := party.actors[4]
			target = to_local(yesbi.head.to_global(Vector2(0,-111)))+Vector2(0,2*sin(t))
		var pull := (target-at).limit_length(85)*6.4
		if not perch:
			for actor in party.actors:
				var d := at-(actor.position-Vector2(0,50))
				if party.walking:
					pull += (d.normalized()+Vector2(0,-0.8))*1100*(1-smoothstep(12,137,d.length()))
				else:
					pull += d.normalized()*1430*(1-smoothstep(31,76,d.length()))
		_speeds[i] = (_speeds[i]+pull*delta)*exp(-delta*3.65)
		_butterflies[i] += _speeds[i]*delta
	_flight.queue_redraw()


func _flutter() -> void:
	for i in _butterflies.size():
		var at := _butterflies[i]
		var angle := clampf(_speeds[i].x*0.005,-0.58,0.58)
		var slow := _resting and i == 0 and _speeds[i].length() < 12
		var opening := 0.24+0.76*absf(cos(_time*(3 if slow else 16)+i*4.3))
		var dye: Color = WINGS[i%WINGS.size()]
		_flight.draw_set_transform(at,angle)
		_flight.draw_line(Vector2(0,-3),Vector2(0,5),Color("573a35"),1.9,true)
		for side in [-1,1]:
			_flight.draw_set_transform(at,angle,Vector2(side*opening,1))
			_flight.draw_colored_polygon([Vector2.ZERO,Vector2(6,-8),Vector2(13,-9),Vector2(11,-2),Vector2(7,1),Vector2(8,5),Vector2(4,7),Vector2(0,4)],Color("463935"))
			_flight.draw_colored_polygon([Vector2.ZERO,Vector2(6,-7),Vector2(11,-8),Vector2(9,-2),Vector2(5,1),Vector2(7,5),Vector2(4,6),Vector2(0,3)],dye)
			_flight.draw_circle(Vector2(7,-4),1.2,Color.WHITE)
	_flight.draw_set_transform(Vector2.ZERO)
