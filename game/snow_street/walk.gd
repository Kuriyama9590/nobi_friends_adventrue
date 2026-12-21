extends RefCounted
## 世界坐标采用米制。把通行规则与相机分开，键盘和双击共用同一判断。
var paths:Array
func _init(rectangles:Array)->void:
	paths=rectangles

static func at_seat(p:Vector2)->bool:
	return p.y< -48.49 and p.y>= -50.71 and absf(absf(p.x+49.)-10.65)<2.697

static func clear_seat(p:Vector2)->Vector2:
	return Vector2(p.x,-48.28) if at_seat(p) else p

func allows(p:Vector2)->bool:
	var x:=p.x
	var z:=p.y
	if x< -77.7 or x>96.8:return false
	var inside:=false
	for r in paths:
		if x>=r[0] and x<=r[2] and z>=r[1] and z<=r[3]:
			inside=true
			break
	if not inside:return false
	# 门厅两边的灯树长椅。北侧贴着橱窗，碰撞留出队员转身余量。
	if at_seat(p):return false
	if x> -62 and x< -36 and z> -35.96 and z<17.96 and absf(x+49)>3.96 and absf(z+9)>3.02:return false
	if z>45 and z<46.32 and x< -44.9 and x> -61:return false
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

func advance(p:Vector2,motion:Vector2)->Vector2:
	var count:=maxi(1,ceili(motion.length()/.085))
	var unit:=motion/count
	for i in count:
		if allows(p+Vector2(unit.x,0)):p.x+=unit.x
		if allows(p+Vector2(0,unit.y)):p.y+=unit.y
	return p

func nearest(p:Vector2)->Vector2:
	p=clear_seat(p)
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
	if absf(p.x-6.)<1.2 and p.y>57.:return .36*minf(1.,(p.y-57.)/.99)
	return 0.
