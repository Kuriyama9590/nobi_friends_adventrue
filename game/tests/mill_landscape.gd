extends SceneTree

## 逐街检查通勤和近旁对话。仅隔离桌面出图，无头模式只测逻辑。
const Plan = preload("res://mill_town/plan.gd")
const Street = preload("res://mill_town/landscape.gd")
const OUT := "res://builds/镇上街景/"
var plan := Plan.new()
var art := Street.new()
var tone := CanvasModulate.new()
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
	root.add_child(tone)
	art.setup(plan)
	print("地景生成耗时 ",Time.get_ticks_msec()-before,"ms")
	_expect(art.sites.size()==46,"图纸与街景地标未对齐")
	for id in plan.available({"searching":true}):
		_expect(plan.allows(plan.stop(id)),id+" 站位被装饰挡住")
	for tree in art.forest:
		if tree.kind!="bush": _expect(not plan.allows(tree.position),"林中硬物没有碰撞")
	for item in art.yard.get_children():
		if item.position!=Vector2.ZERO:
			_expect(not plan.allows(item.position),"院中摆设没有碰撞")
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
		_view(plan.stop(place),754,1.0)
		_expect(art.get_node("Place_"+place).visible,place+" 到门前时被隐藏")
	for home in art.people.homes:
		var at: Vector2 = home.path.sample_baked(home.distance)
		_view(at,750,1)
		_expect(art.neighbors().has(home.key),home.key+" 午间未到岗")
	for i in art.people.guests.size():
		var guest: Array = art.people.VISITORS[i]
		var point := Vector2(guest[1],guest[2])*48
		var id := "G%02d"%(i+1)
		_expect(plan.allows(point),id+" 站位被挡")
		_view(point,guest[3],1)
		_expect(art.neighbors().has(id),id+" 没有按时出现")
		_view(point,guest[4],1)
		_expect(not art.neighbors().has(id),id+" 没有按时离开")
	_check_shifts()
	_check_facades()
	if DisplayServer.get_name()!="headless":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
		for shot in [
			["水磨坊",33.5,34.8,411,1.05],["面包房",77,69.4,500,1],["双钟楼",26,7.7,480,1.22],
			["街心院",77,62,540,0.87],["街心院夜",77,62,1290,0.87],["公会",28,65,617,0.84],
			["冰市",143,89,751,0.74],["管事房",139.5,102.2,861,1.2],["北巷",71,15.5,1267,0.84],
			["驿站",140,14,1290,0.88],["河船",100,80,926,1.33],["北桥",110,55,790,0.69],
			["旧渠",69,101,699,1.1],["果园",139,121,570,1.15],["松荫",33,124,709,0.92],
			["西岸",17,25,664,0.7],["主街",48,57,790,0.72],["总览",90,68,720,0.12]
		]:
			_view(Vector2(shot[1],shot[2])*48,shot[3],shot[4])
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			_expect(image.save_png(OUT+shot[0]+".png")==OK,"保存失败 "+shot[0])
		for shot in [
			["03",1.0,1.5],["04",1.0,2.35],["05",0.0,2.74],["05",0.5,2.74],["05",1.0,2.74],
			["07",1.0,1.57],["17",1.0,1.9],["H05",1.0,1.8],["H07",1.0,2.1],["H02",1.0,3.1]
		]:
			var building := art.get_node("Place_"+shot[0])
			var focus: Vector2 = building.focus_point()
			_view(focus,1280 if shot[0]=="H02" else 750,shot[2])
			building.set_detail(shot[1])
			await process_frame
			await RenderingServer.frame_post_draw
			var label := "门前-%s-%03d"%[shot[0],roundi(shot[1]*100)]
			var image := root.get_texture().get_image()
			_expect(image.save_png(OUT+label+".png")==OK,"保存失败 "+label)
			building.set_detail(0)
	print("MILL_LANDSCAPE ", "FAIL" if failures else "PASS")
	quit(int(failures>0))


func _check_facades() -> void:
	var count := 0
	for building in art.sites:
		if not building.has_method("focus_point"): continue
		var rect: Rect2 = building.info.rect
		var at: Vector2 = building.focus_point()
		var title: String = building.info.title
		_expect(building.info.face=="南" and rect.has_point(at) and at.y>rect.end.y-90,title+" 门不在正立面")
		var start := building.get_child_count()
		building.set_detail(0)
		_expect(building.get_child_count()==start,title+" 远景多建了细节层")
		for fade in [0.2,0.5,1.0,0.8,0.0]:
			building.set_detail(fade)
			var detail := building.get_node("Joinery") as Node2D
			_expect(building.get_child_count()==start+1,title+" 近景重复增加节点")
			_expect(detail.visible==(fade>0) and is_equal_approx(detail.modulate.a,fade),title+" 近景透明度异常")
			_expect(building.focus_point()==at,title+" 推镜期间把手位置变化")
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


func _view(at: Vector2,minute: int,zoom: float) -> void:
	var dark := 1.0 if minute>=1260 or minute<300 else 0.0
	tone.color = Color.WHITE.lerp(Color(0.45,0.53,0.73),dark)
	art.position = Vector2(640,400)-at*zoom
	art.scale = Vector2.ONE*zoom
	art.sync(at,minute,dark,minute,{"H01":dark>0,"H02":dark>0,"H03":dark>0,"gate":true,"mill_on":true})
