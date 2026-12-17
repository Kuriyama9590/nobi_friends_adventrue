extends SceneTree
## 在地景加载之后检查实际通路。只在测试中搜索连通区域，游戏端不会自动行走。
const Plan = preload("res://mill_3d/town/plan.gd")
const Landscape = preload("res://mill_3d/town/landscape.gd")

func _initialize() -> void:
	var plan := Plan.new()
	var landscape:=Landscape.new()
	landscape.setup(plan)
	var failed := 0
	var grid := {}
	var points := [Vector2i(77,55)]
	grid[points[0]] = true
	var n := 0
	while n < points.size():
		var from: Vector2i = points[n]
		n += 1
		for dir in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var p: Vector2i = from+dir
			if grid.has(p): continue
			grid[p] = plan.allows(Vector2(p)*Plan.M)
			if grid[p]:
				if plan.clear_line(Vector2(from)*Plan.M,Vector2(p)*Plan.M): points.append(p)
				else: grid.erase(p)
	var all := plan.places.keys()+Plan.EXTRA.keys()
	for id in all:
		var p := plan.stop(id)
		if id in ["boat","yellow","blue","red"]:
			var at:=plan.waterside(id)
			if plan.allows(at) or p.distance_to(at)>150.:
				print("浅滩道具偏离水面或离岸过远 ",id)
				failed+=1
		var reachable := false
		for j in range(-1,2):
			for k in range(-1,2):
				var q := Vector2i((p/Plan.M).round())+Vector2i(j,k)
				if grid.get(q,false) and plan.clear_line(Vector2(q)*Plan.M,p):
					reachable = true
		if not reachable or not plan.allows(p):
			print("Blocked: ",id,plan.title(id),p/Plan.M)
			failed += 1
	for road in plan.roads:
		var line: PackedVector2Array = road.points
		for j in range(1,line.size()):
			var a := line[j-1].clamp(Vector2(30,30),Plan.EXTENT-Vector2(30,30))
			var b := line[j].clamp(Vector2(30,30),Plan.EXTENT-Vector2(30,30))
			if not plan.clear_line(a,b):
				print("Blocked road ",a/Plan.M,b/Plan.M)
				failed += 1
	if all.size() != 51: failed += 1
	print("Plan: ",all.size()," stops, ",n," accessible samples, ",failed," failed")
	landscape.free()
	quit(int(failed>0))
