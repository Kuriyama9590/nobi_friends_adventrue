extends RefCounted
## 湖边的一小群山雀。安静时落地跳两步，被惊起后向草坡收拢，等人走远再飞回。
const Kit=preload("res://mill_3d/kit.gd")
const Felt=preload("res://mill_hills/felt.gd")
const UP:=Vector3.UP
const INK:=Color("39283a")
const APRICOT:=Color("ffad49")
const HOME:=[Vector2(141.52,44.82),Vector2(142.34,44.52),Vector2(143.06,44.98),Vector2(143.86,44.65)]
const PLUME:=[Color("6298aa"),Color("6582a8"),Color("89ab99"),Color("bc8662")]
var birds:Array[Node3D]=[]
var wings:Array[Node3D]=[]
var eyes:Array[Node3D]=[]
var lids:Array[Node3D]=[]
var flight:=PackedFloat32Array()
var startled:=false
var _delay:=0.

func build(parent:Node3D,mat:Material) -> void:
	for i in HOME.size():
		var shade:Color=PLUME[i]
		var k=Kit.new()
		var milk:=Color("fff1d5")
		Felt.puff(k,Vector3(0,.267,0),Vector3(.271,.224,.211),shade,16)
		Felt.puff(k,Vector3(.065,.239,0),Vector3(.225,.189,.208),milk,14)
		Felt.puff(k,Vector3(.105,.456,0),Vector3(.213,.196,.218),shade,16)
		Felt.puff(k,Vector3(.155,.421,0),Vector3(.187,.14,.216),milk,16)
		Felt.puff(k,Vector3(.336,.415,0),Vector3(.067,.035,.052),APRICOT,10)
		for side:float in [-1.,1.]:
			var tilt:=Basis(Vector3.BACK,-.38)
			Felt.puff(k,Vector3(-.267,.315,side*.053),Vector3(.158,.035,.05),shade.darkened(.24),10,tilt)
			Felt.puff(k,Vector3(.24,.411,side*.182),Vector3(.043,.019,.026),Color("ffab9a"),10)
			k.beam(Vector3(0.,.1,side*.072),Vector3(.02,.025,side*.072),.035,.035,APRICOT)
			Felt.puff(k,Vector3(.046,.026,side*.072),Vector3(.067,.026,.034),APRICOT,8)
		var bird:MeshInstance3D=k.bake(parent)
		bird.material_override=mat
		bird.name="Tit%d"%i
		bird.visibility_range_end=45.
		birds.append(bird)
		flight.append(0.)
		k=Kit.new()
		for side:float in [-1.,1.]:
			var p:=Vector3(.272,0,side*.136)
			Felt.puff(k,p,Vector3(.036,.046,.038),INK,12)
			Felt.puff(k,p+Vector3(.026,.018,side*.019),Vector3.ONE*.012,Color.WHITE,8)
		var eye:MeshInstance3D=k.bake(bird)
		eye.position.y=.478
		eye.material_override=mat
		eye.visibility_range_end=45.
		eyes.append(eye)
		k=Kit.new()
		for side:float in [-1.,1.]:
			var line:=PackedVector3Array()
			for j in 7:
				var a:=j/3.-1.
				var z:=.136+a*.033
				var y:=.467+.015*a*a
				var x:=.155+.187*sqrt(maxf(0.,1.-pow((y-.421)/.14,2.)-pow(z/.216,2.)))
				line.append(Vector3(x+.004,y,z*side))
			Felt.seam(k,line,.007,INK)
		var lid:MeshInstance3D=k.bake(bird)
		lid.material_override=mat
		lid.visibility_range_end=45.
		lids.append(lid)
		for side:float in [-1.,1.]:
			k=Kit.new()
			for j in 3:
				var sweep:=Basis(UP,-side*(.53+.33*j))
				Felt.puff(k,Vector3(-.06-j*.046,0,side*(.14-.026*j)),Vector3(.059,.042,.188-j*.024),shade.darkened(.07*j),10,sweep)
			var wing:MeshInstance3D=k.bake(bird)
			wing.position=Vector3(.034,.353,side*.161)
			wing.material_override=mat
			wing.visibility_range_end=45.
			wings.append(wing)

func pose(town,t:float,night:float,feet:PackedVector3Array,dt:float) -> void:
	var d:=INF
	for foot in feet:
		for perch:Vector2 in HOME:d=minf(d,perch.distance_to(Vector2(foot.x,foot.z)))
	if d<2.15 and night<.6 or d<.96:
		startled=true
		_delay=1.65
	elif startled and d>2.9:
		_delay-=dt
		startled=_delay>0.
	for i in birds.size():
		var clock:=t*(1.+.068*i)+i*3.8
		var bird:=birds[i]
		var resting:=night*(0. if startled else 1.)
		var u:=move_toward(flight[i],float(startled),dt*(.72-.045*i))
		flight[i]=u
		var arc:=sin(u*PI)
		var hop:=pow(maxf(0.,sin(clock*4.1)),6.)*(1.-resting)*(1.-arc)
		var pt:Vector2=HOME[i]+Vector2(.59,-3.5-.25*(i%2))*smoothstep(0.,1.,u)
		pt.x+=.13*sin(clock*2.05)*(1.-resting)
		bird.position=town.xyz(pt,.096*hop+arc*(1.84+.17*i))
		var flap:=sin(clock*23.)*.82
		for j in 2:
			wings[2*i+j].rotation.x=(2.*j-1.)*lerpf(1.13,flap,smoothstep(0.,.34,arc))
		var gaze:=-1.07-.36*i+.31*sin(clock)
		bird.rotation.y=lerp_angle(gaze,1.41 if startled else -1.74,smoothstep(0.,.32,arc))
		bird.rotation.z=.056*sin(clock*2.)-.18*resting+.14*hop
		bird.scale.y=.98+.05*hop-.12*resting
		eyes[i].scale.y=.09+.91*(1.-resting)*smoothstep(.0,.09,absf(fposmod(clock,3.7)-1.3))
		lids[i].visible=resting>.67
		eyes[i].visible=not lids[i].visible
