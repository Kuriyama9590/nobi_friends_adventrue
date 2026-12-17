extends Node3D

## 两处外景的小样共用一片草坡。局部原点在屋子中心，南面为正门。
const Kit = preload("res://mill_3d/kit.gd")
const BLOOMS := [Color("fff5cf"),Color("ffbb3b"),Color("ff9276"),Color("f7c2dd"),Color("acbeff")]
var _rng := RandomNumberGenerator.new()
var _kit := Kit.new()
var _crowns: Array[Transform3D] = []
var _colors: Array[Color] = []


func build(mill: bool) -> void:
	_rng.seed = 39181 if mill else 95621
	var lawn := ShaderMaterial.new()
	lawn.shader = preload("res://mill_3d/meadow.gdshader")
	lawn.set_shader_parameter("mill",mill)
	if mill:
		_earth(-38.,7.25,lawn)
		_earth(10.75,38.,lawn)
		_bank(7.25,1.)
		_bank(10.75,-1.)
	else:
		_earth(-38.,38.,lawn)
	_grove(mill)
	_scatter(mill)
	_leaf_mesh()
	_kit.bake(self).name = "枝干河石与野花"
	_kit = Kit.new()


func _earth(a: float,b: float,mat: ShaderMaterial) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(b-a,70.)
	var surface := MeshInstance3D.new()
	surface.mesh = mesh
	surface.position.x = (a+b)*.5
	surface.material_override = mat
	add_child(surface)


func _pick(a: float,b: float) -> float:
	return _rng.randf_range(a,b)


func _direction(angle: float) -> Vector3:
	return Vector3(cos(angle),0.,sin(angle))


func _bank(x: float,side: float) -> void:
	# 石块跨过岸沿，顺水向前错开。轮下收回西岸护坡，留出叶片吃水的位置。
	_kit.box(Vector3(x-side*.11,-.18,0.),Vector3(.22,.355,70.),Color("847051"))
	var z := -22.
	while z<19.:
		var length_z := _pick(.16,.44)
		var clear := side>0. and z>-1.1 and z<5.1
		var radius := _pick(.14,.34)
		var edge := x+side*(-radius-.025 if clear else _pick(-.12,.05))
		var base := Vector3(edge,_pick(-.19,-.08),z)
		var stone := Color("827962").lerp(Color("d9c9a5"),_pick(.09,.93))
		_kit.ball(base,Vector3(radius,_pick(.19,.30),length_z),stone,7)
		if not clear and _rng.randf()<.54:
			var v := _pick(.063,.18)
			_kit.ball(base+Vector3(side*radius,-.145,length_z*.54),Vector3(v,v*.86,v*1.27),stone.darkened(.15),6)
		if not clear and _rng.randf()<.43:
			var at := Vector3(x-side*_pick(.19,.42),0.,z)
			_tuft(at,_pick(.27,.65))
			if _rng.randf()<.36: _flowers(at+Vector3(-side*.29,0.,.13),4)
		z += length_z*_pick(1.17,1.67)


func _grove(mill: bool) -> void:
	# 树的坐标为树根，树冠向取景框外退。东岸留一段亮草地衬出水轮。
	for point in [Vector3(-14.,5.4,-5.7),Vector3(-12.6,6.3,-11.),
			Vector3(-8.4,5.1,-12.3),Vector3(-5.,6.6,-14.8),Vector3(-1.2,5.7,-12.),
			Vector3(2.6,4.8,-14.5),Vector3(6.1,6.4,-12.9),Vector3(12.6,5.6,-8.1),
			Vector3(16.3,6.4,-5.3),Vector3(17.8,5.5,-1.6),Vector3(-12.1,4.9,1.3)]:
		_tree(point.x,point.z,point.y)
	if mill:
		_tree(-9.9,6.2,4.5)
		# 从东南侧望向轮轴时，近岸只留低矮灌木，高树退到上游。
		_tree(13.6,-3.12,4.8)
		_tree(19.4,-9.3,4.6)
		_tree(-3.1,-8.9,4.2)
		_bushes(-8.48,3.1,1.15)
		_bushes(-8.0,5.3,.73)
		_bushes(11.93,-3.6,1.17)
		_bushes(12.54,4.9,.59)
		_bushes(11.78,7.7,.54)
		_bushes(5.88,-6.4,.88)
	else:
		_tree(-7.9,4.3,4.9)
		_tree(-7.4,-6.6,5.1)
		_tree(4.3,-7.4,4.72)
		_tree(9.6,-2.1,5.3)
		_tree(12.2,3.2,4.2)
		_bushes(-5.46,3.17,.83)
		_bushes(-6.25,.4,.97)
		_bushes(5.49,-2.85,1.13)
		_bushes(7.8,.19,.68)
		_bushes(8.92,6.5,1.04)
		_bushes(5.91,4.34,.43)
		_bushes(-3.95,-5.6,1.1)


func _puff(at: Vector3,r: Vector3,tone: Color) -> void:
	_crowns.append(Transform3D(Basis.from_scale(r),at))
	_colors.append(tone)


func _leaf_mesh() -> void:
	var leaf := SphereMesh.new()
	leaf.radius = 1.
	leaf.height = 2.
	leaf.radial_segments = 16
	leaf.rings = 9
	var cluster := MultiMesh.new()
	cluster.transform_format = MultiMesh.TRANSFORM_3D
	cluster.use_colors = true
	cluster.mesh = leaf
	cluster.instance_count = _crowns.size()
	for i in _crowns.size():
		cluster.set_instance_transform(i,_crowns[i])
		cluster.set_instance_color(i,_colors[i])
	var obj := MultiMeshInstance3D.new()
	obj.name = "树冠与矮灌木"
	obj.multimesh = cluster
	var foliage := ShaderMaterial.new()
	foliage.shader = preload("res://mill_3d/meadow_leaves.gdshader")
	obj.material_override = foliage
	add_child(obj)
	_crowns.clear()
	_colors.clear()


func _tree(x: float,z: float,h: float) -> void:
	var root := Vector3(x,0.,z)
	var fork := root+Vector3(_pick(-.19,.19),h*.35,_pick(-.16,.16))
	var bark := Color("895536").lerp(Color("6a4631"),_rng.randf())
	_kit.cylinder(root-Vector3.UP*.11,fork,h*.052,bark,9,h*.032)
	var green := Color("38845d").lerp(Color("82a637"),_pick(.06,.79))
	var phase := _pick(0.,TAU)
	for i in 6:
		var direction := _direction(phase+i*2.4)
		var foot := root+direction*h*_pick(.072,.114)
		_kit.cylinder(root+Vector3.UP*h*.12,foot,h*.038,bark,6,.025)
		var end := fork+direction*_pick(.13,.23)*h+Vector3.UP*h*_pick(.18,.36)
		_kit.cylinder(fork,end,h*.031,bark.lightened(.06),7,h*.011)
		var radius := h*_pick(.20,.28)
		_puff(end,Vector3(1.,.67,.94)*radius,green.darkened(_pick(.0,.17)))
		var cap := end+Vector3.UP*radius*.43+direction*radius*.23
		var tint := green.lerp(Color("acd34c"),_pick(.11,.44))
		_puff(cap,Vector3(.84,.56,.76)*radius,tint)
		# 在枝头分出几簇叶团，露出不齐的外缘和叶团间的阴影。
		for j in 3:
			var v := _direction(phase+i*2.4+(j-1)*1.06)
			var tip := cap+v*radius*.73-Vector3.UP*radius*(.23+.16*sin(i+3.*j))
			_puff(tip,Vector3(.42,.31,.43)*radius,tint.lerp(green,.23+.26*j))
		_tuft(foot,.39)
	_puff(fork+Vector3.UP*h*.42,Vector3(.283,.19,.269)*h,green.lerp(Color("bbd551"),.38))


func _bushes(x: float,z: float,r: float) -> void:
	var root := Vector3(x,0.,z)
	var green := Color("428553").lerp(Color("8caa35"),_rng.randf())
	for i in 10:
		var off := _direction(i*2.4)*_pick(.23,1.17)*r
		var s := _pick(.36,.82)*r
		var center := root+off+Vector3.UP*s*.49
		_puff(center,Vector3(1.,.77,.96)*s,green.darkened(_pick(-.12,.19)))
		_puff(center+Vector3.UP*s*.48+off*.1,Vector3(.74,.51,.67)*s,green.lerp(Color("ccd949"),_pick(.17,.5)))
		_tuft(root+off*1.5,.29)
	_flowers(root+Vector3(.36,0.,1.34)*r,7)


func _scatter(mill: bool) -> void:
	var house := Vector2(6.9,5.) if mill else Vector2(4.45,3.6)
	for i in 580:
		var center := Vector3(_pick(-14.,16.),0.,_pick(-14.,16.))
		var x := absf(center.x)
		if x<house.x+.4 and center.z>-house.y-.33 and center.z<house.y+5.: continue
		if mill and center.x>6.95 and center.x<11.26: continue
		if center.z>house.y and absf(center.x+.73*sin((center.z-house.y)*.36))<2.04: continue
		var scale := _pick(.12,.35)
		for j in _rng.randi_range(2,5):
			var at := center+_direction(j*2.4)*_pick(.03,.49)
			_tuft(at,scale*_pick(.66,1.24))
		if _rng.randf()<.15: _flowers(center,_rng.randi_range(3,7))
		if _rng.randf()<.064:
			var r := _pick(.12,.34)
			_kit.ball(center,Vector3(r,r*.62,.81*r),Color("a09a74"),7)
	# 小径旁两簇花在近景也可见，离门口和演员的走线留出距离。
	_flowers(Vector3(-2.98,0.,10.88),9)
	_flowers(Vector3(2.89,0.,10.42),7)


func _tuft(at: Vector3,h: float) -> void:
	var green := Color("589242").lerp(Color("b9cd51"),_rng.randf())
	for j in 6:
		var angle := j*2.4+at.x
		var direction := _direction(angle)
		var base := at+direction*h*_pick(.02,.3)
		var span := _direction(angle+1.58)*h*.105
		var tip := base+Vector3.UP*h*_pick(.51,1.08)+direction*h*_pick(.23,.73)
		_kit.tri(base-span,tip,base+span,green.darkened(_pick(-.07,.22)))


func _flowers(at: Vector3,count: int) -> void:
	var paint := BLOOMS[_rng.randi_range(0,BLOOMS.size()-1)] as Color
	for i in count:
		var base := at+_direction(2.4*i)*_pick(.05,.41)
		var top := base+Vector3(_pick(-.06,.06),_pick(.16,.39),_pick(-.06,.06))
		var size := _pick(.05,.086)
		_kit.beam(base,top,.012,.013,Color("708c32"))
		_tuft(base,.17)
		var tone := paint.lerp(Color("fff4d1"),_pick(0.,.39))
		var tilt := Basis(Vector3.RIGHT,_pick(.19,.87))
		for j in 5:
			var a := j*TAU/5.+i
			var v := tilt*_direction(a)*size
			var w := tilt*_direction(a+1.57)*size*.36
			var end := top+v+Vector3.UP*size*.12
			_kit.quad(top,end-v*.43-w,end,end-v*.43+w,tone)
		_kit.ball(top,Vector3.ONE*size*.287,Color("ffbc38"),5)
