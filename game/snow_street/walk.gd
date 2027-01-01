extends RefCounted
const River=preload("res://snow_street/river_park.gd")
const Front=preload("res://snow_street/front_yard.gd")
## 世界坐标采用米制。把通行规则与相机分开，键盘和双击共用同一判断。
# 商店的原步道止于门槛。两处开放小院和北口三组机台前另接人行地面。
const COURTS:=[
	[-27.70,-36.1,-21.30,-25.87],[41.82,-36.1,51.18,-23.22],
	[-17.13,-57.52,-14.8,-55.36],[51.8,-57.20,53.3,-54.02]
]
# 机柜中心、正面朝向。只从正面交易，双柜取更近的货道。
const MACHINES:=[
	Vector2(-27.072,-33.886),Vector2(-56.193,33.884),
	Vector2(-62.476,-33.24),Vector2(-62.476,-15.76),Vector2(-62.476,4.76),
	Vector2(-18.1,-55.9),Vector2(-18.1,-57.196),
	Vector2(54.28,-55.84),Vector2(54.28,-54.544),
	Vector2(50.61,-69.14),Vector2(51.906,-69.14)]
const FRONTS:=[Vector2.UP,Vector2.UP,Vector2.LEFT,Vector2.LEFT,Vector2.LEFT,
	Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT,Vector2.DOWN,Vector2.DOWN]

static func machine_at(p:Vector2)->int:
	var best:=-1
	var distance_sq:=2.32*2.32
	for i in MACHINES.size():
		var delta:Vector2=p-MACHINES[i]
		if delta.dot(FRONTS[i])<.68 or absf(delta.cross(FRONTS[i]))>1.14:continue
		if delta.length_squared()<distance_sq:
			distance_sq=delta.length_squared()
			best=i
	return best

var paths:Array
func _init(rectangles:Array)->void:
	paths=rectangles+COURTS

static func plaza_display(p:Vector2)->bool:
	return p.y> -38.89 and p.y<= -35.96 and (absf(p.x+58.7)<2.72 or absf(p.x+39.4)<2.44)

# 角色中心到后巷陈设外表面的余量，与街杆碰撞余量一致。旧安全线 -63.65 / -34.35 均在这条线之外。
const DISPLAY_R:=.33

# 第二批 07–09 街角热饮炉、木凳与两筐补货水果篮。坐标和轮廓取自
# garden_corner_art.gd 的真实模型：炉为圆角 .10 的 .56 米方体，凳为六点凸包，
# 两筐为半径 .2312 米的圆。0.70 沿用听雪亭实测最宽 Bibi 0.658 后再留摆耳余量，
# 只按原轮廓向外扩角色圆，不把整段巷道围成方盒。
const CORNER_MARGIN:=.70
const CORNER_STOVE_CENTER:=Vector2(-29.10,-35.18)
const CORNER_STOVE_HALF:=.28
const CORNER_STOVE_CORNER:=.10
const CORNER_STOOL:=[Vector2(-28.88,-35.57),Vector2(-28.36,-35.57),Vector2(-28.36,-35.11),
	Vector2(-28.4432,-35.105),Vector2(-28.7968,-35.105),Vector2(-28.88,-35.11)]
const CORNER_BASKETS:=[Vector2(-34.69,-32.45),Vector2(-34.69,-31.90)]
const CORNER_BASKET_R:=.2312
const CORNER_MIN:=Vector2(-35.65,-36.30)
const CORNER_MAX:=Vector2(-27.65,-30.95)

static func _corner_round_box_distance(p:Vector2)->float:
	var q:=(p-CORNER_STOVE_CENTER).abs()-Vector2.ONE*(CORNER_STOVE_HALF-CORNER_STOVE_CORNER)
	return Vector2(maxf(q.x,0.),maxf(q.y,0.)).length()+minf(maxf(q.x,q.y),0.)-CORNER_STOVE_CORNER

static func _corner_polygon_near(p:Vector2)->bool:
	var inside:=true
	var nearest:=INF
	var margin_sq:=CORNER_MARGIN*CORNER_MARGIN
	for i in CORNER_STOOL.size():
		var a:Vector2=CORNER_STOOL[i]
		var b:Vector2=CORNER_STOOL[(i+1)%CORNER_STOOL.size()]
		var edge:=b-a
		var delta:=p-a
		if edge.cross(delta)<0.:inside=false
		var t:=clampf(delta.dot(edge)/edge.length_squared(),0.,1.)
		nearest=minf(nearest,delta.distance_squared_to(edge*t))
	return inside or nearest<=margin_sq

static func at_garden_corner(p:Vector2)->bool:
	if p.x<CORNER_MIN.x or p.x>CORNER_MAX.x or p.y<CORNER_MIN.y or p.y>CORNER_MAX.y:return false
	var basket_r:=CORNER_BASKET_R+CORNER_MARGIN
	for center in CORNER_BASKETS:
		if p.distance_squared_to(center)<=basket_r*basket_r:return true
	if _corner_round_box_distance(p)<=CORNER_MARGIN:return true
	return _corner_polygon_near(p)

# 按 tools/snow_craft.js backLane10 的真实朝向逐段计算进深：
# 西巷墙 x=-62、东巷墙 x=-36；售货机与窗在两侧对置，单车贴窗而海报在另一侧，花坛在东巷同侧。
static func at_display(p:Vector2)->bool:
	const R:=DISPLAY_R
	if p.y< -35.-R or p.y>17.+R:return false
	if absf(absf(p.x+49.)-13.)>1.7:return false
	for i in 12:
		var row:=i>>1
		var z0:float=-31.5+7.*row+(10. if row>=3 else 0.)
		if absf(p.y-z0)>=3.5+R:continue
		var side:float=-1. if i%3==1 else 1.
		var lx:float
		var lz:float
		if i%2==0:
			if p.x> -62.:continue
			lx=p.y-z0
			lz=-62.-p.x
		else:
			if p.x< -36.:continue
			lx=z0-p.y
			lz=p.x+36.
		# 墙裙与立柱（宽 6.99，立柱进深约 .14）。
		if absf(lx)<3.495+R and lz<.15+R:return true
		# 窗台 side*1.361：宽 2.93，含窗台板进深 .442。
		if absf(lx-side*1.361)<1.465+R and lz<.442+R:return true
		if i%4==0:
			# 自动售货机在 -1.74*side（与窗相对）：柜宽 1.57，含前脸按钮与货格进深 1.11。
			if absf(lx+1.74*side)<.8+R and lz<1.11+R:return true
		else:
			# 平面灯箱海报在 -1.74*side：框宽 1.67，进深 .335。
			if absf(lx+1.74*side)<.84+R and lz<.34+R:return true
			if i%4==2:
				# 单车 cycle07 中心 side*1.134：两轮外沿约 2.08 宽，车把/车筐进深至 1.04。
				if absf(lx-side*1.134)<1.04+R and lz<1.04+R:return true
			else:
				# 花坛 border10 在 side*1.321：花盆宽 2.93、顶沿进深 .95，灌丛与花枝外沿进深按 1.15 预留。
				if absf(lx-side*1.321)<1.75+R and lz<1.15+R:return true
	# 东巷贴墙 4 根街灯柱（x=-35.55），沿用街杆中心距余量 .39。
	if p.x> -36. and p.x< -35.1 and absf(p.x+35.55)<.39:
		for zp in [-34.,-18.,1.,14.]:
			if absf(p.y-zp)<.39:return true
	return false

static func at_seat(p:Vector2)->bool:
	if at_terrace(p):return true
	if plaza_display(p):return true
	return p.y< -48.49 and p.y>= -50.71 and absf(absf(p.x+49.)-10.65)<2.697

static func at_terrace(p:Vector2)->bool:
	var d:=p-preload("res://snow_street/shop_plan.gd").TERRACE
	return absf(d.x)<=1.91 and absf(d.y)<=1.57

static func clear_seat(p:Vector2)->Vector2:
	if at_terrace(p):
		var center:=preload("res://snow_street/shop_plan.gd").TERRACE
		return Vector2(p.x,center.y+(-1.76 if p.y<center.y else 1.79))
	if at_display(p):
		# 保持原横向位置向巷内退到最近净宽点，避免跨到相邻陈设前；旧安全线本身可直接通行。
		var west:bool=p.x< -49.
		var x:float=-62.45 if west else -35.55
		for k in 80:
			var q:=Vector2(x,p.y)
			if (x>=-65.5 if west else x<=-29.7) and not at_display(q) and not at_seat(q):
				return q
			x+=(-.05 if west else .05)
		return Vector2(-63.65 if west else -34.35,p.y)
	if plaza_display(p):return Vector2(p.x,-39.38)
	return Vector2(p.x,-48.28) if at_seat(p) else p

static func entering_north_road(a:Vector2,b:Vector2)->bool:
	return b.y> -65.46 and b.y< -58.54 and (a.y<= -65.46 or a.y>= -58.54)

# 听雪亭前石径宽 4 米。月洞门两侧的铜沿、花束、地灯在路外，
# 但旧版允许脚心贴边。按头耳和冬帽的最大横截面留出转身净距。
# 取最靠近的一排，只在边角作圆弧过渡，避免沿石径行走时被方角绊住。
# Bibi 垂耳转身的水平半径实测 0.658，另给轻微摆耳、走路起伏与边角留量。
const GARDEN_MARGIN:=.70
static func garden_limit(z:float)->float:
	if z<33.4 or z>50.6:return 4.
	var bed_z:=37.04+5.06*clampf(roundf((z-37.04)/5.06),0.,2.)
	var lamp_z:=34.33 if z<36.89 else (39.45 if z<41.98 else (44.51 if z<47.07 else 49.63))
	var dz:=maxf(0.,absf(z-bed_z)-1.05)
	var edge:=4.
	if dz<GARDEN_MARGIN:
		edge=maxf(edge,3.965+sqrt(GARDEN_MARGIN*GARDEN_MARGIN-dz*dz))
	dz=maxf(0.,absf(z-lamp_z)-.21)
	if dz<GARDEN_MARGIN:
		# 两侧灯帽的实测最外沿为 3.854，含帽沿倒角保留到 3.87。
		edge=maxf(edge,3.87+sqrt(GARDEN_MARGIN*GARDEN_MARGIN-dz*dz))
	return edge

static func at_garden(p:Vector2)->bool:
	if p.y<33.4 or p.y>50.6 or p.x<4. or p.x>8.:return false
	return minf(p.x,12.-p.x)<garden_limit(p.y)

# 路面矩形画到地块边线。沿墙给身体、帽沿留出半米，另计门柱和墙帽厚度。
# 街坊.js 的 A/B、E/主宅/F、南移后的 C/D 三排。主宅只在双柱中间开口。
static func at_edge(p:Vector2, corner:=true)->bool:
	var x:=p.x
	var z:=p.y
	# 咔嗒玩具屋通往裁缝铺。店角的木柱与南侧长椅头相接，给垂耳和毛球留足转身距离。
	if x>=-62. and x<=-61. and z>=44.60 and z<46.98:return true
	# 四张长椅中间原有一条净宽 1.80 米的过道。
	if x>=-61. and x<=-57. and z>=44.6 and z<=46.60 and absf(x+57.25)>.18:return true
	if at_garden(p):return true
	if corner and at_garden_corner(p):return true
	# 北巷侧墙含雪帽的外沿在 -15.92 和 35.92，保留对面店铺的后退空间。
	if z>=-39.65 and z<=-9. and x>=-16.42 and x<=36.42:return true
	if z>=-9.6 and z<=21.67 and x>=-29.5 and x<=49.5:
		return z<15.41 or absf(x-14.)>.62
	if z>=31.95 and z<62.6 and (absf(x+13.)<=13.5 or absf(x-25.)<=13.5):return true
	# gardens07 的侧边陈设按实物留余量，两个入口及园内步道全程开放。
	if z> -35. and z< -23.:
		if x>=-28. and x<=-21.:
			if x< -25.82 and z< -32.86:return true # 热饮机
			if x< -25.65 and z> -32.98 and z< -30.29:return true # 材料箱和工作台
			if x< -27.04 and absf(z+29.95)<.62:return true
			if absf(x+25.86)<.44 and absf(z+29.3)<.46:return true
			if p.distance_squared_to(Vector2(-27.35,-28.55))<1.05:return true
			if p.distance_squared_to(Vector2(-26.32,-27.42))<.79:return true
			if x> -22.88 and z> -32.95 and z< -29.4:return true # 柴架
			if x> -22.22 and z>=-29.5:return true # 亭内暖炉及坐凳
			if absf(x+23.02)<.45 and absf(z+28.85)<.45:return true
		if x>41. and x<52.:
			if absf(absf(x-46.5)-1.72)<.52 and absf(z+33.2)<.55:return true
			if x<44.73 and z< -32.17 and (z> -34.55 or x<42.53):return true
			if x>48.41 and absf(z+33.45)<1.16:return true
			if x<45.14 and z> -30.42 and z< -25.6:return true # 兔灯池
			if x>48.72 and x<50.94 and z> -30.96 and z< -26.71:return true
			if x<44.88 and z> -25.58:return true
			if x>48.45 and z> -26.3:return true
	# 便利店门口售货机与两根灯柱。桥头灯座比桥栏更宽。
	if z>32.85 and z<=34.13 and absf(x+51.)<6.6:
		if absf(x+56.193)<1.25:return true
		if z>33.54 and absf(absf(x+51.)-1.837)<.59:return true
	if absf(absf(x-83.5)-9.26)<.85 and absf(absf(z-26.8)-5.65)<.85:return true
	return false

# 只迁移新增障碍影响的旧位置。按距离找同一侧路面，避免把坏存档传到别区。
func restore_point(p:Vector2)->Vector2:
	if not p.is_finite():return p
	if at_garden(p):
		var inset:=garden_limit(p.y)+.028
		return Vector2(clampf(p.x,inset,12.-inset),p.y)
	# 旧版长椅内部本就不允许站人。只救回原先能到达、现在离椅背和店角太近的点。
	if p.y>45. and p.y<46.32 and p.x> -61. and p.x< -44.9:return p
	if at_edge(p) and not allows(p):
		# 新街角只迁回旧规则原本可站的坐标；旧版在路外或旧陈设里的坏点原样留给验档拒绝。
		if at_garden_corner(p) and not allows(p,false):return p
		for n in range(1,25):
			for k in 24:
				var q:=p+Vector2.RIGHT.rotated(k*TAU/24.)*(n/16.)
				if allows(q):return q
	return clear_seat(p)

# 只延伸到暖帘前的踏步，不放开门框、柜台与两侧墙身。按角色半径留出净宽。
static func on_threshold(p:Vector2)->bool:
	if p.x>=-61.46 and p.x<=-60.99 and absf(p.y-42.30)<.19:return true
	if p.y>=-35. and p.y<=17.:
		var side:=signf(p.x+49.)
		var dx:=absf(p.x+49.)
		if dx>=3.94 and dx<=4.86:
			for row in 6:
				var center:=-31.5+row*7.+(10. if row>=3 else 0.)-2.295*side
				if absf(p.y-center)<.36:return true
	if p.y<=-45.82 and p.y>=-46.17:
		for x in [-27.87,-3.87,19.13,43.13]:
			if absf(p.x-x)<.32:return true
	if absf(p.y+16.63)<.32 and p.x<=-19.98 and p.x>=-20.71:return true
	if absf(p.y+19.87)<.32 and p.x>=39.98 and p.x<=40.71:return true
	for door in [Vector2(-51,35),Vector2(-54,52.5),Vector2(-34,36),Vector2(48,53),Vector2(47,35.6)]:
		if absf(p.x-door.x)<.41 and p.y>=door.y-1.18 and p.y<=door.y-.51:return true
	return false

func allows(p:Vector2, corner:=true)->bool:
	var x:=p.x
	var z:=p.y
	if x< -77.7 or x>96.8 or not p.is_finite():return false
	# 南侧两根亭柱与东灯位于草地两条接缝。把最宽的 Bibi 也算进净距。
	if x>53. and x<63. and z>-.9 and z<2.7:
		if p.distance_squared_to(Vector2(53.96,.03))<.81*.81 or p.distance_squared_to(Vector2(62.04,.03))<.81*.81:return false
		if p.distance_squared_to(Vector2(61.63,1.9))<.77*.77:return false
	if x>=46.5 and River.allows(p):return true
	if z>=15.5 and z<=18.6 and Front.allows(p):return true
	var inside:=false
	for r in paths:
		if x>=r[0] and x<=r[2] and z>=r[1] and z<=r[3]:
			inside=true
			break
	if not inside and not on_threshold(p):return false
	# 门厅两边的灯树长椅。北侧贴着橱窗，碰撞留出队员转身余量。
	if at_edge(p,corner) or at_seat(p) or at_display(p):return false
	if absf(x-12.84)<.39 and absf(z+46.263)<.4:return false
	if z< -45.84 and z> -48.41 and (absf(x-5.94)<1.52 or absf(x-10.45)<1.52):return false
	if x>=-62 and x<=-36 and z> -35.96 and z<17.96 and absf(x+49)>3.96 and absf(z+9)>3.02 and not on_threshold(p):return false
	if z>45 and z<46.32 and x< -44.9 and x> -61 and absf(x+57.25)>.18:return false
	if x>=1.65 and x<=10.35:
		if z>=51 and z<=52.15 and absf(x-6)>1.04:return false
		if z>52 and z<57.24 and absf(x-6)>2.58:return false
		if z>=57.24 and absf(x-6)>1.02:return false
		if absf(z-58.01)<.37 and absf(x-6)>.576:return false
	if x>73.7 and x<93.3 and (z<21.78 or z>31.82):return false
	if z>24.53 and z<29.07:
		for c in [-49,-25,10,47]:
			if absf(c-x)<1.77:return true
		return false
	if z>32 and z<=32.6:
		for c in [-72,-61,-43,-27,-9,2,21,39,60]:
			if absf(c-x)<.37:return false
	return true

func clear(a:Vector2,b:Vector2)->bool:
	return preload("res://snow_street/routes.gd").segment_clear(self,a,b)

func advance(p:Vector2,motion:Vector2)->Vector2:
	var start:=p
	var count:=maxi(1,ceili(motion.length()/.085))
	var unit:=motion/count
	for i in count:
		if allows(p+Vector2(unit.x,0)):p.x+=unit.x
		if allows(p+Vector2(0,unit.y)):p.y+=unit.y
	# 逐轴滑动形成的折线可走，但渲染和跟随用的是两帧间的直线。
	if p.x!=start.x and p.y!=start.y and not clear(start,p):
		var slide:=Vector2(p.x,start.y)
		if clear(start,slide):return slide
		slide=Vector2(start.x,p.y)
		return slide if clear(start,slide) else start
	return p

func nearest(p:Vector2)->Vector2:
	p=restore_point(p)
	if allows(p):return p
	var best:=INF
	var picked:=Vector2(10,23)
	for r in paths+[[-52,-35,-46,17],[-61,-11,-37,-7],[5.2,51,6.8,60]]:
		var q:=Vector2(clampf(p.x,maxf(-77.,r[0]+.39),minf(96.,r[2]-.39)),clampf(p.y,r[1]+.39,r[3]-.39))
		if p.distance_to(q)<best and allows(q):
			picked=q
			best=p.distance_to(q)
	return picked

func floor_at(p:Vector2)->float:
	if p.x>53. and p.y<21. and River.allows(p):return River.height_at(p)
	if absf(p.x-6.)<1.2 and p.y>57.:return .36*minf(1.,(p.y-57.)/.99)
	return 0.
