extends RefCounted
## 雪兔书签只是一段寻物进度。伙伴和家具均借用现场状态，不占行程或物品栏。
const Choices = preload("res://snow_street/companion_choices.gd")
const Pose = preload("res://snow_street/companion_pose.gd")
const OWNER := 2
const PLACES := ["沙发", "餐桌", "冰箱"]
const REACH := 1.55
const LENGTH := 4.6
# 一楼冰箱朝 -X，下方杏色磁贴的下沿。坐标沿用 home_handmade 的门面标注。
const MAGNET := Vector3(18.46,1.36,2.54)
const REQUEST := "Bibi　我在沙发上看点心书，用雪兔书签夹住了草莓派那页。抄完做法，兔子怎么不见了？"
const ENDING := "Bibi　谢谢！我把做法贴到冰箱上时，连书签也一起夹在磁贴下了。还好露出两只耳朵！"
const CLUES := [
	"沙发上有对兔耳朵！不过，Bibi 好像是趴在餐桌上写字的。",
	"我收餐桌时看见一支红铅笔。沙发上那点白色，会是书签吗？",
	"",
	"我还以为沙发上蹲了只兔子呢。写字那会儿，Bibi 在餐桌旁。",
	"我借给 Bibi 的红铅笔还在餐桌上！咦，沙发那边也白白的。"
]
enum { IDLE, ASK, TABLE, FRIDGE, FOUND, DONE }
var step := IDLE
var finder := -1
var witness := -1
var paused := false
var message := ""
# 只在现场短暂借用伙伴的动作和纸卡。读档、暂离或找错时不重播。
var _shown_at := -INF
var _offered:Node3D

func active() -> bool:
	return step in range(ASK, DONE)

func save() -> Dictionary:
	if step == IDLE:return {}
	return {"step":step, "finder":finder, "witness":witness, "paused":paused}

func restore(data:Variant) -> bool:
	if not data is Dictionary or data.size()!=4 or not data.has_all(["step","finder","witness","paused"]):return false
	if not data.step is int or data.step not in range(ASK,DONE+1):return false
	if not data.finder is int or data.finder not in range(5) or data.finder==OWNER:return false
	if not data.paused is bool or (data.paused and data.step==DONE):return false
	if not data.witness is int:return false
	# 先看餐桌或直达藏点时没有目击者，沿用旧档的 -1 空值。
	if data.witness==-1:
		if data.step==TABLE:return false
	elif data.step==ASK or data.witness not in range(5) or data.witness in [OWNER,data.finder]:return false
	step=data.step
	finder=data.finder
	witness=data.witness
	paused=data.paused
	message=""
	interrupt()
	return true

func hint(sim) -> String:
	match step:
		IDLE:return REQUEST
		ASK:return "走到一楼另一位伙伴身边，问问谁见过 Bibi 抄做法。"
		TABLE:return sim.HEROES[witness]+"　"+CLUES[witness]
		FRIDGE:return "餐桌上有红铅笔，还有半张便签。上面写着「抄好啦，贴到冰箱门上！」"
		FOUND:return "冰箱磁贴下露出一对纸耳朵。找到雪兔书签了！请 "+sim.HEROES[finder]+" 在一楼亲手交给 Bibi。"
	return ENDING

static func place(sim) -> String:
	var a:Dictionary=sim.actor()
	for name in PLACES:
		var spot:Array=sim.Plan.PLACES[name]
		var point:=Vector2(spot[1],spot[2])
		if a.zone==spot[0] and a.p.distance_to(point)<=REACH and sim.nav.clear(a.zone,a.p,point):return name
	return ""

static func _ready(sim,i:int) -> bool:
	var a:Dictionary=sim.people[i]
	return a.zone==1 and Choices.free_to_play(a) and a.remaining<=0. and not a.bath_wait

func blocked(sim) -> String:
	if paused:return "线索收好了。"
	if step==DONE:return ""
	if step==IDLE and sim.selected==OWNER:return "换一位伙伴，帮 Bibi 找书签吧。"
	if active() and sim.selected!=finder:return "切回 "+sim.HEROES[finder]+" 就能接着找。"
	if sim.pace<=0.:return "时间暂停了，继续后再找吧。"
	if sim.actor().zone!=1:return "回到家里一楼再找吧。"
	var days=sim.days
	if not days.habits._open(sim) or sim.manual or days.duet.action!="" or not days.bonds.action.is_empty() \
			or days.games.active() or days.furniture.reading.active() or not _ready(sim,sim.selected):
		return "等手里的事忙完再找吧，原来的安排会保留。"
	return ""

func nearby(sim,i:int) -> bool:
	return i in range(5) and i!=sim.selected and _ready(sim,i) and Choices.near(sim,sim.selected,i)

func interrupt() -> void:
	_shown_at=-INF
	_offered=null

func _pose(game,i:int,kind:String,t:float,lead:int,other:=-1) -> Dictionary:
	var event:={"kind":kind,"length":LENGTH,"lead":lead,"friend":other,"ids":[lead,other] if other>=0 else [lead]}
	return Pose.frame(event,t,i,game.sim,game.camera,Vector2.ZERO,game.ui.motion_off)

# 临时外借的道具也交给 moments 的逐帧清理。只有离开磁贴、两人接手时才脱离捧卡姿势。
func _card(game,i:int,at:Vector3,angle:float,pitch:=0.) -> void:
	var props=game.art.moments.props
	var card:Node3D=props.take(game.art,"Souvenir",i)
	# 道具池按人物留槽。接手的那一帧对调缓存，沿用刚递出的节点及其网格。
	if step==DONE and i==finder:
		_offered=card
	elif i==OWNER and is_instance_valid(_offered) and props.pieces.get("Souvenir"+str(finder))==_offered:
		card.hide()
		props.used.erase(card)
		props.pieces["Souvenir"+str(finder)]=card
		props.pieces["Souvenir"+str(OWNER)]=_offered
		card=_offered
		props.reveal(card)
		_offered=null
	var face:=Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,pitch)
	card.global_transform=Transform3D(face.scaled(Vector3.ONE*props.SCALE.Souvenir),at)

func _pickup(game,t:float) -> Dictionary:
	var frame:=_pose(game,finder,"card",t,finder)
	if frame.is_empty() or game.ui.motion_off or t>=1.1:return frame
	var origin:Vector3=game.sim.at(finder)
	var delta:=MAGNET-origin
	var pull:=smoothstep(.6,1.1,t)
	var front:float=game.camera.global_rotation.y
	var face:=atan2(delta.x,delta.z)
	# 站在冰箱侧面，向纸签抬爪。让出正脸，纸签从磁贴下落到同一只的两爪之间。
	var turn:=lerp_angle(front,face,.41)
	frame.rot.y=lerp_angle(frame.rot.y,turn,Pose.band(t,0.,.35,.6,1.1))
	var reach:=_pose(game,finder,"shadow",t,finder)
	if not reach.is_empty():
		var look:=_pose(game,finder,"look",2.2,finder)
		frame.pose.head=frame.pose.head.interpolate_with(look.pose.head,Pose.band(t,0.,.45,.6,1.1))
		var key:="right_hand" if sin(face-turn)>0. else "left_hand"
		var hand:Transform3D=reach.pose.right_hand
		frame.pose[key]=frame.pose[key].interpolate_with(hand,1.-pull)
	var grip:Vector3=origin+Basis(Vector3.UP,frame.rot.y)*Vector3(0.,.155,.33)*game.art.RATIO[finder]
	frame.prop=""
	_card(game,finder,MAGNET.lerp(grip,pull),lerp_angle(-PI*.5,front,.26+.74*pull))
	return frame

# 如果另一只挡在两爪之间，不让纸签穿过它。和远距、减弱动态一样只切换持有人。
func _clear_pass(game,a:Vector3,b:Vector3) -> bool:
	var camera:Camera3D=game.camera
	if camera.is_position_behind(a) or camera.is_position_behind(b):return false
	var start:=camera.unproject_position(a)
	var end:=camera.unproject_position(b)
	for j in game.sim.people.size():
		if j in [finder,OWNER] or game.sim.people[j].zone!=1:continue
		var body:Vector3=game.sim.at(j)+Vector3.UP*.34*game.art.RATIO[j]
		if camera.is_position_behind(body):continue
		var point:=camera.unproject_position(body)
		var radius:=point.distance_to(camera.unproject_position(body+camera.global_basis.x*.48*game.art.RATIO[j]))
		if Geometry2D.get_closest_point_to_segment(point,start,end).distance_to(point)<radius:return false
	return true

func _handover(game,i:int,t:float) -> Dictionary:
	var sim=game.sim
	var a:Vector3=sim.at(finder)
	var b:Vector3=sim.at(OWNER)
	var front:float=game.camera.global_rotation.y
	var view:=Basis(Vector3.UP,front)
	var side:=signf((b-a).dot(view.x))
	# Souvenir 原点在下沿。两手托住左右边，和捧卡的身体一起略向对方转。
	var offer_angle:=front+side*.28
	var hold_angle:=front-side*.4
	var grip:=Vector3(0.,.25,.255)
	var start:Vector3=a+Basis(Vector3.UP,offer_angle)*grip*game.art.RATIO[finder]
	var end:Vector3=b+Basis(Vector3.UP,hold_angle)*grip*game.art.RATIO[OWNER]
	var holder:=finder if t<1.6 else OWNER
	var mate:=OWNER if holder==finder else finder
	# 固定用捧卡、侧望和举爪的已有姿势，避免接完又向对方探身、出爪。
	var frame:=_pose(game,i,"card",1.05,holder,mate)
	var sweep:bool=not game.ui.motion_off and a.distance_to(b)<=1.6 and absf((b-a).dot(view.x))>.65 and _clear_pass(game,start,end)
	var reach:=Pose.band(t,.95,1.55,1.75,2.4) if sweep else 0.
	# 两只不一定平行于画面。交接时纸边沿两人连线，内侧手各托一端。
	var across:=atan2(-side*(b.z-a.z),side*(b.x-a.x))
	var inner:=side if i==finder else -side
	var turn:=front+inner*.45 if i==mate else (offer_angle if i==finder else hold_angle)
	frame.rot.y=lerp_angle(turn,across,reach)
	if i==holder and i!=4:
		frame.pose.left_hand.origin+=Vector3(-18.,16.,5.)
		frame.pose.right_hand.origin+=Vector3(18.,16.,5.)
		frame.pose.head.origin+=Vector3(0.,8.,-19.)
	if i==OWNER and holder==OWNER:frame.cel="beam"
	if reach>0.:
		var offer:=_pose(game,i,"shadow",.75,i)
		var lean:=_pose(game,i,"lean",t,finder,OWNER)
		frame.offset=(lean.offset*1.34).limit_length(maxf(0.,(a.distance_to(b)-.91)*.5))*reach
		frame.pose.head=frame.pose.head.interpolate_with(lean.pose.head,reach)
		frame.pose.head.origin+=Vector3(-inner*24.,6.,-14.)*reach
		for key in ["left_hand","right_hand"]:
			var raised:bool=(key=="right_hand")==(inner>0.)
			var hand:Transform3D=offer.pose.right_hand if raised else offer.pose.left_hand
			if raised:hand.origin=Vector3(inner*12.,19.,10.)
			frame.pose[key]=frame.pose[key].interpolate_with(hand,reach)
	if i==holder:
		# 两只内侧爪同时碰到纸签后再松手，收回 Bibi 胸前。
		var at:=start if i==finder else end
		if sweep:
			var through:=a.lerp(b,.505)+Basis(Vector3.UP,across)*Vector3(0.,.215,.132)
			at=at.lerp(through,reach)
		frame.prop=""
		_card(game,i,at,frame.rot.y,.03)
	return frame

# 让靠近目标的爪子伸出脸侧，另一只放下，避免左右轮流挥手像在打招呼。
func _indicate(game,frame:Dictionary,i:int,delta:Vector3,weight:float) -> void:
	if weight<=0.:return
	# 按目标所在的画面侧选手，转身越过目标朝向时不换手。
	var side:=1. if delta.dot(game.camera.global_basis.x)>0. else -1.
	var strength:=.8 if game.ui.motion_off else 1.
	var hand:=Transform3D(Basis.IDENTITY,Vector3(side*12.,24.,42.)*strength)
	var rest:=Transform3D(Basis.IDENTITY,Vector3.DOWN*10.*strength)
	# 豆豆手受肩部限位，略侧头留出爪子，不越过模型的伸手范围。
	if i!=4:frame.pose.head.origin+=Vector3(-side*16.,0.,-13.)*weight*strength
	for key in ["left_hand","right_hand"]:
		var raised:bool=(key=="right_hand")==(side>0.)
		frame.pose[key]=frame.pose[key].interpolate_with(hand if raised else rest,weight)

func pose(game,i:int) -> Dictionary:
	# 亲自走到冰箱、打开调查页时才指认磁贴。静态提示跟随可用的查看按钮，
	# 不重播餐桌动作，不提前取出纸签，也不把提示写进存档。
	if step in [ASK,FRIDGE] and i==finder and game.ui.page=="伙伴心情" and not game.ui.expanded \
			and game.art.moments.current.is_empty() and blocked(game.sim)=="" and place(game.sim)=="冰箱":
		var delta:Vector3=MAGNET-game.sim.at(i)
		var cue:=_pose(game,i,"look",2.2,i)
		var face:=atan2(delta.x,delta.z)
		cue.rot.y=lerp_angle(game.camera.global_rotation.y,face,.41)
		if sin(face-cue.rot.y)<0.:
			var look:Vector3=cue.pose.head.basis.get_euler()
			cue.pose.head.basis=Basis.from_euler(Vector3(look.x,-look.y,look.z))
		_indicate(game,cue,i,delta,1.)
		return cue
	if _shown_at==-INF:return {}
	var sim=game.sim
	var t:float=sim.time-_shown_at
	var mate:=witness if step==TABLE else (OWNER if step==DONE else -1)
	if t<0. or t>=LENGTH or sim.selected!=finder or game.ui.expanded or game.ui.page not in ["","伙伴心情"] \
			or (mate>=0 and not nearby(sim,mate)) or sim.manual or not _ready(sim,finder) \
			or not sim.days.habits._open(sim) or not sim.days.bonds.action.is_empty() \
			or sim.days.games.active() or sim.days.furniture.reading.active() or not game.art.moments.current.is_empty():
		interrupt()
		return {}
	if i!=finder and i!=mate:return {}
	if step==FOUND:return _pickup(game,t)
	if step==DONE:return _handover(game,i,t)
	if step==TABLE:
		# 询问时翻开原来夹书签的书，目击者面向书页举爪回应。
		var frame:=_pose(game,i,"read" if i==finder else "shadow",t,i,mate if i==finder else finder)
		if not frame.is_empty():
			var delta:Vector3=sim.at(mate if i==finder else finder)-sim.at(i)
			var show:=Pose.band(t,.15,.7,1.6,2.2)
			var toward:=atan2(delta.x,delta.z)
			var turn:=lerp_angle(game.camera.global_rotation.y,toward,.56 if i==finder else .48)
			frame.rot.y=lerp_angle(frame.rot.y,turn,show)
			if i==finder:
				# 将摊开的两页递到同伴一侧，仍由原来的双爪持书动作定位。
				for key in ["left_hand","right_hand"]:
					frame.pose[key].origin.z+=22.*show
			else:
				_indicate(game,frame,i,delta,Pose.band(t,.5,.94,1.55,2.1))
		return frame
	var frame:=_pose(game,i,"shadow",t,finder)
	if not frame.is_empty():
		var spot:Array=sim.Plan.PLACES["冰箱"]
		var delta:Vector2=Vector2(spot[1],spot[2])-sim.actor().p
		frame.rot.y=lerp_angle(frame.rot.y,atan2(delta.x,delta.y),Pose.band(t,0.,.5,1.6,2.1))
		_indicate(game,frame,i,MAGNET-sim.at(i),Pose.band(t,.22,.68,1.6,2.1))
	return frame

func _change(sim,words:="",show:=false) -> bool:
	_shown_at=sim.time if show else -INF
	message=words
	sim.days.wave+=1
	return true

func act(sim,action:String,who:=-1) -> bool:
	var habits=sim.days.habits
	if habits.lost!=self or not habits.enabled(sim):return false
	if action=="abandon" and active():
		step=IDLE
		finder=-1
		witness=-1
		paused=false
		return _change(sim)
	if active() and action==("resume" if paused else "pause"):
		paused=not paused
		return _change(sim)
	if not blocked(sim).is_empty():return false
	if action=="start" and step==IDLE:
		habits._roll_day(sim)
		finder=sim.selected
		step=ASK
	elif action=="ask" and step==ASK and who!=OWNER and nearby(sim,who):
		witness=who
		step=TABLE
	elif action in PLACES and step in [ASK,TABLE,FRIDGE] and action==place(sim):
		if action=="沙发":return _change(sim,"白白的两只耳朵，原来是毯子折起的两个角。")
		if step==TABLE and action=="冰箱":return _change(sim,"贴着好多张食谱。先去餐桌找找抄写的痕迹吧。")
		if step==FRIDGE and action=="餐桌":return _change(sim,"便签还在，去看看贴食谱的地方吧。")
		step=FRIDGE if action=="餐桌" else FOUND
	elif action=="return" and step==FOUND and nearby(sim,OWNER):
		step=DONE
		sim.days.diary.record(sim,"失物招领",[finder,OWNER],"从冰箱门的食谱下找回了雪兔书签，交还给 Bibi。")
	else:return false
	return _change(sim,"",step>=TABLE)
