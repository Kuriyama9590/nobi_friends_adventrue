extends Node3D

## 把活动节拍落在镇上的物件上，离开时清理临时道具，进度仍随原委托保留。
const Kit=preload("res://mill_3d/kit.gd")
const Walkers=preload("res://mill_3d/walkers.gd")
const Moments=preload("res://mill_3d/town/moments.gd")
const BoatLamp=preload("res://mill_3d/town/boat_lamp.gd")
const TONES:=[Color("f45747"),Color("ffc335"),Color("5ab9fa")]
var _tones:Array[MeshInstance3D]=[]
var _wings:Array[MeshInstance3D]=[]
var _parcel:MeshInstance3D
var _cord:MeshInstance3D
var _jar:MeshInstance3D
var _seal:MeshInstance3D
var _jar_light:=OmniLight3D.new()
var _delivery:MeshInstance3D


func build() -> void:
	for color in TONES:
		var k:=Kit.new()
		k.ball(Vector3.ZERO,Vector3.ONE*.139,color,12)
		k.ball(Vector3(-.058,.04,.1),Vector3.ONE*.036,Color.WHITE)
		var bead:=k.bake(self)
		bead.hide()
		_tones.append(bead)
	for i in 14:
		var k:=Kit.new()
		var tint:Color=[Color("ff799c"),Color("ffcf37"),Color("fff9df")][i%3]
		for s in [-1.,1.]:
			k.ball(Vector3(.094*s,.065,0.),Vector3(.112,.093,.028),tint)
			k.ball(Vector3(.069*s,-.044,0.),Vector3(.078,.066,.021),tint.lightened(.17))
			k.ball(Vector3(.12*s,.088,.026),Vector3(.029,.026,.011),Color.WHITE)
		k.cylinder(Vector3.UP*.071,Vector3.DOWN*.067,.018,Color("633128"),6)
		_wings.append(k.bake(self))
	var kit:=Kit.new()
	for y in 4:
		kit.box(Vector3(.58,.075+y*.132,0),Vector3(.83,.12,.63),Color("c38751"))
	for s in [-1.,1.]:
		kit.box(Vector3(.58+.32*s,.27,.31),Vector3(.09,.54,.08),Color("875633"))
	kit.ball(Vector3(-.72,.31,0),Vector3(.37,.39,.3),Color("bd6a47"))
	kit.cylinder(Vector3(-.72,.61,0),Vector3(-.72,.76,0),.085,Color("f2c080"),9,.17)
	_parcel=kit.bake(self)
	kit=Kit.new()
	for j in 16:
		var a:=TAU*j/16.
		var b:=TAU*(j+1)/16.
		kit.beam(Vector3(cos(a),0,sin(a))*.22,Vector3(cos(b),0,sin(b))*.22,.05,.05,Color("ffdb79"))
	_cord=kit.bake(self)
	kit=Kit.new()
	kit.cylinder(Vector3.ZERO,Vector3.UP*.48,.23,Color("fed461"),16,.185)
	kit.cylinder(Vector3.UP*.48,Vector3.UP*.54,.21,Color("86412a"))
	_jar=kit.bake(self)
	kit=Kit.new()
	kit.box(Vector3.ZERO,Vector3(.65,.44,.029),Color("ffe7bb"))
	for s in [-1.,1.]: kit.beam(Vector3(.3*s,.2,.024),Vector3(0,0,.024),.017,.014,Color("ad6d46"))
	kit.cylinder(Vector3(0,0,.035),Vector3(0,0,.055),.058,Color("da4e34"))
	_seal=kit.bake(self)
	kit=Kit.new()
	kit.cylinder(Vector3.ZERO,Vector3.UP*.043,.415,Color("af6030"),20)
	for i in 3: kit.cylinder(Vector3.UP*(.05+i*.052),Vector3.UP*(.09+i*.052),.287,Color("ffba5a"),20)
	_delivery=kit.bake(self)
	_jar_light.light_color=Color("ffd171")
	_jar_light.omni_range=3.1
	add_child(_jar_light)


func sync(town,time:float) -> void:
	var props=town.landmarks
	var id:String=town.location
	var phase:float=town.focus_move.phase if id!="" else 0.
	var state=town.active
	if state is Moments: state=state.scene
	var counter=state if id in ["11","14","15","16"] else null
	town.village.interact(id,counter,phase)
	var cast:=id=="21" and state!=null
	props.fish(cast,town.friends._actors[0],town.friends._cards[0],state if cast else null,
		town.focus_move.site.fishing.tackle.raised if cast else 0.)
	_parcel.visible=id=="08" and state is BoatLamp and phase>.45
	_jar.visible=_parcel.visible
	_cord.visible=_parcel.visible and town.river.has_cord
	_jar_light.visible=town.friends._lamp.visible
	if _jar_light.visible: _jar_light.position=town.friends._lamp.position
	if _parcel.visible:
		var p:=Walkers.world(state.position)
		_parcel.position=p
		_jar.position=p+Vector3(-.16,.03,.39)
		_cord.position=p+Vector3(.27,.04,.52)
		if state._cast.visible:
			var fraction:=clampf(state.story.clock/2.,0.,1.)
			_jar.position=_jar.position.lerp(town.friends.soles[2]+Vector3(0,1.75,.43),smoothstep(0,.63,fraction))
			_jar_light.position=_jar.position+Vector3.UP*.28
			_jar_light.visible=fraction>.42
			town.friends._actors[2].sample("cast",fraction,false,false,false)
	_seal.visible=id in ["F2","F4","23","Y2"] and state!=null and state.done and phase>.65
	if _seal.visible:
		_seal.position=Walkers.world(town.plan.stop(id))+Vector3(.48,1.4+smoothstep(0,.42,state.age)*.55,-.47)
		_seal.rotation=town.view.rotation
	_delivery.visible=id.begins_with("H") and state!=null and state.done and phase>.46
	if _delivery.visible:
		_delivery.position=Walkers.world(town.plan.stop(id))+Vector3(0,.37+smoothstep(0.,.52,state.age)*.5,-1.48)
	for bead in _tones: bead.hide()
	if id in ["20","13"] and state!=null and state.last>=0:
		var index:int=state.last
		var age:float=state.time-state.hit
		if age<.7:
			var bead:=_tones[index]
			bead.show()
			if id=="20":
				bead.position=props.get_node("20").position+Vector3((index-1)*1.32,.63+(.45 if index==1 else 0.)+1.35*maxf(0.,1.-pow(age/.25,2.)),-.26)
			else:
				var bell:MeshInstance3D=props._chimes[index]
				bell.rotation.z=.55*sin(18.*age)*exp(-3.6*age)
				bead.position=bell.global_position+Vector3(0,.35+age,.25)
			bead.scale=Vector3.ONE*(1.-smoothstep(.45,.7,age))
	if id in ["Y1","Y5"] and state and state.done and state.age<1.:
		props._chimes[3 if id=="Y1" else 4].rotation.z=.51*sin(18.*state.age)*exp(-3.6*state.age)
	props._fruit.position=Vector3.ZERO
	if id=="F1" and state and phase>.45:
		props._fruit.visible=true
		var delta:Vector2=state.apple-Vector2(718,117)
		var fall:=clampf(delta.y/320.,0.,1.)
		props._fruit.position=Vector3(delta.x*.006-.06*fall,-delta.y*.00293,-.58*fall)
		if state.mode=="miss":
			var roll:=smoothstep(0,.85,state.age)
			props._fruit.position+=Vector3(0,-.263*roll,.35*roll)
	for i in _wings.size():
		var wing:=_wings[i]
		var perch:bool=town.bank.on_leaf and i==0
		var at:=Walkers.world(town.bank._swarm[i])
		wing.visible=at.distance_squared_to(town.friends.leader)<1000.
		if not wing.visible: continue
		wing.position=town.friends.soles[4]+town.view.basis.y*.83 if perch else at+Vector3.UP*(.67+.12*sin(time*4.+i))
		wing.rotation=town.view.rotation
		wing.scale.x=.19+.81*absf(sin(time*(3. if perch else 14.)+i))
