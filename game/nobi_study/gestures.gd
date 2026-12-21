extends RefCounted
## 动作只产出局部姿态，衣物沿关节继承。时间以秒计，所有循环在待机姿态衔接。
const IDS=["idle","walk","wave","hop","bow","dance","clap","doze"]
const NAMES=["待机","走路","招手","蹦跳","鞠躬","摇摆舞","拍手","打盹"]
const FACES=["","smile","beam","wow","laugh","sleep","wink","shy","pout","tear","love","huffy","grin","taunt",
	"neutral","puzzled","stunned","sparkle","glare","unimpressed","smug","worry","sob","panic","flinch","relieved",
	"blink","yawn","kiss","savor","whistle"]
const WORDS=["随动作","微笑","眯眼笑","惊讶","大笑","打盹","眨单眼","害羞","生气","委屈","爱心眼","气鼓鼓","咧嘴笑","撅嘴",
	"认真听","疑惑","发愣","期待","很生气","无语","得意","担心","大哭","慌张","强忍","松口气",
	"眨眼","哈欠","亲亲","满足","吹气"]

static func face(action:String,t:float,chosen:int) -> String:
	if chosen:return FACES[chosen]
	match action:
		"wave":
			if fmod(t,2.4)>.5 and fmod(t,2.4)<1.86:return "beam"
		"hop":
			var beat:=fmod(t,1.65)
			if beat>.31 and beat<.92:return "laugh"
			if beat>.92 and beat<1.10:return "blink"
		"bow":
			if fmod(t,2.7)>.52 and fmod(t,2.7)<1.73:return "beam"
		"dance":return "wink" if fmod(t,2.4)<.45 else "laugh"
		"clap":return "love" if fmod(t,2.8)<1.5 else "beam"
		"doze":return "sleep"
	return "blink" if fmod(t,3.2)>2.44 and fmod(t,3.2)<2.56 else "smile"

static func sample(action:String,t:float,fruit:bool) -> Dictionary:
	var pose:={}
	var lift:=0.
	var squash:=0.
	var roll:=0.
	var nod:=0.
	var sway:=0.
	var raise:=0.
	var clap:=0.
	var offset:=0.
	match action:
		"hop":
			var beat:=fmod(t,1.65)
			var u:=clampf((beat-.32)/.6,0.,1.)
			lift=4.*u*(1.-u)*39.
			squash=sin(PI*clampf(beat/.32,0.,1.))*.8+sin(PI*clampf((beat-.92)/.34,0.,1.))
			raise=lift*.72
			roll=-sin(u*TAU)*.066
		"bow":
			var beat:=fmod(t,2.7)
			nod=.39*smoothstep(.16,.82,beat)*(1.-smoothstep(1.45,2.25,beat))
			roll=-nod*.11
			clap=nod*1.7
		"dance":
			var a:=TAU*t/1.2
			sway=sin(a)
			roll=.17*sway
			raise=12.-11.*cos(2.*a)
			offset=4.*pow(sin(a),2.)
		"clap":
			var beat:=fmod(t,2.8)
			clap=smoothstep(.0,.35,beat)*(1.-smoothstep(2.26,2.75,beat))*(.74-.26*cos(4.*PI*(beat-.35)))
			offset=3.*clap
			roll=.045*sin(beat*TAU/2.8)
		"doze":
			var breath:=.5-.5*cos(TAU*t/3.6)
			nod=.11+.12*breath
			roll=-.08-.09*breath
			squash=.3+.26*breath
	var body:=Vector3(-4.*sway,lift+offset-3.*squash,nod*5.)
	var trunk:=Basis(Vector3.BACK,roll*.32).scaled(Vector3(1.+.049*squash,1.-.09*squash,1.))
	pose.body=Transform3D(trunk,body)
	pose.tail=Transform3D(Basis.IDENTITY,body)
	var move:=Vector3(-10.*sway,lift+offset-9.*squash-nod*9.,nod*29.)
	var head:=Basis(Vector3.BACK,roll)*Basis(Vector3.RIGHT,nod)
	if fruit:
		move=Vector3(-5.*sway,lift+offset-2.*squash,nod*8.)
		head=Basis(Vector3.BACK,roll*.56)*Basis(Vector3.RIGHT,nod*.57)
	pose.head=Transform3D(head,move)
	for s in [-1.,1.]:
		var key:String="left" if s<0 else "right"
		var kick:=maxf(0.,s*sway)
		pose[key+"_foot"]=Transform3D(Basis(Vector3.RIGHT,.23*kick),Vector3(0,(lift+11.*kick)/(.7 if fruit else .97),kick*13.+lift*.16))
		var hand:=Vector3(s*raise*.18,raise+s*sway*12.,raise*1.58)
		# 拍手时先绕到腹部前方再合掌，避免掌心横穿身体。
		if fruit:
			hand+=Vector3(-s*80.*clap,-7.*clap,146.*sin(clap*PI*.5))
		else:
			hand+=body+Vector3(-s*53.*clap,-2.*clap,56.*sin(clap*PI*.5))
		pose[key+"_hand"]=Transform3D(Basis.IDENTITY,hand)
	return pose
