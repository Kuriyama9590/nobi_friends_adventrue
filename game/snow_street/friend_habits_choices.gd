extends RefCounted
## 每行是地点、站位、动作、偏好、本人说的话和日记正文。道具用生活场景里的展示件。
const SOLO:=[
	[["圣诞树",Vector2(9.52,4.46),"look","家里","我想找找最亮的那颗星。","在树下找最亮的星星。"],
	["沙发",Vector2(3.61,5.05),"stretch","休息","让我再伸个懒腰。","靠着沙发伸了个懒腰。"],
	["前院雪人",Vector2(6.82,17.61),"snow","玩雪","雪花落到鼻尖上啦。","在前院接住一片雪花。"]],
	[["餐桌",Vector2(7.56,8.45),"look","厨房","我来数数，桌边有几个空位。","在餐桌边数了数空位。"],
	["客厅",Vector2(5.38,4.86),"stretch","休息","我也歇一会儿。","在客厅伸了个懒腰。"],
	["后院",Vector2(6.4,-6.38),"look","散步","长椅边的雪又厚了。","在后院看了一会儿雪。"]],
	[["沙发",Vector2(3.55,4.83),"read","阅读","这一页我想多看一会儿。","在沙发旁读了一页绘本。"],
	["卧室",Vector2(6.44,5.38),"look","休息","窗边好安静，能听见雪落下来。","在卧室窗边听雪。"],
	["后院",Vector2(8.2,-5.54),"read","阅读","把这一页读给雪听吧。","在院子里读了一页绘本。"]],
	[["游戏室",Vector2(13.22,6.58),"waltz","合奏","跟着我，左脚，右脚！","在游戏室跳了几步。"],
	["玄关",Vector2(14.44,11.74),"wink","留影","我能只眨一只眼睛。","在玄关练习眨眼睛。"],
	["家门口",Vector2(14.,22.54),"shadow","散步","影子，看你追不追得上！","在门口和影子赛跑。"]],
	[["游戏室",Vector2(12.74,6.52),"train","玩具","小火车要到站啦！","在游戏室给小火车报站。"],
	["厨房",Vector2(14.38,3.01),"look","厨房","下一锅汤要放什么呢？","在厨房想了想下一锅汤的做法。"],
	["后院",Vector2(6.26,-4.33),"signal","散步","我站在这里，大家都能看见我吗？","在后院朝窗户挥手。"]]
]
const PAIR:=[
	[["客厅",Vector2(5.24,4.62),"lean","休息","腿有点儿酸，借我靠一下好不好？","在客厅挨着肩膀歇了一会儿。"],
	["前院雪人",Vector2(6.82,17.61),"snow","玩雪","你头顶上有雪，过来，我帮你拍掉！","在前院帮彼此拍掉了头上的雪。"]],
	[["圣诞树",Vector2(9.52,4.45),"look","家里","有颗星星躲到树枝后面了，陪我找找吧。","在圣诞树旁一起找小星星。"],
	["后院",Vector2(6.49,-6.27),"snow","玩雪","长椅旁又下雪了，咱们去看看吧。","在长椅边接雪花，互相拍掉了头上的雪。"]],
	[["沙发",Vector2(3.61,4.62),"read","阅读","我读到好玩的地方了，你来听听？","在沙发旁一起读了绘本。"],
	["后院",Vector2(8.13,-5.48),"read","阅读","我想把这一页读给你和雪听。","在雪地里读了一个小故事。"]],
	[["游戏室",Vector2(13.,6.54),"wink","留影","一拍照我就眨眼。陪我练练，看谁先眨！","在游戏室比谁先眨眼，最后都笑了。"],
	["家门口",Vector2(14.,22.57),"portrait","留影","门口的光好漂亮，来试试怎么摆姿势！","在门口试了几个拍照姿势。"]],
	[["游戏室",Vector2(12.86,6.47),"train","玩具","小火车还缺个报站员。你来报站，我开车！","一起玩小火车，给每一站起了名字。"],
	["后院",Vector2(6.44,-4.8),"signal","散步","来，咱们朝窗户挥挥手，看谁先发现！","在后院一起朝窗户挥手。"]]
]
const EXTRA:=[
	["厨房",Vector2(14.31,3.02),"look","厨房","我又惦记起好吃的了，来厨房想想下次吃什么吧。","在厨房一起商量了下一顿的菜单。"],
	["客厅",Vector2(5.36,4.67),"waltz","合奏","上回的曲子还在耳朵里转呢，咱们踩着拍子跳两步！","在客厅跟着熟悉的节拍跳了几步。"]
]
# 原来的四个编号继续读作两种日常活动、商量做饭和跳舞。傍晚的延续只在常规选择用完时出现。
const EVENING_INDEX:=4
const EVENING:=[
	["圣诞树",Vector2(9.52,4.45),"signal","家里","来跟星星打个招呼。看见它眨眼，就轮到你啦！","站在树下，一前一后向星星挥手。"],
	["客厅",Vector2(5.24,4.62),"lean","休息","歇一小会儿吧。今天最好玩的，是哪一段？","在客厅靠着肩膀，说起今天最好玩的事。"],
	["圣诞树",Vector2(9.52,4.45),"look","阅读","树底下的影子像不像小熊？我想好下一页怎么写了。","在树下找小熊的影子，给它编了一个小故事。"],
	["客厅",Vector2(5.36,4.67),"shadow","留影","我来演今天最好笑的那一幕，你跟着我学！","在客厅学起对方的样子，又笑了一遍。"],
	["游戏室",Vector2(12.86,6.47),"stretch","玩具","火车快收班了，陪我伸个懒腰吧。叶子也得伸一伸！","在游戏室的小火车旁伸懒腰，连叶子都跟着晃。"]
]
const FAVORITE:=[1,0,4,2,3]
const TEMPER:=[ "爱吃甜点，心里高兴就想找人分享。","喜欢安静陪着朋友，也会想歇一歇。","喜欢把好故事读给熟悉的朋友听。","爱拍照，也爱看朋友忍不住笑出来。","喜欢张罗，常有新点子想让大家看看。" ]
const WEATHER:=["日间小雪","日间纷雪","夜间小雪","夜间纷雪"]

# 与上面的日记原文逐条对应。换人先开口时，两只都能说，不用当前的兴趣倒猜当时玩了什么。
const RECALL:=[
	["那天靠着肩膀歇了一会儿，腿就不酸了。再靠一下？","头顶那片雪，咱们谁先发现的？"],
	["躲在树枝后面的小星星，你还找得到吗？","还记得长椅边的雪吗？拍拍头顶，好像又下起来了。"],
	["那天在沙发边读的绘本，你最喜欢哪一页？","那天的小故事，雪花也听见了吧？"],
	["那次比谁先眨眼，咱们怎么都笑了？","家门口试的姿势，你还记得哪一个？"],
	["小火车又要开啦！还记得咱们起的站名吗？","朝窗户挥手那回，你觉得谁先看见咱们了？"]
]
const RECALL_EXTRA:=["那天商量的菜单，你现在最想吃哪一道？","还记得客厅里的舞步吗？这次哪只脚先迈？"]
const RECALL_EVENING:=["那天跟星星打招呼，它回礼了吗？","那天靠在一起聊的事，哪件最好玩？","树下那只影子小熊，后来去哪儿了？","那次学对方的样子，你还会吗？","小火车收班啦，咱们再伸个懒腰吧。"]

static func recall(lead:int,detail:String)->String:
	if lead in range(5):
		for index in PAIR[lead].size():
			if PAIR[lead][index][5]==detail:return RECALL[lead][index]
		if EVENING[lead][5]==detail:return RECALL_EVENING[lead]
	for index in EXTRA.size():
		if EXTRA[index][5]==detail:return RECALL_EXTRA[index]
	return "你还记得那天一起玩的时候吗？"

static func interest(kind:String,detail:String)->String:
	if kind!="生活邀约":return kind
	# 同一条日记给两位参与者留下相同的兴趣，旧档也可以从正文识别。
	for options in PAIR:
		for spec in options:
			if spec[5]==detail:return spec[3]
	for spec in EXTRA:
		if spec[5]==detail:return spec[3]
	for spec in EVENING:
		if spec[5]==detail:return spec[3]
	return kind

static func activity(lead:int,index:int,paired:bool)->Array:
	if not paired:return SOLO[lead][index]
	if index==EVENING_INDEX:return EVENING[lead]
	return PAIR[lead][index] if index<2 else EXTRA[index-2]

static func available(sim,lead:int,index:int,paired:bool)->bool:
	var spec:=activity(lead,index,paired)
	var place:Array=sim.Plan.PLACES.get(spec[0],[])
	return not place.is_empty() and sim.nav.allows(place[0],spec[1])

static func points(sim,lead:int,index:int,mate:int)->Array:
	var spec:=activity(lead,index,mate>=0)
	var zone:int=sim.Plan.PLACES[spec[0]][0]
	var start:Vector2=spec[1]
	if mate<0:return [start]
	var second:Vector2=sim.position_for(zone,start,1)
	if second.distance_to(start)<.95 or not sim.nav.clear(zone,start,second):return []
	return [start,second]
