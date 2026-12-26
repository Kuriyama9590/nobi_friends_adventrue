extends RefCounted
## 嘴形随同一段音节走。先接住眼神，再听对方把话说完，轮到自己时才抬手。
const Paws=preload("res://nobi_study/paw_reach.gd")
const BUSY:=["chew","kiss","bite","munch","sleep","yawn","savor","whistle","inhale"]
const OPEN:=["smile","grin","beam","laugh","joy","wow","puzzled"]

static func quiet(g)->void:
	for m in g.art.models:
		m.ink.perform(Vector2.ZERO,Vector2.ZERO,"",false)

static func _mate(g,who:int,words:String)->int:
	var pick:=-1
	var near:=INF
	for i in 5:
		var mate:Node3D=g.art.models[i]
		if i==who or not mate.visible:continue
		if words.contains(g.sim.HEROES[i]):return i
		var dist:float=mate.position.distance_squared_to(g.art.models[who].position)
		if dist<near:
			pick=i
			near=dist
	return pick

static func _beat(t:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,t)*(1.-smoothstep(c,d,t))

static func paint(g)->void:
	var sound=g.chatter
	var line=sound.phrase
	var tale=g.tale
	var stage:bool=tale.guiding() and not g.eve.active and not g.yard.active
	if line==null or g.ui.motion_off or g.snapping or g.fitting.active or g.arcade.active:
		quiet(g)
		return
	var who:int=line.role
	if g.yard.active:
		if g.yard.voice!=[who,line.who_text]:
			quiet(g)
			return
	elif g.eve.active:
		var words:Array=g.eve.spoken_line
		if words.size()!=2 or words[0]!=g.sim.HEROES[who] or words[1]!=line.who_text:
			quiet(g)
			return
	elif stage:
		if not tale.visible() or tale.old.is_empty() or tale.old.speaker!=who or tale.old.text!=line.who_text:
			quiet(g)
			return
	var actor:Node3D=g.art.models[who]
	if not actor.visible:
		quiet(g)
		return
	var listener:=_mate(g,who,line.who_text)
	var t:float=sound.elapsed
	var salt:int=line.who_text.hash()
	var end:float=sound.attack+line.span
	var voice:Vector2=sound.lips(who,line.who_text)
	var feeling:String=line.mood
	var focus:=_beat(t,.03,.29,.67,1.04)
	var answer:=_beat(t,.76,1.18,maxf(end,1.4),maxf(end+.57,1.91))
	for i in 5:
		var m=g.art.models[i]
		var ink=m.ink
		var face:String=ink.cel
		var lead:=i==who
		var active:bool=m.visible and face not in BUSY
		if not active or not lead and i!=listener:
			ink.perform(Vector2.ZERO,Vector2.ZERO,"",false)
			continue
		var turn:=Vector2.ZERO
		var other:int=listener if lead else who
		var sign_x:=1. if salt%2 else -1.
		if other>=0:
			var delta:Vector3=g.art.models[other].position-m.position
			sign_x=clampf(delta.dot(m.global_basis.x.normalized())*2.5,-1.,1.)
		var lid:=""
		var timer:=t if lead else t-.21-.047*i
		# 一问一答时错开眨眼。看书和举道具时眼神先往下落一拍。
		var blink_at:=.43+.135*(salt%6) if lead else .19+.127*((salt+i*7)%6)
		var blink:=fposmod(timer-blink_at,3.36+.193*i)
		var blink_now:=blink<.118 and timer>=.0
		if lead:
			var down:=1. if stage and tale.st.key in ["menu","pages","market","paper","sewing","album"] else .35
			turn=Vector2(sign_x*(3.*focus+4.*answer),down*(3.*focus-1.6*answer))
			if feeling=="惊":turn.y-=2.*focus
			if face in ["beam","laugh"] and (t<.34 or t>1.38):lid="smile"
			elif face in ["smile","grin"] and feeling=="笑" and timer>.39 and timer<.91:lid="beam"
			elif face in ["smile","grin"] and feeling=="惊" and t<.57:lid="wow"
			elif face=="wow" and t>.94:lid="smile"
			elif blink_now and face in OPEN and face!="beam":lid="blink"
		else:
			var attentive:=_beat(timer,.0,.28,maxf(1.,end-.17),maxf(1.69,end+.67))
			turn=Vector2(sign_x*4.*attentive,-1.9*attentive)
			if blink_now and face in OPEN:lid="blink"
			elif face=="beam" and timer>.03 and timer<1.13:lid="smile"
			elif face in ["smile","grin"] and feeling in "笑柔" and timer>1.1 and timer<1.87:lid="beam"
			elif face in ["smile","grin"] and feeling in "急惊" and timer>.21 and timer<.81:lid="wow"
		if face not in OPEN:turn=Vector2.ZERO
		var talk:bool=lead and (t<end+.15 or not sound.reply.is_empty())
		ink.perform(voice if talk else Vector2.ZERO,turn,lid,talk)

# 在角色摆好基础动作后、拿道具之前调用。只动明确空着的那只爪子。
static func paw(m,side:int,lift:float,reach:float,fold:float)->void:
	var key:="left_hand" if side<0 else "right_hand"
	var hand:Node3D=m.parts[key]
	var fruit:bool=m.hero=="Yesbi"
	var body:Transform3D=Transform3D.IDENTITY if fruit else m.parts.body.transform
	var p:Vector3=body.affine_inverse()*hand.position
	p+=Vector3(-side*fold,lift,reach)
	hand.position=body*Paws.fit(p,fruit)
	hand.rotation.z+=side*lift*.022
