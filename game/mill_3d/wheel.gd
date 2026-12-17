extends Node3D

## 靠西岸的下击式水轮。渠水自北向南，最低一片斗板沿 +Z 行进。
const Kit = preload("res://mill_3d/kit.gd")
const HUB := Vector3(8.02,1.55,2.0)
const SURFACE := -0.32
const RADIUS := 2.18
const PADDLES := 24
const PITCH := TAU/PADDLES
const SPEED := 0.54
const OAK := Color("a46136")
const END := Color("74402d")
const IRON := Color("474044")
const BRASS := Color("d29452")
const STONE := Color("807873")
const DROPS := 48

var rotor := Node3D.new()
var speed := SPEED
var _angle := 0.
var _flow_time := 0.
var _wash := ShaderMaterial.new()
var _spray := MultiMesh.new()


func build() -> void:
	var frame := Kit.new()
	_bearings(frame)
	frame.bake(self)
	add_child(rotor)
	rotor.position = HUB
	var wheel := Kit.new()
	_joinery(wheel)
	wheel.bake(rotor)
	_water()
	advance(0.,true)


func _joinery(k: Kit) -> void:
	# 两只木箍之间用穿榫固定斗板。轮轴、轮辐、铆钉和斗板全都绕同一根轴转。
	k.cylinder(Vector3.LEFT*1.18,Vector3.RIGHT*.74,.155,END,12)
	for sign_x: float in [-1.,1.]:
		var axis := Vector3.RIGHT*sign_x
		k.cylinder(axis*.23,axis*.525,.317,END,16)
		k.cylinder(axis*.45,axis*.55,.338,IRON,16)
		k.cylinder(axis*.55,axis*.595,.236,BRASS,16,.195)
		for i in 8:
			var turn := Basis(Vector3.RIGHT,PITCH*i*3.)
			var foot := turn.y
			k.box(axis*.391+foot*1.01,Vector3(.132,1.68,.141),OAK,turn)
			k.box(axis*.391+foot*1.56,Vector3(.155,.085,.153),IRON,turn)
			k.cylinder(axis*.545+foot*.257,axis*.581+foot*.257,.033,BRASS,6)
	for i in PADDLES:
		var a := PITCH*i
		var joint := Basis(Vector3.RIGHT,a)
		var mid := Basis(Vector3.RIGHT,a+PITCH*.5)
		var tint := sin(i*18.7)*.059
		var wood := OAK.lightened(.09+tint)
		# 每斗有浅底、挡水板和深色受水边。叶尖离水时能从板缝间看到后轮。
		k.box(mid.y*1.823,Vector3(.865,.066,.465),END.lightened(tint),mid)
		k.box(joint.y*1.985,Vector3(1.02,.33,.066),wood,joint)
		k.box(joint.y*(RADIUS-.025),Vector3(1.04,.05,.084),END.lightened(tint),joint)
		for s: float in [-1.,1.]:
			var outer := Vector3.RIGHT*s
			var center := outer*.433
			k.box(center+mid.y*1.857,Vector3(.142,.258,.49),OAK.lightened(tint),mid)
			k.box(center+mid.y*1.98,Vector3(.153,.052,.534),END,mid)
			k.box(center+mid.y*1.739,Vector3(.15,.043,.462),wood,mid)
			k.box(outer*.51+mid.y*1.83,Vector3(.024,.058,.487),IRON,mid)
			k.cylinder(outer*.516+mid.y*1.83,outer*.549+mid.y*1.83,.04,BRASS,7,.033)


func _bearings(k: Kit) -> void:
	# 里端嵌进磨坊东墙。外端只占近岸水槽边的一对石脚。
	var wall := Vector3(6.91,HUB.y,HUB.z)
	k.box(wall,Vector3(.18,.95,1.15),END)
	for i in 12:
		var face := Basis(Vector3.RIGHT,TAU*i/12.)
		k.box(wall+Vector3.RIGHT*.125+face.y*.411,Vector3(.24,.201,.213),
			STONE.lightened(.065*(i%4)),face)
	k.cylinder(wall,wall+Vector3.RIGHT*.28,.306,IRON,16)
	k.cylinder(wall+Vector3.RIGHT*.28,wall+Vector3.RIGHT*.32,.245,BRASS,16)
	var axle := Vector3(8.767,HUB.y,HUB.z)
	for side: float in [-1.,1.]:
		var foot := Vector3(axle.x,0.,HUB.z+side*.672)
		k.box(foot+Vector3.DOWN*.725,Vector3(.318,.86,.381),Color("476365"))
		k.box(foot+Vector3.DOWN*.254,Vector3(.34,.22,.415),Color("676655"))
		k.box(foot+Vector3.DOWN*.112,Vector3(.364,.134,.444),STONE)
		var seat := axle+Vector3(0.,-.162,.114*side)
		k.beam(foot+Vector3.DOWN*.072,seat,.168,.176,END)
		k.box(foot+Vector3.UP*.019,Vector3(.202,.164,.235),IRON)
		k.box(foot+Vector3.UP*.099,Vector3(.211,.035,.245),BRASS.darkened(.19))
		k.cylinder(seat+Vector3(.093,-.03,.17*side),
			seat+Vector3(.138,-.03,.17*side),.04,BRASS,7)
	k.box(axle+Vector3.DOWN*.203,Vector3(.218,.178,.808),OAK)
	k.cylinder(axle+Vector3.LEFT*.15,axle+Vector3.RIGHT*.098,.263,IRON,12)
	k.cylinder(axle+Vector3.RIGHT*.099,axle+Vector3.RIGHT*.135,.214,BRASS,12,.197)
	k.cylinder(axle+Vector3.RIGHT*.135,axle+Vector3.RIGHT*.169,.149,Color("396463"),12)
	k.cylinder(axle+Vector3.RIGHT*.169,axle+Vector3.RIGHT*.19,.076,BRASS,6)


func _water() -> void:
	var foam := MeshInstance3D.new()
	var patch := PlaneMesh.new()
	patch.size = Vector2(2.5,7.8)
	foam.mesh = patch
	foam.position = Vector3(8.50,SURFACE+.035,3.95)
	_wash.shader = preload("res://mill_3d/wheel_wake.gdshader")
	_wash.render_priority = -1
	foam.material_override = _wash
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foam)

	var beads := MultiMeshInstance3D.new()
	var bead := SphereMesh.new()
	bead.radius = 1.
	bead.height = 2.
	bead.radial_segments = 5
	bead.rings = 2
	var cool := StandardMaterial3D.new()
	cool.albedo_color = Color("d0f9ec")
	cool.roughness = .24
	bead.material = cool
	_spray.transform_format = MultiMesh.TRANSFORM_3D
	_spray.mesh = bead
	_spray.instance_count = DROPS
	beads.multimesh = _spray
	beads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beads)


func advance(delta: float,active: bool) -> void:
	speed = move_toward(speed,SPEED if active else 0.,(.42 if active else .22)*delta)
	_angle = fposmod(_angle+speed*delta,TAU)
	rotor.rotation.x = -_angle
	_flow_time = fposmod(_flow_time+delta,8192.)
	var strength := speed/SPEED
	var reach := acos((HUB.y-SURFACE)/RADIUS)
	# 叶尖与下游水线相交时径向角为 PI - reach。每片木斗离水都带起一小阵水花。
	var pulse := fposmod((_angle+PI-reach)/PITCH,1.)
	_wash.set_shader_parameter("clock",_flow_time)
	_wash.set_shader_parameter("strength",strength)
	_wash.set_shader_parameter("phase",pulse)
	_spray.visible_instance_count = DROPS if speed>0. else 0
	if speed<=0.: return
	var origin := Vector3(HUB.x,SURFACE,HUB.z+RADIUS*sin(reach))
	for i in DROPS:
		var t := fposmod(pulse-fposmod(.618*i,1.)*.69,1.)
		var x := .47*sin(i*5.3)
		var pos := origin+Vector3(x*(1.+t*.37),(.32+.62*absf(x))*t*(1.-t)*strength,
			(.26+sin(i*7.1)*.56)*t+.08*cos(i*3.3))
		var r := (.009+.003*(i%5))*strength*sin(t*PI)
		_spray.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(r,1.55*r,r)),pos))
