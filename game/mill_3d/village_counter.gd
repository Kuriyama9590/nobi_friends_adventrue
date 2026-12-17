extends Node3D

## 只读取原互动状态。没触发、取消和重访时，同一套道具回到相应的台面位置。
const Kit = preload("res://mill_3d/kit.gd")
const GOLD := Color("ffb631")
const MILK := Color("fff1bc")
const CRUST := Color("d67a28")
const OAK := Color("6e3426")
const RED := Color("d64432")
const IRON := Color("829696")
const PAN := Vector3(0,.27,0)
var _id: String
var _food: Array[MeshInstance3D] = []
var _bags: Array[MeshInstance3D] = []
var _cake: MeshInstance3D
var _fruit: MeshInstance3D
var _wrap: MeshInstance3D
var _turner: MeshInstance3D
var _syrup: MeshInstance3D
var _state := -1


func build(id: String) -> void:
	_id = id
	name = "柜台演出"
	match id:
		"11": _stove()
		"14": _coins()
		"15": _chestnuts()
		"16": _bell()
	idle({})


func _stove() -> void:
	var k := Kit.new()
	k.cylinder(Vector3.DOWN*.017,Vector3.UP*.017,.467,MILK,32)
	k.cylinder(Vector3.DOWN*.021,Vector3.DOWN*.016,.467,Color("f0af47"),32)
	for i in 25:
		var at := Vector3(cos(i*2.4),0,sin(i*2.4))*sqrt(i)*.086
		k.cylinder(at+Vector3.DOWN*.021,at+Vector3.DOWN*.026,.017+(i%4)*.01,CRUST,7)
		k.ball(at+Vector3.UP*.018,Vector3(.015,.009,.015),Color("f1c47d"),5)
	_cake = k.bake(self)
	k = Kit.new()
	for i in 4:
		var p := Vector3((i-1.5)*.145,.0,0)
		k.ball(p,Vector3(.076,.051,.172),RED)
		k.ball(p+Vector3.UP*.013,Vector3(.061,.053,.145),MILK)
	_fruit = k.bake(self)
	k = Kit.new()
	k.cylinder(Vector3.LEFT*.398,Vector3.RIGHT*.398,.142,Color("f3b645"),20)
	k.cylinder(Vector3.LEFT*.405,Vector3.RIGHT*.405,.109,MILK,18)
	k.beam(Vector3(-.374,.114,.085),Vector3(.365,.114,.085),.019,.021,CRUST)
	for i in 7:
		k.ball(Vector3((i-3)*.101,.139,.019*sin(2.*i)),Vector3(.018,.006,.027),CRUST,5)
	_wrap = k.bake(self)
	k = Kit.new()
	k.cylinder(Vector3.LEFT*.412,Vector3.RIGHT*.412,.069,RED,12)
	_syrup = k.bake(_wrap)
	k = Kit.new()
	k.box(Vector3.ZERO,Vector3(.33,.021,.31),IRON)
	k.beam(Vector3.LEFT*.1,Vector3(-.57,.21,.0),.048,.037,IRON)
	k.cylinder(Vector3(-.51,.18,0),Vector3(-.94,.38,0),.051,OAK,9,.067)
	k.cylinder(Vector3(-.51,.18,0),Vector3(-.54,.194,0),.06,GOLD,9)
	_turner = k.bake(self)
	var bowl := Vector3(-1.32,0.,.0)
	k = Kit.new()
	k.cylinder(bowl,bowl+Vector3.UP*.246,.179,Color("318787"),14,.321)
	k.cylinder(bowl+Vector3.UP*.246,bowl+Vector3.UP*.279,.326,MILK,14)
	k.cylinder(bowl+Vector3.UP*.279,bowl+Vector3.UP*.286,.268,Color("ebc884"),14)
	k.bake(self)


func _cook(mode: String,age: float,apple: bool) -> void:
	var spread := smoothstep(0.,.7,age) if mode=="pour" else 0. if mode=="stove" else 1.
	var flip := clampf(age/.74,0.,1.) if mode=="flip" else 1. if mode in ["roll","baked"] else 0.
	var roll := smoothstep(.14,1.58,age) if mode=="roll" else 1. if mode=="baked" else 0.
	var arc := flip*(1.-flip)*4.
	_cake.visible = spread>.01 and roll<.988
	_cake.position = PAN+Vector3(0,.029+.648*arc,-.208*roll)
	_cake.rotation.x = PI*flip
	_cake.scale = Vector3(maxf(.01,spread),1.,maxf(.01,spread*(1.-roll)))
	_fruit.visible = apple and flip>.89 and roll<.56
	_fruit.position = PAN+Vector3(0,.102+.184*(1.-smoothstep(.89,1.,flip)),.024)
	_turner.visible = mode!=""
	_turner.position = PAN+Vector3(-.748+.592*arc,.044+.242*arc,.029)
	_turner.rotation.z = arc*.49
	_wrap.visible = roll>.01
	_wrap.position = PAN+Vector3(0,.051+.102*roll,.344-.456*roll)
	_wrap.rotation.x = -TAU*roll
	_wrap.scale = Vector3(1.,.26+.74*roll,.26+.74*roll)
	_syrup.visible = apple


func _coins() -> void:
	var k := Kit.new()
	k.cylinder(Vector3.ZERO,Vector3.UP*.058,.143,CRUST,14)
	k.cylinder(Vector3.UP*.058,Vector3.UP*.069,.136,GOLD,14)
	k.box(Vector3(0,.071,0),Vector3(.064,.008,.064),OAK,Basis(Vector3.UP,PI*.25))
	_copies(k,5,_food)


func _copies(k: Kit,n: int,target: Array[MeshInstance3D]) -> void:
	var first := k.bake(self)
	target.append(first)
	for i in range(1,n):
		var item := first.duplicate() as MeshInstance3D
		add_child(item)
		target.append(item)


func _change(done: bool,age: float) -> void:
	for i in 5:
		var change := done and i>1
		var s := smoothstep(.09*(4-i),.56+.09*(4-i),age) if change else 0.
		var p := Vector3(-.197,.071*i,-.121)
		var q := Vector3((i-3)*.327,0.,.251)
		_food[i].position = p.lerp(q,s)+Vector3.UP*(.38*sin(s*PI))
		_food[i].rotation.z = .49*sin(PI*s)


func _chestnuts() -> void:
	var k := Kit.new()
	k.ball(Vector3.ZERO,Vector3(.096,.111,.094),Color("a84d27"))
	k.ball(Vector3(0,-.059,.027),Vector3(.083,.054,.078),Color("e89138"),6)
	k.cylinder(Vector3.UP*.083,Vector3.UP*.154,.041,OAK,6,.004)
	k.ball(Vector3(-.03,.059,.068),Vector3(.021,.013,.011),MILK,5)
	_copies(k,15,_food)
	k = Kit.new()
	k.cylinder(Vector3.ZERO,Vector3.UP*.219,.156,Color("efd59d"),9,.177)
	k.cylinder(Vector3.UP*.219,Vector3.UP*.301,.177,Color("f0bf78"),9,.066)
	k.cylinder(Vector3.UP*.298,Vector3.UP*.406,.069,MILK,9,.138)
	k.cylinder(Vector3.UP*.279,Vector3.UP*.329,.094,RED,9)
	for s: float in [-1.,1.]: k.ball(Vector3(.06*s,.32,.083),Vector3(.059,.031,.023),RED,5)
	_copies(k,5,_bags)


func _pack(count: int,age: float) -> void:
	for i in 5:
		var p := Vector3(-1.169 if i<3 else 1.416,0.,(i%3-1)*.327)
		if i==2: p = Vector3(-1.592,0.,.145)
		var s := smoothstep(.05,.67,age) if i==count-1 else 1. if i<count else 0.
		var bag := _bags[i]
		bag.position = p
		bag.visible = s>.71
		bag.scale = Vector3.ONE*(.01+.99*smoothstep(.7,1.,s))
		for j in 3:
			var n := i*3+j
			var item := _food[n]
			var q := PAN+Vector3(cos(n*2.4),0,sin(n*2.4))*.119*sqrt(n)+Vector3.UP*.108
			item.visible = s<.986
			item.position = q.lerp(p+Vector3.UP*.198,s)+Vector3.UP*(.446+.12*j)*sin(s*PI)


func _bell() -> void:
	var k := Kit.new()
	k.cylinder(Vector3.ZERO,Vector3.UP*.331,.253,GOLD,14,.125)
	k.cylinder(Vector3.UP*.037,Vector3.UP*.069,.254,OAK,14,.238)
	k.ball(Vector3(0,.085,.211),Vector3(.048,.049,.031),OAK)
	k.cylinder(Vector3.UP*.313,Vector3.UP*.477,.068,CRUST)
	for i in 9:
		var p := Vector3(cos(i*TAU/9.)*.124,.535+sin(i*TAU/9.)*.124,0)
		k.ball(p,Vector3.ONE*.095,RED.lerp(GOLD,.081*(i%4)),6)
	k.ball(Vector3.UP*.528,Vector3.ONE*.149,Color("f48445"))
	_food.append(k.bake(self))


func _ring(done: bool,age: float) -> void:
	var s := sin(clampf(age/.91,0.,1.)*PI) if done else 0.
	_food[0].position = Vector3(0,.024+.41*s,.19*s)
	_food[0].rotation.z = .576*s*sin(age*23.)


func idle(flags: Dictionary) -> void:
	var state := int(flags.get("packets",0)) if _id=="15" else int(bool(flags.get("market" if _id=="14" else "toy",false)))
	if state==_state: return
	_state = state
	match _id:
		"11": _cook("stove",0.,false)
		"14": _change(state>0,1.)
		"15": _pack(state,1.)
		"16": _ring(false,0.)
	if _turner: _turner.hide()


func play(action) -> void:
	_state = -1
	match _id:
		"11": _cook(action.mode,action.age,action.flags.get("apple",false))
		"14": _change(action.done,action.age)
		"15": _pack(action.count,action.age)
		"16": _ring(action.done,action.age)
