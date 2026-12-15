extends Node2D

## 地貌、房屋和住户共享平面图。视野以外保留静态绘制，不推进看不见的细节。
const Ground = preload("res://mill_town/landscape_ground.gd")
const House = preload("res://mill_town/landscape_house.gd")
const Site = preload("res://mill_town/landscape_site.gd")
const People = preload("res://mill_town/landscape_people.gd")
const Yard = preload("res://mill_town/landscape_yard.gd")
const Foliage = preload("res://old_boat/trail_props.gd")
const HOUSES := ["01","02","03","04","05","06","07","09","10","11","12","17","18"]

var land := Ground.new()
var people := People.new()
var yard := Yard.new()
var sites: Array[Node2D] = []
var forest: Array[Node2D] = []
var lanterns: Array[Vector2] = []
var _wind: Array[ShaderMaterial] = []
var _crowns := {}
var _previous: Array[Node2D] = []


func setup(plan: RefCounted) -> void:
	land.setup(plan)
	add_child(land)
	for i in 12:
		var wind := ShaderMaterial.new()
		wind.shader = preload("res://old_boat/wind.gdshader")
		wind.set_shader_parameter("phase",i*1.047)
		wind.set_shader_parameter("height",280 if i%2 else 82)
		_wind.append(wind)
	people.setup(plan)
	_woods(plan)
	yard.setup(plan,lanterns,land.texture_material)
	add_child(yard)
	for item in yard.get_children():
		if item is Foliage: _canopy(item,item.position)
	var places: Dictionary = plan.get("places")
	for key in places:
		var building: bool = str(key).begins_with("H") or key in HOUSES
		var art: Node2D = House.new() if building else Site.new()
		art.name = "Place_"+key
		art.setup(key,places[key],land.texture_material)
		if not building: art.solid_feet(plan)
		if key=="01":
			plan.call("block",Rect2(art.position+art.moving.position-Vector2(163,157),Vector2(349,348)))
		if key in ["19","Y4","23","F1"]:
			for child in art.get_children():
				if child is Foliage and child.kind in ["fir","tree"] or key=="F1" and child!=art._lamps:
					_canopy(child,art.position+child.position)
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
		var tree := Foliage.new("fir" if pine else "rock" if i%7==0 else "bush")
		tree.position = p
		tree.scale = Vector2.ONE*rng.randf_range(0.56,1.18)
		tree.modulate = Color(0.98,1,0.93).lerp(Color("c5ded9"),rng.randf())
		var room:=maxf(radius,74)
		if people.uses_lane(Rect2(p-Vector2.ONE*room,Vector2.ONE*room*2)):
			tree.free()
			continue
		if tree.kind != "rock": tree.material = _wind[(i%6)*2+int(pine)]
		if tree.kind!="bush":
			var half := (Vector2(24,16) if pine else Vector2(47,29))*tree.scale.x+Vector2(19,19)
			plan.call("block",Rect2(p-half,2*half))
		if pine: _canopy(tree,p)
		forest.append(tree)
	forest.sort_custom(func(a,b): return a.position.y<b.position.y)
	for tree in forest: add_child(tree)


func _canopy(tree: Node2D,at: Vector2) -> void:
	var cell := Vector2i((at/512).floor())
	_crowns.get_or_add(cell,[]).append([tree,at])


func _leaves(foot: Vector2) -> void:
	# 只淡化角色头顶相交的那棵树。视野移动后把上一次命中的树恢复。
	for tree in _previous: tree.modulate.a = 1.0
	_previous.clear()
	var cell := Vector2i((foot/512).floor())
	for y in [0,1]:
		for x in [-1,0,1]:
			for entry in _crowns.get(cell+Vector2i(x,y),[]):
				var tree: Node2D = entry[0]
				var offset: Vector2 = (entry[1]-foot)/tree.scale.x
				var high: bool = tree is Foliage and tree.kind=="tree"
				var limit := 327.0 if high else 260.0
				var width := 133.0 if high else 72.0
				var f := smoothstep(0,41,offset.y)*(1-smoothstep(limit-33,limit+18,offset.y))
				f *= 1-smoothstep(width-8,width+39,absf(offset.x))
				if f<=0: continue
				tree.modulate.a = 1-f*0.64
				_previous.append(tree)


func sync(foot: Vector2,minute: int,dark: float,t: float,flags: Dictionary) -> void:
	var view := Rect2(foot-Vector2(1300,900),Vector2(2600,1800))
	if is_inside_tree():
		view = get_global_transform_with_canvas().affine_inverse()*get_viewport_rect().grow(120)
	land.update_water(flags.get("gate",false))
	_leaves(foot)
	yard.glow(dark,t)
	for art in sites:
		art.visible = view.intersects(art.bounds)
		if art.visible: art.sync(foot,minute,dark,t,flags)
	people.sync(foot,minute,t,view)


func neighbors() -> Dictionary:
	return people.present
