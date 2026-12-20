extends RefCounted
## 舞台坐标沿两兔的连线取 X，局部关节沿用样角的像素单位。
## 先迈步靠近，贴到之后再卸力。两次轻蹭错开，让另一只也有回应。

static func _pulse(t:float,center:float,width:float) -> float:
	return 1.-smoothstep(0.,width,absf(t-center))

static func sample(hug:bool,t:float) -> Array:
	var pair:=[]
	var close:=smoothstep(.35,1.26,t)-smoothstep(3.57,4.65,t)
	var hold:=smoothstep(.95,1.34,t)-smoothstep(3.42,3.94,t)
	var bounce:=_pulse(t,1.27,.24)-.53*_pulse(t,1.56,.28)+.17*_pulse(t,1.87,.24)
	var squeeze:=_pulse(t,2.38,.46)+.75*_pulse(t,3.06,.36)
	for side in [1.,-1.]:
		var s:float=side
		var lead:=0. if s>0. else .13
		var reach:=smoothstep(.08+lead,.99+lead,t)-smoothstep(3.61+lead,4.66+lead,t)
		var stride:=smoothstep(.33+lead,1.24+lead,t)-smoothstep(3.54+lead,4.64+lead,t)
		var step_a:=_pulse(t,.58+lead,.25)+_pulse(t,4.36+lead,.26)
		var step_b:=_pulse(t,1.03+lead,.21)+_pulse(t,3.87+lead,.25)
		var bob:=4.*(step_a+step_b)
		var nuzzle:=_pulse(t,2.24+lead*4.,.53)
		var load:=.35*hold+.68*bounce+.38*squeeze
		var width:=lerpf(119.,55. if hug else 91.,stride)
		var turn:=s*lerpf(.07,1.53 if hug else .12,reach)
		var inverse:=Basis(Vector3.UP,-turn)
		var pose:={}
		var belly:=Vector3(0,bob*.7-3.4*load,3.*hold if hug else 0.)
		var roundness:=.23*hold if hug else 0.
		pose.body=Transform3D(Basis.from_scale(Vector3(1.+.033*load,1.-.079*load,1.+.036*load+roundness)),belly)
		pose.tail=Transform3D(Basis.IDENTITY,belly+Vector3.FORWARD*37.*roundness)
		# 身体是头的锚点，挤压只留在脸颊。耳尖比身体晚半拍回正。
		var inset:=(-5. if hug else 1.)*close+2.8*bounce+1.5*squeeze
		var tilt:=s*(.068*hold+.043*nuzzle-.042*_pulse(t,1.46,.24))
		var dip:=-2.6*load-3.*nuzzle
		var neck:=belly+inverse*Vector3(s*inset,dip,s*2.*hold+1.5*nuzzle)
		var face_turn:=turn-(s*.46*close+.06*hold if hug else 0.)
		var head:=inverse*Basis(Vector3.BACK,tilt)*Basis(Vector3.UP,face_turn)
		head*=Basis(Vector3.RIGHT,.055*hold+.058*nuzzle)
		head=head.scaled_local(Vector3(1.+.009*load,1.-.024*load,1.+.013*load-(.06*hold if hug else 0.)))
		pose.head=Transform3D(head,neck)
		for hand_side in [-1.,1.]:
			var h:float=hand_side
			var key:="left" if h<0. else "right"
			var inside:=h==s
			var step:float=step_a if inside else step_b
			# 两只脚轮流迈进，先落地的那只等身体跟上。
			var foot_t:=t-lead
			var travel:=smoothstep(.33,.83,foot_t)-smoothstep(4.10,4.62,foot_t) if inside else smoothstep(.82,1.24,foot_t)-smoothstep(3.62,4.12,foot_t)
			var shift:float=(travel-stride)*(44. if hug else 27.)
			var foot:=inverse*Vector3(s*shift,step*10.,step*3.)
			pose[key+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.17*step),foot)
			var paw:=belly
			if hug:
				# 掌心先张开，再沿对方身侧收拢，前后两对手上下错开。
				var wrap:=smoothstep(.78+lead,1.48+lead,t)-smoothstep(3.33+lead,3.99+lead,t)
				var z:=13.*reach+53.*wrap+4.*squeeze
				var x:=h*(4.*reach-9.*wrap+2.*h*wrap)
				var cross:=_pulse(t,1.21,.38)+_pulse(t,3.73,.43)
				paw+=Vector3(x,6.*reach+(-9.+4.*h)*wrap+(14.*h-3.)*cross,z)
			elif inside:
				paw+=Vector3(h*(7.*reach+3.*hold),7.*reach-3.*hold,16.*reach)
			else:
				paw+=Vector3(-h*7.*reach,10.*reach+7.*nuzzle,31.*reach)
			pose[key+"_hand"]=Transform3D(Basis.IDENTITY,paw)
		var cel:="smile"
		if t>1.09+lead and t<3.64+lead:cel="beam" if nuzzle<.68 else "shy"
		elif absf(t-1.04-lead)<.052 or absf(t-3.71-lead)<.055:cel="blink"
		pair.append({pos=Vector3(-s*width,0,0),yaw=turn,pose=pose,cel=cel})
	return pair
