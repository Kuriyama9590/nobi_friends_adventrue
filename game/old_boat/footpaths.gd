extends RefCounted

## 领队和伙伴用同一套脚底判定。登船后只走甲板，河岸上的旧船不提供水上通路。
const Bank = preload("res://old_boat/riverbank.gd")
const ORIGIN := Bank.ORIGIN
const SIZE := Bank.SIZE
const NORTH := Rect2(1590,415,1240,230)
const SOUTH := Rect2(1590,2240,1240,200)
const BOAT := Vector2(2130,1030)
const LANDING := Vector2(1622,1062)
const RIVER_SKIFF := Vector2(1850,1044)
const RIVER_SCALE := Vector2(0.49,0.40)
const TABLE := Rect2(1928,842,271,176)
const ROOM := Vector2(6144,0)
const CABIN_SIZE := Vector2(1600,1040)
const FLOOR := Rect2(220,435,1158,403)
const DESK := Rect2(775,370,322,148)
# 按区块取出附近的树根和摊位。地图增大后，五人的每一步仍只检查脚下这一块。
const BLOCK := 256.0
var _blocks := {}
var aboard := false
var _covers: Array[Rect2] = []


# 与河岸的地标淡出范围一致。领队在前方停下后，伙伴尽量走到树冠或屋檐外。
func cover(at: Vector2) -> void:
	_covers.append(Rect2(at-Vector2(225,300),Vector2(450,300)))


func behind_site(point: Vector2) -> bool:
	for r in _covers:
		if r.has_point(point): return true
	return false


func block(r: Rect2) -> void:
	for y in range(floori(r.position.y/BLOCK),floori(r.end.y/BLOCK)+1):
		for x in range(floori(r.position.x/BLOCK),floori(r.end.x/BLOCK)+1):
			_blocks.get_or_add(Vector2i(x,y),[]).append(r)


func allows(p: Vector2) -> bool:
	if p.x >= ROOM.x:
		var q := p-ROOM
		return FLOOR.has_point(q) and not DESK.has_point(q) and not Rect2(220,435,116,85).has_point(q)
	if aboard:
		var local := p-BOAT
		return (Rect2(-244,-44,424,126).has_point(local) or Rect2(176,-6,56,46).has_point(local)) and not TABLE.has_point(p)
	if not _terrain(p): return false
	for r in _blocks.get(Vector2i((p/BLOCK).floor()),[]):
		if r.has_point(p): return false
	return true


func _terrain(p: Vector2) -> bool:
	if p.y < 83 or p.x < ORIGIN.x+51 or p.x > Bank.END.x-51 or p.y > SIZE.y-53:
		return false
	if p.x < 0: return ((p-Bank.LAKE)/(Bank.RADII+Vector2(22,16))).length_squared() >= 1
	if NORTH.has_point(p) or SOUTH.has_point(p):
		return true
	return p.x <= Bank.bank_x(p.y)-28.0 or p.x >= Bank.east_x(p.y)+28.0


func slide(from: Vector2,delta: Vector2) -> Vector2:
	var point := from
	var count := maxi(1,ceili(delta.length()/5))
	var offset := delta/count
	for i in count:
		if allows(point+offset):
			point += offset
		elif allows(point+Vector2(offset.x,0)):
			point.x += offset.x
		elif allows(point+Vector2(0,offset.y)):
			point.y += offset.y
	return point


func clear_line(a: Vector2,b: Vector2) -> bool:
	var n := ceili(a.distance_to(b)/6)
	for i in n:
		if not allows(a.lerp(b,(i+1.0)/n)):
			return false
	return true
