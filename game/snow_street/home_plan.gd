extends RefCounted
## 街上 0、一层 1、二层 2、后院 3、电玩城一层 4、电玩城二层 5。
## 室内使用房间原稿的米制坐标；电玩城的两层都用世界米制坐标，局部 (u,v) 加 (-64,-73)。
const Shops=preload("res://snow_street/shop_plan.gd")
const Walk=preload("res://snow_street/walk.gd")
const DOORS={0:[Vector2(14,15.65),Vector2(14,12.9)],2:[Vector2(18.8,8.85),Vector2(17,8.85)],3:[Vector2(6,-1.5),Vector2(6,1.18)],
	4:[Vector2(-49,-50.35),Vector2(-49,-51.9)],5:[Vector2(-35.4,-58.9),Vector2(-37.5,-58.9)]}
const TOWN={
	"家门信箱":[1,11.13,12.72],
	"家门口":[0,14,21.85],"便利店":[0,-51,33.2],"商店街":[0,-49,12],"灯笼广场":[0,-49,-9],"奶茶店":[0,47,33.8],
	"听雪亭":[0,6,57.25],"雪灯桥":[0,81,23],"雪场":[0,-37,52.6],
	"电玩城广场":[0,-49,-48],"街角歇脚处":[0,-24.5,-37],"静雪花园":[0,46.5,-37],
	"抱鼓熊":[0,-58.7,-40.5],"雪灯夜市":[0,8.2,-44.4],"大灯笼":[0,-39.4,-40.5],
	"栗子炉房":[0,-25,-45],"灯下大排档":[0,-3.87,-45.12],"糖画铺":[0,21.5,-45],"松风茶屋":[0,47,-45],
	"花纸屋":[0,-19,-19],"玻璃花房":[0,39,-17.5],"高架电车":[0,38.5,-56],"桥北看台":[0,38.5,-67.63],
	"客厅":[1,5.6,5.2],"厨房":[1,14.55,2.05],"冰箱":[1,17.9,2.95],"餐桌":[1,7.6,8.15],"圣诞树":[1,9.45,3.95],
	"沙发":[1,2.84,4.6],"玄关":[1,14,12.4],"楼梯":[1,17,8.85],"卧室":[2,6,5],"游戏室":[2,13,6.1],"浴室":[2,17.5,4.4],
	"前院雪人":[0,6.82,17.61],"后院":[3,6,-4.1],"温泉":[3,13.75,-4.9],"后院菜园":[3,4.15,-4.75],
	"电玩城":[4,-49,-54],"抓娃娃":[4,-60.18,-62.2],"气垫球":[4,-52,-67.05],"合影亭":[4,-60,-56],
	"兑换台":[4,-60,-67.85],"上楼":[4,-37.5,-58.9],"一楼电梯":[4,-38,-53.6],
	"双鼓舞台":[5,-49,-64.6],"练习鼓":[5,-59.55,-66.4],"选曲台":[5,-60,-58.05],"观景窗":[5,-48,-53.4],
	"下楼":[5,-35.4,-58.9],"二楼电梯":[5,-38,-53.6]}
static var PLACES:Dictionary=TOWN.merged(Walk.River.PLACES)
## 楼层通行关系。树状：0 连住宅一层与电玩城，1 连二层和后院，4 连电玩城二层。
const LINKS={0:[1,4],1:[0,2,3],2:[1],3:[1],4:[0,5],5:[4]}
const BOUNDS=[[],[.57,.62,19.47,13.4],[2.49,1.6,19.48,13.39],[.65,-8.25,22.1,-.5],[-63.5,-72.5,-34.5,-51.5],[-63.5,-72.5,-34.5,-51.5]]
# 雪人移到前院后，长凳南侧的空地也能绕去温泉。
const BENCH:=[5.18,-8.25,11.99,-6.90]
const BLOCKS=[[],[
	[0,1.62,2.54,7.83],[0,8.15,4.85,10.89],[0,11.9,6.1,14],[5.99,10.75,10.73,13.29],
	[2.97,6.35,4.64,8],[6.29,5.07,9.16,7.88],[8.58,0,12.36,3.69],[10.34,5,12.37,8.34],
	[11.56,11,13.2,14],[12,0,20,1.75],[18.12,1,20,3.94],[12.69,4.02,17.51,6.22],[15.57,9.31,20,14]
],[
	[2,1,10.4,4.24],[9.58,0,10.42,8.39],[9.04,4.24,9.58,7.56],[15.56,0,16.42,8.4],[2,7.56,5.49,8.99],[6.52,7.56,12.45,8.41],[13.57,7.56,16,8.42],
	[11.59,3.31,14.39,5.69],[16,0,20,3.88],[18.9,3.6,20,6.9],[17.47,6.06,20,6.97],[15.58,9.42,20,14],
	[11.06,11.7,13.12,14],[2,12.6,4.5,14],[13.5,12.5,16,14]
],[[14,-7.93,21,-2.19],[0,-5.7,3.5,-.5],[0,-8.25,2.9,-5.4],[10,-2,22.1,0],BENCH],[
	# 电玩城一层：共用井道和三面墙，加本层机台。
	[-41.1,-73,-34,-68.4],[-38.8,-67.15,-34,-59.25],[-37.84,-55.62,-34,-51.38],
	[-64,-73,-56.6,-68.2],[-64,-67.2,-61.15,-57.1],[-59.2,-67.2,-56.72,-57.1],[-64,-55.68,-56.4,-51],
	[-54.5,-70.8,-49.55,-67.54],[-48.45,-70.8,-43.5,-67.54],[-45.56,-54.34,-39.44,-51]
],[
	# 电玩城二层：共用井道，加鼓台与观景窗一带。
	[-41.1,-73,-34,-68.4],[-38.8,-67.15,-34,-59.25],[-37.84,-55.62,-34,-51.38],
	[-64,-73,-60.5,-64],[-64,-62.1,-56.9,-58.15],[-64,-55.5,-54.8,-51],[-53,-52.65,-40,-51],
	[-55,-73,-43,-70.4],[-53.1,-68.9,-49.9,-65.95],[-48.11,-68.9,-44.9,-65.95]
]]
## 室内网格按世界坐标乘 5 取整。住宅和院子沿用原区域，电玩城另开北侧区域。
const GRIDS={4:Rect2i(-324,-369,160,126),5:Rect2i(-324,-369,160,126)}
var street
var outside
var grids:Dictionary={}
var tent_block:Array=[]

func set_tent(block:Array)->void:
	if block==tent_block:return
	tent_block=block
	grids.erase(1)

func _init(rects:Array)->void:
	street=Walk.new(rects+[[13.14,15.41,14.86,21.35]])
	outside=preload("res://snow_street/routes.gd").new(street)

## 从当前楼层走向目标楼层的第一跳。层级关系是一棵树，按最短路回到共同祖先。
static func next_zone(from:int,to:int)->int:
	if from==to:return to
	if from>=Shops.FIRST or (from==0 and to>=Shops.FIRST):return Shops.next_zone(from,to)
	if to>=Shops.FIRST:to=0
	var queue:Array=[from]
	var came:Dictionary={from:-1}
	while not queue.is_empty():
		var z:int=queue.pop_front()
		for n in LINKS[z]:
			if came.has(n):continue
			came[n]=z
			if n==to:
				var at:int=to
				while came[at]!=from:at=came[at]
				return at
			queue.append(n)
	return from

## 已存在门和新增门的两端：DOORS[0] 街↔一楼，[2] 二楼↔一楼，[3] 后院↔一楼，[4] 街↔电玩城一层，[5] 二层↔一层。
static func door_edge(a:int,b:int)->int:
	if maxi(a,b)>=Shops.FIRST:return maxi(a,b)
	if (a==0 and b==1) or (a==1 and b==0):return 0
	if (a==1 and b==2) or (a==2 and b==1):return 2
	if (a==1 and b==3) or (a==3 and b==1):return 3
	if (a==0 and b==4) or (a==4 and b==0):return 4
	if (a==4 and b==5) or (a==5 and b==4):return 5
	return 0

static func door(edge:int,zone:int)->Vector2:
	if edge==Shops.TAILOR:return Shops.TAILOR_THRESHOLD if zone==0 else Shops.TAILOR_DOOR
	if edge>=Shops.FIRST:return Shops.street(edge) if zone==0 else Shops.DOOR
	var side:=0
	if edge==0 or edge==4:side=0 if zone==0 else 1
	else:side=0 if zone==edge else 1
	return DOORS[edge][side]

# 旧卧室镜位以前可走，只有这块原本合法的狭长区域需要回退。床尾的 x=9.0 继续可达。
static func before_mirror(p:Vector2)->Vector2:
	if p.x>=9.04 and p.x<9.58 and p.y>4.24 and p.y<7.56:return Vector2(8.98,p.y)
	return p

# 旧存档可能在新增长凳内，返回凳前同一侧。保留非法坐标供原有验档流程拒绝。
static func before_bench(p:Vector2)->Vector2:
	if p.x>=BENCH[0] and p.x<=BENCH[2] and p.y>=BENCH[1] and p.y<=BENCH[3]:
		p.y=BENCH[3]+.11
	return p

func allows(zone:int,p:Vector2,layout:Variant=null)->bool:
	if not p.is_finite() or zone<0 or (zone>=Shops.FIRST and not Shops.walkable_room(zone)):return false
	if not zone:return street.allows(p)
	if zone==1:
		# 读档校验使用候选存档的布置，不提前改变现场或已有的寻路网格。
		var tent:Array=tent_block if layout==null else layout
		if not tent.is_empty() and p.x>=tent[0] and p.x<=tent[2] and p.y>=tent[1] and p.y<=tent[3]:return false
	var b:Array=Shops.TAILOR_FLOOR if zone==Shops.TAILOR else Shops.FLOOR if zone>=Shops.FIRST else BOUNDS[zone]
	if p.x<b[0] or p.y<b[1] or p.x>b[2] or p.y>b[3]:return false
	for r in (Shops.obstacles(zone) if zone>=Shops.FIRST else BLOCKS[zone]):
		if p.x>=r[0] and p.x<=r[2] and p.y>=r[1] and p.y<=r[3]:return false
	return true

func ground(zone:int,p:Vector2)->float:
	if zone==1:return .52 if (p.x<9 and p.y<8.25) or p.y>11.62 else .46
	if zone==2:return 4.10
	if zone==3:
		var lawn:=smoothstep(5.,5.3,p.x)*(1.-smoothstep(14.35,14.85,p.x))*(1.-smoothstep(-4.13,-3.88,p.y))
		return maxf(clampf((p.y+3.)*.45,0.,.45),.075*lawn)
	if zone==4 or zone>=Shops.FIRST:return .06
	if zone==5:return 5.06
	if p.x>53. and p.y<21. and Walk.River.allows(p):return Walk.River.support_y(p)
	return .05+street.floor_at(p)

func tent_between(a:Vector2,b:Vector2)->bool:
	return not tent_block.is_empty() and _crosses(a,b,tent_block)

func clear(zone:int,a:Vector2,b:Vector2)->bool:
	# 室内用线段与矩形精确求交，街面沿用步行和寻路共用的墙角细分检查。
	if zone:
		if not allows(zone,a) or not allows(zone,b):return false
		if zone==1 and tent_between(a,b):return false
		for r in (Shops.obstacles(zone) if zone>=Shops.FIRST else BLOCKS[zone]):
			if _crosses(a,b,r):return false
		return true
	return outside.clear_line(a,b)

## Liang-Barsky 闭合裁剪：线段碰到矩形边界也算相交，与 allows 的闭区间阻挡一致。
func _crosses(a:Vector2,b:Vector2,r:Array)->bool:
	var t0:=0.
	var t1:=1.
	var dx:=b.x-a.x
	var dy:=b.y-a.y
	for pair in [[-dx,a.x-r[0]],[dx,r[2]-a.x],[-dy,a.y-r[1]],[dy,r[3]-a.y]]:
		var p:float=pair[0]
		var q:float=pair[1]
		if absf(p)<1e-12:
			if q<0.:return false
			continue
		var t:=q/p
		if p<0.:
			if t>t1:return false
			t0=maxf(t0,t)
		else:
			if t<t0:return false
			t1=minf(t1,t)
	return t0<=t1

func step(zone:int,p:Vector2,move:Vector2)->Vector2:
	if not zone:return street.advance(p,move)
	var start:=p
	var count:=maxi(1,ceili(move.length()/.08))
	for i in count:
		for part in [Vector2(move.x/count,0),Vector2(0,move.y/count)]:
			if allows(zone,p+part):p+=part
	# 分轴滑动可能在一帧内绕过拐角。室内渲染和跟随只连接起止两点，避免穿过柜角。
	# 商店也保留原有直行段检查，狭窄货架可能短于一次分步。
	if (zone>=Shops.FIRST or (start.x!=p.x and start.y!=p.y)) and not clear(zone,start,p):
		for slide in [Vector2(p.x,start.y),Vector2(start.x,p.y)]:
			if slide!=start and clear(zone,start,slide):return slide
		return start
	return p

func point(zone:int,target:Vector2,limit:=1.5)->Vector2:
	if allows(zone,target):return target
	for j in range(1,ceili(limit*8)+1):
		for i in 24:
			var p:=target+Vector2.RIGHT.rotated(i*TAU/24.)*.125*j
			if allows(zone,p):return p
	return Vector2.INF

func grid_id(g:AStarGrid2D,zone:int,pos:Vector2)->Vector2i:
	var v:=Vector2i((pos*5.).round())
	for d in [Vector2i.ZERO,Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.LEFT,Vector2i(-1,1),Vector2i(1,1),Vector2i(-1,-1),Vector2i(1,-1)]:
		if g.is_in_boundsv(v+d) and not g.is_point_solid(v+d) and clear(zone,pos,Vector2(v+d)*.2):return v+d
	return Vector2i(-999,-999)

func solve(zone:int,a:Vector2,b:Vector2)->PackedVector2Array:
	if not allows(zone,a) or not allows(zone,b):return []
	if clear(zone,a,b):return [b]
	if zone==0:return outside.solve(a,b)
	if not grids.has(zone):
		var g:=AStarGrid2D.new()
		var r:Rect2i=GRIDS.get(zone,Rect2i(0,-45,113,116))
		g.region=r
		g.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.update()
		for x in range(r.position.x,r.end.x):
			for z in range(r.position.y,r.end.y):
				if not allows(zone,Vector2(x,z)*.2):g.set_point_solid(Vector2i(x,z))
		grids[zone]=g
	var grid:AStarGrid2D=grids[zone]
	var start:=grid_id(grid,zone,a)
	var end:=grid_id(grid,zone,b)
	if not grid.is_in_boundsv(start) or not grid.is_in_boundsv(end):return []
	var raw:=grid.get_point_path(start,end)
	if raw.is_empty():return []
	for i in raw.size():raw[i]*=.2
	raw.append(b)
	var path:=PackedVector2Array()
	var k:=0
	while k<raw.size():
		var end_idx:=raw.size()-1
		while end_idx>=k and not clear(zone,a,raw[end_idx]):end_idx-=1
		if end_idx<k:return []
		a=raw[end_idx]
		path.append(a)
		k=end_idx+1
	return path
