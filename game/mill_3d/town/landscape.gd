extends Node2D

## 三维街景、通行检查和制图共用这些位置。
const Ground = preload("res://mill_3d/town/landscape_ground.gd")
const House = preload("res://mill_3d/town/landscape_house.gd")
const Site = preload("res://mill_3d/town/landscape_site.gd")
const People = preload("res://mill_3d/town/landscape_people.gd")
const Yard = preload("res://mill_3d/town/landscape_yard.gd")
const HOUSES := ["01","02","03","04","05","06","07","09","10","11","12","17","18"]

var land := Ground.new()
var people := People.new()
var yard := Yard.new()
var sites: Array[Node2D] = []
var forest: Array[Dictionary] = []
var lanterns: Array[Vector2] = []


func setup(plan: RefCounted) -> void:
	land.setup(plan)
	people.setup(plan)
	_woods(plan)
	yard.setup(plan,lanterns)
	var places: Dictionary = plan.get("places")
	for key in places:
		var building: bool = str(key).begins_with("H") or key in HOUSES
		var art: Node2D = House.new() if building else Site.new()
		art.name = "Place_"+key
		art.setup(key,places[key])
		if not building: art.solid_feet(plan)
		if key=="01":
			var wheel := art.position+Vector2(art.half+44,12)
			plan.call("block",Rect2(wheel-Vector2(163,157),Vector2(349,348)))
		sites.append(art)
		add_child(art)
	add_child(people)


func _woods(plan: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2949
	var spots: Dictionary = plan.get("places")
	var cells := {}
	# 松林在坡顶和南巷外密一些。树根、树冠都让出院门、桥和主路。
	var extras: Dictionary = plan.get("EXTRA")
	for i in 1800:
		var p := Vector2(rng.randf_range(16,8624),rng.randf_range(20,6510))
		var m := p/48.0
		var thick := (m.x<42 and m.y<25) or (m.y>117 and m.x>16 and m.x<62) or m.x>171
		var pine := rng.randf() < (0.77 if thick else 0.16)
		var radius := 86.0 if pine else 28.0
		var sector := Vector2i(p/150.0)
		if cells.has(sector) or land.cultivated(p,radius): continue
		var clear := true
		for site in spots.values():
			if site.rect.grow(radius).has_point(p) or site.door.distance_squared_to(p)<pow(radius+116,2):
				clear = false
				break
		if not clear: continue
		for id in extras:
			if p.distance_to(plan.call("stop",id))<145:
				clear = false
				break
		if not clear: continue
		cells[sector] = true
		var kind := "fir" if pine else "rock" if i%7==0 else "bush"
		var tree := {"kind":kind,"position":p,"scale":Vector2.ONE*rng.randf_range(0.56,1.18)}
		rng.randf() # 保持原布局种子的采样顺序。
		var room:=maxf(radius,74)
		if people.uses_lane(Rect2(p-Vector2.ONE*room,Vector2.ONE*room*2)):
			continue
		if tree.kind!="bush":
			var half: Vector2 = (Vector2(24,16) if pine else Vector2(47,29))*tree.scale.x+Vector2(19,19)
			plan.call("block",Rect2(p-half,2*half))
		forest.append(tree)
	forest.sort_custom(func(a,b): return a.position.y<b.position.y)


func sync(foot: Vector2,minute: int,t: float) -> void:
	people.sync(foot,minute,t,Rect2(foot-Vector2(2200,2200),Vector2(4400,4400)))


func neighbors() -> Dictionary:
	return people.present
