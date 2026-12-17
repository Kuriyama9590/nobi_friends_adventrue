extends SceneTree

## 只导出绘图需要的实测坐标，单位为米。运行后交给 docs/磨坊镇/绘制导览.mjs。
const Town=preload("res://mill_3d/street.gd")
const M=48.

func xy(p:Vector2) -> Array:
	return [snappedf(p.x/M,.01),snappedf(p.y/M,.01)]

func _initialize() -> void:
	collect.call_deferred()

func collect() -> void:
	var town=Town.new()
	root.add_child(town)
	var land=town.land
	var plan=town.plan
	var data:={"roads":[],"rivers":[],"bridges":[],"yards":[],"places":plan.SITES,
		"stops":{},"extra":{},"props":[],"trees":[],"orchard":[],"people":[]}
	for group in [[land.land.roads,data.roads],[plan.waters,data.rivers]]:
		for route in group[0]:
			var points:=[]
			for p in route.points: points.append(xy(p))
			group[1].append([snappedf(route.width/M,.01),points])
	for r in plan.bridges: data.bridges.append(xy(r.position)+xy(r.size))
	for r in land.land.COURTS: data.yards.append([r.position.x,r.position.y,r.size.x,r.size.y])
	for id in plan.places: data.stops[id]=xy(plan.stop(id))
	for id in plan.EXTRA:
		data.extra[id]=xy(plan.stop(id) if id=="flowers" else plan.waterside(id))
	for obj in land.yard.placed: data.props.append([obj.kind]+xy(obj.point))
	for tree in land.forest: data.trees.append([tree.kind]+xy(tree.position)+[snappedf(tree.scale.x,.01)])
	var apples=land.get_node("Place_F1")
	for p in apples._trunks: data.orchard.append(xy(apples.position+p))
	for house in land.people.homes:
		var work=house.path.get_point_position(house.path.point_count-1)
		data.people.append(xy(work))
	for visitor in land.people.VISITORS: data.people.append([visitor[1],visitor[2]])
	var out:=FileAccess.open("res://builds/镇心坐标.json",FileAccess.WRITE)
	out.store_line(JSON.stringify(data))
	out.close()
	town.free()
	quit()
