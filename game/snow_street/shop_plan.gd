extends RefCounted
## 6～28 是稳定的商户编号。19 只在街上设摊，29 仅用于识别旧档。
const FIRST:=6
const DINER:=19
const UPSTAIRS:=29
const NAMES=["小椿花舍","青岚茶行","月兔堂","七宝杂货","麦穗巷","半刻咖啡","海鸥鲜铺","福满家","石磨小院","松子仓","田野集","红果篮",
	"栗香记","灯下大排档","糖燕儿","松风茶屋","千羽纸铺","琉璃花房","雪灯便利店","小铁轨","拾光写真","白鲸洗衣","鹿角奶茶"]
const DOOR:=Vector2(1.32,6.48)
const FLOOR:=[.69,1.67,11.31,6.68]
const TERRACE:=Vector2(-1.,-43.32)
const TABLE_Z:=4.62
const STOOLS:=[Vector2(.63,-1.03),Vector2(-.63,-1.03),Vector2(-1.2,1.03),Vector2(1.2,1.03),Vector2(0,1.03)]
const AISLE:=[Vector2(.63,-1.72),Vector2(-.63,-1.72),Vector2(-1.2,1.79),Vector2(1.2,1.79),Vector2(0,1.79)]
## 唯一的家具尺寸表，离线烘焙也读取这段 JSON 数组。每行依次为商户号、柜台中心 x、
## 五人桌中心 x（0 无餐位），随后各项为独立展台 [x,z,宽,深,款式]。后墙留出店员下工通道。
const LAYOUT:=[
	[6,9.55,0,[3.37,4.03,1.65,1.65,"bouquet"],[8.79,4.93,3.06,1.02,"wrap"]],
	[7,2.59,0,[4.31,4.59,3.05,1.04,"leaf"],[9.87,4.18,1.48,1.82,"tea"]],
	[8,8.95,8.78,[3.72,3.93,2.82,1.02,"wagashi"]],
	[9,3.1,0,[3.73,4.22,1.32,1.88,"goods"],[7.88,4.74,1.98,1.08,"gifts"],[10.67,3.86,1.12,1.23,"goods"]],
	[10,2.6,9.33,[4.6,3.97,3.96,1.1,"display"]],
	[11,9.41,4.45,[9.45,4.18,2.88,1.03,"brew"]],
	[12,2.85,0,[4.55,4.15,3.54,1.38,"ice"],[9.44,4.46,1.92,1.32,"scale"]],
	[13,9.09,0,[3.83,3.89,3.17,1.12,"deli"],[8.56,4.65,2.12,1.15,"deli"]],
	[14,2.95,8.74,[3.86,4.28,1.8,1.8,"mill"]],
	[15,8.36,0,[3.38,4.1,1.45,1.83,"bins"],[6.69,4.1,1.44,1.83,"bins"],[10.04,4.1,1.44,1.83,"bins"]],
	[16,9.58,0,[3.82,4.25,2.86,1.59,"produce"],[8.64,4.55,2.51,1.17,"scale"]],
	[17,2.55,0,[3.4,4.65,1.72,1.45,"fruit"],[6.87,3.97,1.55,1.21,"fruit"],[10.13,4.88,1.52,1.32,"gifts"]],
	[18,3.27,9.2,[4.08,4.16,2.12,1.46,"roast"]],
	[19,0,0],
	[20,8.89,0,[4.18,4.22,3.36,1.3,"candy"],[9.52,4.92,2.3,1.15,"sugar"]],
	[21,2.57,4.24,[9.32,4.47,2.15,1.36,"tea"]],
	[22,9.4,0,[4.76,4.26,4.17,1.38,"paper"],[9.89,4.41,1.32,1.27,"lantern"]],
	[23,3.58,0,[3.46,4.45,1.79,1.61,"garden"],[8.63,4.22,3.59,1.53,"plants"]],
	[24,9.52,9.23,[2.98,4.24,1.21,1.98,"aisle"],[5.82,4.24,1.21,1.98,"aisle"]],
	[25,2.73,0,[5.63,4.31,5.44,1.66,"train"],[10.51,4.38,1.31,1.29,"toys"]],
	[26,9.27,0,[4.43,4.31,1.32,1.1,"lens"],[9.4,4.8,2.91,1.04,"albums"]],
	[27,2.57,0,[3.91,4.66,2.26,1.17,"linen"],[9.15,4.17,3.96,1.04,"laundry"]],
	[28,9.55,4.28,[8.9,4.06,3.09,1.1,"pearls"]]
]
const SOUTH:=[Vector2(-51,33.3),Vector2(-54,50.9),Vector2(-34,34.35),Vector2(48,51.39),Vector2(47,33.96)]
const NORTH:=[Vector2(-27.87,-45.12),Vector2(-3.87,-45.12),Vector2(19.13,-45.12),Vector2(43.13,-45.12),Vector2(-19.4,-16.63),Vector2(39.4,-19.87)]

static func interior(zone:int)->bool:
	return zone>=FIRST and zone<UPSTAIRS and zone!=DINER

static func has_table(shop:int)->bool:
	return shop==DINER or (interior(shop) and LAYOUT[shop-FIRST][2]>0)

static func table(zone:int)->Vector2:
	if zone==0 or zone==DINER:return TERRACE
	return Vector2(LAYOUT[zone-FIRST][2],TABLE_Z)

static func aisle(zone:int,i:int)->Vector2:
	return table(zone)+AISLE[i]

static func counter_x(zone:int)->float:
	return LAYOUT[zone-FIRST][1]

static func checkout(zone:int)->Vector2:
	return Vector2(counter_x(zone),2.78)

static func landing(_zone:int)->Vector2:
	return Vector2(1.32,5.63)

static func street(zone:int)->Vector2:
	if zone==UPSTAIRS:zone=DINER
	if zone>=24:return SOUTH[zone-24]
	if zone>=18:return NORTH[zone-18]
	var side:=1 if zone%2 else -1
	var row:=floori((zone-FIRST)*.5)
	return Vector2(-49.+3.53*side,-31.5+7.*row+(10. if row>=3 else 0.)-2.295*side)

static func nearby(p:Vector2)->int:
	if absf(p.x-TERRACE.x)<=3.07 and p.y>=-46.2 and p.y<=-41.26:return DINER
	for z in range(FIRST,UPSTAIRS):
		if z==DINER:continue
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

static var _footprints:={}
static func obstacles(zone:int)->Array:
	if not interior(zone):return []
	if _footprints.has(zone):return _footprints[zone]
	var plan:Array=LAYOUT[zone-FIRST]
	var x:=counter_x(zone)
	var blocks:=[[x-2.54,0.,x+2.54,2.52]]
	for i in range(3,plan.size()):
		var r:Array=plan[i]
		var w:float=r[2]*.5+.46
		var d:float=r[3]*.5+.46
		blocks.append([r[0]-w,r[1]-d,r[0]+w,r[1]+d])
	if has_table(zone):
		blocks.append([plan[2]-1.91,TABLE_Z-1.57,plan[2]+1.91,TABLE_Z+1.57])
	_footprints[zone]=blocks
	return blocks

static func next_zone(from:int,to:int)->int:
	if from>=FIRST:return 0
	return to if interior(to) else 0

static func cashier(zone:int)->String:
	return NAMES[zone-FIRST] if zone>=FIRST and zone<UPSTAIRS else ""

static func action(zone:int,p:Vector2)->String:
	if zone==0:
		var id:=nearby(p)
		if id<0:return ""
		if id==DINER:return "灯下大排档    ·    F 点单"
		return "Enter 进 "+NAMES[id-FIRST]
	return "Enter 出店" if interior(zone) else ""
