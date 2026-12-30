extends RefCounted
## 同一张河床决定可走范围、入水深度、拾取点和浮起高度。
## 泼水与划水只接管本帧的造型。没有独立场景、强制组队或离岸传送。
const Park=preload("res://snow_street/river_park.gd")
const Cast=preload("res://nobi_study/friend_models.gd")
const NEVER:=-100.
var splashed:=[NEVER,NEVER,NEVER,NEVER,NEVER]
var toward:=[0.,0.,0.,0.,0.]
var progress:=[0.,0.,0.,0.,0.]
var recorded:=[false,false,false,false,false]

static func near_bay(a:Dictionary)->bool:
	return a.zone==0 and a.p.x>75. and a.p.y>11. and a.p.y<17.

static func wet(a:Dictionary)->bool:
	return near_bay(a) and a.p.x>Park.shore_x(a.p.y)+.015 and Park.allows(a.p)

static func speed(a:Dictionary)->float:
	if not near_bay(a):return 1.
	var depth:=Park.depth(a.p)
	# 过水线保持连续，胸前的水深足够时换成短划。
	return 1.-.27*smoothstep(0.,.12,depth)-.33*smoothstep(.12,.26,depth)

static func surface(p:Vector2)->float:
	return maxf(Park.WATER_Y,Park.height_at(p))

static func pick(origin:Vector3,ray:Vector3,flat:Vector3)->Vector3:
	# 水面或草坡在街道标高以下。只沿第一次穿过地形的射线取点，不把河心吸回岸边。
	if ray.y>=-.018:return flat
	var begin:=maxf(0.,-origin.y/ray.y)
	var end:=(Park.WATER_Y-origin.y)/ray.y
	if end<=begin:return flat
	var near_pt:=origin+ray*begin
	var far_pt:=origin+ray*end
	if maxf(near_pt.x,far_pt.x)<53. or minf(near_pt.x,far_pt.x)>84.:return flat
	if maxf(near_pt.z,far_pt.z)<-55. or minf(near_pt.z,far_pt.z)>21.:return flat
	var count:=clampi(ceili((end-begin)/.14),8,800)
	var prev:=begin
	for n in range(count+1):
		var at:=lerpf(begin,end,float(n)/count)
		var q:=origin+ray*at
		var uv:=Vector2(q.x,q.z)
		if q.x<53. or q.x>84. or q.z<-55. or q.z>21.:
			if n==0 and origin.y>=0.:return flat
			prev=at
			continue
		if q.y<=surface(uv)+.0001:
			for j in 11:
				var half:=(prev+at)*.5
				var sample:=origin+ray*half
				if sample.y>surface(Vector2(sample.x,sample.z)):prev=half
				else:at=half
			return origin+ray*at
		prev=at
	return flat

func update(sim,dt:float)->void:
	for i in 5:
		var a:Dictionary=sim.people[i]
		if not wet(a):
			recorded[i]=false
			progress[i]=0.
			splashed[i]=NEVER
			continue
		if a.moving and not recorded[i] and Park.depth(a.p)>=Park.FLOAT_START:
			progress[i]+=dt
			if progress[i]>=.19:
				recorded[i]=true
				sim.days.diary.record(sim,"浅水湾",[i],"在砂岸边游了一小段。")

func play(sim)->bool:
	var i:int=sim.selected
	var a:Dictionary=sim.actor()
	if not near_bay(a) or not sim.days.river.active(sim):return false
	if sim.pace<=0.:
		sim.say("让时间继续走，再来玩水吧。")
		return true
	if not wet(a):
		# 岸边互动会给整队派路。领队先到岸时，不能顺手清掉后面伙伴的待办。
		if sim.has_route(sim.team(i)):
			sim.say("本队还有行程，等大家停下再去游泳吧。")
		elif sim.visit("浅水湾"):
			sim.say("去浅水湾游一圈，往草坡走就能上岸。")
		return true
	if not a.tasks.is_empty() or a.busy!="":
		sim.say("游到落脚点再泼水吧。")
		return true
	if sim.time-splashed[i]<1.5:
		sim.say("等水花落下再泼吧。往草坡走就能上岸。")
		return true
	var friend:=-1
	var best:=2.18
	for j in 5:
		var b:Dictionary=sim.people[j]
		if j==i or not wet(b) or not b.tasks.is_empty() or b.busy!="":continue
		var gap:float=a.p.distance_to(b.p)
		if gap>.12 and gap<best:
			friend=j
			best=gap
	splashed[i]=sim.time
	toward[i]=a.face
	var who:=[i]
	if friend>=0:
		var delta:Vector2=sim.people[friend].p-a.p
		toward[i]=atan2(delta.x,delta.y)
		toward[friend]=toward[i]+PI
		splashed[friend]=sim.time+.39
		who.append(friend)
		sim.say(sim.HEROES[friend]+" 也回敬了一捧水！")
	else:sim.say("扑通！水花落在了自己的鼻尖。")
	sim.days.diary.record(sim,"玩水",who,"一起打了场小水仗。" if friend>=0 else "捧起一片亮晶晶的水花。")
	return true

func frame(i:int,a:Dictionary,t:float,root:Vector3,quiet:bool)->Dictionary:
	var depth:=Park.depth(a.p)
	var ratio:float=Cast.RATIO[i]
	# 小个子略早浮起。与岸边接触时先踩底，鼻尖抬起后再把脚收向身后。
	var weight:=smoothstep(Park.FLOAT_START*ratio,Park.FLOAT_FULL*sqrt(ratio),depth)
	var seconds:float=t-splashed[i]
	var play:=0. if a.moving else smoothstep(0.,.2,seconds)*(1.-smoothstep(.94,1.42,seconds))
	var toss:=smoothstep(.18,.51,seconds)*(1.-smoothstep(.54,.97,seconds))*play
	var phase:float=t*3.1+i*1.17+a.stride*2.8
	var swim:float=weight*(1. if a.moving else .47)
	var sway:=0. if quiet else sin(phase)
	var lean:float=(.42 if i==4 else .73)*swim*(1.-.53*play)
	var pitch:=lean+.021*sway*weight
	var turn:float=lerp_angle(a.face,toward[i],play)
	var roll:=sway*swim*.075
	var draft:=.155*ratio
	var floating:=Park.WATER_Y-draft+(.012*sway+.036*toss)*ratio
	root.y=lerpf(Park.height_at(a.p),floating,weight)
	var pose:={}
	pose.head=Transform3D(Basis(Vector3.RIGHT,-pitch-.09*weight-.12*toss),Vector3(0.,4.*weight+4.*toss,0.))
	for side in [-1,1]:
		var stem:="left_" if side<0 else "right_"
		var beat:=phase+(.0 if side<0 else PI)
		var stroke:=sin(beat)*swim
		var reach:=cos(beat)*swim
		var arm:=Vector3(side*(8.*swim+6.*stroke-15.*play),8.*stroke-5.*swim+35.*toss,15.*swim+30.*reach+42.*toss)
		pose[stem+"hand"]=Transform3D(Basis(Vector3.RIGHT,-.6*reach),arm)
		pose[stem+"foot"]=Transform3D(Basis(Vector3.RIGHT,.51*swim+.23*stroke),Vector3(0.,7.*swim+5.*stroke,-18.*swim-9.*stroke))
	var ripples:=smoothstep(0.,.07,depth)*(.39+.47*swim+.58*toss)
	return {"pose":pose,"pitch":pitch,"roll":roll,"turn":turn,"root":root,"floating":weight,
		"cel":"beam" if toss>.02 else "smile","splash":seconds,"ripples":ripples}

static func fountain(node:Node3D,i:int,f:Dictionary,quiet:bool)->void:
	var age:float=f.splash-.34
	if quiet or age<0. or age>1.05:return
	var ratio:float=Cast.RATIO[i]
	node.position=Vector3(f.root.x,Park.WATER_Y,f.root.z)
	node.rotation.y=f.turn
	node.visible=true
	for j in node.get_child_count():
		var drop:Node3D=node.get_child(j)
		var t:=age-.028*(j%5)
		var power:float=(1.87+.53*sin(27.*j))*sqrt(ratio)
		var height:float=.065*ratio+power*t-4.905*t*t
		if t<0. or height<=0.:
			drop.scale=Vector3.ONE*.0001
			continue
		var spread:=.83*cos(j*3.7)
		drop.position=Vector3(spread*(.16+t),height,.22*ratio+t*(1.2+.54*sin(9.*j)))
		drop.rotation.x=atan2(1.2,power-9.81*t)
		drop.scale=Vector3(.036,.068,.036)*(.8+.25*sin(j*15.))*ratio
