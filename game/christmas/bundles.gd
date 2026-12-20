extends RefCounted

## 在当前草稿里找合适的空位。只添置，保留玩家的已有家具、色调、门口与动线。
const H = preload("res://christmas/hearth.gd")
const PACKS = [
	[5,14,9,10,12,6,13,21,11,20],
	[9,10,16,17,17,31,32,24,11,23],
	[7,23,8,12,21,26,13,11,18,29],
	[14,6,20,28,21,18,27,13,15,34],
	[19,25,33,11,17,22,11,12,32,27],
	[8,8,6,30,17,12,22,29,26,11]]
const TITLES = ["炉边音乐会","甜品厨房","暖雪卧室","玩具工坊","冬日花房","月光书房"]
const SHELF = [5,6,7,8,9,10,14,19,23,25,29,30,31,33]
const CENTER = [16,22,26,27]
var home: H
var plan: Dictionary
var extent: Vector2
var check: Callable

func fill(house: H, data: Dictionary, validate: Callable) -> int:
	home = house
	extent = home.bounds(data)
	plan = data
	check = validate
	var before: int = data.items.size()
	var seen := {}
	var requested := {}
	for item in data.items: seen[item.kind] = seen.get(item.kind,0)+1
	for kind in PACKS[home.current]:
		if data.items.size()>=H.LIMIT: break
		requested[kind] = requested.get(kind,0)+1
		if seen.get(kind,0)>=requested[kind]: continue
		_place(kind)
	return data.items.size()-before

func _place(kind: int) -> void:
	var o := home.piece(kind,Vector2.ZERO,(plan.items.size()+home.current)%4)
	var half := home.footprint(o).size*.5
	var bounds := Rect2(half+Vector2(.15,.28),extent-2.*half-Vector2(.3,.7))
	var target := extent*.5
	if kind in SHELF:
		target = Vector2(extent.x*(.25 if kind in [7,9,5,8] else .71),bounds.position.y)
	elif kind not in CENTER:
		target = Vector2(extent.x*(.23 if kind%2 else .78),extent.y*.71)
	var near_table := 0
	for other in plan.items:
		if kind==17 and other.kind==16:
			target = other.at+Vector2((-.52 if near_table==0 else .52),1.13)
		if other.kind==17: near_table += 1
	var valid := []
	var idx: int = plan.items.size()
	plan.items.append(o)
	for y in ceili(bounds.size.y/.42)+1:
		for x in ceili(bounds.size.x/.42)+1:
			var p := (bounds.position+Vector2(x,y)*.42).min(bounds.end)
			o.at = p.snapped(Vector2(.05,.05))
			if home.error(plan,idx): continue
			var score := p.distance_squared_to(target)
			for j in idx:
				var other: Dictionary = plan.items[j]
				var margin := home.footprint(other).grow(.182)
				if margin.intersects(home.footprint(o)): score += 9.
				if other.kind in H.SOFT or kind in H.SOFT: continue
				# 高家具避开其他物件正前方，留出三分之二米的视线。
				var dx: float = absf(p.x-other.at.x)
				if dx<half.x+margin.size.x*.32 and absf(p.y-other.at.y)<1.43:
					score += 8.
			valid.append([score,o.at])
	valid.sort_custom(func(a,b): return a[0]<b[0])
	for j in mini(10,valid.size()):
		o.at = valid[j][1]
		if check.call(plan)=="": return
	plan.items.pop_back()
