extends RefCounted
## 排练用的短动作。局部单位和关节基准与样角一致。所有曲线只读片段时间。
const Rabbit = preload("res://nobi_study/nobi.gd")
const WARM := 4.8
const SNEEZE := 3.6
const SPIN := 3.2
const MIRROR := 5.6
const PASS := 5.2
const WALTZ := 4.8
const FLIGHTS := [Vector2(1.06,2.03),Vector2(3.15,4.12)]

static func band(t:float,a:float,b:float,c:float,d:float) -> float:
	return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t))

static func pulse(t:float,mid:float,width:float) -> float:
	return 1.0-smoothstep(0.0,width,absf(t-mid))

static func arc(t:float,start:float,duration:float) -> float:
	var u := clampf((t-start)/duration,0.0,1.0)
	return 4.0*u*(1.0-u)

# 拇指没有独立关节。手沿腹部弧面从侧面收到身前，绕开身体内部。
static func _paw(s:float,fruit:bool,trunk:Transform3D,cup:float,height:float) -> Transform3D:
	var a := lerpf(0.20,1.37,cup)
	var key := "left_hand" if s<0 else "right_hand"
	var at:Vector3
	if fruit:
		# Yesbi 的手是根节点的孩子，位移在 animate 里按三个轴分别缩放。
		var lift := clampf(height/33.0,0,1)
		var x := lerpf(60.0,61.0*cos(a),minf(1.0,4.0*cup))
		at = Vector3(s*(x-60.0-3.0*lift)/0.6,height,(54.0*sin(a)-54.0*sin(0.2))/0.37)
	else:
		var target := Vector3(s*61.0*cos(a)/cos(0.20),3.0+height,10.0+47.5*(sin(a)-sin(0.20)))
		at = trunk*target-Rabbit.BASE[key]
		at.x -= s*minf(5.0,absf(at.z)*0.28)
	return Transform3D(Basis.IDENTITY,at)

# 以躯干为根求头心和两只手，再对头部施加小幅点头、歪头和转向。
static func pose(i:int,move:Dictionary) -> Dictionary:
	var fruit := i==4
	var lift:float = move.get("lift",0.0)
	var bend:float = move.get("bend",0.0)
	var roll:float = move.get("roll",0.0)
	var nod:float = move.get("nod",0.0)
	var look:float = move.get("look",0.0)
	var cup:float = move.get("cup",0.0)
	var hands:float = move.get("hands",0.0)
	var rub:float = move.get("rub",0.0)
	var step:float = move.get("step",0.0)
	var lean := Basis(Vector3.BACK,roll*0.55)*Basis(Vector3.RIGHT,nod*0.32)
	var shape := lean*Basis.from_scale(Vector3(1.0+0.035*bend,1.0-0.063*bend,1.0+0.03*bend))
	var off := Vector3(-3.0*roll,lift-4.5*bend,1.5*nod)
	var trunk := Transform3D(shape,Rabbit.BASE.body+off)
	var head := Basis(Vector3.BACK,roll)*Basis(Vector3.UP,look)*Basis(Vector3.RIGHT,nod)
	var joints := {}
	joints.body = Transform3D(shape,off)
	var neck:Vector3 = Rabbit.BASE.head-Rabbit.BASE.body
	joints.head = Transform3D(head,off if fruit else trunk*neck-Rabbit.BASE.head)
	joints.tail = Transform3D(lean,off)
	for s:float in [-1.0,1.0]:
		var side := "left" if s<0 else "right"
		var rise := hands+s*rub
		joints[side+"_hand"] = _paw(s,fruit,trunk,cup,rise)
		var toe := maxf(0,s*step)
		var foot := Vector3(0,(lift+9.0*toe)/(0.7 if fruit else 0.97),toe*9.0)
		joints[side+"_foot"] = Transform3D(Basis(Vector3.RIGHT,toe*0.18),foot)
	return {pose=joints,face=move.get("face","smile"),yaw=move.get("yaw",0.0)}

static func solo(which:int,i:int,t:float) -> Dictionary:
	var s := -1.0 if i in [1,3] else 1.0
	var m := {}
	match which:
		1:
			var cold := band(t,0.06,0.33,0.91,1.40)
			var rub := band(t,0.66,1.06,2.48,2.82)
			var warm := band(t,2.50,3.02,3.93,4.72)
			m.cup = band(t,0.33,0.95,3.85,4.66)
			m.roll = 0.045*sin(35.0*t)*cold + s*0.08*warm
			m.nod = 0.12*m.cup-0.18*warm
			m.bend = 0.67*cold+0.23*rub-0.25*warm
			m.hands = 2.2*m.cup+6.0*warm
			m.rub = 5.5*sin(22.0*t)*rub
			m.face = "squeeze" if cold>0.45 else ("sleep" if rub>0.3 else ("beam" if warm>0.18 else "smile"))
		2:
			var inhale := band(t,0.14,0.70,0.8,1.04)*0.6+band(t,0.95,1.44,1.56,1.73)
			var sneeze := pulse(t,1.79,0.18)
			var land := pulse(t,2.22,0.18)
			var recover := band(t,2.23,2.61,2.96,3.48)
			m.nod = -0.22*inhale+0.31*sneeze+0.09*land
			m.bend = -0.42*inhale+0.92*sneeze+0.72*land
			m.lift = 13.0*arc(t,1.86,0.30)
			m.cup = 0.73*band(t,1.36,1.68,2.18,2.57)
			m.hands = 7.0*m.cup
			m.roll = s*(0.06*inhale-0.09*sneeze+0.13*recover)
			m.face = "wow" if inhale>0.26 else ("sleep" if t>1.56 and t<2.28 else ("shy" if recover>0.18 else "smile"))
		3:
			var spin := smoothstep(0.48,2.13,t)
			var before := pulse(t,0.42,0.39)
			var land := pulse(t,2.23,0.23)
			var show := band(t,2.18,2.42,2.79,3.15)
			m.yaw = s*(TAU*spin-0.34*before+0.19*land)
			m.step = s*(sin(TAU*spin*2.0)+0.85*show)
			m.bend = 0.65*before+0.63*land
			m.roll = s*(0.075*sin(TAU*spin)-0.12*show)
			m.look = s*0.17*sin(TAU*spin)
			m.hands = 8.0*band(t,0.4,0.95,2.64,3.06)
			m.rub = s*5.0*show
			m.face = "wink" if show>0.35 else ("laugh" if spin>0.07 and spin<0.98 else "smile")
	return pose(i,m)

static func duo(which:int,i:int,first:bool,t:float) -> Dictionary:
	var s := 1.0 if first else -1.0
	var m := {}
	match which:
		1:
			# 左边先出题，右边模仿。最后一次右边抢先，左边愣住再笑。
			var u := t if first else t-0.52
			var tilt := band(u,0.16,0.55,0.95,1.32)
			var puff := band(u,1.36,1.71,2.19,2.5)
			var jump_at := 3.75 if first else 3.22
			var late := pulse(t,3.37,0.35) if first else 0.0
			var end := band(t,4.08,4.47,5.02,5.52)
			m.yaw = s*0.31
			m.look = s*(0.16+0.23*late)
			m.roll = s*(0.24*tilt-0.15*puff+0.11*end)
			m.step = s*tilt
			# Yesbi 的脸和身体连在一起，模仿时手要避开眼睛和嘴角。
			m.cup = (0.48 if i==4 else 0.68)*puff
			m.hands = (-6.0 if i==4 else 8.0)*puff+8.0*tilt+11.0*arc(t,jump_at,0.40)
			m.bend = 0.53*puff+0.78*pulse(t,jump_at-0.1,0.14)+0.69*pulse(t,jump_at+0.5,0.15)
			m.lift = 24.0*arc(t,jump_at,0.4)
			m.face = "wink" if tilt>0.52 else ("pout" if puff>0.32 else ("wow" if late>0.35 else ("laugh" if m.lift>1 or end>0.15 else "smile")))
		2:
			var throw_at:float = FLIGHTS[0 if first else 1].x
			var catch_at:float = FLIGHTS[1 if first else 0].y
			var toss := pulse(t,throw_at,0.25)
			var catch := pulse(t,catch_at,0.25)
			var look_up := band(t,1.03,1.40,1.70,2.02)+band(t,3.12,3.50,3.76,4.1)
			m.yaw = s*0.36
			m.look = s*0.26*look_up
			m.nod = 0.09-0.29*look_up
			m.bend = 0.55*pulse(t,throw_at-0.28,0.24)+0.78*catch-0.25*toss
			m.cup = 0.84+0.07*(toss+catch)
			m.hands = -2.0+9.0*toss-3.0*catch
			m.face = "wow" if look_up>0.4 else ("beam" if catch>0.4 or toss>0.4 else "smile")
		3:
			var beat := TAU*t/1.2
			var side := sin(beat)
			var hop := arc(t,1.68,0.48)+arc(t,4.08,0.48)
			var bow := band(t,0.0,0.36,0.6,1.05)
			var turn := smoothstep(2.28,3.74,t)
			m.yaw = s*(0.35+TAU*turn)
			m.step = s*side*side*signf(side)*(1.0-hop)
			m.roll = s*(0.13*side+0.05*sin(2.0*beat))
			m.nod = 0.22*bow
			m.bend = 0.34*sin(beat)*sin(beat)+0.5*bow
			m.lift = 23.0*hop
			m.hands = 10.0*hop+4.0*absf(side)
			m.rub = s*5.0*side
			m.face = "beam" if bow>0.55 else ("laugh" if hop>0.12 else ("wink" if side>0.68 else "smile"))
	return pose(i,m)
