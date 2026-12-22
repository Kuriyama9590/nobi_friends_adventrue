extends RefCounted
## 房号同时用于存档和烘焙的 Shops/Room 节点。离开时沿同一扇门折返。
const FIRST:=6
const DINER:=19
const UPSTAIRS:=29
const NAMES=["小椿花舍","青岚茶行","月兔堂","七宝杂货","麦穗巷","半刻咖啡","海鸥鲜铺","福满家","石磨小院","松子仓","田野集","红果篮",
	"栗香记","灯下大排档","糖燕儿","松风茶屋","千羽纸铺","琉璃花房","雪灯便利店","小铁轨","拾光写真","白鲸洗衣","鹿角奶茶","灯下大排档二楼"]
const DOOR:=Vector2(1.32,6.48)
const STAIRS:=Vector2(5.94,4.94)
const FLOOR:=[.69,1.67,11.31,6.68]
const TABLES:=[[.91,1.29,3.79,3.82],[1.67,3.55,4.55,6.02],[4.89,0.,7.,4.55]]
const ISLANDS:=[[.87,2.19,3.22,4.59]]
const COUNTER:=[[.98,2.18,3.95,4.52]]
const BAR:=[[.98,2.18,3.95,4.52],[2.86,4.02,4.12,5.25]]
const SOUTH:=[Vector2(-51,33.3),Vector2(-54,50.9),Vector2(-34,34.35),Vector2(48,51.39),Vector2(47,33.96)]
const NORTH:=[Vector2(-27.87,-45.12),Vector2(-3.87,-45.12),Vector2(19.13,-45.12),Vector2(43.13,-45.12),Vector2(-19.4,-16.63),Vector2(39.4,-19.87)]

static func landing(zone:int)->Vector2:
	return Vector2(5.77,5.86) if zone==UPSTAIRS else Vector2(1.32,5.63)

static func street(zone:int)->Vector2:
	if zone==UPSTAIRS:zone=DINER
	if zone>=24:return SOUTH[zone-24]
	if zone>=18:return NORTH[zone-18]
	var side:=1 if zone%2 else -1
	var row:=floori((zone-FIRST)*.5)
	return Vector2(-49.+3.53*side,-31.5+7.*row+(10. if row>=3 else 0.)-2.295*side)

static func nearby(p:Vector2)->int:
	for z in range(FIRST,UPSTAIRS):
		var delta:=p-street(z)
		if z<18:
			# 门位偏在一侧，触发盒还须收在本店 7 米立面内，不越过山墙伸进邻店立面。
			var row:=floori((z-FIRST)*.5)
			var zc:float=-31.5+7.*row+(10. if row>=3 else 0.)
			if absf(delta.x)<1.62 and absf(delta.y)<2.61 and absf(p.y-zc)<3.45:return z
		elif z<22:
			if absf(delta.x-2.2)<4.24 and absf(delta.y)<1.54:return z
		elif z<24:
			if absf(delta.x)<1.61 and absf(delta.y+(2.37 if z==22 else -2.37))<3.4:return z
		elif delta.length()<2.74:return z
	return -1

static func obstacles(zone:int)->Array:
	var left:=COUNTER
	if zone in [DINER,UPSTAIRS]:left=TABLES
	elif zone in [6,9,16,17,23,25]:left=ISLANDS
	elif zone in [7,8,10,11,18,21,28]:left=BAR
	return left+[[7.05,0.,12.,2.70],[7.52,2.84,11.47,6.02]]

static func next_zone(from:int,to:int)->int:
	if from==UPSTAIRS:return DINER
	if from==DINER and to==UPSTAIRS:return UPSTAIRS
	if from>=FIRST:return 0
	return DINER if to==UPSTAIRS else to

static func is_stairs(zone:int,p:Vector2)->bool:
	return zone in [DINER,UPSTAIRS] and p.distance_to(STAIRS)<1.59

static func cashier(zone:int)->String:
	if zone==UPSTAIRS:zone=DINER
	return NAMES[zone-FIRST] if zone>=FIRST and zone<UPSTAIRS else ""

static func action(zone:int,p:Vector2)->String:
	if zone==0:
		var id:=nearby(p)
		if id<0:return ""
		return "Enter 进 "+NAMES[id-FIRST]
	if zone<FIRST:return ""
	if zone==UPSTAIRS:return "Enter 下楼"
	if is_stairs(zone,p):return "Enter 上楼"
	return "Enter 出店"+("    ·    右边楼梯上二楼" if zone==DINER else "")
