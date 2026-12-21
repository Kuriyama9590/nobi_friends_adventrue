extends RefCounted
## 动作以角色局部单位采样，按时间直接求姿态，支持倒拖。
const STRETCH := 4.8
const HIGH_FIVE := 3.2
const HALF_GAP := 97.5
const TOUCH := 1.46
const Rabbit = preload("res://nobi_study/nobi.gd")

static func _hold(t:float, a:float, b:float, c:float, d:float) -> float:
	return smoothstep(a,b,t) * (1.0-smoothstep(c,d,t))

static func stretch(i:int, t:float) -> Dictionary:
	var fruit := i == 4
	var side := -1.0 if i in [1,3] else 1.0
	var fold := _hold(t,0.08,0.66,0.8,1.55)
	var reach := _hold(t,0.94,1.92,3.06,3.94)
	var rock := side * (_hold(t,1.3,1.97,2.08,2.63)-_hold(t,2.26,2.83,2.93,3.56))
	var settle := _hold(t,3.52,3.92,3.95,4.5)
	var rise := -6.0*fold+6.0*reach-3.0*settle
	var nod := 0.16*fold-0.13*reach+0.07*settle
	var turn := Basis(Vector3.BACK,0.13*rock)*Basis(Vector3.RIGHT,nod)
	var pose := {}
	var trunk := Vector3(-3.0*rock,0.52*rise,3.0*fold)
	pose.body = Transform3D(Basis(Vector3.BACK,0.05*rock).scaled(Vector3(1.0-0.005*rise,1.0+0.012*rise,1)),trunk)
	pose.tail = Transform3D(Basis.IDENTITY,trunk)
	var neck := Vector3.UP*70.0
	var anchor:Vector3 = pose.body*neck-neck
	pose.head = Transform3D(turn,Vector3(-3.0*rock,rise*0.48,10.0*nod) if fruit else anchor)
	for s:float in [-1.0,1.0]:
		var lag := 0.14 if s == side else 0.0
		var lift := _hold(t,0.85+lag,1.76+lag,3.04+lag,3.96+lag)
		var key := "left_hand" if s<0 else "right_hand"
		# 先向外展开，再抬到脸颊两边。Yesbi 的手已挂在头部下。
		var spread := _hold(t,0.74+lag,1.37+lag,3.46+lag,4.16+lag)
		var hand := Vector3(s*(3.0*spread-18.0*fold),15.0*lift+4.0*s*rock-8.0*fold,5.0*lift+27.0*fold)
		if fruit:
			hand *= Vector3(0.6,1.8,2.0)
		else:
			hand += trunk
		pose[key] = Transform3D(Basis.IDENTITY,hand)
	var face := "smile"
	if t>0.35 and t<1.28: face = "sleep"
	elif t>=1.28 and t<2.02: face = "wow"
	elif t>=2.02 and t<3.84: face = "beam"
	elif t>=3.84 and t<4.1: face = "blink"
	return {pose=pose, face=face, yaw=0.0}

static func high_five(first:bool, t:float, ear_inside:=false) -> Dictionary:
	var s := 1.0 if first else -1.0
	var delay := 0.0 if first else 0.32
	var ready := _hold(t,0.06+delay,0.64+delay,2.38,3.15)
	var invite := _hold(t,0.16+delay,0.78+delay,1.13,TOUCH)
	var tap := _hold(t,1.1,TOUCH,1.54,1.98)
	var recoil := _hold(t,1.54,1.82,1.88,2.32)
	var answer := _hold(t,1.97+delay*0.5,2.21+delay*0.5,2.26+delay*0.5,2.68+delay*0.5)
	var angle := s*(0.20+0.12*ready)
	var head := Basis(Vector3.UP,s*(0.67*ready+0.23*tap))*Basis(Vector3.RIGHT,0.16*answer-0.09*recoil)
	# 迈步时移动整只，头心沿躯干的局部上轴走，不单独平移下巴。
	var stride := _hold(t,0.88,TOUCH,1.54,2.15)
	var step_size := 24.5 if ear_inside else 15.5
	var gap := HALF_GAP-15.5+step_size*(1.0-stride)
	var offset := Vector3(s*2.0*tap,-3.0*invite+2.0*tap-3.0*answer,2.0*tap)
	var pose := {}
	# 垂耳在中间时，两人一起略微侧倾给耳尖留空间。
	var lean := 0.16*_hold(t,0.48,1.26,1.72,2.30) if ear_inside else 0.0
	pose.body = Transform3D(Basis(Vector3.BACK,s*lean).scaled(Vector3(1.0+0.035*tap,1,1)),offset)
	pose.tail = Transform3D(Basis.IDENTITY,offset)
	var neck := Vector3.UP*70.0
	pose.head = Transform3D(head,pose.body*neck-neck)
	var planted := Vector3(-s*step_size*stride,0,0).rotated(Vector3.UP,-angle)
	pose["left_foot" if first else "right_foot"] = Transform3D(Basis.IDENTITY,planted)
	pose["right_foot" if first else "left_foot"] = Transform3D(Basis.IDENTITY,Vector3.UP*sin(PI*stride)*6.0)
	var hand := "right_hand" if first else "left_hand"
	var other := "left_hand" if first else "right_hand"
	# 在公共坐标里约定掌心，再换回每只兔子的关节空间，抵消 animate 的手部外扩。
	var contact := Vector3(s*(gap-13.2),49.0,0.0).rotated(Vector3.UP,-angle)
	var goal:Vector3 = contact - Rabbit.BASE[hand]
	goal.x -= s*minf(5.0,absf(goal.z)*0.28)
	var swing := Vector3(s*1.0,13.0,6.0)*invite+Vector3(-s*6.0,5.0,5.0)*ready
	swing += Vector3(-s*2.0,7.0,-3.0)*recoil
	pose[hand] = Transform3D(Basis.IDENTITY,swing.lerp(goal,tap))
	pose[other] = Transform3D(Basis.IDENTITY,offset+Vector3(s*2.0,5.0,2.0)*tap)
	var face := "smile"
	if not first and t>0.32 and t<0.85: face = "wow"
	elif t>1.39 and t<2.12: face = "laugh"
	elif t>=2.12 and t<2.7: face = "wink" if first else "beam"
	return {pose=pose,face=face,yaw=angle,x=-s*gap}
