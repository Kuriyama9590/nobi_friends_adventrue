extends RefCounted
## 钟楼沿用原来十米见方的基座和 16.5 米的轮廓高度。
const Kit=preload("res://mill_3d/kit.gd")
const OAK:=Color("673c2f")
const EDGE:=Color("a95e37")
const SLATE:=Color("315b65")
const COPPER:=Color("4a9288")
const BRASS:=Color("edae50")
const DIAL:=Color(.996,.9,.62,.49)
const INK:=Color("213847")
var rot: Basis
var base: Vector3
var k
var minute:MeshInstance3D
var hour:MeshInstance3D
var center:Vector3

func _at(x:float,y:float,z:float) -> Vector3:
	return base+rot*Vector3(x,y,z)

func _bar(x:float,y:float,z:float,w:float,h:float,d:float,c:Color) -> void:
	k.box(_at(x,y,z),Vector3(w,h,d),c,rot)

func _bell(x:float,scale:float) -> void:
	# 铜钟的冠、腰、唇分别收放；钟舌悬在钟口之下。
	var crown:=_at(x,12.17,3.81)
	var axis:=Vector3.DOWN*scale
	k.box(crown+Vector3.UP*.15,Vector3(1.39,.29,.52),EDGE,rot)
	k.cylinder(crown,crown+axis*.29,.16,OAK)
	var profile:=[[.2,.27],[.29,.48],[.4,.59],[.94,.66],[1.26,.76],[1.49,.97],[1.61,.97],[1.63,.8]]
	for i in range(1,profile.size()):
		var a:Array=profile[i-1]
		var b:Array=profile[i]
		k.cylinder(crown+axis*a[0],crown+axis*b[0],a[1]*scale,BRASS if i%3 else Color("b57032"),24,b[1]*scale)
	k.cylinder(crown+axis*1.63,crown+axis*1.86,.078*scale,OAK)
	k.ball(crown+axis*1.86,Vector3.ONE*.16*scale,Color("986132"),12)

func _hand(parent:Node3D,length:float,gauge:float,depth:float,tint:Color) -> MeshInstance3D:
	var part:=Kit.new()
	part.box(Vector3.UP*(length*.395),Vector3(gauge,length*1.13,.059),tint)
	part.box(Vector3.UP*length*.84,Vector3.ONE*gauge*1.37,tint,Basis(Vector3.BACK,PI*.25))
	var needle:MeshInstance3D=part.bake(parent)
	needle.position=center+rot.z*depth
	return needle

func set_time(minutes:float) -> void:
	hour.basis=rot*Basis(Vector3.BACK,-TAU*fposmod(minutes,720.)/720.)
	minute.basis=rot*Basis(Vector3.BACK,-TAU*fposmod(minutes,60.)/60.)

func _dial(parent: Node3D) -> void:
	center=_at(0,7.36,5.13)
	for ring in [[-.16,.055,1.98,OAK],[.056,.11,1.876,BRASS],[.115,.159,1.777,SLATE],[.16,.194,1.612,DIAL]]:
		k.cylinder(center+rot.z*ring[0],center+rot.z*ring[1],ring[2],ring[3],48)
	for i in 60:
		var arm:=rot*Basis(Vector3.BACK,i*TAU/60.)
		var major:=i%5==0
		k.box(center+arm.y*(1.39 if major else 1.49)+rot.z*.216,Vector3(.097 if major else .043,.314 if major else .094,.036),INK if major else EDGE,arm)
	k.cylinder(center+rot.z*.23,center+rot.z*.47,.14,BRASS,16)
	hour=_hand(parent,1.04,.13,.289,INK)
	minute=_hand(parent,1.366,.075,.392,Color("a33624"))

func _spire() -> void:
	# 四坡铜皮在檐口外翻，逐道压缝收向屋脊。
	var profile:=[[12.69,5.34],[12.89,5.34],[13.35,4.12],[14.84,1.45],[15.68,.49]]
	for i in range(1,profile.size()):
		var a:Array=profile[i-1]
		var b:Array=profile[i]
		for side in 4:
			var wall:=rot*Basis(Vector3.UP,side*PI*.5)
			var p:Vector3=base+Vector3.UP*a[0]+wall.z*a[1]
			var q:Vector3=base+Vector3.UP*b[0]+wall.z*b[1]
			for j in 12:
				var u:=j/6.-1.
				var v:=(j+1)/6.-1.
				var lo:Vector3=p+wall.x*u*a[1]
				var hi:Vector3=q+wall.x*u*b[1]
				k.quad(lo,hi,q+wall.x*v*b[1],p+wall.x*v*a[1],SLATE if i==1 else COPPER.darkened(.052*(j%3)+.024*side))
				k.beam(lo,hi,.054,.065,BRASS if j==0 else SLATE)
			k.beam(p-wall.x*a[1],p+wall.x*a[1],.093,.087,BRASS if i==1 else SLATE)
	_bar(0,15.71,0,1.12,.19,1.12,SLATE)
	k.cylinder(_at(0,15.75,0),_at(0,16.49,0),.23,BRASS,12,.035)
	k.ball(_at(0,16.06,0),Vector3.ONE*.21,BRASS,12)

func build(parent:Node3D,kit,mid:Vector3,basis:Basis) -> void:
	rot=basis
	base=mid
	k=kit
	for storey in [5.25,9.55,12.59]:
		_bar(0,storey,0,10.34,.26,10.34,OAK)
		_bar(0,storey+.137,0,10.46,.096,10.46,BRASS)
	for s:float in [-1.,1.]:
		for f:float in [-1.,1.]:
			_bar(s*4.71,6.34,f*4.71,.61,12.61,.61,EDGE)
			_bar(s*4.71,9.96,f*4.71,.84,.65,.84,OAK)
			k.beam(_at(s*4.72,11.11,f*4.72),_at(s*3.37,12.56,f*4.72),.26,.26,OAK)
			k.beam(_at(s*4.72,11.11,f*4.72),_at(s*4.72,12.56,f*3.37),.26,.26,OAK)
		_bar(s*3.26,7.39,5.03,.24,4.13,.22,OAK)
		_bar(s*3.26,7.4,5.18,.86,1.34,.124,SLATE)
		k.box(_at(s*3.26,7.4,5.26),Vector3(.46,.46,.064),BRASS,rot*Basis(Vector3.BACK,PI*.25))
		_bell(s*2.12,1.14 if s<0. else .92)
	_bar(0,12.41,3.81,9.77,.29,.49,OAK)
	for side in 4:
		var rail:=rot*Basis(Vector3.UP,side*PI*.5)
		var at:=base+rail.z*4.86+Vector3.UP*9.72
		k.box(at+Vector3.UP*.533,Vector3(9.6,.105,.146),OAK,rail)
		for i in 17:
			k.box(at+rail.x*(i-8)*.53+Vector3.UP*.246,Vector3(.087,.55,.093),EDGE,rail)
	_dial(parent)
	_spire()
	k=null
