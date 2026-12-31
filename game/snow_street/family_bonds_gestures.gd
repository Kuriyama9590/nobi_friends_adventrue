extends RefCounted
## 小动作只在当前参与者的关节上播放。合奏正篇仍交给原有双鼓和次日接拍。
const Pose=preload("res://snow_street/companion_pose.gd")
const Choices=preload("res://snow_street/companion_choices.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const RESPONSES:={
	"0:1":["lean","往这边靠一靠，像那天一样。"],
	"0:2":["read","你讲到哪儿了？我想接着听。"],
	"0:3":["wink","这回我保证不眨眼。你先来！"],
	"0:4":["signal","我想起那天了，咱们再打个招呼吧！"],
	"1:2":["look","你也想起那天了吗？咱们仔细听听。"],
	"1:3":["shadow","你先做一个动作，看看我能不能跟上。"],
	"1:4":["signal","我举起手，你来数一、二、三。"],
	"2:3":["wink","等一下，这次换我先眨眼。"],
	"2:4":["look","还记得那天吗？咱们再找找看。"],
	"3:4":["waltz","我先踩两拍，下一拍给你。"]
}
const KINDS:={"厨房":"look","围桌":"look","合影":"portrait","玩雪":"snow","玩水":"signal","野餐":"look","睡前":"yawn","合奏":"waltz","找小熊":"look","气垫球":"shadow","送礼":"look","击掌":"signal"}

static func _key(a:int,b:int)->String:
	return "%d:%d"%[mini(a,b),maxi(a,b)]

static func _kind(source:Dictionary,a:int,b:int)->String:
	if source.is_empty():return "look"
	return KINDS.get(source.kind,RESPONSES[_key(a,b)][0])

# 只接日记中已有的细节。没有写下当时装扮的旧日记不借用今天的雪人。
static func _snow_line(detail:String,lead:int)->String:
	if not "雪人" in detail:return "你头上是不是又落了雪？让我看看。"
	match lead:
		0:
			if "小橘子" in detail:return "我可没馋。我就是想知道，它头顶的橘子甜不甜。"
			if "小黄桶" in detail:return "小黄桶戴得那么神气，我也想试一下。"
			return "它在门口等我们呢。你猜它先跟谁打招呼？"
		1:
			for color in ["莓果红","松针绿","晴空蓝","葡萄紫"]:
				if color+"围巾" in detail:return "我还记得那条"+color+"围巾。闭上眼，我也能认出它。"
			return "堆好以后，我也想站在它旁边等大家回家。"
		2:
			if "没戴帽子" in detail:return "没给它戴帽子，雪就自己落上去了。真像故事的开头。"
			if "小鹿角" in detail:return "我想到一个故事。小雪人长了鹿角，想去森林里找谁呢？"
			return "你看，给雪人画上眼睛，它好像也有话想说了。"
		3:
			if "眨了一下眼" in detail:return "它先眨眼啦！这次算我赢了吧？"
			if "眯着眼睛笑" in detail:return "我都还没讲笑话，它就笑了！"
			return "我来学它站好。你负责逗我笑！"
		_:return "它的鼻子和我，谁更像胡萝卜？只许想一秒！"

static func _kitchen_line(detail:String,lead:int,mate:int)->String:
	if "黑暗料理" in detail:
		return "我想到一个小窍门。下回先闻闻，再决定要不要尝。" if lead==4 else "那锅咕嘟咕嘟的声音，你还学得来吗？"
	if "带来的便当" in detail:return "一打开盒子就有惊喜。换我来猜，你会先吃哪一格？"
	if detail.begins_with("做了") and "，" in detail:
		var dish:=detail.get_slice("，",0).trim_prefix("做了")
		if not dish.is_empty() and dish.length()<=16:
			if lead==0 and mate==1:return "一想到咱们做的"+dish+"，我又饿啦。你呢？"
			if lead==1 and mate==0:return "下次再做"+dish+"，第一口留给你。"
			return ["我又想吃"+dish+"啦，陪我再做一次好不好？",
				"咱们做的"+dish+"，你最喜欢哪一步？",
				"我想把"+dish+"画下来。先画盘子，还是先画我们？",
				"我比划，你猜。先从咱们做的"+dish+"开始！",
				"下次做"+dish+"，你挑配料，我来掌勺。"][lead]
	return "还记得咱们那天在厨房忙什么吗？"

const MEAL_LINES:=[
	"我自己都馋着，还先紧着你呢。",
	"少不了你那份，我心里记着数。",
	"没声张，就想悄悄藏点心意。",
	"平时老逗你，那回倒真挺惦记你的。",
	"我早就替你挪出来了，生怕没顾周全。",
]
const UNKNOWN_MEAL:="记得留过一份饭，现在想起来挺暖的。"

static func _meal_line(source:Dictionary,lead:int,mate:int)->String:
	# 邀请可换人。日记按留饭人、收饭人写入，再用当时的文字核对双方。
	var people=source.get("who",[])
	if not people is Array or people.size()!=2 or lead==mate or lead not in people or mate not in people:
		return UNKNOWN_MEAL
	var names:Array=Pose.Cast.HEROES
	if lead not in range(names.size()) or mate not in range(names.size()):return UNKNOWN_MEAL
	var sender:int=people[0]
	var recipient:int=people[1]
	var giver:String=names[sender]
	var receiver:String=names[recipient]
	var detail:String=source.get("detail","")
	var confirmed:=detail.begins_with(receiver+" 发现了 "+giver+" 留在饭盒") \
		or detail.begins_with(receiver+" 吃了 "+giver+" 留在") \
		or detail.begins_with(receiver+" 吃完了"+giver+"留的")
	# 旧发现日记的开盒叙述不可靠，只认收饭人原话里的称呼。
	if detail.begins_with(receiver+" 回到家，打开饭盒。"):
		var thanks:=detail.get_slice("“",1)
		confirmed=thanks.begins_with(giver+"，看到你留的") or giver+"，谢谢你" in thanks \
			or "谢谢你，"+giver+"。" in thanks or "谢谢你，"+giver+"！" in thanks \
			or "谢谢"+giver+"给我留了一份" in thanks
	if not confirmed:return UNKNOWN_MEAL
	return MEAL_LINES[sender] if lead==sender else "回家还有人惦记我吃饭。换我给你留一份吧。"

static func line(source:Dictionary,lead:int,mate:int)->String:
	var detail:String=source.get("detail","")
	match source.kind:
		"厨房":return _kitchen_line(detail,lead,mate)
		"玩雪":return _snow_line(detail,lead)
		"玩水":return "一、二、三，躲开！你还记得那朵水花吗？"
		"野餐":return "我还想坐在你旁边。下次的饭盒，咱们一起挑吧。"
		"阅读":return "我合上书才想起来，还没问你最喜欢哪一页。"
		"手工":
			if "送给了" in detail and not source.get("who",[]).is_empty():
				return "你还记得我送你的那一件吗？" if source.who[0]==lead else "你送我的那一件，我一眼就认得出来。"
		"留饭":return _meal_line(source,lead,mate)
		"围桌":return "围着桌子吃，怎么就特别香呢？"
		"合影":return "看我，咱们再摆一次那天的姿势吧！"
		"找小熊":return "咱们那天是从哪边找到小熊的？"
		"家庭拼图":return "还记得拼上最后一块的时候吗？我想再看一眼。"
		"合奏":return "那一拍我还记得。你来带我走两步吧。"
		"睡前":return "那天你说完晚安，我还没来得及回你呢。"
	return RESPONSES[_key(lead,mate)][1]

static func length(source:Dictionary,action:Dictionary)->float:
	if not action.accepted:return 2.4
	return Choices.LENGTH[_kind(source,action.lead,action.mate)]

static func pair(game,i:int,action:Dictionary,source:Dictionary,elapsed:float)->Dictionary:
	if source.is_empty():return {}
	var kind:String=_kind(source,action.lead,action.mate) if action.accepted else "signal"
	var duration:=length(source,action)
	# 在屋里回想前院那一只，直接复用跟做动作。时长不变，进行到一半的旧存档仍能接上。
	var detail:String=source.get("detail","")
	var snowman:bool=kind=="snow" and "雪人" in detail and "树枝" in detail
	if snowman:kind="shadow"
	var ids:Array=[action.lead,action.mate]
	var request:={"kind":kind,"lead":action.lead,"friend":action.mate,"ids":ids,"length":duration}
	var frame:=Pose.frame(request,elapsed,i,game.sim,game.camera,Vector2.ZERO,game.ui.motion_off)
	if frame.is_empty():return frame
	frame.habit_elapsed=elapsed
	if snowman:
		var echo:=elapsed-(0. if i==action.lead else .65)
		if echo>.5 and echo<2.04:
			if "眨了一下眼" in detail:frame.cel="wink"
			elif "眯着眼睛笑" in detail:frame.cel="beam"
			elif "睁着圆圆的眼睛" in detail:frame.cel="smile"
	return frame

static func _together(game,i:int)->Dictionary:
	var sim=game.sim
	var person:Dictionary=sim.people[i]
	var art=game.art
	if person.busy=="睡觉" and sim.people.all(func(a):return a.busy=="睡觉"):
		return {"kind":"睡前","time":18.-person.remaining,"who":[0,1,2,3,4]}
	if art.table_zone==person.zone and art.diners.has(i) and art.meal.since>=0.:
		return {"kind":"围桌","time":sim.time-art.meal.since,"who":art.diners.keys()}
	if not game.snapping or person.zone!=0 or not game.snow.visible:return {}
	var mask:int=game.snow_subjects()
	var players:=[]
	for j in 5:
		if mask&(1<<j):players.append(j)
	if i not in players:return {}
	return {"kind":"合影","time":1.5,"who":players}

static func _previous(events:Array,i:int,who:Array,kind:String,today:int)->Dictionary:
	for index in range(events.size()-1,-1,-1):
		var event:Dictionary=events[index]
		if i not in event.who or event.date>today:continue
		if event.kind==kind and event.date==today:continue
		for mate in who:
			if mate!=i and mate in event.who:return {"event":event,"mate":mate}
	return {}

static func family(game,i:int,events:Array,framed:Array=[])->Dictionary:
	var sim=game.sim
	var context:Dictionary={"kind":"合影","time":1.5,"who":framed} if not framed.is_empty() else _together(game,i)
	if context.is_empty() or context.who.size()<2:return {}
	var shared:=_previous(events,i,context.who,context.kind,sim.days.diary.day(sim))
	if shared.is_empty():return {}
	var mate:int=shared.mate
	var time:float=context.time
	var amount:=Pose.band(time,.06,.65,2.12,3.32)
	if amount<=0.:return {}
	var sign_side:float=1. if i<mate else -1.
	var kind:String=shared.event.kind
	var lift:=.58 if kind in ["合奏","玩雪","玩水","击掌"] else .3
	var tilt:=.12*sign_side*amount
	if game.ui.motion_off:tilt*=.4
	var pose:={"head":Transform3D(Basis(Vector3.BACK,tilt),Vector3.ZERO)}
	var cel:="beam"
	var yaw:float=sim.people[i].face
	if context.kind=="睡前":
		cel="sleep"
		yaw=0.
		pose.head=Transform3D(Basis(Vector3.UP,tilt),Vector3.ZERO)
	elif context.kind=="围桌":
		var table:Vector2=Shops.table(game.art.table_zone)
		var seat:Vector2=table+Shops.STOOLS[i]
		yaw=atan2(table.x-seat.x,table.y-seat.y)*.7 if seat.y<table.y else PI+(seat.x-table.x)*.36
		for hand in ["left_hand","right_hand"]:
			pose[hand]=Transform3D(Basis.IDENTITY,Vector3(0.,16.+lift*14.*amount,28.))
	else:
		var arm:Vector3=game.camera.position-sim.at(i)
		yaw=atan2(arm.x,arm.z)
		cel="wink" if kind in ["合影","生活邀约"] else "beam"
		pose.right_hand=Transform3D(Basis.IDENTITY,Vector3(0.,lift*36.*amount,20.*amount))
	return {"pose":pose,"cel":cel,"offset":Vector3.ZERO,"rot":Vector3(0.,yaw,0.),"kind":context.kind,
		"prop":"","reveal":0.,"cream":false,"flash":false,"powder":false,"flick":0.,"pulse":0.,"tilt":tilt,"habit_elapsed":time}
