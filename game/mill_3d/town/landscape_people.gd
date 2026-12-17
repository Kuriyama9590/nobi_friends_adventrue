extends Node2D

## 每户一条实际通勤线。时间单位为镇上的分钟，沿街走过一米约需一秒。
const Citizen = preload("res://mill_3d/town/landscape_neighbor.gd")
const SHIFTS := [
	["磨坊工","09",309,1050,"今天磨的头一袋，得趁早送给面包房。",[58.5,22,50,22,50,55,11.5,55]],
	["织工","04",407,1015,"这条围巾的边是我织的。你摸摸，里面藏着一朵小花。",[74,22,50,22,50,55,55,55,55,85,40,85,40,76,42,76]],
	["邮车夫","10",337,1098,"往旧港的信放左边。右边那一袋？都是寄回来报平安的。",[88.5,22,97,22,97,55,163,55,163,35,139,35,139,22,161,22]],
	["守钟人","02",373,1141,"小钟叫醒麦子。河水还要再睡一会儿。",[58.5,40,50,40,50,55,21,55,21,27,23,23,26,22]],
	["送货人","05",320,1034,"炉边那只扣着碗的盘子，谁也不许偷吃。",[74,40,97,40,97,55,92,55,92,85,77,85]],
	["修渠人","22",436,1120,"你看水里的叶子。小闸一提，它们就开始赛跑。",[88.5,40,97,40,97,55,92,55,92,113,69.5,113]],
	["木匠","12",454,1044,"同一块木头，顺着纹路推，声音都是不一样的。",[6,78,15,78,15,55,124,55,124,78,136,78]],
	["老奶奶","03",534,994,"小朋友够不着柜台，带只矮凳正合适。",[26,104,15,104,15,85,27.5,85]],
	["花农","05",387,968,"给炉窗换一盆小花。明早开门，先看见的就是它。",[42,104,55,104,55,85,77,85]],
	["摊主","14",568,1038,"今天第一笔零钱，是那个孩子自己算出来的。",[153.5,78,163,78,163,94,135,94]],
	["果农","18",386,1084,"先闻一闻，再挑苹果。最红的那只不一定最甜。",[163,74.65,163,113,155,113,155,128.5,163,128.5]],
	["船户","Y1",590,1175,"绳子打好结，给它留一截尾巴，沾了水才好解。",[172.5,113,163,113,163,94,127,94,127,104.25]]
]
## 路过的客人只在约好的地点和时段出现。驿站的值班跨过午夜。
const VISITORS := [
	["主街学徒",33.3,78.4,472,1044,6,0.83,"这几把椅子要送到公会。矮的那把是给谁的呀？"],
	["看摊人",146.4,89.8,553,1061,9,0.95,"栗子一开口，整条街都闻得见。"],
	["买菜的客人",147.5,90.5,590,980,8,0.88,"我正想换只会响的玩具。要挑个声音轻一点的。"],
	["驿站值夜人",140.4,18.4,1260,300,3,1.02,"我在这儿等末班船。夜里看见那扇亮窗，就知道岸上还有人。"],
	["排队的客人",74.1,79.85,411,637,7,0.89,"我每天来买一小条，走到桥头正好吃完。"],
	["捧着花的客人",74.05,81.5,428,657,8,0.78,"给我一个刚出炉的吧。再等一会儿也行。"],
	["旧船边的孩子",96,81.5,507,1107,11,0.67,"我在这边数浪花。船一晃，数到哪儿就忘了。"]
]
var present := {}
var homes: Array[Dictionary] = []
var guests: Array[Node2D] = []
var _minute := -1
var _begin := 0.0


func setup(plan: RefCounted) -> void:
	var places: Dictionary = plan.get("places")
	for i in SHIFTS.size():
		var id := "H%02d"%(i+1)
		var shift: Array = SHIFTS[i]
		var start: Vector2 = places[id].door
		var target: Vector2 = places[shift[1]].door
		var route := Curve2D.new()
		route.add_point(start)
		var street: Array = shift[5]
		for j in range(0,street.size(),2):
			route.add_point(Vector2(street[j],street[j+1])*48.0)
		var side := -1 if i%2 or i==8 else 1
		var offset := Vector2(84*side,0)
		if shift[1] == "22": offset = Vector2(76,16)
		route.add_point(target)
		route.add_point(target+offset)
		var person := Citizen.new()
		person.name = id
		person.index = i
		person.scale = Vector2.ONE*[1.06,0.92,1.02,1.09,0.9,0.99,1.06,0.84,0.89,0.94,1,1.1][i]
		add_child(person)
		var distance := route.get_baked_length()
		homes.append({"key":id,"actor":person,"path":route,"distance":distance,
			"speed":48.0*(0.85 if i == 7 else 1.38+(i%5)*0.064)})
	for i in VISITORS.size():
		var visit: Array = VISITORS[i]
		var person := Citizen.new()
		person.name = "G%02d"%(i+1)
		person.index = visit[5]
		person.scale = Vector2.ONE*float(visit[6])
		person.modulate = [Color("ffe6d2"),Color("f6ffcf"),Color("e4e6ff")][i%3]
		add_child(person)
		guests.append(person)


func uses_lane(area: Rect2) -> bool:
	# 路线为折线。庭院植被避开最后几米的通勤线，也为排队和摆摊保留站位。
	for home in homes:
		var route: Curve2D=home.path
		for j in range(1,route.point_count):
			var section:=Rect2(route.get_point_position(j-1),Vector2.ZERO).expand(route.get_point_position(j))
			if area.intersects(section,true):
				return true
	for guest in VISITORS:
		if area.has_point(Vector2(guest[1],guest[2])*48): return true
	return false


func pause_walkers(dt: float) -> void:
	# 近景中的流水和光照继续走，通勤位置随镇上时钟一起暂停。
	_begin+=dt


func sync(_foot: Vector2,minute: int,t: float,view: Rect2) -> void:
	if _minute!=minute:
		_begin = t
		_minute = minute
	var now := minute+clampf(t-_begin,0.0,1.0)
	present.clear()
	for i in homes.size():
		var home := homes[i]
		var shift: Array = SHIFTS[i]
		var actor: Citizen = home.actor
		var away: float = now-shift[2]
		var back: float = now-shift[3]
		var reached: float = home.distance/home.speed
		var walking := away<reached or back>=0
		var text: String = shift[4]
		actor.visible = away>=0 and back<reached
		if not actor.visible: continue
		var meters: float = clampf((reached-back if back>=0 else away)*home.speed,0,home.distance)
		var route: Curve2D = home.path
		actor.position = route.sample_baked(meters)
		actor.visible = view.grow(100).has_point(actor.position)
		if not actor.visible: continue
		var axis := route.sample_baked(meters+(6 if back<0 else -6))-actor.position
		actor.pose(t,walking,axis)
		if walking:
			text = "忙完啦。回家路上还能看一眼窗灯。" if back>=0 else "早些出发，还能在路上多逛一会儿。"
		present[home.key] = {"title":shift[0],"point":actor.position,"line":text,"actor":actor,"walking":walking}
	for i in guests.size():
		var actor := guests[i]
		var visit: Array = VISITORS[i]
		var awake := posmod(minute-int(visit[3]),1440)<posmod(visit[4]-visit[3],1440)
		actor.position = Vector2(visit[1],visit[2])*48
		actor.visible = awake and view.grow(100).has_point(actor.position)
		if not actor.visible: continue
		actor.pose(t+0.38*i,false,Vector2.LEFT if i in [2,3] else Vector2.RIGHT)
		present[String(actor.name)] = {"title":visit[0],"point":actor.position,"line":visit[7],"actor":actor}
