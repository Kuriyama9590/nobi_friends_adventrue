extends RefCounted
const Cast=preload("res://nobi_study/friend_models.gd")
## 按每只的身体比例出姿势。动作只作用在显示关节上，不挪寻路坐标。
static func band(t:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,t)*(1.-smoothstep(c,d,t))

static func hop(t:float,start:float,span:float)->float:
	var x:=clampf((t-start)/span,0.,1.)
	return 4.*x*(1.-x)

static func frame(s:Dictionary,t:float,i:int,sim,camera:Camera3D,stroke:Vector2,soft:bool)->Dictionary:
	var kind:String=s.kind
	var a:Dictionary=sim.people[i]
	var lead:bool=i==s.lead
	var friend:bool=i==s.friend
	var ids:Array=s.ids
	var j:int=ids.find(i)
	var paired:bool=s.friend>=0
	var mate:int=s.friend if lead else s.lead
	var pos:Vector3=sim.at(i)
	var target:Vector3=sim.at(mate) if mate>=0 else camera.global_position
	var length:float=s.length
	var small:float=Cast.RATIO[i]
	var me:bool=kind in ["pet","greet"]
	var start:float=0. if lead or me else .19 if friend else .32+j*.19
	var amp:=band(t,start,start+(.25 if me else .56),length-(.39 if me else .64),length)
	if amp<=0.:return {}
	var p:=t-start
	var delta:=target-pos
	var toward:=atan2(delta.x,delta.z)
	var view:=camera.global_position-pos
	if camera.projection==Camera3D.PROJECTION_ORTHOGONAL:view=camera.global_basis.z
	var front:=atan2(view.x,view.z)
	var angle:=front if me else lerp_angle(front,toward,.65 if lead or friend else .46)
	var nod:=.0
	var tilt:=.0
	var pan:=.0
	var bob:=.0
	var jump:=.0
	var lean:=.0
	var swing:=.0
	var tuck:=.0
	var carry:=.0
	var raise_l:=.0
	var raise_r:=.0
	var wiggle:=.0
	var flick:=.0
	var pitch:=.0
	var roll:=.0
	var drift:=Vector3.ZERO
	var prop:=""
	var reveal:=.0
	var bite:=.0
	var point:=.0
	var cel:="smile"
	var w:=sin(p*5.3)
	var secondary:=cos(p*4.23)
	var sign_x:=1. if i%2==0 else -1.
	if not me and not lead:
		# 先侧过耳朵和眼睛，再慢半拍转身看向说话的伙伴。
		pan=clampf(angle_difference(angle,toward),-.24,.24)*band(p,.06,.33,1.53,2.46)
		nod=.065*band(p,.1,.4,.7,1.21)
		tilt=sign_x*.11*sin(minf(p*1.63,PI))
		if t>length*.61:cel="beam"
	match kind:
		"greet":
			var side:float=s.side
			var greet:=band(t,.05,.38,1.07,1.68)
			var echo:float=s.index
			var reply:=sin(9.*t-.9)
			angle=front
			cel=["shy","beam","wink","grin","laugh"][i] if echo<2. else ["wink","love","grin","taunt","beam"][i]
			if i==0:
				tilt=-.25*side*greet
				nod=.088*reply*greet
				tuck=.57*greet
			elif i==1:
				raise_r=(.93+.21*reply)*greet
				swing=.5*greet
				nod=.14*band(t,.06,.25,.33,.58)
				tilt=.093*greet
			elif i==2:
				tilt=.22*greet
				raise_l=.76*greet
				nod=-.07*greet
			elif i==3:
				jump=.105*hop(t,.28,.44)+.047*hop(t,.76,.34)
				roll=.12*reply*greet
				raise_l=.48*greet
				raise_r=.91*greet
			else:
				jump=.075*hop(t,.18,.46)
				raise_l=(.77+.34*reply)*greet
				raise_r=(.77-.34*reply)*greet
				tilt=-.16*side*greet
			flick=reply*(.55+.24*echo)*greet
			if s.part=="paw":raise_l=greet
		"pet":
			var side:float=s.side
			var touch:=clampf(stroke.length(),0.,1.)
			var scratch:=sin(p*(8.1+i*.39))*(.62+.38*touch)
			angle=lerp_angle(a.face,front,.85)
			flick=(scratch+stroke.x)*.72
			pan=-stroke.x*.16
			match s.part:
				"belly":
					tuck=.66+.17*scratch
					pitch=-.075-.038*scratch
					nod=-.17+.046*scratch
					bob=-3.8+1.96*scratch
					roll=.036*scratch*side
					wiggle=.83
					cel="laugh" if scratch>-.38 else "beam"
				"ear","leaves":
					tilt=-side*(.204+.024*scratch)+stroke.x*.096
					nod=.076+stroke.y*.096
					lean=.044
					bob=-3.2+1.74*scratch
					flick-=side*.78
					tuck=.29
					cel="sleep" if p>.44 else "shy"
					if i==3:cel="wink" if p<.81 else "beam"
				"paw":
					if side>0.:raise_r=1.
					else:raise_l=1.
					tilt=side*.133
					cel="wink" if i in [2,3] else "beam"
					jump=.054*hop(t,.06,.38)
				_:
					tilt=-side*.15+stroke.x*.113
					nod=.094+.055*secondary
					tuck=.42
					bob=2.*w
					cel="love" if i in [0,1] and p>.81 else "shy" if i==2 else "beam"
		"sneak","cake","chestnut":
			var sneak:bool=kind=="sneak"
			var split:=4.35 if sneak else 2.54
			# 先亮整盘，再按接到的次序捧起小碟。小个子最先吃，分蛋糕的最后尝。
			var delay:=0. if i==4 else 1.18 if lead else .19+j*.19
			var share:=split+delay*.72
			var taste:=band(t,share+.65,share+1.22,share+1.66,share+2.08)
			if lead:
				carry=band(t,.24,.87,length-.85,length-.29)
				prop="Cake" if kind=="chestnut" else "Strawberry"
				reveal=carry
				tilt=-.099*band(p,.2,.76,1.,1.5)
				if sneak:
					var offer:=band(t,.69,1.48,2.16,2.67)
					angle=lerp_angle(angle,toward,.72*offer)
					var catch:=band(t,1.96,2.52,3.71,4.51)
					angle=lerp_angle(angle,front,.47*catch)
					cel="pout" if 2.51<t and t<3.62 else "wink" if t>=3.62 else "smile"
					tilt=-.16*catch
					raise_l=catch
					point=offer*.91
					nod=-.17*catch
				angle=lerp_angle(angle,front,.67*smoothstep(split-.15,split+.49,t))
				if kind!="chestnut" and t>split+.42:prop="Slice"
			if sneak and i==0:
				var sneak_in:=band(t,.57,1.72,2.05,2.78)
				var startle:=band(t,2.21,2.51,3.49,4.18)
				angle=lerp_angle(angle,toward,.55*sneak_in)
				lean=clampf(delta.length()-1.077,0.,.235)*sneak_in
				nod=.29*sneak_in-.15*startle
				angle=lerp_angle(angle,front,.63*startle)
				jump=.047*hop(t,2.36,.31)
				tuck=.76*startle
				raise_l=.77*sneak_in
				cel="sleep" if 1.59<t and t<2.24 else "shy" if t>2.23 else "smile"
				if 4 in ids and t>split:
					var d:Vector3=sim.at(4)-pos
					angle=lerp_angle(angle,atan2(d.x,d.z),.48*band(t,split,split+.49,split+1.,split+1.61))
					point=band(t,split,split+.35,split+1.,split+1.68)
			if t>=share:
				if not lead:
					prop="Slice" if kind!="chestnut" else "Cake"
					reveal=band(t,share,share+.5,length-.77,length-.24)
					carry=reveal
				bite=taste
				nod+=.185*taste
				angle=lerp_angle(angle,front,.56*smoothstep(share,share+.86,t))
				if taste>.45:cel="sleep"
				elif t>share+1.3:
					cel="laugh" if i in [0,4] else "beam"
					tilt=.1*sign_x
					bob=1.7*sin(t*12.)
		"cocoa","milk","berry":
			if lead:
				prop={"cocoa":"Cocoa","milk":"Tea","berry":"Berry"}[kind]
				carry=band(t,.15,.71,length-.92,length-.31)
				reveal=carry
				bite=band(t,1.05,1.69,2.12,2.66)
				angle=lerp_angle(front,angle,smoothstep(2.02,2.92,t))
				point=band(t,2.49,3.4,4.25,4.9)
				nod=.17*bite
				tilt=.115*sin(t*3.21)*carry
				cel="sleep" if bite>.32 else "beam" if t>2.29 else "smile"
			elif friend:
				var warm:=band(t,2.76,3.63,4.23,4.97)
				tuck=.61*warm
				lean=.119*warm
				nod=.15*warm
				if warm>.55:cel="sleep"
		"train","card","carrot","flowers","read":
			if lead:
				prop={"train":"Train","card":"Souvenir","carrot":"Carrot","flowers":"Bouquet","read":"Storybook"}[kind]
				carry=band(t,.16,.71,length-.89,length-.35)
				reveal=carry
				angle=lerp_angle(front,angle,.59*band(t,1.42,2.48,4.21,5.51))
				nod=.15*band(t,.32,.84,1.69,2.11)+.056*w
				tilt=.075*w if kind=="train" else -.13
				point=band(t,1.79,2.76,3.74,4.39)
				if kind=="carrot":jump=.089*hop(t,2.45,.49)+.055*hop(t,3.14,.36)
				if kind=="train":swing=sin(p*3.74)*.89
				if kind=="read":pan=.16*sin(p*2.4)
				cel="wink" if kind=="carrot" and t>2.5 else "beam" if t>3.35 else "smile"
			elif friend:
				var peek:=band(t,1.59,2.7,3.56,4.38)
				lean=.117*peek
				nod=.17*peek
				tilt=.13*peek
				if kind=="flowers":
					var sneeze:=band(t,3.32,3.64,3.75,4.06)
					nod-=.39*sneeze
					jump=.071*hop(t,3.57,.41)
					if sneeze>.01:cel="sleep"
				elif kind=="train":
					pan=.26*sin(p*3.74-.83)
					raise_r=peek
		"portrait":
			if lead:
				prop="Camera"
				reveal=band(t,.08,.73,4.84,5.39)
				carry=reveal
				bite=band(t,.8,1.56,2.46,3.15)
				tilt=.13*sin(t*3.2)*bite
				angle=lerp_angle(angle,toward,.43*bite)
				cel="wink" if bite>.44 else "shy" if t>2.92 else "smile"
				jump=.089*hop(t,3.18,.4)
			else:
				var pose:=band(p,.56,1.24,2.52,3.25)
				cel="taunt" if i==2 and t>1.74 else "beam" if pose>.26 else "laugh"
				raise_r=.97*pose
				if i==4:raise_l=pose
				tilt=sign_x*.22*pose
				if friend and t>3.05:point=sin((t-3.)*PI)
		"snow":
			var brush:=band(t,1.,1.56,2.21,2.72)
			var back:=band(t,2.57,3.16,3.75,4.47)
			if lead:
				raise_r=brush
				swing=.81*brush*w
				tilt=-.21*back
				lean=.083*brush
				cel="sleep" if back>.61 or not paired and brush>.44 else "beam"
			if friend:
				nod=.18*brush
				flick=-brush*.9
				cel="sleep" if brush>.31 else "wink" if t>2.3 else "smile"
				raise_l=back
				jump=.072*hop(t,2.97,.42)
		"shadow":
			var echo:=t-(0. if lead else .65 if friend else 1.1+j*.118)
			var one:=band(echo,.16,.52,.89,1.2)
			var two:=band(echo,1.07,1.42,1.73,2.04)
			angle=lerp_angle(front,angle,.43)
			raise_r=one
			raise_l=two
			tilt=(one-two)*.21
			jump=.104*hop(echo,2.02,.57)
			cel="laugh" if t>3.26 else "wink" if two>.37 else "smile"
		"wink":
			var blink:=band(t,1.37,1.66,1.97,2.11) if lead else band(t,2.59,2.84,3.33,3.67)
			if friend or lead:
				lean=.076*band(t,.42,1.06,1.97,2.55)
				tilt=.19*blink
				cel="wink" if blink>.36 else "shy" if lead and t>2.13 else "laugh" if t>3.79 else "smile"
				if friend:raise_r=blink
		"yawn":
			var yawn:=band(t-(0. if lead else .88+j*.31),.45,1.03,1.81,2.56)
			tilt=.174*sign_x*yawn
			nod=-.24*yawn
			tuck=.73*yawn
			flick=-.94*yawn
			cel="sleep" if yawn>.23 else "smile"
		"breath":
			var breath:=.5+.5*sin(p*6.24-i*.38)
			var rest:=1.-smoothstep(2.03,4.75,p)
			nod=.145*rest+.082*rest*breath
			bob=(-5.+4.*breath)*rest
			tuck=.74*rest
			tilt=.12*sign_x*(1.-rest)
			cel="sleep" if p<1.44 else "beam"
		"waltz":
			var beat:=t-.23*j
			angle=lerp_angle(front,angle,.26)+.28*w
			tilt=.13*w
			swing=.4*w
			raise_r=.41+.49*secondary
			raise_l=.41-.49*secondary
			wiggle=.89
			for offset in [.6,1.36,2.12,2.81,3.51]:
				jump+=.082*hop(beat,offset,.45)
			cel="laugh" if t>2.55 else "beam"
		"lean":
			if not (lead or friend):return {}
			var close:=band(t,.32,1.46,3.63,4.87)
			angle=lerp_angle(front,toward,.133)
			var side:float=signf(delta.dot(Vector3.RIGHT.rotated(Vector3.UP,angle)))
			var space:=clampf((delta.length()-.91)*.5,0.,.125)
			drift=delta.normalized()*space*close
			tilt=-.149*side*close
			nod=.08*close
			tuck=.26*close
			cel="sleep" if close>.7 else "shy" if lead else "beam"
		"look":
			var listen:=band(p,.26,.68,1.43,1.81)
			tilt=.23*listen
			nod=-.166*band(p,1.42,1.99,2.71,3.34)
			pan=-.33*listen+.27*band(p,1.41,1.89,2.56,3.11)
			flick=sin(p*13.)*listen
		"stretch":
			var stretch:=band(p,.16,.82,2.14,2.84)
			raise_l=stretch
			raise_r=stretch
			nod=-.167*stretch
			bob=5.*stretch
			cel="sleep" if stretch>.36 else "beam"
		"signal":
			var cue:=p if lead else p-1.26-j*.21
			var go:=band(cue,.15,.56,1.42,1.96)
			raise_r=go
			if lead:raise_l=go
			jump=(.131 if lead else .069)*hop(cue,.42,.49)
			tilt=.16*sign_x*go
			flick=go*sin(t*8.)
			cel="laugh" if t>2.7 else "beam"
	var strength:=.43 if soft else 1.
	var b:=amp*strength
	var head:=Basis(Vector3.UP,pan*b)*Basis(Vector3.RIGHT,nod*b)*Basis(Vector3.BACK,tilt*b)
	var pose:={"head":Transform3D(head,Vector3(lean*pan*52.,bob,lean*38.)*b)}
	var body_bob:=Vector3(0.,bob*.87,0.)*b
	pose.body=Transform3D(Basis(Vector3.BACK,-tilt*.21*b),body_bob)
	pose.tail=Transform3D(Basis(Vector3.UP,.18*w*b),body_bob)
	for q in [-1.,1.]:
		var key:String="left" if q<0 else "right"
		var lift:float=raise_l if q<0 else raise_r
		var stretch:float=maxf(tuck,carry)
		var hand:=Vector3(-q*stretch*35.+swing*9.,(14.+6.*w)*lift+tuck*9.+bob,lift*17.+tuck*31.)
		hand*=b
		var hold:=Vector3(-q*(65.-(21. if i!=4 else 28.))+swing*11.,12.+bite*11.+point*3.+lift*6.+bob,(39.+point*8.)*(2.53 if i==4 else 1.))
		if i==4:
			hold.x*=1.62
			hold.y=-6.+bite*12.
		if prop=="Train":
			# 小火车从身侧探出去，右手搭住车顶，另一手随轮子节奏摇摆。
			hold=Vector3(-q*19.+swing*12.,-29.+swing*2.,61.) if q>0. else Vector3(5.,6.*swing,14.)
		elif prop in ["Strawberry","Cake"]:
			hold.y=-9.+point*4.+bite*6.+lift*4.
		elif prop in ["Slice","Cocoa","Tea","Berry","Bouquet","Storybook","Souvenir"]:
			hold.y=(-19. if i==4 else 1.)+bite*9.+point*3.
		hand=hand.lerp(hold,carry*amp)
		pose[key+"_hand"]=Transform3D(Basis(Vector3.BACK,q*lift*.38*b),hand)
		var kick:float=b*(wiggle*maxf(0.,q*w)+minf(jump*8.,1.)*.72)
		pose[key+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.48*kick),Vector3(0,kick*7.,kick*12.))
	var facing:=lerp_angle(a.face,angle,amp)
	drift+=Vector3(sin(facing),0.,cos(facing))*lean*small
	drift.y=jump*sqrt(small) if not soft else 0.
	return {"pose":pose,"cel":cel if amp>.27 else "smile","offset":drift*b,
		"rot":Vector3(pitch*b,facing,roll*b),"flick":flick*b,"pulse":w*b,"kind":kind,
		"prop":prop,"reveal":reveal*amp,"bite":bite,"point":point,"tilt":tilt*b,
		"press":s.side*(.67+.26*stroke.length()+.086*w)*b if kind=="pet" and s.part=="ear" else 0.,
		"cream":kind=="sneak" and i==0 and t>=1.89 and t<4.72,
		"flash":kind=="portrait" and lead and not soft and t>=2.19 and t<2.34,
		"powder":kind=="snow" and ((friend and paired) or (lead and not paired)) and t>1.68 and t<2.59}

static func accents(m:Node3D,i:int,pose:Dictionary)->void:
	var flick:float=pose.flick
	var w:float=pose.pulse
	if i==4:
		for j in m.blades.size():
			var blade:Node3D=m.blades[j]
			var bend:float=flick*.146+w*.065*(j-1)-.46*float(pose.tilt)
			blade.transform=Transform3D(Basis(Vector3.BACK,bend),Vector3.ZERO)*blade.transform
		return
	if i==2:
		var hinge:=Vector3(42,51,38)
		var turn:=Basis(Vector3.RIGHT,minf(.02,flick*.081))*Basis(Vector3.BACK,.069*flick+.031*w)
		m.ear_motion=Transform3D(turn,hinge-turn*hinge)*m.ear_motion
	if i==3:
		m.cat_tail.rotation.y+=w*.31
		m.cat_tail.rotation.z+=.12*flick
	for mat in [m.surface,m.outline]:
		mat.set_shader_parameter("flick",flick*5.9+w*.79)
		mat.set_shader_parameter("breath",.23*w-.47*flick)
		if i==2:mat.set_shader_parameter("ear_motion",m.ear_motion)
