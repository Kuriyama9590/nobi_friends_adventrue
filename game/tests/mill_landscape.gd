extends SceneTree

## 逐街检查通勤和近旁对话。同时检查立体街景与室内使用的图集。
const Plan = preload("res://mill_3d/town/plan.gd")
const Street = preload("res://mill_3d/town/landscape.gd")
const Craft = preload("res://mill_3d/town/art/craft.gd")
var plan := Plan.new()
var art := Street.new()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(value: bool,message: String) -> void:
	if value: return
	push_error(message)
	failures += 1


func _run() -> void:
	var before := Time.get_ticks_msec()
	root.add_child(art)
	art.setup(plan)
	print("地景生成耗时 ",Time.get_ticks_msec()-before,"ms")
	_check_art()
	_expect(art.sites.size()==46,"图纸与街景地标未对齐")
	for id in plan.available({"searching":true}):
		_expect(plan.allows(plan.stop(id)),id+" 站位被装饰挡住")
	for tree in art.forest:
		if tree.kind!="bush": _expect(not plan.allows(tree.position),"林中硬物没有碰撞")
	for item in art.yard.placed:
		_expect(not plan.allows(item.point),"院中摆设没有碰撞")
	for id in ["19","F1","Y4"]:
		var site := art.get_node("Place_"+id)
		for foot in site.get("_trunks"):
			_expect(not plan.allows(site.position+foot),id+" 树根可以重叠")
	_expect(not plan.allows(Vector2(1483,6054)),"能站进野餐提篮")
	for home in art.people.homes:
		for i in ceili(float(home.distance)/6)+1:
			var p: Vector2 = home.path.sample_baked(i*6)
			if not plan.allows(p):
				_expect(false,"%s 在 %s 经过障碍"%[home.key,p/48])
				break
	for place in plan.places:
		_view(plan.stop(place),754)
		_expect(art.get_node("Place_"+place).position==plan.places[place].rect.get_center(),place+" 地点原点偏移")
	for home in art.people.homes:
		var at: Vector2 = home.path.sample_baked(home.distance)
		_view(at,750)
		_expect(art.neighbors().has(home.key),home.key+" 午间未到岗")
	for i in art.people.guests.size():
		var guest: Array = art.people.VISITORS[i]
		var point := Vector2(guest[1],guest[2])*48
		var id := "G%02d"%(i+1)
		_expect(plan.allows(point),id+" 站位被挡")
		_view(point,guest[3])
		_expect(art.neighbors().has(id),id+" 没有按时出现")
		_view(point,guest[4])
		_expect(not art.neighbors().has(id),id+" 没有按时离开")
	_check_shifts()
	_check_facades()
	print("MILL_LANDSCAPE ", "FAIL" if failures else "PASS")
	quit(int(failures>0))


func _check_art() -> void:
	_expect(Craft.PARTS.size()==Craft.STAR_AWNING+1,"图集与构件编号不一致")
	for i in Craft.SHEETS.size():
		var path: String = Craft.SHEETS[i]
		var tex := Craft.sheet(path)
		_expect(tex==Craft.sheet(path),"重复加载图集 "+path)
		var area := Rect2(Vector2.ZERO,tex.get_size())
		for j in 6:
			var region: Rect2 = Craft.PARTS[i*6+j]
			_expect(region.has_area() and area.encloses(region),"构件越界 "+path+" "+str(j))
			for k in j:
				_expect(not region.intersects(Craft.PARTS[i*6+k]),"构件裁切相交 "+path+" "+str(j))
	var surface := Rect2(Vector2.ZERO,Craft.sheet(Craft.SURFACES).get_size())
	for src in [Craft.CLAY,Craft.SLATE,Craft.LIME,Craft.OAK_BOARDS]:
		_expect(surface.encloses(src),"表面材质超出图集")


func _check_facades() -> void:
	var count := 0
	for building in art.sites:
		if not building.has_method("focus_point"): continue
		var rect: Rect2 = building.info.rect
		var at: Vector2 = building.focus_point()
		var title: String = building.info.title
		_expect(building.info.face=="南" and rect.has_point(at) and at.y>rect.end.y-90,title+" 门不在正立面")
		count += 1
	_expect(count==25,"建筑近景缺失")


func _check_shifts() -> void:
	# 沿北巷同向出发、返家都要留出身位。每个半分钟分别检查住户和访客。
	var all := Rect2(Vector2.ZERO,Plan.EXTENT)
	for step in range(600,2520):
		art.people.sync(Vector2.ZERO,floori(step*0.5),step*0.5,all)
		var actors := art.neighbors()
		for a in actors:
			for b in actors:
				if a>=b: continue
				if actors[a].point.distance_to(actors[b].point)<44:
					_expect(false,"%s 和 %s 在第 %s 分钟重叠"%[a,b,step*0.5])
					return


func _view(at: Vector2,minute: int) -> void:
	art.sync(at,minute,minute)
