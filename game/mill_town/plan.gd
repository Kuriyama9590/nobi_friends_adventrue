extends "res://old_boat/footpaths.gd"

## 以图纸西北角为原点，表内以米计。地景、脚底检测、区域图和目标指引共用换算结果。
const M := 48.0
const EXTENT := Vector2(180,136)*M
# 船娘家压着旧渠，门前的木廊搭在岸上，两侧可沿墙走下来。
const PORCH := Rect2(67.4*M,96.6*M,19.2*M,4.1*M)
const SITES := [
	["01","水磨坊",26,28,15,12,2,"南","入"],
	["02","双钟楼",21,3,10,10,2,"南","入"],
	["03","冒险者公会",20,64,15,12,1,"南","入"],
	["04","失物接待处",38,65,8,8,1,"南","近"],
	["05","面包房",69,65,16,12,2,"南","入"],
	["06","河谷驿站",128,6,18,11,2,"南","入"],
	["07","船娘家",70,90,14,8,1,"南","入"],
	["08","孩子的旧船",99,78,8,3.5,1,"西","入"],
	["09","粮仓",6,31,11,9,1,"南","近"],
	["10","邮车棚",155,8,12,9,1,"南","近"],
	["11","春饼铺",129,40,11,7,1,"南","近"],
	["12","木刻坊",130,65,12,9,1,"南","入"],
	["13","风铃架",151,42,6,4,0,"南","近"],
	["14","冰市公摊",132,83,6,5,1,"南","近"],
	["15","栗子摊",142,84,5,4,1,"南","近"],
	["16","杂货摊",151,84,5,4,1,"南","近"],
	["17","冰市管事房",134,100,11,7,1,"南","入"],
	["18","果园棚",158,119,10,7,1,"南","近"],
	["19","松荫野餐地",28,122,10,8,0,"北","近"],
	["20","泉眼",10,16,6,4,0,"南","近"],
	["21","河边钓台",95,65,4,4,0,"南","近"],
	["22","旧渠小闸",67,102,5,4,0,"南","近"],
	["23","老柳树",77,119,7,6,0,"北","近"],
	["H01","磨坊工家",54,7,9,8,1,"南","门"],
	["H02","织工家",69,6,10,9,2,"南","门"],
	["H03","邮车夫家",84,7,9,8,2,"南","门"],
	["H04","守钟人家",54,29,9,8,1,"南","门"],
	["H05","送货人家",69,29,10,8,2,"南","门"],
	["H06","修渠人家",84,29,9,8,2,"南","门"],
	["H07","木匠家",2,65,8,9,1,"南","门"],
	["H08","老奶奶家",21,93,10,8,2,"南","门"],
	["H09","花农家",37,93,10,8,2,"南","门"],
	["H10","摊主家",149,65,9,8,1,"南","门"],
	["H11","果农家",168,65,9,8,2,"南","门"],
	["H12","船户家",168,99,9,8,2,"南","门"],
	["F1","苹果树",134,120,4.6,4.6,0,"南","物"],
	["F2","红信箱",59,67,1.1,0.8,0,"南","物"],
	["F3","野薄荷",11,8,2,1.4,0,"南","物"],
	["F4","漂流瓶",96.5,87,0.6,0.45,0,"南","物"],
	["F5","旧路牌",8,49,2,0.7,0,"北","物"],
	["F6","树桩",21,127,2,1.8,0,"南","物"],
	["Y1","冰市回铃",128.3,101,2.6,1.6,0,"南","物"],
	["Y2","摊位告示栏",147,100,3.6,0.9,0,"南","物"],
	["Y3","失物筐",149,105,1.5,1.2,0,"南","物"],
	["Y4","树下长凳",154.5,103,4.2,1.2,0,"南","物"],
	["Y5","驿站回铃",149,12,2.6,1.6,0,"南","物"],
]
const EXTRA := {
	"boat":["芦苇湾的纸船",102.7,121.8],
	"yellow":["西岸石缝 · 黄珠",96.35,95.0],
	"blue":["东岸浅滩 · 蓝珠",117.4,105.0],
	"red":["下游芦苇 · 红珠",102.4,130.0],
	"flowers":["野花坡",142.0,131.0]
}
var places := {}
var roads: Array[Dictionary] = []
var waters: Array[Dictionary] = []
var bridges: Array[Rect2] = []
var _channels := {}
const FOOT_SCALE:=Vector2(1,0.82)
const PASSAGE:=60.0
var standing:=PackedVector2Array()


func _init() -> void:
	for row in SITES:
		var r := Rect2(Vector2(row[2],row[3])*M,Vector2(row[4],row[5])*M)
		var door := r.get_center()
		match row[7]:
			"北": door.y = r.position.y-1.65*M
			"南": door.y = r.end.y+1.65*M
			"西": door.x = r.position.x-1.7*M
		places[row[0]] = {"title":row[1],"rect":r,"door":door,"face":row[7],"levels":row[6],"kind":row[8]}
		# 屋顶和门廊已收进轮廓内，不额外遮住屋后通路。
		if row[0] not in ["19","21"]:
			block(r.grow(0.39*M))
	for r in [[98,52,25,6],[98,110.5,27,5],[136.5,24.5,5,7],[47.7,41.5,4.6,7],[94.7,37,4.6,10],[61,52,6,6],[61,83,6,4],[90,96.5,4,6]]:
		bridges.append(Rect2(Vector2(r[0],r[1])*M,Vector2(r[2],r[3])*M))
	bridges.append(PORCH)
	for row in [
		[6,0,55,180,55],[5,14,113,180,113],[4,15,55,15,113],[4,15,85,92,85],
		[4,55,55,55,113],[4,92,55,92,113],[3.6,50,55,50,22,97,22,97,55],
		[3.6,65.8,22,65.8,0],[3.6,21,55,21,29,21.3,26,22.25,23.75,24,22.4,26,22,26,18],
		[2.4,3,55,3,28,3.5,26,5,24.6,8,24,26,22],[4,124,55,124,113],
		[4,163,55,163,113],[4,124,94,180,94],[3.6,163,55,163,35,139,35,139,22,176,22],
		[3.6,122,22,139,22],[3,124,78,163,78],[3.6,55,113,54.7,119,53.75,125,52,131,50,136]
	]:
		var p := PackedVector2Array()
		for i in range(1,row.size(),2): p.append(Vector2(row[i],row[i+1])*M)
		roads.append({"width":row[0]*M,"points":p})
	# 浅滩和缓水弯留出完整脚底，在船边收进半个人宽的水线。
	_river(16,[112,-8,102,22,119,41,110,63,102.5,85,104.5,96,111,114,113,122,112.33,132,109,144])
	_river(3.5,[47,-5,48,13,42.5,19,42.5,35,42.5,41.67,46,45,53,45,63,45,73,45,83,45,91,45,100,43,110,39])
	_river(3,[64,45,64,60,64,76,64,91,64,97,67.67,100,75,100,79,100,83,100,87,100,93.67,100,100,98.33,106,95])
	_river(4.6,[109,26,118.33,28,128.67,28.67,140,28,151.33,27.33,165.67,27.33,183,28])


func _river(width_m: float,data: Array) -> void:
	var p := PackedVector2Array()
	var v := PackedVector2Array()
	for i in range(0,data.size(),2):
		v.append(Vector2(data[i],data[i+1])*M)
	p.append(v[0])
	for k in range(0,v.size()-1,3):
		for j in range(1,21):
			p.append(v[k].bezier_interpolate(v[k+1],v[k+2],v[k+3],j/20.0))
	waters.append({"points":p,"width":width_m*M})
	# 索引近旁的河段，跟随队伍不必每帧遍历整条水系。
	var radius := (width_m*0.5+0.38)*M
	for i in range(1,p.size()):
		var r := Rect2(p[i-1],p[i]-p[i-1]).abs().grow(radius)
		var edge := [p[i-1],p[i],radius*radius]
		for y in range(floori(r.position.y/BLOCK),floori(r.end.y/BLOCK)+1):
			for x in range(floori(r.position.x/BLOCK),floori(r.end.x/BLOCK)+1):
				_channels.get_or_add(Vector2i(x,y),[]).append(edge)


func allows(p: Vector2) -> bool:
	if p.x < 24 or p.y < 24 or p.x > EXTENT.x-24 or p.y > EXTENT.y-24: return false
	var key := Vector2i((p/BLOCK).floor())
	for r in _blocks.get(key,[]):
		if r.has_point(p): return false
	if not _channels.has(key): return true
	for r in bridges:
		if r.grow(-12).has_point(p): return true
	for e in _channels[key]:
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,e[0],e[1])) < e[2]:
			return false
	return true


func behind_site(p: Vector2) -> bool:
	# 停步选空位时，伙伴不抢住户和客人的位置。
	for spot in standing:
		if ((p-spot)*FOOT_SCALE).length_squared()<PASSAGE*PASSAGE: return true
	return false


func slide(from: Vector2,step: Vector2) -> Vector2:
	# 在记入领队脚迹和播放动作前处理接触。正撞停步，斜擦保留切向分量。
	var to:=super.slide(from,step)
	if to==from: return from
	for spot in standing:
		var touch:=(to-spot)*FOOT_SCALE
		if touch.length_squared()>=PASSAGE*PASSAGE: continue
		var start:=(from-spot)*FOOT_SCALE
		if start.length_squared()<PASSAGE*PASSAGE and touch.length_squared()>start.length_squared(): continue
		var edge:=spot+touch.normalized()*(PASSAGE+.02)/FOOT_SCALE
		if edge.distance_to(from)>step.length()+.1: return from
		to=super.slide(from,edge-from)
	return to


func stop(id: String) -> Vector2:
	if places.has(id): return places[id].door
	return Vector2(EXTRA[id][1],EXTRA[id][2])*M


func waterside(id: String) -> Vector2:
	# 交互站位与水上实物共用一条河岸法线。纸船吃水深些，珠子在浅滩。
	var foot:=stop(id)
	var river: PackedVector2Array=waters[0].points
	var nearest:=river[0]
	for i in range(1,river.size()):
		var q:=Geometry2D.get_closest_point_to_segment(foot,river[i-1],river[i])
		if foot.distance_squared_to(q)<foot.distance_squared_to(nearest): nearest=q
	return nearest+nearest.direction_to(foot)*(waters[0].width*.5-(74 if id=="boat" else 42))


func title(id: String) -> String:
	return places[id].title if places.has(id) else EXTRA[id][0]


func available(flags: Dictionary) -> Array:
	var ids := places.keys()
	ids.append_array(["boat","flowers"])
	if flags.get("searching",false) and not flags.get("returned",false):
		for color in ["yellow","blue","red"]:
			if not flags.get(color,false): ids.append(color)
	return ids
