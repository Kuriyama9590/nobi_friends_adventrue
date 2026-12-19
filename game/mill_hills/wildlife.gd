extends RefCounted
## 所有动物共用山镇的可暂停时钟。近景每帧更新，远处只降低姿态计算频率。
const Birds=preload("res://mill_hills/songbirds.gd")
const Lake=preload("res://mill_hills/lake_friends.gd")
const Neighbors=preload("res://mill_hills/neighbors.gd")
const CENTERS:=[Vector2(26,201),Vector2(131,61),Vector2(143,43),Vector2(57,161.7),Vector2(74,182)]
const RANGES:=[30.,35.,19.,19.,21.]
const KINDS:=["hen","chick","chick","chick","cat","dog"]
const YARD:=[Vector2(56.52,161.68),Vector2(56.,162.21),Vector2(57.08,162.25),Vector2(57.67,161.73),Vector2(73.79,182.1),Vector2(75.18,182.03)]
const FAR_STEP:=.20
var lake:=Lake.new()
var song:=Birds.new()
var birds:Array[Node3D]=[]
var pets:Array[Node3D]=[]
var near_ticks:=0
var far_ticks:=0
var _clock:=[0.,0.,0.,0.,0.,0.]
var _pads:Array[MeshInstance3D]=[]
var _last_night:=-1.
var _sleep:=0.
var _joints:Array[Dictionary]=[]
var _attention:=PackedFloat32Array()
var _turn:=PackedFloat32Array()

func build(town) -> void:
	var yard:=Node3D.new()
	yard.name="Neighbors"
	town.add_child(yard)
	lake.build(town)
	song.build(yard,town.flock.fleece)
	birds=song.birds
	for i in KINDS.size():
		var pet:=Neighbors.make(KINDS[i])
		yard.add_child(pet)
		pet.name=KINDS[i].capitalize()+str(i)
		pets.append(pet)
		_attention.append(0.)
		_turn.append(0.)
		var joints:={}
		for path in ["Head","Head/Eyes","Head/Dozing","Tail","Body","LegL","LegR"]:
			var joint:Node3D=pet.get_node(path)
			joints[path]=joint
			joints[path+"_rest"]=joint.transform
		_joints.append(joints)
		for obj:MeshInstance3D in pet.find_children("*","MeshInstance3D",true,false):
			obj.material_override=town.flock.fleece
			obj.visibility_range_end=46.
	# 沿用队伍脚下的渐变贴片。俯看时也能分辨鸟是落地还是刚跃起。
	var mark:=town.party._shadow_mesh() as PlaneMesh
	for i in birds.size()+pets.size():
		var patch:=MeshInstance3D.new()
		patch.mesh=mark
		patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.visibility_range_end=29.
		yard.add_child(patch)
		_pads.append(patch)

func _shadow(town,i:int,animal:Node3D,r:float) -> void:
	var pad:=_pads[i]
	var p:=Vector2(animal.position.x,animal.position.z)
	var floor_y:float=town.ground_y(p)
	var h:=maxf(0.,animal.position.y-floor_y)
	pad.visible=h<.64
	if not pad.visible:return
	var right:=Vector3(.24,town.ground_y(p+Vector2(.12,0))-town.ground_y(p-Vector2(.12,0)),0.)
	var back:=Vector3(0.,town.ground_y(p+Vector2(0,.12))-town.ground_y(p-Vector2(0,.12)),.24)
	var normal:=back.cross(right).normalized()
	var radius:=r*(1.-.88*smoothstep(.0,.67,h))
	pad.basis=Basis(right.normalized(),normal,back.normalized()).orthonormalized()*Basis(Vector3.UP,animal.rotation.y)
	pad.scale=Vector3(radius,1.,radius*1.18)
	pad.position=Vector3(p.x,floor_y+.014,p.y)

# 猫抬脸、狗摇尾、母鸡啄食，小鸡在母鸡身边跟着小跑。所有落点都在自己的草地内。
func _yard(town,i:int,time:float,night:float,feet:PackedVector3Array,dt:float) -> void:
	var pet:=pets[i]
	var j:=_joints[i]
	var hen:=i==0
	var chick:=i>0 and i<4
	var cat:=i==4
	var dog:=i==5
	var t:=time*(1.+.091*i)+i*3.31
	var rest:=smoothstep(.1,.94,night+.056*sin(i*2.4))
	var nearest:=6.
	var yaw:=0.
	for sole in feet:
		var delta:=Vector2(sole.x,sole.z)-Vector2(YARD[i])
		var d:=delta.length()
		if d<nearest:
			nearest=d
			yaw=atan2(-delta.y,delta.x)
	var follow:=1.-smoothstep(1.15,3.52,nearest)
	var ease:=1.-exp(-dt*5.2) if dt>0. else 1.
	_attention[i]=lerpf(_attention[i],follow,ease)
	var notice:=_attention[i]
	var stride:=.18 if chick else (.15 if hen else .19)
	var phase:=t*(1.56 if chick else .58)
	var scurry:=sin(phase)
	var lively:=(1.-rest)*(1.-notice)
	var drift:=Vector2(scurry,.45*sin(phase*2.))*stride*lively
	# 伙伴踏到身边时侧移，不朝路心奔跑。
	var retreat:=.27*(1.-smoothstep(.25,1.17,nearest))*notice
	var p:Vector2=YARD[i]+drift-Vector2(cos(yaw),-sin(yaw))*retreat
	# 猫狗朝向彼此，脸稍向外转，散步时也能看见侧身和尾巴。
	var base_yaw:=-.73 if cat else (-2.43 if dog else -1.2)
	var stroll:=base_yaw+(.61 if chick else (.44 if hen else .2))*cos(phase)*lively
	var target:=lerp_angle(stroll,yaw,notice*.81*(1.-rest))
	_turn[i]=lerp_angle(_turn[i],target,ease)
	pet.rotation.y=_turn[i]
	var cycle:=t*(9.8 if chick else 5.)
	var step:=sin(cycle)*absf(cos(phase))*lively
	var hop:=maxf(0.,step)*(.052 if chick else .017)
	pet.position=town.xyz(p,hop)
	var puff:=.016*sin(t*2.1)
	var stretch:=.77-.35*rest if cat or dog else 1.-.32*rest
	var peck:=pow(maxf(0.,sin(t*2.5)),4.)*lively if hen or chick else 0.
	var head:Node3D=j.Head
	var tail:Node3D=j.Tail
	var body:Node3D=j.Body
	head.transform=j.Head_rest
	if cat or dog:head.scale*=1.135
	head.position.y*=stretch+.023*sin(cycle)*lively-.12*peck+.056*notice*(1.-rest)
	head.rotation.z+=.095*notice-.53*peck-.21*rest+.04*sin(t*1.9)
	head.rotation.x+=(.21 if dog else .132)*notice*sin(t*1.6)+rest*.18
	head.rotation.y+=.2*sin(t*.99)*lively
	if cat or dog:head.rotation.y+=(-.36 if cat else .36)*(1.-notice)*(1.-rest)
	body.transform=j.Body_rest
	body.position.y*=stretch
	body.scale.y*=1.+puff-.10*rest
	tail.transform=j.Tail_rest
	tail.position.y*=stretch
	tail.rotation.y+=(.38+.55*notice if dog else .32)*sin(t*(8.4 if dog else 2.2))*(1.-rest)
	tail.rotation.z+=.15*sin(t*2.)*(1.-rest)+rest*(.87 if cat else .19)
	for side in ["LegL","LegR"]:
		var leg:Node3D=j[side]
		leg.transform=j[side+"_rest"]
		leg.rotation.z+=step*(.42 if chick else .19)*(1. if side=="LegL" else -1.)
		leg.position.y*=stretch
		leg.scale.y*=stretch
	var eyes:Node3D=j["Head/Eyes"]
	eyes.transform=j["Head/Eyes_rest"]
	eyes.scale.y*=.092+.908*(1.-rest)*smoothstep(0.,.106,absf(fposmod(t,4.8)-1.86))
	eyes.visible=rest<.67
	j["Head/Dozing"].visible=not eyes.visible

func update(town,dt:float,night:float) -> void:
	var feet:PackedVector3Array=town.party.soles
	var t:float=town.water_time
	# 自然黄昏和 T 的瞬时换光共用收身过程。暂停时不推进。
	_sleep=night if dt<=0. or _last_night<0. else move_toward(_sleep,night,dt*.85)
	var force:=dt<=0. or absf(night-_last_night)>.12
	_last_night=night
	night=_sleep
	for i in _clock.size():
		_clock[i]+=dt
		var near:=false
		if i<CENTERS.size():
			near=town.pos.distance_to(CENTERS[i])<RANGES[i]
		else:
			for flower:Vector3 in town.flock.perches:
				if town.pos.distance_squared_to(Vector2(flower.x,flower.z))<324.:
					near=true
					break
		if not near and not force and _clock[i]<FAR_STEP:continue
		if near:near_ticks+=1
		else:far_ticks+=1
		var span:float=0. if force else _clock[i]
		_clock[i]=0.
		match i:
			0:town.flock.lambs(t,night,feet,span)
			1:lake.pose(t,night,feet,span)
			2:
				song.pose(town,t,night,feet,span)
				for b in birds.size():_shadow(town,b,birds[b],.416)
			3,4:
				for index in (range(4) if i==3 else range(4,6)):
					_yard(town,index,t,night,feet,span)
					_shadow(town,birds.size()+index,pets[index],[.53,.255,.255,.255,.75,.87][index])
			5:town.flock.flutter(t,night,feet)
