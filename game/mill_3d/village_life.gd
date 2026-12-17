extends RefCounted

## 门、烟和布料均以屋身上的支点定位，屋身避让镜头时随之退场。
const Kit = preload("res://mill_3d/kit.gd")
const OAK = Color("784026")
const LOG = Color("573228")
const HONEY = Color("cf8038")
const GOLD = Color("ffcc64")
const GREEN = Color("27888a")
var smoke: MultiMeshInstance3D
var fabric: MeshInstance3D
var shell: MeshInstance3D
var _leaves: Array[MeshInstance3D] = []
var _angle := 0.
var _lit := false


func hearth(parent: Node3D, at: Vector3, cloud: MultiMesh) -> void:
	smoke = MultiMeshInstance3D.new()
	smoke.name = "炊烟"
	smoke.position = at
	smoke.multimesh = cloud
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.custom_aabb = AABB(Vector3(-1.36,-.63,-1.75),Vector3(4.81,5.81,3.5))
	parent.add_child(smoke)


func delivery(delivered: bool, on: ShaderMaterial, off: ShaderMaterial) -> void:
	if delivered==_lit: return
	_lit = delivered
	shell.material_override = on if delivered else off
	if smoke: smoke.visible = delivered


func hang(parent: Node3D, k: Kit, p: Vector3, width: float, count: int) -> void:
	# 衣绳和木夹钉在原处。下摆分格，折痕沿同一块染布连续。
	k.beam(p-Vector3.RIGHT*width*.5,p+Vector3.RIGHT*width*.5,.036,.036,OAK)
	for s: float in [-1.,1.]:
		var end := p+Vector3.RIGHT*width*.5*s
		k.beam(end,end-Vector3.BACK*.23,.055,.062,LOG)
	var cloth := Kit.new()
	var dyes := [Color("bb4433"),Color("fff2ca"),GREEN,Color("ebad59"),Color("6278ac")]
	for i in count:
		var x := (i-(count-1)*.5)*width/count
		var span := minf(.58,width/count*.815)
		var drop := (.634 if count==5 else .759)+.142*(i%2)
		for s: float in [-1.,1.]:
			k.box(p+Vector3(x+s*span*.36,.016,.031),Vector3(.039,.14,.066),HONEY)
		for j in 8:
			var a := Vector3(x+span*(j/8.-.5),0,.031*sin(j*1.78))
			var b := Vector3(x+span*((j+1)/8.-.5),0,.031*sin((j+1)*1.78))
			for row in 12:
				var u := Vector3.DOWN*drop*row/12.
				var v := Vector3.DOWN*drop*(row+1)/12.
				cloth.quad(a+u,a+v,b+v,b+u,GOLD if row==10 else dyes[i])
	fabric = cloth.bake(parent)
	fabric.name = "晾晒"
	fabric.position = p+Vector3.BACK*.033
	fabric.extra_cull_margin = .2


func door(parent: Node3D,k: Kit,p: Vector3,wood: Color,baker: bool) -> void:
	k.box(p+Vector3.UP*1.32,Vector3(1.98,2.131,.129),Color("41272a"))
	# 从门缝能看到门廊内侧的木地板与昏黄炉光。
	k.box(p+Vector3(0,1.476,.074),Vector3(1.59,1.691,.034),Color("ac592a5c"))
	for i in 3:
		k.box(p+Vector3(0,.429+.111*i,.099),Vector3(1.61,.107,.026),OAK.lightened(i*.047))
	var pair := Node3D.new()
	parent.add_child(pair)
	pair.name = "门轴"
	pair.position = p+Vector3.BACK*.178
	for s: float in [-1.,1.]:
		var jamb := p+Vector3(s*.913,1.37,.116)
		k.box(jamb,Vector3(.196,2.14,.217),LOG)
		k.box(jamb+Vector3.BACK*.103,Vector3(.098,2.03,.066),OAK)
		k.box(jamb-Vector3.UP*.914,Vector3(.247,.447,.283),Color("c29772"))
		k.box(jamb-Vector3.UP*.688,Vector3(.292,.083,.312),Color("edbf87"))
		var leaf := Kit.new()
		var mid := Vector3(-s*.403,1.35,0)
		leaf.box(mid,Vector3(.796,1.94,.08),LOG)
		for j in 5:
			leaf.box(mid+Vector3((j-2)*.158,.0,.056),Vector3(.151,1.93,.051),wood.darkened(.044*(j%3)))
		var frame := Basis(Vector3.BACK,PI*.25)
		var glass := mid+Vector3(0,.536,.101)
		leaf.box(glass,Vector3(.45,.45,.083),HONEY,frame)
		leaf.box(glass+Vector3.BACK*.05,Vector3(.339,.339,.028),GREEN,frame)
		for angle: float in [-PI*.25,PI*.25]:
			leaf.box(glass+Vector3.BACK*.069,Vector3(.368,.022,.014),GOLD,Basis(Vector3.BACK,angle))
		for y: float in [.609,1.535]:
			var latch := Vector3(-s*.179,y,.099)
			leaf.box(latch,Vector3(.354,.085,.041),HONEY if baker else LOG)
			leaf.ball(latch+Vector3(-s*.146,0,.023),Vector3.ONE*.043,GOLD,6)
		leaf.ball(mid+Vector3(-s*.25,-.124,.135),Vector3.ONE*.095,GOLD)
		if baker: wheat(leaf,mid+Vector3(-s*.352,-.809,.094),s,.86)
		var board := leaf.bake(pair)
		board.position = Vector3.RIGHT*.808*s
		_leaves.append(board)


func move_door(open: bool, dt: float) -> bool:
	if _leaves.is_empty(): return false
	var target := 1.24 if open else 0.
	_angle = move_toward(_angle,target,dt*3.45)
	var turn := smoothstep(0.,1.24,_angle)*1.24
	_leaves[0].rotation.y = -turn
	_leaves[1].rotation.y = turn
	return _angle!=target


static func wheat(k: Kit,base: Vector3,s: float,f: float) -> void:
	var up := Vector3(s*.517,.868,0)
	var side := Vector3(up.y,-up.x,0)
	k.beam(base,base+up*f,.028,.027,HONEY)
	for j in 4:
		var p := base+up*f*(.41+j*.137)
		for direction: float in [-1.,1.]:
			k.cylinder(p,p+f*(side*direction*.092+up*.155),.048*f,GOLD,6,.012*f)
